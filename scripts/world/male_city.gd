extends Node3D
class_name MaleCity

const FacadeBuilderScript = preload("res://scripts/world/facade_builder.gd")
const OSMReader = preload("res://scripts/world/osm_geojson.gd")
const OSM_GEOJSON_PATH := "res://data/imported/male_osm.geojson"
const ORIGIN_LATITUDE := 4.1750
const ORIGIN_LONGITUDE := 73.5093

var _rng := RandomNumberGenerator.new()
var _road_material: Material
var _sidewalk_material: StandardMaterial3D
var _land_material: StandardMaterial3D
var _seawall_material: StandardMaterial3D


func _ready() -> void:
	_rng.seed = 4157309
	_create_materials()
	_create_ocean()
	var map_data: Dictionary = OSMReader.read_export(OSM_GEOJSON_PATH, ORIGIN_LATITUDE, ORIGIN_LONGITUDE)
	var island_outline := _island_outline()
	if not map_data["coastlines"].is_empty():
		var coastline = _largest_closed_coastline(map_data["coastlines"])
		if coastline.size() >= 8:
			island_outline = coastline
	_create_island_ground(island_outline)
	if map_data["roads"].is_empty():
		_build_original_street_network()
	else:
		_build_osm_roads(map_data["roads"])
		_build_osm_intersections(map_data["intersections"])
	if map_data["buildings"].is_empty():
		_build_original_male_blocks()
	else:
		_build_osm_buildings(map_data["buildings"])
	if map_data["coastlines"].is_empty():
		_build_seawall()
	else:
		for coast in map_data["coastlines"]:
			_add_strip(coast, 5.0, 0.25, _seawall_material)
	_build_ferry_jetty()


func _create_materials() -> void:
	var asphalt := ShaderMaterial.new()
	asphalt.shader = load("res://shaders/wet_asphalt.gdshader")
	asphalt.set_shader_parameter("wetness", 0.22)
	_road_material = asphalt

	_sidewalk_material = StandardMaterial3D.new()
	_sidewalk_material.albedo_color = Color(0.48, 0.46, 0.41)
	_sidewalk_material.roughness = 0.91

	_land_material = StandardMaterial3D.new()
	_land_material.albedo_color = Color(0.74, 0.67, 0.51)
	_land_material.roughness = 0.96

	_seawall_material = StandardMaterial3D.new()
	_seawall_material.albedo_color = Color(0.47, 0.49, 0.46)
	_seawall_material.roughness = 0.86


func _create_ocean() -> void:
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(5000.0, 5000.0)
	water.mesh = plane
	water.position.y = -0.5
	var shader_material := ShaderMaterial.new()
	shader_material.shader = load("res://shaders/lagoon.gdshader")
	water.material_override = shader_material
	add_child(water)


func _create_island_ground(island: PackedVector2Array) -> void:
	var indices := Geometry2D.triangulate_polygon(island)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(_land_material)
	for triangle_index in range(0, indices.size(), 3):
		for corner in [0, 2, 1]:
			var point := island[indices[triangle_index + corner]]
			surface.add_vertex(Vector3(point.x, 0.0, point.y))
	surface.generate_normals()
	var ground_mesh := surface.commit()
	ground_mesh.surface_set_material(0, _land_material)
	var ground_visual := MeshInstance3D.new()
	ground_visual.mesh = ground_mesh
	ground_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground_visual)

	var collision := StaticBody3D.new()
	collision.collision_layer = 1
	var faces := PackedVector3Array()
	for triangle_index in range(0, indices.size(), 3):
		var p0 := island[indices[triangle_index]]
		var p1 := island[indices[triangle_index + 1]]
		var p2 := island[indices[triangle_index + 2]]
		faces.append(Vector3(p0.x, 0.0, p0.y))
		faces.append(Vector3(p2.x, 0.0, p2.y))
		faces.append(Vector3(p1.x, 0.0, p1.y))
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var collision_shape := CollisionShape3D.new()
	collision_shape.shape = shape
	collision.add_child(collision_shape)
	add_child(collision)


func _island_outline() -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(-930, -150), Vector2(-850, -280), Vector2(-670, -360),
		Vector2(-420, -390), Vector2(-120, -375), Vector2(170, -350),
		Vector2(470, -325), Vector2(720, -275), Vector2(900, -170),
		Vector2(950, -40), Vector2(920, 130), Vector2(810, 255),
		Vector2(610, 330), Vector2(340, 360), Vector2(30, 365),
		Vector2(-280, 350), Vector2(-560, 310), Vector2(-780, 245),
		Vector2(-900, 120)
	])


func _largest_closed_coastline(coastlines: Array) -> PackedVector2Array:
	var largest := PackedVector2Array()
	var largest_area := 0.0
	for coastline in coastlines:
		if not coastline is PackedVector2Array:
			continue
		var ring: PackedVector2Array = coastline
		if ring.size() < 8:
			continue
		if ring[0].distance_squared_to(ring[ring.size() - 1]) > 25.0:
			ring.append(ring[0])
		else:
			ring.remove_at(ring.size() - 1)
			ring.append(ring[0])
		var area := 0.0
		for index in ring.size() - 1:
			area += ring[index].x * ring[index + 1].y - ring[index + 1].x * ring[index].y
		area = absf(area) * 0.5
		if area > largest_area:
			largest_area = area
			largest = ring
	if largest.size() > 0:
		largest.remove_at(largest.size() - 1)
	return largest


func _build_original_street_network() -> void:
	var vertical_roads := PackedFloat32Array([-850, -640, -430, -220, -10, 200, 410, 620, 830])
	var horizontal_roads := PackedFloat32Array([-300, -200, -100, 0, 100, 200, 300])
	for road_index in vertical_roads.size():
		var x := vertical_roads[road_index]
		var width := 9.0 if road_index % 3 == 1 else 5.0
		_add_road(PackedVector2Array([Vector2(x, -320), Vector2(x + 9.0, -190), Vector2(x + 4.0, -30), Vector2(x + 11.0, 130), Vector2(x + 2.0, 320)]), width)
	for road_index in horizontal_roads.size():
		var z := horizontal_roads[road_index]
		var width := 8.0 if road_index % 3 == 0 else 4.5
		_add_road(PackedVector2Array([Vector2(-900, z), Vector2(-520, z + 4.0), Vector2(-90, z - 2.0), Vector2(340, z + 3.0), Vector2(900, z)]), width)

	var market_lane := PackedVector2Array([
		Vector2(-860, -72), Vector2(-640, -58), Vector2(-420, -63),
		Vector2(-200, -48), Vector2(30, -52), Vector2(270, -42),
		Vector2(500, -35), Vector2(770, -18)
	])
	_add_road(market_lane, 10.0)


func _build_osm_roads(roads: Array) -> void:
	for road in roads:
		var points: PackedVector2Array = road.get("points", PackedVector2Array())
		if points.size() < 2:
			continue
		var kind := str(road.get("kind", "residential"))
		var width := 3.2
		if kind in ["primary", "secondary", "tertiary"]:
			width = 8.0
		elif kind in ["residential", "unclassified"]:
			width = 5.0
		_add_road(points, width)


func _build_osm_intersections(intersections: Array) -> void:
	for point in intersections:
		if not point is Vector2:
			continue
		var patch := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 3.4
		disc.bottom_radius = 3.4
		disc.height = 0.012
		disc.radial_segments = 16
		patch.mesh = disc
		patch.position = Vector3(point.x, 0.066, point.y)
		patch.material_override = _road_material
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(patch)


func _add_road(points: PackedVector2Array, width: float) -> void:
	_add_strip(points, width + 1.8, 0.025, _sidewalk_material)
	_add_strip(points, width, 0.055, _road_material)
	if width >= 7.5:
		_add_center_markings(points)


func _add_center_markings(points: PackedVector2Array) -> void:
	var marking := StandardMaterial3D.new()
	marking.albedo_color = Color(0.83, 0.75, 0.53)
	marking.roughness = 0.72
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(marking)
	for segment_index in points.size() - 1:
		var start := points[segment_index]
		var finish := points[segment_index + 1]
		var length := start.distance_to(finish)
		var direction := (finish - start).normalized()
		var dash_start := 0.0
		while dash_start < length:
			var dash_end := minf(dash_start + 3.2, length)
			var dash_a := start + direction * dash_start
			var dash_b := start + direction * dash_end
			var side := Vector2(-direction.y, direction.x) * 0.065
			_add_quad(
				surface,
				Vector3(dash_a.x + side.x, 0.071, dash_a.y + side.y),
				Vector3(dash_b.x + side.x, 0.071, dash_b.y + side.y),
				Vector3(dash_b.x - side.x, 0.071, dash_b.y - side.y),
				Vector3(dash_a.x - side.x, 0.071, dash_a.y - side.y)
			)
			dash_start += 7.0
	surface.generate_normals()
	var mesh := surface.commit()
	mesh.surface_set_material(0, marking)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _build_original_male_blocks() -> void:
	var x_edges := PackedFloat32Array([-840, -630, -420, -210, 0, 210, 420, 630, 840])
	var z_edges := PackedFloat32Array([-285, -190, -95, 0, 95, 190, 285])
	var building_seed := 101
	for x_index in x_edges.size() - 1:
		for z_index in z_edges.size() - 1:
			var x0 := x_edges[x_index]
			var x1 := x_edges[x_index + 1]
			var z0 := z_edges[z_index]
			var z1 := z_edges[z_index + 1]
			if _rng.randf() < 0.08:
				continue
			for lot_index in 2:
				var fraction := 0.29 if lot_index == 0 else 0.71
				var width := _rng.randf_range(49.0, 82.0)
				var depth := _rng.randf_range(31.0, 62.0)
				var center := Vector2(lerpf(x0, x1, fraction), (z0 + z1) * 0.5 + _rng.randf_range(-7.0, 7.0))
				if not _inside_island(center):
					continue
				var chamfer := _rng.randf_range(2.0, 5.5)
				var footprint := PackedVector2Array([
					center + Vector2(-width * 0.5 + chamfer, -depth * 0.5),
					center + Vector2(width * 0.5 - chamfer, -depth * 0.5),
					center + Vector2(width * 0.5, -depth * 0.5 + chamfer),
					center + Vector2(width * 0.5, depth * 0.5 - chamfer),
					center + Vector2(width * 0.5 - chamfer, depth * 0.5),
					center + Vector2(-width * 0.5 + chamfer, depth * 0.5),
					center + Vector2(-width * 0.5, depth * 0.5 - chamfer),
					center + Vector2(-width * 0.5, -depth * 0.5 + chamfer)
				])
				var floors := _rng.randi_range(2, 8)
				var building := FacadeBuilderScript.create_building(footprint, floors, building_seed, floors <= 3)
				building_seed += 1
				add_child(building)


func _inside_island(point: Vector2) -> bool:
	var normalized := Vector2(point.x / 960.0, point.y / 400.0)
	return normalized.length_squared() < 0.91


func _build_osm_buildings(buildings: Array) -> void:
	var building_seed := 20000
	for feature in buildings:
		var footprint: PackedVector2Array = feature.get("footprint", PackedVector2Array())
		if footprint.size() < 4:
			continue
		var building := FacadeBuilderScript.create_building(
			footprint,
			int(feature.get("floors", 3)),
			building_seed,
			str(feature.get("kind", "")) in ["retail", "commercial"]
		)
		building_seed += 1
		add_child(building)


func _build_seawall() -> void:
	var outline := _island_outline()
	var closed := outline.duplicate()
	closed.append(outline[0])
	_add_strip(closed, 5.0, 0.22, _seawall_material)
	_add_strip(closed, 1.4, 0.35, _sidewalk_material)


func _build_ferry_jetty() -> void:
	var jetty := StandardMaterial3D.new()
	jetty.albedo_color = Color(0.34, 0.26, 0.18)
	jetty.roughness = 0.88
	_add_strip(PackedVector2Array([Vector2(820, 5), Vector2(960, 8), Vector2(1110, 2)]), 8.0, 0.4, jetty)
	_add_strip(PackedVector2Array([Vector2(1060, -7), Vector2(1060, 10)]), 16.0, 0.42, jetty)


func _add_strip(points: PackedVector2Array, width: float, height: float, material: Material) -> void:
	if points.size() < 2:
		return
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material)
	for index in points.size() - 1:
		var start := points[index]
		var finish := points[index + 1]
		var direction := (finish - start).normalized()
		if direction.length_squared() < 0.001:
			continue
		var side := Vector2(-direction.y, direction.x) * width * 0.5
		_add_quad(
			surface,
			Vector3(start.x + side.x, height, start.y + side.y),
			Vector3(finish.x + side.x, height, finish.y + side.y),
			Vector3(finish.x - side.x, height, finish.y - side.y),
			Vector3(start.x - side.x, height, start.y - side.y)
		)
	surface.generate_normals()
	var road_mesh := surface.commit()
	road_mesh.surface_set_material(0, material)
	var road := MeshInstance3D.new()
	road.mesh = road_mesh
	road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(road)


func _add_quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)
	surface.add_vertex(a)
	surface.add_vertex(c)
	surface.add_vertex(d)
