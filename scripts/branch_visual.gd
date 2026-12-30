extends RefCounted
## Swaps a fighter's hull for its branch frame while keeping the established on-screen size.

static func decorate(ship: Node3D, branch: String) -> void:
	if branch=="": return
	var length: float=ship.scale.x*float(ship.get_meta("extent",115.0))
	if ship.has_method("advance"):
		ship.set_process(false)
		ship.moving.clear()
	for old in ship.get_children():
		ship.remove_child(old)
		old.free()
	var assembly:=preload("res://scripts/blender_fleet.gd").build(branch,ship.get_meta("form_variant",0))
	assembly.name="BranchAssembly"
	ship.add_child(assembly)
	var extent: float=assembly.get_meta("extent")
	ship.scale=Vector3.ONE*(length/extent)
	ship.set_meta("extent",extent)
	ship.set_meta("glow_mat",assembly.get_meta("glow_mat"))
	ship.set_meta("fleet_motion",assembly)
