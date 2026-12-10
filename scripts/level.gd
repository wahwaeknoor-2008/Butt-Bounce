extends Node3D

signal charge_changed(amount: float)
signal notice(text: String)
signal coin_changed(collected: int, total: int)
signal completed(collected: int, total: int)

const COURSE := preload("res://scripts/course.gd")
const WORLD_SCENE: PackedScene = preload("res://scenes/world.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const PLATFORM_SCRIPT: Script = preload("res://scripts/platform.gd")
const HAZARD_SCRIPT: Script = preload("res://scripts/hazard.gd")

var world: Node3D
var player: ButtBouncePlayer
var camera: Camera3D
var course_index := 0
var character_index := 0
var _last_checkpoint := -1
var coins_collected := 0
var total_coins := 0
var _coin_nodes: Array[Area3D] = []
var _coin_base_heights: Dictionary = {}
var won := false
var _detail_time := 0.0
var _rotating_details: Array[Node3D] = []
var _warning_lights: Array[OmniLight3D] = []

var _camera_yaw := PI
var _camera_pitch := 0.34
var _camera_distance := 10.0
var _mouse_sensitivity := 0.003
var _min_camera_distance := 5.0
var _max_camera_distance := 16.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	world = WORLD_SCENE.instantiate() if course_index == 0 else Node3D.new()
	add_child(world)
	if course_index == 0:
		_add_rooftop_details()
		_add_extra_rooftop_challenges()
		_mark_rooftop_route()
	else:
		COURSE.build(world, course_index)
	COURSE.light_world(world, course_index)

	player = PLAYER_SCENE.instantiate() as ButtBouncePlayer
	player.character_index = character_index
	add_child(player)
	var start_marker: Marker3D = world.get_node("Markers/PlayerStart")
	player.set_spawn(start_marker.global_position + Vector3.UP * 0.55)
	player.player_fell.connect(_on_player_fell)
	player.charge_updated.connect(func(amount: float) -> void: charge_changed.emit(amount))
	player.bounce_launched.connect(_on_bounce_launched)
	player.bounce_landed.connect(_on_bounce_landed)
	_setup_coin_collection()
	_create_camera()

	var goal: Area3D = world.get_node("Markers/GoalZone")
	goal.body_entered.connect(_on_goal_entered)
	var points: Array = COURSE.WAYPOINTS[course_index]
	var finish: Vector3 = Vector3(17, 31, -112) if course_index == 0 else points.back()
	COURSE.gate(world, finish, "FINISH", Color(COURSE.ACCENTS[course_index]))
	if course_index == 0:
		_add_checkpoint(Vector3(-13, 7.5, -52), 0)
		_add_checkpoint(Vector3(-4, 26.5, -90), 1)
	else:
		_add_checkpoint(points[3], 0)
		_add_checkpoint(points[5], 1)


func _add_checkpoint(point: Vector3, index: int) -> void:
	var gate: Node3D = COURSE.gate(world, point, "CHECKPOINT", Color("#67efce"))
	var zone: Area3D = COURSE.area(Vector3(5.4, 2.0, 5.0))
	zone.position.y = 1.0
	gate.add_child(zone)
	zone.body_entered.connect(_on_checkpoint_entered.bind(point, index))


func _on_checkpoint_entered(body: Node3D, point: Vector3, index: int) -> void:
	if body != player or index <= _last_checkpoint or won:
		return
	_last_checkpoint = index
	player.set_checkpoint(point)
	notice.emit("CHECKPOINT SAVED")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_camera_yaw -= event.relative.x * _mouse_sensitivity
		_camera_pitch = clampf(
			_camera_pitch - event.relative.y * _mouse_sensitivity,
			-0.28,
			0.88
		)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_camera_distance = maxf(_min_camera_distance, _camera_distance - 0.8)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_camera_distance = minf(_max_camera_distance, _camera_distance + 0.8)


func _process(delta: float) -> void:
	if player == null or camera == null:
		return

	_detail_time += delta
	for rotor in _rotating_details:
		rotor.rotate_y(delta * 2.2)
	for warning_light in _warning_lights:
		warning_light.light_energy = 0.65 + 0.45 * (0.5 + 0.5 * sin(_detail_time * 3.2))

	# Check pickups independently of Area3D collision signals.
	_check_coin_proximity()

	# Coins spin and gently hover so players can recognize pickups from a distance.
	for coin_index in range(_coin_nodes.size()):
		var coin := _coin_nodes[coin_index]
		if not is_instance_valid(coin):
			continue
		coin.rotate_y(delta * 2.4)
		var base_height := float(_coin_base_heights.get(coin.get_instance_id(), coin.position.y))
		coin.position.y = base_height + sin(_detail_time * 3.0 + float(coin_index) * 0.35) * 0.12

	player.set_camera_yaw(_camera_yaw)
	var target := player.global_position + Vector3.UP * 0.9
	var horizontal_distance := _camera_distance * cos(_camera_pitch)
	var vertical_distance := _camera_distance * sin(_camera_pitch)
	var camera_offset := Vector3(
		-sin(_camera_yaw) * horizontal_distance,
		vertical_distance,
		-cos(_camera_yaw) * horizontal_distance
	)
	var desired_camera_position := target + camera_offset
	camera.global_position = camera.global_position.lerp(
		desired_camera_position,
		1.0 - exp(-10.0 * delta)
	)
	camera.look_at(target, Vector3.UP)


func _setup_coin_collection() -> void:
	_coin_nodes.clear()
	_coin_base_heights.clear()
	coins_collected = 0

	for coin_node in get_tree().get_nodes_in_group("coins"):
		var coin := coin_node as Area3D
		if coin == null or not world.is_ancestor_of(coin):
			continue

		# Only the player's collision layer should trigger the pickup.
		coin.collision_layer = 0
		coin.collision_mask = 1
		coin.monitoring = true
		coin.monitorable = true
		coin.body_entered.connect(_on_coin_body_entered.bind(coin))

		# Give the Area3D an independently-sized pickup volume, rather than
		# relying on the decorative coin mesh dimensions.
		var coin_shape := coin.get_node_or_null("Shape") as CollisionShape3D
		if coin_shape != null and coin_shape.shape is SphereShape3D:
			var pickup_shape := (coin_shape.shape as SphereShape3D).duplicate() as SphereShape3D
			pickup_shape.radius = 1.05
			coin_shape.shape = pickup_shape
		_coin_nodes.append(coin)
		_coin_base_heights[coin.get_instance_id()] = coin.position.y

	total_coins = _coin_nodes.size()
	_update_coin_counter()


func _on_coin_body_entered(body: Node3D, coin: Area3D) -> void:
	if body != player:
		return
	_collect_coin(coin)


func _check_coin_proximity() -> void:
	if player == null:
		return

	# Backup pickup test: compare coins to the player's body height and
	# horizontal position. Explicit types are important here because duplicate()
	# returns an untyped Array to the GDScript parser.
	var coins_to_check: Array[Area3D] = _coin_nodes.duplicate()
	for coin_value in coins_to_check:
		var coin: Area3D = coin_value as Area3D
		if coin == null or not is_instance_valid(coin) or coin.has_meta("collected"):
			continue

		var coin_position: Vector3 = coin.global_position
		var player_position: Vector3 = player.global_position
		var closest_body_height: float = clampf(
			coin_position.y,
			player_position.y - 0.25,
			player_position.y + 2.25
		)
		var horizontal_distance: float = Vector2(
			coin_position.x - player_position.x,
			coin_position.z - player_position.z
		).length()
		var vertical_distance: float = absf(coin_position.y - closest_body_height)

		if horizontal_distance <= 1.5 and vertical_distance <= 1.35:
			_collect_coin(coin)

func _collect_coin(coin: Area3D) -> void:
	if not is_instance_valid(coin) or coin.has_meta("collected"):
		return

	coin.set_meta("collected", true)
	coin.set_deferred("monitoring", false)
	coins_collected += 1
	_update_coin_counter()
	_show_coin_pickup(coin.global_position)
	_coin_nodes.erase(coin)
	coin.queue_free()


func _update_coin_counter() -> void:
	coin_changed.emit(coins_collected, total_coins)


func _show_coin_pickup(world_position: Vector3) -> void:
	var popup := Label3D.new()
	popup.name = "CoinPickupPopup"
	popup.text = "+1"
	popup.font_size = 64
	popup.outline_size = 12
	popup.modulate = Color(1.0, 0.86, 0.24, 1.0)
	popup.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	world.add_child(popup)
	popup.global_position = world_position + Vector3.UP * 0.65

	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(
		popup,
		"global_position",
		popup.global_position + Vector3.UP * 1.35,
		0.62
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(popup, "modulate:a", 0.0, 0.62)
	tween.finished.connect(popup.queue_free)


func _mark_rooftop_route() -> void:
	var paint: Material = COURSE.material(Color("#ffca72"), 0.35)
	var takeoffs := [
		[Vector3(0, 0.019, -4.6), Vector3.FORWARD],
		[Vector3(1.5, 1.52, -16.0), Vector3(0.46, 0, -0.89)],
		[Vector3(4.6, 3.02, -39.15), Vector3(-0.50, 0, -0.86)],
		[Vector3(-6.0, 6.02, -53.2), Vector3.LEFT],
		[Vector3(-15.6, 7.52, -53.2), Vector3.LEFT],
		[Vector3(-23.5, 9.02, -53.7), Vector3.FORWARD],
		[Vector3(-21.6, 12.52, -74.0), Vector3(0.39, 0, -0.92)],
		[Vector3(-12.7, 25.02, -82.0), Vector3(0.8, 0, -0.6)],
	]
	for marker in takeoffs:
		COURSE.direction_marker(world, marker[0], marker[1], paint)


func _add_rooftop_details() -> void:
	var metal := _make_detail_material(Color(0.28, 0.34, 0.40), 0.72, 0.34)
	var painted_metal := _make_detail_material(Color(0.78, 0.34, 0.16), 0.48, 0.46)
	var warning := _make_detail_material(Color(1.0, 0.58, 0.12), 0.25, 0.3)
	warning.emission_enabled = true
	warning.emission = Color(1.0, 0.24, 0.05)
	warning.emission_energy_multiplier = 0.75

	# Additional ducts and exhaust stacks make each roof feel like a working
	# city building rather than a bare blockout.
	_add_horizontal_pipe(Vector3(8.4, 3.12, -27.4), 3.2, metal)
	_add_horizontal_pipe(Vector3(-2.0, 6.12, -54.0), 3.0, metal)
	_add_horizontal_pipe(Vector3(-22.0, 12.62, -74.0), 3.6, metal)
	_add_vertical_vent(Vector3(-15.8, 7.5, -54.5), 1.8, 0.38, metal)
	_add_vertical_vent(Vector3(-5.8, 26.5, -91.6), 2.0, 0.42, metal)
	_add_vertical_vent(Vector3(18.8, 31.0, -114.0), 2.3, 0.48, metal)

	# Animated extractor fans and pulsing aircraft warning beacons.
	_add_rooftop_fan(Vector3(8.3, 3.0, -24.8), metal)
	_add_rooftop_fan(Vector3(-1.2, 6.0, -52.4), metal)
	_add_rooftop_fan(Vector3(-21.7, 12.5, -72.0), metal)
	_add_rooftop_fan(Vector3(17.0, 31.0, -112.0), metal)

	_add_warning_beacon(Vector3(-16.0, 7.5, -49.5), warning)
	_add_warning_beacon(Vector3(4.6, 28.0, -94.0), warning)
	_add_warning_beacon(Vector3(20.3, 31.0, -108.0), warning)

	# Small painted safety barriers help frame the edges without closing the
	# jumps between rooftops.
	_add_safety_barrier(Vector3(-4.0, 6.05, -48.2), 4.0, painted_metal)
	_add_safety_barrier(Vector3(-24.0, 12.55, -68.1), 4.0, painted_metal)


func _add_extra_rooftop_challenges() -> void:
	# A moving transfer pad bridges the first rooftop gap.
	_add_platform("MovingTransfer_01", Vector3(2.0, 2.55, -19.5), Vector3(3.4, 0.55, 3.2), 1, 2.2, 0.85, Color(0.36, 0.47, 0.56))
	# A second moving pad creates a side-to-side landing between the mid roofs.
	_add_platform("MovingTransfer_02", Vector3(-9.2, 6.85, -52.0), Vector3(3.0, 0.55, 3.0), 1, 1.8, 0.72, Color(0.38, 0.48, 0.56))
	# This high transfer platform makes the climb to the upper city roofs a
	# readable two-stage jump instead of an abrupt, nearly impossible gap.
	_add_platform("SummitStep", Vector3(-19.5, 18.6, -79.0), Vector3(4.2, 0.6, 4.0), 0, 0.0, 0.0, Color("#ffbd63"))

	# New swinging wrecking balls occupy the early and middle sections too.
	_add_swing_hazard("RooftopMace_03", Vector3(8.2, 6.5, -38.3), 2.7, 1.45)
	_add_swing_hazard("RooftopMace_04", Vector3(-6.4, 9.6, -49.2), 2.8, 1.2)
	_add_swing_hazard("RooftopMace_05", Vector3(-26.8, 16.3, -69.6), 3.0, 1.35)
	_add_swing_hazard("RooftopMace_06", Vector3(-14.0, 28.8, -84.0), 3.0, 1.6)


func _add_platform(
	platform_name: String,
	world_position: Vector3,
	platform_size: Vector3,
	platform_kind: int,
	travel_range: float,
	speed: float,
	color: Color
) -> void:
	var platform := AnimatableBody3D.new()
	platform.name = platform_name
	platform.position = world_position
	platform.set_script(PLATFORM_SCRIPT)
	platform.set("kind", platform_kind)
	platform.set("size", platform_size)
	platform.set("move_range", travel_range)
	platform.set("move_speed", speed)
	platform.set("top_color", color)
	world.add_child(platform)


func _add_swing_hazard(hazard_name: String, world_position: Vector3, chain_length: float, swing_speed: float) -> void:
	var hazard := Node3D.new()
	hazard.name = hazard_name
	hazard.position = world_position
	hazard.set_script(HAZARD_SCRIPT)
	hazard.set("length", chain_length)
	hazard.set("speed", swing_speed)
	world.add_child(hazard)


func _add_rooftop_fan(world_position: Vector3, material: Material) -> void:
	var fan := Node3D.new()
	fan.name = "AnimatedRoofExtractor"
	fan.position = world_position
	world.add_child(fan)

	var base := MeshInstance3D.new()
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 0.72
	base_mesh.bottom_radius = 0.82
	base_mesh.height = 0.28
	base.mesh = base_mesh
	base.material_override = material
	base.position.y = 0.14
	fan.add_child(base)

	var rotor := Node3D.new()
	rotor.name = "FanRotor"
	rotor.position.y = 0.32
	fan.add_child(rotor)
	for blade_index in range(4):
		var blade := MeshInstance3D.new()
		var blade_mesh := BoxMesh.new()
		blade_mesh.size = Vector3(1.22, 0.09, 0.24)
		blade.mesh = blade_mesh
		blade.material_override = material
		blade.rotation.y = float(blade_index) * PI * 0.5
		rotor.add_child(blade)
	var hub := MeshInstance3D.new()
	var hub_mesh := CylinderMesh.new()
	hub_mesh.top_radius = 0.2
	hub_mesh.bottom_radius = 0.2
	hub_mesh.height = 0.28
	hub.mesh = hub_mesh
	hub.material_override = material
	rotor.add_child(hub)
	_rotating_details.append(rotor)


func _add_horizontal_pipe(world_position: Vector3, pipe_length: float, material: Material) -> void:
	var pipe := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.09
	mesh.bottom_radius = 0.09
	mesh.height = pipe_length
	mesh.radial_segments = 16
	pipe.mesh = mesh
	pipe.material_override = material
	pipe.position = world_position
	pipe.rotation.x = PI * 0.5
	world.add_child(pipe)
	for side in [-1.0, 1.0]:
		var support := MeshInstance3D.new()
		var support_mesh := BoxMesh.new()
		support_mesh.size = Vector3(0.16, 0.28, 0.16)
		support.mesh = support_mesh
		support.material_override = material
		support.position = world_position + Vector3(0.0, -0.13, side * pipe_length * 0.32)
		world.add_child(support)


func _add_vertical_vent(world_position: Vector3, vent_height: float, radius: float, material: Material) -> void:
	var vent := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius * 0.86
	mesh.height = vent_height
	mesh.radial_segments = 20
	vent.mesh = mesh
	vent.material_override = material
	vent.position = world_position + Vector3(0.0, vent_height * 0.5, 0.0)
	world.add_child(vent)

	var cap := MeshInstance3D.new()
	var cap_mesh := CylinderMesh.new()
	cap_mesh.top_radius = radius * 1.18
	cap_mesh.bottom_radius = radius * 1.18
	cap_mesh.height = 0.12
	cap.mesh = cap_mesh
	cap.material_override = material
	cap.position = world_position + Vector3(0.0, vent_height, 0.0)
	world.add_child(cap)


func _add_warning_beacon(world_position: Vector3, material: Material) -> void:
	var beacon := OmniLight3D.new()
	beacon.name = "PulsingRoofBeacon"
	beacon.position = world_position + Vector3(0.0, 1.1, 0.0)
	beacon.light_color = Color(1.0, 0.32, 0.12)
	beacon.light_energy = 0.9
	beacon.omni_range = 6.0
	world.add_child(beacon)
	_warning_lights.append(beacon)

	var lamp := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.16
	mesh.height = 0.32
	lamp.mesh = mesh
	lamp.material_override = material
	lamp.position = beacon.position
	world.add_child(lamp)


func _add_safety_barrier(world_position: Vector3, barrier_length: float, material: Material) -> void:
	var top_rail := MeshInstance3D.new()
	var top_mesh := BoxMesh.new()
	top_mesh.size = Vector3(barrier_length, 0.10, 0.10)
	top_rail.mesh = top_mesh
	top_rail.material_override = material
	top_rail.position = world_position + Vector3(0.0, 1.05, 0.0)
	world.add_child(top_rail)

	for end in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		var post_mesh := BoxMesh.new()
		post_mesh.size = Vector3(0.10, 1.05, 0.10)
		post.mesh = post_mesh
		post.material_override = material
		post.position = world_position + Vector3(end * barrier_length * 0.5, 0.52, 0.0)
		world.add_child(post)


func _make_detail_material(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _create_camera() -> void:
	camera = Camera3D.new()
	camera.name = "FollowCamera"
	camera.fov = 68.0
	add_child(camera)
	camera.current = true
	_camera_yaw = player.visual.rotation.y
	var target := player.global_position + Vector3.UP * 0.9
	var horizontal_distance := _camera_distance * cos(_camera_pitch)
	var vertical_distance := _camera_distance * sin(_camera_pitch)
	var camera_offset := Vector3(
		-sin(_camera_yaw) * horizontal_distance,
		vertical_distance,
		-cos(_camera_yaw) * horizontal_distance
	)
	camera.global_position = target + camera_offset
	camera.look_at(target, Vector3.UP)


func _on_bounce_launched() -> void:
	_emit_bounce_ring(player.global_position + Vector3.UP * 0.10, 1.9)


func _on_bounce_landed() -> void:
	_emit_bounce_ring(player.global_position + Vector3.UP * 0.035, 1.3)


func _emit_bounce_ring(point: Vector3, radius: float) -> void:
	var ripple := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.7
	ring.outer_radius = 0.86
	ring.rings = 12
	ring.ring_segments = 32
	ripple.mesh = ring
	var tint := Color(COURSE.ACCENTS[course_index])
	var paint: StandardMaterial3D = COURSE.material(tint, 0.6)
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ripple.material_override = paint
	ripple.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(ripple)
	ripple.global_position = point
	ripple.scale = Vector3(0.45, 0.32, 0.45)
	var tween := ripple.create_tween().set_parallel()
	tween.tween_property(ripple, "scale", Vector3(radius, 0.15, radius), 0.36)
	tween.tween_property(paint, "albedo_color:a", 0.0, 0.36)
	tween.chain().tween_callback(ripple.queue_free)


func _on_player_fell() -> void:
	notice.emit("BACK TO CHECKPOINT" if _last_checkpoint >= 0 else "BACK TO START")


func _on_goal_entered(body: Node3D) -> void:
	if body == player and not won:
		won = true
		completed.emit.call_deferred(coins_collected, total_coins)
