-module(shortwave_listener).

-export([start_link/0, init/1]).

start_link() ->
    proc_lib:start_link(?MODULE, init, [self()]).

init(Parent) ->
    {ok, Port} = application:get_env(shortwave, port),
    {ok, Listen} = gen_tcp:listen(Port, [
        binary, {ip, {127, 0, 0, 1}}, {packet, line}, {active, false}, {reuseaddr, true}
    ]),
    proc_lib:init_ack(Parent, {ok, self()}),
    accept(Listen).

accept(Listen) ->
    {ok, Socket} = gen_tcp:accept(Listen),
    {ok, Pid} = shortwave_conn:start(Socket),
    ok = gen_tcp:controlling_process(Socket, Pid),
    ok = inet:setopts(Socket, [{active, once}]),
    accept(Listen).
