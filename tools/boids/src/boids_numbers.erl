-module(boids_numbers).
-moduledoc """
Plan 0032, R3: the numbers of the library boids for the unit tests of its
port in `scripts/boids/`.

The application writes the JSON file of the variable BOIDS_NUMBERS_OUT and
stops the VM: BEAM.com runs a Mix project with a git dependency as a
release, with no main/1. `main([Out])` writes the file `Out`.

The file has cases. Each case has the inputs of a
function of the library and its result: the functions of `boids_vec`, the
rules of `boids_steer`, and `reach/1`, `perceive/3`, `force/3` and `step/4`
of `boids_boid`. The inputs come from a generator with a fixed seed, so two
runs write the same file. No case calls a function that uses the random
generator of the library (a neighbor at the position of a boid, wander/4 with
no point): the port has its own generator.
""".

-behaviour(application).
-export([main/1, start/2, stop/1]).

-define(CASES, 30).

start(_Type, _Args) ->
    {ok, spawn_link(fun() -> run(os:getenv("BOIDS_NUMBERS_OUT")) end)}.

stop(_State) -> ok.

run(false) ->
    io:format(standard_error, "boids_numbers: BOIDS_NUMBERS_OUT has no path~n", []),
    erlang:halt(1);
run(Out) ->
    try main([Out]) of
        ok -> erlang:halt(0)
    catch
        Class:Reason:Stack ->
            io:format(standard_error, "boids_numbers: ~p:~p~n~p~n", [Class, Reason, Stack]),
            erlang:halt(1)
    end.

main([Out]) ->
    rand:seed(exsss, {32, 2019, 17}),
    Doc = #{
        library => <<"https://github.com/sntran/boids e0f78a65c7715cfc21866498f07d5dab5b6744c7">>,
        vec => vec_cases(),
        steer => steer_cases(),
        reach => [reach_case() || _ <- lists:seq(1, ?CASES)],
        perceive => [perceive_case() || _ <- lists:seq(1, ?CASES)],
        force => [force_case() || _ <- lists:seq(1, 3 * ?CASES)],
        step => [step_case() || _ <- lists:seq(1, 4 * ?CASES)]
    },
    ok = file:write_file(Out, [json:encode(j(Doc)), $\n]),
    io:format("boids_numbers: wrote ~s~n", [Out]).

%% --- boids_vec --------------------------------------------------------

vec_cases() ->
    V = fun(F, Args) -> #{fn => F, args => Args, out => apply(boids_vec, F, Args)} end,
    [
        V(normalize, [{3.0, 4.0}]),
        V(normalize, [{0.0, 0.0}]),
        V(normalize, [{-0.001, 2.0}]),
        V(set_norm, [{3.0, 4.0}, 2.0]),
        V(set_norm, [{0.0, 0.0}, 5.0]),
        V(limit, [{3.0, 4.0}, 2.0]),
        V(limit, [{1.0, 1.0}, 5.0]),
        V(lerp, [{0.0, 0.0}, {10.0, -4.0}, 0.3]),
        V(orthogonal, [{3.0, 4.0}]),
        V(orthogonal, [{0.0, 0.0}]),
        V(dist, [{1.0, 2.0}, {-3.0, 5.0}]),
        V(dist2, [{1.0, 2.0}, {-3.0, 5.0}]),
        V(dot, [{1.5, -2.0}, {4.0, 0.25}]),
        V(wrap, [{12.5, -3.0}, {0.0, 0.0}, {10.0, 10.0}]),
        V(wrap, [{-0.5, 25.0}, {-5.0, 0.0}, {5.0, 20.0}]),
        V(wrap, [{3.0, 4.0}, {0.0, 0.0}, {10.0, 10.0}]),
        V(shortest, [{8.0, -7.0}, {0.0, 0.0}, {10.0, 10.0}]),
        V(shortest, [{2.0, -3.0}, {0.0, 0.0}, {10.0, 10.0}])
    ] ++ [V(F, [vec(10.0)]) || F <- [normalize, orthogonal], _ <- lists:seq(1, 5)].

%% --- boids_steer ------------------------------------------------------

steer_cases() ->
    lists:append([steer_round() || _ <- lists:seq(1, ?CASES)]).

steer_round() ->
    B = boid_map(false),
    Bb = boid_map(true),
    Ns = neighbors(maps:get(pos, B), others(rand:uniform(7) - 1, maps:get(pos, B), false)),
    Nb = neighbors(maps:get(pos, Bb), others(rand:uniform(7) - 1, maps:get(pos, Bb), true)),
    Own = boids_body:radius(Bb),
    S = fun(F, Boid, Args) -> #{fn => F, boid => Boid, args => Args, out => apply(boids_steer, F, [Boid | Args])} end,
    Target = near(maps:get(pos, B), 20.0),
    Path = path(maps:get(pos, B)),
    Obstacles = [#{pos => near(maps:get(pos, B), 12.0), radius => u(0.5, 3.0)} || _ <- lists:seq(1, rand:uniform(5) - 1)],
    Inside = [#{pos => boids_vec:add(maps:get(pos, B), vec(0.5)), radius => 2.0}],
    [
        S(heading, B, []),
        S(seek, B, [Target]),
        S(flee, B, [Target]),
        S(arrive, B, [Target, u(2.0, 30.0)]),
        S(pursue, B, [Target, vec(6.0), max_time()]),
        S(evade, B, [Target, vec(6.0), max_time()]),
        S(wander, B, [boids_vec:normalize(vec(1.0)), u(1.0, 3.0), u(0.5, 2.0)]),
        S(separation, B, [Ns]),
        S(separation, Bb, [Nb, Own, reach()]),
        S(alignment, B, [Ns]),
        S(cohesion, B, [Ns]),
        S(avoid, B, [Obstacles, u(2.0, 15.0), u(0.2, 2.0)]),
        S(avoid, B, [Inside, u(2.0, 15.0), u(0.2, 2.0)]),
        S(contain, B, [{{-20.0, -20.0}, {20.0, 20.0}}, u(1.0, 15.0)]),
        S(follow, B, [Path, u(1.0, 8.0), u(0.0, 1.0), rand:uniform() < 0.5]),
        S(cruise, B, [u(0.0, 12.0)]),
        S(leader, B, [Target, vec(6.0), u(1.0, 5.0), u(2.0, 10.0)]),
        S(dodge, B, [Ns, u(0.5, 3.0), u(0.5, 3.0), rand:uniform() < 0.5]),
        S(dodge, Bb, [Nb, u(0.5, 3.0), u(0.5, 3.0), rand:uniform() < 0.5, Own]),
        S(flow, B, [case rand:uniform(4) of 1 -> {0.0, 0.0}; _ -> vec(3.0) end]),
        S(walls, B, [[near(maps:get(pos, B), 4.0) || _ <- lists:seq(1, rand:uniform(6) - 1)], u(1.0, 5.0)])
    ].

%% --- boids_boid -------------------------------------------------------

reach_case() ->
    Opts = boid_opts(),
    #{boid => Opts, out => boids_boid:reach(boids_boid:new(Opts))}.

perceive_case() ->
    Opts0 = boid_opts(),
    Opts = Opts0#{fov => u(0.5, 6.4), max_neighbors => case rand:uniform(3) of 1 -> infinity; _ -> rand:uniform(5) end},
    Boid = boids_boid:new(Opts),
    Self = #{id => maps:get(id, Opts), pos => maps:get(pos, Opts), vel => maps:get(vel, Opts), group => vehicle,
        data => undefined, offset => {0.0, 0.0}, dist => 0.0},
    Near = lists:sort(fun by_dist/2, [Self | neighbors(maps:get(pos, Opts), others(rand:uniform(8) - 1, maps:get(pos, Opts), false))]),
    Seen = boids_boid:perceive(Boid, Near, #{}),
    #{boid => Opts, near => Near, out => [Id || #{id := Id} <- Seen]}.

force_case() ->
    {Opts, Ns, Seen} = scene(),
    {Force, _} = boids_boid:force(boids_boid:new(Opts), Ns, Seen),
    #{boid => Opts, neighbors => Ns, seen => Seen, out => Force}.

step_case() ->
    {Opts, Ns, Seen} = scene(),
    Dt = u(0.05, 0.25),
    #{pos := Pos, vel := Vel} = boids_boid:step(boids_boid:new(Opts), Ns, Seen, Dt),
    #{boid => Opts, neighbors => Ns, seen => Seen, dt => Dt, out => #{pos => Pos, vel => Vel}}.

%% A boid with rules of the traffic and the walkers (plan 0032, D5 and
%% D10), its neighbors, and what it sees.
scene() ->
    Opts0 = boid_opts(),
    Pos = maps:get(pos, Opts0),
    Ns = neighbors(Pos, others(rand:uniform(8) - 1, Pos, rand:uniform() < 0.5)),
    Ids = [Id || #{id := Id} <- Ns],
    Rules = [rule(Pick, Pos, Ids) || Pick <- pick_rules()],
    Combine = case rand:uniform(3) of 1 -> priority; _ -> sum end,
    Body = case rand:uniform(2) of 1 -> #{}; _ -> #{body => #{radius => u(0.3, 1.0), bottom => 0.0, top => u(1.0, 1.8)}} end,
    Min = case rand:uniform(3) of 1 -> u(0.5, 2.0); _ -> 0.0 end,
    Opts = maps:merge(Opts0#{rules => Rules, combine => Combine, min_speed => Min}, Body),
    Seen0 =
        case rand:uniform(2) of
            1 -> #{};
            _ -> #{obstacles => [#{pos => near(Pos, 10.0), radius => u(0.5, 2.5)} || _ <- lists:seq(1, rand:uniform(3))]}
        end,
    Seen =
        case rand:uniform(4) of
            1 -> Seen0#{bounds => {{-60.0, -60.0}, {60.0, 60.0}}, wrap => true};
            _ -> Seen0
        end,
    {Opts, Ns, Seen}.

pick_rules() ->
    All = [separation, alignment, cohesion, seek, flee, arrive, pursue, evade, avoid, contain, follow, cruise, leader, dodge, flow],
    [R || R <- All, rand:uniform() < 0.4] ++ [follow || rand:uniform() < 0.5].

rule(separation, _Pos, _Ids) -> {separation, w(), opts([{radius, u(1.0, 4.0)}, {oncoming, rand:uniform() < 0.5}, {groups, groups()}])};
rule(alignment, _Pos, _Ids) -> {alignment, w(), opts([{radius, u(2.0, 8.0)}, {groups, groups()}])};
rule(cohesion, _Pos, _Ids) -> {cohesion, w(), opts([{radius, u(2.0, 10.0)}])};
rule(seek, Pos, _Ids) -> {seek, w(), #{target => near(Pos, 30.0)}};
rule(flee, _Pos, _Ids) -> {flee, w(), opts([{radius, u(2.0, 10.0)}], #{target => {group, walker}})};
rule(arrive, Pos, Ids) -> {arrive, w(), opts([{slow_radius, u(2.0, 8.0)}], #{target => target(Pos, Ids)})};
rule(pursue, Pos, Ids) -> {pursue, w(), opts([{max_time, u(0.2, 2.0)}], #{target => target(Pos, Ids)})};
rule(evade, Pos, Ids) -> {evade, w(), opts([{radius, u(3.0, 12.0)}, {max_time, u(0.2, 2.0)}], #{target => target(Pos, Ids)})};
rule(avoid, _Pos, _Ids) -> {avoid, w(), opts([{lookahead, u(0.5, 2.0)}, {clearance, u(0.2, 1.5)}])};
rule(contain, _Pos, _Ids) -> {contain, w(), opts([{bounds, {{-30.0, -30.0}, {30.0, 30.0}}}, {margin, u(2.0, 8.0)}])};
rule(follow, Pos, _Ids) -> {{follow, rand:uniform(1000)}, w(), opts([{ahead, u(1.0, 6.0)}, {predict, u(0.0, 1.0)}, {loop, rand:uniform() < 0.3}], #{path => path(Pos)})};
rule(cruise, _Pos, _Ids) -> {cruise, w(), opts([{speed, u(2.0, 10.0)}])};
rule(leader, Pos, Ids) -> {leader, w(), opts([{distance, u(1.0, 4.0)}, {slow_radius, u(2.0, 6.0)}], #{target => target(Pos, Ids)})};
rule(dodge, _Pos, _Ids) -> {dodge, w(), opts([{radius, u(0.5, 3.0)}, {horizon, u(0.5, 3.0)}, {groups, groups()}, {brake, rand:uniform() < 0.5}])};
rule(flow, _Pos, _Ids) -> {flow, w(), opts([{predict, u(0.0, 1.0)}], #{field => vec(2.0)})}.

%% Some of the options, each with a chance of one half, and the necessary
%% options of the rule (Base).
opts(Pairs) -> opts(Pairs, #{}).
opts(Pairs, Base) -> maps:merge(Base, maps:from_list([P || P <- Pairs, rand:uniform() < 0.5])).

target(Pos, []) -> near(Pos, 20.0);
target(Pos, Ids) ->
    case rand:uniform(3) of
        1 -> near(Pos, 20.0);
        2 -> {boid, lists:nth(rand:uniform(length(Ids)), Ids)};
        3 -> {boid, missing}
    end.

groups() ->
    case rand:uniform(3) of
        1 -> all;
        2 -> same;
        3 -> [vehicle]
    end.

boid_opts() ->
    #{
        id => rand:uniform(1000000),
        pos => vec(50.0),
        vel => vec(8.0),
        group => vehicle,
        max_speed => u(4.0, 12.0),
        max_force => u(3.0, 10.0),
        mass => u(0.5, 2.0),
        perception => u(6.0, 16.0)
    }.

boid_map(false) -> #{pos => vec(50.0), vel => vec(8.0), max_speed => u(4.0, 12.0)};
boid_map(true) -> (boid_map(false))#{body => #{radius => u(0.3, 1.2), bottom => 0.0, top => u(1.0, 2.0)}}.

%% Other boids near a position: {Pos, Vel, Group, Body}. With bodies, some
%% have a body that blocks, and some are above the ground (no height in
%% common with a boid on the ground).
others(N, Pos, Bodies) ->
    [
        {near(Pos, 12.0), vec(8.0), case rand:uniform(3) of 1 -> walker; _ -> vehicle end, body(Bodies)}
     || _ <- lists:seq(1, N)
    ].

body(false) -> none;
body(true) ->
    case rand:uniform(4) of
        1 -> none;
        2 -> #{radius => u(0.3, 1.2), bottom => 3.0, top => 4.0, blocked => false};
        _ -> #{radius => u(0.3, 1.2), bottom => 0.0, top => u(1.0, 2.0), blocked => rand:uniform() < 0.5}
    end.

%% The neighbors as boids_space gives them: the nearest first.
neighbors(Pos, Others) ->
    Ns = [
        neighbor(Pos, At, Vel, Group, Body)
     || {At, Vel, Group, Body} <- Others, boids_vec:dist(Pos, At) > 0.05
    ],
    lists:sort(fun by_dist/2, Ns).

neighbor(Pos, At, Vel, Group, Body) ->
    Offset = boids_vec:sub(At, Pos),
    N = #{id => rand:uniform(1000000), pos => At, vel => Vel, group => Group, data => undefined, offset => Offset, dist => boids_vec:norm(Offset)},
    case Body of
        none -> N;
        _ -> N#{body => boids_body:body(Body)}
    end.

by_dist(#{dist := A}, #{dist := B}) -> A =< B.

path(Pos) ->
    [near(Pos, 25.0) || _ <- lists:seq(1, 1 + rand:uniform(5))].

reach() ->
    case rand:uniform(3) of
        1 -> infinity;
        _ -> u(0.5, 5.0)
    end.

max_time() ->
    case rand:uniform(3) of
        1 -> infinity;
        _ -> u(0.1, 3.0)
    end.

w() -> u(0.2, 2.0).
u(Lo, Hi) -> Lo + rand:uniform() * (Hi - Lo).
vec(Size) -> {u(-Size, Size), u(-Size, Size)}.
near({X, Y}, Size) -> {X + u(-Size, Size), Y + u(-Size, Size)}.

%% --- JSON -------------------------------------------------------------

%% A vector is a list of two numbers, a target {boid, Id} or {group, G} is
%% an object, and a rule is {"name", "id", "weight", "opts"} ("id" for a
%% name {follow, Id}). Atoms are strings, and infinity is "infinity".
j(true) -> true;
j(false) -> false;
j(undefined) -> null;
j(A) when is_atom(A) -> atom_to_binary(A);
j(B) when is_binary(B) -> B;
j(N) when is_number(N) -> N;
j({X, Y}) when is_number(X), is_number(Y) -> [X, Y];
j({boid, Id}) -> #{<<"boid">> => j(Id)};
j({group, G}) -> #{<<"group">> => j(G)};
j({{Name, Id}, W, Opts}) when is_atom(Name), is_number(W) -> #{<<"name">> => j(Name), <<"id">> => j(Id), <<"weight">> => W, <<"opts">> => j(Opts)};
j({Name, W, Opts}) when is_atom(Name), is_number(W) -> #{<<"name">> => j(Name), <<"weight">> => W, <<"opts">> => j(Opts)};
j({A, B}) when is_tuple(A), is_tuple(B) -> [j(A), j(B)];
j(M) when is_map(M) -> maps:from_list([{atom_to_binary(K), j(V)} || {K, V} <- maps:to_list(M)]);
j(L) when is_list(L) -> [j(X) || X <- L].
