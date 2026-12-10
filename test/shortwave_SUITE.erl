-module(shortwave_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, init_per_testcase/2, end_per_testcase/2]).
-export([
    hello_connects_the_agent/1,
    hello_with_a_name_in_use_is_refused/1,
    who_lists_a_tuned_agent/1,
    who_drops_an_untuned_agent/1,
    who_drops_a_disconnected_agent/1,
    a_request_reaches_the_other_agents_on_the_channel/1,
    an_agent_off_the_channel_gets_nothing/1,
    a_direct_request_reaches_only_its_recipient/1,
    a_reply_carries_the_request_id/1,
    a_reply_without_re_is_refused/1,
    inbox_returns_oldest_first_and_empties/1,
    a_message_older_than_the_ttl_is_dropped/1,
    a_send_to_a_full_mailbox_is_refused/1,
    bad_json_is_refused_and_the_connection_stays_open/1,
    an_unknown_op_is_refused_and_the_connection_stays_open/1,
    a_name_is_free_again_after_its_agent_disconnects/1,
    a_channel_send_names_the_agents_whose_mailbox_is_full/1,
    a_direct_send_to_an_unknown_agent_is_refused/1,
    every_op_before_hello_is_refused/1,
    a_second_hello_is_refused/1,
    expired_messages_do_not_count_towards_the_cap/1,
    a_subscribed_agent_gets_an_event_per_message/1,
    an_unsubscribed_agent_gets_no_event/1,
    a_send_without_a_body_is_refused_and_the_connection_stays_open/1,
    a_send_without_a_type_is_refused_and_the_connection_stays_open/1
]).

-define(PORT, 7374).

all() ->
    [
        hello_connects_the_agent,
        hello_with_a_name_in_use_is_refused,
        who_lists_a_tuned_agent,
        who_drops_an_untuned_agent,
        who_drops_a_disconnected_agent,
        a_request_reaches_the_other_agents_on_the_channel,
        an_agent_off_the_channel_gets_nothing,
        a_direct_request_reaches_only_its_recipient,
        a_reply_carries_the_request_id,
        a_reply_without_re_is_refused,
        inbox_returns_oldest_first_and_empties,
        a_message_older_than_the_ttl_is_dropped,
        a_send_to_a_full_mailbox_is_refused,
        bad_json_is_refused_and_the_connection_stays_open,
        an_unknown_op_is_refused_and_the_connection_stays_open,
        a_name_is_free_again_after_its_agent_disconnects,
        a_channel_send_names_the_agents_whose_mailbox_is_full,
        a_direct_send_to_an_unknown_agent_is_refused,
        every_op_before_hello_is_refused,
        a_second_hello_is_refused,
        expired_messages_do_not_count_towards_the_cap,
        a_subscribed_agent_gets_an_event_per_message,
        an_unsubscribed_agent_gets_no_event,
        a_send_without_a_body_is_refused_and_the_connection_stays_open,
        a_send_without_a_type_is_refused_and_the_connection_stays_open
    ].

init_per_testcase(Case, Config) ->
    _ = application:load(shortwave),
    [
        ok = application:set_env(shortwave, Key, Value)
     || {Key, Value} <- [{port, ?PORT} | env(Case)]
    ],
    {ok, _} = application:ensure_all_started(shortwave),
    Config.

end_per_testcase(_Case, _Config) ->
    ok = application:stop(shortwave),
    ok = application:unload(shortwave).

env(a_message_older_than_the_ttl_is_dropped) -> [{ttl_ms, 100}];
env(a_send_to_a_full_mailbox_is_refused) -> [{cap, 2}];
env(a_channel_send_names_the_agents_whose_mailbox_is_full) -> [{cap, 1}];
env(expired_messages_do_not_count_towards_the_cap) -> [{cap, 1}, {ttl_ms, 100}];
env(_Case) -> [].

hello_connects_the_agent(_Config) ->
    Socket = connect(),
    ?assertEqual(#{<<"ok">> => true}, call(Socket, #{op => hello, name => <<"alpha">>})).

hello_with_a_name_in_use_is_refused(_Config) ->
    First = connect(),
    #{<<"ok">> := true} = call(First, #{op => hello, name => <<"alpha">>}),
    Second = connect(),
    ?assertEqual(
        #{<<"ok">> => false, <<"error">> => <<"name_taken">>},
        call(Second, #{op => hello, name => <<"alpha">>})
    ).

who_lists_a_tuned_agent(_Config) ->
    Alpha = hello(<<"alpha">>),
    #{<<"ok">> := true} = call(Alpha, #{op => tune, channel => <<"ops">>}),
    ?assertEqual(
        #{<<"ok">> => true, <<"agents">> => [<<"alpha">>]},
        call(Alpha, #{op => who, channel => <<"ops">>})
    ).

who_drops_an_untuned_agent(_Config) ->
    Alpha = hello(<<"alpha">>),
    #{<<"ok">> := true} = call(Alpha, #{op => tune, channel => <<"ops">>}),
    #{<<"ok">> := true} = call(Alpha, #{op => untune, channel => <<"ops">>}),
    ?assertEqual(
        #{<<"ok">> => true, <<"agents">> => []},
        call(Alpha, #{op => who, channel => <<"ops">>})
    ).

who_drops_a_disconnected_agent(_Config) ->
    Alpha = hello(<<"alpha">>),
    #{<<"ok">> := true} = call(Alpha, #{op => tune, channel => <<"ops">>}),
    Beta = hello(<<"beta">>),
    #{<<"ok">> := true} = call(Beta, #{op => tune, channel => <<"ops">>}),
    ok = gen_tcp:close(Alpha),
    ?assertEqual(
        #{<<"ok">> => true, <<"agents">> => [<<"beta">>]},
        call(Beta, #{op => who, channel => <<"ops">>})
    ).

a_request_reaches_the_other_agents_on_the_channel(_Config) ->
    [Alpha, Beta, Gamma] = [
        tuned(Name, <<"ops">>)
     || Name <- [<<"alpha">>, <<"beta">>, <<"gamma">>]
    ],
    #{<<"ok">> := true, <<"id">> := Id} =
        call(Alpha, #{op => send, channel => <<"ops">>, type => request, body => <<"ping">>}),
    Expected = #{
        <<"id">> => Id,
        <<"from">> => <<"alpha">>,
        <<"channel">> => <<"ops">>,
        <<"type">> => <<"request">>,
        <<"body">> => <<"ping">>
    },
    [
        begin
            #{<<"ok">> := true, <<"messages">> := [Message]} = call(Socket, #{op => inbox}),
            ?assert(is_integer(maps:get(<<"sent_at">>, Message))),
            ?assertEqual(Expected, maps:remove(<<"sent_at">>, Message))
        end
     || Socket <- [Beta, Gamma]
    ],
    ?assertEqual(#{<<"ok">> => true, <<"messages">> => []}, call(Alpha, #{op => inbox})).

an_agent_off_the_channel_gets_nothing(_Config) ->
    Alpha = tuned(<<"alpha">>, <<"ops">>),
    Delta = tuned(<<"delta">>, <<"dev">>),
    #{<<"ok">> := true} = call(Alpha, #{
        op => send, channel => <<"ops">>, type => request, body => <<"ping">>
    }),
    ?assertEqual(#{<<"ok">> => true, <<"messages">> => []}, call(Delta, #{op => inbox})).

a_direct_request_reaches_only_its_recipient(_Config) ->
    [Alpha, Beta, Gamma] = [
        tuned(Name, <<"ops">>)
     || Name <- [<<"alpha">>, <<"beta">>, <<"gamma">>]
    ],
    #{<<"ok">> := true, <<"id">> := Id} =
        call(Alpha, #{op => send, to => <<"beta">>, type => request, body => <<"ping">>}),
    #{<<"ok">> := true, <<"messages">> := [Message]} = call(Beta, #{op => inbox}),
    ?assertEqual(
        #{
            <<"id">> => Id,
            <<"from">> => <<"alpha">>,
            <<"to">> => <<"beta">>,
            <<"type">> => <<"request">>,
            <<"body">> => <<"ping">>
        },
        maps:remove(<<"sent_at">>, Message)
    ),
    ?assertEqual(#{<<"ok">> => true, <<"messages">> => []}, call(Gamma, #{op => inbox})).

a_reply_carries_the_request_id(_Config) ->
    Alpha = hello(<<"alpha">>),
    Beta = hello(<<"beta">>),
    #{<<"ok">> := true, <<"id">> := RequestId} =
        call(Alpha, #{op => send, to => <<"beta">>, type => request, body => <<"ping">>}),
    #{<<"ok">> := true, <<"id">> := ReplyId} =
        call(Beta, #{
            op => send, to => <<"alpha">>, type => reply, re => RequestId, body => <<"pong">>
        }),
    #{<<"ok">> := true, <<"messages">> := [Message]} = call(Alpha, #{op => inbox}),
    ?assertEqual(
        #{
            <<"id">> => ReplyId,
            <<"from">> => <<"beta">>,
            <<"to">> => <<"alpha">>,
            <<"type">> => <<"reply">>,
            <<"re">> => RequestId,
            <<"body">> => <<"pong">>
        },
        maps:remove(<<"sent_at">>, Message)
    ).

a_reply_without_re_is_refused(_Config) ->
    Alpha = hello(<<"alpha">>),
    _Beta = hello(<<"beta">>),
    ?assertEqual(
        #{<<"ok">> => false, <<"error">> => <<"missing_re">>},
        call(Alpha, #{op => send, to => <<"beta">>, type => reply, body => <<"pong">>})
    ).

a_send_without_a_body_is_refused_and_the_connection_stays_open(_Config) ->
    Alpha = hello(<<"alpha">>),
    ?assertEqual(
        #{<<"ok">> => false, <<"error">> => <<"missing_body">>},
        call(Alpha, #{op => send, channel => <<"ops">>, type => request})
    ),
    ?assertEqual(#{<<"ok">> => true}, call(Alpha, #{op => tune, channel => <<"ops">>})).

a_send_without_a_type_is_refused_and_the_connection_stays_open(_Config) ->
    Alpha = hello(<<"alpha">>),
    ?assertEqual(
        #{<<"ok">> => false, <<"error">> => <<"missing_type">>},
        call(Alpha, #{op => send, channel => <<"ops">>, body => <<"ping">>})
    ),
    ?assertEqual(#{<<"ok">> => true}, call(Alpha, #{op => tune, channel => <<"ops">>})).

inbox_returns_oldest_first_and_empties(_Config) ->
    Alpha = hello(<<"alpha">>),
    Beta = hello(<<"beta">>),
    [
        #{<<"ok">> := true} = call(Alpha, #{
            op => send, to => <<"beta">>, type => request, body => Body
        })
     || Body <- [<<"one">>, <<"two">>]
    ],
    #{<<"ok">> := true, <<"messages">> := Messages} = call(Beta, #{op => inbox}),
    ?assertEqual([<<"one">>, <<"two">>], [maps:get(<<"body">>, Message) || Message <- Messages]),
    ?assertEqual(#{<<"ok">> => true, <<"messages">> => []}, call(Beta, #{op => inbox})).

a_message_older_than_the_ttl_is_dropped(_Config) ->
    Alpha = hello(<<"alpha">>),
    Beta = hello(<<"beta">>),
    #{<<"ok">> := true} = call(Alpha, #{
        op => send, to => <<"beta">>, type => request, body => <<"ping">>
    }),
    timer:sleep(200),
    ?assertEqual(#{<<"ok">> => true, <<"messages">> => []}, call(Beta, #{op => inbox})).

a_send_to_a_full_mailbox_is_refused(_Config) ->
    Alpha = hello(<<"alpha">>),
    Beta = hello(<<"beta">>),
    [
        #{<<"ok">> := true} = call(Alpha, #{
            op => send, to => <<"beta">>, type => request, body => Body
        })
     || Body <- [<<"one">>, <<"two">>]
    ],
    ?assertEqual(
        #{<<"ok">> => false, <<"error">> => <<"mailbox_full">>},
        call(Alpha, #{op => send, to => <<"beta">>, type => request, body => <<"three">>})
    ),
    #{<<"ok">> := true, <<"messages">> := Messages} = call(Beta, #{op => inbox}),
    ?assertEqual([<<"one">>, <<"two">>], [maps:get(<<"body">>, Message) || Message <- Messages]).

bad_json_is_refused_and_the_connection_stays_open(_Config) ->
    Socket = connect(),
    ?assertEqual(#{<<"ok">> => false, <<"error">> => <<"bad_json">>}, raw(Socket, <<"{not json">>)),
    ?assertEqual(#{<<"ok">> => true}, call(Socket, #{op => hello, name => <<"alpha">>})).

an_unknown_op_is_refused_and_the_connection_stays_open(_Config) ->
    Socket = connect(),
    ?assertEqual(
        #{<<"ok">> => false, <<"error">> => <<"unknown_op">>}, call(Socket, #{op => dance})
    ),
    ?assertEqual(#{<<"ok">> => true}, call(Socket, #{op => hello, name => <<"alpha">>})).

a_name_is_free_again_after_its_agent_disconnects(_Config) ->
    ok = gen_tcp:close(hello(<<"alpha">>)),
    ?assertEqual(#{<<"ok">> => true}, call(connect(), #{op => hello, name => <<"alpha">>})).

a_channel_send_names_the_agents_whose_mailbox_is_full(_Config) ->
    [Alpha, Beta, Gamma] = [
        tuned(Name, <<"ops">>)
     || Name <- [<<"alpha">>, <<"beta">>, <<"gamma">>]
    ],
    #{<<"ok">> := true} = call(Alpha, #{
        op => send, to => <<"beta">>, type => request, body => <<"fill">>
    }),
    #{<<"ok">> := true, <<"full">> := Full} =
        call(Alpha, #{op => send, channel => <<"ops">>, type => request, body => <<"ping">>}),
    ?assertEqual([<<"beta">>], Full),
    #{<<"ok">> := true, <<"messages">> := ForGamma} = call(Gamma, #{op => inbox}),
    ?assertEqual([<<"ping">>], [maps:get(<<"body">>, Message) || Message <- ForGamma]),
    #{<<"ok">> := true, <<"messages">> := ForBeta} = call(Beta, #{op => inbox}),
    ?assertEqual([<<"fill">>], [maps:get(<<"body">>, Message) || Message <- ForBeta]).

a_direct_send_to_an_unknown_agent_is_refused(_Config) ->
    Alpha = hello(<<"alpha">>),
    ?assertEqual(
        #{<<"ok">> => false, <<"error">> => <<"unknown_agent">>},
        call(Alpha, #{op => send, to => <<"nobody">>, type => request, body => <<"ping">>})
    ),
    ?assertEqual(#{<<"ok">> => true, <<"messages">> => []}, call(Alpha, #{op => inbox})).

every_op_before_hello_is_refused(_Config) ->
    Socket = connect(),
    Requests = [
        #{op => tune, channel => <<"ops">>},
        #{op => untune, channel => <<"ops">>},
        #{op => who, channel => <<"ops">>},
        #{op => send, channel => <<"ops">>, type => request, body => <<"ping">>},
        #{op => inbox}
    ],
    ?assertEqual(
        lists:duplicate(5, #{<<"ok">> => false, <<"error">> => <<"hello_first">>}),
        [call(Socket, Request) || Request <- Requests]
    ).

a_second_hello_is_refused(_Config) ->
    Alpha = hello(<<"alpha">>),
    ?assertEqual(
        #{<<"ok">> => false, <<"error">> => <<"already_named">>},
        call(Alpha, #{op => hello, name => <<"beta">>})
    ),
    ?assertEqual(#{<<"ok">> => true}, call(connect(), #{op => hello, name => <<"beta">>})).

expired_messages_do_not_count_towards_the_cap(_Config) ->
    Alpha = hello(<<"alpha">>),
    Beta = hello(<<"beta">>),
    #{<<"ok">> := true} = call(Alpha, #{
        op => send, to => <<"beta">>, type => request, body => <<"old">>
    }),
    timer:sleep(200),
    #{<<"ok">> := true} = call(Alpha, #{
        op => send, to => <<"beta">>, type => request, body => <<"new">>
    }),
    #{<<"ok">> := true, <<"messages">> := Messages} = call(Beta, #{op => inbox}),
    ?assertEqual([<<"new">>], [maps:get(<<"body">>, Message) || Message <- Messages]).

a_subscribed_agent_gets_an_event_per_message(_Config) ->
    Alpha = hello(<<"alpha">>),
    Beta = hello(<<"beta">>),
    ?assertEqual(#{<<"ok">> => true}, call(Beta, #{op => subscribe})),
    #{<<"ok">> := true, <<"id">> := Id} =
        call(Alpha, #{op => send, to => <<"beta">>, type => request, body => <<"ping">>}),
    #{<<"event">> := <<"message">>, <<"message">> := Message} = next_line(Beta),
    ?assertEqual(
        #{
            <<"id">> => Id,
            <<"from">> => <<"alpha">>,
            <<"to">> => <<"beta">>,
            <<"type">> => <<"request">>,
            <<"body">> => <<"ping">>
        },
        maps:remove(<<"sent_at">>, Message)
    ).

an_unsubscribed_agent_gets_no_event(_Config) ->
    Alpha = hello(<<"alpha">>),
    Beta = hello(<<"beta">>),
    #{<<"ok">> := true} = call(Alpha, #{
        op => send, to => <<"beta">>, type => request, body => <<"ping">>
    }),
    ?assertEqual({error, timeout}, gen_tcp:recv(Beta, 0, 200)).

tuned(Name, Channel) ->
    Socket = hello(Name),
    #{<<"ok">> := true} = call(Socket, #{op => tune, channel => Channel}),
    Socket.

hello(Name) ->
    Socket = connect(),
    #{<<"ok">> := true} = call(Socket, #{op => hello, name => Name}),
    Socket.

connect() ->
    {ok, Socket} = gen_tcp:connect({127, 0, 0, 1}, ?PORT, [binary, {packet, line}, {active, false}]),
    Socket.

call(Socket, Request) ->
    raw(Socket, json:encode(Request)).

next_line(Socket) ->
    {ok, Line} = gen_tcp:recv(Socket, 0, 1000),
    json:decode(string:trim(Line)).

raw(Socket, Bytes) ->
    ok = gen_tcp:send(Socket, [Bytes, $\n]),
    {ok, Line} = gen_tcp:recv(Socket, 0, 1000),
    json:decode(string:trim(Line)).
