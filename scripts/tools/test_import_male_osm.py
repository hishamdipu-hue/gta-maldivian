import json
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

from scripts.tools.import_male_osm import ORIGIN_LAT, ORIGIN_LON, convert, project


class MaleOSMImportTests(unittest.TestCase):
    def test_projection_centers_male_origin_in_local_meters(self):
        self.assertEqual(project(ORIGIN_LON, ORIGIN_LAT), (0.0, 0.0))
        east, north = project(ORIGIN_LON + 0.001, ORIGIN_LAT)
        self.assertGreater(east, 100.0)
        self.assertLess(east, 115.0)
        self.assertEqual(north, 0.0)

    def test_osm_xml_extracts_roads_buildings_and_shared_node_junction(self):
        osm = """<?xml version="1.0"?>
        <osm version="0.6">
          <node id="1" lat="4.1750" lon="73.5093"/>
          <node id="2" lat="4.1750" lon="73.5100"/>
          <node id="3" lat="4.1750" lon="73.5086"/>
          <node id="4" lat="4.1745" lon="73.5093"/>
          <node id="5" lat="4.1755" lon="73.5093"/>
          <way id="10"><nd ref="3"/><nd ref="1"/><nd ref="2"/><tag k="highway" v="residential"/></way>
          <way id="11"><nd ref="4"/><nd ref="1"/><nd ref="5"/><tag k="highway" v="service"/></way>
          <node id="6" lat="4.1760" lon="73.5100"/>
          <node id="7" lat="4.1760" lon="73.5102"/>
          <node id="8" lat="4.1762" lon="73.5102"/>
          <node id="9" lat="4.1762" lon="73.5100"/>
          <way id="12"><nd ref="6"/><nd ref="7"/><nd ref="8"/><nd ref="9"/><nd ref="6"/><tag k="building" v="yes"/></way>
        </osm>"""
        with tempfile.TemporaryDirectory() as temporary:
            source = Path(temporary) / "male.osm"
            destination = Path(temporary) / "out.geojson"
            source.write_text(osm, encoding="utf-8")
            counts = convert(source, destination)
            document = json.loads(destination.read_text(encoding="utf-8"))
        self.assertEqual(counts, {"roads": 2, "buildings": 1, "coastlines": 0, "intersections": 1})
        intersection = next(f for f in document["features"] if f["geometry"]["type"] == "Point")
        self.assertTrue(intersection["properties"]["male:intersection"])
        self.assertEqual(intersection["properties"]["road_count"], 2)

    def test_geojson_crossing_roads_emit_intersection_and_multipolygon_buildings_split(self):
        document = {
            "type": "FeatureCollection",
            "features": [
                {
                    "type": "Feature",
                    "properties": {"highway": "residential"},
                    "geometry": {"type": "LineString", "coordinates": [[73.5088, 4.1750], [73.5098, 4.1750]]},
                },
                {
                    "type": "Feature",
                    "properties": {"highway": "service"},
                    "geometry": {"type": "LineString", "coordinates": [[73.5093, 4.1745], [73.5093, 4.1755]]},
                },
                {
                    "type": "Feature",
                    "properties": {"building": "yes"},
                    "geometry": {
                        "type": "MultiPolygon",
                        "coordinates": [
                            [[[73.5090, 4.1750], [73.5091, 4.1750], [73.5091, 4.1751], [73.5090, 4.1751], [73.5090, 4.1750]]],
                            [[[73.5092, 4.1750], [73.5093, 4.1750], [73.5093, 4.1751], [73.5092, 4.1751], [73.5092, 4.1750]]],
                        ],
                    },
                },
            ],
        }
        with tempfile.TemporaryDirectory() as temporary:
            source = Path(temporary) / "male.geojson"
            destination = Path(temporary) / "out.geojson"
            source.write_text(json.dumps(document), encoding="utf-8")
            counts = convert(source, destination)
        self.assertEqual(counts["roads"], 2)
        self.assertEqual(counts["intersections"], 1)
        self.assertEqual(counts["buildings"], 2)

    def test_osm_xml_stitches_multipolygon_building_relation(self):
        osm = """<?xml version="1.0"?>
        <osm version="0.6">
          <node id="1" lat="4.1750" lon="73.5090"/>
          <node id="2" lat="4.1750" lon="73.5092"/>
          <node id="3" lat="4.1752" lon="73.5092"/>
          <node id="4" lat="4.1752" lon="73.5090"/>
          <way id="20"><nd ref="1"/><nd ref="2"/></way>
          <way id="21"><nd ref="3"/><nd ref="2"/></way>
          <way id="22"><nd ref="3"/><nd ref="4"/><nd ref="1"/></way>
          <relation id="30">
            <member type="way" ref="20" role="outer"/>
            <member type="way" ref="21" role="outer"/>
            <member type="way" ref="22" role="outer"/>
            <tag k="type" v="multipolygon"/>
            <tag k="building" v="apartments"/>
          </relation>
        </osm>"""
        with tempfile.TemporaryDirectory() as temporary:
            source = Path(temporary) / "male.osm"
            destination = Path(temporary) / "out.geojson"
            source.write_text(osm, encoding="utf-8")
            counts = convert(source, destination)
            document = json.loads(destination.read_text(encoding="utf-8"))
        self.assertEqual(counts["buildings"], 1)
        building = next(f for f in document["features"] if f["geometry"]["type"] == "Polygon")
        self.assertEqual(building["properties"]["building"], "apartments")

    @unittest.skipUnless(shutil.which("osmium"), "osmium-tool is needed to exercise PBF conversion")
    def test_pbf_input_extracts_male_roads_and_buildings(self):
        osm = """<?xml version="1.0"?>
        <osm version="0.6">
          <node id="1" lat="4.1750" lon="73.5090"/>
          <node id="2" lat="4.1750" lon="73.5096"/>
          <node id="3" lat="4.1754" lon="73.5096"/>
          <node id="4" lat="4.1754" lon="73.5090"/>
          <node id="5" lat="4.1752" lon="73.5093"/>
          <node id="6" lat="4.1752" lon="73.5100"/>
          <way id="10"><nd ref="1"/><nd ref="5"/><nd ref="6"/><tag k="highway" v="residential"/></way>
          <way id="11"><nd ref="1"/><nd ref="2"/><nd ref="3"/><nd ref="4"/><nd ref="1"/><tag k="building" v="yes"/></way>
          <way id="12"><nd ref="1"/><nd ref="2"/><tag k="natural" v="coastline"/></way>
        </osm>"""
        with tempfile.TemporaryDirectory() as temporary:
            source_xml = Path(temporary) / "map.osm"
            source_pbf = Path(temporary) / "maldives-261227.osm.pbf"
            output = Path(temporary) / "male_osm.geojson"
            source_xml.write_text(osm, encoding="utf-8")
            subprocess.run(
                ["osmium", "cat", str(source_xml), "--output", str(source_pbf), "--output-format=pbf"],
                check=True,
                capture_output=True,
                text=True,
            )
            counts = convert(source_pbf, output)
        self.assertEqual(counts["roads"], 1)
        self.assertEqual(counts["buildings"], 1)
        self.assertEqual(counts["coastlines"], 1)


if __name__ == "__main__":
    unittest.main()
