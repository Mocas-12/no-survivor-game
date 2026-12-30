extends RefCounted
## Small cached, faceted energy bodies. Enemy rim matches the existing radius-8 hit area.
static var meshes: Dictionary = {}
static var materials: Dictionary = {}
const PLAYER := {"normal":Color("8deafa"),"fire":Color("fa9952"),"water":Color("4aa9ec"),"ice":Color("9ceaf4"),"lightning":Color("bb95ee"),"wind":Color("82dec1"),"homing":Color("efd38a")}
const ENEMY := {"mine":Color("f2a468"),"shooter":Color("f2a468"),"destructor":Color("fa646b"),"interceptor":Color("bf83ef"),"fortress":Color("6cdaa2"),"hunter":Color("eabe65"),"phantom":Color("95d9f3")}

static func material(kind: String,hostile: bool) -> StandardMaterial3D:
	var key := str(hostile)+kind
	if not materials.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		materials[key] = m
	return materials[key]

const STYLES := {"normal":0,"fire":1,"water":2,"ice":3,"lightning":4,"wind":5,"homing":6}
const SIZES := {"normal":Vector2(13,46),"fire":Vector2(24,52),"water":Vector2(20,48),"ice":Vector2(16,46),"lightning":Vector2(22,54),"wind":Vector2(34,30),"homing":Vector2(15,46)}

static func glow(style: int,size: Vector2,element: String,catalyst: String="",offset:=Vector3.ZERO) -> QuadMesh:
	var key := "glow|%d|%s|%s|%s|%s" % [style,size,element,catalyst,offset]
	if meshes.has(key): return meshes[key]
	var quad := QuadMesh.new()
	quad.size = size
	quad.center_offset = offset
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/tracer.gdshader")
	m.set_shader_parameter("tint",PLAYER.get(element,PLAYER.normal))
	m.set_shader_parameter("secondary",PLAYER.get(catalyst if catalyst!="" else element,PLAYER.normal))
	m.set_shader_parameter("style",style)
	m.set_shader_parameter("turbulence",preload("res://assets/vfx/turbulence.png"))
	quad.material = m
	meshes[key] = quad
	return quad

# Auxiliary, split and default rounds: one draw for pure energy, a second only where a body is visible.
static func ordnance(kind: String,catalyst: String="") -> Mesh:
	var size: Vector2 = SIZES.get(kind,SIZES.normal)
	var light := glow(STYLES.get(kind,0),size,kind,catalyst,Vector3(0,-size.y*.28,0))
	if kind=="homing": return preload("res://scripts/weapon_projectile.gd").compose("missile","normal","",glow(6,Vector2(13,40),"homing","",Vector3(0,-9,0)))
	if kind=="ice":
		var shard: ArrayMesh = preload("res://scripts/model_builder.gd").crystal(2.6,10.0)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(.62,.88,.98)
		m.metallic = .3
		m.roughness = .08
		m.emission_enabled = true
		m.emission = PLAYER.ice
		m.emission_energy_multiplier = .5
		shard.surface_set_material(0,m)
		shard.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,light.get_mesh_arrays())
		shard.surface_set_material(1,light.material)
		return shard
	return light

static func mesh(kind: String,hostile: bool) -> Mesh:
	var key := str(hostile)+kind
	if meshes.has(key): return meshes[key]
	if not hostile:
		meshes[key]=ordnance(kind)
		return meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var color: Color = ENEMY.get(kind,Color.WHITE) if hostile else PLAYER.get(kind,Color.WHITE)
	if hostile:
		# Enemy bodies use a clean directional silhouette, without a circular rim.
		match kind:
			"destructor":
				ring(st,7,4.8,color)
				poly(st,[0,4,4,0,0,-4,-4,0],Color("fff2cf"),2)
			"fortress":
				poly(st,[-4,-9,-4,10,-2,13,-2,-9],color,1)
				poly(st,[4,-9,4,10,2,13,2,-9],color,1)
				poly(st,[-2,-4,2,-4,2,4,-2,4],Color.WHITE,2)
			"hunter":
				poly(st,[0,14,6,-5,0,-2,-6,-5],color,1)
				poly(st,[0,9,2,-2,0,0,-2,-2],Color("fff4d8"),3)
			"phantom":
				poly(st,[0,12,6,1,3,-7,0,-10,-3,-7,-6,1],color,1)
				poly(st,[0,10,1,0,0,-6,-3,1],Color("e3f8ff"),3)
			_:
				poly(st,[0,13 if kind=="interceptor" else 9,4,0,0,-8,-4,0],color,1)
				poly(st,[0,7,1.7,0,0,-3,-1.7,0],Color("fff0e2"),3)
	else:
		match kind:
			"fire":
				poly(st,[0,14,3,5,6,8,5,-4,0,-8,-5,-4,-6,5,-2,2],color,1)
				poly(st,[0,8,2,2,2,-3,0,-5,-2,-3,-2,2],Color("fff0db"),3)
			"water":
				poly(st,[0,12,4,5,5,0,3,-6,0,-8,-3,-6,-5,0,-4,5],color,1)
				poly(st,[0,7,2,2,2,-3,0,-5,-2,-3,-2,2],Color("c6f3ff"),3)
			"ice":
				poly(st,[0,13,4,4,5,-2,0,-9,-5,-2,-4,4],color,1)
				poly(st,[0,12,0,-7,-3,2],Color("edfaff"),3)
			"homing":
				poly(st,[0,12,3,6,3,-4,6,-9,0,-6,-6,-9,-3,-4,-3,6],color,1)
				poly(st,[0,9,1,4,1,-3,-1,-3,-1,4],Color("fff5dd"),3)
			"lightning":
				poly(st,[2,13,-4,2,0,1,-3,-11,5,3,1,3],color,1)
				poly(st,[1,9,-1,2,1,1,0,-5,3,3,1,3],Color.WHITE,3)
			"wind":
				for i in 12:
					var a: float = -1.4+i*2.8/12
					var b: float = -1.4+(i+1)*2.8/12
					poly(st,[cos(a)*7,sin(a)*7,cos(b)*7,sin(b)*7,cos(b)*4,sin(b)*4,cos(a)*4,sin(a)*4],color,1)
			_:
				poly(st,[0,13,4,0,0,-8,-4,0],color,1)
				poly(st,[0,10,1.2,0,0,-5,-1.2,0],Color("f3ffff"),3)
	# Smooth bright central bodies retain the established outer silhouette/hit cues.
	if kind not in ["wind","lightning"]:
		lathe(st,color,hostile)
	st.generate_normals()
	meshes[key] = st.commit()
	return meshes[key]

static func lathe(st: SurfaceTool,color: Color,hostile: bool) -> void:
	var profiles: Array=[Vector2(-6,.06),Vector2(-3,1.65),Vector2(3,2.3),Vector2(9,.06)] if hostile else [Vector2(-7,.08),Vector2(-3,1.5),Vector2(4,2.2),Vector2(12,.05)]
	for i in profiles.size()-1:
		for j in 16:
			var a: float=TAU*j/16
			var b: float=TAU*(j+1)/16
			var p: Vector2=profiles[i]
			var q: Vector2=profiles[i+1]
			var vertices: Array[Vector3]=[Vector3(cos(a)*p.y,p.x,3.1+sin(a)*p.y*.55),Vector3(cos(b)*p.y,p.x,3.1+sin(b)*p.y*.55),Vector3(cos(b)*q.y,q.x,3.1+sin(b)*q.y*.55),Vector3(cos(a)*q.y,q.x,3.1+sin(a)*q.y*.55)]
			for index in [0,1,2,0,2,3]:
				st.set_color(color.lightened(.15+maxf(sin(a),0)*.45))
				st.add_vertex(vertices[index])

static func poly(st: SurfaceTool,xy: Array,color: Color,z: float) -> void:
	var center := Vector3.ZERO
	var points: Array[Vector3] = []
	for i in range(0,xy.size(),2):
		points.append(Vector3(xy[i],xy[i+1],z))
		center += points[-1]
	center /= points.size()
	center.z += 0.8
	for i in points.size():
		st.set_color(color.lightened(0.12))
		st.add_vertex(center)
		st.set_color(color)
		st.add_vertex(points[i])
		st.set_color(color.darkened(0.18))
		st.add_vertex(points[(i+1)%points.size()])

static func ring(st: SurfaceTool,r: float,inner: float,color: Color) -> void:
	for i in 24:
		var a: float = TAU*i/24
		var b: float = TAU*(i+1)/24
		poly(st,[cos(a)*r,sin(a)*r,cos(b)*r,sin(b)*r,cos(b)*inner,sin(b)*inner,cos(a)*inner,sin(a)*inner],color,0)
