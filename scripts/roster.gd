extends RefCounted

const NAMES := ["The Original", "Office Guy", "The Builder", "Astronaut", "The Alien", "The Robot", "The Pro"]
const BIOS := [
	"The bouncer who started it all.",
	"Clocked out. Launched off.",
	"Hard hat on. Safety optional.",
	"One giant bounce for bouncers.",
	"Earth gravity is a suggestion.",
	"Calibrated for maximum airtime.",
	"Plays every rooftop like a final.",
]
const COLORS := ["a6f071", "a4bafa", "ffb85e", "e9f4ff", "b69bff", "69e2ea", "ff8597"]
const MODELS := [
	preload("res://assets/characters/butt_bouncer.tscn"),
	preload("res://assets/characters/optional/02_office_guy.glb"),
	preload("res://assets/characters/optional/03_builder.glb"),
	preload("res://assets/characters/optional/04_astronaut.glb"),
	preload("res://assets/characters/optional/05_alien.glb"),
	preload("res://assets/characters/optional/06_robot.glb"),
	preload("res://assets/characters/optional/07_the_pro.glb"),
]


static func mount(parent: Node3D, index: int) -> Node3D:
	var model: Node3D = MODELS[index].instantiate()
	parent.add_child(model)
	if index == 0:
		_color_original(model)
	var bounds := AABB()
	var first_mesh := true
	for value in model.find_children("*", "MeshInstance3D", true, false):
		var part := value as MeshInstance3D
		var local_transform := model.global_transform.affine_inverse() * part.global_transform
		var part_bounds := local_transform * part.get_aabb()
		bounds = part_bounds if first_mesh else bounds.merge(part_bounds)
		first_mesh = false
	var model_scale := 2.05 / bounds.size.y
	model.scale = Vector3.ONE * model_scale
	model.position = -bounds.get_center() * model_scale + Vector3.UP * 0.085
	return model


static func add_limb(model: Node3D, side: String, limb: String) -> Node3D:
	var parts: Array[Node3D] = []
	var pivot_part: MeshInstance3D
	var is_arm := limb == "arm"
	for value in model.find_children("*", "MeshInstance3D", true, false):
		var part := value as MeshInstance3D
		var part_name := String(part.name).to_lower().replace("_", " ")
		if not part_name.begins_with(side + " "):
			continue
		var detail := part_name.trim_prefix(side + " ")
		if detail == ("upper arm" if is_arm else "thigh"):
			pivot_part = part
		if (is_arm and detail.begins_with("upper arm")) or (not is_arm and detail == "thigh"):
			parts.append(part)
		elif is_arm and ["elbow", "forearm", "glove", "cuff", "wrist"].has(detail.get_slice(" ", 0)):
			parts.append(part)
		elif not is_arm and ["knee", "shin", "shoe", "sole", "toe"].has(detail.get_slice(" ", 0)):
			parts.append(part)
	if pivot_part == null:
		return null
	var pivot := Node3D.new()
	pivot.name = side.capitalize() + limb.capitalize()
	model.add_child(pivot)
	var bounds := pivot_part.get_aabb()
	var joint := bounds.get_center() + Vector3.UP * bounds.size.y * 0.38
	pivot.global_position = pivot_part.to_global(joint)
	for part in parts:
		part.reparent(pivot, true)
	return pivot


static func _color_original(model: Node3D) -> void:
	for value in model.find_children("*", "MeshInstance3D", true, false):
		var part := value as MeshInstance3D
		var color: Color
		match String(part.name).to_lower():
			"body":
				color = Color("#44cb60")
			"butt", "butt2":
				color = Color("#f24750")
			"leg1":
				color = Color("#365de9")
			"meshinstance3d", "meshinstance3d2":
				color = Color("#17182a")
			"hand1", "hand2", "finger", "finger2", "finger3", "finger4", "finger5", "finger6", "finger7", "finger8", "mouth":
				color = Color("#ffce31")
			"eye1", "eye2":
				color = Color("#10101a")
			_:
				continue
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.46
		part.material_override = material
