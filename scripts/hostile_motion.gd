extends "res://scripts/blender_fleet_motion.gd"
var deployment:=1.0
var kind:=1
var hostile_role:="enemy"
var core: StandardMaterial3D
var render_model: Node3D
var render_rest:=Vector3.ZERO
var charge_amount:=0.0
var impact_left:=0.0
var impact_strength:=0.0
var overlay: StandardMaterial3D
var muzzle: MeshInstance3D
var lean:=Vector2.ZERO        # pitch, roll as a damped spring
var lean_speed:=Vector2.ZERO
var lean_goal:=Vector2.ZERO
var last_velocity:=Vector3.ZERO

func charge(amount: float) -> void:
	charge_amount=amount
	if muzzle==null:
		muzzle=MeshInstance3D.new()
		var mesh=QuadMesh.new()
		mesh.size=Vector2(34,34)
		muzzle.mesh=mesh
		var mat=ShaderMaterial.new()
		mat.shader=preload("res://scripts/soft_halo.gdshader")
		mat.set_shader_parameter("tint",Color("ff9a4a"))
		mat.set_shader_parameter("strength",1.5)
		muzzle.material_override=mat
		muzzle.position=Vector3(0, float(get_meta("extent",80))*.36,5)
		add_child(muzzle)
	# Compact light at the weapon; no aim line across the playfield.
	muzzle.visible=amount>0
	muzzle.scale=Vector3.ONE*(.5+amount*.8)

func impact(amount: float) -> void:
	if impact_left>.035: return
	impact_left=.075
	impact_strength=minf(1.8,.45+sqrt(amount)*.14)
	lean_speed+=Vector2(randf_range(.4,1.0),randf_range(-1,1))*impact_strength*1.1
	if overlay==null:
		overlay=StandardMaterial3D.new()
		overlay.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		overlay.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		overlay.albedo_color=Color(1,.95,.85,0)
		for mesh in find_children("*","MeshInstance3D",true,false): mesh.material_overlay=overlay

## Bank follows real motion; sudden pushes rock the hull and it settles again.
func steer(motion: Vector3,dt: float) -> void:
	var change:=(motion-last_velocity).limit_length(400)
	last_velocity=motion
	lean_goal=Vector2(clampf((motion.y+80)*.0012,-.18,.18),clampf(motion.x*.0036,-.45,.45))
	lean_speed+=Vector2(change.y*.010,change.x*.012)

func shot() -> void:
	fire(true)

func _process(dt: float) -> void:
	advance(dt)
	impact_left=maxf(0,impact_left-dt)
	if overlay: overlay.albedo_color.a=minf(.5,impact_left*7)
	var step:=minf(dt,.033)
	lean_speed+=((lean_goal-lean)*90.0-lean_speed*8.5)*step
	lean=(lean+lean_speed*step).clamp(Vector2(-.5,-.7),Vector2(.5,.7))
	if render_model:
		render_model.rotation.x=PI/2+sin(impact_left/.075*PI)*.035*impact_strength+lean.x
		render_model.rotation.y=lean.y
		render_model.position=render_rest+Vector3(0,-recoil*2,0)
	var actor:=get_parent()
	var enraged: bool=is_instance_valid(actor) and "enraged" in actor and actor.enraged
	var reduced: bool=get_tree().current_scene!=null and "reduce_fx" in get_tree().current_scene and get_tree().current_scene.reduce_fx
	if core:
		core.emission_energy_multiplier=(1.2 if enraged else .8)+charge_amount*1.2+(0.0 if reduced else sin(age*3)*.10+recoil*.2)
	# These are the actual imported mechanical pivots, not orbiting decorations.
	for part in moving:
		var role: String=part.get_meta("role")
		if role.begins_with("Wing") or role.begins_with("Weapon") or role.begins_with("Shield") or role.begins_with("Bay"):
			var rest: Vector3=part.get_meta("rest")
			part.position=rest*Vector3(lerpf(.5,1.0,deployment),lerpf(.72,1.0,deployment),1)
			part.rotation.z=(1-deployment)*(.55 if rest.x>0 else -.55)
	if reduced: return
	if hostile_role=="enemy" and is_instance_valid(render_model):
		render_model.rotation.y=lean.y+sin(age*2+kind)*.055
	for part in moving:
		var label: String=part.get_meta("role")
		if label=="Rotor0": part.rotation.y+=dt*(.10 if not enraged else .18)
		elif label=="Rotor1": part.rotation.y-=dt*.16
		elif hostile_role=="boss" and kind==3 and label.begins_with("Shield"):
			part.rotation.y=(.2 if enraged else 0)+sin(age*.8)*.08
