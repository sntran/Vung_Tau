#!/usr/bin/env python3
"""Builds data/geo/build/ from data/geo/raw/ (plan 0005, R4 to R8c).

Usage:
  python tools/geo/build.py                Build from data/geo/raw/ to data/geo/build/.
  python tools/geo/build.py --raw DIR --out DIR --geo DIR
                                           Use other folders (the tests do this).

The workspace can run this script: it needs no download.
"""

import argparse
import dataclasses
import math
import datetime
import shutil
import sys
import time
from types import SimpleNamespace
from pathlib import Path

import numpy as np
import shapely
import shapely.ops
from scipy import ndimage
from shapely.geometry import Polygon

sys.path.insert(0, str(Path(__file__).resolve().parent))

from geodata import visibility, blocks as blocks_module  # noqa: E402
from geodata import anchors as anchors_module  # noqa: E402
from geodata import clearings, coast, homestay, landcover, landmarks, mapdraw, osm, roads as roads_module, terrain  # noqa: E402
from geodata import roadworks as roadworks_module, routes as routes_module, sea as sea_module, seafloor  # noqa: E402
from geodata import narrow_walks, road_ground, road_steps, roadside, street_lines, town_lots, trees as trees_module  # noqa: E402
from geodata import bareearth, groundreport, inland_water, mainland, showcase as showcase_module  # noqa: E402
from geodata.config import BUILD, GEO, RAW, ROOT, Config, load_json, write_json  # noqa: E402
from geodata.projection import Projection, map_to_game  # noqa: E402

ROAD_POINT_STEP_M = 4.0
WOOD_TAGS = {("natural", "wood"), ("landuse", "forest"), ("natural", "scrub")}
SEA_ROCK_TAGS = {"rock", "reef", "bare_rock"}
# Bare rock on the land that does not rise in the sea (report 0005, D-0005-03):
# scree areas, and cliff lines with CLIFF_ROCK_M on each side.
LAND_ROCK_TAGS = {"scree"}
CLIFF_ROCK_M = 6.0
# tide.py, buildings.py, lidar.py (plan 0009, R1, R5a, R5c), footprints.py, and
# photos.py (the street photos, plan 0009, R5e) write these files before build.py
# runs. build.py keeps them.
TIDE_FILES = ("tide.json", "tide_report.md", "buildings_report.md", "buildings_r5d.json", "buildings_all.png",
              "buildings_2019.png", "buildings_out.png", "buildings_no_outline.png", "buildings_unseen.png",
              "lidar_report.md", "lidar_seafloor.png", "lidar_tracks.json", "footprints.json", "photos_report.md",
              "photos_map.png", "lots.json", "street_poles.json")
BUILT_LANDUSE = {"residential", "commercial", "retail", "industrial", "construction", "military", "religious"}
# A place where the roads cover more than this part of the ground (in a
# Gaussian of TOWN_ROAD_SIGMA_M) is town.
TOWN_ROAD_COVER = 0.12
TOWN_ROAD_SIGMA_M = 40.0
# A land polygon smaller than this is a small island (for example Hòn Bà).
ISLAND_MAX_M2 = 1_000_000.0
# The DEM shows an island a little larger than the OSM coastline.
ISLAND_MARGIN_M = 20.0
# The value of the low rocks with pebbles and shells in rock.png (the other bare rock is 255).
ROCK_PEBBLES = 140
# The low rocks this near a small island are boulders in rock.png (VungTau.ISLAND_REACH in the game).
ISLAND_BOULDER_REACH_M = 10.0
KEEP_IMPORT = '[remap]\n\nimporter="keep"\n'


def log(text: str) -> None:
    print(f"[build] {text}", flush=True)


def write_keep_import(path: Path) -> None:
    """Godot must export the file as it is: Godot changes 16-bit PNG files to 8 bits when it imports them."""
    Path(str(path) + ".import").write_text(KEEP_IMPORT, encoding="utf-8")


def to_map_geometry(geometry, projection):
    return shapely.transform(geometry, lambda c: np.column_stack(projection.to_map(c[:, 0], c[:, 1])))


def find_osm_file(raw: Path) -> Path:
    for name in ("osm.pbf", "osm.osm.pbf", "osm.osm", "osm.xml"):
        if (raw / name).exists():
            return raw / name
    raise SystemExit(f"no OSM file in {raw}. Run tools/geo/fetch.py in CI first.")


def polygons_of(geometry) -> list[Polygon]:
    return [g for g in getattr(geometry, "geoms", [geometry]) if isinstance(g, Polygon) and not g.is_empty]


def build(raw: Path, out: Path, geo: Path) -> int:
    started = time.time()
    config = Config(geo)
    area = config.area
    problems: list[str] = []
    data = osm.read(find_osm_file(raw), config.overrides)
    problems += data.problems
    if (raw / "fetch_problems.json").exists():
        problems += load_json(raw / "fetch_problems.json")["problems"]
    log(f"read {len(data.nodes)} tagged nodes, {len(data.ways)} ways, {len(data.areas)} areas")

    # The origin: the center of Bãi Trước, rounded to 10 m (D4).
    origin_def = next(l for l in config.landmarks if l["id"] == area["origin_landmark"])
    origin = landmarks.choose(origin_def, landmarks.candidates(origin_def, data))
    if origin is None:
        problems.append(f"{origin_def['name_vi']} is not in the data, so the origin is the hint position")
        lon, lat = origin_def["hint"]["lon"], origin_def["hint"]["lat"]
        beach_outline_lonlat = None
    else:
        lon, lat = origin["lonlat"]
        beach_outline_lonlat = origin["geometry"]
    projection = Projection.at(lon, lat, area["origin_round_m"], area["epsg"])
    log(f"origin at {projection.origin_lonlat()} (UTM {projection.origin_e}, {projection.origin_n})")

    box = coast.box_polygon(config.bbox, projection)
    land = coast.land_polygon(coast.coastline_lines(data.ways, projection), box, problems)
    beaches, beach_records, buildings, landuse, woods, water, rocks, parks = [], [], [], [], [], [], [], []
    land_rocks = []
    building_tags = []
    for a in data.areas:
        shape = to_map_geometry(a.geometry, projection).intersection(box)
        if shape.is_empty:
            continue
        if a.tags.get("natural") == "beach":
            beaches.append(shape)
            beach_records.append({"osm": f"{a.kind}/{a.id}", "name": a.tags.get("name", ""), "polygons": polygons_of(shape)})
        if "building" in a.tags:
            for part in polygons_of(shape):
                buildings.append(part)
                building_tags.append(building_record_tags(a))
        if a.tags.get("landuse") in BUILT_LANDUSE:
            landuse.append((a.tags["landuse"], shape))
        if any(a.tags.get(k) == v for k, v in WOOD_TAGS):
            woods.append(shape)
        if a.tags.get("natural") == "water" or "water" in a.tags:
            water.append((f"{a.kind}/{a.id}", a.tags, shape))
        if a.tags.get("natural") in SEA_ROCK_TAGS:
            rocks.append(shape)
        if a.tags.get("natural") in LAND_ROCK_TAGS:
            land_rocks.append(shape)
        if a.tags.get("leisure") == "park":
            parks.extend(polygons_of(shape))
    for n in data.nodes:
        if n.tags.get("natural") in SEA_ROCK_TAGS:
            x, y = projection.to_map(np.array([n.lon]), np.array([n.lat]))
            rocks.append(shapely.Point(float(x[0]), float(y[0])).buffer(terrain.SEA_ROCK_NODE_RADIUS_M))
    cliffs = 0
    for w in data.ways:
        if w.tags.get("natural") == "cliff" and not w.closed:
            line = to_map_geometry(shapely.LineString(w.coords), projection).intersection(box)
            if not line.is_empty:
                land_rocks.append(line.buffer(CLIFF_ROCK_M))
                cliffs += 1
    rock_coasts = []
    rock_coast_shapes = []
    for spec in data.rock_coasts:
        x, y = projection.to_map(np.array([float(spec["lon"])]), np.array([float(spec["lat"])]))
        shape = coast.rock_coast_area(land, (float(x[0]), float(y[0])), float(spec["radius_m"]), float(spec["sea_m"]))
        if shape.is_empty:
            problems.append(f"the rock coast {spec.get('name', '')} finds no land within {spec['radius_m']} m")
            continue
        land_rocks.append(shape)
        rock_coast_shapes.append(shape)
        rock_coasts.append({"name": spec.get("name", ""), "area_m2": round(shape.area)})
    shelves = []
    for spec in data.rock_shelves:
        ends = [projection.to_map(np.array([float(p[0])]), np.array([float(p[1])])) for p in (spec["from"], spec["to"])]
        band = coast.coast_band(land, (float(ends[0][0][0]), float(ends[0][1][0])),
                                (float(ends[1][0][0]), float(ends[1][1][0])), float(spec["width_m"]))
        if band.is_empty:
            problems.append(f"the rock shelf {spec.get('name', '')} has no sea")
            continue
        shelves.append((spec, band))
    log(f"land {land.area / 1e6:.2f} km2, {len(beaches)} beaches, {len(buildings)} buildings")
    log(f"{cliffs} cliffs, {len(land_rocks) - cliffs - len(rock_coasts)} scree areas, {len(rock_coasts)} rock coasts")

    ridge_way = find_ridge(config, data, problems)
    map_ways = [w for w in data.ways if w is not ridge_way]
    # Report 0009, D-0009-16: the water of the land.
    water_config = load_json(geo / "inland_water.json")
    inland = inland_water.areas(water, land, float(water_config["min_area_m2"]))
    on_water = inland_water.contains(inland)
    streets = roads_of_2019(map_ways, projection, config, geo, raw, out, on_water)
    roads, network = streets.roads, roads_module.Network(streets.roads)

    # The ground.
    grid = terrain.make_grid(box.bounds, area["chunk_size_m"], area["grid_m"])
    log(f"grid {grid.shape[1]} x {grid.shape[0]} samples")
    # The land of the coastline takes the land values of the DEM, not its sea (plan 0009, R5b).
    terrain.load_dem(grid, raw / "dem.tif", projection, terrain.rasterize(grid, polygons_of(land)))
    # Plan 0009, R5b: one zero for the land and the sea (the mean sea level).
    ground_config = load_json(geo / "ground.json")
    mdt = float(ground_config["mean_dynamic_topography_m"])
    grid.heights -= mdt
    # Report 0009, D-0009-16: Copernicus over the mean sea level, for the level of the water of the land.
    copernicus = grid.heights.copy()
    dem_max = float(grid.heights.max())
    building_mask = terrain.rasterize(grid, buildings)
    town_mask = building_mask | terrain.rasterize(grid, [p for _k, s in landuse for p in polygons_of(s)])
    # Plan 0009, R5b: the bare earth under the trees and the roofs.
    ground_stats = bare_earth(grid, raw, out, ground_config, projection, config,
                              terrain.rasterize(grid, polygons_of(land)), town_mask)
    # Small islands keep the heights of the DEM: the filter would make them flat.
    islands = [p for p in polygons_of(land) if p.area < ISLAND_MAX_M2]
    island_mask = terrain.rasterize(grid, [p.buffer(ISLAND_MARGIN_M) for p in islands])
    # Report 0009, D-0009-20: no filter where the bare earth is used, and a round window that keeps the slope.
    bare_weight = ground_stats.pop("weight") if ground_stats is not None else None
    # The "before" of the town profile: the filter of plans 0005 to 0026 on Copernicus.
    square = terrain.square_opening(terrain.Grid(grid.x0, grid.z0, grid.step, copernicus.copy()), town_mask,
                                    island_mask)
    town_change = terrain.remove_buildings(grid, town_mask, island_mask, bare_weight, copernicus,
                                           showcase_weight(grid))
    land_mask = terrain.rasterize(grid, polygons_of(land))
    town_profile = None
    if ground_stats is not None and "town_profile" in ground_config:
        town_profile = groundreport.town_profile(grid, square, ground_config["town_profile"], found_landmark_point(
            config, data, projection, ground_config["town_profile"]["landmark"]), land_mask)
    beach_mask = terrain.rasterize(grid, [p for b in beaches for p in polygons_of(b)]) & land_mask
    terrain.shape_coast(grid, land_mask, beach_mask)
    terrain.roughen_islands(grid, island_mask & land_mask)
    ridge = None
    rock_band = None
    if ridge_way is not None:
        lon, lat = zip(*ridge_way.coords)
        x, y = projection.to_map(np.array(lon), np.array(lat))
        line = shapely.LineString(np.column_stack([x, y]))
        top, width = float(config.hon_ba["ridge_top_m"]), float(config.hon_ba["ridge_width_m"])
        ridge = {"name": config.hon_ba["ridge_name"], "osm": f"way/{ridge_way.id}", "top_m": top, "width_m": width,
                 "length_m": round(line.length, 1), "points": map_to_game(line.coords)}
        band_way = find_band(config, data)
        if band_way is None:
            ridge["sea_cells"] = terrain.make_ridge(grid, land_mask, line, top, width)
        else:
            band = to_map_geometry(Polygon(band_way.coords), projection)
            h = config.hon_ba
            beach_end = shore_end(line, h["islet"], projection)
            flat_cells = terrain.make_sand_flat(grid, land_mask, beach_end, float(h["sand_flat_radius_m"]),
                                                float(h["sand_flat_m"]))
            stats = terrain.make_rock_band(grid, land_mask, line, band, top, width, float(h["path_rough_m"]),
                                           float(h["outcrop_m"]), float(h["pool_m"]))
            sea_band = band.difference(land)
            ridge |= {"sea_cells": stats["path_cells"], "band": {
                "name": h["band_name"], "width_m": round(band.area / max(line.length, 1.0), 1),
                "polygons": [blocks_module.polygon_to_game(p) for p in polygons_of(band)],
                "sea_cells": stats["band_cells"], "min_m": stats["min_m"], "max_m": stats["max_m"]},
                "sand_flat": {"center": map_to_game([beach_end])[0], "radius_m": float(h["sand_flat_radius_m"]),
                              "height_m": float(h["sand_flat_m"]), "cells": flat_cells}}
            rock_band = sea_band
            log(f"Hòn Bà rock band {sea_band.area:.0f} m2 from {stats['min_m']:+.2f} to {stats['max_m']:+.2f} m")
        log(f"Hòn Bà ridge {line.length:.0f} m at {top:+.2f} m")
    # The sea floor from public data (R8g): the intertidal zone and GEBCO (tools/geo/intertidal.py).
    intertidal = terrain.load_raster(grid, raw / "intertidal.tif", projection) if (raw / "intertidal.tif").exists() else None
    gebco = terrain.load_raster(grid, raw / "gebco.tif", projection, terrain.Resampling.cubic) \
        if (raw / "gebco.tif").exists() else None
    # The rock band of Hòn Bà keeps its own heights (Q14).
    keep = terrain.rasterize(grid, polygons_of(rock_band)) if rock_band is not None else None
    floor_stats, floor_data = terrain.sea_floor_from_data(grid, land_mask, intertidal, gebco, keep)
    if rock_band is not None:
        h = config.hon_ba
        beside = terrain.water_beside_path(grid, land_mask, line, band, top - float(h["beside_below_top_m"]),
                                           float(h["beside_m"]), float(h["beside_from_land_m"]))
        floor_data &= ~beside
        log(f"water beside the Hòn Bà path: {int(beside.sum())} cells at {top - float(h['beside_below_top_m']):+.2f} m or lower")
    del intertidal, gebco
    log(f"sea floor: {floor_stats['intertidal_cells']} intertidal cells, GEBCO {floor_stats['gebco']}")
    # The boulders of the rocky coasts (D-0005-03): the cape is not smooth sand.
    for shape in rock_coast_shapes:
        terrain.roughen_rocks(grid, terrain.rasterize(grid, polygons_of(shape)))
    rock_cells = terrain.raise_sea_rocks(grid, land_mask, terrain.rasterize(grid, [p for r in rocks for p in polygons_of(r)]))
    rock_shelves = []
    pebble_shapes = []
    for spec, band in shelves:
        cells = terrain.make_rock_shelf(grid, land_mask, terrain.rasterize(grid, polygons_of(band)), float(spec["height_m"]),
                                        float(spec["rough_m"]))
        land_rocks.append(band)
        pebble_shapes.append(band)
        point = band.representative_point()
        rock_shelves.append({"name": spec.get("name", ""), "height_m": float(spec["height_m"]),
                             "area_m2": round(band.area), "cells": cells, "point": map_to_game([(point.x, point.y)])[0]})
        log(f"rock shelf {spec.get('name', '')}: {band.area:.0f} m2 at {float(spec['height_m']):+.2f} m")
    log(f"{len(rocks)} rocks, {rock_cells} sea rock cells")
    terrain.flatten_roads(grid, roads, ROAD_POINT_STEP_M)
    # Plan 0036, step 3 (R10): no step of the ground on a road, where two ways meet at two heights.
    in_showcase = showcase_weight(grid)
    in_showcase = in_showcase > 0.0 if in_showcase is not None else None
    level = [r for r in roads if r.type not in road_ground.NOT_ASPHALT and not r.bridge and not r.tunnel
             and r.points is not None and len(r.points) >= 2]
    step_numbers = road_steps.make(grid, level, in_showcase, log)
    terrain.limit_road_sides(grid, level)
    log(f"steps on the roads: {step_numbers}")
    # Plan 0036, step 3 (R10): the ground from a street to its houses has the level of the street.
    on_road = road_steps.surface(grid, level)
    built = building_mask | terrain.rasterize(grid, [shapely.Polygon([(float(x), -float(z)) for x, z in b["outline"]])
                                                     for b in streets.buildings if len(b["outline"]) >= 3])
    stairs_ground = roadside.beside_stairs(grid, roads)
    log("the heaps between the houses: "
        f"{roadside.level_heaps(grid, on_road, built, stairs_ground if in_showcase is None else in_showcase | stairs_ground)}")
    asphalt = terrain.rasterize(grid, [shapely.LineString(r.points).buffer(max(r.width / 2.0, 1.0)) for r in level])
    roadside_numbers = roadside.make(grid, on_road, asphalt, built, in_showcase)
    log(f"the ground beside the streets: {roadside_numbers}")
    # This one works in the showcase too: the heaps of the pictures of step 4 are beside its houses.
    log(f"the heaps behind that: {roadside.level_heaps(grid, on_road, built, stairs_ground, asphalt)}")
    for road in roads:
        road.heights = grid.sample(road.points[:, 0], -road.points[:, 1]).tolist()
    # Report 0009, D-0009-16: the water of the land, flat at its level; a road keeps its ground.
    inland_water.levels(grid, copernicus, inland, terrain.rasterize)
    road_cells = terrain.rasterize(grid, [shapely.LineString(r.points).buffer(r.width / 2.0) for r in roads
                                          if r.points is not None and len(r.points) >= 2])
    water_cells = inland_water.cut(grid, inland, float(water_config["depth_m"]), terrain.rasterize, road_cells)
    log(f"water of the land: {len(inland)} areas, {water_cells} cells under their level")
    log("ground done")

    found = landmarks.find_all(config, data, projection, grid)
    anchor_list = anchors_module.find(data, projection, roads)
    log(f"{len(anchor_list)} town anchor candidates")
    found_by_id = {r["id"]: r for r in found}
    block_list = blocks_module.make_blocks(roads, land, buildings, landuse)
    log(f"{len(block_list)} blocks")

    beach_outline = None
    if beach_outline_lonlat is not None:
        beach_outline = to_map_geometry(beach_outline_lonlat, projection)
    home = homestay.find(roads, network, found_by_id, beach_outline, block_list)

    def floor_at(x, y):
        return float(grid.sample(np.array([x]), np.array([-y]))[0])

    works = []
    for spec in data.roadworks:
        record, found_problems = roadworks_module.make(spec, roads, home.get("hem"))
        problems += found_problems
        if record is not None:
            works.append(record)
            log(f"roadworks on {record['road']}: {record['length_m']} m")
    sea_objects = None
    if config.sea_objects is not None:
        named_beaches = [(b["name"], shape) for b, shape in zip(beach_records, beaches)]
        sea_objects, found_problems = sea_module.make(config.sea_objects, data.ways, projection, land, floor_at,
                                                      named_beaches)
        problems += found_problems
        log(f"{len(sea_objects['cargo_ships'])} cargo ships, {len(sea_objects['fishing_boats'])} fishing boats, "
            f"{len(sea_objects['basket_boats'])} basket boats, {len(sea_objects['fishing_stakes']['rows'])} rows of "
            f"stakes, {len(sea_objects['groynes']['lines'])} groynes")
    # The places with no trees and no bushes, and the roads with no tree trunks (report 0020, D-0020-01).
    places = clearings.place_shapes(data.areas, lambda g: to_map_geometry(g, projection), found_by_id, config.clearings)
    places += clearings.inside_shapes(roads, config.clearings, found_by_id)
    # The known places of plan 0008 (R5).
    places += clearings.known_place_shapes(config.landmarks, found_by_id, roads,
                                           float(config.clearings.get("known_places_margin_m", 3.0)))
    # No trees and no bushes on the water of the land (D-0009-16).
    places += [a["polygon"] for a in inland]
    place_mask = terrain.rasterize(grid, [p for shape in places for p in polygons_of(shape)])
    road_mask = terrain.rasterize(grid, clearings.road_shapes(roads, config.clearings))
    map_road_mask = None
    if any(r.asphalt > 0.0 for r in roads):
        # Plan 0032, Q5: the trees away from a street of the configuration stay.
        map_road_mask = terrain.rasterize(grid, clearings.road_shapes(streets.map_roads, config.clearings))
    canopy = None
    tops, map_tops = None, None
    if (raw / "canopy.tif").exists():
        canopy = terrain.load_raster(grid, raw / "canopy.tif", projection, terrain.Resampling.max)
        # The tree tops of all the land, also of the town, for the street trees (report 0020, D-0020-03).
        def tree_tops(mask) -> np.ndarray:
            open_land = land_mask & ~place_mask
            before = open_land & ~map_road_mask if map_road_mask is not None else None
            rows, cols = landcover.tree_places(canopy, grid.step, open_land & ~mask, before=before)
            return np.column_stack([grid.x0 + cols * grid.step, -(grid.z0 + rows * grid.step)]).astype(float)
        tops = tree_tops(road_mask)
        map_tops = tree_tops(map_road_mask) if map_road_mask is not None else None
        log(f"{len(tops)} tree tops of the canopy map on the land")
    tree_record, tree_counts, tree_groups = None, {}, {}
    if config.trees is not None:
        osm_trees, osm_rows = [], []
        for n in data.nodes:
            if n.tags.get("natural") == "tree":
                x, y = projection.to_map(np.array([n.lon]), np.array([n.lat]))
                osm_trees.append((float(x[0]), float(y[0]), n.tags))
        for w in data.ways:
            if w.tags.get("natural") == "tree_row":
                lon, lat = zip(*w.coords)
                x, y = projection.to_map(np.array(lon), np.array(lat))
                osm_rows.append((shapely.LineString(np.column_stack([x, y])), w.tags))
        near = found_by_id.get(config.trees["parks"]["near_landmark"])
        near_point = shapely.Point(near["position"][0], -near["position"][1]) if near and near.get("found") else None
        # Report 0026, D-0026-35: no tree of a rule on a part that a player walks
        # on (the cells of the walk parts of the showcase, as level_walks() makes
        # them below, on a copy of the grid), and in the showcase a tree of a
        # rule only on a tree top of the canopy map.
        keep_out, data_only = None, None
        showcase_config = ROOT / "data" / "showcase" / "bai_truoc.json"
        if showcase_config.exists():
            showcase_data = load_json(showcase_config)
            copy = dataclasses.replace(grid, heights=grid.heights.copy())
            walk_mask = showcase_module.level_walks(copy, showcase_data, roads)["walks"]

            def keep_out(x: float, y: float) -> bool:
                row, col = int(round((-y - grid.z0) / grid.step)), int(round((x - grid.x0) / grid.step))
                return 0 <= row < walk_mask.shape[0] and 0 <= col < walk_mask.shape[1] and bool(walk_mask[row, col])
            if len(showcase_data.get("outline", [])) >= 3:
                data_only = shapely.Polygon([(float(x), -float(z)) for x, z in showcase_data["outline"]])
        walk_keep_out = keep_out

        def keep_out(x: float, y: float) -> bool:
            # D-0009-16: no tree of a rule on the water of the land.
            return on_water(x, y) or (walk_keep_out is not None and walk_keep_out(x, y))
        tree_record, tree_counts, tree_groups = trees_module.make(
            config.trees, roads, land, beaches, parks, osm_trees, osm_rows, home.get("coast_road", ""), beach_outline,
            near_point, lambda x, y: grid.sample(np.asarray(x), -np.asarray(y)), tops=tops, keep_out=keep_out,
            data_only=data_only, map_roads=streets.map_roads, map_tops=map_tops)
        log(f"{sum(len(v) for v in tree_record['types'].values())} trees: {tree_counts}")
        kinds = load_json(ROOT / "data" / "trees" / "types.json")
        moved = trees_module.to_curb(tree_record, [(shapely.LineString(r.points), r.width, r.sidewalk) for r in roads
                                                   if len(r.points) > 1],
                                     {k: v.get("trunk_radius", 0.0) for k, v in kinds.get("types", kinds).items()
                                      if isinstance(v, dict)})
        log(f"{moved} trees moved from the middle of a sidewalk to the curb")
        moved, gone = trees_module.off_asphalt(
            tree_record, [(shapely.LineString(r.points), r.width, r.sidewalk) for r in roads
                          if len(r.points) > 1 and not r.tunnel and r.type not in road_ground.NOT_ASPHALT],
            float(config.trees["street"]["out_from_edge_m"]), lambda x, y: float(grid.sample(x, -y)),
            lambda x, y: not keep_out(x, y))
        log(f"{moved} trees moved off the asphalt, and {gone} went away")
        moved, gone = trees_module.behind_walk(
            tree_record, [(r.name, shapely.LineString(r.points), r.width) for r in roads
                          if len(r.points) > 1 and not r.tunnel and r.type not in road_ground.NOT_ASPHALT],
            config.trees.get("behind_walk", {}).get("rules", []), lambda x, y: float(grid.sample(x, -y)), lambda x, y: not keep_out(x, y))
        log(f"{moved} trees moved behind a sidewalk, and {gone} went away")

    # Write the files. Keep the files of tide.py and footprints.py.
    # (A map keeps its import file, report 0009, D-0009-10.)
    kept = {name: (out / name).read_bytes() for base in TIDE_FILES for name in (base, base + ".import")
            if (out / name).exists()}
    if out.exists():
        shutil.rmtree(out)
    out.mkdir(parents=True)
    for name, content in kept.items():
        (out / name).write_bytes(content)
    if ground_stats is not None:
        ground_stats.pop("write")(out)
        if town_profile is not None:
            groundreport.write_town_profile(out, town_profile)
    # Plan 0008, R2 and D7: the ground under each known place is level, at the
    # lowest point of its outline; the base of the place is 0.1 m over it.
    before_bases = grid.heights.copy()
    level_places(grid, config.landmarks, found_by_id)
    level_approaches(grid, config.landmarks, found_by_id, roads)
    # Report 0026, D-0026-11: the ground under and beside the sidewalks and the
    # walk on the sea wall of the showcase is at their tops.
    showcase_path = ROOT / "data" / "showcase" / "bai_truoc.json"
    walk_cells = None
    if showcase_path.exists():
        platform_cells = showcase_module.level_platforms(grid, load_json(showcase_path))
        log(f"showcase platforms: {platform_cells} cells filled to the height of their land side")
        walks = showcase_module.level_walks(grid, load_json(showcase_path), roads)
        walk_cells = walks["walks"]
        log(f"showcase walks: {walks['cells']} cells of ground at the tops of the walk parts")
    # Plan 0026, D3 (and plan 0009, R8): the ground under each model of World
    # of data/world/places/ is level, at the height of the ground at its front.
    bases = grid.heights != before_bases
    del before_bases
    floors = level_world_places(grid, ROOT / "data" / "world" / "places", roads, walk_cells)
    if floors is not None:
        # Plan 0036, step 5: the ground round these floors had humps of up to 1 m of concrete.
        keep = bases | floors | stairs_ground | (ndimage.distance_transform_edt(~floors) * grid.step > FLOOR_HEAPS_M)
        if walk_cells is not None:
            keep |= walk_cells
        log(f"the heaps round the models of World: {roadside.level_heaps(grid, on_road, built, keep, asphalt)}")
    # Report 0026, D-0026-25: the walk is level to the low wall of the beach.
    if showcase_path.exists():
        lines = beach_wall_lines(data.areas, roads, buildings, projection, showcase_path)
        cells = showcase_module.level_to_beach_walls(grid, lines, beaches)
        log(f"showcase: the walk is level to {len(lines)} low walls of the beach ({cells} cells)")
    cut_stairs(grid, config.landmarks, found_by_id, roads)
    # The roads take the heights of the ground again: the bases and the stairs changed it.
    for road in roads:
        if road.points is not None and len(road.points) > 0:
            road.heights = grid.sample(road.points[:, 0], -road.points[:, 1]).tolist()
    # Plan 0032, D6 and R4: the graph of the roads and the lanes of the traffic.
    route_record = routes_module.make(streets.routes_config, roads) if streets.routes_config else None
    # Report 0009, D-0009-29: no ground on the asphalt of these streets and of their junctions.
    # Plan 0036, R10: all the other roads too.
    town_ground = road_ground.clear_town(grid, roads, in_showcase)
    log(f"ground over the asphalt of all the roads: {town_ground}")
    asphalt_numbers, coarse = road_ground.clear_streets(grid, roads, streets.ways,
                                                        round(area["chunk_size_m"] / area["grid_m"]))
    log(f"ground over the asphalt of the streets (points of {road_ground.POINT_M} m, and the most in m): "
        f"{asphalt_numbers}")
    (out / "height").mkdir(parents=True)
    chunks = terrain.write_chunks(grid, land_mask, area["chunk_size_m"], area["sea_chunk_margin_m"],
                                  area["height_offset_m"], area["height_step_m"], out / "height")
    overview = terrain.write_overview(grid, int(area["overview_grid_m"] / area["grid_m"]), area["height_offset_m"],
                                      area["height_step_m"], out / "height" / "overview.png")
    for png in (out / "height").glob("*.png"):
        write_keep_import(png)
    write_json(out / "ground_coarse.json", {
        "note": "Made by tools/geo/build.py (geodata/road_ground.py). Do not change by hand. The samples that the "
                "grids of each second and each fourth sample lower, so that no ground is over the asphalt: "
                "[column, row, centimeters] for each chunk.", "strides": coarse}, None)
    # Plan 0009, phase 2 (R6): the boxes of the buildings of 2019, on the final ground.
    town_numbers = write_town(grid, streets.buildings, streets.raster_count, out, area, roads, streets.cut,
                              jetty_ways(grid, config.landmarks, found_by_id, out, jetty_access(roads)))
    water_numbers = inland_water.write(out / "inland_water.json", inland, water_config)
    # Report 0009, Q14: the land around the play area on the horizon.
    mainland_numbers = None
    if (raw / "mainland.tif").exists():
        mainland_spec = load_json(geo / "mainland.json")
        box_game = (grid.x0, grid.z0, grid.x0 + (grid.shape[1] - 1) * grid.step, grid.z0 + (grid.shape[0] - 1) * grid.step)
        record = mainland.make(raw / "mainland.tif", projection, box_game, mainland_spec, mdt)
        mainland.write(out / "mainland.json", record, mainland_spec)
        mainland_numbers = record["numbers"]
        log(f"mainland: {mainland_numbers['cells']} cells, {mainland_numbers['triangles']} triangles, "
            f"the highest {mainland_numbers['highest_m']} m")
    rock_mask = terrain.rasterize(grid, [p for r in rocks + land_rocks + [rock_band] + islands if r is not None
                                         for p in polygons_of(r)])
    pebble_mask = terrain.rasterize(grid, [p for r in pebble_shapes + [rock_band] if r is not None
                                           for p in polygons_of(r)])
    # Near a small island the low rocks are boulders (report 0005, section 8: at
    # the end of the path, Hòn Bà is a pile of large boulders).
    pebble_mask &= ~terrain.rasterize(grid, [p.buffer(ISLAND_BOULDER_REACH_M) for p in islands])
    surface = write_surface(grid, land_mask, beach_mask, building_mask, block_list, woods, landuse, roads, area,
                            out / "surface.png", rock_mask, out / "rock.png", pebble_mask)
    write_keep_import(out / "surface.png")
    write_keep_import(out / "rock.png")
    cover_record = write_cover(grid, raw, out, projection, land_mask, area, found_by_id, place_mask, road_mask, canopy,
                               map_road_mask)
    # Plan 0026, R3 and R4: the lawns, the paving, the raised lawns, and the wall of the showcase.
    showcase_record = write_showcase(data.areas, roads, buildings, projection, out, ROOT / "data" / "showcase" / "bai_truoc.json")
    problems += showcase_record.pop("problems", [])

    lon_min, lat_min = projection.map_to_lonlat(box.bounds[0], box.bounds[1])
    lon_max, lat_max = projection.map_to_lonlat(box.bounds[2], box.bounds[3])
    origin_lon, origin_lat = projection.origin_lonlat()
    world = {
        "note": "Made by tools/geo/build.py. Do not change by hand.",
        "epsg": projection.epsg,
        "origin": {"lon": round(origin_lon, 8), "lat": round(origin_lat, 8), "utm_e": projection.origin_e,
                   "utm_n": projection.origin_n},
        "bbox": area["bbox"],
        "data_extents": {"lon": list(data.lon_range), "lat": list(data.lat_range)},
        "map_extents_m": {"x": [round(box.bounds[0], 1), round(box.bounds[2], 1)],
                          "z": [round(-box.bounds[3], 1), round(-box.bounds[1], 1)]},
        "chunk_size": area["chunk_size_m"],
        "grid": area["grid_m"],
        "height": {"offset": area["height_offset_m"], "step": area["height_step_m"]},
        "chunks": chunks,
        "overview": overview,
        "surface": surface,
        "cover": (cover_record or {}).get("world", {}),
        "sea_floor": {"coast_m": terrain.LAND_MIN_HEIGHT, "depth_m": -terrain.SEA_FLOOR_DEPTH,
                      "slope_m": terrain.SEA_FLOOR_SLOPE_M, "rock_m": terrain.SEA_ROCK_HEIGHT},
    }
    if ridge is not None:
        world["hon_ba_ridge"] = ridge
    # The small islands, for the trees on their tops (report 0005, D-0005-05).
    world["islands"] = [dict(area_m2=round(p.area), **blocks_module.polygon_to_game(p.simplify(1.0))) for p in islands]
    world["rock_coasts"] = rock_coasts
    world["rock_shelves"] = rock_shelves
    # The sea floor report (R8g): the dry land at the lowest tide, and the line out from the main beach.
    tide_path = out / "tide.json"
    if tide_path.exists():
        tide = load_json(tide_path)
        day_one = datetime.date.fromisoformat(load_json(ROOT / "data" / "calendar.json")["day_one"])
        lowest, highest = seafloor.tide_range(tide, day_one)
        # From the center of Bãi Trước (the game origin) to the nearest point of the coastline.
        water = shapely.ops.nearest_points(land.boundary, shapely.Point(0.0, 0.0))[0]
        line = seafloor.profile(grid, land_mask, floor_data, (0.0, 0.0), (water.x, water.y))
        dry = seafloor.draw_dry_map(out / "intertidal_dry.png", grid, land_mask, floor_data, lowest)
        images = {}
        if (raw / "intertidal.json").exists():
            info = load_json(raw / "intertidal.json")["sentinel"]
            images = dict(info.get("low_tide_images", {}), count=len(info.get("images", [])))
        write_keep_import(out / "intertidal_dry.png")
        (out / "intertidal_report.md").write_text(
            seafloor.report(floor_stats, lowest, highest, line, dry, images, "intertidal_dry.png"), encoding="utf-8")
        world["sea_floor"] |= {"source": "intertidal and GEBCO" if floor_stats["intertidal_cells"] else "slope",
                               "game_tide_m": [round(lowest, 2), round(highest, 2)], "bai_truoc_profile": line,
                               "check_distances_m": list(seafloor.CHECK_DISTANCES_M),
                               "dry_at_lowest_m2": {k: round(v) for k, v in dry.items()}}
    # The views of the known places (plan 0008, R8): the same ground as the height chunks.
    views_config = GEO / "place_views.json"
    if views_config.exists():
        ground = lambda x, z: float(grid.sample(x, z))  # noqa: E731
        place_views = visibility.views(load_json(views_config), found_by_id, roads, ground)
        write_json(out / "place_views.json", place_views)
        log(f"place views: {[(r['eye'], r['place'], r['seen']) for r in place_views['results']]}")
    write_json(out / "world.json", world)
    write_json(out / "coastline.json", {"lines": [map_to_game(l.coords) for l in coast.coastline_lines(data.ways, projection)]}, None)
    write_json(out / "land.json", {"polygons": [blocks_module.polygon_to_game(p.simplify(1.0)) for p in polygons_of(land)]}, None)
    write_json(out / "beaches.json", {"beaches": [
        {"osm": b["osm"], "name": b["name"], "polygons": [blocks_module.polygon_to_game(p) for p in b["polygons"]]}
        for b in beach_records]}, None)
    paved = paved_paths(roads, parks)
    write_json(out / "roads.json", {"roads": [road_record(r, r.id in paved) for r in roads]}, None)
    if route_record is not None:
        write_json(out / "routes.json", routes_module.packed(route_record), None)
        log(f"routes: {len(route_record['edges'])} lanes, {len(route_record['nodes'])} nodes, "
            f"{sum(n['exit'] for n in route_record['nodes'])} exits")
    # Plan 0009, phase 3: the houses of World on the streets of data/geo/streets.json.
    house_numbers = write_houses(out, raw, geo, projection, grid, on_water)
    if house_numbers is not None:
        log(f"houses: {house_numbers['houses']} on {house_numbers['streets']} streets "
            f"({house_numbers['check']} of Q12, status Check), {house_numbers['replaced']} boxes of the town replaced")
    # The fronts read the known places, for the stand-ins (plan 0036, R14).
    write_json(out / "landmarks.json", {"landmarks": found})
    if town_numbers is not None:
        write_fronts(grid, out)
    write_json(out / "blocks.json", {"blocks": [
        dict(id=i, buildings=b["buildings"], has_buildings=b["buildings"] > 0, landuse=b["landuse"],
             area_m2=round(b["polygon"].area, 1), **blocks_module.polygon_to_game(b["polygon"]))
        for i, b in enumerate(block_list)]}, None)
    write_json(out / "buildings.json", {"buildings": [dict(blocks_module.polygon_to_game(b.simplify(0.2)), **tags)
                                                      for b, tags in zip(buildings, building_tags)]}, None)
    write_json(out / "homestay.json", homestay_record(home))
    write_json(out / "roadworks.json", {"note": "Made by tools/geo/build.py from overrides.json (R11a). Do not change by hand.",
                                        "roadworks": works})
    if sea_objects is not None:
        write_json(out / "sea_objects.json", sea_objects)
    if tree_record is not None:
        write_json(out / "trees.json", tree_record, None)
        if cover_record is not None:
            # Report 0020, D-0020-03: the share of the street and park trees of each group that the canopy map shows.
            canopy_values = cover_record.pop("canopy_values")
            cover_record["street"] = {
                group: {"count": len(points), "snapped": tree_counts.get(group + "_snapped", 0),
                        "missing": len(landcover.street_trees_without_canopy(
                            [[x, 0.0, -y] for x, y in points], grid, canopy_values))}
                for group, points in sorted(tree_groups.items())}
    center = mapdraw.center_of(home)
    if center is not None:
        mapdraw.draw(out / "homestay_area.png", center, roads, land, beaches, block_list, buildings, home)
        write_keep_import(out / "homestay_area.png")
    anchors_module.draw(out / "anchors.png", anchor_list, roads, land)
    write_keep_import(out / "anchors.png")
    write_json(out / "anchors.json", {"anchors": [{k: v for k, v in a.items() if k != "map"} for a in anchor_list]})
    if cover_record is not None:
        cover_record.pop("canopy_values", None)
    world["inland_water"] = {"file": "inland_water.json", "areas": water_numbers["areas"]}
    if mainland_numbers is not None:
        world["mainland"] = {"file": "mainland.json", **mainland_numbers}
    write_report(out / "report.md", world, data, roads, block_list, buildings, found, home, problems,
                 town_change, dem_max, raw, rock_cells, out, anchor_list, works, sea_objects, tree_record, tree_counts,
                 cover_record, water_numbers, asphalt_numbers)
    log(f"done in {time.time() - started:.0f} s")
    return 0


def find_ridge(config: Config, data, problems: list[str]):
    """The way of the Hòn Bà ridge (R8h): the OSM way in hon_ba.json, or a way of overrides.json with that name."""
    if config.hon_ba is None:
        return None
    for way in data.ways:
        if way.id == config.hon_ba["ridge_way"] or (way.source != "osm" and way.tags.get("name") == config.hon_ba["ridge_name"]):
            return way
    problems.append(f"the Hòn Bà ridge (way {config.hon_ba['ridge_way']}) is not in the data. Put it in overrides.json.")
    return None


def find_band(config: Config, data):
    """The band of rocks around the Hòn Bà path (R8h): an area of overrides.json with the band name."""
    name = config.hon_ba.get("band_name")
    for way in data.ways:
        if name and way.closed and way.tags.get("name") == name:
            return way
    return None


def shore_end(line, islet: dict, projection) -> tuple[float, float]:
    """The end of the path line that is farther from the islet: the beach end."""
    x, y = projection.to_map(np.array([islet["lon"]]), np.array([islet["lat"]]))
    point = shapely.Point(float(x[0]), float(y[0]))
    first, last = shapely.Point(line.coords[0]), shapely.Point(line.coords[-1])
    end = first if first.distance(point) > last.distance(point) else last
    return (end.x, end.y)


PAVED_PATH_TYPES = ("footway", "pedestrian")


def paved_paths(roads, parks) -> set:
    """Report 0026, D-0026-17: the ids of the footways and the pedestrian ways
    that are in a park for at least half of their length. The game gives them
    tiles (the paths of the park of Bãi Trước), not the concrete of a hẻm."""
    if not parks:
        return set()
    union = shapely.ops.unary_union(parks)
    result = set()
    for road in roads:
        if road.type not in PAVED_PATH_TYPES or road.points is None or len(road.points) < 2:
            continue
        line = shapely.LineString(road.points)
        if line.length > 0 and line.intersection(union).length >= 0.5 * line.length:
            result.add(road.id)
    return result


def road_record(road, paved: bool = False) -> dict:
    record = {"id": road.id, "type": road.type, "name": road.name, "width": road.width,
              "width_source": road.width_source, "surface": road.surface, "hem": road.hem,
              "sidewalk": road.sidewalk, "oneway": road.oneway, "lanes": road.lanes,
              "points": [[round(float(x), 2), round(float(h), 2), round(-float(y), 2)]
                         for (x, y), h in zip(road.points, road.heights)]}
    if paved:
        record["paved"] = True
    if road.bridge:
        record["bridge"] = True
    if road.tunnel:
        record["tunnel"] = True
    if road.oneway_reverse:
        record["oneway_reverse"] = True
    if road.asphalt > 0.0:
        record["asphalt"] = road.asphalt
    if road.narrow_walks:
        record["narrow_walks"] = [list(place) for place in road.narrow_walks]
    if road.source != "osm":
        record["source"] = road.source
    return record



def building_record_tags(area) -> dict:
    """The OSM id, the name, and the storeys of a building (plan 0026, R7: the stand-ins)."""
    record = {"osm": f"{area.kind}/{area.id}"}
    if area.tags.get("name"):
        record["name"] = area.tags["name"]
    for key in ("building:levels", "height"):
        try:
            record[key.replace("building:", "")] = float(str(area.tags[key]).replace("m", "").strip())
        except (KeyError, ValueError):
            pass
    return record

def write_surface(grid, land_mask, beach_mask, building_mask, block_list, woods, landuse, roads, area, path,
                  rock_mask, rock_path, pebble_mask=None) -> dict:
    """An RGBA image for the ground materials: R is sand, G is town, B is wood,
    A is the distance to the coastline (positive on land). A second gray
    image (rock_path) is bare rock: the Hòn Bà rock path, the rocks in the
    sea, the rocky coasts, and the small islands (R8h). Its value is 255 for
    boulders, and ROCK_PEBBLES for the low rocks with pebbles and shells (the
    Hòn Bà band and the flat rocks along the sea wall, D-0005-03).

    OSM has few building outlines in Vũng Tàu, so a place with many roads is
    also town: there, the roads cover more than TOWN_ROAD_COVER of the ground."""
    from PIL import Image
    from scipy import ndimage
    every = int(area["land_mask_grid_m"] / grid.step)
    town_shapes = [b["polygon"] for b in block_list if b["buildings"] > 0] + [g for _k, g in landuse]
    town = terrain.rasterize(grid, [p for s in town_shapes for p in polygons_of(s)]) | building_mask
    road_cover = terrain.rasterize(grid, blocks_module.road_surfaces(
        [r for r in roads if r.type not in blocks_module.NOT_BLOCK_EDGES]))
    density = ndimage.gaussian_filter(road_cover.astype(np.float32), sigma=TOWN_ROAD_SIGMA_M / grid.step)
    town |= (density > TOWN_ROAD_COVER) & land_mask
    wood = terrain.rasterize(grid, [p for s in woods for p in polygons_of(s)])
    to_sea = ndimage.distance_transform_edt(land_mask).astype(np.float32) * grid.step
    to_land = ndimage.distance_transform_edt(~land_mask).astype(np.float32) * grid.step
    signed = np.where(land_mask, to_sea, -to_land)
    limit = area["land_mask_range_m"]

    def channel(mask):
        smooth = ndimage.gaussian_filter(mask.astype(np.float32), sigma=every / 2.0)
        return np.clip(np.round(smooth[::every, ::every] * 255), 0, 255).astype(np.uint8)

    alpha = np.clip(np.round((signed[::every, ::every] + limit) / (2 * limit) * 255), 0, 255).astype(np.uint8)
    # The sea floor is sand: the low tide shows it.
    image = np.dstack([channel((beach_mask | ~land_mask) & ~rock_mask), channel(town), channel(wood & ~rock_mask), alpha])
    Image.fromarray(image, "RGBA").save(path)
    pebbles = np.zeros(grid.shape, dtype=bool) if pebble_mask is None else pebble_mask
    rock = np.maximum(channel(rock_mask & ~pebbles), (channel(pebbles).astype(np.float32) * ROCK_PEBBLES / 255).astype(np.uint8))
    Image.fromarray(rock, "L").save(rock_path)
    return {"x0": grid.x0, "z0": grid.z0, "step": grid.step * every, "columns": image.shape[1], "rows": image.shape[0],
            "coast_range_m": limit, "rock": rock_path.name}


# The hills of the cover report: the landmark, the radius (m), and the lowest height (m).
COVER_HILLS = {"nui_lon": (1100.0, 20.0), "nui_nho": (700.0, 20.0)}


# Round a base (plan 0008, R2): the ground climbs at most this grade from the base, in this band.
BASE_SIDE_GRADE = 0.6
BASE_SIDE_M = 6.0
# Report 0009, D-0009-19: the cells past the band of the stairs over which it joins the ground.
STAIRS_BLEND_CELLS = 2.0
# The level ground round the box of a model of World (plan 0026, D3).
LEVEL_MARGIN_M = 2.5
# The ground this near to such a level (m) has no heap (roadside.level_heaps()).
FLOOR_HEAPS_M = 24.0
# Under a model against a hill, the cells within this distance of the edge of
# another road keep their height (one cell of the grid).
ROAD_KEEP_M = 2.0


def bare_earth(grid, raw: Path, out: Path, settings: dict, projection, config: Config, land: np.ndarray,
               town: np.ndarray) -> dict | None:
    """Plan 0009, R5b (D9): changes the ground of the grid (Copernicus over the
    mean sea level) to the bare earth, and writes ground_report.md with its
    maps. None when the files of the models or the lidar are not there."""
    mdt = float(settings["mean_dynamic_topography_m"])
    tracks = out / "lidar_tracks.json"
    files = {name: raw / m["file"] for name, m in settings["models"].items()}
    if not tracks.exists() or not all(f.exists() for f in files.values()):
        log("bare earth: the models or the lidar are not there; Copernicus stays")
        return None
    models = {bareearth.COPERNICUS: grid.heights.copy()}
    for name, path in files.items():
        # Cubic, as the DEM (D7): a bilinear sample of 30 m cells makes facets on the slopes.
        models[name] = bareearth.msl(terrain.load_raster(grid, path, projection, terrain.Resampling.cubic), mdt)

    classes = np.nan_to_num(terrain.load_raster(grid, raw / "worldcover.tif", projection, terrain.Resampling.nearest),
                            nan=0.0).astype(np.uint8)
    canopy = terrain.load_raster(grid, raw / "canopy.tif", projection, terrain.Resampling.max)
    masks = landcover.cover_masks(classes, np.nan_to_num(canopy, nan=0.0), land)
    class_cells = bareearth.class_map(land, masks["tree"], masks["bush"], town | ((classes == landcover.BUILT) & land))
    del canopy
    by_id = {l["id"]: l for l in config.landmarks}
    hills = {}
    for hill_id, hill in settings["hills"].items():
        hint = by_id[hill_id]["hint"]
        hills[hill_id] = hill | {"position": [float(v) for v in projection.to_game(hint["lon"], hint["lat"])]}
    zones, zone_names = bareearth.zone_map(grid.shape, grid.step, grid.x0, grid.z0, grid.heights, hills)
    bins = load_json(tracks)
    columns = bins["columns"]
    ix, iz, ig = columns.index("x"), columns.index("z"), columns.index("ground")
    points = np.array([[b[ix], b[iz], b[ig] - mdt] for b in bins["bins"] if b[ig] is not None], dtype=np.float64)
    result = bareearth.compare(models, points, class_cells, zones, zone_names, grid.x0, grid.z0, grid.step)
    choice = bareearth.choose(result, int(settings["min_points"]), {h: tuple(v["position"]) for h, v in hills.items()})
    before = grid.heights.copy()
    keep = bareearth.coast_keep(land, grid.step, float(settings["coast_band_m"]))
    # Report 0009, audit 4: a model of the low land (DeltaDTM, clipped at 30 m) is not used where
    # Copernicus is over its clip: there its values are not the ground (round pits on Núi Nhỏ).
    # The comparison above keeps all the points, so that each model has the same points.
    used_models = dict(models)
    for name in files:
        under = settings["models"][name].get("valid_under_m")
        if under is not None:
            used_models[name] = np.where(models[bareearth.COPERNICUS] > float(under), np.nan, models[name])
    applied = bareearth.apply(grid.heights, used_models, class_cells, zones, zone_names, choice, keep, grid.step,
                              float(settings["min_difference_m"]), float(settings["difference_mean_m"]),
                              float(settings["blend_m"]))
    log(f"bare earth: {applied['numbers']['changed_ha']} ha change, a mean of {applied['numbers']['mean_change_m']:+.2f} m")
    def write(out: Path) -> None:
        # The report: the places before and after, the map of the change, and the models side by side.
        places = []
        world_places = {}
        for path in sorted((GEO.parent / "world" / "places").glob("*.json")):
            for p in load_json(path).get("places", []):
                world_places[p["id"]] = p
        marks = []
        for place in settings["places"]:
            if "landmark" in place:
                hint = by_id[place["landmark"]]["hint"]
                point = [float(v) for v in projection.to_game(hint["lon"], hint["lat"])]
            else:
                point = [float(v) for v in world_places[place["world_place"]]["level_at"]]
            area = groundreport.window(grid.shape, grid.step, grid.x0, grid.z0, point, float(place["radius_m"]))
            inside = land[area]
            if not inside.any():
                continue
            places.append({"id": place["id"], "name": place["name"], "point": point,
                           "before_egm": float(before[area][inside].mean() + mdt),
                           "before_msl": float(before[area][inside].mean()),
                           "after": float(grid.heights[area][inside].mean())})
            marks.append((place["name"], (point[1] - grid.z0) / grid.step, (point[0] - grid.x0) / grid.step))
        maps = {"change": "ground_change.png"}
        groundreport.draw_change(out / maps["change"], applied["change"], land, 8, marks)
        write_keep_import(out / maps["change"])
        names = {bareearth.COPERNICUS: "Copernicus"} | {k: m["name"] for k, m in settings["models"].items()}
        for key, view in settings["views"].items():
            center = hills[key]["position"] if key in hills else next(p["point"] for p in places if p["id"] == "beach")
            area = groundreport.window(grid.shape, grid.step, grid.x0, grid.z0, center, float(view["radius_m"]))
            crops = {names[k]: v[area] for k, v in models.items()} | {"The ground of the game": grid.heights[area].copy()}
            maps[key] = f"ground_models_{key}.png"
            groundreport.draw_models(out / maps[key], f"{view['name']}: each model over the mean sea level", crops,
                                     land[area], grid.step)
            write_keep_import(out / maps[key])
        report_settings = {"mdt": mdt} | {k: settings[k] for k in ("min_points", "min_difference_m", "difference_mean_m",
                                                                    "blend_m")}
        (out / "ground_report.md").write_text(
            groundreport.report(result, choice, applied, zone_names, hills, {k: m["name"] for k, m in settings["models"].items()},
                                report_settings, places, maps), encoding="utf-8")
    return {"mdt_m": mdt, "changed_ha": applied["numbers"]["changed_ha"],
            "choice": {g: c["model"] for g, c in choice.items()}, "write": write, "weight": applied["weight"]}


def found_landmark_point(config, data, projection, landmark_id: str):
    """The map point (x, y) of a landmark of landmarks.json, before the build finds all of them."""
    landmark = next(l for l in config.landmarks if l["id"] == landmark_id)
    found = landmarks.choose(landmark, landmarks.candidates(landmark, data))
    lon, lat = found["lonlat"] if found else (landmark["hint"]["lon"], landmark["hint"]["lat"])
    x, y = projection.to_map(np.array([lon]), np.array([lat]))
    return float(x[0]), float(y[0])


# Report 0009, D-0009-20: the ground of phase 1b in the area of the showcase, with a blend of this width (m) at its edge.
SHOWCASE_BLEND_M = 60.0


def showcase_weight(grid) -> np.ndarray | None:
    """1 in the outline of the showcase of plan 0026 (data/showcase/bai_truoc.json),
    0 SHOWCASE_BLEND_M past it: there the ground keeps the filter of phase 1b
    (terrain.remove_buildings(), old)."""
    path = ROOT / "data" / "showcase" / "bai_truoc.json"
    if not path.exists():
        return None
    outline = load_json(path).get("outline", [])
    if len(outline) < 3:
        return None
    inside = terrain.rasterize(grid, [shapely.Polygon([(float(x), -float(z)) for x, z in outline])])
    distance = ndimage.distance_transform_edt(~inside) * grid.step
    return np.clip(1.0 - distance / SHOWCASE_BLEND_M, 0.0, 1.0).astype(np.float32)


def houses_of_the_last_build(out: Path) -> tuple[list, list, set]:
    """The streets of lots.json, the outlines of the houses of World of
    houses.json (map coordinates), and the boxes of the town that the houses of
    World replace. tools/city/lots.py makes the lots after this build, and they
    do not move with the streets (data/city/lot_lines.json): the lots of the
    last build are right. The houses of World go with the line and the width of
    their street: after a change of a street of streets.json, do this build two
    times (tools/city/tests/test_walks.py finds it)."""
    files = {}
    for name, tool in (("lots.json", "tools/city/lots.py"), ("houses.json", "this build")):
        if not (out / name).exists():
            log(f"no {name}: the sidewalks do not measure to its houses (run {tool}, then this build again)")
        files[name] = load_json(out / name) if (out / name).exists() else {}
    houses = [shapely.Polygon([(x, -z) for x, z in house["outline"]]) for house in files["houses.json"].get("houses", [])]
    return files["lots.json"].get("streets", []), houses, set(files["houses.json"].get("replaced", []))


def roads_of_2019(map_ways: list, projection, config, geo: Path, raw: Path, out: Path, on_water) -> SimpleNamespace:
    """The roads of January 2019 (plan 0032, Q9 to Q14): the ways of the map with
    the changes of street_lines.json, the asphalt of the streets of the traffic
    from curb to curb, and their sidewalks, narrower where a building of 2019 is.
    map_roads: the roads as the map has them: the trees away from the streets of
    the configuration do not change."""
    changes = load_json(geo / "street_lines.json") if (geo / "street_lines.json").exists() else {}
    roads = roads_module.make_roads(street_lines.ways_of_2019(map_ways, changes), projection, config.road_widths)
    map_roads = roads_module.make_roads(map_ways, projection, roads_module.of_the_map(config.road_widths))
    for road in roads + map_roads:
        road.points = roads_module.densify(road.points, ROAD_POINT_STEP_M)
    between = roads_module.no_sidewalk_between_carriageways(roads)
    log(f"{len(between)} short parts of a street between two carriageways have no sidewalk")
    for move in street_lines.apply(roads, changes):
        log(f"the line of {move['name']} moved by at most {move['most_m']} m ({move['length_m']} m)")
    routes_config = load_json(geo / "routes.json") if (geo / "routes.json").exists() else None
    ways = routes_module.street_ways(routes_config, roads) if routes_config else set()
    roads_module.curb_to_curb(roads, ways, config.road_widths)
    log(f"{len(roads)} roads, {len(ways)} of them with the traffic")
    buildings, raster_count = buildings_of_2019(raw)
    buildings = buildings_on_land(buildings, on_water)
    cut = street_cut_of(roads, ways, config.road_widths)
    narrow = []
    if cut is not None:
        # No measure: the showcase has its own sidewalks.
        measured = [r for r in roads if r.id in ways - set(config.road_widths.get("drawn_asphalt", []))]
        streets, houses, replaced = houses_of_the_last_build(out)
        boxes = street_outlines(buildings, roads, ways, cut, replaced)
        lots = [town_lots.outline(lot) for street in streets for lot in street["lots"]]
        narrow = narrow_walks.make(measured, town_lots.cut_boxes(boxes, streets) + lots + houses)
        log(f"{len(narrow)} parts of a sidewalk with less than {roads_module.SIDEWALK_WIDTH_M} m, "
            f"{sum(p['to_m'] - p['from_m'] for p in narrow):.0f} m")
    return SimpleNamespace(roads=roads, map_roads=map_roads, routes_config=routes_config, ways=ways, cut=cut,
                           narrow_walks=narrow, buildings=buildings, raster_count=raster_count)


def asphalt_line(road) -> tuple[shapely.LineString, float]:
    """The middle line of the asphalt of a road and the half of its width (map
    coordinates). With no known asphalt, the line of the road and the half of
    its full width."""
    line = shapely.LineString(road.points)
    if road.asphalt <= 0.0:
        return line, float(road.width) / 2.0
    side = roads_module.asphalt_side(road)
    return (shapely.offset_curve(line, -side) if side else line), float(road.asphalt) / 2.0


def road_cut_of(roads: list):
    """Report 0009, D-0009-27: a function that takes the surfaces of the roads
    (each road its width) away from a polygon in map coordinates (x, -z). A
    street with a known asphalt takes only its asphalt: its sidewalk is narrower
    where a building of 2019 is (plan 0032, Q14)."""
    from shapely.strtree import STRtree
    # The points of a Road are in map coordinates (x, -z), as the outlines of the town.
    surfaces = [line.buffer(half, cap_style="flat") for line, half in
                (asphalt_line(r) for r in roads if r.points is not None and len(r.points) >= 2)]
    tree = STRtree(surfaces)

    def cut(polygon):
        near = [surfaces[i] for i in tree.query(polygon)]
        return polygon.difference(shapely.union_all(near)) if near else polygon
    return cut


def write_houses(out: Path, raw: Path, geo: Path, projection, grid, on_water=None) -> dict | None:
    """Plan 0009, phase 3 (R7 to R9): data/geo/build/houses.json, the lots and
    the houses of World of the streets of data/geo/streets.json
    (geodata/street_houses.py), on the boxes of the town and on the free
    fronts (Q12). None when there is no street or no town."""
    from geodata import street_houses
    streets_path = geo / "streets.json"
    if not streets_path.exists() or not (out / "town" / "index.json").exists():
        return None
    roads = load_json(out / "roads.json")["roads"]
    boxes = []
    for path in sorted((out / "town").glob("*.json")):
        if path.name == "index.json":
            continue
        data = load_json(path)
        records = [r for group in town_lots.groups_of(data) for r in group["buildings"]]
        for r in records:
            boxes.append({"id": r[0], "ring": list(zip(r[6][0::2], r[6][1::2])), "height": r[2] - r[1], "base": r[1]})
    # The models of World of the showcase stand on their places: no lot there.
    blocked = []
    for path in sorted((ROOT / "data" / "world" / "places").glob("*.json")):
        for p in load_json(path).get("places", []):
            if "box" not in p or "front" not in p:
                continue
            fx, fz = p["front"]
            ax, az = p["facing"]
            x0, x1, z0, z1 = p["box"]
            blocked.append(shapely.Polygon([(fx - az * x + ax * z, fz + ax * x + az * z)
                                            for x, z in [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]]))
    photos = []
    index_path = raw / "mapillary.json"
    if index_path.exists():
        index = load_json(index_path)
        col = {c: i for i, c in enumerate(index["columns"])}
        for im in index["images"]:
            x, z = projection.to_game(im[col["lon"]], im[col["lat"]])
            photos.append((im[col["id"]], x, z, im[col["date"]]))
    houses = []
    replaced = []
    streets = []
    for street in load_json(streets_path)["streets"]:
        result = street_houses.houses_of_street(street, roads, boxes, blocked, photos)
        for house in result["houses"]:
            if on_water is not None and on_water(house["x"], -house["z"]):  # map coordinates (D-0035-11)
                continue
            # The base: the ground at the middle of the front (the step from the sidewalk is in the model).
            house["base"] = round(float(grid.sample(np.array([house["front"][0]]), np.array([house["front"][1]]))[0]), 2)
            houses.append(house)
        replaced.extend(result["replaced"])
        streets.append({"id": street["id"], "name": street["name"], "ways": street["ways"], "length_m": result["length_m"],
                        "width_m": result["width_m"], "houses": len(result["houses"])})
    models = sorted({h["model"] for h in houses})
    write_json(out / "houses.json", {
        "note": "Plan 0009, phase 3 (geodata/street_houses.py): the houses of World on the lots of the streets of "
                "data/geo/streets.json. Each house: the lot (outline, front, width, depth), the model and its scale, the "
                "yaw (its front faces the street), the base (the ground at the front), the source (box: a box of the town, "
                "status Source; q12: a free front, status Check, with the nearest street photos of Mapillary), and the "
                "boxes of the town that it replaces.",
        "streets": streets, "models": models, "houses": houses, "replaced": sorted(set(replaced))})
    return {"streets": len(streets), "houses": len(houses), "check": sum(1 for h in houses if h["status"] == "Check"),
            "replaced": len(set(replaced))}


def street_cut_of(roads: list, street_ways: set, table: dict):
    """The cut of the streets of the traffic (town.StreetCut), or None. A way of
    "drawn_asphalt" (the showcase) takes its full width."""
    from geodata import town
    streets = [r for r in roads if r.id in street_ways and r.points is not None and len(r.points) >= 2]
    if not streets:
        return None
    drawn = set(table.get("drawn_asphalt", []))
    parts = [(shapely.LineString(r.points), float(r.width) / 2.0) if r.id in drawn else asphalt_line(r) for r in streets]
    return town.StreetCut([line for line, _half in parts], [half for _line, half in parts])


# The ways that are no road surface: a path of earth, stairs, and a square.
NO_SURFACE = {"path", "track", "steps", "pedestrian", "cycleway"}
# The deck of a jetty over the highest tide (known_places.gd, JETTY_OVER_TIDE),
# how far its way goes on the land (Showcase.JETTY_BEHIND), and the free place on each side of it (m).
JETTY_OVER_TIDE_M = 0.6
JETTY_LAND_M = 10.0
JETTY_SIDE_M = 0.6


def all_roads_cut_of(roads: list, ways=()):
    """Plan 0036, R9: the cut of each road, each hẻm, and each way of jetty_ways() (town.StreetCut)."""
    from geodata import town
    parts = [asphalt_line(r) for r in roads if r.type not in NO_SURFACE and r.points is not None and len(r.points) >= 2]
    parts += list(ways)
    return town.StreetCut([line for line, _half in parts], [half for _line, half in parts], town.ROAD_INTO_M, town.ROAD_LEAST_SHARE) \
        if parts else None


def street_outlines(buildings: list, roads: list, street_ways: set, street_cut, replaced: set) -> list:
    """The outlines of the buildings near the streets of the traffic, as the
    boxes of the town have them (map coordinates), without the boxes that a
    house of World replaces. The other roads and the hẻm also cut a box (plan
    0036, R9): a sidewalk was narrow at a corner of a building that was not there."""
    from geodata import town
    from shapely.strtree import STRtree
    tree = STRtree([shapely.LineString(r.points).buffer(r.width / 2.0 + 4.0) for r in roads if r.id in street_ways])
    road_cut, all_roads_cut = road_cut_of(roads), all_roads_cut_of(roads)
    result = []
    for b in buildings:
        if len(b["outline"]) < 3 or not b.get("height") or town.box_id(b) in replaced:
            continue
        ring = shapely.Polygon([(float(x), -float(z)) for x, z in b["outline"]])
        if len(tree.query(ring, predicate="intersects" if ring.is_valid else None)) == 0:
            continue
        polygon = town.outline_of(b["outline"], road_cut if str(b["id"]).startswith("raster-") else None)
        polygon = street_cut.cut(polygon) if polygon is not None else None
        polygon = all_roads_cut.cut(polygon) if polygon is not None else None
        if polygon is not None:
            result.append(polygon)
    return result


def buildings_of_2019(raw: Path) -> tuple[list, int]:
    """The buildings of 2019 of the store of the release, and the number of them
    that are from the raster. An empty list when the store is not there."""
    manifest_path = raw / "buildings" / "manifest.json"
    if not manifest_path.exists():
        return [], 0
    import geostore
    store = geostore.load(manifest_path)
    if "buildings_2019" not in store.get("files", {}):
        return [], 0
    buildings = geostore.get(store, "buildings_2019")["buildings"]
    # Report 0009, D-0009-22: the boxes of the groups of the 2.5D raster of 2019
    # with no outline that touch a street (tools/geo/buildings.py raster). Their
    # id starts with "raster-" (the source "raster": phase 3 knows them).
    raster_path = raw / "buildings" / "raster_2019.json"
    raster_count = 0
    if raster_path.exists():
        raster = load_json(raster_path)["buildings"]
        buildings = buildings + raster
        raster_count = len(raster)
    return buildings, raster_count


def buildings_on_land(buildings: list, on_water) -> list:
    """D-0009-16: no box on the water of the land (an outline whose middle is on
    it). An outline is in game coordinates (x, z), and on_water reads map
    coordinates (x, -z) (report 0035, D-0035-11: with z, 209 buildings at the
    mirror places of the water were out)."""
    dry = []
    for b in buildings:
        middle = shapely.Polygon(b["outline"]).representative_point() if len(b["outline"]) >= 3 else None
        if middle is None or not on_water(middle.x, -middle.y):
            dry.append(b)
    log(f"town: {len(buildings) - len(dry)} buildings on the water of the land are out")
    return dry


def jetty_access(roads: list):
    """The road "jetty_access" of the stand-ins of data/showcase/bai_truoc.json, or None."""
    way = load_json(ROOT / "data" / "showcase" / "bai_truoc.json").get("stand_ins", {}).get("jetty_access")
    return next((r for r in roads if r.id == way and r.points is not None), None)


def jetty_ways(grid, landmarks_config, found_by_id: dict, out: Path, access=None) -> list:
    """Plan 0036, R9: the way over each jetty to the land: [(the line in map
    coordinates, the half of its width)]. At Cầu Đá the solid wall of a building
    stood on the deck, and I could not walk on (PT-62). The game goes on along the
    line of the jetty to the first ground at the height of the deck
    (KnownPlaces._jetty()); this way goes JETTY_LAND_M more, and from there to the
    nearest point of "access" (the road of the path of the port), as
    Showcase._jetty_passage() does for the houses of the showcase (PT-74)."""
    tide_path = out / "tide.json"
    if not tide_path.exists():
        return []
    day_one = datetime.date.fromisoformat(load_json(ROOT / "data" / "calendar.json")["day_one"])
    deck = seafloor.tide_range(load_json(tide_path), day_one)[1] + JETTY_OVER_TIDE_M
    result = []
    for entry in landmarks_config:
        place, record = entry.get("place") or {}, found_by_id.get(entry["id"]) or {}
        line = [np.array(p, dtype=float) for p in record.get("line", [])]
        if place.get("kind") != "jetty" or len(line) < 2:
            continue
        if float(grid.sample(*line[-1])) > float(grid.sample(*line[0])):
            line.reverse()
        along = (line[0] - line[1]) / np.linalg.norm(line[0] - line[1])
        reach = next((k * 0.5 for k in range(1, 301) if float(grid.sample(*(line[0] + along * k * 0.5))) >= deck), None)
        if reach is not None:
            line.insert(0, line[0] + along * (reach + JETTY_LAND_M))
        width = float(place.get("sizes", {}).get("top_width", {}).get("value", 4.0))
        result.append((shapely.LineString([(x, -z) for x, z in line]), width / 2.0 + JETTY_SIDE_M))
        if access is not None:
            start = (line[0][0], -line[0][1])
            near = min(access.points, key=lambda p: math.dist(p, start))
            if math.dist(near, start) > 0.5:
                result.append((shapely.LineString([start, near]), width / 2.0 + JETTY_SIDE_M))
    return result


def write_town(grid, buildings: list, raster_count: int, out: Path, area: dict, roads=None, street_cut=None, ways=()) -> dict | None:
    """Plan 0009, phase 2 (R6, R10): data/geo/build/town/ (geodata/town.py) from
    buildings_of_2019(). None when there are none. The boxes stay out of the
    asphalt of the streets of the traffic (street_cut: report 0035, D-0035-05)."""
    if not buildings:
        return None
    from geodata import town
    palette = load_json(ROOT / "data" / "world" / "palette.json")
    chunks, tall, numbers = town.make(buildings, lambda x, z: grid.sample(x, z), palette, float(area["chunk_size_m"]),
                                      road_cut_of(roads) if roads else None, street_cut, all_roads_cut_of(roads, ways) if roads else None)
    if street_cut is not None:
        log(f"town: {numbers['on_streets']['cut']} boxes cut at the streets of the traffic, and "
            f"{numbers['on_streets']['gone']} with too little area left are out")
    if "on_roads" in numbers:
        log(f"town: {numbers['on_roads']['cut']} more boxes cut at the other roads and the hẻm, and "
            f"{len(numbers['on_roads']['gone'])} that are more than half on a road are out")
    numbers["raster"] = raster_count
    numbers["written"] = town.write(out / "town", chunks, float(area["chunk_size_m"]), tall, numbers["far_color"],
                                    numbers["foot_shade"])
    index = load_json(out / "town" / "index.json")
    write_json(out / "town" / "index.json", index | {"numbers": numbers})
    log(f"town: {numbers['written']} boxes in {numbers['chunks']} chunks ({numbers['tall']} tall), far color {numbers['far_color']}, roofs {numbers['roofs']}, "
        f"{numbers['hidden_walls']} of {numbers['walls']} walls hidden by a neighbor")
    return numbers


def write_fronts(grid, out: Path) -> None:
    """Plan 0036 (R1, R4, R7): the fronts of the town, with the houses on the lots
    of the last lots.json. After tools/city/lots.py, run tools/geo/fronts.py again."""
    import fronts as fronts_tool
    numbers = fronts_tool.write(out, lambda x, z: grid.sample(x, z))
    write_keep_import(out / "town" / "lots.png")
    log(f"town: {numbers['with_front']} of {numbers['buildings']} buildings have a front ({100 * numbers['share']:.1f} %), "
        f"{numbers['lots']} lots, {numbers['signs']} signs")


def level_places(grid, landmarks_config, found_by_id) -> None:
    """Cuts the ground under each known place with a stand-in to the lowest
    point of its outline (or of its plaza), and writes "base_height" (0.1 m
    over it) in the record of the place (plan 0008, R2)."""
    from shapely.geometry import Point, Polygon

    for landmark in landmarks_config:
        place = landmark.get("place")
        record = found_by_id.get(landmark["id"])
        if not place or place.get("status") == "Check" or not record or not record.get("found"):
            continue
        if place.get("kind") not in ("statue", "tower", "villa", "column", "shrine"):
            continue
        plaza = place.get("sizes", {}).get("plaza_radius")
        if plaza:
            x, z = record["position"]
            shape = Point(x, -z).buffer(float(plaza["value"]) + 0.5, 32)
        elif record.get("outline"):
            shape = Polygon([(x, -z) for x, z in record["outline"]]).buffer(0.8)
        else:
            continue
        ring = np.array(shape.exterior.coords)
        lowest = float(np.min(grid.sample(ring[:, 0], -ring[:, 1])))
        mask = terrain.rasterize(grid, [shape])
        grid.heights[mask] = lowest
        # Round the base, the ground is not higher than a slope of BASE_SIDE_GRADE
        # up from the base: a cut, with no wall of ground over the edge of the base.
        side = terrain.rasterize(grid, [shape.buffer(BASE_SIDE_M)]) & ~mask
        rows, cols = np.nonzero(side)
        if rows.size:
            x = grid.x0 + cols * grid.step
            z = grid.z0 + rows * grid.step
            d = shapely.distance(shape, shapely.points(x, -z))
            grid.heights[rows, cols] = np.minimum(grid.heights[rows, cols], lowest + BASE_SIDE_GRADE * d)
        record["base_height"] = round(lowest + 0.1, 2)
        log(f"{landmark['id']}: the ground under it is level at {lowest:.2f} m ({int(mask.sum())} cells)")



def level_approaches(grid, landmarks_config, found_by_id, roads) -> None:
    """Report 0009, D-0009-19: from the top of the stairs of a place to the
    place, the ground is not higher than the base of the place (a crest of
    ground on the islet of Hòn Bà hid the lower half of the temple from the
    stairs). The area is the convex hull of the top end of each way of the
    stairs (half its width and 1 m round it) and the outline of the place; past
    it the ground is not higher than a slope of BASE_SIDE_GRADE up from the
    base, as level_places() cuts round a base. It runs after level_places()
    (the base) and before cut_stairs() (the stairs follow the new ground)."""
    by_id = {road.id: road for road in roads}
    for landmark in landmarks_config:
        place = landmark.get("place")
        record = found_by_id.get(landmark["id"])
        if not place or not record or "base_height" not in record or not record.get("outline"):
            continue
        outline = Polygon([(x, -z) for x, z in record["outline"]])
        middle = outline.centroid
        level = float(record["base_height"]) - 0.1
        for way_id in place.get("stairs", []):
            road = by_id.get(int(way_id))
            if road is None or road.points is None or len(road.points) < 2:
                continue
            ends = [road.points[0], road.points[-1]]
            top = min(ends, key=lambda p: math.hypot(p[0] - middle.x, p[1] - middle.y))
            area = shapely.Point(float(top[0]), float(top[1])).buffer(road.width / 2.0 + 1.0).union(outline).convex_hull
            cells = terrain.rasterize(grid, [area])
            high = cells & (grid.heights > level)
            grid.heights[high] = level
            side = terrain.rasterize(grid, [area.buffer(BASE_SIDE_M)]) & ~cells
            rows, cols = np.nonzero(side)
            if rows.size:
                x = grid.x0 + cols * grid.step
                z = grid.z0 + rows * grid.step
                d = shapely.distance(area, shapely.points(x, -z))
                grid.heights[rows, cols] = np.minimum(grid.heights[rows, cols], level + BASE_SIDE_GRADE * d)
            log(f"{landmark['id']}: the ground from the top of the stairs {way_id} to the place is at most at its base "
                f"({level:.2f} m, {int(high.sum())} cells lower)")


def beach_wall_lines(areas, roads, buildings, projection, config_path: Path) -> list[list[list[float]]]:
    """The lines ([x, z] of the game) of the low walls of the beach of the
    showcase: the edges of the walk that face the beach (showcase_module.make)
    and the ways of the part "walls" of data/showcase/bai_truoc.json."""
    config = load_json(config_path)
    lines = []
    if config.get("ground") and len(config.get("outline", [])) >= 3:
        outline = Polygon([(x, -z) for x, z in config["outline"]])
        found = [(f"{a.kind}/{a.id}", a.tags, to_map_geometry(a.geometry, projection)) for a in areas]
        lines += [w["points"] for w in showcase_module.make(config["ground"], found, roads, buildings, outline)["walls"]]
    by_id = {road.id: road for road in roads}
    for wall in config.get("walls", []):
        for way in wall.get("ways", []):
            road = by_id.get(int(way))
            if road is not None and road.points is not None and len(road.points) >= 2:
                lines.append([[float(x), float(-y)] for x, y in road.points])
    return lines


def write_showcase(areas, roads, buildings, projection, out: Path, config_path: Path) -> dict:
    """The ground of the showcase of Bãi Trước (plan 0026, R3, R4): showcase_ground.png
    (R the lawns, G the paving, on cells of "cell_m") and showcase.json (the
    place of the mask, the raised lawns, and the low wall along the beach)."""
    from PIL import Image

    if not config_path.exists():
        return {}
    config = load_json(config_path)
    ground = config.get("ground")
    if not ground or len(config.get("outline", [])) < 3:
        return {}
    outline = Polygon([(x, -z) for x, z in config["outline"]])
    found = [(f"{a.kind}/{a.id}", a.tags, to_map_geometry(a.geometry, projection)) for a in areas]
    result = showcase_module.make(ground, found, roads, buildings, outline)
    record = {"note": "Made by tools/geo/build.py from the part \"ground\" of data/showcase/bai_truoc.json. "
                      "Do not change by hand.",
              "planters": result["planters"], "walls": result["walls"], "areas": result.get("areas", {})}
    if result.get("mask") is not None:
        Image.fromarray(result["mask"], "RGBA").save(out / "showcase_ground.png")
        write_keep_import(out / "showcase_ground.png")
        record["ground"] = {"file": "showcase_ground.png", "x0": result["x0"], "z0": result["z0"],
                            "step": result["step"], "columns": result["columns"], "rows": result["rows"]}
    write_json(out / "showcase.json", record)
    log(f"showcase: {record['areas'].get('lawn_m2', 0)} m² of lawn, {record['areas'].get('paving_m2', 0)} m² of "
        f"paving, {len(record['planters'])} raised lawns, {len(record['walls'])} walls along the beach")
    return {"problems": result.get("problems", [])}


def world_place_footprint(place: dict) -> list[tuple[float, float]]:
    """The footprint of the body of a model of World at its place (x and z of
    the game): its "outline" when the place gives one (the outline of the
    building in OpenStreetMap: the box of a building with wings can cover a
    lane behind a wing), else its box from its back to its front (z <= 0 in
    the model)."""
    if place.get("outline"):
        return [(float(x), float(z)) for x, z in place["outline"]]
    fx, fz = place["facing"]
    norm = math.hypot(fx, fz)
    fx, fz = fx / norm, fz / norm
    yaw = math.atan2(fx, fz)
    ax, az = math.cos(yaw), -math.sin(yaw)  # the x axis of the model in the game
    x0, x1, z0, _z1 = place["box"]
    # The level ground past each side of the box ("level_sides_m"): on a slope
    # the grid of 2 m mixes the higher ground next to a side into the corners
    # of the front (report 0026, PT-71: Cao ốc Sen Biển, 0.14 m).
    side = float(place.get("level_sides_m", 0.0))
    x0, x1 = x0 - side, x1 + side
    ox = place["front"][0] - place.get("front_middle_x", 0.0) * ax
    oz = place["front"][1] - place.get("front_middle_x", 0.0) * az
    # The level ground in front of the model to its street (report 0026, D-0026-13).
    front = float(place.get("forecourt_m", 0.0))
    return [(ox + x * ax + z * fx, oz + x * az + z * fz) for x, z in ((x0, z0), (x1, z0), (x1, front), (x0, front))]


def level_world_places(grid, folder, roads=(), walk_cells=None) -> np.ndarray | None:
    """Makes the ground level under each model of World of the places files
    (plan 0026, D3), at the height of the ground at the middle of its front,
    and LEVEL_MARGIN_M round its box. Where the margins of two models meet,
    a cell takes the level of the nearest model. Round the level ground, the
    ground changes by not more than BASE_SIDE_GRADE to the level, and no slope
    goes onto the level ground of a model. A model against a hill
    ("keep_higher": true, Hải Âu) keeps all the ground that is higher than
    its level, also under it: the level only fills the lower ground. The hill
    and the lane behind it stay (the grid of 2 m mixes the cells under a
    model into a lane next to its wall), and the walls of the model hide the
    hill inside it. Returns the cells of the level ground, or None."""
    from shapely.geometry import Polygon

    places = []
    for path in sorted(Path(folder).glob("*.json")) if Path(folder).exists() else []:
        places += [p for p in load_json(path).get("places", []) if "box" in p]
    from shapely.geometry import LineString
    road_lines = [LineString([(float(q[0]), float(q[1])) for q in r.points]).buffer(r.width / 2.0)
                  for r in roads if len(r.points) >= 2 and r.type not in ("footway", "path", "steps", "pedestrian")]
    if not places:
        return None
    cores = [Polygon([(x, -z) for x, z in world_place_footprint(p)]) for p in places]
    # The level is the ground at the front, or at "level_at" (a point of the
    # sidewalk of its street, report 0026, D-0026-13: Hải Âu stood 9.8 m over Hạ
    # Long, and a bank of earth hid its ground storey).
    levels = [float(grid.sample(np.array([p.get("level_at", p["front"])[0]]),
                                np.array([p.get("level_at", p["front"])[1]]))[0]) for p in places]
    core_masks = [terrain.rasterize(grid, [c]) for c in cores]
    # The margin (the ground between two cells of the grid, 2 m, mixes their heights).
    margins = [terrain.rasterize(grid, [c.buffer(LEVEL_MARGIN_M)]) for c in cores]
    any_core = np.logical_or.reduce(core_masks)
    shared = np.logical_or.reduce(margins) & ~any_core
    rows, cols = np.nonzero(shared)
    level_masks = [m.copy() for m in core_masks]
    if rows.size:
        points = shapely.points(grid.x0 + cols * grid.step, -(grid.z0 + rows * grid.step))
        distance = np.stack([np.where(margins[i][rows, cols], shapely.distance(c, points), np.inf)
                             for i, c in enumerate(cores)])
        owner = np.argmin(distance, axis=0)
        for i in range(len(places)):
            level_masks[i][rows[owner == i], cols[owner == i]] = True
    for i, place in enumerate(places):
        if place.get("keep_higher"):
            # Inside its outline the ground is level (cut and fill); the cells
            # near another road keep their height (Hẻm 2 Hải Đăng runs along the
            # east wall of Hải Âu, and the grid of 2 m mixes the cells under the
            # model into it); outside it, the level only fills the lower ground.
            keep = terrain.rasterize(grid, [r.buffer(ROAD_KEEP_M) for r in road_lines]) if road_lines else np.zeros_like(core_masks[i])
            level_masks[i] = (core_masks[i] & ~keep) | (level_masks[i] & (grid.heights <= levels[i]))
    # A model does not change the sidewalks: its forecourt goes to the edge of
    # the sidewalk of its street (report 0026, D-0026-13), and its level sides
    # stop at the sidewalk of a side way (D-0026-36: the curb west of the hall
    # with the orange roof was a step of 8 m).
    if walk_cells is not None:
        for i, place in enumerate(places):
            if float(place.get("forecourt_m", 0.0)) > 0.0 or float(place.get("level_sides_m", 0.0)) > 0.0:
                level_masks[i] &= ~walk_cells
    all_level = np.logical_or.reduce(level_masks)
    before = grid.heights.copy()
    for i, place in enumerate(places):
        grid.heights[level_masks[i]] = levels[i]
    for i, place in enumerate(places):
        forecourt_ramp(grid, place, level_masks[i], levels[i], before)
    for i, place in enumerate(places):
        shape = cores[i].buffer(LEVEL_MARGIN_M)
        side = terrain.rasterize(grid, [shape.buffer(BASE_SIDE_M)]) & ~all_level
        # The side slope does not change the ground under a sidewalk of the
        # showcase either (report 0026, D-0026-27: round the hall by Hạ Long it
        # pulled the sidewalk down, a step of 0.6 m at its outer edge).
        if walk_cells is not None:
            side &= ~walk_cells
        rows, cols = np.nonzero(side)
        if rows.size:
            x = grid.x0 + cols * grid.step
            z = grid.z0 + rows * grid.step
            d = shapely.distance(shape, shapely.points(x, -z))
            high = np.inf if place.get("keep_higher") else BASE_SIDE_GRADE * d
            change = np.clip(grid.heights[rows, cols] - levels[i], -BASE_SIDE_GRADE * d, high)
            grid.heights[rows, cols] = levels[i] + change
        log(f"{place['id']}: the ground under it is level at {levels[i]:.2f} m ({int(level_masks[i].sum())} cells)")
    return all_level


def forecourt_ramp(grid, place: dict, mask, level: float, before) -> None:
    """The forecourt of a model ("forecourt_m" in front of its front) goes
    from the level of the model at its front to the ground where the level
    ground ends in front of it (the sidewalk of its street, before the
    level), in a straight ramp: a street that climbs along a wide model
    has no step to the forecourt (report 0026, D-0026-13: Hạ Long climbs 2 m
    along Hải Âu, and it curves)."""
    depth = float(place.get("forecourt_m", 0.0))
    if depth <= 0.0:
        return
    fx, fz = place["facing"]
    norm = math.hypot(fx, fz)
    fx, fz = fx / norm, fz / norm
    rows, cols = np.nonzero(mask)
    x = grid.x0 + cols * grid.step
    z = grid.z0 + rows * grid.step
    ahead = (x - place["front"][0]) * fx + (z - place["front"][1]) * fz
    front = ahead > 0.0
    if not front.any():
        return
    rows, cols, x, z, ahead = rows[front], cols[front], x[front], z[front], ahead[front]
    # March forward to the first point out of the level ground.
    step = grid.step / 2.0
    rest = np.full(len(x), np.nan)
    edge = np.zeros(len(x))
    for k in range(1, int((depth + 2.0 * grid.step) / step) + 1):
        px = x + k * step * fx
        pz = z + k * step * fz
        col = np.clip(np.round((px - grid.x0) / grid.step).astype(int), 0, grid.shape[1] - 1)
        row = np.clip(np.round((pz - grid.z0) / grid.step).astype(int), 0, grid.shape[0] - 1)
        out = np.isnan(rest) & ~mask[row, col]
        rest[out] = k * step
        edge[out] = before[row[out], col[out]]
    done = ~np.isnan(rest)
    t = np.clip(ahead[done] / (ahead[done] + rest[done]), 0.0, 1.0)
    grid.heights[rows[done], cols[done]] = level + t * (edge[done] - level)


def cut_stairs(grid, landmarks_config, found_by_id, roads) -> None:
    """The ground under the stairs and the route of each known place (plan
    0008, R6, R15): along the line of each way, the ground climbs not more than
    terrain.MAX_STEPS_GRADE, so the steps of the game can follow it and the
    player can walk up. Each cell within the half width of the steps and 1.5
    cells of the line takes the height of the nearest point of the line. The
    two ends keep the height of the ground, and the cells past an end keep
    theirs. The other roads near the steps set their surfaces before, so this
    pass comes last."""
    by_id = {road.id: road for road in roads}
    for landmark in landmarks_config:
        place = landmark.get("place")
        record = found_by_id.get(landmark["id"])
        if not place or place.get("status") == "Check" or not record or not record.get("found"):
            continue
        # The stairs and the other ways of the route to the place (a footway on
        # a steep slope had a side slope of 52 degrees within 0.5 m of its line).
        # A way of the route on the plaza is not cut: the plaza is level (R2).
        stairs = [int(w) for w in place.get("stairs", [])]
        # The stairs come last: where two bands meet, the stairs keep their profile.
        ways = list(dict.fromkeys([int(w) for w in place.get("route", []) if int(w) not in stairs] + stairs))
        plaza = place.get("sizes", {}).get("plaza_radius")
        for way_id in ways:
            road = by_id.get(int(way_id))
            if road is None or road.points is None or len(road.points) < 2:
                continue
            if plaza and way_id not in stairs:
                cx, cz = record["position"]
                near = np.hypot(road.points[:, 0] - cx, -road.points[:, 1] - cz).min()
                if near < float(plaza["value"]) + 2.0:
                    continue
            x, z = _dense_line(road.points[:, 0], -road.points[:, 1], 0.5)
            ground = grid.sample(x, z)
            spacing = np.hypot(np.diff(x), np.diff(z))
            profile = terrain.limit_grade_exact(ground, spacing, terrain.MAX_STEPS_GRADE, terrain.MAX_STEPS_CUT_M,
                                                keep_ends=True)
            band = road.width / 2.0 + grid.step * 1.5
            rows, cols = grid.shape
            c0 = max(0, int((x.min() - band - grid.x0) / grid.step))
            c1 = min(cols - 1, int((x.max() + band - grid.x0) / grid.step) + 1)
            r0 = max(0, int((z.min() - band - grid.z0) / grid.step))
            r1 = min(rows - 1, int((z.max() + band - grid.z0) / grid.step) + 1)
            gx, gz = np.meshgrid(grid.x0 + np.arange(c0, c1 + 1) * grid.step, grid.z0 + np.arange(r0, r1 + 1) * grid.step)
            d2 = (gx[..., None] - x) ** 2 + (gz[..., None] - z) ** 2
            nearest = np.argmin(d2, axis=-1)
            distance = np.sqrt(np.take_along_axis(d2, nearest[..., None], axis=-1)[..., 0])
            # Report 0009, D-0009-19: the band joins the ground over STAIRS_BLEND_CELLS
            # cells past its edge (a hard edge cell by cell had the edge of a saw).
            blend = grid.step * STAIRS_BLEND_CELLS
            weight = np.clip((band + blend - distance) / blend, 0.0, 1.0)
            weight = weight * weight * (3.0 - 2.0 * weight)
            # A cell past an end of the line keeps its ground: the ground after the end joins it.
            for end, before in ((0, 1), (len(x) - 1, len(x) - 2)):
                out_x, out_z = x[end] - x[before], z[end] - z[before]
                past = ((gx - x[end]) * out_x + (gz - z[end]) * out_z) > 0.0
                weight[(nearest == end) & past] = 0.0
            inside = weight >= 1.0
            block = grid.heights[r0:r1 + 1, c0:c1 + 1]
            block[:] = block * (1.0 - weight) + profile[nearest] * weight
            change = float(np.max(np.abs(profile - ground)))
            log(f"{landmark['id']}: the ground under the way {way_id} climbs {terrain.MAX_STEPS_GRADE} at most"
                f" ({int(inside.sum())} cells, {change:.1f} m of change at most)")


def _dense_line(x: np.ndarray, z: np.ndarray, step: float) -> tuple[np.ndarray, np.ndarray]:
    """The points of a line, with a point each "step" m or less."""
    xs, zs = [x[0]], [z[0]]
    for i in range(1, len(x)):
        n = max(1, int(np.ceil(np.hypot(x[i] - x[i - 1], z[i] - z[i - 1]) / step)))
        t = np.arange(1, n + 1) / n
        xs.extend(x[i - 1] + (x[i] - x[i - 1]) * t)
        zs.extend(z[i - 1] + (z[i] - z[i - 1]) * t)
    return np.asarray(xs), np.asarray(zs)


def write_cover(grid, raw, out, projection, land_mask, area, found_by_id, place_mask=None, road_mask=None,
                canopy=None, map_road_mask=None) -> dict | None:
    """The land cover and the canopy heights (report 0005, D-0005-09; plan 0020,
    D8): cover.png (on the grid of surface.png: R tree cover, G bushes, B grass,
    A bare ground), canopy.png (the canopy height for the trees and the bushes
    of the game), and two maps for the report. None when landcover.py did not run."""
    if not ((raw / "worldcover.tif").exists() and (raw / "canopy.tif").exists()):
        return None
    classes = terrain.load_raster(grid, raw / "worldcover.tif", projection, terrain.Resampling.nearest)
    classes = np.nan_to_num(classes, nan=0.0).astype(np.uint8)
    if canopy is None:
        canopy = terrain.load_raster(grid, raw / "canopy.tif", projection, terrain.Resampling.max)
    masks = landcover.cover_masks(classes, canopy, land_mask)
    if place_mask is not None:
        # No trees and no bushes on the paved places: the ground there is the town ground.
        for name in masks:
            masks[name] &= ~place_mask
    every = int(area["land_mask_grid_m"] / grid.step)
    landcover.write_cover(masks, every, out / "cover.png")
    write_keep_import(out / "cover.png")
    canopy_place = landcover.write_canopy(grid, canopy, land_mask, out / "canopy.png")
    write_keep_import(out / "canopy.png")
    landcover.draw_cover_map(out / "cover_map.png", classes, every * 2)
    landcover.draw_canopy_map(out / "canopy_map.png", canopy, land_mask, every * 2)
    write_keep_import(out / "cover_map.png")
    write_keep_import(out / "canopy_map.png")
    allowed = masks["tree"] & ~road_mask if road_mask is not None else masks["tree"]
    before = masks["tree"] & ~map_road_mask if map_road_mask is not None else None
    rows, cols = landcover.tree_places(canopy, grid.step, allowed, before=before)
    tops = landcover.write_trees(out / "canopy_trees.json", grid, canopy, rows, cols)
    hills = {}
    for hill_id, (radius, lowest) in COVER_HILLS.items():
        record = found_by_id.get(hill_id)
        if not record or not record.get("found"):
            continue
        cx = (record["position"][0] - grid.x0) / grid.step
        cz = (record["position"][1] - grid.z0) / grid.step
        r = radius / grid.step
        r0, r1 = max(int(cz - r), 0), min(int(cz + r) + 1, grid.shape[0])
        c0, c1 = max(int(cx - r), 0), min(int(cx + r) + 1, grid.shape[1])
        yy, xx = np.mgrid[r0:r1, c0:c1]
        area_mask = np.zeros(grid.shape, dtype=bool)
        area_mask[r0:r1, c0:c1] = ((yy - cz) ** 2 + (xx - cx) ** 2 <= r * r) & (grid.heights[r0:r1, c0:c1] > lowest)
        area_mask &= land_mask
        inside = area_mask[rows, cols] if rows.size else np.zeros(0, dtype=bool)
        hills[hill_id] = landcover.shares(masks, classes, area_mask) | {
            "name": record.get("name_vi", hill_id), "area_m2": round(float(area_mask.sum()) * grid.step ** 2),
            "trees": int(inside.sum())}
    info = load_json(raw / "landcover.json") if (raw / "landcover.json").exists() else {}
    log(f"cover: {int(rows.size)} trees on the open land; " +
        ", ".join(f"{k} {v['tree'] * 100:.0f} % trees, {v['bush'] * 100:.0f} % bushes" for k, v in hills.items()))
    return {"world": {"file": "cover.png", "canopy": canopy_place, "trees": "canopy_trees.json"},
            "hills": hills, "trees": tops,
            "clear_m2": round(float(place_mask.sum()) * grid.step ** 2) if place_mask is not None else 0, "info": info, "canopy_values": canopy}


GROUP_NAMES = {"bai_truoc_road": "Quang Trung (Bãi Trước)", "coast_roads": "Thùy Vân, Hạ Long, Trần Phú",
               "named_roads": "Trần Hưng Đạo, Ba Cu", "street": "The other main roads",
               "park_bai_truoc": "The park of Bãi Trước", "parks": "The other parks", "osm": "The trees of OSM"}


def cover_report_lines(cover: dict) -> list[str]:
    info = cover.get("info", {})
    years = info.get("canopy", {}).get("image_years", {})
    lines = ["## Land cover and trees (report 0005, D-0005-09; plan 0020, D8)", "",
             f"- Sources: {info.get('worldcover', {}).get('name', 'ESA WorldCover 2021')} (10 m classes) and "
             f"{info.get('canopy', {}).get('name', 'the Meta and WRI canopy height maps')} (about 1 m, kept on a grid of "
             f"{info.get('canopy', {}).get('step_m', 2)} m with the highest value). Both CC BY 4.0.",
             f"- The canopy images over the play area are from {years.get('first', '?')} to {years.get('last', '?')} "
             f"(decimal years, mean {years.get('mean', '?')}).",
             f"- A canopy of {landcover.TREE_MIN_M:.0f} m or more is a tree, and a canopy of {landcover.BUSH_MIN_M} m to "
             f"{landcover.TREE_MIN_M:.0f} m in tree cover is a bush (WorldCover has almost no shrubland here). Grassland "
             f"and bare ground show the ground (R10a). The built-up and the cropland classes keep the rules of the town "
             f"and of `trees.json`.",
             f"- {cover['trees']['count']} trees on the open land, with a mean height of {cover['trees']['mean_height_m']} m "
             f"and a mean crown radius of {cover['trees']['mean_radius_m']} m (`canopy_trees.json`, R10a). A tree stands on "
             f"the highest canopy first, then on the lower canopy, at a spacing of {landcover.SPACING_PER_M} of its height "
             f"({landcover.SPACING_MIN_M:.0f} m to {landcover.SPACING_MAX_M:.0f} m): the map has one height top for each "
             f"group of crowns. The crown of a tree is the canopy that is nearer to it than to another tree.",
             f"- No trees and no bushes on {cover.get('clear_m2', 0) / 1e4:.1f} ha of paved places and platforms (the OSM "
             f"areas and the landmarks of `data/geo/clearings.json`), and no tree trunks on the roads and the paths "
             f"(report 0020, D-0020-01).",
             "", "| Hill | Area (km²) | Tree cover | Bushes | Grass | Bare | Trees | WorldCover classes |", "|---|---|---|---|---|---|---|---|"]
    for hill in cover.get("hills", {}).values():
        classes = ", ".join(f"{k} {v * 100:.0f} %" for k, v in sorted(hill["classes"].items(), key=lambda kv: -kv[1]))
        lines.append(f"| {hill['name']} | {hill['area_m2'] / 1e6:.2f} | {hill['tree'] * 100:.0f} % | {hill['bush'] * 100:.0f} % | "
                     f"{hill['grass'] * 100:.0f} % | {hill['bare'] * 100:.0f} % | {hill['trees']} | {classes} |")
    lines += ["", "The hills: the land within 1.1 km of the top of Núi Lớn and 0.7 km of the top of Núi Nhỏ, higher than 20 m.",
              "", "![The WorldCover classes](cover_map.png)", "",
              "Dark green: tree cover. Yellow: grassland. Red: built-up. Gray: bare. Blue: water. Light green: mangroves.",
              "", "![The canopy height](canopy_map.png)", "",
              "Light green (1 m) to dark green (25 m or more): the canopy height. Gray: land with no canopy. Blue: the sea."]
    street = cover.get("street")
    if street:
        lines += ["", "The street and park trees and the canopy map (report 0020, D-0020-03): on the roads of my photos "
                  "and in the park of Bãi Trước the rows stay, and a tree moves to the nearest tree top of the canopy "
                  "map within 6 m; on the other roads and in the other parks, a tree stands only on a tree top of the map. "
                  f"\"Not in the map\": no canopy of {landcover.STREET_MIN_M:.0f} m or more within "
                  f"{landcover.STREET_RADIUS_M:.0f} m.", "",
                  "| Group | Trees | Moved to a tree top | Not in the map |", "|---|---|---|---|"]
        for group, values in street.items():
            n = max(values["count"], 1)
            lines.append(f"| {GROUP_NAMES.get(group, group)} | {values['count']} | {values['snapped'] * 100 / n:.0f} % | "
                         f"{values['missing'] * 100 / n:.0f} % |")
    return lines


def homestay_record(home: dict) -> dict:
    record = {"found": home["found"], "problems": home["problems"], "coast_road": home.get("coast_road", "")}
    if "lighthouse_road" in home:
        record["lighthouse_road"] = {"length_m": home["lighthouse_road"]["length_m"],
                                     "points": map_to_game(home["lighthouse_road"]["points"])}
    if "curve" in home:
        c = home["curve"]
        record["curve"] = {"start": map_to_game([c["start"]])[0], "end": map_to_game([c["end"]])[0],
                           "start_distance_m": round(c["start_distance_m"], 1),
                           "end_distance_m": round(c["end_distance_m"], 1), "turn_deg": round(c["turn_deg"], 1)}
    record["candidates"] = [{"number": i + 1, "osm": f"way/{c['road'].id}", "name": c["road"].name,
                             "type": c["road"].type, "width": c["road"].width, "angle_diff_deg": c["angle_diff_deg"],
                             "junction": map_to_game([c["junction"]])[0]} for i, c in enumerate(home["candidates"])]
    if home["found"]:
        hem = home["hem"]
        record["homestay_hem"] = {"osm": f"way/{hem.id}", "name": hem.name, "type": hem.type, "width": hem.width,
                                  "length_m": round(hem.length, 1), "points": map_to_game(hem.points)}
        record["blocks"] = home["blocks"]
    return record


def write_report(path, world, data, roads, block_list, buildings, found, home, problems, town_change, dem_max, raw,
                 rock_cells=0, out=None, anchor_list=None, works=None, sea_objects=None, tree_record=None,
                 tree_counts=None, cover_record=None, water_numbers=None, asphalt_numbers=None):
    manifest = load_json(raw / "manifest.json") if (raw / "manifest.json").exists() else {"files": []}
    lines = ["# Geodata report", "", f"Made by `tools/geo/build.py` on {datetime.date.today().isoformat()}.", ""]
    lines += ["## Extents", "", "| Item | Value |", "|---|---|",
              f"| Box (degrees) | {world['bbox']['south']}° to {world['bbox']['north']}° N, {world['bbox']['west']}° to {world['bbox']['east']}° E |",
              f"| OSM data (degrees) | {data.lat_range[0]:.5f}° to {data.lat_range[1]:.5f}° N, {data.lon_range[0]:.5f}° to {data.lon_range[1]:.5f}° E |",
              f"| Game X (m) | {world['map_extents_m']['x'][0]} to {world['map_extents_m']['x'][1]} |",
              f"| Game Z (m) | {world['map_extents_m']['z'][0]} to {world['map_extents_m']['z'][1]} |",
              f"| Origin | {world['origin']['lat']}° N, {world['origin']['lon']}° E (UTM 48N {world['origin']['utm_e']:.0f} E, {world['origin']['utm_n']:.0f} N) |",
              f"| Height chunks | {len(world['chunks'])} ({sum(1 for c in world['chunks'] if c['land'])} with land) |",
              f"| Highest DEM sample | {dem_max:.1f} m |",
              f"| Mean height change in towns (buildings removed) | {town_change:.2f} m |", ""]
    counts: dict[str, list] = {}
    for r in roads:
        counts.setdefault(r.type, []).append(r)
    total = sum(r.length for r in roads)
    if water_numbers is not None:
        lines += ["## The water of the land (report 0009, D-0009-16)", "",
                  f"{water_numbers['areas']} water areas of OpenStreetMap on the land ({water_numbers['area_m2'] / 1e4:.1f} ha), "
                  "flat at their level: the median of Copernicus in the outline, over the mean sea level "
                  "(`inland_water.json`). The ground goes 1 m under the level, not under a road. No tree and no box "
                  "of the town stands on the water.", "", "| Name | Area (m²) | Level (m) |", "|---|---|---|"]
        lines += [f"| {name} | {area_m2} | {level:+.2f} |" for name, area_m2, level in water_numbers["named"]]
        lines.append("")
    lines += ["## Roads", "", f"Total road length: {total / 1000:.1f} km. Roads with a width tag: "
              f"{sum(1 for r in roads if r.width_source == 'tag')} of {len(roads)}. Hẻm: {sum(1 for r in roads if r.hem)}.", "",
              "| Type | Roads | Length (km) |", "|---|---|---|"]
    for kind in sorted(counts, key=lambda k: -sum(r.length for r in counts[k])):
        lines.append(f"| {kind} | {len(counts[kind])} | {sum(r.length for r in counts[kind]) / 1000:.2f} |")
    if asphalt_numbers and asphalt_numbers["points"]:
        point_m2 = road_ground.POINT_M ** 2
        lines += ["", "### The ground on the asphalt (report 0009, D-0009-29)", "",
                  f"The streets of `routes.json` and their junctions, {asphalt_numbers['points'] * point_m2 / 1e4:.1f} ha of "
                  f"asphalt with a point each {road_ground.POINT_M} m. {asphalt_numbers['samples']} samples of the ground "
                  f"went down, the most by {asphalt_numbers['most_m']:.2f} m.", "",
                  "| Grid of the ground | Ground over the asphalt before | After |", "|---|---|---|"]
        for stride in road_ground.STRIDES:
            (n0, m0), (n1, m1) = asphalt_numbers["before"][stride], asphalt_numbers["after"][stride]
            lines.append(f"| {stride * world['grid']:.0f} m | {n0 * point_m2:.0f} m², at most {m0:.2f} m | "
                         f"{n1 * point_m2:.0f} m², at most {m1:.2f} m |")
    with_buildings = sum(1 for b in block_list if b["buildings"] > 0)
    lines += ["", "## Blocks and buildings", "", f"- Blocks: {len(block_list)}.",
              f"- Blocks with OSM building outlines: {with_buildings}.", f"- Buildings: {len(buildings)}.", ""]
    lines += ["## Landmarks", "", "| Landmark | Found | OSM | Position (game X, Z) | Height (m) | Note |", "|---|---|---|---|---|---|"]
    for r in found:
        if r["found"]:
            note = f"{r['candidates']} candidates" + (f", {r['distance_to_hint_m']} m from the hint" if "distance_to_hint_m" in r else "")
            lines.append(f"| {r['name_vi']} | yes | {r['osm']} | {r['position'][0]}, {r['position'][1]} | {r.get('height', '')} | {note} |")
        else:
            lines.append(f"| {r['name_vi']} | **no** | | | | {r['reason']} |")
    lines += ["", "## Homestay hẻm", ""]
    if home["found"]:
        hem = home["hem"]
        lines.append(f"Found: way {hem.id} ({hem.name or 'no name'}, {hem.type}, {hem.width} m wide, {hem.length:.0f} m long). "
                     f"Check it on `homestay_area.png`.")
    else:
        lines.append("Not found. See `homestay_area.png`.")
    if "curve" in home:
        lines.append(f"The first curve of the lighthouse road turns {home['curve']['turn_deg']:.0f}° between "
                     f"{home['curve']['start_distance_m']:.0f} m and {home['curve']['end_distance_m']:.0f} m from the bottom.")
    for i, c in enumerate(home["candidates"], start=1):
        lines.append(f"- Candidate {i}: way {c['road'].id} ({c['road'].name or 'no name'}), {c['angle_diff_deg']}° from the direction before the curve.")
    for p in home["problems"]:
        lines.append(f"- Problem: {p}")
    floor = world["sea_floor"]
    lines += ["", "## The sea floor, the rocks, and the Hòn Bà ridge (R8g, R8h)", "",
              (f"- The sea floor comes from the intertidal zone of the Sentinel-2 images and from GEBCO 2025: see "
               f"`intertidal_report.md`. Where both have no value near the coast, it slopes from {floor['coast_m']:+.1f} m "
               f"at the coastline to {floor['depth_m']:+.1f} m over {floor['slope_m']:.0f} m."
               if floor.get("source") == "intertidal and GEBCO" else
               f"- The sea floor slopes from {floor['coast_m']:+.1f} m at the coastline to {floor['depth_m']:+.1f} m "
               f"over {floor['slope_m']:.0f} m, then stays at {floor['depth_m']:+.1f} m."),
              f"- Rocks in the sea: {rock_cells} grid cells at {floor['rock_m']:+.1f} m."]
    for rock_coast in world.get("rock_coasts", []):
        lines.append(f"- The rocky coast {rock_coast['name']} (overrides.json): {rock_coast['area_m2']} m² of bare rock, "
                     "on the land and in the sea in front of it.")
    for shelf in world.get("rock_shelves", []):
        lines.append(f"- The flat rocks {shelf['name']} (overrides.json): {shelf['area_m2']} m² at "
                     f"{shelf['height_m']:+.2f} m, dry when the tide is lower.")
    if world.get("islands"):
        lines.append(f"- {len(world['islands'])} small islands with large boulders (up to "
                     f"{terrain.ISLAND_BOULDER_M:.1f} m) and trees on their tops.")
    ridge = world.get("hon_ba_ridge")
    if ridge:
        lines.append(f"- The ridge {ridge['name']} ({ridge['osm']}): {ridge['length_m']:.0f} m long, "
                     f"{ridge['width_m']:.0f} m wide, top at {ridge['top_m']:+.2f} m.")
        band = ridge.get("band")
        if band:
            lines.append(f"- The band of rocks {band['name']}: about {band['width_m']:.0f} m wide, {band['sea_cells']} "
                         f"grid cells in the sea, from {band['min_m']:+.2f} m (tide pools) to {band['max_m']:+.2f} m "
                         f"(outcrops).")
            flat = ridge["sand_flat"]
            lines.append(f"- The sand flat in front of the path: {flat['radius_m']:.0f} m around the beach end, at "
                         f"{flat['height_m']:+.2f} m ({flat['cells']} grid cells).")
    else:
        lines.append("- The Hòn Bà ridge is not in the data.")
    tide_report = out / "tide_report.md" if out else None
    if tide_report and tide_report.exists():
        lines.append("- The tide: see `tide_report.md`.")
        text = tide_report.read_text(encoding="utf-8")
        tide_problems = text.split("## Problems", 1)[1].strip().splitlines() if "## Problems" in text else []
        problems = problems + [f"tide: {p[2:]}" for p in tide_problems if p.startswith("- ")]
    else:
        lines.append("- The tide: `tide.json` is not there. Run tools/geo/tide.py before build.py.")
        problems = problems + ["tide.json is not there"]
    lines += ["", "## Roadworks (R11a)", ""]
    for w in works or []:
        corner = f" The homestay hẻm ({w['corner']['hem']}) is at {w['corner']['distance_m']:.0f} m." if "corner" in w else ""
        lines.append(f"- {w['road']}: the first {w['length_m']:.0f} m from the {w['from']}, {w['width_m']:.1f} m wide, "
                     f"planned to end in {w['planned_end']}.{corner}")
    if not works:
        lines.append("None.")
    if sea_objects is not None:
        pier = sea_objects["ferry_pier"]
        lines += ["", "## Objects on the sea (R13a)", "",
                  f"- {len(sea_objects['cargo_ships'])} cargo ships at anchor and "
                  f"{len(sea_objects['fishing_boats'])} fishing boats.",
                  f"- The ferry pier {pier['name']}: {', '.join(p['osm'] for p in pier['parts']) or 'not found'}.",
                  f"- Groynes and breakwaters from OSM: "
                  f"{', '.join(g['osm'] for g in sea_objects['groynes']['lines']) or 'none'}."]
    if tree_record is not None:
        lines += ["", "## Trees (R12a)", ""]
        lines += [f"- {kind}: {len(points)}" for kind, points in tree_record["types"].items()]
        lines.append("- From: " + ", ".join(f"{k} {v}" for k, v in sorted((tree_counts or {}).items())) + ".")
    if cover_record is not None:
        lines += [""] + cover_report_lines(cover_record)
    lines += [""] + anchors_module.report_lines(anchor_list or [])
    lines += ["## Corrections from overrides.json", ""]
    lines += [f"- {c}" for c in data.corrections] or ["None."]
    lines += ["", "## Problems with the data", ""]
    lines += [f"- {p}" for p in problems[:200]] or ["None."]
    if len(problems) > 200:
        lines.append(f"- And {len(problems) - 200} more.")
    lines += ["", "## Source files", "", "| File | Source | Date | SHA-256 | License |", "|---|---|---|---|---|"]
    for f in manifest.get("files", []):
        lines.append(f"| {f['file']} | {f['url']} | {f['date']} | `{f['sha256'][:16]}…` | {f['license']} |")
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--raw", type=Path, default=RAW)
    parser.add_argument("--out", type=Path, default=BUILD)
    parser.add_argument("--geo", type=Path, default=GEO)
    args = parser.parse_args()
    return build(args.raw, args.out, args.geo)


if __name__ == "__main__":
    sys.exit(main())
