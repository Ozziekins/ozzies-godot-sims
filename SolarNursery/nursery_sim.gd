class_name NurserySim
extends RefCounted
## Runs dust.glsl on Godot's main RenderingDevice. Grain positions land in a
## float texture for the dust shader; a small counter buffer comes back to the
## CPU so planets can grow by what they ate.

const GROUP := 256
const MAX_PLANETS := 16
const BINS := 128
const COUNTERS := 160

var tex_w := 1024
var count := 0
var texture := Texture2DRD.new()
var counters := PackedInt32Array()
var counters_serial := 0

var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _grains: RID
var _planets: RID
var _counters: RID
var _tex: RID
var _set: RID
var _ok := false
var _pending := false


func setup(width: int) -> void:
	RenderingServer.call_on_render_thread(_gpu_setup.bind(width))


## steps: Array of [planet bytes (PackedByteArray), params (PackedFloat32Array)]
func step(steps: Array) -> void:
	RenderingServer.call_on_render_thread(_gpu_step.bind(steps))


func request_counters() -> void:
	RenderingServer.call_on_render_thread(_gpu_read)


func cleanup() -> void:
	RenderingServer.call_on_render_thread(_gpu_free)


func _gpu_setup(width: int) -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		push_error("Solar System Nursery needs the Forward+ or Mobile renderer (compute shaders).")
		return
	if not _shader.is_valid():
		var file: RDShaderFile = load("res://dust.glsl")
		var spirv := file.get_spirv()
		if spirv.compile_error_compute != "":
			push_error("dust.glsl: " + spirv.compile_error_compute)
			return
		_shader = _rd.shader_create_from_spirv(spirv)
		_pipeline = _rd.compute_pipeline_create(_shader)
	_free_buffers()

	tex_w = width
	count = width * width
	_grains = _rd.storage_buffer_create(count * 32)
	var pb := PackedByteArray()
	pb.resize(MAX_PLANETS * 32)
	_planets = _rd.storage_buffer_create(pb.size(), pb)
	var cb := PackedByteArray()
	cb.resize(COUNTERS * 4)
	_counters = _rd.storage_buffer_create(cb.size(), cb)

	var fmt := RDTextureFormat.new()
	fmt.width = width
	fmt.height = width
	fmt.format = RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
	fmt.usage_bits = (RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
		| RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
		| RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT)
	_tex = _rd.texture_create(fmt, RDTextureView.new())

	var uniforms: Array[RDUniform] = []
	var kinds := [RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER,
		RenderingDevice.UNIFORM_TYPE_IMAGE, RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER]
	var rids := [_grains, _planets, _tex, _counters]
	for i in 4:
		var u := RDUniform.new()
		u.uniform_type = kinds[i]
		u.binding = i
		u.add_id(rids[i])
		uniforms.append(u)
	_set = _rd.uniform_set_create(uniforms, _shader, 0)
	texture.texture_rd_rid = _tex
	counters = PackedInt32Array()
	_pending = false
	_ok = true


func _gpu_step(steps: Array) -> void:
	if not _ok:
		return
	for s in steps:
		var planet_bytes: PackedByteArray = s[0]
		var params: PackedFloat32Array = s[1]
		params[4] = float(count)
		params[7] = float(tex_w)
		_rd.buffer_update(_planets, 0, planet_bytes.size(), planet_bytes)
		var pc := params.to_byte_array()
		var list := _rd.compute_list_begin()
		_rd.compute_list_bind_compute_pipeline(list, _pipeline)
		_rd.compute_list_bind_uniform_set(list, _set, 0)
		_rd.compute_list_set_push_constant(list, pc, pc.size())
		_rd.compute_list_dispatch(list, ceili(count / float(GROUP)), 1, 1)
		_rd.compute_list_end()


func _gpu_read() -> void:
	if not _ok or _pending:
		return
	_pending = true
	if _rd.buffer_get_data_async(_counters, _on_counters) != OK:
		_on_counters(_rd.buffer_get_data(_counters))


func _on_counters(data: PackedByteArray) -> void:
	_pending = false
	counters = data.to_int32_array()
	counters_serial += 1


func _free_buffers() -> void:
	_ok = false
	texture.texture_rd_rid = RID()
	for rid in [_grains, _planets, _counters, _tex]:
		if rid.is_valid():
			_rd.free_rid(rid)
	_grains = RID()
	_planets = RID()
	_counters = RID()
	_tex = RID()
	_set = RID()


func _gpu_free() -> void:
	if _rd == null:
		return
	_free_buffers()
	if _shader.is_valid():
		_rd.free_rid(_shader)
		_shader = RID()
