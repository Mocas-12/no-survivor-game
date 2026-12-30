extends Object
## 模型工厂：舰体、Boss 与道具都来自 tools/build_hulls_v3.py 生成的 assets/ships/v3。
## 坐标约定：屏幕上方为世界 +Y。主角机头朝 +Y（向上迎敌），
## 敌机机头朝 -Y（俯冲向下），Boss 机头朝 -Y（面向玩家），原始 OBJ 机头统一朝 +Z


const ACCENTS := [Color(0.35, 0.88, 1.0), Color(0.55, 1.0, 0.82), Color(0.43, 1.0, 0.71), Color(1.0, 0.75, 0.31), Color(1.0, 0.47, 0.47), Color(0.51, 0.55, 1.0), Color(1.0, 0.86, 0.43), Color(0.96, 0.96, 1.0)]

# 敌机 6 种：[归一化长度, 辨识光色]
const ENEMY_HULLS := {
	"normal": [64.0, Color(1, 0.35, 0.4)],
	"fast": [68.0, Color(1, 0.62, 0.25)],
	"swift": [56.0, Color(0.72, 1, 0.35)],
	"shooter": [60.0, Color(0.55, 0.75, 1)],
	"shield": [58.0, Color(0.9, 0.92, 1.0)],
	"tank": [82.0, Color(0.72, 0.4, 1)],
}
# Boss 6 种：毁灭者/拦截者/要塞/猎手/幻影 + 6=OMEGA 灭世母舰（终局）
const BOSS_HULLS := {
	1: [210.0, Color(1, 0.35, 0.4)],
	2: [200.0, Color(0.7, 0.45, 1)],
	3: [230.0, Color(0.4, 1, 0.85)],
	4: [200.0, Color(1, 0.8, 0.35)],
	5: [190.0, Color(0.55, 0.75, 1)],
	6: [270.0, Color(0.85, 0.95, 1)],
}

static func build_player_form(n: int) -> Node3D:
	return preload("res://scripts/blender_fleet.gd").player(n)

static func build_enemy(kind: String) -> Node3D:
	return preload("res://scripts/blender_hostiles.gd").build("enemy",ENEMY_HULLS.keys().find(kind),ENEMY_HULLS[kind][0])

static func build_boss(id: int) -> Node3D:
	return preload("res://scripts/blender_hostiles.gd").build("boss",id,BOSS_HULLS[id][0])

# 开局预热：避免首次出现时同步加载掉帧；主角高阶舰体按需加载
static func warm_up() -> void:
	build_player_form(0).free()
	for kind in ENEMY_HULLS:
		build_enemy(kind).free()
	for id in BOSS_HULLS:
		build_boss(id).free()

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
