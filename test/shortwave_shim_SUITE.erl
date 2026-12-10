-module(shortwave_shim_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, init_per_testcase/2, end_per_testcase/2]).
-export([
    initialize_announces_shortwave/1,
    tools_list_offers_the_hub_ops/1,
    the_shim_joins_as_a_citizen/1,
    two_shims_exchange_a_request_and_a_reply/1,
    a_hub_error_is_a_tool_error/1,
    an_unknown_tool_is_a_protocol_error/1,
    a_call_with_no_hub_reports_hub_down/1,
    a_hub_that_goes_away_reports_hub_down_then_recovers/1,
    tool_results_are_pretty_json/1,
    initialize_declares_the_channel/1,
    a_new_message_rings_the_doorbell_and_stays_in_the_inbox/1,
    a_direct_message_rings_the_doorbell_too/1
]).

-define(PORT, 7375).

all() ->
    [
        initialize_announces_shortwave,
        tools_list_offers_the_hub_ops,
        the_shim_joins_as_a_citizen,
        two_shims_exchange_a_request_and_a_reply,
        a_hub_error_is_a_tool_error,
        an_unknown_tool_is_a_protocol_error,
        a_call_with_no_hub_reports_hub_down,
        a_hub_that_goes_away_reports_hub_down_then_recovers,
        tool_results_are_pretty_json,
        initialize_declares_the_channel,
        a_new_message_rings_the_doorbell_and_stays_in_the_inbox,
        a_direct_message_rings_the_doorbell_too
    ].

init_per_testcase(_Case, Config) ->
    _ = application:load(shortwave),
    ok = application:set_env(shortwave, port, ?PORT),
    {ok, _} = application:ensure_all_started(shortwave),
    Config.

end_per_testcase(_Case, _Config) ->
    ok = application:stop(shortwave),
    ok = application:unload(shortwave).

initialize_announces_shortwave(_Config) ->
    Shim = shim(),
    #{<<"result">> := Result} = rpc(Shim, 1, <<"initialize">>, #{
        protocolVersion => <<"2025-11-25">>,
        capabilities => #{},
        clientInfo => #{name => <<"test">>, version => <<"0">>}
    }),
    ?assertMatch(
        #{
            <<"protocolVersion">> := <<"2025-11-25">>,
            <<"capabilities">> := #{<<"tools">> := #{}},
            <<"serverInfo">> := #{<<"name">> := <<"shortwave">>}
        },
        Result
    ).

ready() ->
    Shim = shim(),
    #{<<"result">> := _} = rpc(Shim, 0, <<"initialize">>, #{
        protocolVersion => <<"2025-11-25">>,
        capabilities => #{},
        clientInfo => #{name => <<"test">>, version => <<"0">>}
    }),
    true = port_command(Shim, [
        json:encode(#{jsonrpc => <<"2.0">>, method => <<"notifications/initialized">>}), $\n
    ]),
    Shim.

tools_list_offers_the_hub_ops(_Config) ->
    #{<<"result">> := #{<<"tools">> := Tools}} = rpc(ready(), 1, <<"tools/list">>, #{}),
    ?assertEqual(
        [<<"inbox">>, <<"send">>, <<"tune">>, <<"untune">>, <<"who">>],
        lists:sort([Name || #{<<"name">> := Name} <- Tools])
    ),
    ?assertEqual(
        lists:duplicate(5, <<"object">>),
        [Type || #{<<"inputSchema">> := #{<<"type">> := Type}} <- Tools]
    ).

tool(Shim, Id, Name, Arguments) ->
    #{<<"result">> := Result} = rpc(Shim, Id, <<"tools/call">>, #{
        name => Name, arguments => Arguments
    }),
    Result.

text(#{<<"content">> := [#{<<"type">> := <<"text">>, <<"text">> := Text}]}) ->
    json:decode(Text).

the_shim_joins_as_a_citizen(_Config) ->
    Shim = ready(),
    #{<<"ok">> := true} = text(tool(Shim, 1, tune, #{channel => <<"ops">>})),
    #{<<"ok">> := true, <<"agents">> := [Name]} = text(tool(Shim, 2, who, #{channel => <<"ops">>})),
    ?assertMatch({match, _}, re:run(Name, <<"^citizen#[0-9]+$">>)).

two_shims_exchange_a_request_and_a_reply(_Config) ->
    Alpha = ready(),
    Beta = ready(),
    #{<<"ok">> := true} = text(tool(Alpha, 1, tune, #{channel => <<"ops">>})),
    #{<<"agents">> := [AlphaName]} = text(tool(Alpha, 2, who, #{channel => <<"ops">>})),
    #{<<"ok">> := true} = text(tool(Beta, 1, tune, #{channel => <<"ops">>})),
    #{<<"ok">> := true, <<"id">> := RequestId} =
        text(tool(Alpha, 3, send, #{channel => <<"ops">>, type => request, body => <<"ping">>})),
    #{
        <<"messages">> := [
            #{<<"id">> := RequestId, <<"from">> := AlphaName, <<"body">> := <<"ping">>}
        ]
    } =
        text(tool(Beta, 2, inbox, #{})),
    #{<<"ok">> := true, <<"id">> := ReplyId} =
        text(
            tool(Beta, 3, send, #{
                to => AlphaName, type => reply, re => RequestId, body => <<"pong">>
            })
        ),
    #{<<"messages">> := [Reply]} = text(tool(Alpha, 4, inbox, #{})),
    ?assertMatch(
        #{
            <<"id">> := ReplyId,
            <<"type">> := <<"reply">>,
            <<"re">> := RequestId,
            <<"body">> := <<"pong">>
        },
        Reply
    ).

a_hub_error_is_a_tool_error(_Config) ->
    Result = tool(ready(), 1, send, #{to => <<"nobody">>, type => request, body => <<"ping">>}),
    ?assertEqual(true, maps:get(<<"isError">>, Result, false)),
    ?assertEqual(#{<<"ok">> => false, <<"error">> => <<"unknown_agent">>}, text(Result)).

an_unknown_tool_is_a_protocol_error(_Config) ->
    #{<<"error">> := Error} = rpc(ready(), 1, <<"tools/call">>, #{name => dance, arguments => #{}}),
    ?assertEqual(-32602, maps:get(<<"code">>, Error)).

a_call_with_no_hub_reports_hub_down(_Config) ->
    Shim = shim(7399),
    #{<<"result">> := _} = rpc(Shim, 0, <<"initialize">>, #{
        protocolVersion => <<"2025-11-25">>,
        capabilities => #{},
        clientInfo => #{name => <<"test">>, version => <<"0">>}
    }),
    Result = tool(Shim, 1, who, #{channel => <<"ops">>}),
    ?assertEqual(true, maps:get(<<"isError">>, Result, false)),
    ?assertEqual(#{<<"ok">> => false, <<"error">> => <<"hub_down">>}, text(Result)).

a_hub_that_goes_away_reports_hub_down_then_recovers(_Config) ->
    Shim = ready(),
    #{<<"ok">> := true} = text(tool(Shim, 1, who, #{channel => <<"ops">>})),
    ok = application:stop(shortwave),
    ?assertEqual(
        #{<<"ok">> => false, <<"error">> => <<"hub_down">>},
        text(tool(Shim, 2, who, #{channel => <<"ops">>}))
    ),
    {ok, _} = application:ensure_all_started(shortwave),
    ?assertEqual(
        #{<<"ok">> => true, <<"agents">> => []}, text(tool(Shim, 3, who, #{channel => <<"ops">>}))
    ).

tool_results_are_pretty_json(_Config) ->
    #{<<"content">> := [#{<<"text">> := Text}]} = tool(ready(), 1, who, #{channel => <<"ops">>}),
    ?assertEqual(<<"{\n  \"agents\": [],\n  \"ok\": true\n}">>, Text).

initialize_declares_the_channel(_Config) ->
    #{<<"result">> := Result} = rpc(shim(), 1, <<"initialize">>, #{
        protocolVersion => <<"2025-11-25">>,
        capabilities => #{},
        clientInfo => #{name => <<"test">>, version => <<"0">>}
    }),
    ?assertMatch(
        #{
            <<"capabilities">> := #{<<"experimental">> := #{<<"claude/channel">> := #{}}},
            <<"instructions">> := <<_, _/binary>>
        },
        Result
    ).

notification(Shim) ->
    receive
        {Shim, {data, {eol, Line}}} -> json:decode(Line)
    after 2000 ->
        error(no_notification)
    end.

a_new_message_rings_the_doorbell_and_stays_in_the_inbox(_Config) ->
    Alpha = ready(),
    #{<<"ok">> := true} = text(tool(Alpha, 1, tune, #{channel => <<"ops">>})),
    #{<<"agents">> := [AlphaName]} = text(tool(Alpha, 2, who, #{channel => <<"ops">>})),
    Beta = ready(),
    #{<<"ok">> := true} = text(tool(Beta, 1, tune, #{channel => <<"ops">>})),
    #{<<"agents">> := Agents} = text(tool(Beta, 2, who, #{channel => <<"ops">>})),
    [BetaName] = Agents -- [AlphaName],
    #{<<"ok">> := true, <<"id">> := Id} =
        text(tool(Beta, 3, send, #{channel => <<"ops">>, type => request, body => <<"ping">>})),
    ?assertEqual(
        #{
            <<"jsonrpc">> => <<"2.0">>,
            <<"method">> => <<"notifications/claude/channel">>,
            <<"params">> => #{
                <<"content">> =>
                    <<"New request from ", BetaName/binary, " on ops (id ", Id/binary,
                        "). Call the inbox tool to read it.">>,
                <<"meta">> => #{
                    <<"from">> => BetaName,
                    <<"type">> => <<"request">>,
                    <<"id">> => Id,
                    <<"channel">> => <<"ops">>
                }
            }
        },
        notification(Alpha)
    ),
    #{<<"messages">> := [#{<<"id">> := Id}]} = text(tool(Alpha, 3, inbox, #{})).

a_direct_message_rings_the_doorbell_too(_Config) ->
    Alpha = ready(),
    #{<<"ok">> := true} = text(tool(Alpha, 1, tune, #{channel => <<"ops">>})),
    #{<<"agents">> := [AlphaName]} = text(tool(Alpha, 2, who, #{channel => <<"ops">>})),
    Beta = ready(),
    #{<<"ok">> := true} = text(tool(Beta, 1, tune, #{channel => <<"ops">>})),
    #{<<"agents">> := Agents} = text(tool(Beta, 2, who, #{channel => <<"ops">>})),
    [BetaName] = Agents -- [AlphaName],
    #{<<"ok">> := true, <<"id">> := Id} =
        text(tool(Beta, 3, send, #{to => AlphaName, type => request, body => <<"ping">>})),
    ?assertEqual(
        #{
            <<"jsonrpc">> => <<"2.0">>,
            <<"method">> => <<"notifications/claude/channel">>,
            <<"params">> => #{
                <<"content">> =>
                    <<"New request from ", BetaName/binary, " to you (id ", Id/binary,
                        "). Call the inbox tool to read it.">>,
                <<"meta">> => #{
                    <<"from">> => BetaName,
                    <<"type">> => <<"request">>,
                    <<"id">> => Id,
                    <<"to">> => AlphaName
                }
            }
        },
        notification(Alpha)
    ).

shim() ->
    shim(?PORT).

shim(HubPort) ->
    Ebin = filename:dirname(code:which(shortwave_app)),
    open_port(
        {spawn_executable, os:find_executable("erl")},
        [
            {args, ["-noshell", "-pa", Ebin, "-eval", "shortwave_shim:main()"]},
            {env, [{"SHORTWAVE_PORT", integer_to_list(HubPort)}]},
            {line, 1 bsl 20},
            binary,
            use_stdio,
            exit_status
        ]
    ).

rpc(Shim, Id, Method, Params) ->
    true = port_command(Shim, [
        json:encode(#{jsonrpc => <<"2.0">>, id => Id, method => Method, params => Params}), $\n
    ]),
    response(Shim, Id).

response(Shim, Id) ->
    receive
        {Shim, {data, {eol, Line}}} ->
            case json:decode(Line) of
                #{<<"id">> := Id} = Response -> Response;
                #{<<"method">> := _} -> response(Shim, Id)
            end
    after 5000 ->
        error(no_answer)
    end.
