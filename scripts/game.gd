extends Node3D

const UI := preload("res://scripts/game_ui.gd")
const COURSE := preload("res://scripts/course.gd")
const ROSTER := preload("res://scripts/roster.gd")
const LEVEL := preload("res://scenes/rooftop_rush.tscn")
const WORLD := preload("res://scenes/world.tscn")
const SCREEN := Rect2(0, 0, 1280, 720)

enum Screen { HOME, RUN, PAUSE, CLEAR, VICTORY }

var _screen := Screen.HOME
var _character := 0
var _stage := 0
var _run_coins := 0
var _run_total := 0
var _elapsed := 0.0
var _level: Node3D
var _backdrop: Node3D
var _canvas: CanvasLayer
var _surface: Control
var _hud: Control
var _overlay: Control
var _preview_turntable: Node3D
var _preview_model: Node3D
var _preview_time := 0.0
var _character_name: Label
var _character_bio: Label
var _character_count: Label
var _roster_buttons: Array[Button] = []
var _charge: ProgressBar
var _power: Label
var _coins: Label
var _notice: Label
var _notice_until := 0.0
var _loading_stage := false


func _ready() -> void:
	_canvas = CanvasLayer.new()
	add_child(_canvas)
	_show_home()


func _process(delta: float) -> void:
	if _screen == Screen.RUN:
		_elapsed += delta
		if _notice.visible and _elapsed >= _notice_until:
			_notice.hide()
	if is_instance_valid(_preview_model):
		_preview_time += delta
		_preview_model.rotation.y = -0.34 + sin(_preview_time * 1.25) * 0.32
		_preview_model.position.y = sin(_preview_time * 2.0) * 0.045


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if _screen == Screen.RUN:
			_pause()
			get_viewport().set_input_as_handled()
		elif _screen == Screen.PAUSE:
			_resume()
			get_viewport().set_input_as_handled()


func _show_home() -> void:
	_drop_world()
	get_tree().paused = false
	_screen = Screen.HOME
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_backdrop()
	_replace_surface()
	_lobby_shade()
	UI.tint(_surface, Rect2(56, 51, 30, 4), UI.GOLD)
	UI.label(_surface, "ROOFTOP RUSH", Rect2(99, 40, 260, 28), 17, UI.GOLD)
	UI.label(_surface, "BUTT", Rect2(49, 84, 640, 130), 145, UI.PAPER, true)
	UI.label(_surface, "BOUNCE", Rect2(48, 201, 646, 132), 145, UI.GOLD, true)
	UI.label(_surface, "Charge up. Clear the gap. Own the skyline.",
		Rect2(57, 366, 650, 30), 21, UI.PAPER)
	var launch: Button = UI.button(_surface, "START CAMPAIGN", Rect2(57, 426, 275, 62), _start_campaign, true)
	launch.grab_focus()
	UI.label(_surface, "WASD to move  •  Hold Space or click to charge", Rect2(57, 505, 590, 25), 16, UI.MUTED)
	_build_roster()
	_build_route()


func _build_backdrop() -> void:
	_backdrop = WORLD.instantiate()
	_backdrop.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(_backdrop)
	COURSE.light_world(_backdrop, 0)
	var view := Camera3D.new()
	view.fov = 74.0
	_backdrop.add_child(view)
	view.position = Vector3(18, 18, 15)
	view.look_at(Vector3(-4, 9, -56))
	view.make_current()


func _lobby_shade() -> void:
	var shade: ColorRect = UI.tint(_surface, SCREEN, Color.WHITE)
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
void fragment() {
	float shadow = mix(0.97, 0.40, smoothstep(0.18, 0.91, UV.x));
	float floor_shade = smoothstep(0.62, 1.0, UV.y) * 0.28;
	COLOR = vec4(0.045, 0.073, 0.133, min(shadow + floor_shade, 0.99));
}
"""
	var paint := ShaderMaterial.new()
	paint.shader = shader
	shade.material = paint


func _build_roster() -> void:
	var card: Panel = UI.panel(_surface, Rect2(723, 40, 501, 501), Color(0.055, 0.089, 0.16, 0.95))
	UI.label(card, "CHOOSE YOUR BOUNCER", Rect2(22, 15, 310, 32), 26, UI.PAPER, true)
	_character_count = UI.label(card, "", Rect2(367, 19, 111, 28), 15, UI.MUTED)
	_character_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_build_bouncer_preview(card, Vector2(18, 59))
	UI.button(card, "‹", Rect2(32, 185, 45, 44), _cycle_character.bind(-1))
	UI.button(card, "›", Rect2(424, 185, 45, 44), _cycle_character.bind(1))
	_character_name = UI.label(card, "", Rect2(20, 355, 460, 49), 41, UI.PAPER, true)
	_character_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_character_bio = UI.label(card, "", Rect2(18, 408, 465, 23), 16, UI.MUTED)
	_character_bio.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_roster_buttons.clear()
	for index in ROSTER.NAMES.size():
		var swatch: Button = UI.button(card, "%02d" % (index + 1),
			Rect2(24 + index * 65, 449, 60, 34), _choose_character.bind(index))
		swatch.tooltip_text = ROSTER.NAMES[index]
		swatch.add_theme_font_size_override("font_size", 18)
		_roster_buttons.append(swatch)
	_choose_character(_character)


func _build_bouncer_preview(card: Control, panel_position: Vector2) -> void:
	var display: Panel = UI.panel(card, Rect2(panel_position, Vector2(465, 290)), Color("#121e34"), UI.LINE, 10)
	var halo: ColorRect = UI.tint(display, Rect2(1, 1, 463, 287), Color.WHITE)
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
void fragment() {
	vec2 p = (UV - vec2(0.5, 0.48)) * vec2(1.55, 1.0);
	float radius = length(p);
	float ring = 1.0 - smoothstep(0.001, 0.005, abs(radius - 0.39));
	ring += 0.5 * (1.0 - smoothstep(0.001, 0.004, abs(radius - 0.47)));
	float grid = step(0.97, fract(UV.x * 23.0)) + step(0.966, fract(UV.y * 15.0));
	vec3 base = vec3(0.065, 0.11, 0.20);
	vec3 light = vec3(0.15, 0.29, 0.42) * exp(-radius * radius * 8.0);
	COLOR = vec4(base + light + 0.065 * ring + grid * 0.022, 1.0);
}
"""
	var paint := ShaderMaterial.new()
	paint.shader = shader
	halo.material = paint

	var preview := SubViewport.new()
	preview.size = Vector2i(463, 287)
	preview.transparent_bg = true
	preview.own_world_3d = true
	preview.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	display.add_child(preview)
	var texture := TextureRect.new()
	texture.texture = preview.get_texture()
	texture.position = Vector2.ONE
	texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	display.add_child(texture)
	var stage := Node3D.new()
	preview.add_child(stage)
	var camera := Camera3D.new()
	camera.fov = 39.0
	stage.add_child(camera)
	camera.position = Vector3(0, 0.42, 4.15)
	camera.look_at(Vector3(0, 0.03, 0))
	camera.make_current()
	var lighting := WorldEnvironment.new()
	lighting.environment = Environment.new()
	lighting.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	lighting.environment.ambient_light_color = Color("#d8e6ff")
	lighting.environment.ambient_light_energy = 0.85
	stage.add_child(lighting)
	_preview_light(stage, Vector3(-28, -33, 0), Color("#ffe5b2"), 1.25)
	_preview_light(stage, Vector3(22, 142, 0), Color("#5cc9ff"), 1.8)
	_preview_turntable = stage


func _preview_light(parent: Node3D, angles: Vector3, tint: Color, energy: float) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = angles
	light.light_color = tint
	light.light_energy = energy
	parent.add_child(light)


func _cycle_character(direction: int) -> void:
	_choose_character(posmod(_character + direction, ROSTER.NAMES.size()))


func _choose_character(index: int) -> void:
	_character = index
	_refresh_preview()
	var tint := Color(ROSTER.COLORS[index])
	_character_count.text = "%02d / %02d" % [index + 1, ROSTER.NAMES.size()]
	_character_name.text = ROSTER.NAMES[index].to_upper()
	_character_name.add_theme_color_override("font_color", tint)
	_character_bio.text = ROSTER.BIOS[index]
	for i in _roster_buttons.size():
		var selected := i == index
		var fill := tint if selected else Color("#192640")
		_roster_buttons[i].add_theme_stylebox_override("normal", UI.style(fill, fill if selected else UI.LINE, 7))
		_roster_buttons[i].add_theme_stylebox_override("hover", UI.style(fill.lightened(0.15), UI.LINE, 7))
		_roster_buttons[i].add_theme_stylebox_override("pressed", UI.style(fill.darkened(0.12), UI.LINE, 7))
		for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
			_roster_buttons[i].add_theme_color_override(state, UI.INK if selected else UI.PAPER)


func _refresh_preview() -> void:
	_preview_time = 0.0
	if is_instance_valid(_preview_model):
		_preview_model.free()
	_preview_model = Node3D.new()
	_preview_turntable.add_child(_preview_model)
	ROSTER.mount(_preview_model, _character)


func _build_route() -> void:
	UI.label(_surface, "CAMPAIGN ROUTE", Rect2(57, 554, 330, 22), 14, UI.MUTED)
	for index in COURSE.TITLES.size():
		var left := 56 + index * 394
		var tint := Color(COURSE.ACCENTS[index])
		var card: Panel = UI.panel(_surface, Rect2(left, 587, 380, 87))
		UI.panel(card, Rect2(14, 15, 54, 56), tint.darkened(0.77), tint.darkened(0.38), 8)
		var number: Label = UI.label(card, "%02d" % (index + 1), Rect2(14, 13, 54, 56), 31, tint, true)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UI.label(card, COURSE.TITLES[index].to_upper(), Rect2(81, 10, 285, 37), 27, UI.PAPER, true)
		UI.label(card, COURSE.DESCRIPTIONS[index], Rect2(82, 50, 287, 21), 14, UI.MUTED)


func _start_campaign() -> void:
	_stage = 0
	_run_coins = 0
	_run_total = 0
	_elapsed = 0.0
	_load_stage()


func _load_stage() -> void:
	if _loading_stage:
		return
	_loading_stage = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_build_stage.call_deferred()


func _build_stage() -> void:
	_drop_world()
	_screen = Screen.RUN
	get_tree().paused = false
	_replace_surface()
	_build_hud()
	_level = LEVEL.instantiate()
	_level.set("course_index", _stage)
	_level.set("character_index", _character)
	_level.connect("coin_changed", _update_coins)
	_level.connect("charge_changed", _update_charge)
	_level.connect("notice", _show_notice)
	_level.connect("completed", _finish_stage)
	add_child(_level)
	_loading_stage = false


func _build_hud() -> void:
	_hud = Control.new()
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_surface.add_child(_hud)
	var tint := Color(COURSE.ACCENTS[_stage])
	var stage_card: Panel = UI.panel(_hud, Rect2(27, 25, 282, 80))
	UI.tint(stage_card, Rect2(14, 14, 3, 51), tint)
	UI.label(stage_card, "COURSE %02d / %02d" % [_stage + 1, COURSE.TITLES.size()],
		Rect2(28, 10, 223, 19), 13, tint)
	UI.label(stage_card, COURSE.TITLES[_stage].to_upper(), Rect2(27, 29, 245, 38), 31, UI.PAPER, true)
	var coin_card: Panel = UI.panel(_hud, Rect2(1069, 25, 185, 73))
	UI.label(coin_card, "COINS", Rect2(16, 9, 70, 19), 13, UI.GOLD)
	_coins = UI.label(coin_card, "", Rect2(16, 29, 150, 33), 29, UI.PAPER, true)
	UI.label(_hud, "ESC  Pause    •    R  Respawn", Rect2(1034, 105, 217, 25), 14, UI.PAPER).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	var bounce_card: Panel = UI.panel(_hud, Rect2(425, 590, 430, 101))
	UI.label(bounce_card, "BOUNCE POWER", Rect2(17, 7, 250, 24), 19, UI.PAPER, true)
	_power = UI.label(bounce_card, "0%", Rect2(287, 7, 125, 24), 18, tint, true)
	_power.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_charge = ProgressBar.new()
	_charge.position = Vector2(17, 37)
	_charge.size = Vector2(396, 14)
	_charge.show_percentage = false
	_charge.max_value = 1.0
	_charge.step = 0.0
	_charge.add_theme_stylebox_override("background", UI.style(Color("#26344f"), Color.TRANSPARENT, 5, 0))
	_charge.add_theme_stylebox_override("fill", UI.style(tint, Color.TRANSPARENT, 5, 0))
	_charge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bounce_card.add_child(_charge)
	UI.label(bounce_card, "Hold Space or left click, then release to bounce",
		Rect2(17, 60, 396, 26), 15, UI.MUTED)
	_notice = UI.label(_hud, "", Rect2(410, 25, 460, 45), 29, UI.GOLD, true)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.add_theme_color_override("font_shadow_color", UI.INK)
	_notice.add_theme_constant_override("shadow_offset_y", 2)
	_notice.hide()


func _update_coins(current: int, total: int) -> void:
	_coins.text = "%02d / %02d" % [current, total]


func _update_charge(amount: float) -> void:
	_charge.value = amount
	_power.text = "%d%%" % roundi(amount * 100.0)


func _show_notice(text: String) -> void:
	_notice.text = text
	_notice.show()
	_notice_until = _elapsed + 2.15


func _pause() -> void:
	if _loading_stage or not is_instance_valid(_level):
		return
	_screen = Screen.PAUSE
	var runner: ButtBouncePlayer = _level.get("player")
	runner.reset_charge_input()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var card := _modal("CAMPAIGN PAUSED", COURSE.TITLES[_stage].to_upper(), "WASD or arrows to move  •  Mouse to look  •  Scroll to zoom")
	var resume: Button = UI.button(card, "RESUME", Rect2(42, 209, 546, 57), _resume, true)
	UI.button(card, "RESTART COURSE", Rect2(42, 282, 264, 48), _load_stage)
	UI.button(card, "MAIN MENU", Rect2(324, 282, 264, 48), _show_home)
	resume.grab_focus()


func _resume() -> void:
	_screen = Screen.RUN
	_overlay.hide()
	_overlay.queue_free()
	_hud.show()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().paused = false


func _finish_stage(collected: int, total: int) -> void:
	if _screen != Screen.RUN and _screen != Screen.PAUSE:
		return
	_run_coins += collected
	_run_total += total
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _stage + 1 == COURSE.TITLES.size():
		_show_victory()
		return
	_screen = Screen.CLEAR
	var card := _modal("COURSE %02d COMPLETE" % (_stage + 1), COURSE.TITLES[_stage].to_upper(),
		"%d / %d coins collected   •   Next up: %s" % [collected, total, COURSE.TITLES[_stage + 1]])
	var next: Button = UI.button(card, "NEXT COURSE", Rect2(42, 219, 546, 60), _next_stage, true)
	UI.button(card, "MAIN MENU", Rect2(42, 293, 546, 44), _show_home)
	next.grab_focus()


func _next_stage() -> void:
	if _loading_stage:
		return
	_stage += 1
	_load_stage()


func _show_victory() -> void:
	_screen = Screen.VICTORY
	_replace_surface()
	_lobby_shade()
	UI.tint(_surface, Rect2(56, 51, 30, 4), UI.GOLD)
	UI.label(_surface, "ALL THREE COURSES COMPLETE", Rect2(99, 40, 556, 28), 17, UI.GOLD)
	UI.label(_surface, "SKYLINE", Rect2(51, 79, 653, 123), 120, UI.PAPER, true)
	UI.label(_surface, "CHAMPION!", Rect2(50, 182, 665, 129), 120, UI.GOLD, true)
	UI.label(_surface, "You cleared the city.", Rect2(57, 337, 600, 34), 23, UI.PAPER)

	var minutes := floori(_elapsed / 60.0)
	var seconds := int(_elapsed) % 60
	_result_stat(Rect2(57, 396, 219, 89), "COINS COLLECTED", "%d / %d" % [_run_coins, _run_total])
	_result_stat(Rect2(288, 396, 219, 89), "RUN TIME", "%02d:%02d" % [minutes, seconds])
	var replay: Button = UI.button(_surface, "PLAY AGAIN", Rect2(57, 521, 219, 60), _start_campaign, true)
	UI.button(_surface, "MAIN MENU", Rect2(288, 521, 219, 60), _show_home)
	replay.grab_focus()

	var card: Panel = UI.panel(_surface, Rect2(723, 97, 501, 494), UI.PANEL, UI.GOLD)
	UI.label(card, "WINNING BOUNCER", Rect2(22, 15, 430, 32), 26, UI.GOLD, true)
	_build_bouncer_preview(card, Vector2(18, 62))
	_refresh_preview()
	var nameplate: Label = UI.label(card, ROSTER.NAMES[_character].to_upper(), Rect2(19, 368, 463, 49),
		40, Color(ROSTER.COLORS[_character]), true)
	nameplate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var stages: Label = UI.label(card, "ROOFTOP RUSH  •  NEON JUNCTION  •  SKYLINE SUMMIT",
		Rect2(19, 439, 463, 23), 14, UI.MUTED)
	stages.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _result_stat(bounds: Rect2, title: String, value: String) -> void:
	var card: Panel = UI.panel(_surface, bounds)
	UI.label(card, title, Rect2(15, 10, 186, 22), 14, UI.MUTED)
	UI.label(card, value, Rect2(14, 30, 187, 47), 36, UI.PAPER, true)


func _modal(kicker: String, title: String, subtitle: String) -> Panel:
	_hud.hide()
	if is_instance_valid(_overlay):
		_overlay.hide()
		_overlay.queue_free()
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_surface.add_child(_overlay)
	UI.tint(_overlay, SCREEN, Color(0.025, 0.04, 0.082, 0.69))
	var card: Panel = UI.panel(_overlay, Rect2(325, 173, 630, 374), UI.PANEL, UI.LINE, 18)
	UI.tint(card, Rect2(42, 26, 42, 4), UI.GOLD)
	UI.label(card, kicker, Rect2(42, 43, 542, 25), 16, UI.GOLD)
	UI.label(card, title, Rect2(37, 68, 558, 84), 65, UI.PAPER, true)
	UI.label(card, subtitle, Rect2(42, 158, 545, 35), 18, UI.MUTED)
	return card


func _replace_surface() -> void:
	if is_instance_valid(_surface):
		_surface.hide()
		_surface.queue_free()
	_overlay = null
	_preview_model = null
	_surface = Control.new()
	_surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_surface)
	_surface.size = SCREEN.size


func _drop_world() -> void:
	if is_instance_valid(_level):
		_level.free()
		_level = null
	if is_instance_valid(_backdrop):
		_backdrop.free()
		_backdrop = null
