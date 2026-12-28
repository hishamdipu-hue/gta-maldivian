extends RefCounted
class_name OSMGeoJSON

const METERS_PER_DEGREE := 111320.0


static func read_export(path: String, origin_latitude: float, origin_longitude: float) -> Dictionary:
	var result := {"roads": [], "buildings": [], "coastlines": [], "intersections": []}
	if not FileAccess.file_exists(path):
		return result

	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		push_warning("OSM import expects a GeoJSON FeatureCollection: " + path)
		return result

	var rng := RandomNumberGenerator.new()
	rng.seed = 4157309
	for feature in parsed.get("features", []):
		if not (feature is Dictionary):
			continue
		var properties: Dictionary = feature.get("properties", {})
		var geometry: Dictionary = feature.get("geometry", {})
		var geometry_type := str(geometry.get("type", ""))
		var coordinates = geometry.get("coordinates", [])

		if geometry_type == "LineString":
			var line := _convert_line(coordinates, origin_latitude, origin_longitude)
			if properties.has("highway") and line.size() >= 2:
				result["roads"].append({
					"points": line,
					"kind": str(properties.get("highway", "residential")).strip_edges(),
					"name": str(properties.get("name", ""))
				})
			if str(properties.get("natural", "")).strip_edges() == "coastline" and line.size() >= 2:
				result["coastlines"].append(line)
		elif geometry_type == "Point" and properties.has("male:intersection") and coordinates is Array and coordinates.size() >= 2:
			var intersection := _convert_coordinate(coordinates, origin_latitude, origin_longitude)
			result["intersections"].append(intersection)
		elif geometry_type == "Polygon" and properties.has("building") and coordinates is Array:
			if coordinates.is_empty():
				continue
			var ring := _convert_line(coordinates[0], origin_latitude, origin_longitude)
			if ring.size() > 3 and ring[0].is_equal_approx(ring[ring.size() - 1]):
				ring.remove_at(ring.size() - 1)
			if ring.size() < 4:
				continue
			var level_value := str(properties.get("building:levels", "")).strip_edges()
			var height_value := str(properties.get("height", "")).strip_edges().to_lower().trim_suffix("m").strip_edges()
			var height := height_value.to_float() if height_value.is_valid_float() else 0.0
			var floors := rng.randi_range(4, 12)
			if height > 0.0:
				floors = clampi(int(round(height / 3.15)), 1, 18)
			elif level_value.is_valid_int():
				floors = clampi(level_value.to_int(), 1, 18)
			result["buildings"].append({
				"footprint": ring,
				"floors": floors,
				"kind": str(properties.get("building", "yes")).strip_edges() if not str(properties.get("building", "yes")).strip_edges().is_empty() else "yes",
				"name": str(properties.get("name", ""))
			})
	return result


static func _convert_line(coordinates: Array, origin_latitude: float, origin_longitude: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for coordinate in coordinates:
		if not (coordinate is Array) or coordinate.size() < 2:
			continue
		points.append(_convert_coordinate(coordinate, origin_latitude, origin_longitude))
	return points


static func _convert_coordinate(coordinate: Array, origin_latitude: float, origin_longitude: float) -> Vector2:
	var longitude_scale := cos(deg_to_rad(origin_latitude))
	var longitude := float(coordinate[0])
	var latitude := float(coordinate[1])
	var east := (longitude - origin_longitude) * METERS_PER_DEGREE * longitude_scale
	var north := (latitude - origin_latitude) * METERS_PER_DEGREE
	return Vector2(east, -north)
