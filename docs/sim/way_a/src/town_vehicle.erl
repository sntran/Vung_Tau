-module(town_vehicle).
-behaviour(gen_boid).
-export([init/1, handle_act/1]).

%% A vehicle: follow its path on the right side of the road, cruise at its
%% speed, keep its space from the vehicles of its stream (separation with
%% oncoming false), and go to its right before a vehicle of the other
%% stream (dodge with no brake). At the end of its path it starts again.
init(#{at := At, path := Path, group := Group, others := Others, speed := Speed}) ->
    [First, Second | _] = Path,
    Dir = boids_vec:normalize(boids_vec:sub(Second, First)),
    {ok, #{
        pos => At,
        vel => boids_vec:scale(Dir, Speed),
        group => Group,
        max_speed => Speed * 1.2,
        max_force => 6.0,
        perception => 12.0,
        tick => list_to_integer(os:getenv("TOWN_TICK", "100")),
        rules => [
            {follow, 1.0, #{path => Path, ahead => 6.0}},
            {cruise, 0.5, #{speed => Speed}},
            {separation, 1.5, #{radius => 2.0, oncoming => false}},
            {dodge, 3.0, #{groups => Others, brake => false}}
        ],
        state => #{start => First, last => lists:last(Path)}
    }}.

handle_act(Boid = #{pos := Pos, state := #{start := Start, last := Last}}) ->
    counters:add(persistent_term:get(town_steps), 1, 1),
    case boids_vec:dist(Pos, Last) < 8.0 of
        true -> {ok, boids_boid:update(Boid, #{pos => Start})};
        false -> {ok, Boid}
    end.
