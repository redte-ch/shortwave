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

handle(Message) when not is_map_key(<<"id">>, Message) ->
    noreply;
handle(#{<<"method">> := <<"initialize">>}) ->
    {result, #{protocolVersion => ?PROTOCOL,
               capabilities => #{tools => #{}},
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

reply(_Message, noreply) ->
    ok;
reply(#{<<"id">> := Id}, {result, Result}) ->
    io:put_chars(standard_io, [json:encode(#{jsonrpc => <<"2.0">>, id => Id, result => Result}), $\n]).
