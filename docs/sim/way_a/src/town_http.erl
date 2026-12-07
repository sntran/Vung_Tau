-module(town_http).
-export([start_link/0, init/1]).

%% A small HTTP/1.1 server on PORT (4000 by default), with keep-alive:
%% GET /stats gives JSON, GET /snapshot gives the positions and the
%% velocities of the boids (4 floats of 32 bits for each boid). The game
%% and the page of the test read them.
start_link() ->
    proc_lib:start_link(?MODULE, init, [self()]).

init(Parent) ->
    Port = list_to_integer(os:getenv("PORT", "4000")),
    {ok, Listen} = gen_tcp:listen(Port, [binary, {active, false}, {reuseaddr, true}, {packet, raw}, {nodelay, true}]),
    proc_lib:init_ack(Parent, {ok, self()}),
    accept(Listen).

accept(Listen) ->
    {ok, Socket} = gen_tcp:accept(Listen),
    Pid = spawn(fun() -> receive go -> serve(Socket, <<>>) end end),
    ok = gen_tcp:controlling_process(Socket, Pid),
    Pid ! go,
    accept(Listen).

serve(Socket, Buffer) ->
    case binary:split(Buffer, <<"\r\n\r\n">>) of
        [Head, Rest] ->
            [Line | _] = binary:split(Head, <<"\r\n">>),
            [_Method, Path | _] = binary:split(Line, <<" ">>, [global]),
            {Type, Body} = answer(Path),
            Reply = [<<"HTTP/1.1 200 OK\r\nContent-Type: ">>, Type, <<"\r\nAccess-Control-Allow-Origin: *\r\nContent-Length: ">>,
                integer_to_binary(iolist_size(Body)), <<"\r\n\r\n">>, Body],
            ok = gen_tcp:send(Socket, Reply),
            serve(Socket, Rest);
        [_] ->
            case gen_tcp:recv(Socket, 0) of
                {ok, Data} -> serve(Socket, <<Buffer/binary, Data/binary>>);
                {error, _} -> gen_tcp:close(Socket)
            end
    end.

answer(<<"/stats">>) ->
    #{boids := Boids, steps := Steps, ms := Ms} = town_scene:stats(),
    {<<"application/json">>, iolist_to_binary(io_lib:format("{\"boids\":~b,\"steps\":~b,\"ms\":~b}", [Boids, Steps, Ms]))};
answer(<<"/snapshot">>) ->
    Rows = town_scene:snapshot(),
    {<<"application/octet-stream">>, [row(Row) || Row <- Rows]};
answer(_) ->
    {<<"text/plain">>, <<"town">>}.

%% An entry of boids_space.
row(#{pos := {X, Z}, vel := {VX, VZ}}) ->
    <<X:32/float-little, Z:32/float-little, VX:32/float-little, VZ:32/float-little>>.
