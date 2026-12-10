-module(shortwave_sup).

-behaviour(supervisor).

-export([start_link/0]).
-export([init/1]).

start_link() ->
    supervisor:start_link({local, ?MODULE}, ?MODULE, []).

init([]) ->
    SupFlags = #{strategy => one_for_all, intensity => 0, period => 1},
    Channels = #{id => pg, start => {pg, start_link, [shortwave]}},
    Names = #{id => shortwave_names, start => {shortwave_names, start_link, []}},
    Listener = #{id => shortwave_listener, start => {shortwave_listener, start_link, []}},
    {ok, {SupFlags, [Channels, Names, Listener]}}.
