extends MeshInstance3D
## One additive energy field (see energy_field.gdshader). Drives its own clock.
var mat: ShaderMaterial
var clock:=randf()*20.0
func setup(mode: int,size: Vector2,tint: Color,depth:=0.0) -> MeshInstance3D:
	mesh=QuadMesh.new()
	mesh.size=size
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mat=ShaderMaterial.new()
	mat.shader=preload("res://scripts/energy_field.gdshader")
	mat.set_shader_parameter("turbulence",preload("res://assets/vfx/turbulence.png"))
	mat.set_shader_parameter("mode",mode)
	mat.set_shader_parameter("tint",tint)
	material_override=mat
	position.z=depth
	return self
func put(key: String,value) -> void: mat.set_shader_parameter(key,value)
func _process(dt: float) -> void:
	clock+=dt
	mat.set_shader_parameter("clock",clock)
