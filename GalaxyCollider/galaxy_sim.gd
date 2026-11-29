class_name GalaxySim
extends RefCounted
## Runs stars.glsl on Godot's main RenderingDevice. Star positions land in a
## float texture that the star shader reads directly, so nothing is copied
## back to the CPU.

const GROUP := 256
const MAX_CORES := 8
const CORE_FLOATS := 24

var tex_w := 1024
var count := 0
var texture := Texture2DRD.new()

var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _stars: RID
var _cores: RID
var _tex: RID
var _set: RID
var _ok := false


func setup(width: int) -> void:
	RenderingServer.call_on_render_thread(_gpu_setup.bind(width))


## steps: Array of [core bytes (PackedByteArray), params (PackedFloat32Array)]
func step(steps: Array) -> void:
	RenderingServer.call_on_render_thread(_gpu_step.bind(steps))


func cleanup() -> void:
	RenderingServer.call_on_render_thread(_gpu_free)


func _gpu_setup(width: int) -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		push_error("Galaxy Collider needs the Forward+ or Mobile renderer (compute shaders).")
		return
	if not _shader.is_valid():
		var file: RDShaderFile = load("res://stars.glsl")
		var spirv := file.get_spirv()
		if spirv.compile_error_compute != "":
			push_error("stars.glsl: " + spirv.compile_error_compute)
			return
		_shader = _rd.shader_create_from_spirv(spirv)
		_pipeline = _rd.compute_pipeline_create(_shader)
	_free_buffers()

	tex_w = width
	count = width * width
	_stars = _rd.storage_buffer_create(count * 32)
	var core_bytes := PackedByteArray()
	core_bytes.resize(MAX_CORES * CORE_FLOATS * 4)
	_cores = _rd.storage_buffer_create(core_bytes.size(), core_bytes)

	var fmt := RDTextureFormat.new()
	fmt.width = width
	fmt.height = width
	fmt.format = RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
	fmt.usage_bits = (RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
		| RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
		| RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT)
	_tex = _rd.texture_create(fmt, RDTextureView.new())

	var u_stars := RDUniform.new()
	u_stars.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	u_stars.binding = 0
	u_stars.add_id(_stars)
	var u_cores := RDUniform.new()
	u_cores.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	u_cores.binding = 1
	u_cores.add_id(_cores)
	var u_tex := RDUniform.new()
	u_tex.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	u_tex.binding = 2
	u_tex.add_id(_tex)
	var uniforms: Array[RDUniform] = [u_stars, u_cores, u_tex]
	_set = _rd.uniform_set_create(uniforms, _shader, 0)
	texture.texture_rd_rid = _tex
	_ok = true


func _gpu_step(steps: Array) -> void:
	if not _ok:
		return
	for s in steps:
		var core_bytes: PackedByteArray = s[0]
		var params: PackedFloat32Array = s[1]
		params[4] = float(count)
		params[7] = float(tex_w)
		_rd.buffer_update(_cores, 0, core_bytes.size(), core_bytes)
		var pc := params.to_byte_array()
		var list := _rd.compute_list_begin()
		_rd.compute_list_bind_compute_pipeline(list, _pipeline)
		_rd.compute_list_bind_uniform_set(list, _set, 0)
		_rd.compute_list_set_push_constant(list, pc, pc.size())
		_rd.compute_list_dispatch(list, ceili(count / float(GROUP)), 1, 1)
		_rd.compute_list_end()


func _free_buffers() -> void:
	_ok = false
	texture.texture_rd_rid = RID()
	for rid in [_stars, _cores, _tex]:
		if rid.is_valid():
			_rd.free_rid(rid)
	_stars = RID()
	_cores = RID()
	_tex = RID()
	_set = RID()


func _gpu_free() -> void:
	if _rd == null:
		return
	_free_buffers()
	if _shader.is_valid():
		_rd.free_rid(_shader)
		_shader = RID()
