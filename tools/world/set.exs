# Builds the files of a set of World with one atlas (as POST /sets with
# "atlas": true) in a clone of World, for tools/world/fetch.py (plan 0033,
# D3 and R3). World has no task for a set (a request to World, in
# docs/world/new-world.md). In the clone:
#
#     mix run PATH/set.exs SET.json DIR LEVEL...
#
# SET.json is a set of World ({"orders": [...], "atlas": true}). DIR gets the
# files of World.Orders.Set.files/2 at each level (HASH/I.LEVEL.glb and
# HASH.LEVEL.MAP.png) and HASH.set.json (the answer of
# World.Orders.Set.place/2). The task prints the hash of the set.
[set_path, dir | levels] = System.argv()
set = set_path |> File.read!() |> JSON.decode!()

fail = fn what, errors ->
  IO.puts(:stderr, "#{what}: #{inspect(errors)}")
  System.halt(1)
end

placed =
  case World.Orders.Set.place(set, "") do
    {:ok, placed} -> placed
    {:error, errors} -> fail.("the set", errors)
  end

hash = placed["set"]

for level <- levels do
  case World.Orders.Set.files(hash, level) do
    {:ok, files} ->
      for {name, bytes} <- files do
        path = Path.join(dir, name)
        File.mkdir_p!(Path.dirname(path))
        File.write!(path, bytes)
      end

    other ->
      fail.("the files at #{level}", other)
  end
end

File.write!(Path.join(dir, "#{hash}.set.json"), JSON.encode!(placed))
IO.puts(hash)
