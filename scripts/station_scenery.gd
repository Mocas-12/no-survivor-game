extends RefCounted
## Orbital truss sections from the shared hull pipeline, dimmed so they never compete with threats.
const HULL=preload("res://scripts/hull_materials.gd")
const TINT=[Color(.62,.66,.74),Color(.50,.58,.80),Color(.74,.62,.58)]

static func build(act: int,variant: int) -> Node3D:
	var root:=Node3D.new()
	var model: Node3D=HULL.instantiate("station-"+str((act+variant)%3))
	model.rotation.x=PI/2
	model.scale=Vector3.ONE*31.0
	root.add_child(model)
	root.rotation.z=.07 if variant%2==0 else -.05
	var own: Array[StandardMaterial3D]=[]
	for piece in model.find_children("*","MeshInstance3D",true,false):
		piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in piece.mesh.get_surface_count():
			var mat: StandardMaterial3D=piece.mesh.surface_get_material(i).duplicate()
			piece.set_surface_override_material(i,mat)
			own.append(mat)
	root.set_meta("coatings",own)
	root.set_meta("tint",TINT[act])
	fade(root,0.0)
	return root

## Sinks the section into darkness instead of alpha blending thousands of overlapping faces.
static func fade(root: Node3D,amount: float) -> void:
	var tint: Color=root.get_meta("tint")
	for mat in root.get_meta("coatings"):
		mat.albedo_color=Color(tint.r,tint.g,tint.b)*(amount*.42)
		mat.metallic_specular=.5*amount
		if mat.emission_enabled: mat.emission_energy_multiplier=.55*amount
