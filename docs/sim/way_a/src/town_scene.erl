-module(town_scene).
-behaviour(gen_server).
-export([start_link/0, stats/0, snapshot/0]).
-export([init/1, handle_call/3, handle_cast/2]).

%% The scene of the test: COUNT vehicles on Ba Cu and the roads that cross
%% it, in the two directions of each road, with the rules of plan 0032, D5.
-define(COUNT, 150).

start_link() ->
    gen_server:start_link({local, ?MODULE}, ?MODULE, [], []).

stats() ->
    gen_server:call(?MODULE, stats).

snapshot() ->
    gen_server:call(?MODULE, snapshot).

init([]) ->
    Steps = counters:new(1, [write_concurrency]),
    persistent_term:put(town_steps, Steps),
    Paths = town_data:paths(),
    {ok, World} = boids:start_world(#{cell_size => 12.0}),
    Count = list_to_integer(os:getenv("TOWN_BOIDS", integer_to_list(?COUNT))),
    Groups = lists:usort([G || {G, _} <- Paths]),
    lists:foreach(
        fun(I) ->
            {Group, Path} = lists:nth(1 + I rem length(Paths), Paths),
            Others = Groups -- [Group],
            At = lists:nth(1 + (I * 7) rem length(Path), Path),
            Speed = 7.0 + (I rem 5) * 1.0,
            {ok, _} = gen_boid:start(World, town_vehicle, #{at => At, path => Path, group => Group, others => Others, speed => Speed})
        end,
        lists:seq(0, Count - 1)
    ),
    {ok, #{world => World, count => Count, started => erlang:monotonic_time(millisecond)}}.

handle_call(stats, _From, State = #{count := Count, started := Started}) ->
    Now = erlang:monotonic_time(millisecond),
    {reply, #{boids => Count, steps => counters:get(persistent_term:get(town_steps), 1), ms => Now - Started}, State};
handle_call(snapshot, _From, State = #{world := World}) ->
    {reply, boids:snapshot(World), State}.

handle_cast(_Msg, State) ->
    {noreply, State}.
