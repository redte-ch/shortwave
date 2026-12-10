-module(shortwave_conn).

-behaviour(gen_server).

-export([start/1]).
-export([init/1, handle_call/3, handle_cast/2, handle_info/2]).

start(Socket) ->
    gen_server:start(?MODULE, Socket, []).

init(Socket) ->
    {ok, #{socket => Socket}}.

handle_call(_Request, _From, State) ->
    {reply, ok, State}.

handle_cast(_Request, State) ->
    {noreply, State}.

handle_info({tcp, Socket, Line}, State = #{socket := Socket}) ->
    {Response, State1} = handle_line(string:trim(Line), State),
    ok = gen_tcp:send(Socket, [json:encode(Response), $\n]),
    ok = inet:setopts(Socket, [{active, once}]),
    {noreply, State1};
handle_info({delivered, Message}, State = #{socket := Socket, subscribed := true}) ->
    ok = gen_tcp:send(Socket, [json:encode(#{event => message, message => Message}), $\n]),
    {noreply, State};
handle_info({delivered, _Message}, State) ->
    {noreply, State};
handle_info({ping, Ref, From}, State) ->
    From ! {pong, Ref},
    {noreply, State};
handle_info({tcp_closed, Socket}, State = #{socket := Socket, mailbox := Mailbox}) ->
    ok = gen_server:stop(Mailbox),
    {stop, normal, State};
handle_info({tcp_closed, Socket}, State = #{socket := Socket}) ->
    {stop, normal, State}.

handle_line(Line, State) ->
    try json:decode(Line) of
        Request -> handle(Request, State)
    catch
        error:_ -> {failure(bad_json), State}
    end.

handle(#{<<"op">> := <<"hello">>}, State = #{name := _}) ->
    {failure(already_named), State};
handle(#{<<"op">> := <<"hello">>, <<"name">> := Name}, State) ->
    {ok, Mailbox} = shortwave_mailbox:start_link(self()),
    case claim(Name, Mailbox) of
        ok ->
            {#{ok => true}, State#{name => Name, mailbox => Mailbox}};
        taken ->
            ok = gen_server:stop(Mailbox),
            {failure(name_taken), State}
    end;
handle(#{<<"op">> := Op}, State) when
    not is_map_key(name, State) andalso
        (Op =:= <<"tune">> orelse Op =:= <<"untune">> orelse Op =:= <<"who">> orelse
            Op =:= <<"send">> orelse Op =:= <<"inbox">>)
->
    {failure(hello_first), State};
handle(#{<<"op">> := <<"tune">>, <<"channel">> := Channel}, State = #{mailbox := Mailbox}) ->
    ok = pg:join(shortwave, {channel, Channel}, Mailbox),
    {#{ok => true}, State};
handle(#{<<"op">> := <<"untune">>, <<"channel">> := Channel}, State = #{mailbox := Mailbox}) ->
    _ = pg:leave(shortwave, {channel, Channel}, Mailbox),
    {#{ok => true}, State};
handle(#{<<"op">> := <<"who">>, <<"channel">> := Channel}, State) ->
    Members = [
        Member
     || Member <- pg:get_members(shortwave, {channel, Channel}), connected(Member)
    ],
    Agents = shortwave_names:names_of(Members),
    {#{ok => true, agents => Agents}, State};
handle(#{<<"op">> := <<"send">>} = Request, State) when not is_map_key(<<"body">>, Request) ->
    {failure(missing_body), State};
handle(#{<<"op">> := <<"send">>} = Request, State) when not is_map_key(<<"type">>, Request) ->
    {failure(missing_type), State};
handle(#{<<"op">> := <<"send">>, <<"type">> := <<"reply">>} = Request, State) when
    not is_map_key(<<"re">>, Request)
->
    {failure(missing_re), State};
handle(
    #{<<"op">> := <<"send">>, <<"channel">> := Channel} = Request, State = #{mailbox := Mailbox}
) ->
    Message = message(Request, State),
    Recipients = pg:get_members(shortwave, {channel, Channel}) -- [Mailbox],
    Full = [
        Recipient
     || Recipient <- Recipients, shortwave_mailbox:deliver(Recipient, Message) =:= full
    ],
    {#{ok => true, id => maps:get(id, Message), full => shortwave_names:names_of(Full)}, State};
handle(#{<<"op">> := <<"send">>, <<"to">> := To} = Request, State) ->
    case shortwave_names:mailbox_of(To) of
        {ok, Recipient} -> {deliver(Recipient, message(Request, State)), State};
        error -> {failure(unknown_agent), State}
    end;
handle(#{<<"op">> := <<"subscribe">>}, State) ->
    {#{ok => true}, State#{subscribed => true}};
handle(#{<<"op">> := <<"inbox">>}, State = #{mailbox := Mailbox}) ->
    {#{ok => true, messages => shortwave_mailbox:drain(Mailbox)}, State};
handle(_Request, State) ->
    {failure(unknown_op), State}.

deliver(Recipient, Message = #{id := Id}) ->
    case shortwave_mailbox:deliver(Recipient, Message) of
        ok -> #{ok => true, id => Id};
        full -> failure(mailbox_full)
    end.

claim(Name, Mailbox) ->
    case shortwave_names:claim(Name, Mailbox) of
        ok ->
            ok;
        {taken, Holder} ->
            case connected(Holder) of
                true -> taken;
                false -> retaken(shortwave_names:claim(Name, Mailbox))
            end
    end.

retaken(ok) -> ok;
retaken({taken, _Holder}) -> taken.

message(#{<<"type">> := Type, <<"body">> := Body} = Request, #{name := Name}) ->
    Fields = maps:with([<<"channel">>, <<"to">>, <<"re">>], Request),
    Fields#{
        id => integer_to_binary(erlang:unique_integer([positive, monotonic])),
        from => Name,
        type => Type,
        body => Body,
        sent_at => erlang:system_time(millisecond)
    }.

connected(Mailbox) ->
    try shortwave_mailbox:owner(Mailbox) of
        Owner when Owner =:= self() -> true;
        Owner -> pong(Owner)
    catch
        exit:_ -> false
    end.

pong(Owner) ->
    Ref = monitor(process, Owner),
    Owner ! {ping, Ref, self()},
    receive
        {pong, Ref} ->
            demonitor(Ref, [flush]),
            true;
        {'DOWN', Ref, process, _, _} ->
            false
    after 50 ->
        demonitor(Ref, [flush]),
        true
    end.

failure(Code) ->
    #{ok => false, error => Code}.
