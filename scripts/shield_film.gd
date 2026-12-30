extends MeshInstance3D
## One shield (see shield_film.gdshader): keeps its clock, unfolds and folds, remembers strikes.
enum {BOW,SHELL}
var mat: ShaderMaterial
var clock:=randf()*30.0
var open:=0.0
var up:=true                 # folds away when false
var facing:=1.0
var extent:=Vector2.ONE
var hits: Array=[]           # Vector3(x, y, age)

func setup(shape: int,size: Vector2,tint: Color,flank: Color,depth:=7.0,face:=1.0) -> MeshInstance3D:
	extent=size
	facing=face
	var half:=maxf(size.x,size.y)*(1.45 if shape==BOW else 1.35)
	mesh=QuadMesh.new()
	mesh.size=Vector2.ONE*half*2
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mat=ShaderMaterial.new()
	mat.shader=preload("res://scripts/shield_film.gdshader")
	for entry in [["turbulence",preload("res://assets/vfx/turbulence.png")],["shape",shape],["extent",size],["half_size",half],["tint",tint],["flank",flank],["facing",face],["open",0.0]]:
		mat.set_shader_parameter(entry[0],entry[1])
	material_override=mat
	position.z=depth
	return self

## Marks a strike at a world position; the mark is pulled onto the skin.
func strike(at: Vector3) -> void:
	var local:=Vector2(at.x-global_position.x,(at.y-global_position.y)*facing)
	var q:=(local/extent).length()
	if q>.01: local/=maxf(q,.72)
	hits.push_front(Vector3(local.x,local.y,0))
	if hits.size()>3: hits.resize(3)

func quality(low: bool) -> void:
	mat.set_shader_parameter("strength",.6 if low else 1.0)
	mat.set_shader_parameter("detail",0.0 if low else 1.0)

func advance(dt: float) -> void:
	clock+=dt
	open=move_toward(open,1.0 if up else 0.0,dt*(4.5 if up else 6.0))
	visible=open>.01
	mat.set_shader_parameter("clock",clock)
	mat.set_shader_parameter("open",open)
	for i in hits.size(): hits[i].z+=dt
	hits=hits.filter(func(h): return h.z<.75)
	for i in 3:
		var mark:=Vector4(0,0,9,0)
		if i<hits.size():
			mark=Vector4(hits[i].x,hits[i].y,hits[i].z,0)
		mat.set_shader_parameter(["hit_a","hit_b","hit_c"][i],mark)

func _process(dt: float) -> void:
	advance(dt)
