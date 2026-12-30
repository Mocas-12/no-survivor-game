extends Node3D
var damage:=1.0
var lifetime:=2.0
var tick:=0.0
var world: Node
var visual: MeshInstance3D
static func spawn(w,pos: Vector3,amount: float) -> void:
	commit.call_deferred(w,pos,amount)

static func commit(w,pos: Vector3,amount: float) -> void:
	if not is_instance_valid(w) or not w.is_inside_tree() or w.dying: return
	if w.get_tree().get_nodes_in_group("reaction_fields").size()>=4: return
	var field=new()
	field.world=w
	field.position=pos
	field.damage=maxf(1,amount*.22)
	w.add_child(field)

func _ready() -> void:
	add_to_group("reaction_fields")
	visual=MeshInstance3D.new()
	var mesh:=QuadMesh.new()
	mesh.size=Vector2(230,230)
	visual.mesh=mesh
	visual.position.z=6
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://scripts/steam_field.gdshader")
	mat.set_shader_parameter("turbulence",preload("res://assets/vfx/turbulence.png"))
	mat.set_shader_parameter("clock",randf()*20)
	visual.material_override=mat
	add_child(visual)
	visual.visible=not world.reduce_fx

func _process(dt: float) -> void:
	if world.dying or world.victory_panel.visible or world.game_over_panel.visible:
		queue_free()
		return
	lifetime-=dt
	if lifetime<=0:
		queue_free()
		return
	# Billows outward as it cools, then thins away.
	var gone:=1.0-lifetime/2.0
	visual.scale=Vector3.ONE*lerpf(.72,1.12,sqrt(maxf(gone,0)))
	visual.material_override.set_shader_parameter("clock",gone*2.4)
	visual.material_override.set_shader_parameter("strength",smoothstep(0,.12,gone)*(1.0-smoothstep(.55,1.0,gone)))
	tick-=dt
	if tick>0: return
	tick=.5
	var hits:=0
	for target in get_tree().get_nodes_in_group("mobs"):
		if not target.dead and target.position.distance_to(position)<100:
			if world.campaign: world.campaign.record_damage("reaction",target,damage)
			target.take_damage_silent(damage)
			hits+=1
			if hits>=6: break
