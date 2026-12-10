-module(shortwave_shim).

-export([main/0]).

-define(PROTOCOL, <<"2025-11-25">>).

main() ->
    ok = logger:remove_handler(default),
    ok = logger:add_handler(default, logger_std_h, #{config => #{type => standard_error}}),
    ok = io:setopts(standard_io, [binary]),
    loop().

loop() ->
    case io:get_line(standard_io, "") of
        eof ->
            halt(0);
        Line ->
            Message = json:decode(string:trim(Line)),
            reply(Message, handle(Message)),
            loop()
    end.

handle(#{<<"method">> := <<"initialize">>}) ->
    {result, #{protocolVersion => ?PROTOCOL,
               capabilities => #{tools => #{}},
               serverInfo => #{name => <<"shortwave">>, version => <<"0.1.0">>}}}.

reply(#{<<"id">> := Id}, {result, Result}) ->
    io:put_chars(standard_io, [json:encode(#{jsonrpc => <<"2.0">>, id => Id, result => Result}), $\n]).
