"""Plan 0032, Q14: the list of the narrow sidewalks (tools/geo/narrow_walks_list.py)."""

import narrow_walks_list as tool


def _road(number, name, points, walks=()):
    return {"id": number, "name": name, "points": [[x, 0.0, z] for x, z in points], "narrow_walks": [list(w) for w in walks]}


def test_the_parts_of_a_place_and_the_streets_around_it():
    """A street to the east, with a cross street at 20 m and at 80 m. The left
    of its line is the north."""
    street = _road(1, "Phố Thử", [(0.0, 0.0), (50.0, 0.0), (100.0, 0.0)],
                   [("left", 40.0, 46.0, 0.0), ("left", 50.0, 60.0, 1.5), ("left", 85.0, 90.0, 1.0), ("right", 5.0, 9.0, 0.5)])
    street["points"] = [[float(x), 0.0, 0.0] for x in range(0, 101, 4)]
    roads = [street, _road(2, "Lê A", [(20.0, -30.0), (20.0, 0.0), (20.0, 30.0)]), _road(3, "Lê B", [(80.0, 0.0), (80.0, 30.0)]),
             _road(4, "Lê C", [(50.0, 40.0), (60.0, 40.0)])]
    found = tool.rows(roads)
    assert [(p["side"], p["compass"], p["from_m"], p["to_m"], p["length_m"], p["least_m"], p["between"]) for p in found] == [
        ("left", "north", 40.0, 60.0, 16.0, 0.0, ("Lê A", "Lê B")),
        ("left", "north", 85.0, 90.0, 5.0, 1.0, ("Lê B", "the end")),
        ("right", "south", 5.0, 9.0, 4.0, 0.5, ("the start", "Lê A"))]
    assert found[0]["widths"] == {0.0: 6.0, 1.5: 10.0} and (found[0]["x"], found[0]["z"]) == (50.0, 0.0)
    text = tool.table(found)
    assert "3 places on 1 streets: 25 m of sidewalk with less than 2 m, 6 m of them with no sidewalk." in text
    assert "| 1 | north | Lê A – Lê B | 50, 0 | 16 | 0 | 0 m: 6 m, 1.5 m: 10 m |" in text
