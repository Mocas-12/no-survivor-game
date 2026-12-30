extends Node3D
## Distant tumbling asteroids. Dim, unlit by gameplay, and always behind the fighters.
const SHAPES:=["res://assets/campaign/space/rock-0.glb","res://assets/campaign/space/rock-1.glb","res://assets/campaign/space/rock-2.glb"]
const TINT:=[Color(.25,.28,.32),Color(.23,.21,.30),Color(.31,.21,.17)]
const AMOUNT:=[9,4,7]
static var meshes: Array=[]
var rocks: Array=[]
var coat: StandardMaterial3D
var act:=0
var rng:=RandomNumberGenerator.new()
func _ready() -> void:
	rng.seed=4417
	if meshes.is_empty():
		for path in SHAPES:
			var node: Node=load(path).instantiate()
			meshes.append(node.find_children("*","MeshInstance3D",true,false)[0].mesh)
			node.free()
	coat=StandardMaterial3D.new()
	coat.albedo_texture=preload("res://assets/campaign/space/planet-0.png")
	coat.uv1_triplanar=true
	coat.uv1_scale=Vector3.ONE*.55
	coat.normal_enabled=true
	coat.normal_texture=preload("res://assets/campaign/space/rock_normal.png")
	coat.normal_scale=1.3
	coat.roughness=.95
	coat.albedo_color=TINT[0]
	for i in 9:
		var rock:=MeshInstance3D.new()
		rock.mesh=meshes[i%3]
		rock.material_override=coat
		rock.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(rock)
		rocks.append({"node":rock})
		place(i,rng.randf_range(-380,420))
func place(i: int,y: float) -> void:
	var item: Dictionary=rocks[i]
	var far:=rng.randf()
	var node: MeshInstance3D=item.node
	node.position=Vector3(rng.randf_range(-660,660),y,lerpf(-90,-165,far))
	node.scale=Vector3.ONE*lerpf(7,34,pow(rng.randf(),2.6))*lerpf(1.0,.7,far)
	node.rotation=Vector3(rng.randf()*TAU,rng.randf()*TAU,0)
	item["speed"]=lerpf(24,10,far)
	item["drift"]=rng.randf_range(-3,3)
	item["spin"]=Vector3(rng.randf_range(-.22,.22),rng.randf_range(-.22,.22),rng.randf_range(-.12,.12))
func advance(dt: float,low: bool) -> void:
	coat.albedo_color=coat.albedo_color.lerp(TINT[act],minf(1,dt))
	for i in rocks.size():
		var item: Dictionary=rocks[i]
		var node: MeshInstance3D=item.node
		node.visible=i<(4 if low else AMOUNT[act]) or node.position.y<430
		node.position+=Vector3(item.drift,-item.speed,0)*dt
		node.rotation+=item.spin*dt
		if node.position.y< -470:
			# Surplus rocks wait above the screen instead of vanishing in view.
			if i<(4 if low else AMOUNT[act]): place(i,rng.randf_range(450,640))
			else: node.position.y=-471;node.visible=false
