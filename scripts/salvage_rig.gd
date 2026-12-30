extends Node3D
## One captured system fitted as a mirrored pair. Moves and glows with what the system is doing.
const HULL:=preload("res://scripts/hull_materials.gd")
const POINTS:=preload("res://scripts/hardpoints.gd")
const UNIT:=12.8      # game units per modelling unit, same as the fighter
const TINT:={"cannon":Color("ff9a3c"),"mines":Color("ff5038"),"shield":Color("5fdcff"),"tractor":Color("5cff96"),"bomber":Color("ffd24a"),"splitter":Color("b87cff")}
var id:=""
var station:=0        # 0 inner pair, 1 outer pair
var pods: Array[Node3D]=[]
var parts: Array=[]   # [node, role, rest position, side]
var energy: StandardMaterial3D
var kick:=0.0         # recoil / release pulse
var spin:=0.0
var spin_goal:=0.0
var power:=.5         # 0..1 readiness, drives light and deployment
var clock:=0.0
var spread:=1.0

## A single pod, centred: pickups, support turret and shop icons.
static func pod(kind: String) -> Node3D:
	var holder:=Node3D.new()
	var model:=HULL.instantiate("mod-"+kind)
	model.rotation.x=PI/2
	model.scale=Vector3.ONE*UNIT
	holder.add_child(model)
	return holder

func setup(kind: String,at: int,branch: String,form: int) -> Node3D:
	id=kind
	station=at
	for side in 2:
		var one:=pod(kind)
		if side==0: one.scale.x=-1
		add_child(one)
		pods.append(one)
		for piece in one.find_children("SM_*","MeshInstance3D",true,false):
			for i in piece.mesh.get_surface_count():
				var mat: Material=piece.mesh.surface_get_material(i)
				if mat and mat.resource_name=="MAT_Energy":
					if energy==null:
						energy=mat.duplicate()
						energy.albedo_color=TINT[kind]*.25   # colour comes from the glow, not from reflected light
						energy.emission=TINT[kind]
					piece.set_surface_override_material(i,energy)
			var role:=String(piece.name).trim_prefix("SM_")
			if role!="Hull":
				var pivot:=Node3D.new()
				var parent: Node=piece.get_parent()
				var centre: Vector3=piece.transform*piece.get_aabb().get_center()
				var pose: Transform3D=piece.transform
				parent.add_child(pivot)
				pivot.position=centre
				piece.owner=null
				parent.remove_child(piece)
				pivot.add_child(piece)
				piece.transform=Transform3D(Basis.IDENTITY,-centre)*pose
				parts.append([pivot,role,centre])
	place(branch,form,1.0)
	return self

## Keeps both pods on the real wing, also after the hull evolves.
func place(branch: String,form: int,blend: float) -> void:
	var grow:=(115.0+form*1.8)/115.0
	for side in 2:
		var spot:=POINTS.place(branch if branch!="" else "common",form,station,side)
		pods[side].position=pods[side].position.lerp(spot+Vector3((spread-1)*(-20 if side==0 else 20),0,(spread-1)*14),blend)
		pods[side].scale=Vector3(-grow if side==0 else grow,grow,grow)

func pulse(amount:=1.0) -> void: kick=maxf(kick,amount)

func advance(dt: float,reduced:=false) -> void:
	clock+=dt
	kick=move_toward(kick,0.0,dt*4.5)
	spin=lerpf(spin,spin_goal,minf(1,dt*9))
	for entry in parts:
		var node: Node3D=entry[0]
		var rest: Vector3=entry[2]
		node.position=rest
		# Imported models are Y-up: forward is -Z here.
		match entry[1]:
			"Barrel": node.position.z=rest.z+kick*.42
			"Drum": node.rotation.z=spin
			"Plate":
				node.position.z=rest.z-power*.30-kick*.12
				node.scale=Vector3.ONE*(1.0+power*.10)
			"ClawRight","ClawLeft":
				var way:=1.0 if entry[1]=="ClawRight" else -1.0
				node.rotation.y=-way*(.08+power*.26+(0.0 if reduced else .06*sin(clock*3.0)))
			"Bombs": node.position.z=rest.z+(1.0-power)*.35+kick*.5
			"Prism0": node.rotation.z=clock*(1.2+kick*8.0)*(0.0 if reduced else 1.0)
			"Prism1": node.rotation.z=-clock*(1.2+kick*8.0)*(0.0 if reduced else 1.0)
	if energy:
		energy.emission_energy_multiplier=.40+power*.55+kick*1.1
