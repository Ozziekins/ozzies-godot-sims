extends Control
## Moonlit Fairy Ring — wires the GPU sim, the projection shader and the grimoire.

const SIM_SIZE := Vector2i(1280, 720)
const SAVE_PATH := "user://grimoire.cfg"

var sim := MyceliumSim.new()
var params := Spells.defaults()
var choices := {"palette": 0, "population": 2, "tool": 0}

var canvas: TextureRect
var mat: ShaderMaterial
var ui_layer: CanvasLayer
var grimoire: Grimoire
var popout: Window

var paused := false
var hidden_ui := false
var paint_kind := 0 # 0 = not painting
var moon_time := 0.0
var soil_seed := 0.0
var _step_acc := 0.0
var _wind_acc := 0.0
## Soil events (wind spores, moth spores, mushroom/frog nutrients), applied one
## at a time through the same "brush" the wand uses: {pos (sim px), kind, frames}
var _events: Array = []
var eco: Ecosystem
var _census_t := 0.0
var _census_seen := 0
var _chart_t := 0.0
var eco_usec := 0
var _dirty := false
var _save_timer := 0.0


## Dev/test mode, e.g.:
##   godot --path . -- --capture=/some/dir --every=300 --frames=3000 --set=exposure:0.05
## Uses defaults (ignores the saved grimoire), hides the UI, saves a PNG every
## N frames, prints fps, then quits.
var _capture_dir := ""
var _capture_every := 300
var _capture_frames := 0
var _frame_count := 0


func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.trim_prefix("--").split("=", true, 1)
		var val := kv[1] if kv.size() > 1 else ""
		match kv[0]:
			"capture": _capture_dir = val
			"every": _capture_every = int(val)
			"frames": _capture_frames = int(val)
			"set":
				for pair in val.split(","):
					var p := pair.split(":")
					if p.size() == 2:
						params[p[0]] = float(p[1])


func _ready() -> void:
	_parse_args()
	if _capture_dir == "":
		_load()
	else:
		hidden_ui = true
	soil_seed = randf() * 1000.0
	moon_time = params.moon_cycle * 0.3

	mat = ShaderMaterial.new()
	mat.shader = load("res://render/projection.gdshader")

	canvas = TextureRect.new()
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	canvas.stretch_mode = TextureRect.STRETCH_SCALE
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.texture = sim.texture
	canvas.material = mat
	add_child(canvas)

	eco = Ecosystem.new()
	eco.params = params
	eco.world_size = Vector2(ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height"))
	eco.soil_event.connect(_on_soil_event)
	add_child(eco)

	sim.setup(SIM_SIZE, Spells.POPULATIONS[choices.population])

	ui_layer = CanvasLayer.new()
	add_child(ui_layer)
	grimoire = Grimoire.new()
	grimoire.build(params, choices)
	grimoire.spell_changed.connect(_on_spell)
	grimoire.choice_changed.connect(_on_choice)
	grimoire.action_pressed.connect(_on_action)
	ui_layer.add_child(grimoire)
	_dock_grimoire()

	_apply_display()
	_apply_palette()


func _process(delta: float) -> void:
	if not paused:
		moon_time += delta
	var phase := fmod(moon_time / params.moon_cycle, 1.0)
	var fullness := 0.5 - 0.5 * cos(TAU * phase)
	var growth := lerpf(1.0, lerpf(0.55, 1.3, fullness), params.lunar_pull)
	var light := lerpf(1.0, lerpf(0.6, 1.0, fullness), params.lunar_pull)
	mat.set_shader_parameter("moon_light", light)

	if not paused:
		# fixed 60 sim-steps/s per Time Warp, whatever the display's refresh rate
		_step_acc += delta * 60.0 * params.time_warp
		var steps := mini(int(_step_acc), 24)
		_step_acc -= int(_step_acc)
		_update_wind(delta)
		if steps > 0:
			sim.step(_sim_params(growth), steps)
		if _events.size() > 0 and paint_kind == 0:
			_events[0].frames -= 1
			if _events[0].frames <= 0:
				_events.pop_front()

		_census_t -= delta
		if _census_t <= 0.0:
			_census_t = 0.5
			sim.request_census()
		if sim.census_serial != _census_seen:
			_census_seen = sim.census_serial
			eco.update_census(sim.census, sim.census_cols, sim.census_rows)
		eco.moon_light = light
		var t0 := Time.get_ticks_usec()
		eco.step(minf(delta, 0.1) * params.time_warp / 3.0)
		eco_usec = Time.get_ticks_usec() - t0

		_chart_t -= delta
		if _chart_t <= 0.0:
			_chart_t = 1.0
			grimoire.record_census(eco.mushrooms.size(), eco.moths.size(), eco.frogs.size())

	if grimoire.is_visible_in_tree():
		grimoire.set_moon(phase)
		grimoire.set_status("%d fps  ·  %dk tips%s" % [Engine.get_frames_per_second(),
			sim.agent_count / 1000, "  ·  paused" if paused else ""])

	if _capture_dir != "":
		_frame_count += 1
		if _frame_count % _capture_every == 0:
			var path := _capture_dir.path_join("cap_%05d.png" % _frame_count)
			get_viewport().get_texture().get_image().save_png(path)
			print("eco step %d us  draw %d us  frame %.1f ms  process %.1f ms" % [eco_usec, eco.draw_usec,
				1000.0 / maxf(Engine.get_frames_per_second(), 1), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0])
			print("frame %d  fps %d  drawn %d  mushrooms %d  moths %d  frogs %d  events %d" % [_frame_count,
				Engine.get_frames_per_second(), Engine.get_frames_drawn(),
				eco.mushrooms.size(), eco.moths.size(), eco.frogs.size(), _events.size()])
		if _capture_frames > 0 and _frame_count >= _capture_frames:
			get_tree().quit()
		return

	if _dirty:
		_save_timer -= delta
		if _save_timer <= 0.0:
			_save()


## Wind Spores: now and then a spore lands somewhere inside the visible area
## and a new ring can start, so the wall never stays dark for long.
func _update_wind(delta: float) -> void:
	if params.wind <= 0.0:
		return
	_wind_acc += delta * params.wind / 60.0
	if _wind_acc >= 1.0 or (_wind_acc > 0.0 and randf() < delta * params.wind / 60.0):
		_wind_acc = 0.0
		var uv := Vector2(0.5 + params.mask_x + randf_range(-0.35, 0.35) * params.mask_w,
			0.5 + params.mask_y + randf_range(-0.35, 0.35) * params.mask_h)
		_queue_event(uv * Vector2(SIM_SIZE), 3, 20)


func _on_soil_event(world_pos: Vector2, kind: int, frames: int) -> void:
	_queue_event(world_pos / eco.world_size * Vector2(SIM_SIZE), kind, frames)


func _queue_event(sim_pos: Vector2, kind: int, frames: int) -> void:
	if _events.size() < 8:
		_events.append({"pos": sim_pos, "kind": kind, "frames": frames})


func _sim_params(growth: float) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(MyceliumSim.PARAM_COUNT)
	var brush := get_local_mouse_position() / size * Vector2(SIM_SIZE)
	a[0] = SIM_SIZE.x
	a[1] = SIM_SIZE.y
	a[2] = deg_to_rad(params.sensor_angle)
	a[3] = params.sensor_dist
	a[4] = deg_to_rad(params.turn_speed)
	a[5] = params.move_speed
	a[6] = params.deposit
	a[7] = params.nutrient_pull
	a[8] = params.salt_fear
	a[9] = params.hunger
	a[10] = soil_seed
	a[11] = 0.0
	a[12] = sim.agent_count
	a[13] = params.wander
	a[14] = brush.x
	a[15] = brush.y
	a[16] = params.brush_radius
	a[17] = float(paint_kind)
	if paint_kind == 0 and _events.size() > 0:
		var ev: Dictionary = _events[0]
		a[14] = ev.pos.x
		a[15] = ev.pos.y
		a[16] = 30.0 if ev.kind == 3 else 22.0
		a[17] = float(ev.kind)
	a[18] = params.decay
	a[19] = params.diffuse
	a[20] = params.regrow
	a[21] = params.eat_rate
	a[22] = growth
	a[24] = params.explore
	return a


# --- input ---------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _capture_dir != "":
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			paint_kind = int(choices.tool) + 1 if event.pressed else 0
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			paint_kind = 4 if event.pressed else 0
	elif event is InputEventKey:
		_handle_key(event)


func _on_popout_input(event: InputEvent) -> void:
	if event is InputEventKey:
		_handle_key(event)


func _handle_key(event: InputEventKey) -> void:
	if _capture_dir != "":
		return
	if not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_H, KEY_ESCAPE:
			_toggle_hidden()
		KEY_F:
			var w := get_window()
			w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
		KEY_M:
			_next_screen()
		KEY_G:
			_toggle_popout()
		KEY_SPACE:
			paused = not paused
		KEY_R:
			_on_action("reset")
		KEY_P:
			_on_action("snapshot")
		KEY_1, KEY_2, KEY_3, KEY_4:
			var i: int = event.keycode - KEY_1
			_on_choice("tool", i)
			grimoire.set_tool(i)


# --- grimoire callbacks ----------------------------------------------------------

func _on_spell(key: String, value: float) -> void:
	params[key] = value
	_apply_display()
	_mark_dirty()


func _on_choice(key: String, index: int) -> void:
	choices[key] = index
	if key == "palette":
		_apply_palette()
	_mark_dirty()


func _on_action(action: String) -> void:
	match action:
		"reset":
			soil_seed = randf() * 1000.0
			sim.reset(Spells.POPULATIONS[choices.population])
			eco.clear()
			_events.clear()
		"summon_moths":
			eco.summon_moths(15)
		"summon_frog":
			eco.summon_frog()
		"clear_creatures":
			eco.clear()
		"pause":
			paused = not paused
		"popout":
			_toggle_popout()
		"hide":
			_toggle_hidden()
		"snapshot":
			_snapshot()
		"defaults":
			grimoire.set_values(Spells.defaults())


# --- display -------------------------------------------------------------------

func _apply_display() -> void:
	for key in ["exposure", "halo", "soil_shimmer", "feather", "roundness", "master"]:
		mat.set_shader_parameter(key, params[key])
	mat.set_shader_parameter("mask_size", Vector2(params.mask_w, params.mask_h))
	mat.set_shader_parameter("mask_shift", Vector2(params.mask_x, params.mask_y))
	if eco:
		eco.mask_size = Vector2(params.mask_w, params.mask_h)
		eco.mask_shift = Vector2(params.mask_x, params.mask_y)
		eco.feather = params.feather
		eco.roundness = params.roundness


func _apply_palette() -> void:
	var p: Dictionary = Spells.PALETTES[clampi(choices.palette, 0, Spells.PALETTES.size() - 1)]
	mat.set_shader_parameter("col_deep", p.deep)
	mat.set_shader_parameter("col_mid", p.mid)
	mat.set_shader_parameter("col_hot", p.hot)
	if eco:
		eco.col_deep = p.deep
		eco.col_mid = p.mid
		eco.col_hot = p.hot


func _toggle_hidden() -> void:
	hidden_ui = not hidden_ui
	if popout == null:
		grimoire.visible = not hidden_ui
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if hidden_ui else Input.MOUSE_MODE_VISIBLE


func _next_screen() -> void:
	var w := get_window()
	var count := DisplayServer.get_screen_count()
	w.mode = Window.MODE_WINDOWED
	w.current_screen = (w.current_screen + 1) % count
	w.mode = Window.MODE_FULLSCREEN


func _dock_grimoire() -> void:
	grimoire.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	grimoire.offset_left = -380
	grimoire.offset_right = -16
	grimoire.offset_top = 16
	grimoire.offset_bottom = -16
	grimoire.visible = not hidden_ui


func _toggle_popout() -> void:
	if popout == null:
		# Native window you can drag to the laptop screen while the wall stays clean.
		popout = Window.new()
		popout.title = "Grimoire"
		popout.size = Vector2i(400, 900)
		popout.close_requested.connect(_toggle_popout)
		popout.window_input.connect(_on_popout_input)
		var main_screen := get_window().current_screen
		for s in DisplayServer.get_screen_count():
			if s != main_screen:
				popout.current_screen = s
				break
		add_child(popout)
		grimoire.reparent(popout, false)
		grimoire.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		grimoire.visible = true
		popout.popup_centered()
	else:
		grimoire.reparent(ui_layer, false)
		_dock_grimoire()
		popout.queue_free()
		popout = null


func _snapshot() -> void:
	var dir := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES).path_join("Moonlit Fairy Ring")
	DirAccess.make_dir_recursive_absolute(dir)
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var path := dir.path_join("ring_%s.png" % stamp)
	get_viewport().get_texture().get_image().save_png(path)
	print("Snapshot saved: ", path)


# --- persistence ------------------------------------------------------------------

func _mark_dirty() -> void:
	_dirty = true
	_save_timer = 1.0


func _save() -> void:
	_dirty = false
	var cfg := ConfigFile.new()
	for key in params:
		cfg.set_value("spells", key, params[key])
	for key in choices:
		cfg.set_value("choices", key, choices[key])
	cfg.save(SAVE_PATH)


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	for key in params:
		params[key] = float(cfg.get_value("spells", key, params[key]))
	for key in choices:
		choices[key] = int(cfg.get_value("choices", key, choices[key]))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save()
	elif what == NOTIFICATION_PREDELETE:
		sim.cleanup()
