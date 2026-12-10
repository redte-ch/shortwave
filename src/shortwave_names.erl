-module(shortwave_names).

-behaviour(gen_server).

-export([start_link/0, claim/2, names_of/1, mailbox_of/1]).
-export([init/1, handle_call/3, handle_cast/2, handle_info/2]).

start_link() ->
    gen_server:start_link({local, ?MODULE}, ?MODULE, [], []).

claim(Name, Pid) ->
    gen_server:call(?MODULE, {claim, Name, Pid}).

names_of(Pids) ->
    gen_server:call(?MODULE, {names_of, Pids}).

mailbox_of(Name) ->
    gen_server:call(?MODULE, {mailbox_of, Name}).

init([]) ->
    {ok, #{}}.

handle_call({names_of, Pids}, _From, Names) ->
    {reply, lists:sort([Name || Name := Pid <- Names, lists:member(Pid, Pids)]), Names};
handle_call({mailbox_of, Name}, _From, Names) ->
    {reply, maps:find(Name, Names), Names};
handle_call({claim, Name, Pid}, _From, Names) ->
    case Names of
        #{Name := Holder} ->
            case is_process_alive(Holder) of
                true -> {reply, {taken, Holder}, Names};
                false -> {reply, ok, hold(Name, Pid, Names)}
            end;
        #{} ->
            {reply, ok, hold(Name, Pid, Names)}
    end.

handle_cast(_Request, Names) ->
    {noreply, Names}.

handle_info({'DOWN', _Ref, process, Pid, _Reason}, Names) ->
    {noreply, maps:filter(fun(_Name, Holder) -> Holder =/= Pid end, Names)}.

hold(Name, Pid, Names) ->
    _ = monitor(process, Pid),
    Names#{Name => Pid}.
