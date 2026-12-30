extends ColorRect
## Screen-edge feedback: a short directional-free hit flash plus a slow low-armor pulse.
var world: Node
var hit:=0.0
var clock:=0.0

func setup(w: Node) -> void:
	world=w
	name="HurtOverlay"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://scripts/hurt_overlay.gdshader")
	material=mat
	hide()

func strike() -> void:
	hit=1.0

func _process(dt: float) -> void:
	hit=maxf(0,hit-dt*2.6)
	clock+=dt
	var ratio: float=float(world.health)/maxf(1,world.max_health)
	var danger:=clampf((.34-ratio)/.34,0,1) if world.health>0 and not world.dying else 0.0
	var pulse:=.55 if world.reduce_fx else .45+.25*sin(clock*4.2)
	var amount:=maxf(hit*(.35 if world.reduce_fx else .85),danger*pulse)
	visible=amount>.01 and not world.start_panel.visible
	if visible: material.set_shader_parameter("amount",amount)
