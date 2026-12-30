extends Object
## 模型工厂：原创舰体由 visual_fleet 构建；旧 Quaternius CC0 文件与装载工具保留。
## 坐标约定：屏幕上方为世界 +Y。主角机头朝 +Y（向上迎敌），
## 敌机机头朝 -Y（俯冲向下），Boss 机头朝 -Y（面向玩家），原始 OBJ 机头统一朝 +Z

const FLEET := preload("res://scripts/visual_fleet.gd")

const ACCENTS := [Color(0.35, 0.88, 1.0), Color(0.55, 1.0, 0.82), Color(0.43, 1.0, 0.71), Color(1.0, 0.75, 0.31), Color(1.0, 0.47, 0.47), Color(0.51, 0.55, 1.0), Color(1.0, 0.86, 0.43), Color(0.96, 0.96, 1.0)]

# 主角 20 形态：10 艘飞船，形态 1-10 蓝、11-20 绿，逐艘更换机型
const PLAYER_SHIPS := ["Bob", "Spitfire", "Challenger", "Pancake", "Striker", "Dispatcher", "Executioner", "Insurgent", "Imperial", "Omen"]
# 敌机 6 种：[飞船, 涂装, 归一化长度, 辨识光色]
const ENEMY_SHIPS := {
	"normal": ["Spitfire", "Red", 64.0, Color(1, 0.35, 0.4)],
	"fast": ["Striker", "Orange", 68.0, Color(1, 0.62, 0.25)],
	"swift": ["Bob", "Purple", 56.0, Color(0.72, 1, 0.35)],
	"shooter": ["Dispatcher", "Blue", 60.0, Color(0.55, 0.75, 1)],
	"shield": ["Challenger", "Red", 58.0, Color(0.9, 0.92, 1.0)],
	"tank": ["Imperial", "Purple", 82.0, Color(0.72, 0.4, 1)],
}
# Boss 6 种：毁灭者/拦截者/要塞/猎手/幻影 + 6=OMEGA 灭世母舰（终局）
const BOSS_SHIPS := {
	1: ["Executioner", "Red", 210.0, Color(1, 0.35, 0.4)],
	2: ["Omen", "Purple", 200.0, Color(0.7, 0.45, 1)],
	3: ["Zenith", "Green", 230.0, Color(0.4, 1, 0.85)],
	4: ["Imperial", "Orange", 200.0, Color(1, 0.8, 0.35)],
	5: ["Insurgent", "Blue", 190.0, Color(0.55, 0.75, 1)],
	6: ["Pancake", "Blue", 270.0, Color(0.85, 0.95, 1)],
}

# ---------- 主角：20 形态 ----------

static func build_player_form(n: int) -> Node3D:
	if preload("res://scripts/blender_fleet.gd").enabled:
		return preload("res://scripts/blender_fleet.gd").player(n)
	return FLEET.ship("player", n, 115.0 + n * 1.8, false, Color(0.28, 0.87, 1.0))

# ---------- 敌机（6 种，机头朝玩家俯冲） ----------

static func build_enemy(kind: String) -> Node3D:
	var cfg: Array = ENEMY_SHIPS[kind]
	if preload("res://scripts/blender_hostiles.gd").enabled:
		return preload("res://scripts/blender_hostiles.gd").build("enemy",ENEMY_SHIPS.keys().find(kind),cfg[2])
	return FLEET.ship("enemy", ENEMY_SHIPS.keys().find(kind), cfg[2], true, cfg[3])

# ---------- BOSS（5 种，机头朝下方面对玩家） ----------

static func build_boss(id: int) -> Node3D:
	var cfg: Array = BOSS_SHIPS[id]
	if preload("res://scripts/blender_hostiles.gd").enabled:
		return preload("res://scripts/blender_hostiles.gd").build("boss",id,cfg[2])
	return FLEET.ship("boss", id, cfg[2], true, cfg[3])

# ---------- 通用飞船装配：涂装 + 归一化 + 朝向 ----------

static var _cache := {}

# 预热全部模型与涂装（开局调用，避免变形瞬间同步加载掉帧）
static func warm_up() -> void:
	# Cache original meshes once; all actors share the immutable surface buffers.
	# New hull tiers are requested on demand rather than preloading every family.
	build_player_form(0).free()
	for kind in ENEMY_SHIPS:
		build_enemy(kind).free()
	for id in BOSS_SHIPS:
		build_boss(id).free()

static func _load_cached(path: String) -> Resource:
	if not _cache.has(path):
		var res = load(path)
		# 飞船 OBJ 按面法线导入显得棱角粗糙：运行时焊接顶点重算平滑法线
		if path.ends_with(".obj") and res is Mesh:
			res = _smooth_normals(res)
		_cache[path] = res
	return _cache[path]

# 平滑法线：把同一位置的重复顶点法线取平均，平面硬边 → 圆润过渡
static func _smooth_normals(mesh: Mesh) -> Mesh:
	var am := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		if verts.size() == 0 or normals.size() != verts.size():
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			am.surface_set_material(s, mesh.surface_get_material(s))
			continue
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if indices.is_empty():
			indices = PackedInt32Array(range(verts.size()))
		# 按位置累积法线
		var acc := {}
		for i in indices.size():
			var vi := indices[i]
			acc[verts[vi]] = acc.get(verts[vi], Vector3.ZERO) + normals[vi]
		# 写回平滑法线
		var new_normals := PackedVector3Array()
		new_normals.resize(verts.size())
		for i in verts.size():
			var n: Vector3 = acc.get(verts[i], normals[i])
			new_normals[i] = n.normalized() if n.length() > 0.001 else normals[i].normalized()
		arrays[Mesh.ARRAY_NORMAL] = new_normals
		arrays[Mesh.ARRAY_TANGENT] = null   # 不用法线贴图，丢弃旧切线避免与平滑法线打架
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		am.surface_set_material(s, mesh.surface_get_material(s))
	return am

# 涂装材质共享缓存：同舰同色同强度只建一份，变形换装零材质分配
static func _load_mat(ship: String, color: String, glow: Color, energy: float) -> StandardMaterial3D:
	var key := "mat:%s:%s:%s:%.2f" % [ship, color, glow.to_html(), energy]
	if not _cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = _load_cached("res://assets/ships/%s/Textures/%s_%s.png" % [ship, ship, color])
		m.metallic = 0.35
		m.roughness = 0.45
		m.emission_enabled = true
		m.emission = glow
		m.emission_energy_multiplier = energy
		_cache[key] = m
	return _cache[key]

static func _ship_model(ship: String, color: String, length: float, nose_down: bool, glow: Color, glow_energy: float, breathing := false) -> Node3D:
	var outer := Node3D.new()
	var inner := Node3D.new()
	outer.add_child(inner)
	var mesh: Mesh = _load_cached("res://assets/ships/%s/%s.obj" % [ship, ship])
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = -mesh.get_aabb().get_center()
	inner.add_child(mi)
	var m := _load_mat(ship, color, glow, glow_energy)
	mi.material_override = m
	if breathing:
		outer.set_meta("glow_mat", m)
	# 归一化：最长边缩放到目标长度，模型中心对齐节点原点
	var aabb := mesh.get_aabb()
	var longest: float = maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
	inner.scale = Vector3.ONE * (length / longest)
	# 朝向：原始机头 +Z。俯冲机头翻向 -Y；主角抬头 +Y 并自转 180° 让机背朝镜头
	outer.rotation_degrees = Vector3(90, 0, 0)
	if not nose_down:
		inner.rotation_degrees = Vector3(0, 180, 0)
	return outer


# ---------- 物件 ----------

static func glow_mat(color: Color, energy := 2.2) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m

# 经验水晶三档：蓝（小）/ 绿（中）/ 紫（大），按敌机血量掉落
const GEM_TIERS := {
	1: {"size": Vector3(11, 11, 7), "color": Color(0.45, 0.80, 1.0)},
	2: {"size": Vector3(15, 15, 10), "color": Color(0.4, 1.0, 0.5)},
	3: {"size": Vector3(20, 20, 13), "color": Color(0.8, 0.45, 1.0)},
}

static var _gem_cache: Dictionary = {}

static func build_gem(tier := 1) -> Node3D:
	# 切面晶体：双锥六棱柱，外壳吃环境反射，内核微光；网格与材质按档位共享
	var root := Node3D.new()
	if not _gem_cache.has(tier):
		var cfg: Dictionary = GEM_TIERS.get(tier, GEM_TIERS[1])
		var size: Vector3 = cfg["size"]
		var shell := StandardMaterial3D.new()
		shell.albedo_color = Color(cfg["color"]).lightened(0.15)
		shell.metallic = 0.65
		shell.roughness = 0.08
		shell.emission_enabled = true
		shell.emission = cfg["color"]
		shell.emission_energy_multiplier = 0.55
		var halo := ShaderMaterial.new()
		halo.shader = preload("res://scripts/soft_halo.gdshader")
		halo.set_shader_parameter("tint", cfg["color"])
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * size.y * 3.4
		_gem_cache[tier] = [crystal(size.x * 0.40, size.y * 0.95), shell, quad, halo]
	var parts: Array = _gem_cache[tier]
	for i in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = parts[i * 2]
		mi.material_override = parts[i * 2 + 1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position.z = -4.0 * i
		root.add_child(mi)
	return root

# 硬切面晶体：上下不等长的六棱双锥，每个面独立法线
static func crystal(radius: float, half: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := [[0.0, half], [radius * 0.62, half * 0.66], [radius, half * 0.18], [radius * 0.92, -half * 0.30], [radius * 0.45, -half * 0.74], [0.0, -half]]
	for k in rings.size() - 1:
		for i in 6:
			var a := TAU * i / 6.0
			var b := TAU * (i + 1) / 6.0
			var p := []
			for q in [[rings[k], a], [rings[k], b], [rings[k + 1], b], [rings[k + 1], a]]:
				p.append(Vector3(cos(q[1]) * q[0][0], q[0][1], sin(q[1]) * q[0][0]))
			for tri in [[0, 1, 2], [0, 2, 3]]:
				var n: Vector3 = (p[tri[2]] - p[tri[0]]).cross(p[tri[1]] - p[tri[0]])
				if n.length_squared() < 0.0001:
					continue
				for j in tri:
					st.set_normal(n.normalized())
					st.add_vertex(p[j])
	return st.commit()

static func build_core() -> Node3D:
	# 进化核心：装甲反应堆舱（与舰体同一套烘焙材质）
	var root := Node3D.new()
	var model: Node3D = preload("res://scripts/hull_materials.gd").instantiate("core")
	model.rotation.x = PI / 2
	model.scale = Vector3.ONE * 6.2
	root.add_child(model)
	return root
