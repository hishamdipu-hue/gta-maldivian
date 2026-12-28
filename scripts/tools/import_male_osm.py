#!/usr/bin/env python3
"""Convert OSM XML or OSM GeoJSON to the Godot Maldivian runtime map format."""

from __future__ import annotations

import argparse
import json
import math
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
from collections import defaultdict
from pathlib import Path
from typing import Any

ORIGIN_LAT = 4.1750
ORIGIN_LON = 73.5093
METERS_PER_DEGREE = 111_320.0


def project(lon: float, lat: float) -> tuple[float, float]:
    return (
        (lon - ORIGIN_LON) * METERS_PER_DEGREE * math.cos(math.radians(ORIGIN_LAT)),
        -(lat - ORIGIN_LAT) * METERS_PER_DEGREE,
    )


def _feature(geometry: dict[str, Any], properties: dict[str, Any]) -> dict[str, Any]:
    return {"type": "Feature", "properties": properties, "geometry": geometry}


def read_osm_xml(path: Path) -> list[dict[str, Any]]:
    root = ET.parse(path).getroot()
    nodes: dict[str, tuple[float, float]] = {}
    ways: list[tuple[str, list[str], dict[str, str]]] = []
    relations: list[tuple[list[str], dict[str, str]]] = []
    for element in root:
        if element.tag == "node":
            nodes[element.attrib["id"]] = (
                float(element.attrib["lon"]),
                float(element.attrib["lat"]),
            )
        elif element.tag == "way":
            refs = [node.attrib["ref"] for node in element.findall("nd")]
            tags = {tag.attrib["k"]: tag.attrib["v"] for tag in element.findall("tag")}
            ways.append((element.attrib["id"], refs, tags))
        elif element.tag == "relation":
            outer_way_ids = [
                member.attrib["ref"]
                for member in element.findall("member")
                if member.attrib.get("type") == "way" and member.attrib.get("role", "outer") == "outer"
            ]
            tags = {tag.attrib["k"]: tag.attrib["v"] for tag in element.findall("tag")}
            relations.append((outer_way_ids, tags))

    features: list[dict[str, Any]] = []
    road_node_ways: dict[str, set[str]] = defaultdict(set)
    way_lookup = {way_id: refs for way_id, refs, _tags in ways}
    relation_building_way_ids = {
        way_id
        for member_ids, tags in relations
        if tags.get("type") == "multipolygon" and tags.get("building")
        for way_id in member_ids
    }
    for way_id, refs, tags in ways:
        coords = [nodes[ref] for ref in refs if ref in nodes]
        if len(coords) < 2:
            continue
        if tags.get("highway"):
            features.append(_feature(
                {"type": "LineString", "coordinates": coords},
                {"highway": tags.get("highway", "residential"), "name": tags.get("name", "")},
            ))
            for ref in refs:
                if ref in nodes:
                    road_node_ways[ref].add(way_id)
        elif tags.get("natural") == "coastline":
            features.append(_feature(
                {"type": "LineString", "coordinates": coords},
                {"natural": "coastline"},
            ))
        if tags.get("building") and way_id not in relation_building_way_ids and len(coords) >= 4 and refs[0] == refs[-1]:
            features.append(_feature(
                {"type": "Polygon", "coordinates": [coords]},
                {
                    "building": tags.get("building") or "yes",
                    "building:levels": tags.get("building:levels", ""),
                    "height": tags.get("height", ""),
                    "name": tags.get("name", ""),
                },
            ))

    for member_ids, tags in relations:
        if tags.get("type") != "multipolygon" or not tags.get("building"):
            continue
        pending = [way_lookup[way_id][:] for way_id in member_ids if way_id in way_lookup and way_lookup[way_id]]
        while pending:
            ring = pending.pop(0)
            while ring and ring[-1] != ring[0]:
                match_index = next(
                    (
                        index
                        for index, segment in enumerate(pending)
                        if segment[0] == ring[-1]
                        or segment[-1] == ring[-1]
                    ),
                    None,
                )
                if match_index is None:
                    break
                segment = pending.pop(match_index)
                if segment[0] == ring[-1]:
                    ring.extend(segment[1:])
                else:
                    ring.extend(reversed(segment[:-1]))
            if len(ring) < 4 or ring[0] != ring[-1]:
                continue
            coords = [nodes[node_id] for node_id in ring if node_id in nodes]
            if len(coords) < 4:
                continue
            features.append(_feature(
                {"type": "Polygon", "coordinates": [coords]},
                {
                    "building": tags.get("building") or "yes",
                    "building:levels": tags.get("building:levels", ""),
                    "height": tags.get("height", ""),
                    "name": tags.get("name", ""),
                },
            ))

    for node_id, way_ids in road_node_ways.items():
        if len(way_ids) >= 2:
            lon, lat = nodes[node_id]
            features.append(_feature(
                {"type": "Point", "coordinates": [lon, lat]},
                {"male:intersection": True, "road_count": len(way_ids)},
            ))
    return features


def read_geojson(path: Path) -> list[dict[str, Any]]:
    document = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(document, dict) or document.get("type") != "FeatureCollection" or not isinstance(document.get("features"), list):
        raise ValueError("GeoJSON input must be a FeatureCollection.")

    features: list[dict[str, Any]] = []
    road_lines: list[tuple[int, list[tuple[float, float]]]] = []
    for source_feature in document["features"]:
        if not isinstance(source_feature, dict):
            continue
        geometry = source_feature.get("geometry")
        properties = source_feature.get("properties") or {}
        if not isinstance(properties, dict):
            properties = {}
        if not isinstance(geometry, dict):
            continue
        geometry_type = geometry.get("type")
        coordinates = geometry.get("coordinates")
        if geometry_type == "LineString" and isinstance(coordinates, list) and len(coordinates) >= 2:
            clean = [[float(point[0]), float(point[1])] for point in coordinates if isinstance(point, list) and len(point) >= 2]
            if len(clean) < 2:
                continue
            if properties.get("highway"):
                road_id = len(road_lines)
                road_lines.append((road_id, [(point[0], point[1]) for point in clean]))
                features.append(_feature(
                    {"type": "LineString", "coordinates": clean},
                    {"highway": str(properties.get("highway") or "residential"), "name": str(properties.get("name") or "")},
                ))
            elif properties.get("natural") == "coastline":
                features.append(_feature({"type": "LineString", "coordinates": clean}, {"natural": "coastline"}))
        elif geometry_type == "Polygon" and isinstance(coordinates, list) and coordinates:
            if not properties.get("building"):
                continue
            rings = []
            for ring in coordinates:
                clean_ring = [[float(point[0]), float(point[1])] for point in ring if isinstance(point, list) and len(point) >= 2]
                if len(clean_ring) >= 4:
                    rings.append(clean_ring)
            if rings:
                features.append(_feature(
                    {"type": "Polygon", "coordinates": rings},
                    {
                        "building": str(properties.get("building") or "yes"),
                        "building:levels": properties.get("building:levels", ""),
                        "height": properties.get("height", ""),
                        "name": str(properties.get("name") or ""),
                    },
                ))
        elif geometry_type == "MultiPolygon" and isinstance(coordinates, list) and properties.get("building"):
            for polygon in coordinates:
                if polygon:
                    features.append(_feature(
                        {"type": "Polygon", "coordinates": polygon},
                        {
                            "building": str(properties.get("building") or "yes"),
                            "building:levels": properties.get("building:levels", ""),
                            "height": properties.get("height", ""),
                            "name": str(properties.get("name") or ""),
                        },
                    ))
    features.extend(_geojson_intersections(road_lines))
    return features


def _geojson_intersections(
    roads: list[tuple[int, list[tuple[float, float]]]],
) -> list[dict[str, Any]]:
    cell_size = 40.0
    buckets: dict[tuple[int, int], list[tuple[int, tuple[float, float], tuple[float, float]]]] = defaultdict(list)
    seen_pairs: set[tuple[int, int]] = set()
    intersections: list[tuple[float, float, set[int]]] = []
    segment_id = 0
    for road_id, line in roads:
        points = [project(lon, lat) for lon, lat in line]
        for start, end in zip(points, points[1:]):
            current_segment_id = segment_id
            segment_id += 1
            min_x, max_x = sorted((start[0], end[0]))
            min_y, max_y = sorted((start[1], end[1]))
            cells = [
                (x, y)
                for x in range(math.floor(min_x / cell_size), math.floor(max_x / cell_size) + 1)
                for y in range(math.floor(min_y / cell_size), math.floor(max_y / cell_size) + 1)
            ]
            candidates = {
                (candidate_segment_id, candidate_id, candidate_start, candidate_end)
                for cell in cells
                for candidate_segment_id, candidate_id, candidate_start, candidate_end in buckets[cell]
                if candidate_id != road_id
            }
            for candidate_segment_id, candidate_id, candidate_start, candidate_end in candidates:
                pair = tuple(sorted((current_segment_id, candidate_segment_id)))
                if pair in seen_pairs:
                    continue
                seen_pairs.add(pair)
                point = _segment_intersection(start, end, candidate_start, candidate_end)
                if point is None:
                    continue
                match = next(
                    (item for item in intersections if math.dist(point, item[:2]) <= 0.75),
                    None,
                )
                if match is None:
                    intersections.append((point[0], point[1], {road_id, candidate_id}))
                else:
                    match[2].update((road_id, candidate_id))
            segment = (current_segment_id, road_id, start, end)
            for cell in cells:
                buckets[cell].append(segment)

    output = []
    for east, north, road_ids in intersections:
        lon = ORIGIN_LON + east / (METERS_PER_DEGREE * math.cos(math.radians(ORIGIN_LAT)))
        lat = ORIGIN_LAT - north / METERS_PER_DEGREE
        output.append(_feature(
            {"type": "Point", "coordinates": [lon, lat]},
            {"male:intersection": True, "road_count": len(road_ids)},
        ))
    return output


def _segment_intersection(
    a: tuple[float, float],
    b: tuple[float, float],
    c: tuple[float, float],
    d: tuple[float, float],
) -> tuple[float, float] | None:
    ab = (b[0] - a[0], b[1] - a[1])
    cd = (d[0] - c[0], d[1] - c[1])
    denominator = ab[0] * cd[1] - ab[1] * cd[0]
    if abs(denominator) < 1e-8:
        return None
    ac = (c[0] - a[0], c[1] - a[1])
    t = (ac[0] * cd[1] - ac[1] * cd[0]) / denominator
    u = (ac[0] * ab[1] - ac[1] * ab[0]) / denominator
    if -1e-8 <= t <= 1.0 + 1e-8 and -1e-8 <= u <= 1.0 + 1e-8:
        return (a[0] + t * ab[0], a[1] + t * ab[1])
    return None


def convert(source: Path, destination: Path) -> dict[str, int]:
    suffixes = "".join(source.suffixes).lower()
    if suffixes.endswith(".osm") or suffixes.endswith(".xml"):
        features = read_osm_xml(source)
    elif suffixes.endswith(".osm.pbf") or suffixes.endswith(".pbf"):
        features = read_pbf(source)
    elif suffixes.endswith(".geojson") or suffixes.endswith(".json"):
        features = read_geojson(source)
    else:
        raise ValueError("Supported inputs are OSM XML (.osm/.xml), OSM PBF (.pbf), and GeoJSON (.geojson/.json).")

    destination.parent.mkdir(parents=True, exist_ok=True)
    document = {
        "type": "FeatureCollection",
        "name": "Male OSM local map",
        "features": features,
    }
    destination.write_text(json.dumps(document, separators=(",", ":"), ensure_ascii=False) + "\n", encoding="utf-8")
    counts = {"roads": 0, "buildings": 0, "coastlines": 0, "intersections": 0}
    for feature in features:
        props = feature["properties"]
        geometry_type = feature["geometry"]["type"]
        if geometry_type == "LineString" and "highway" in props:
            counts["roads"] += 1
        elif geometry_type == "LineString" and props.get("natural") == "coastline":
            counts["coastlines"] += 1
        elif geometry_type == "Polygon" and "building" in props:
            counts["buildings"] += 1
        elif geometry_type == "Point" and props.get("male:intersection"):
            counts["intersections"] += 1
    return counts


def read_pbf(path: Path) -> list[dict[str, Any]]:
    osmium = shutil.which("osmium")
    if not osmium:
        raise ValueError("PBF input requires osmium-tool; install it and retry.")
    with tempfile.TemporaryDirectory(prefix="male-osm-") as temporary:
        extract = Path(temporary) / "male.osm.pbf"
        geojson = Path(temporary) / "male.geojson"
        subprocess.run(
            [
                osmium,
                "extract",
                "--bbox",
                "73.47,4.14,73.55,4.22",
                "--strategy",
                "complete_ways",
                "--output",
                str(extract),
                str(path),
            ],
            check=True,
            capture_output=True,
            text=True,
        )
        subprocess.run(
            [osmium, "export", "--output-format=geojson", "--output", str(geojson), str(extract)],
            check=True,
            capture_output=True,
            text=True,
        )
        return read_geojson(geojson)


def main() -> int:
    project_root = Path(__file__).resolve().parents[2]
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "source",
        nargs="?",
        default=str(project_root / "data" / "osm" / "maldives-261227.osm.pbf"),
        help="Source .osm/.xml, .pbf, or GeoJSON file (default: data/osm/maldives-261227.osm.pbf).",
    )
    parser.add_argument(
        "-o",
        "--output",
        default=str(project_root / "data" / "imported" / "male_osm.geojson"),
        help="Output GeoJSON path (default: data/imported/male_osm.geojson).",
    )
    args = parser.parse_args()
    try:
        counts = convert(Path(args.source), Path(args.output))
    except (OSError, ET.ParseError, json.JSONDecodeError, ValueError, TypeError, IndexError, subprocess.CalledProcessError) as error:
        print(f"OSM import failed: {error}", file=sys.stderr)
        if isinstance(error, subprocess.CalledProcessError) and error.stderr:
            print(error.stderr.strip(), file=sys.stderr)
        return 1
    print(f"Wrote {args.output}")
    print(", ".join(f"{key}: {value}" for key, value in counts.items()))
    if counts["roads"] == 0 and counts["buildings"] == 0:
        print("Warning: input produced no roads or buildings; the game will use its built-in fallback map.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
