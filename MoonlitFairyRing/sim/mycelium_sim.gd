class_name MyceliumSim
extends RefCounted
## GPU mycelium + soil simulation. Runs two compute shaders on Godot's main
## RenderingDevice and exposes the field as a Texture2DRD you can draw.

const AGENT_GROUP := 256
const FIELD_GROUP := 16
const PARAM_COUNT := 28
const I_SEED := 10
const I_MODE := 11
const I_COUNT := 12
const I_FRAME := 23

var size := Vector2i(1280, 720)
var agent_count := 800000
var texture := Texture2DRD.new()

var _rd: RenderingDevice
var _agent_shader: RID
var _agent_pipeline: RID
var _soil_shader: RID
var _soil_pipeline: RID
var _agents: RID
var _field_a: RID
var _field_b: RID
var _agent_set: RID
var _soil_set: RID
var _copy_set: RID
var _ok := false
var _need_init := true
var _frame := 0

## Census: coarse grid of (trail density 0..1, soil, claimed, salt) per cell,
## read back to the CPU a couple of times per second for the creatures.
const CENSUS_CELL := 16
var census_cols := 80
var census_rows := 45
var census := PackedFloat32Array()
var census_serial := 0
var _census_shader: RID
var _census_pipeline: RID
var _census_buf: RID
var _census_set: RID
var _census_pending := false


func setup(sim_size: Vector2i, count: int) -> void:
	size = sim_size
	agent_count = count
	RenderingServer.call_on_render_thread(_gpu_setup)


func reset(count: int) -> void:
	RenderingServer.call_on_render_thread(_gpu_reset.bind(count))


func step(params: PackedFloat32Array, steps: int) -> void:
	RenderingServer.call_on_render_thread(_gpu_step.bind(params, steps))


func request_census() -> void:
	RenderingServer.call_on_render_thread(_gpu_census)


func cleanup() -> void:
	RenderingServer.call_on_render_thread(_gpu_cleanup)


# --- render thread -----------------------------------------------------------

func _gpu_setup() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		push_error("Moonlit Fairy Ring needs the Forward+ or Mobile renderer (compute shaders).")
		return
	_agent_shader = _load_shader("res://sim/agents.glsl")
	_soil_shader = _load_shader("res://sim/soil.glsl")
	if not _agent_shader.is_valid() or not _soil_shader.is_valid():
		return
	_agent_pipeline = _rd.compute_pipeline_create(_agent_shader)
	_soil_pipeline = _rd.compute_pipeline_create(_soil_shader)

	var fmt := RDTextureFormat.new()
	fmt.width = size.x
	fmt.height = size.y
	fmt.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	fmt.usage_bits = (RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
		| RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
		| RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT
		| RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT)
	_field_a = _rd.texture_create(fmt, RDTextureView.new())
	_field_b = _rd.texture_create(fmt, RDTextureView.new())

	_soil_set = _rd.uniform_set_create(_images(_field_a, _field_b), _soil_shader, 0)
	_copy_set = _rd.uniform_set_create(_images(_field_b, _field_a), _soil_shader, 0)
	_build_agents()

	census_cols = ceili(size.x / float(CENSUS_CELL))
	census_rows = ceili(size.y / float(CENSUS_CELL))
	_census_shader = _load_shader("res://sim/census.glsl")
	if _census_shader.is_valid():
		_census_pipeline = _rd.compute_pipeline_create(_census_shader)
		var zeros := PackedByteArray()
		zeros.resize(census_cols * census_rows * 16)
		_census_buf = _rd.storage_buffer_create(zeros.size(), zeros)
		var u_img := RDUniform.new()
		u_img.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		u_img.binding = 0
		u_img.add_id(_field_a)
		var u_buf := RDUniform.new()
		u_buf.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		u_buf.binding = 1
		u_buf.add_id(_census_buf)
		var uniforms: Array[RDUniform] = [u_img, u_buf]
		_census_set = _rd.uniform_set_create(uniforms, _census_shader, 0)

	texture.texture_rd_rid = _field_a
	_need_init = true
	_ok = true


func _gpu_reset(count: int) -> void:
	if not _ok:
		return
	if count != agent_count:
		agent_count = count
		_build_agents()
	_need_init = true


func _gpu_step(params: PackedFloat32Array, steps: int) -> void:
	if not _ok:
		return
	var list := _rd.compute_list_begin()
	for i in steps:
		var p := params.duplicate()
		p[I_COUNT] = float(agent_count)
		p[I_FRAME] = float(_frame % 1000000)
		_frame += 1
		if _need_init:
			p[I_MODE] = 1.0
			_need_init = false
		_dispatch(list, p)
	_rd.compute_list_end()


func _dispatch(list: int, p: PackedFloat32Array) -> void:
	var bytes := p.to_byte_array()

	_rd.compute_list_bind_compute_pipeline(list, _agent_pipeline)
	_rd.compute_list_bind_uniform_set(list, _agent_set, 0)
	_rd.compute_list_set_push_constant(list, bytes, bytes.size())
	_rd.compute_list_dispatch(list, ceili(agent_count / float(AGENT_GROUP)), 1, 1)
	_rd.compute_list_add_barrier(list)

	var gx := ceili(size.x / float(FIELD_GROUP))
	var gy := ceili(size.y / float(FIELD_GROUP))
	_rd.compute_list_bind_compute_pipeline(list, _soil_pipeline)
	_rd.compute_list_bind_uniform_set(list, _soil_set, 0)
	_rd.compute_list_set_push_constant(list, bytes, bytes.size())
	_rd.compute_list_dispatch(list, gx, gy, 1)
	_rd.compute_list_add_barrier(list)

	var copy := p.duplicate()
	copy[I_MODE] = 2.0
	var copy_bytes := copy.to_byte_array()
	_rd.compute_list_bind_uniform_set(list, _copy_set, 0)
	_rd.compute_list_set_push_constant(list, copy_bytes, copy_bytes.size())
	_rd.compute_list_dispatch(list, gx, gy, 1)
	_rd.compute_list_add_barrier(list)


func _gpu_census() -> void:
	if not _ok or _census_pending or not _census_set.is_valid():
		return
	var pc := PackedFloat32Array([size.x, size.y, CENSUS_CELL, census_cols, census_rows, 0, 0, 0]).to_byte_array()
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _census_pipeline)
	_rd.compute_list_bind_uniform_set(list, _census_set, 0)
	_rd.compute_list_set_push_constant(list, pc, pc.size())
	_rd.compute_list_dispatch(list, ceili(census_cols / 8.0), ceili(census_rows / 8.0), 1)
	_rd.compute_list_end()
	_census_pending = true
	if _rd.buffer_get_data_async(_census_buf, _on_census) != OK:
		_on_census(_rd.buffer_get_data(_census_buf))


func _on_census(data: PackedByteArray) -> void:
	_census_pending = false
	census = data.to_float32_array()
	census_serial += 1


func _build_agents() -> void:
	if _agents.is_valid():
		_rd.free_rid(_agents) # also frees the dependent uniform set
	var bytes := PackedByteArray()
	bytes.resize(agent_count * 16)
	_agents = _rd.storage_buffer_create(bytes.size(), bytes)

	var u_agents := RDUniform.new()
	u_agents.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	u_agents.binding = 0
	u_agents.add_id(_agents)
	var u_field := RDUniform.new()
	u_field.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	u_field.binding = 1
	u_field.add_id(_field_a)
	var uniforms: Array[RDUniform] = [u_agents, u_field]
	_agent_set = _rd.uniform_set_create(uniforms, _agent_shader, 0)


func _images(read_from: RID, write_to: RID) -> Array[RDUniform]:
	var u_src := RDUniform.new()
	u_src.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	u_src.binding = 0
	u_src.add_id(read_from)
	var u_dst := RDUniform.new()
	u_dst.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	u_dst.binding = 1
	u_dst.add_id(write_to)
	var uniforms: Array[RDUniform] = [u_src, u_dst]
	return uniforms


func _load_shader(path: String) -> RID:
	var file: RDShaderFile = load(path)
	var spirv := file.get_spirv()
	if spirv.compile_error_compute != "":
		push_error("%s: %s" % [path, spirv.compile_error_compute])
		return RID()
	return _rd.shader_create_from_spirv(spirv)


func _gpu_cleanup() -> void:
	if not _ok:
		return
	_ok = false
	texture.texture_rd_rid = RID()
	for rid in [_census_buf, _census_pipeline, _census_shader, _agents, _field_a, _field_b,
			_agent_pipeline, _soil_pipeline, _agent_shader, _soil_shader]:
		if rid.is_valid():
			_rd.free_rid(rid)
