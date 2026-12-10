extends RefCounted

const TITLES := ["Rooftop Rush", "Neon Junction", "Skyline Summit"]
const DESCRIPTIONS := [
	"Warm up over the rooftops.",
	"Time your jumps past moving cranes.",
	"Climb spring decks above the clouds.",
]
const ACCENTS := ["ffd275", "52f2dd", "d1a9ff"]
const SKY_TOP := ["5f69a0", "182c5b", "6955a1"]
const SKY_HORIZON := ["ffbe89", "5a80bd", "e9b7ee"]
const WAYPOINTS := [
	[],
	[
		Vector3(0, 0, 0), Vector3(4, 1, -13), Vector3(-3, 3, -27),
		Vector3(-8, 5, -41), Vector3(0, 7, -55), Vector3(8, 9, -68),
		Vector3(3, 11, -82), Vector3(-3, 12, -96),
	],
	[
		Vector3(0, 0, 0), Vector3(-5, 3, -13), Vector3(2, 6, -25),
		Vector3(8, 10, -39), Vector3(0, 15, -52), Vector3(-8, 20, -65),
		Vector3(0, 24, -80), Vector3(8, 29, -93), Vector3(0, 34, -106),
	],
]
const PLATFORM := preload("res://scripts/platform.gd")
const HAZARD := preload("res://scripts/hazard.gd")


static func light_world(world: Node3D, course: int) -> void:
	var world_environment := world.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_environment == null:
		world_environment = WorldEnvironment.new()
		world_environment.name = "WorldEnvironment"
		world.add_child(world_environment)
	var accent := Color(ACCENTS[course])
	var top := Color(SKY_TOP[course])
	var horizon := Color(SKY_HORIZON[course])
	var environment := Environment.new()
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = top
	sky_material.sky_horizon_color = horizon
	sky_material.ground_bottom_color = top.darkened(0.65)
	sky_material.ground_horizon_color = horizon
	sky_material.sun_angle_max = 13.0
	sky.sky_material = sky_material
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = top.lerp(Color.WHITE, 0.55)
	environment.ambient_light_energy = 0.78
	environment.fog_enabled = true
	environment.fog_light_color = horizon
	environment.fog_density = 0.0036
	world_environment.environment = environment

	var sun := world.get_node_or_null("Sun") as DirectionalLight3D
	if sun == null:
		sun = DirectionalLight3D.new()
		sun.name = "Sun"
		world.add_child(sun)
	sun.rotation_degrees = Vector3(-37, -30, 0)
	sun.light_energy = 1.22
	sun.light_color = Color.WHITE.lerp(accent, 0.25)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 85.0


static func build(world: Node3D, course: int) -> void:
	var accent := Color(ACCENTS[course])
	var roof := material(Color("#263151") if course == 1 else Color("#464368"))
	var side := material(Color("#192643") if course == 1 else Color("#3a3357"))
	var light_strip := material(accent, 0.42)
	var window := material(Color("#62aee5") if course == 1 else Color("#ffc3b8"), 0.2)
	var points: Array = WAYPOINTS[course]
	var markers := Node3D.new()
	markers.name = "Markers"
	world.add_child(markers)
	var start := Marker3D.new()
	start.name = "PlayerStart"
	start.position = Vector3(0, 0.55, 1.8)
	markers.add_child(start)

	for i in points.size():
		var point: Vector3 = points[i]
		var is_bookend := i == 0 or i == points.size() - 1
		var size := Vector3(10, 1, 9) if is_bookend else Vector3(7.5, 1, 7)
		var deck := StaticBody3D.new()
		deck.name = "Deck%d" % (i + 1)
		deck.position = point - Vector3.UP * 0.5
		world.add_child(deck)
		var shape := CollisionShape3D.new()
		var collider := BoxShape3D.new()
		collider.size = size
		shape.shape = collider
		deck.add_child(shape)
		box(deck, size, Vector3.ZERO, roof)
		box(deck, Vector3(size.x * 0.91, 43, size.z * 0.88), Vector3(0, -22, 0), side)
		for edge in [-1.0, 1.0]:
			box(deck, Vector3(size.x, 0.13, 0.13), Vector3(0, 0.43, edge * size.z * 0.5), light_strip)
			box(deck, Vector3(0.13, 0.13, size.z), Vector3(edge * size.x * 0.5, 0.43, 0), light_strip)
			for row in range(3):
				box(deck, Vector3(size.x * 0.72, 0.19, 0.12),
					Vector3(0, -3.3 - 3.2 * row, edge * size.z * 0.443), window)
		if i < points.size() - 1:
			var heading: Vector3 = points[i + 1] - point
			heading.y = 0.0
			var direction := heading.normalized()
			direction_marker(deck, Vector3.UP * 0.515 + direction * 2.2, direction, light_strip)
			_add_coin(world, point + direction * 2.7 + Vector3.UP * 1.3)
		if not is_bookend:
			_add_coin(world, point + Vector3(0, 1.3, 0.9))

	_add_skyline(world, course, side, window)
	if course == 1:
		_transfer(world, Vector3(0.5, 2.1, -20), 1, 3.6, 1.22, accent)
		_transfer(world, Vector3(-4, 5.7, -48), 2, 0.0, 1.0, Color("#ffd275"))
		_transfer(world, Vector3(5, 10, -75), 1, 3.0, 1.45, accent)
		_swing(world, Vector3(-3, 7.5, -28), 3.5, 1.5)
		_swing(world, Vector3(8, 13.3, -69), 3.2, 1.65)
	else:
		_add_cloud_banks(world)
		_transfer(world, Vector3(1.8, 6.0, -27.2), 3, 0.0, 1.0, accent)
		_transfer(world, Vector3(4.4, 12, -46), 2, 0.0, 1.0, Color("#ffd275"))
		_transfer(world, Vector3(-8, 20.0, -67.2), 3, 0.0, 1.0, accent)
		_transfer(world, Vector3(4.2, 26, -87), 1, 2.85, 1.35, accent)
		_swing(world, Vector3(8, 15, -40), 3.4, 1.65)
		_swing(world, Vector3(8, 33.2, -95), 2.8, 1.9)

	var finish: Vector3 = points.back()
	var goal := area(Vector3(4.5, 2.6, 3.3))
	goal.name = "GoalZone"
	goal.position = finish + Vector3(0, 1.3, 0)
	markers.add_child(goal)


static func area(size: Vector3) -> Area3D:
	var zone := Area3D.new()
	zone.collision_layer = 0
	zone.collision_mask = 1
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	var trigger := BoxShape3D.new()
	trigger.size = size
	shape.shape = trigger
	zone.add_child(shape)
	return zone


static func gate(world: Node3D, point: Vector3, title: String, tint: Color) -> Node3D:
	var arch := Node3D.new()
	arch.position = point
	world.add_child(arch)
	var paint := material(tint, 0.65)
	var frame := material(Color("#212b44"))
	for side in [-1.0, 1.0]:
		box(arch, Vector3(0.38, 3.4, 0.46), Vector3(side * 2.0, 1.7, 0), frame)
		box(arch, Vector3(0.14, 3.32, 0.5), Vector3(side * 2.0, 1.7, 0), paint)
	box(arch, Vector3(4.38, 0.6, 0.5), Vector3(0, 3.28, 0), frame)
	box(arch, Vector3(4.4, 0.09, 0.54), Vector3(0, 3.56, 0), paint)
	box(arch, Vector3(4.0, 0.045, 0.65), Vector3(0, 0.03, 0), paint)
	var label := Label3D.new()
	label.text = title
	label.position = Vector3(0, 3.28, 0.28)
	label.font_size = 62
	label.font = preload("res://assets/fonts/BarlowCondensed-ExtraBoldItalic.ttf")
	label.pixel_size = 0.011
	label.modulate = tint
	label.outline_size = 0
	arch.add_child(label)
	return arch


static func material(color: Color, emission: float = 0.0) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.roughness = 0.73
	if emission > 0.0:
		result.emission_enabled = true
		result.emission = color
		result.emission_energy_multiplier = emission
	return result


static func box(parent: Node3D, size: Vector3, position: Vector3, paint: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.position = position
	instance.material_override = paint
	parent.add_child(instance)
	return instance


static func direction_marker(parent: Node3D, point: Vector3, direction: Vector3, paint: Material) -> void:
	var arrow := Node3D.new()
	arrow.position = point
	arrow.rotation.y = atan2(direction.x, direction.z)
	parent.add_child(arrow)
	for side in [-1.0, 1.0]:
		var stripe := box(arrow, Vector3(0.17, 0.025, 0.83), Vector3(side * 0.28, 0, 0), paint)
		stripe.rotation.y = -side * PI * 0.25


static func _add_coin(world: Node3D, point: Vector3) -> void:
	var coin := Area3D.new()
	coin.position = point
	coin.add_to_group("coins")
	var collider := CollisionShape3D.new()
	collider.name = "Shape"
	collider.shape = SphereShape3D.new()
	coin.add_child(collider)
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.37
	mesh.bottom_radius = 0.37
	mesh.height = 0.11
	var coin_mesh := MeshInstance3D.new()
	coin_mesh.mesh = mesh
	coin_mesh.rotation.x = PI * 0.5
	coin_mesh.material_override = material(Color("#ffc04f"), 0.4)
	coin.add_child(coin_mesh)
	var rim := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.28
	ring.outer_radius = 0.35
	ring.rings = 12
	ring.ring_segments = 20
	rim.mesh = ring
	rim.rotation.x = PI * 0.5
	rim.material_override = material(Color("#ffe39a"), 0.35)
	coin.add_child(rim)
	world.add_child(coin)


static func _transfer(world: Node3D, point: Vector3, kind: int, span: float, speed: float, tint: Color) -> void:
	var platform := AnimatableBody3D.new()
	platform.position = point
	platform.set_script(PLATFORM)
	platform.set("kind", kind)
	platform.set("size", Vector3(3.65, 0.6, 3.65))
	platform.set("move_range", span)
	platform.set("move_speed", speed)
	platform.set("top_color", tint)
	world.add_child(platform)


static func _swing(world: Node3D, point: Vector3, length: float, speed: float) -> void:
	var hazard := Node3D.new()
	hazard.position = point
	hazard.set_script(HAZARD)
	hazard.set("length", length)
	hazard.set("speed", speed)
	world.add_child(hazard)


static func _add_skyline(world: Node3D, course: int, building: Material, windows: Material) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4901 + course
	for side in [-1.0, 1.0]:
		for row in range(2):
			for index in range(9):
				var x: float = side * (25.0 + row * 24.0 + rng.randf_range(-3.0, 3.0))
				var z := 10.0 - index * 15.0 + rng.randf_range(-3.0, 3.0)
				var height := rng.randf_range(15, 68) + index * 1.4
				var width := rng.randf_range(5.0, 13.0)
				var center := Vector3(x, height * 0.5 - 45.0, z)
				box(world, Vector3(width, height, 8), center, building)
				for floor_index in range(5):
					var offset := Vector3(0, height * 0.5 - floor_index * 2.6 - 2.1, 4.04)
					box(world, Vector3(width * 0.72, 0.24, 0.06), center + offset, windows)


static func _add_cloud_banks(world: Node3D) -> void:
	var puff := SphereMesh.new()
	puff.radial_segments = 16
	puff.rings = 8
	var mist := material(Color("#e9dcff"), 0.22)
	var rng := RandomNumberGenerator.new()
	rng.seed = 323
	for side in [-1.0, 1.0]:
		for bank in range(5):
			var center := Vector3(side * rng.randf_range(32, 61), -6 + bank * 2.1, -bank * 25.0)
			for piece in range(3):
				var cloud := MeshInstance3D.new()
				cloud.mesh = puff
				cloud.material_override = mist
				cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				cloud.scale = Vector3(rng.randf_range(9, 18), rng.randf_range(2.1, 4.2), rng.randf_range(6, 12))
				cloud.position = center + Vector3(piece * 6.5, rng.randf_range(-1.5, 1.5), rng.randf_range(-3, 3))
				world.add_child(cloud)
