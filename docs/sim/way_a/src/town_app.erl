-module(town_app).
-behaviour(application).
-behaviour(supervisor).
-export([start/2, stop/1, init/1]).

start(_Type, _Args) ->
    supervisor:start_link({local, town_sup}, ?MODULE, []).

stop(_State) ->
    ok.

init([]) ->
    Children = [
        #{id => town_scene, start => {town_scene, start_link, []}},
        #{id => town_http, start => {town_http, start_link, []}}
    ],
    {ok, {#{strategy => one_for_one, intensity => 3, period => 10}, Children}}.
