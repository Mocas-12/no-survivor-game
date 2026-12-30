extends Node3D
## Momentum shared by everything that explodes: shock fronts shove light craft and loose
## pickups, and a destroyed ship breaks into its real parts, which keep its velocity.
const HULL:=preload("res://scripts/hull_materials.gd")
const MASS:={"swift":.7,"fast":.8,"normal":1.0,"splitter":1.1,"shooter":1.2,"repair":1.2,"tractor":1.3,"bomber":1.4,"projector":1.6,"minelayer":2.2,"shield":2.4,"tank":3.0}
const LIMIT:=30
static var charred: Dictionary={}
var w: Node
var wrecks: Array[Dictionary]=[]
var rng:=RandomNumberGenerator.new()

func setup(world: Node) -> void:
	w=world
	name="ImpulseField"
	rng.seed=8821

static func mass(kind) -> float: return float(MASS.get(kind,1.2))

## Displacement at the centre is `reach` units for a mass-1 craft and fades to nothing at `radius`.
func blast(pos: Vector3,radius: float,reach: float,skip: Node=null) -> void:
	for mob in get_tree().get_nodes_in_group("mobs"):
		if mob==skip or mob.dead or "boss_id" in mob or not mob.has_method("knockback"): continue
		var away: Vector3=mob.global_position-pos
		away.z=0
		var d:=away.length()
		if d<1 or d>radius: continue
		mob.knockback(away/d*reach*pow(1.0-d/radius,1.3)/mass(mob.get("kind")))
	for gem in get_tree().get_nodes_in_group("gems"):
		var off: Vector3=gem.global_position-pos
		off.z=0
		var far:=off.length()
		if far>1 and far<radius: gem.velocity+=off/far*reach*9.0*(1.0-far/radius)
	for piece in wrecks:
		var out: Vector3=piece.node.global_position-pos
		var gap:=out.length()
		if gap>1 and gap<radius: piece.velocity+=out/gap*reach*7.0*(1.0-gap/radius)

func char_coat(key: String) -> StandardMaterial3D:
	if not charred.has(key):
		var coat: StandardMaterial3D=HULL.coating(key).duplicate()
		coat.albedo_color=Color(.42,.38,.36)
		coat.emission_enabled=true
		coat.emission=Color(1,.32,.07)
		coat.emission_energy_multiplier=.16
		charred[key]=coat
	return charred[key]

func shatter(craft: Node3D,velocity: Vector3) -> void:
	var hull=craft.get("model")
	if not is_instance_valid(hull) or not hull.has_meta("hostile_key"): return
	var low: bool=w.reduce_fx or w.performance_limited
	var room:=(10 if low else LIMIT)-wrecks.size()
	var coat:=char_coat(String(hull.get_meta("hostile_key")).split("-p")[0])
	var parts: Array=hull.find_children("SM_*","MeshInstance3D",true,false).filter(func(m): return m.name!=&"SM_Plume")
	for source in parts.slice(0,mini(room,3 if low else 7)):
		var piece:=MeshInstance3D.new()
		piece.mesh=source.mesh
		piece.material_override=coat
		piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Pivot each part on its own centre so it tumbles instead of orbiting the hull.
		var centre: Vector3=source.get_aabb().get_center()
		var holder:=Node3D.new()
		add_child(holder)
		holder.global_transform=Transform3D(source.global_transform.basis,source.global_transform*centre)
		piece.position=-centre
		holder.add_child(piece)
		var core: bool=source.name==&"SM_Hull"
		var out: Vector3=holder.global_position-craft.global_position
		out.z=0
		out=out.normalized() if out.length()>1 else Vector3(rng.randf_range(-1,1),rng.randf_range(-1,1),0).normalized()
		var kick:=rng.randf_range(25,45) if core else rng.randf_range(85,190)
		wrecks.append({"node":holder,"velocity":velocity*.75+out*kick+Vector3(0,0,rng.randf_range(-40,10)),
			"spin":Vector3(rng.randf_range(-1,1),rng.randf_range(-1,1),rng.randf_range(-1,1))*(1.6 if core else 5.5),
			"age":0.0,"life":rng.randf_range(.55,.75) if core else rng.randf_range(.8,1.35),"scale":holder.scale})

func _process(dt: float) -> void:
	for i in range(wrecks.size()-1,-1,-1):
		var piece: Dictionary=wrecks[i]
		var node: Node3D=piece.node
		piece.age+=dt
		if piece.age>=piece.life:
			node.queue_free()
			wrecks.remove_at(i)
			continue
		piece.velocity*=exp(-dt*.9)
		node.global_position+=piece.velocity*dt
		var spin: Vector3=piece.spin
		if spin.length()>.01: node.global_rotate(spin.normalized(),spin.length()*dt)
		node.scale=piece.scale*(1.0-smoothstep(.55,1.0,piece.age/piece.life))
