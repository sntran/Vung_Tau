# The reference data of the town

This folder has the data of the whole town of Vũng Tàu that I use to build the
streets, the landmarks, and the houses. The game does not read these files.
The tools in `tools/city/` make them. The game data of the roads, the ground,
and the landmarks stays in `data/geo/`.

The game is set on 22 January 2019. Most open data is of today. Each file
below gives its date. To find the state of 2019, compare with
`buildings_2019.tif` (the buildings of 2019 from the images of 2019),
`osm_2019.json` (OpenStreetMap on 22 January 2019), and
`sentinel2_2019-01-28.png` (the satellite image six days after day 1).

All positions are in the game frame: x east, z south, in meters from the
origin of `data/geo/build/world.json` (UTM zone 48N, EPSG 32648). The play box
is `data/geo/area.json`.

## The files

| File | What it has | Source and date | License | Tool |
|---|---|---|---|---|
| `buildings_2019.tif` | A grid of 2 m in UTM 48N (origin and size in `buildings_2019.json`). Band 1: building presence in percent. Band 2: building height in decimeters. Band 3: the change after 2019 (1: new in 2023, 2: gone in 2023). | Google Open Buildings 2.5D Temporal v1, the model of 30 June 2019 and of 30 June 2023. The real detail is about 4 m. | CC BY 4.0 or ODbL 1.0 | `open_buildings.py` |
| `buildings_2019.json` | The grid, the source, and the counts: 9.4 km² of buildings in 2019, median height 7 m, 90 % under 13 m, highest 98 m. | as above | as above | `open_buildings.py` |
| `buildings_2019_map.png` | A preview of the heights of 2019. Grey: 6 m or less. Yellow: 12 m. Orange: 25 m. Red: 50 m. Dark: 100 m. Magenta: new after 2019. Cyan: gone after 2019. | as above | as above | `open_buildings.py` |
| `footprints.json` | 56 443 building outlines with the source dataset, the height and the floors (where known), the class, and the name. | Overture Maps, release 2026-11-18.0 (OSM, Google, Microsoft, and others). Today's data. | ODbL 1.0 | `overture.py` |
| `places.json` | 14 095 points of interest with the category and the confidence. | Overture Maps places, release 2026-11-18.0. Today's data. | CDLA Permissive 2.0 | `overture.py` |
| `streets.json` | 943 streets (one record for each name): the OSM ways, the classes, the length, and the length of each value of the tags lanes, width, oneway, surface, sidewalk, lit, maxspeed, and the old names. | The OSM extract of `data/geo/raw/osm.pbf` (24 October 2026). | ODbL 1.0 | `osm_details.py` |
| `features.json` | 1 375 named features (places of worship, markets, schools, hotels, parks, piers, viewpoints, memorials, beaches, peaks, named buildings) with their tags, their center, and for an area its size and the direction of its long side. | as above | ODbL 1.0 | `osm_details.py` |
| `street_widths.json` | The width of each road between the building fronts on its two sides, the left and right distances to the line of the OSM way, and a "sure" flag. A summary for each road type and for each street name. | Measured on `footprints.json` and `data/geo/build/roads.json`. | ODbL 1.0 | `street_widths.py` |
| `sentinel2_2019-01-28.png` | The true color image of the play box, 10 m for each pixel, with no clouds. Top left and size in the `.json` file. | Copernicus Sentinel-2 L2A, scene S2A_48PYS_20190128_0_L2A. | Copernicus terms: "Contains modified Copernicus Sentinel data 2019" | made by hand from the public COG (see the `.json`) |
| `osm_2019.json` | The roads and the buildings of OSM on 22 January 2019 with their main tags. | ohsome API (HeiGIT), the full OSM history. | ODbL 1.0 | `osm_2019.py` (CI) |
| `osm_changes.json` | The OSM roads and buildings that are new or gone between 22 January 2019 and today. | as above | ODbL 1.0 | `osm_2019.py` (CI) |
| `commons_photos.json` | An index of the open photos of the play area: the page, the file URL, the license, the author, the date, the camera place, and the nearest landmark. No photo is in the repo. | Wikimedia Commons (the camera places in the play box, and the category Vũng Tàu). | Each photo has its own license. Keep it with any copy (`assets/CREDITS.md`). | `commons.py` (CI) |
| `wikidata.json` | The Wikidata items that the OSM features name: heights, lengths, dates, and links. | Wikidata | CC0 | `commons.py` (CI) |
| `landmarks/` | One file for each landmark, market, monument, beach, and hill, and `street_details.md`: the address, the dates, the sizes, the shape, the materials and colors, the changes after 2019, and the photos. Each fact has the status Source (with its URL) or Check. `landmarks/photos.json` lists 29 Commons photos with their license, author, and date (read on 2026-12-03 by `commons.py`). | Web pages of news, travel, and religious sites, read on 2026-12-03. | Facts only, no copied text. Each photo has its own license. | none (notes) |

The workflow "City data" (`.github/workflows/city.yml`) runs `osm_2019.py`
and `commons.py`, because the workspace cannot reach the ohsome API,
Wikimedia Commons, and Wikidata. It commits their four files to this folder.
It also puts the license, the author, and the date of each Commons photo in
`landmarks/photos.json`. The OSM data of 2019 needs the secret
`OHSOME_API_KEY` of the repository (a free key of
https://account.heigit.org): the ohsome API 1 stopped on 30 November 2026,
and the API 2 asks for a key. The requests to Wikimedia give the page of
this repository as the contact, because Wikimedia asks for one.

## How to use the data

- **The height of a house of 2019**: take its outline from `footprints.json`,
  and the highest value of band 2 of `buildings_2019.tif` in the outline (where
  band 1 is over 50 %). A house with the value 1 in band 3 was not there in
  2019. One floor of a tube house is about 3.3 m to 3.6 m.
- **The width of a street**: `width_m` of `street_widths.json` where `sure`
  is true. It is the width from the building front to the building front: the
  carriageway, the two sidewalks, and the front yards. It is not the
  carriageway only. The median of the sure widths is about 4 m for a hẻm,
  8 m for a residential road, 17 to 19 m for a tertiary or secondary road,
  and 32 m for a primary road. Lê Lợi is about 19 m, Trần Hưng Đạo about 24 m,
  and Lê Hồng Phong about 33 m. Where a road has a park, the sea, or an empty
  lot on one side, the measure is not sure. Quang Trung, Hạ Long, and Thùy
  Vân (the roads along the sea) have no sure width for this reason.
- **The shape of a landmark**: `size` in `features.json` gives the area, the
  long side, the short side, and the direction of the long side from north.
  The sources of the landmarks are in `docs/content/reference/landmarks.md`.
- **The look of the town in 2019**: `sentinel2_2019-01-28.png`, the photos of
  2017 to 2021 in `commons_photos.json`, and the Mapillary index in
  `data/geo/raw/mapillary.json`.
- **The sun and the tide**: the game computes them already
  (`scripts/geo/sun_position.gd`, `data/geo/build/tide.json`).

Do not put the name of a real business from `places.json` or
`features.json` in the game (AGENTS.md, section 4).

## The raw files

The large files are not in the repo. They are in the project folder
`/mnt/project-files/vung-tau-data/`:

- `open_buildings/open_buildings_2019.tif` and `open_buildings_2023.tif`: the
  three bands of Open Buildings at 1 m.
- `overture/buildings.geojson`, `segments.geojson`, and `places.geojson`: all
  the columns of Overture Maps for the play box, in longitude and latitude.

Run `python tools/city/open_buildings.py --from-raw` to make the game file
again from the raw files.

## What is not here

- **Real road widths**: OSM has a width tag on only 9 roads of the play
  area, and Overture has widths on only 19 of its 6 494 segments. The widths here are between
  the building fronts.
- **The carriageway, the sidewalks, the medians, and the lane markings**: no
  open data has them for this town. Use the street photos.
- **A terrain model better than 30 m**: only Copernicus GLO-30 and the other
  30 m models are open for this area. No open lidar is available.
- **Aerial photos better than 10 m of 2019**: the open satellite images
  (Sentinel-2, Landsat) are 10 m to 30 m. The images of 0.5 m are not open.
- **The town of about 1997** (Lê Lợi and the old Cầu Đá in front of the Hải
  Âu hotel): no open map or image of that time is available. Old photos and
  my memories are the only sources.
