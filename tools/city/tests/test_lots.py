"""Report 0032, D-0032-05: no house of the data stands in a road.

The lots of data/geo/build/lots.json (tools/city/lots.py) stay out of the
asphalt of each road of data/geo/build/roads.json: the half width of the road
on each side of its middle line, as the game draws it (GeoData.road_at()). A
lot goes at most INTO_MOST_M into it.
"""

import json
from pathlib import Path

import shapely
from shapely.geometry import LineString, Polygon

ROOT = Path(__file__).resolve().parents[3]
BUILD = ROOT / "data" / "geo" / "build"
INTO_MOST_M = 0.3


def test_no_lot_goes_into_the_asphalt_of_a_road():
    roads = [r for r in json.loads((BUILD / "roads.json").read_text())["roads"] if len(r.get("points", [])) >= 2]
    lines = [LineString([(p[0], p[2]) for p in r["points"]]) for r in roads]
    tree = shapely.STRtree(lines)
    widest = max(float(r["width"]) for r in roads)
    lots = [lot for street in json.loads((BUILD / "lots.json").read_text())["streets"] for lot in street["lots"]]
    assert len(lots) > 1000
    over = []
    for lot in lots:
        poly = Polygon(lot["outline"])
        into = max(((float(roads[i]["width"]) / 2.0 - poly.distance(lines[i]), i)
                    for i in tree.query(poly.buffer(widest / 2.0))), default=(-1.0, -1))
        if into[0] > INTO_MOST_M:
            road = roads[into[1]]
            over.append(f"{lot['id']}: {into[0]:.2f} m into {road['name'] or road['type']} (way {road['id']})")
    assert over == [], f"{len(over)} of {len(lots)} lots go more than {INTO_MOST_M} m into a road: {over[:10]}"
