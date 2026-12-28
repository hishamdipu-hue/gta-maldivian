extends RefCounted
class_name FacadeBuilder

const FLOOR_HEIGHT := 3.15
const WINDOW_HEIGHT := 1.35


static func create_building(footprint: PackedVector2Array, floors: int, seed_value: int, is_shop: bool = false) -> StaticBody3D:
	var building := StaticBody3D.new()
	building.collision_layer = 1
	building.collision_mask = 1

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var plaster := StandardMaterial3D.new()
	plaster.albedo_color = Color(
		rng.randf_range(0.68, 0.91),
		rng.randf_range(0.62, 0.84),
		rng.randf_range(0.48, 0.73)
	)
	plaster.roughness = 0.88
	plaster.cull_mode = BaseMaterial3D.CULL_DISABLED

	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.12, 0.3, 0.36, 0.88)
	glass.metallic = 0.12
	glass.roughness = 0.2
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED

	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color(0.91, 0.83, 0.64)
	trim.roughness = 0.74
	trim.cull_mode = BaseMaterial3D.CULL_DISABLED

	var wall_surface := SurfaceTool.new()
	wall_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	wall_surface.set_material(plaster)
	var window_surface := SurfaceTool.new()
	window_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	window_surface.set_material(glass)
	var trim_surface := SurfaceTool.new()
	trim_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	trim_surface.set_material(trim)

	var top := float(maxi(floors, 1)) * FLOOR_HEIGHT
	for edge_index in footprint.size():
		var start := footprint[edge_index]
		var finish := footprint[(edge_index + 1) % footprint.size()]
		var edge := finish - start
		var edge_length := edge.length()
		if edge_length < 2.0:
			continue

		for floor_index in maxi(floors, 1):
			var low := float(floor_index) * FLOOR_HEIGHT
			var high := low + FLOOR_HEIGHT
			_add_quad(
				wall_surface,
				Vector3(start.x, low, start.y),
				Vector3(finish.x, low, finish.y),
				Vector3(finish.x, high, finish.y),
				Vector3(start.x, high, start.y)
			)

			var window_count := maxi(1, int(edge_length / 2.7))
			for window_index in window_count:
				var fraction := float(window_index + 1) / float(window_count + 1)
				var center := start.lerp(finish, fraction)
				var half_width := minf(0.56, edge_length / float(window_count + 1) * 0.31)
				var sill := low + (0.9 if floor_index > 0 else 1.25)
				var lintel := minf(sill + (2.0 if is_shop and floor_index == 0 else WINDOW_HEIGHT), high - 0.42)
				var left := center - edge.normalized() * half_width
				var right := center + edge.normalized() * half_width
				var outward := Vector2(edge.y, -edge.x).normalized() * 0.035

				_add_quad(
					window_surface,
					Vector3(left.x, sill, left.y) + Vector3(outward.x, 0.0, outward.y),
					Vector3(right.x, sill, right.y) + Vector3(outward.x, 0.0, outward.y),
					Vector3(right.x, lintel, right.y) + Vector3(outward.x, 0.0, outward.y),
					Vector3(left.x, lintel, left.y) + Vector3(outward.x, 0.0, outward.y)
				)
				_add_frame(trim_surface, left, right, sill, lintel, edge.normalized())

				if floor_index > 0 and window_index % 3 == 1:
					_add_balcony(trim_surface, center, edge.normalized(), half_width * 1.55, low + 2.35)
				elif floor_index > 0 and window_index % 4 == 2:
					_add_ac_unit(trim_surface, center, edge.normalized(), low + 1.05)

	_add_roof_parapet(trim_surface, footprint, top)

	wall_surface.generate_normals()
	window_surface.generate_normals()
	trim_surface.generate_normals()
	var wall_mesh := wall_surface.commit()
	wall_mesh.surface_set_material(0, plaster)
	var windows_mesh := window_surface.commit()
	windows_mesh.surface_set_material(0, glass)
	var trim_mesh := trim_surface.commit()
	trim_mesh.surface_set_material(0, trim)

	_add_mesh(building, wall_mesh)
	_add_mesh(building, windows_mesh)
	_add_mesh(building, trim_mesh)
	_add_rooftop_tank(building, footprint, top, rng)
	_add_collision(building, footprint, top)
	return building


static func _add_mesh(parent: Node3D, mesh: ArrayMesh) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(instance)


static func _add_quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)
	surface.add_vertex(a)
	surface.add_vertex(c)
	surface.add_vertex(d)


static func _add_frame(surface: SurfaceTool, left: Vector2, right: Vector2, bottom: float, top: float, direction: Vector2) -> void:
	var face_offset := Vector2(direction.y, -direction.x).normalized() * 0.045
	var offset := Vector3(face_offset.x, 0.0, face_offset.y)
	var l := Vector3(left.x, bottom, left.y) + offset
	var r := Vector3(right.x, bottom, right.y) + offset
	var lt := Vector3(left.x, top, left.y) + offset
	var rt := Vector3(right.x, top, right.y) + offset
	var edge := Vector3(direction.x, 0.0, direction.y) * 0.055
	_add_quad(surface, l - edge, l + edge, lt + edge, lt - edge)
	_add_quad(surface, r - edge, r + edge, rt + edge, rt - edge)
	_add_quad(surface, lt - edge, lt + edge, rt + edge, rt - edge)
	var mid := (left + right) * 0.5
	_add_quad(
		surface,
		Vector3(mid.x, bottom, mid.y) + offset - edge,
		Vector3(mid.x, bottom, mid.y) + offset + edge,
		Vector3(mid.x, top, mid.y) + offset + edge,
		Vector3(mid.x, top, mid.y) + offset - edge
	)


static func _add_balcony(surface: SurfaceTool, center: Vector2, direction: Vector2, width: float, height: float) -> void:
	var along := direction
	var half := along * width
	var outside := Vector2(direction.y, -direction.x).normalized() * 0.78
	var p0 := center - half
	var p1 := center + half
	var p2 := p1 + outside
	var p3 := p0 + outside
	var y := height
	_add_quad(surface, Vector3(p0.x, y, p0.y), Vector3(p1.x, y, p1.y), Vector3(p2.x, y, p2.y), Vector3(p3.x, y, p3.y))
	_add_quad(surface, Vector3(p0.x, y + 0.82, p0.y) + Vector3.UP * 0.035, Vector3(p1.x, y + 0.82, p1.y) + Vector3.UP * 0.035, Vector3(p1.x, y + 0.82, p1.y) + Vector3.UP * 0.035 + Vector3(outside.x, 0.0, outside.y), Vector3(p0.x, y + 0.82, p0.y) + Vector3.UP * 0.035 + Vector3(outside.x, 0.0, outside.y))
	for post in 5:
		var t := float(post) / 4.0
		var point := p0.lerp(p1, t) + outside
		var post_base := Vector3(point.x, y + 0.05, point.y)
		var post_top := post_base + Vector3.UP * 0.72
		_add_quad(surface, post_base, post_base + Vector3(outside.x, 0.0, outside.y) * 0.06, post_top + Vector3(outside.x, 0.0, outside.y) * 0.06, post_top)


static func _add_ac_unit(surface: SurfaceTool, center: Vector2, direction: Vector2, height: float) -> void:
	var along := direction * 0.48
	var out := Vector2(direction.y, -direction.x).normalized() * 0.38
	var bottom_left := center - along + out
	var bottom_right := center + along + out
	var top_left := bottom_left + Vector2.ZERO
	var top_right := bottom_right + Vector2.ZERO
	var y0 := height
	var y1 := height + 0.55
	_add_quad(surface, Vector3(bottom_left.x, y0, bottom_left.y), Vector3(bottom_right.x, y0, bottom_right.y), Vector3(bottom_right.x, y1, bottom_right.y), Vector3(bottom_left.x, y1, bottom_left.y))
	_add_quad(surface, Vector3(top_left.x, y1, top_left.y), Vector3(top_right.x, y1, top_right.y), Vector3(top_right.x - out.x, y1, top_right.y - out.y), Vector3(top_left.x - out.x, y1, top_left.y - out.y))


static func _add_roof_parapet(surface: SurfaceTool, footprint: PackedVector2Array, height: float) -> void:
	for edge_index in footprint.size():
		var a := footprint[edge_index]
		var b := footprint[(edge_index + 1) % footprint.size()]
		_add_quad(
			surface,
			Vector3(a.x, height, a.y),
			Vector3(b.x, height, b.y),
			Vector3(b.x, height + 0.55, b.y),
			Vector3(a.x, height + 0.55, a.y)
		)


static func _add_rooftop_tank(parent: Node3D, footprint: PackedVector2Array, height: float, rng: RandomNumberGenerator) -> void:
	var center := Vector2.ZERO
	for point in footprint:
		center += point
	center /= maxf(float(footprint.size()), 1.0)

	var tank := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.8
	cylinder.bottom_radius = 0.8
	cylinder.height = 1.5
	cylinder.radial_segments = 12
	tank.mesh = cylinder
	tank.position = Vector3(center.x + rng.randf_range(-1.5, 1.5), height + 1.3, center.y)
	var tank_material := StandardMaterial3D.new()
	tank_material.albedo_color = Color(0.64, 0.7, 0.68)
	tank_material.roughness = 0.72
	tank.material_override = tank_material
	parent.add_child(tank)


static func _add_collision(parent: StaticBody3D, footprint: PackedVector2Array, height: float) -> void:
	var min_x := footprint[0].x
	var max_x := footprint[0].x
	var min_z := footprint[0].y
	var max_z := footprint[0].y
	for point in footprint:
		min_x = minf(min_x, point.x)
		max_x = maxf(max_x, point.x)
		min_z = minf(min_z, point.y)
		max_z = maxf(max_z, point.y)
	var shape := BoxShape3D.new()
	shape.size = Vector3(max_x - min_x, height, max_z - min_z)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3((min_x + max_x) * 0.5, height * 0.5, (min_z + max_z) * 0.5)
	parent.add_child(collision)
