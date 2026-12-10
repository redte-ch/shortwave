-module(shortwave).

-export([main/1]).

main(["hub"]) ->
    ok = application:load(shortwave),
    ok = application:set_env(shortwave, port, list_to_integer(os:getenv("SHORTWAVE_PORT", "7373"))),
    {ok, _} = application:ensure_all_started(shortwave),
    receive
    after infinity -> ok
    end;
main(["shim"]) ->
    shortwave_shim:main();
main(_Args) ->
    io:format(standard_error, "usage: shortwave hub | shortwave shim~n", []),
    halt(1).
