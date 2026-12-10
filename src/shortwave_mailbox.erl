-module(shortwave_mailbox).

-behaviour(gen_server).

-export([start_link/1, deliver/2, drain/1, owner/1]).
-export([init/1, handle_call/3, handle_cast/2]).

start_link(Owner) ->
    gen_server:start_link(?MODULE, Owner, []).

deliver(Mailbox, Message) ->
    gen_server:call(Mailbox, {deliver, Message}).

owner(Mailbox) ->
    gen_server:call(Mailbox, owner).

drain(Mailbox) ->
    gen_server:call(Mailbox, drain).

init(Owner) ->
    {ok, Ttl} = application:get_env(shortwave, ttl_ms),
    {ok, Cap} = application:get_env(shortwave, cap),
    {ok, #{owner => Owner, ttl_ms => Ttl, cap => Cap, messages => []}}.

handle_call({deliver, Message}, _From, State = #{cap := Cap, owner := Owner}) ->
    Messages = fresh(State),
    case length(Messages) >= Cap of
        true ->
            {reply, full, State#{messages := Messages}};
        false ->
            Owner ! {delivered, Message},
            {reply, ok, State#{messages := [Message | Messages]}}
    end;
handle_call(drain, _From, State) ->
    {reply, lists:reverse(fresh(State)), State#{messages := []}};
handle_call(owner, _From, State = #{owner := Owner}) ->
    {reply, Owner, State}.

handle_cast(_Request, State) ->
    {noreply, State}.

fresh(#{messages := Messages, ttl_ms := Ttl}) ->
    Oldest = erlang:system_time(millisecond) - Ttl,
    [Message || Message = #{sent_at := SentAt} <- Messages, SentAt >= Oldest].
