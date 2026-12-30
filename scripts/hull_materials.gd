extends RefCounted
## Baked PBR hull coatings. One texture set serves every part, phase and copy of a hull.
const DIR:="res://assets/ships/v3/"
static var cache: Dictionary={}
static var scenes: Dictionary={}
const PLUME:=preload("res://scripts/engine_plume.gdshader")

static func coating(key: String) -> StandardMaterial3D:
	if cache.has(key): return cache[key]
	var mat:=StandardMaterial3D.new()
	mat.resource_name="MAT_Hull"
	mat.albedo_texture=load(DIR+key+"_albedo.png")
	var orm: Texture2D=load(DIR+key+"_orm.png")
	mat.ao_enabled=true
	mat.ao_texture=orm
	mat.ao_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.ao_light_affect=.55
	mat.roughness=1.0
	mat.roughness_texture=orm
	mat.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	mat.metallic=1.0
	mat.metallic_texture=orm
	mat.metallic_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	mat.normal_enabled=true
	mat.normal_texture=load(DIR+key+"_normal.png")
	mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	cache[key]=mat
	return mat

## Loads a hull once and binds its coating to the shared meshes. `key` may carry a phase suffix.
static func instantiate(key: String) -> Node3D:
	if not scenes.has(key):
		var packed: PackedScene=load(DIR+key+".glb")
		var probe: Node3D=packed.instantiate()
		var skin:=coating(key.split("-p")[0])
		var energy:=Color("5fe0ff")
		for piece in probe.find_children("*","MeshInstance3D",true,false):
			for i in piece.mesh.get_surface_count():
				var found: Material=piece.mesh.surface_get_material(i)
				if found and found.resource_name=="MAT_Energy": energy=found.emission
		for piece in probe.find_children("*","MeshInstance3D",true,false):
			for i in piece.mesh.get_surface_count():
				var source: Material=piece.mesh.surface_get_material(i)
				if source and source.resource_name=="MAT_Energy":
					source.metallic=0.0
					source.roughness=.4
					source.emission_enabled=true
				elif source and source.resource_name=="MAT_Plume":
					var fire:=ShaderMaterial.new()
					fire.resource_name="MAT_Plume"
					fire.shader=PLUME
					fire.set_shader_parameter("tint",energy)
					piece.mesh.surface_set_material(i,fire)
				else: piece.mesh.surface_set_material(i,skin)
		probe.free()
		scenes[key]=packed
	return scenes[key].instantiate()

static var baked: Dictionary={}
## Single-mesh props (mines): one transform baked in so gameplay code can keep scaling the node.
static func prop_mesh(key: String,diameter: float) -> ArrayMesh:
	var id:=key+str(diameter)
	if baked.has(id): return baked[id]
	var node:=instantiate(key)
	var result:=ArrayMesh.new()
	for piece in node.find_children("*","MeshInstance3D",true,false):
		var box: AABB=piece.mesh.get_aabb()
		var pose:=Transform3D(Basis(Vector3.RIGHT,PI/2).scaled(Vector3.ONE*(diameter/maxf(box.size.x,box.size.z))),Vector3.ZERO)
		for i in piece.mesh.get_surface_count():
			var st:=SurfaceTool.new()
			st.append_from(piece.mesh,i,pose)
			st.commit(result)
			result.surface_set_material(result.get_surface_count()-1,piece.mesh.surface_get_material(i))
	node.free()
	baked[id]=result
	return result
