# GTA Maldivian - Godot 4 mobile slice

This is a Godot 4 GDScript project using the Compatibility renderer. It is nested beside the preserved legacy scaffold in `../`; it contains no Unreal or Unity runtime references. Run `project.godot` from this directory.

**Release status:** This is a tested Godot headless prototype, not a finished commercial game. Godot 4.8 editor parsing and a short headless scene launch pass. No real Malé OSM extract or licensed production assets are included, and Android export/device testing has not passed yet; no APK is being represented as a release build.

## Playable slice

- The entry scene is `scenes/main.tscn`. It builds a coastal Malé-inspired island, road grid, detailed procedural facade geometry, a ferry jetty, and a stylized lagoon. The architecture has modeled floor bands, window frames, balconies, AC units, parapets, and rooftop water tanks; it does not use blank cube buildings.
- A standard-library Python converter accepts OSM XML (`.osm`/`.xml`) or OSM GeoJSON (`.geojson`/`.json`), converts road/building/coastline features, and emits road junction points. Drop the source at `data/osm/male.osm` or `data/osm/male.geojson`; run `python scripts/tools/import_male_osm.py` to write `data/imported/male_osm.geojson`. The runtime projects WGS84 coordinates into meters around 4.1750 N, 73.5093 E. Explicit building levels/heights are honored; missing height tags get deterministic randomized 4–12 floor values. Until an import is present, the game uses its original approximate layout, not an authoritative surveyed map. Keep source/date/bounds and ODbL attribution in `data/OSM_ATTRIBUTION.txt`.
- The player has third-person camera controls, walk/sprint/jump animation, vehicle enter/exit, and desktop keyboard/mouse controls. On-screen joystick, camera-drag, sprint, brake, interaction, headlight, save, mission, and wanted HUD are included.
- Kinematic arcade vehicles have original sedan/taxi, pickup, scooter/motorcycle, dhoni, and speedboat visual assemblies, player driving, AI route following, brake/headlight feedback, and pedestrian collision response. Pedestrians wander; police pursue and damage the player. Wanted stars decay after the player loses nearby police.
- Three delivery/harbor contracts advance progression and cash. Save/load persists mission progress, cash, wanted level, and the current player location (or vehicle location if occupied) in `user://maldivian_progress.cfg`; it does not restore vehicle occupancy or vehicle state.

This is an original, low-poly/procedural vertical slice, not photogrammetry or a complete AAA open world. The map fallback is geographically informed but not OSM-accurate. No external licensed meshes, OSM extract, or Cesium service is bundled. Replace or augment the procedural art with licensed assets through Godot scenes/resources; do not redistribute vendor assets outside their license.

## Project structure

```text
Godot/
  data/osm/              # drop male.osm or male.geojson here
  data/imported/         # generated runtime GeoJSON
  scenes/                # main, player, vehicle, pedestrian, police, touch HUD
  scripts/ai/             # pedestrians, traffic, pursuit actors
  scripts/player/         # third-person character and vehicle interaction
  scripts/systems/        # wanted, missions, save/load
  scripts/ui/              # virtual joystick, camera touch, HUD
  scripts/vehicle/         # arcade vehicle controller and original visual assembly
  scripts/tools/           # OSM XML/GeoJSON converter and importer tests
  scripts/world/           # runtime GeoJSON importer, Malé layout, facade generator
  shaders/                 # compatibility-renderer lagoon shader
  export_presets.cfg       # ARM64 Android APK preset
```

## Dependencies and validation

Runtime dependencies: Godot Engine 4.3 or later, GDScript, and built-in Godot nodes/resources only. The project uses `gl_compatibility` on desktop and mobile. It has no add-ons, Unity packages, Unreal modules, or mandatory network services.

For Android export, install the matching Godot export templates and Android build toolchain required by that Godot release (JDK 17, Android SDK command-line tools/platform-tools, Android platform/build-tools 35, and the matching NDK). Configure these paths in Editor Settings > Export > Android. `export_presets.cfg` targets ARM64, minimum API 23, target API 35, the Compatibility renderer, landscape orientation, and no network permission; it creates a debug-installable APK. Release signing requires a release keystore configured locally; never commit the keystore or passwords.

## Local first-run and verification

1. Open `Godot/project.godot` in Godot 4.3 or later and let the editor finish its initial scan. Resolve any errors shown in Output/Debugger before running. If the editor cache is stale, close the project, remove only the generated `.godot/` cache folder, and reopen.
2. To import the map, place uncompressed OSM XML at `Godot/data/osm/male.osm` or GeoJSON at `Godot/data/osm/male.geojson`, then from the `Godot/` folder run `python scripts/tools/import_male_osm.py`. Check the reported road/building/intersection counts and `data/imported/male_osm.geojson`. Pass a different source path as the command's first argument. `.pbf`/`.osm.pbf` are not supported; convert them to OSM XML or GeoJSON first. Record source URL/date/bounds and ODbL attribution before redistribution.
3. Run `python -m unittest scripts.tools.test_import_male_osm`, then open the main scene with F6 or run the project with F5. Check WASD movement, sprint/jump, mouse look and camera collision; press E near a vehicle to enter/exit, then test steering and braking. Confirm road intersections appear joined and that an empty/invalid map import leaves the built-in fallback city visible.
4. For Android, install the matching Godot export templates and configure JDK 17, Android SDK command-line tools, platform-tools, Android platform/build-tools 35, and the NDK version required by your Godot release in Editor Settings > Export > Android. Export the `Android ARM64` debug preset, install it on an ARM64 device, and test the joystick, right-side camera drag, sprint, brake, enter/exit, and vehicle steering/braking. Release signing needs your own keystore and passwords configured locally; never commit them. Verify the current Google Play target-API policy before store submission.

Useful checks once Godot 4 is installed:

```sh
godot --headless --path . --editor --quit
godot --headless --path . --quit-after 5
godot --headless --path . --export-debug "Android ARM64" build/android/GTA_Maldivian.apk
```

Profile the APK on physical ARM64 devices; the Compatibility renderer avoids desktop-only features but does not guarantee a stable 60 FPS on every phone. Tune active traffic, shadows, view distance, mesh LODs, and screen scaling from device measurements.

## OSM import expectations

The converter accepts OSM XML (`.osm`/`.xml`) or a GeoJSON `FeatureCollection`:

- `LineString` features with a `highway` property become roads.
- Closed OSM building ways, stitched outer rings from OSM building multipolygon relations, or `Polygon`/`MultiPolygon` GeoJSON features with a `building` property become footprints. `building:levels` and `height` are used when present; absent values select a repeatable 4–12 floors.
- `LineString` features with `natural=coastline` become coastline/seawall traces.
- Shared OSM road nodes and crossing GeoJSON road segments become intersection points.

Coordinates are WGS84 longitude/latitude in GeoJSON order. The runtime converts them around the configured Malé origin (4.1750 N, 73.5093 E) into local meters. Polygon features without a `building` tag and lines without a `highway` tag are intentionally ignored rather than guessed. Validate source bounds, island outline, road widths, intersection locations, and attribution before treating the map as geographically authoritative. The Python converter uses only the Python standard library; run its checks with `python -m unittest scripts.tools.test_import_male_osm`.
