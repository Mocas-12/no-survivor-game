extends RefCounted
## Presentation-only environment and sample count; viewport geometry and input coordinates stay intact.
static func apply(scene: Node3D) -> void:
	scene.get_viewport().msaa_3d=Viewport.MSAA_2X if DisplayServer.is_touchscreen_available() else Viewport.MSAA_4X
	var environments:=scene.find_children("*","WorldEnvironment",true,false)
	if not environments.is_empty():
		var env: Environment=environments[0].environment
		env.ambient_light_color=Color(0.50,0.62,0.82)
		env.ambient_light_energy=0.30
		var sky:=Sky.new()
		var material:=PanoramaSkyMaterial.new()
		material.panorama=studio()
		sky.sky_material=material
		sky.radiance_size=Sky.RADIANCE_SIZE_128
		env.sky=sky
		env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	var suns:=scene.find_children("*","DirectionalLight3D",true,false)
	if not suns.is_empty():
		# Raking key from the upper left: panel relief and stacked armor stay legible from above.
		suns[0].look_at_from_position(Vector3(-0.75,0.85,0.95),Vector3.ZERO,Vector3.UP)
		suns[0].light_color=Color(1.0,0.93,0.83)
		suns[0].light_energy=1.75
		suns[0].light_specular=1.0
	if not scene.has_node("FinishFill"):
		var fill:=DirectionalLight3D.new()
		fill.name="FinishFill"
		fill.light_color=Color(0.42,0.64,1.0)
		fill.light_energy=0.62
		fill.shadow_enabled=false
		scene.add_child(fill)
		fill.look_at_from_position(Vector3(0.95,-0.70,0.40),Vector3.ZERO,Vector3.UP)

static var _studio: ImageTexture
## Reflection-only environment: dark space with a warm key panel and a cool rim strip,
## placed around +Z because every hull is viewed from that side.
static func studio() -> Texture2D:
	if _studio: return _studio
	var w:=128
	var h:=64
	var image:=Image.create(w,h,false,Image.FORMAT_RGBAH)
	var key:=Vector3(-0.55,0.62,0.56).normalized()
	var strip:=Vector3(0.80,-0.25,0.55).normalized()
	var low:=Vector3(0.1,-0.9,0.42).normalized()
	for y in h:
		for x in w:
			var phi: float=(x+.5)/w*TAU
			var theta: float=(y+.5)/h*PI
			var d:=Vector3(-sin(phi)*sin(theta),cos(theta),-cos(phi)*sin(theta))
			var c:=Vector3(.030,.042,.068)+Vector3(.10,.13,.18)*maxf(0,d.z)*.55
			c+=Vector3(1.0,.90,.74)*3.4*smoothstep(.80,.93,d.dot(key))
			c+=Vector3(.35,.62,1.0)*2.6*smoothstep(.90,.97,d.dot(strip))
			c+=Vector3(.45,.55,.75)*.8*smoothstep(.86,.96,d.dot(low))
			image.set_pixel(x,y,Color(c.x,c.y,c.z))
	_studio=ImageTexture.create_from_image(image)
	return _studio
