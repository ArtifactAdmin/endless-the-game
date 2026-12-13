extends Node3D
## Game flow, atmosphere and the dread system.

static var next_seed := 0
static var skip_title := false

const LINES := [
	"The stair has fallen behind you. There is only onward.",
	"Scratched into the stone: I COUNTED NINE HUNDRED DOORS. THEN I STOPPED COUNTING.",
	"The air here tastes of old smoke and older water.",
	"Somewhere far below, something heavy is dragged across stone.",
	"Names are carved into the wall, hundreds of them. The newest is still pale.",
	"A chalk arrow, pointing back the way you came. Someone crossed it out.",
	"The mortar is damp and warm, like the inside of a mouth.",
	"You have the feeling you have stood in this room before.",
	"Scratched in the stone: KEEP THE FLAME. IT CANNOT ABIDE THE FLAME.",
	"The drip of water. Then, very faintly, the drip stops to listen.",
	"Someone burned their furniture here to stay in the light.",
	"The walls lean in, just slightly, when you are not looking.",
	"Here the builders stopped building and started digging.",
	"An old prayer, half rubbed away: ...AND LET THE DARK BE ONLY DARK...",
	"Your lantern's light does not reach the ceiling. You are glad of it.",
	"Footprints in the dust. Your size. Your stride. Going the other way.",
	"Carved deep: THERE IS NO BOTTOM. THERE IS ONLY FURTHER.",
	"The chains here were not made for animals.",
	"The cold here is not the cold of stone.",
	"A shrine to nothing. The offerings are teeth.",
	"Scratched in the stone: IF YOU SEE ITS EYES, DO NOT LET YOUR LIGHT GO OUT.",
	"The silence here has weight, like deep water.",
	"These halls were old when the ones above them were young.",
	"A child's handprint, in soot, at the height of your shoulder.",
]

var world: DungeonWorld
var player: Player
var env: Environment
var cam_attr: CameraAttributesPractical
var post_mat: ShaderMaterial
var post_rect: ColorRect

var state := "title"
var dread := 0.0
var depth_factor := 0.0
var shade: Shade = null
var shade_timer := 35.0
## Encounter director: roughly one monster meeting every ~20 s of exploring.
var monsters: Array = []
var calm_timer := 20.0       # quiet time left before the next prowler is sent
var _flow_t := 0.0
var _play_time := 0.0
var lich: Lich = null
var lich_key := ""
var lich_center := Vector3.ZERO
var cleared_lairs := {}
var boss_box: Control
var boss_fill: ColorRect
var boss_player: AudioStreamPlayer
var boss_vol := -60.0
var spell_lbl: Label
var health_fill: ColorRect
var death_title: Label
var heartbeat_timer := 0.0
var drip_timer := 3.0
var rumble_timer := 60.0
var whisper_timer := 12.0
var chain_timer := 25.0
var visited := {}
var rooms_found := 0
var max_dist := 0.0
var spawn := Vector3.ZERO
var used_lines := []
var fade := 1.0
var fade_target := 0.0
var flash := 0.0
var title_blur := 1.0
var dead_t := 0.0
var _hint_t := 0.0
var _time := 0.0

var font: SystemFont
var hud: Control
var title_box: VBoxContainer
var inscription: Label
var _inscription_t := 99.0
var status_lbl: Label
var hint_lbl: Label
var oil_fill: ColorRect
var oil_box: Control
var death_box: VBoxContainer
var death_stats: Label
var pause_lbl: Label
var wind_player: AudioStreamPlayer
var drone_player: AudioStreamPlayer

var _args := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if next_seed == 0:
		randomize()
		next_seed = randi_range(1, 999999)
	if _args.has("seed"):
		next_seed = int(_args.seed)

	_setup_environment()
	world = DungeonWorld.new()
	world.world_seed = next_seed
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	spawn = world.spawn_point()
	var _t0 := Time.get_ticks_msec()
	world.update_streaming(spawn, true)
	print("[world] %d chunks in %d ms" % [world.chunks.size(), Time.get_ticks_msec() - _t0])

	player = Player.new()
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(player)
	player.global_position = spawn
	player.set_yaw(0.0)
	player.stepped.connect(_on_step)
	player.hurt.connect(func(_a): flash = maxf(flash, 0.7))
	player.killed.connect(func(): _on_caught("monster"))
	calm_timer = randf_range(16.0, 22.0)
	if _args.has("goblin") or _args.has("critters"):
		calm_timer = 1.0
	player.camera.attributes = cam_attr

	_setup_ui()
	drone_player = Sfx.loop_player("drone", -9.0)
	boss_player = Sfx.loop_player("boss_drone", -60.0)
	wind_player = Sfx.loop_player("wind", -20.0)

	if skip_title or _args.has("shot") or _args.has("autowalk") or _args.has("explore"):
		_begin(false)
		fade = 1.0
	_apply_debug_args()


func _apply_debug_args() -> void:
	if _args.has("pos"):
		var p: PackedStringArray = _args.pos.split(",")
		var target := Vector3(float(p[0]), 0.05, float(p[1]))
		world.update_streaming(target, true)
		player.global_position = target
	if _args.has("yaw"):
		player.set_yaw(deg_to_rad(float(_args.yaw)))
	if _args.has("pitch"):
		player._pitch = deg_to_rad(float(_args.pitch))
	if _args.has("oil"):
		player.oil = float(_args.oil)
	if _args.has("bright"):
		env.ambient_light_energy = 1.5
		env.volumetric_fog_enabled = false
		env.fog_enabled = false
		cam_attr.auto_exposure_enabled = false
	if _args.has("nopost"):
		post_rect.visible = false
	if _args.has("tolair"):
		var c := ChunkLayout.forced_lair(world.world_seed)
		var ctr := world.lair_center(c)
		var target := ctr + Vector3(1.5, 0.05, float(_args.get("lairdist", "6.0")))
		world.update_streaming(target, true)
		player.global_position = target
		player.set_yaw(0.0)
	if _args.has("hasspell"):
		player.has_spell = true
		spell_lbl.visible = true
	if _args.has("testlich"):
		_test_lich()
	if _args.has("monster"):
		var m := _make_monster(_args.monster)
		m.global_position = player.global_position - player.global_basis.z * float(_args.get("dist", "3"))
		m.rotation.y = player.rotation.y + float(_args.get("turn", "0.5"))
		if _args.has("freeze"):
			m.set_physics_process(false)
			m.ready.connect(func(): m._animate(0.016))
	if _args.has("swing"):
		get_tree().create_timer(float(_args.get("delay", "4")) - 0.2).timeout.connect(player.attack)
	if _args.has("shot") and not _args.has("testlich"):
		var delay := float(_args.get("delay", "4"))
		get_tree().create_timer(delay).timeout.connect(_take_shot)
	if _args.has("autowalk"):
		_autowalk()
	if _args.has("runfor"):
		get_tree().create_timer(float(_args.runfor)).timeout.connect(func():
			print("[enc] end t=%.1f" % _play_time)
			get_tree().quit())
	if _args.has("stdmat"):
		var sm := StandardMaterial3D.new()
		for ch in world.chunks.values():
			for n in ch.get_children():
				if n is MultiMeshInstance3D:
					n.material_override = sm
	if _args.has("dump"):
		var ch: Node3D = world.chunks[Vector2i.ZERO]
		print("player ", player.global_position, " cam ", player.camera.global_position)
		for n in ch.get_children():
			if n is MultiMeshInstance3D:
				print(n.multimesh.mesh.get_aabb().size, " n=", n.multimesh.instance_count, " aabb=", n.multimesh.get_aabb(), " vis=", n.is_visible_in_tree(), " first=", n.multimesh.get_instance_transform(0).origin)
		get_tree().quit()


func _take_shot() -> void:
	if _args.has("facelich") and lich != null:
		var d := lich.global_position - player.global_position
		player.set_yaw(atan2(-d.x, -d.z))
		player._pitch = deg_to_rad(float(_args.get("pitch", "8")))
		await get_tree().process_frame
		await get_tree().process_frame
	if _args.has("forcedread"):
		dread = float(_args.forcedread)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(_args.shot)
	print("saved ", _args.shot)
	get_tree().quit()


func _autowalk() -> void:
	# streaming soak test: march across many chunks and report build cost
	var t0 := Time.get_ticks_msec()
	var p := spawn
	for k in 60:
		p += Vector3(13.0, 0, 7.0)
		var t := Time.get_ticks_usec()
		world.update_streaming(p, true)
		if k % 10 == 0:
			print("step %d chunks=%d build=%.1fms" % [k, world.chunks.size(), (Time.get_ticks_usec() - t) / 1000.0])
		await get_tree().process_frame
	var bad := 0
	# verify chunk seams agree: every portal cell must be open on both sides
	for c: Vector2i in world.layouts:
		var L: ChunkLayout = world.layouts[c]
		var E := world.layout(c + Vector2i(1, 0))
		if L.portals.e != E.portals.w:
			bad += 1
		var S := world.layout(c + Vector2i(0, 1))
		if L.portals.s != S.portals.n:
			bad += 1
	print("seam mismatches: ", bad, "  total ", Time.get_ticks_msec() - t0, "ms")
	get_tree().quit()


# ---------------------------------------------------------------- environment

func _setup_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.42, 0.68)
	env.ambient_light_energy = 0.07
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 0.95
	env.tonemap_white = 6.0

	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 2.6
	env.ssao_power = 1.8
	env.ssao_detail = 0.6
	env.ssao_light_affect = 0.15
	env.ssil_enabled = true
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.9
	env.ssr_enabled = true
	env.ssr_max_steps = 56
	env.ssr_fade_in = 0.1
	env.ssr_fade_out = 2.5
	env.ssr_depth_tolerance = 0.25

	env.glow_enabled = true
	env.glow_normalized = false
	env.glow_intensity = 0.7
	env.glow_strength = 1.1
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 0.9
	env.glow_hdr_scale = 2.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	for i in 7:
		env.set_glow_level(i, [0.0, 1.0, 1.0, 0.8, 0.6, 0.4, 0.0][i])

	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.008, 0.01, 0.014)
	env.fog_density = 0.035
	env.fog_sky_affect = 0.0
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.035
	env.volumetric_fog_albedo = Color(0.62, 0.66, 0.72)
	env.volumetric_fog_emission = Color(0.008, 0.012, 0.024)
	env.volumetric_fog_emission_energy = 1.0
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 48.0
	env.volumetric_fog_detail_spread = 1.6
	env.volumetric_fog_gi_inject = 0.0
	env.volumetric_fog_ambient_inject = 0.0
	env.volumetric_fog_temporal_reprojection_enabled = true
	env.volumetric_fog_temporal_reprojection_amount = 0.92

	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 0.92

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	cam_attr = CameraAttributesPractical.new()
	cam_attr.auto_exposure_enabled = true
	cam_attr.auto_exposure_scale = 0.22
	cam_attr.auto_exposure_speed = 0.35
	cam_attr.auto_exposure_min_sensitivity = 140.0
	cam_attr.auto_exposure_max_sensitivity = 260.0
	cam_attr.dof_blur_far_enabled = true
	cam_attr.dof_blur_far_distance = 22.0
	cam_attr.dof_blur_far_transition = 18.0
	cam_attr.dof_blur_amount = 0.06


# ---------------------------------------------------------------- UI

func _label(text: String, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("shadow_outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _setup_ui() -> void:
	font = SystemFont.new()
	font.font_names = PackedStringArray(["EB Garamond", "Cormorant Garamond", "Cormorant", "Garamond", "Libre Baskerville", "Liberation Serif", "DejaVu Serif", "Noto Serif", "serif"])
	font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY

	var post_layer := CanvasLayer.new()
	post_layer.layer = 1
	add_child(post_layer)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post_mat = ShaderMaterial.new()
	post_mat.shader = preload("res://shaders/post_process.gdshader")
	rect.material = post_mat
	post_rect = rect
	post_layer.add_child(rect)

	var hud_layer := CanvasLayer.new()
	hud_layer.layer = 2
	add_child(hud_layer)
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(hud)

	var bone := Color(0.86, 0.8, 0.7)
	title_box = VBoxContainer.new()
	title_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_box.add_theme_constant_override("separation", 14)
	hud.add_child(title_box)
	var t := _label("THE HOLLOW BELOW", 78, Color(0.92, 0.84, 0.72))
	t.add_theme_constant_override("shadow_outline_size", 18)
	title_box.add_child(t)
	title_box.add_child(_label("an endless descent", 26, Color(0.7, 0.62, 0.55)))
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 50)
	title_box.add_child(spacer)
	title_box.add_child(_label("click to descend", 24, bone))
	title_box.add_child(_label("WASD walk  ·  Shift run  ·  Ctrl crouch  ·  F lantern  ·  Esc pause", 17, Color(0.6, 0.56, 0.5)))
	title_box.add_child(_label("Keep your flame alive. Oil can be found, and torches will refill your lantern.", 17, Color(0.6, 0.56, 0.5)))

	inscription = _label("", 25, bone)
	inscription.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	inscription.anchor_left = 0.15
	inscription.anchor_right = 0.85
	inscription.anchor_top = 0.68
	inscription.anchor_bottom = 0.8
	inscription.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inscription.modulate.a = 0.0
	hud.add_child(inscription)

	status_lbl = _label("", 17, Color(0.7, 0.64, 0.56, 0.75), HORIZONTAL_ALIGNMENT_LEFT)
	status_lbl.position = Vector2(34, 26)
	hud.add_child(status_lbl)

	hint_lbl = _label("", 19, Color(0.85, 0.72, 0.5))
	hint_lbl.anchor_left = 0.2
	hint_lbl.anchor_right = 0.8
	hint_lbl.anchor_top = 0.86
	hint_lbl.anchor_bottom = 0.9
	hint_lbl.modulate.a = 0.0
	hud.add_child(hint_lbl)

	oil_box = Control.new()
	oil_box.anchor_top = 1.0
	oil_box.anchor_bottom = 1.0
	oil_box.position = Vector2(34, -48)
	oil_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(oil_box)
	var oil_lbl := _label("lamp oil", 15, Color(0.7, 0.6, 0.48, 0.8), HORIZONTAL_ALIGNMENT_LEFT)
	oil_lbl.position = Vector2(0, -28)
	oil_box.add_child(oil_lbl)
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.06, 0.05, 0.7)
	bg.size = Vector2(180, 4)
	oil_box.add_child(bg)
	var hbg := ColorRect.new()
	hbg.color = Color(0.08, 0.05, 0.05, 0.7)
	hbg.size = Vector2(180, 3)
	hbg.position = Vector2(0, -40)
	oil_box.add_child(hbg)
	health_fill = ColorRect.new()
	health_fill.color = Color(0.62, 0.1, 0.08, 0.9)
	health_fill.size = Vector2(180, 3)
	health_fill.position = Vector2(0, -40)
	oil_box.add_child(health_fill)
	oil_fill = ColorRect.new()
	oil_fill.color = Color(1.0, 0.6, 0.22, 0.9)
	oil_fill.size = Vector2(180, 4)
	oil_box.add_child(oil_fill)

	boss_box = Control.new()
	boss_box.anchor_left = 0.3
	boss_box.anchor_right = 0.7
	boss_box.anchor_top = 0.04
	boss_box.anchor_bottom = 0.1
	boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_box.visible = false
	hud.add_child(boss_box)
	var bname := _label("VAEL-MOR, THE HOLLOW KING", 22, Color(0.7, 0.95, 0.75))
	bname.set_anchors_preset(Control.PRESET_TOP_WIDE)
	boss_box.add_child(bname)
	var bbg := ColorRect.new()
	bbg.color = Color(0.03, 0.06, 0.04, 0.75)
	bbg.anchor_right = 1.0
	bbg.offset_top = 34
	bbg.offset_bottom = 39
	bbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_box.add_child(bbg)
	boss_fill = ColorRect.new()
	boss_fill.color = Color(0.35, 1.0, 0.55, 0.9)
	boss_fill.anchor_right = 1.0
	boss_fill.offset_top = 34
	boss_fill.offset_bottom = 39
	boss_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_box.add_child(boss_fill)

	spell_lbl = _label("Soulfire  [right click]", 15, Color(0.55, 0.75, 1.0, 0.85), HORIZONTAL_ALIGNMENT_LEFT)
	spell_lbl.position = Vector2(0, -70)
	spell_lbl.visible = false
	oil_box.add_child(spell_lbl)

	death_box = VBoxContainer.new()
	death_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	death_box.alignment = BoxContainer.ALIGNMENT_CENTER
	death_box.add_theme_constant_override("separation", 18)
	death_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	death_box.visible = false
	hud.add_child(death_box)
	death_title = _label("THE DARK HAS TAKEN YOU", 54, Color(0.75, 0.2, 0.15))
	death_box.add_child(death_title)
	death_stats = _label("", 22, bone)
	death_box.add_child(death_stats)
	death_box.add_child(_label("click to wake somewhere else", 20, Color(0.6, 0.56, 0.5)))

	pause_lbl = _label("— the dark waits —\n\nclick to return", 30, bone)
	pause_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pause_lbl.visible = false
	hud.add_child(pause_lbl)


# ---------------------------------------------------------------- flow

func _begin(with_line := true) -> void:
	state = "play"
	title_box.visible = false
	player.enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if with_line:
		get_tree().create_timer(2.0).timeout.connect(func(): _show_line(LINES[0]))
	used_lines.append(0)


func _unhandled_input(event: InputEvent) -> void:
	var click: bool = event is InputEventMouseButton and event.pressed
	match state:
		"title":
			if click:
				_begin()
		"play":
			if event.is_action_pressed("ui_cancel"):
				state = "paused"
				get_tree().paused = true
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				pause_lbl.visible = true
			elif click and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		"paused":
			if click or event.is_action_pressed("ui_cancel"):
				state = "play"
				get_tree().paused = false
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				pause_lbl.visible = false
		"dead":
			if click and dead_t > 3.0:
				next_seed = randi_range(1, 999999)
				skip_title = true
				get_tree().reload_current_scene()


func _show_line(text: String) -> void:
	inscription.text = text
	_inscription_t = 0.0


func _hint(text: String) -> void:
	hint_lbl.text = text
	_hint_t = 2.5


func _on_step(strength: float) -> void:
	var pitch := randf_range(0.85, 1.1) * lerpf(1.0, 0.85, dread)
	Sfx.play_2d("step", lerpf(-22.0, -9.0, strength), pitch)


func _on_caught(reason := "shade") -> void:
	if state == "dead":
		return
	if reason == "monster" and player.last_attacker != "":
		death_title.text = player.last_attacker
	state = "dead"
	dead_t = 0.0
	player.enabled = false
	flash = 1.0
	player.shake = 1.0
	Sfx.play_2d("stinger", 2.0, 0.7, "Master")
	Sfx.play_2d("whisper", 0.0, 0.6, "Master")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	death_stats.text = "You wandered %d metres from the fallen stair\nand passed through %d chambers." % [int(max_dist), rooms_found]


# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	_time += delta
	if state != "paused":
		world.update_streaming(player.global_position)

	match state:
		"title":
			player.set_yaw(sin(_time * 0.1) * 0.35)
			player._pitch = sin(_time * 0.07) * 0.06 + 0.12
			title_blur = lerpf(title_blur, 0.6, 1.0 - exp(-2.0 * delta))
		"play":
			title_blur = lerpf(title_blur, 0.0, 1.0 - exp(-3.0 * delta))
			_play_tick(delta)
		"paused":
			title_blur = lerpf(title_blur, 0.8, 1.0 - exp(-8.0 * delta))
		"dead":
			dead_t += delta
			dread = minf(dread + delta, 1.0)
			if dead_t > 1.2:
				fade_target = 0.92
			death_box.visible = dead_t > 2.0
			death_box.modulate.a = clampf((dead_t - 2.0) / 1.5, 0.0, 1.0)
			if shade:
				shade.global_position = shade.global_position.lerp(player.camera.global_position + Vector3.DOWN * 1.9, delta * 2.0)

	fade = move_toward(fade, fade_target, delta * 0.6)
	flash = move_toward(flash, 0.0, delta * 1.5)
	depth_factor = lerpf(depth_factor, world.decay_at(player.global_position), 1.0 - exp(-0.5 * delta))
	RenderingServer.global_shader_parameter_set("dread", dread)
	RenderingServer.global_shader_parameter_set("depth_factor", depth_factor)
	post_mat.set_shader_parameter("fade", fade)
	post_mat.set_shader_parameter("flash", flash)
	post_mat.set_shader_parameter("title_blur", title_blur)
	env.volumetric_fog_density = lerpf(0.03, 0.055, depth_factor) + dread * 0.015
	env.volumetric_fog_albedo = Color(0.62, 0.66, 0.72).lerp(Color(0.5, 0.52, 0.56), depth_factor)
	if drone_player:
		drone_player.volume_db = lerpf(-11.0, -4.0, dread)
		drone_player.pitch_scale = lerpf(1.0, 0.9, dread)
	if wind_player:
		wind_player.volume_db = lerpf(-22.0, -14.0, depth_factor)

	_inscription_t += delta
	var a := 0.0
	if _inscription_t < 1.5:
		a = _inscription_t / 1.5
	elif _inscription_t < 6.5:
		a = 1.0
	elif _inscription_t < 8.5:
		a = 1.0 - (_inscription_t - 6.5) / 2.0
	inscription.modulate.a = a
	_hint_t -= delta
	hint_lbl.modulate.a = clampf(_hint_t, 0.0, 1.0)


func _play_tick(delta: float) -> void:
	_play_time += delta
	if _args.has("explore"):
		_explore_bot(delta)
	var p := player.global_position

	# torches: refill and safety
	var torch_light := 0.0
	var near_flame := false
	for t: Node3D in get_tree().get_nodes_in_group("torch"):
		var tp := t.global_position
		var hd := Vector2(tp.x - p.x, tp.z - p.z).length()
		torch_light = maxf(torch_light, clampf(1.0 - hd / 9.0, 0.0, 1.0))
		if hd < (t as Torch).safe_radius:
			near_flame = true
	if near_flame and player.oil < Player.MAX_OIL - 0.5:
		player.add_oil(9.0 * delta)
		if _hint_t < 0.5:
			_hint("You warm the lantern at the flame. Its oil swells.")
	if not player.lantern_on and player.oil > 1.0 and _hint_t < 0.0 and player.enabled:
		_hint("[F] to light the lantern")

	for f: Node3D in get_tree().get_nodes_in_group("pickup"):
		if f.global_position.distance_to(p) < 1.4:
			player.add_oil((f as OilFlask).amount)
			world.collected[(f as OilFlask).pid] = true
			f.queue_free()
			Sfx.play_2d("pickup", -6.0)
			_hint("A flask of lamp oil.")

	for g: Node3D in get_tree().get_nodes_in_group("grimoire"):
		if g.global_position.distance_to(p) < 1.6:
			g.queue_free()
			player.has_spell = true
			spell_lbl.visible = true
			Sfx.play_2d("grimoire", -2.0, 1.0, "Master")
			flash = 0.0
			_show_line("The Hollow King's grimoire. Its pages burn cold in your hands.\nRight click to cast Soulfire. It feeds on your lantern oil.")

	# dread follows how much light surrounds you
	var lantern_k := clampf(player._light_energy / 2.0, 0.0, 1.0)
	var exposure := maxf(lantern_k, torch_light * 1.3)
	var target := clampf(1.0 - exposure * 1.35, 0.0, 1.0) * 0.82 + depth_factor * 0.18
	if shade and shade.state == Shade.State.HUNTING:
		target = 1.0
	elif shade and shade.state == Shade.State.WATCHING:
		target = maxf(target, 0.45)
	dread = move_toward(dread, target, delta * (0.07 if target > dread else 0.22))
	player.dread = dread

	_update_shade(delta, p, near_flame)
	_update_lich(delta, p)
	if lich == null:
		_update_monsters(delta, p)

	# rooms and inscriptions
	var dist := Vector2(p.x - spawn.x, p.z - spawn.z).length()
	max_dist = maxf(max_dist, dist)
	var rk := world.room_key_at(p)
	if rk != "" and not visited.has(rk):
		visited[rk] = true
		rooms_found += 1
		if rooms_found > 1 and randf() < 0.4:
			_show_line(_pick_line())

	# ambience
	drip_timer -= delta
	if drip_timer <= 0.0:
		drip_timer = randf_range(1.5, 6.0)
		var srcs := get_tree().get_nodes_in_group("drip_source").filter(func(n): return n.global_position.distance_to(p) < 20.0)
		var pos := p + Vector3(randf_range(-12, 12), 3.0, randf_range(-12, 12))
		if srcs.size() > 0 and randf() < 0.7:
			pos = srcs[randi() % srcs.size()].global_position
		Sfx.play_at("drip", pos, randf_range(-10.0, -3.0), randf_range(0.8, 1.25))
	rumble_timer -= delta
	if rumble_timer <= 0.0:
		rumble_timer = randf_range(50.0, 110.0)
		Sfx.play_2d("rumble", -4.0, randf_range(0.8, 1.0), "Master")
		player.shake = 0.55
	chain_timer -= delta
	if chain_timer <= 0.0:
		chain_timer = randf_range(20.0, 50.0)
		Sfx.play_at("chain", p + Vector3(randf_range(-10, 10), 3.0, randf_range(-10, 10)), -10.0, randf_range(0.7, 1.1))
	if dread > 0.5:
		whisper_timer -= delta * dread
		if whisper_timer <= 0.0:
			whisper_timer = randf_range(6.0, 14.0)
			var ang := randf() * TAU
			Sfx.play_at("whisper", p + Vector3(cos(ang) * 4.0, 1.7, sin(ang) * 4.0), lerpf(-14.0, -4.0, dread), randf_range(0.75, 1.05))
	if dread > 0.42:
		heartbeat_timer -= delta
		if heartbeat_timer <= 0.0:
			heartbeat_timer = lerpf(1.25, 0.48, dread)
			Sfx.play_2d("heartbeat", lerpf(-18.0, -2.0, (dread - 0.42) / 0.58), 1.0, "Master")

	# HUD
	oil_fill.size.x = 180.0 * player.oil / Player.MAX_OIL
	health_fill.size.x = 180.0 * player.health / Player.MAX_HEALTH
	oil_fill.color = Color(1.0, 0.6, 0.22, 0.9).lerp(Color(0.8, 0.15, 0.08, 0.9), clampf(1.0 - player.oil / 25.0, 0.0, 1.0))
	status_lbl.text = "%d m from the fallen stair\n%d chambers" % [int(dist), rooms_found]


func _pick_line() -> String:
	if used_lines.size() >= LINES.size():
		used_lines = [0]
	var k := randi_range(1, LINES.size() - 1)
	while used_lines.has(k):
		k = randi_range(1, LINES.size() - 1)
	used_lines.append(k)
	return LINES[k]


func _near_torch(pos: Vector3, r: float) -> bool:
	for t: Node3D in get_tree().get_nodes_in_group("torch"):
		var tp := t.global_position
		if Vector2(tp.x - pos.x, tp.z - pos.z).length() < r:
			return true
	return false


func _update_shade(delta: float, p: Vector3, player_safe: bool) -> void:
	if shade == null:
		shade_timer -= delta * (0.4 + dread * 1.2)
		if shade_timer <= 0.0:
			shade_timer = randf_range(30.0, 70.0) * lerpf(1.0, 0.55, depth_factor)
			var spot = world.find_open_spot(p, 13.0, 22.0)
			if spot != null and not _near_torch(spot, 7.0):
				shade = Shade.new()
				shade.process_mode = Node.PROCESS_MODE_PAUSABLE
				add_child(shade)
				shade.global_position = spot
				shade.caught.connect(func(): _on_caught("shade"))
				Sfx.play_at("whisper", spot + Vector3.UP * 1.8, -6.0, 0.8)
		return
	var sp := shade.global_position
	var d := Vector2(sp.x - p.x, sp.z - p.z).length()
	var lr := player.light_radius()
	var in_light := (lr > 0.0 and d < lr * 0.7) or _near_torch(sp, 5.0)
	var lantern_dark := lr <= 0.0 and not player_safe
	shade.update(delta, p, in_light, lantern_dark)
	if shade.state == Shade.State.GONE or d > 45.0:
		if state != "dead":
			shade.queue_free()
			shade = null


## Goblins are rare: roughly one every three minutes of exploring.
func _make_monster(kind: String) -> Goblin:
	var m: Goblin
	match kind:
		"mushroom":
			m = MushroomMonster.new()
		"snail":
			m = SnailMonster.new()
		_:
			m = Goblin.new()
	m.player = player
	m.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(m)
	return m


## The encounter director. Instead of scattering monsters at random, it waits
## out a short quiet spell, then sends one prowler (or a pair of mushrooms)
## from just out of sight a few corridors ahead, walking the real corridors
## toward you. With the time it takes to close in, you run into something
## about every twenty seconds. It never stacks a new prowler on one that is
## still approaching, and it holds back while you are fighting.
const SPAWN_STEPS_MIN := 3       # path distance in cells (4 m each)
const SPAWN_STEPS_MAX := 4
const MAX_MONSTERS := 4

func _update_monsters(delta: float, p: Vector3) -> void:
	monsters = monsters.filter(func(m): return is_instance_valid(m) and m.state != Goblin.State.DEAD)
	var engaged := false
	var approaching := 0
	for m: Goblin in monsters:
		var d := m.global_position.distance_to(p)
		var fighting := m.state != Goblin.State.WANDER
		if fighting:
			engaged = true
		if fighting or d < 4.0:
			if not m.has_meta("counted"):
				# a meeting: the clock to the next one starts now
				m.set_meta("counted", true)
				calm_timer = randf_range(11.0, 15.0)
			if _args.has("enclog") and not m.has_meta("logged"):
				m.set_meta("logged", true)
				print("[enc] t=%.1f MET %s after %.1fs" % [_play_time, m.voice, _play_time - float(m.get_meta("born", 0.0))])
		elif not m.met:
			if _play_time - float(m.get_meta("born", 0.0)) > 25.0:
				# lost its way: let the dark take it back once unseen,
				# otherwise it becomes just another wanderer
				m.met = true
				m.prowl.clear()
				if not _in_view(m.global_position):
					m.queue_free()
			else:
				approaching += 1
		# forgotten stragglers behind you are quietly culled
		# (ones that already found and lost you go sooner, so they do not
		# clog the cap and hold back fresh encounters)
		if m.state == Goblin.State.WANDER and d > (24.0 if m.met else 40.0) and not _in_view(m.global_position):
			m.queue_free()

	# re-aim the prowlers along the corridors toward where you are now
	_flow_t -= delta
	var flow := {}
	if _flow_t <= 0.0 and approaching > 0:
		_flow_t = 2.5
		flow = world.flow_from(p, SPAWN_STEPS_MAX + 4)
		for m: Goblin in monsters:
			if m.state == Goblin.State.WANDER and not m.met:
				m.prowl = _path_to_player(flow, world.cell_of(m.global_position))

	if approaching == 0 and calm_timer > 100.0:
		# the last prowler never found you (wandered off, or was culled)
		calm_timer = randf_range(3.0, 6.0)
	# the clock keeps running through a fight, so a long brawl does not
	# leave a long empty stretch afterwards
	calm_timer -= delta
	if calm_timer < -20.0:
		engaged = false     # never let one stubborn monster stall the dungeon
	if engaged or calm_timer > 0.0 or approaching > 0 or monsters.size() >= MAX_MONSTERS:
		return
	if flow.is_empty():
		flow = world.flow_from(p, SPAWN_STEPS_MAX + 4)
	var cell = _pick_spawn_cell(flow, p)
	if cell == null:
		calm_timer = 1.5
		return
	calm_timer = 999.0          # wait for this one to reach you
	var roll := randf()
	var kind := "goblin" if roll < 0.3 else ("mushroom" if roll < 0.7 else "snail")
	var count := 2 if kind == "mushroom" and randf() < 0.35 else 1
	var at := world.cell_center(cell)
	var path := _path_to_player(flow, cell)
	for i in count:
		var m := _make_monster(kind)
		m.global_position = at + Vector3(randf_range(-0.8, 0.8), 0.1, randf_range(-0.8, 0.8)) * float(i)
		m.rotation.y = randf() * TAU
		m.prowl = path.duplicate()
		if kind == "snail":
			m.prowl_speed = 2.2     # the great snail is slow; let it press harder
		monsters.append(m)
		m.set_meta("born", _play_time)
		if _args.has("enclog"):
			print("[enc] t=%.1f spawn %s steps=%d dist=%.1f" % [_play_time, kind, (flow.dist as Dictionary)[cell], at.distance_to(p)])


func _path_to_player(flow: Dictionary, from: Vector2i) -> PackedVector3Array:
	var out := PackedVector3Array()
	var parent: Dictionary = flow.parent
	var g := from
	var guard := 0
	while parent.has(g) and guard < 40:
		g = parent[g]
		out.append(world.cell_center(g))
		guard += 1
	return out


## A walkable cell a few corridors away, hidden from the camera, preferably
## ahead of where you are heading so you walk into it rather than away.
func _pick_spawn_cell(flow: Dictionary, p: Vector3) -> Variant:
	var dir := Vector3(player.velocity.x, 0, player.velocity.z)
	if dir.length() < 0.5:
		dir = -player.camera.global_basis.z
		dir.y = 0.0
	dir = dir.normalized()
	var best = null
	var best_score := -INF
	var dist: Dictionary = flow.dist
	for g: Vector2i in dist:
		var steps: int = dist[g]
		if steps < SPAWN_STEPS_MIN or steps > SPAWN_STEPS_MAX:
			continue
		var c := world.cell_center(g)
		if c.distance_to(p) < 9.0 or _in_view(c):
			continue
		var info := world.room_info(c)
		if not info.is_empty() and info.kind == "lich":
			continue
		var score := dir.dot((c - p).normalized()) + randf() * 0.9
		if score > best_score:
			best_score = score
			best = g
	return best


## True if a point (at chest height) is in the camera's view and unobstructed.
func _in_view(at: Vector3) -> bool:
	var target := at + Vector3.UP * 1.0
	if not player.camera.is_position_in_frustum(target):
		return false
	var q := PhysicsRayQueryParameters3D.create(player.camera.global_position, target)
	q.exclude = [player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## The Hollow King wakes when you step into his lair, and only rests once slain.
func _update_lich(delta: float, p: Vector3) -> void:
	var fighting := lich != null and is_instance_valid(lich) and lich.is_active()
	boss_vol = move_toward(boss_vol, -6.0 if fighting else -60.0, delta * (25.0 if fighting else 8.0))
	boss_player.volume_db = boss_vol
	boss_box.visible = fighting
	if lich != null and not is_instance_valid(lich):
		lich = null
	if lich == null:
		var info := world.room_info(p)
		if not info.is_empty() and info.kind == "lich" and not cleared_lairs.has(info.key):
			_wake_lich(info)
		return
	if lich.is_active() and p.distance_to(lich_center) > 36.0:
		# fled the lair: he sinks back into his circle to wait
		lich.queue_free()
		lich = null
		_set_runes(lich_center, 1.4)


func _wake_lich(info: Dictionary) -> void:
	if _args.has("enclog"):
		print("[enc] t=%.1f lich woke" % _play_time)
	lich_key = info.key
	lich_center = info.center
	lich = Lich.new()
	lich.player = player
	lich.lair_center = lich_center
	lich.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(lich)
	lich.global_position = lich_center
	lich.health_changed.connect(func(f): boss_fill.anchor_right = f)
	lich.died.connect(_on_lich_died)
	boss_fill.anchor_right = 1.0
	_set_runes(lich_center, 2.2)
	if _args.has("passive"):
		lich._cast_cd = 999.0
		lich._nova_cd = 999.0
		lich._blink_cd = 999.0
	player.shake = 0.8
	_show_line("A crown glints in the dark. Something that was once a man rises to meet you.")


func _on_lich_died() -> void:
	cleared_lairs[lich_key] = true
	_set_runes(lich_center, 0.25)
	var where := lich.global_position
	_show_line("The Hollow King falls apart. But such things never stay dead for long.")
	await get_tree().create_timer(1.8).timeout
	if not player.has_spell:
		var book := Grimoire.new()
		add_child(book)
		book.global_position = Vector3(where.x, 0.0, where.z)
		Sfx.play_at("grimoire", book.global_position + Vector3.UP, -6.0, 1.0)
	else:
		for i in 2:
			var f := OilFlask.new()
			f.setup("lich_%s_%d" % [lich_key, i])
			add_child(f)
			f.global_position = where + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))


func _set_runes(center: Vector3, intensity: float) -> void:
	for r: Node3D in get_tree().get_nodes_in_group("rune_circle"):
		if r.global_position.distance_to(center) < 3.0:
			(r as MeshInstance3D).material_override.set_shader_parameter("intensity", intensity)


func _test_lich() -> void:
	# scripted run-through: kill the lich, take the book, cast Soulfire
	await get_tree().create_timer(4.0).timeout
	var guard := 0
	while lich != null and is_instance_valid(lich) and lich.hp > 0 and guard < 200:
		guard += 1
		lich.take_hit(Vector3.FORWARD)
		await get_tree().create_timer(0.35).timeout
	print("[test] lich dead=", lich == null or lich.hp <= 0, " cleared=", cleared_lairs.size())
	await get_tree().create_timer(2.6).timeout
	var books := get_tree().get_nodes_in_group("grimoire")
	print("[test] grimoires=", books.size())
	if books.size() > 0:
		player.global_position = (books[0] as Node3D).global_position + Vector3(0, 0.05, 0.5)
	await get_tree().create_timer(0.5).timeout
	print("[test] has_spell=", player.has_spell, " oil=", player.oil)
	player.global_position = lich_center + Vector3(-2.0, 0.05, 5.5)
	player.set_yaw(-0.25)
	player._pitch = deg_to_rad(4.0)
	await get_tree().create_timer(0.6).timeout
	player.cast_spell()
	print("[test] oil after cast=", player.oil)
	await get_tree().create_timer(0.22).timeout
	if _args.has("shot"):
		_take_shot()


# ------------------------------------------------------------- explorer bot
# --explore: walks the corridors like a curious player (prefers unvisited
# cells), turns to face where it goes, cuts down whatever reaches it and
# cannot die. Used with --enclog to measure how often encounters happen.
var _bot_target := Vector3.INF
var _bot_seen := {}
var _bot_fight := 0.0
var _bot_stall := 0.0
var _bot_last := Vector3.ZERO

func _explore_bot(delta: float) -> void:
	player.health = player.MAX_HEALTH
	player.oil = player.MAX_OIL
	var p := player.global_position
	for m in monsters:
		if is_instance_valid(m) and m.state != Goblin.State.DEAD and m.global_position.distance_to(p) < 3.0:
			_bot_fight += delta
			var d: Vector3 = m.global_position - p
			player.set_yaw(atan2(-d.x, -d.z))
			if _bot_fight > 0.6:
				_bot_fight = 0.0
				m.take_hit(d)
			return
	if _args.has("botlog") and int(_play_time * 120.0) % 600 == 0:
		print("[bot] t=%.1f pos=%s target=%s stall=%.2f" % [_play_time, p, _bot_target, _bot_stall])
	var g := world.cell_of(p)
	_bot_seen[g] = int(_bot_seen.get(g, 0)) + 1
	# stalled = not closing on the target (pinned against a railing jitters,
	# so "has not moved" is not enough)
	var to_t := Vector2(_bot_target.x - p.x, _bot_target.z - p.z).length() if _bot_target != Vector3.INF else 0.0
	if _bot_target != Vector3.INF and (to_t > _bot_last.x - 0.02 or p.y > 0.6):
		_bot_stall += delta
	else:
		_bot_stall = 0.0
		_bot_last.x = to_t
	if _bot_target == Vector3.INF:
		_bot_last.x = INF
	if _bot_stall > 1.0:
		# blocked by a pillar or crate: hop back to the cell centre and re-pick
		_bot_stall = 0.0
		var f := world.flow_from(p, 3)
		var cells: Array = (f.dist as Dictionary).keys().filter(func(c): return int(f.dist[c]) >= 2)
		if cells.is_empty():
			cells = (f.dist as Dictionary).keys()
		player.global_position = world.cell_center(cells.pick_random()) + Vector3(randf_range(-0.5, 0.5), 0.05, randf_range(-0.5, 0.5))
		_bot_target = Vector3.INF
		_bot_last.x = INF
		return
	if _bot_target == Vector3.INF or Vector2(_bot_target.x - p.x, _bot_target.z - p.z).length() < 0.3:
		var opts := []
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = g + o
			var f := world.flow_from(world.cell_center(g), 1)
			if (f.dist as Dictionary).has(n):
				opts.append(n)
		if opts.is_empty():
			return
		opts.shuffle()
		opts.sort_custom(func(a, b): return int(_bot_seen.get(a, 0)) < int(_bot_seen.get(b, 0)))
		_bot_target = world.cell_center(opts[0]) + Vector3(0, p.y, 0)
		_bot_last.x = INF
	var step := _bot_target - p
	step.y = 0.0
	var mv := step.normalized() * minf(player.WALK * delta, step.length())
	player.global_position += mv
	player.velocity = step.normalized() * player.WALK
	player.set_yaw(lerp_angle(player.rotation.y, atan2(-step.x, -step.z), 0.15))
	world.update_streaming(player.global_position)
