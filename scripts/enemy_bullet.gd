extends Area3D

# 敌方子弹（Boss 弹幕 / 炮手机）：直线或追踪，碰到玩家造成伤害
# 弹形与颜色按来源区分（style）：
#   shooter    炮手机：橙色小 bolt
#   destructor 毁灭者：赤红重弹（大而沉）
#   interceptor 拦截者：紫色飞镖（细长）
#   fortress   要塞：翠绿长杆激光矢
#   hunter     猎手：金色猎刺（带微光尾迹）
#   phantom    幻影：青蓝半透明水晶棱刺

const PG := preload("res://scripts/projectile_geometry.gd")

var dir = Vector3(0, -1, 0)
var speed = 240.0
var damage = 1
var style = "shooter"  # 弹形来源，见顶部表
var homing = 0.0        # 转向速率（弧度/秒），0 为直线弹
var age:=0.0
var homing_time = 0.0   # 追踪持续时间

# 弹形配置：[颜色, 自发光强度, 半径或厚度]
const STYLE_COLORS := PG.ENEMY


static func _style_mesh(p_style: String) -> Mesh:
	return PG.mesh(p_style,true)

static func _style_mat(p_style: String) -> StandardMaterial3D:
	return PG.material(p_style,true)

static var _skins: Dictionary={}
static func hostile_material(id: String) -> StandardMaterial3D:
	if not _skins.has(id):
		var color: Color=PG.ENEMY.get(id,Color("f2a468"))
		var m:=StandardMaterial3D.new()
		m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color=color.lerp(Color.WHITE,.55)
		_skins[id]=m
	return _skins[id]

static func halo_mesh(id: String) -> QuadMesh:
	var key:="halo_"+id
	if not _skins.has(key):
		var quad:=QuadMesh.new()
		quad.size=Vector2.ONE*(46.0 if id!="mine" else 40.0)
		var m:=ShaderMaterial.new()
		m.shader=preload("res://scripts/soft_halo.gdshader")
		m.set_shader_parameter("tint",PG.ENEMY.get(id,Color("f2a468")))
		m.set_shader_parameter("strength",.95)
		quad.material=m
		_skins[key]=quad
	return _skins[key]

func _ready():
	scale=Vector3.ONE*.75
	$Mesh.mesh = preload("res://scripts/weapon_projectile.gd").mesh({"shooter":"pulse","destructor":"rail","interceptor":"blade","fortress":"beam","hunter":"missile","phantom":"rail","mine":"mine"}.get(style,"pulse"),"fire" if style in ["shooter","destructor","mine"] else "lightning")
	$Mesh.material_override = preload("res://scripts/weapon_projectile.gd").material("fire" if style in ["shooter","destructor","mine"] else "lightning")
	if style=="mine":
		$Mesh.mesh=preload("res://scripts/hull_materials.gd").prop_mesh("mine",22.0)
		$Mesh.material_override=null
	else:
		# 敌弹必须一眼可辨：统一的高亮弹芯 + 来源色光晕；只放大外观，判定半径不变
		$Mesh.material_override=hostile_material(style)
		$Mesh.scale=Vector3.ONE*1.45
	var halo:=MeshInstance3D.new()
	halo.mesh=halo_mesh(style)
	halo.position.z=-3
	halo.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(halo)
	var shape:=SphereShape3D.new()
	shape.radius=3.2 if style!="mine" else 5.0
	$Collision.shape=shape
	var world=get_tree().current_scene
	var low: bool=world!=null and (world.get("reduce_fx")==true or world.get("performance_limited")==true)
	if style == "hunter" and not low:
		_attach_gold_trail()
	body_entered.connect(_on_body_entered)
	if style=="mine": $Collision.set_deferred("disabled",true)

# 猎手弹的金色微光尾迹（数量少，代价可控）
func _attach_gold_trail():
	var t := CPUParticles3D.new()
	t.amount = 5
	t.lifetime = 0.28
	t.spread = 6.0
	t.direction = Vector3(0, -1, 0)
	t.gravity = Vector3.ZERO
	t.initial_velocity_min = 40.0
	t.initial_velocity_max = 90.0
	t.scale_amount_min = 0.5
	t.scale_amount_max = 0.9
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 0.85, 0.4, 0.9), Color(1, 0.6, 0.15, 0.0)])
	t.color_ramp = g
	var s := SphereMesh.new()
	s.radius = 1.6
	s.height = 3.2
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.emission_enabled = true
	m.emission = Color(1, 0.7, 0.2)
	m.emission_energy_multiplier = 1.8
	s.material = m
	t.mesh = s
	add_child(t)
	t.emitting = true

func _physics_process(delta):
	age+=delta
	if style=="mine":
		if age>5.5:
			queue_free()
			return
		$Mesh.scale=Vector3.ONE*(1.0+sin(age*10)*.06)
		$Mesh.rotation.z+=delta*.8
		if age>=1.0: $Collision.set_deferred("disabled",false)
	# 追踪弹：向玩家方向缓慢转向
	if homing > 0.0 and homing_time > 0.0:
		homing_time -= delta
		var player = get_tree().get_first_node_in_group("player")
		if player:
			var to = player.global_position - global_position
			var want = Vector3(to.x, to.y, 0.0).normalized()
			var cur = atan2(dir.y, dir.x)
			var tgt = atan2(want.y, want.x)
			var diff = wrapf(tgt - cur, -PI, PI)
			cur += clampf(diff, -homing * delta, homing * delta)
			dir = Vector3(cos(cur), sin(cur), 0.0)
	var spd: float = speed
	# 引力井：靠近主角的敌方子弹被减速
	var w = get_tree().current_scene
	if w and w.get("salvage")!=null:
		w.salvage.graze(self)
		if w.salvage.block_projectile(self): queue_free();return
	if w and w.get("ability") == "gravity":
		var pl = get_tree().get_first_node_in_group("player")
		if pl and global_position.distance_to(pl.global_position) < 270.0:
			spd *= 0.6
	position += dir * spd * delta
	# 弹体朝向飞行方向（非球形弹形才有意义）
	rotation.z = Vector2(dir.x, dir.y).angle() - PI / 2
	# 飞出游戏区域自动销毁
	if position.y > 420.0 or position.y < -420.0 or absf(position.x) > 660.0:
		queue_free()

func _on_body_entered(body):
	if body.is_in_group("player"):
		var world = get_tree().current_scene
		if world.has_method("take_damage"):
			world.take_damage(damage,"projectile_"+style)
		queue_free()
