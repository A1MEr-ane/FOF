extends RefCounted
## R: normalized shore distance; G: warm ground light; B: dock shadow.

var _image: Image
var _origin: Vector2
var _size: Vector2


func _init(shore: Image, origin: Vector2, size: Vector2) -> void:
	_image = shore
	_origin = origin
	_size = size


func lamp(center: Vector2, radius: Vector2, strength: float) -> void:
	_stamp(center, Vector2.RIGHT, radius, strength, false)


func dock(origin: Vector2, heading: Vector2, length: float, width: float) -> void:
	var center := origin + heading * length * 0.5 + Vector2(-0.14, 0.19)
	_stamp(center, heading, Vector2(length * 0.5 + 0.35, width * 0.5 + 0.34), 0.88, true)


func texture() -> ImageTexture:
	return ImageTexture.create_from_image(_image)


func _stamp(center: Vector2, axis: Vector2, radius: Vector2, strength: float, is_dock: bool) -> void:
	var across := axis.orthogonal()
	var extent := axis.abs() * radius.x + across.abs() * radius.y
	var resolution := Vector2(_image.get_size())
	var lower := Vector2i(((center - extent - _origin) / _size * resolution).floor()).max(Vector2i.ZERO)
	var upper := Vector2i(((center + extent - _origin) / _size * resolution).ceil()).min(_image.get_size())
	for z in range(lower.y, upper.y):
		for x in range(lower.x, upper.x):
			var point := _origin + (Vector2(x, z) + Vector2(0.5, 0.5)) / resolution * _size
			var delta := point - center
			var local := Vector2(delta.dot(axis), delta.dot(across)) / radius
			var distance := maxf(absf(local.x), absf(local.y)) if is_dock else local.length()
			var inner := 0.65 if is_dock else 0.07
			var value := strength * (1.0 - smoothstep(inner, 1.0, distance))
			var pixel := _image.get_pixel(x, z)
			if is_dock:
				pixel.b = maxf(pixel.b, value)
			else:
				pixel.g = maxf(pixel.g, value)
			_image.set_pixel(x, z, pixel)
