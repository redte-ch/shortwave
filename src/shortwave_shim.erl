-module(shortwave_shim).

-export([main/0]).

-define(PROTOCOL, <<"2025-11-25">>).
-define(INSTRUCTIONS, <<"Events from shortwave arrive as <channel source=\"shortwave\" ...>. "
                        "Each one rings the bell for a new message in your mailbox: call the inbox tool to read it. "
                        "Answer a request with the send tool, type reply, re set to the request id.">>).

main() ->
    ok = logger:remove_handler(default),
    ok = logger:add_handler(default, logger_std_h, #{config => #{type => standard_error}}),
    ok = io:setopts(standard_io, [binary]),
    loop(#{hub => undefined}).

loop(State) ->
    case io:get_line(standard_io, "") of
        eof ->
            halt(0);
        Line ->
            Message = json:decode(string:trim(Line)),
            {Reply, State1} = handle(Message, State),
            reply(Message, Reply),
            loop(State1)
    end.

handle(#{<<"method">> := <<"tools/call">>, <<"params">> := #{<<"name">> := Name} = Params}, State) ->
    case lists:member(Name, [atom_to_binary(Tool) || #{name := Tool} <- tools()]) of
        true -> call_tool(Name, Params, State);
        false -> {{error, -32602, <<"Unknown tool: ", Name/binary>>}, State}
    end;
handle(Message, State) ->
    {handle(Message), State}.

call_tool(Name, Params, State) ->
    case hub(State) of
        {ok, Hub} ->
            case call(Hub, (maps:get(<<"arguments">>, Params, #{}))#{<<"op">> => Name}) of
                {ok, Response} ->
                    {tool_result(Response), State#{hub := Hub}};
                down ->
                    ok = gen_tcp:close(Hub),
                    {hub_down(), State#{hub := undefined}}
            end;
        down ->
            {hub_down(), State}
    end.

hub_down() ->
    tool_result(#{<<"ok">> => false, <<"error">> => <<"hub_down">>}).

tool_result(Response) ->
    {result, #{content => [#{type => text, text => string:trim(unicode:characters_to_binary(json:format(Response)), trailing)}],
               isError => maps:get(<<"ok">>, Response) =:= false}}.

handle(Message) when not is_map_key(<<"id">>, Message) ->
    noreply;
handle(#{<<"method">> := <<"initialize">>}) ->
    {result, #{protocolVersion => ?PROTOCOL,
               capabilities => #{tools => #{}, experimental => #{'claude/channel' => #{}}},
               instructions => ?INSTRUCTIONS,
               serverInfo => #{name => <<"shortwave">>, version => <<"0.1.0">>}}};
handle(#{<<"method">> := <<"tools/list">>}) ->
    {result, #{tools => tools()}}.

tools() ->
    Channel = #{channel => #{type => string, description => <<"Channel name">>}},
    [tool(tune, <<"Tune into a channel to receive its messages">>, Channel, [channel]),
     tool(untune, <<"Leave a channel">>, Channel, [channel]),
     tool(who, <<"List the agents tuned into a channel">>, Channel, [channel]),
     tool(send, <<"Send a request or a reply to a channel or to one agent">>,
          Channel#{to => #{type => string, description => <<"Agent name, for a direct message">>},
                   type => #{type => string, enum => [request, reply]},
                   re => #{type => string, description => <<"Id of the request this replies to">>},
                   body => #{type => string}},
          [type, body]),
     tool(inbox, <<"Read and empty your mailbox, oldest first">>, #{}, [])].

tool(Name, Description, Properties, Required) ->
    #{name => Name, description => Description,
      inputSchema => #{type => object, properties => Properties, required => Required}}.

hub(#{hub := undefined}) ->
    Port = list_to_integer(os:getenv("SHORTWAVE_PORT", "7373")),
    case gen_tcp:connect({127, 0, 0, 1}, Port, [binary, {packet, line}, {active, false}]) of
        {ok, Hub} ->
            {ok, #{<<"ok">> := true}} = call(Hub, #{op => hello, name => iolist_to_binary(["citizen#", os:getpid()])}),
            {ok, Hub};
        {error, _Reason} ->
            down
    end;
hub(#{hub := Hub}) ->
    {ok, Hub}.

call(Hub, Request) ->
    maybe
        ok ?= gen_tcp:send(Hub, [json:encode(Request), $\n]),
        {ok, Line} ?= gen_tcp:recv(Hub, 0),
        {ok, json:decode(string:trim(Line))}
    else
        {error, _Reason} -> down
    end.

reply(_Message, noreply) ->
    ok;
reply(#{<<"id">> := Id}, {error, Code, Text}) ->
    io:put_chars(standard_io, [json:encode(#{jsonrpc => <<"2.0">>, id => Id, error => #{code => Code, message => Text}}), $\n]);
reply(#{<<"id">> := Id}, {result, Result}) ->
    io:put_chars(standard_io, [json:encode(#{jsonrpc => <<"2.0">>, id => Id, result => Result}), $\n]).
