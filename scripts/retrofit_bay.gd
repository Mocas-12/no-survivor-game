extends PanelContainer
## Visual refit bay: the player's own hull with an inner and an outer pair of hardpoints. Pointing
## at a station lights it on both wings and previews the part there; releasing on it mounts the part.
signal wing_chosen(side: int)
signal part_chosen(index: int)
signal recycled
const TXT:=preload("res://scripts/module_readout.gd")
const SKIN:=preload("res://scripts/visual_ui.gd")
const RIG:=preload("res://scripts/salvage_rig.gd")
const POINTS:=preload("res://scripts/hardpoints.gd")
const OVERLAY:=preload("res://scripts/wing_highlight.gdshader")
const FREE:=Color("6ee5ed")
const SWAP:=Color("ffb868")
const OWNED:=Color("8df0a8")
const STAGE:=Vector2(940,318)
const GUARD:=300       # ms; ignores a tap already on its way when the bay opened. Wall clock: frame time is capped on slow devices
var run: Node          # salvage_run
var stage: Control
var view: SubViewport
var camera: Camera3D
var hull_root: Node3D
var hull_mat: ShaderMaterial
var ghost_mat: ShaderMaterial
var ghost: Node3D
var ghost_key:=""
var fitted: Array=[null,null]
var wings: Array[Button]=[]   # focus targets for the two stations
var tags: Array=[]     # per station: [title, detail]
var split:=30.0        # units from the centreline where the outer station begins
var tiles: Array[Button]=[]
var tile_art: Array=[] # per tile: [viewport, name, effect]
var recycle: Button
var title: Label
var hint: Label
var lines: Control
var picked:=0
var hover:=-1
var held: Control
var clock:=0.0
var touch:=DisplayServer.is_touchscreen_available()   # phones show the canvas smaller
var opened_at:=0
var glow:=[0.0,0.0]
var settling:=-1
var settle_time:=0.0

func setup(owner_run: Node) -> void:
	run=owner_run
	process_mode=Node.PROCESS_MODE_ALWAYS
	theme=SKIN.theme()
	add_theme_stylebox_override("panel",SKIN.style(Color("0c1b2a"),Color("79dce7"),16))
	var box:=VBoxContainer.new()
	box.add_theme_constant_override("separation",8)
	add_child(box)
	title=label(24,Color("eef7fa"))
	hint=label(20 if touch else 17,Color("9fc3d0"))
	box.add_child(title)
	box.add_child(hint)
	stage=Control.new()
	stage.custom_minimum_size=STAGE
	stage.mouse_filter=Control.MOUSE_FILTER_IGNORE
	box.add_child(stage)
	var frame:=SubViewportContainer.new()
	frame.stretch=true
	frame.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stage.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view=make_view(Vector2i(STAGE))
	frame.add_child(view)
	camera=light_stage(view,172)
	hull_root=Node3D.new()
	view.add_child(hull_root)
	hull_mat=overlay()
	ghost_mat=overlay()
	ghost_mat.set_shader_parameter("whole",1.0)
	lines=Control.new()
	lines.mouse_filter=Control.MOUSE_FILTER_IGNORE
	lines.draw.connect(draw_lines)
	stage.add_child(lines)
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in 2:
		var wing:=Button.new()
		wing.flat=true
		for state in ["normal","hover","pressed","disabled","focus"]: wing.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		wing.position=Vector2(0 if side==0 else STAGE.x/2,0)
		wing.size=Vector2(STAGE.x/2,STAGE.y)
		wing.focus_entered.connect(point_at.bind(side))
		wing.pressed.connect(confirm.bind(side))
		stage.add_child(wing)
		wings.append(wing)
		var card:=VBoxContainer.new()
		card.mouse_filter=Control.MOUSE_FILTER_IGNORE
		card.position=Vector2(6 if side==0 else STAGE.x-246,92)
		card.size=Vector2(240,130)
		stage.add_child(card)
		var row: Array=[]
		for font_size in ([24,20] if touch else [21,17]):
			var line:=label(font_size,Color.WHITE)
			line.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT if side==0 else HORIZONTAL_ALIGNMENT_RIGHT
			line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			line.custom_minimum_size.x=240
			card.add_child(line)
			row.append(line)
		tags.append(row)
	var shelf:=HBoxContainer.new()
	shelf.add_theme_constant_override("separation",12)
	box.add_child(shelf)
	for i in 2: shelf.add_child(make_tile(i))
	recycle=Button.new()
	recycle.custom_minimum_size=Vector2(180,104)
	recycle.pressed.connect(func(): if ready_for_input(): recycled.emit())
	shelf.add_child(recycle)
	for i in 2:
		wings[i].focus_neighbor_bottom=wings[i].get_path_to(tiles[i])
		tiles[i].focus_neighbor_top=tiles[i].get_path_to(wings[i])
	hide()
	set_live(false)

func label(font_size: int,color: Color) -> Label:
	var item:=Label.new()
	item.add_theme_font_size_override("font_size",font_size)
	item.add_theme_color_override("font_color",color)
	item.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return item

func overlay() -> ShaderMaterial:
	var mat:=ShaderMaterial.new()
	mat.shader=OVERLAY
	return mat

func make_view(size_px: Vector2i) -> SubViewport:
	var result:=SubViewport.new()
	result.size=size_px
	result.own_world_3d=true
	result.msaa_3d=Viewport.MSAA_4X
	return result

func light_stage(target: SubViewport,span: float) -> Camera3D:
	var cam:=Camera3D.new()
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=span
	cam.position=Vector3(0,0,300)
	cam.far=800
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("0c1b2a")   # panel colour, so additive exhaust blends
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("a9c4d6")
	env.ambient_light_energy=.75
	cam.environment=env
	target.add_child(cam)
	for entry in [[Vector3(-42,-30,0),1.9,Color("fff1de")],[Vector3(-20,55,0),.8,Color("9fd4ff")]]:
		var sun:=DirectionalLight3D.new()
		sun.rotation_degrees=entry[0]
		sun.light_energy=entry[1]
		sun.light_color=entry[2]
		target.add_child(sun)
	return cam

func make_tile(index: int) -> Button:
	var tile:=Button.new()
	tile.custom_minimum_size=Vector2(368,104)
	tile.pressed.connect(pick.bind(index))
	var row:=HBoxContainer.new()
	row.mouse_filter=Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation",10)
	tile.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT,Control.PRESET_MODE_MINSIZE,8)
	var frame:=SubViewportContainer.new()
	frame.custom_minimum_size=Vector2(104,88)
	frame.stretch=true
	frame.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var small:=make_view(Vector2i(104,88))
	frame.add_child(small)
	light_stage(small,50)
	row.add_child(frame)
	var words:=VBoxContainer.new()
	words.mouse_filter=Control.MOUSE_FILTER_IGNORE
	words.alignment=BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(words)
	var name_line:=label(22 if touch else 20,Color.WHITE)
	var effect:=label(18 if touch else 15,Color("b5ccd6"))
	effect.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	words.add_child(name_line)
	words.add_child(effect)
	tiles.append(tile)
	tile_art.append([small,name_line,effect])
	return tile

## Viewports cost nothing while the bay is closed.
func set_live(on: bool) -> void:
	var mode:=SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	view.render_target_update_mode=mode
	for entry in tile_art: entry[0].render_target_update_mode=mode

func open() -> void:
	title.text=TXT.pick("现场改装 · 选择挂点，两翼同步加装","FIELD REFIT · choose a station, both wings are fitted")
	recycle.text=TXT.pick("拆成能量\n+20 爆发","Recycle\n+20 burst")
	for child in hull_root.get_children():
		hull_root.remove_child(child)
		child.queue_free()
	ghost=null
	ghost_key=""
	var player: Node=run.w.player
	var hull: Node3D=preload("res://scripts/model_builder.gd").build_player_form(player.form)
	hull_root.add_child(hull)
	split=(spot(0,1).x+spot(1,1).x)*.5
	hull_mat.set_shader_parameter("split",split)
	camera.size=float(115.0+player.form*1.8)*1.24
	preload("res://scripts/branch_visual.gd").decorate(hull,player.branch)
	coat(hull,hull_mat)
	for side in 2:
		fitted[side]=null
		var id: String=run.part_at(side)
		if id!="":
			fitted[side]=seat(id,side)
			coat(fitted[side],hull_mat)
	for i in 2:
		var small: SubViewport=tile_art[i][0]
		var old:=small.get_node_or_null("Part")
		if old:
			small.remove_child(old)
			old.queue_free()
		var holder:=Node3D.new()
		holder.name="Part"
		small.add_child(holder)
		var icon: Node3D=RIG.pod(run.offered[i])
		var bounds: AABB=preload("res://scripts/blender_fleet.gd").visible_bounds(icon)
		icon.position=-bounds.get_center()
		holder.add_child(icon)
		holder.scale=Vector3.ONE*(42.0/maxf(bounds.size.x,bounds.size.y))
		tile_art[i][1].text=run.part_title(run.offered[i])
		tile_art[i][2].text=run.part_effect(run.offered[i])
	settling=-1
	held=null
	hover=-1
	glow=[0.0,0.0]
	opened_at=Time.get_ticks_msec()
	show()
	set_live(true)
	pick(0)

func close() -> void:
	hide()
	set_live(false)

func spot(station: int,side: int) -> Vector3:
	var player: Node=run.w.player
	return POINTS.place(player.branch if player.branch!="" else "common",player.form,station,side)

func seat(id: String,station: int) -> Node3D:
	var rig: Node3D=RIG.new().setup(id,station,run.w.player.branch,run.w.player.form)
	rig.power=.75
	hull_root.add_child(rig)
	return rig

func coat(node: Node,mat: Material) -> void:
	for mesh in node.find_children("*","MeshInstance3D",true,false):
		if mesh.name!=&"SM_Plume": mesh.material_overlay=mat

func ready_for_input() -> bool: return visible and settling<0 and Time.get_ticks_msec()-opened_at>=GUARD

func pick(index: int) -> void:
	if settling>=0: return
	picked=index
	part_chosen.emit(index)
	for i in 2:
		tiles[i].add_theme_stylebox_override("normal",SKIN.style(Color("1d4152") if i==index else Color("14283a"),FREE if i==index else SKIN.EDGE))
	var id: String=run.offered[index]
	for side in 2:
		var there: String=run.part_at(side)
		var open_wing:=allowed(side)
		wings[side].disabled=not open_wing
		wings[side].focus_mode=Control.FOCUS_ALL if open_wing else Control.FOCUS_NONE
		tags[side][0].text=TXT.pick("内侧 · " if side==0 else "外侧 · ","INNER · " if side==0 else "OUTER · ")+(run.part_title(there) if there!="" else TXT.pick("空挂点","empty"))
		if not open_wing: tags[side][1].text=""
		elif there==id: tags[side][1].text=TXT.pick("已装配：强化并获得\n+35 能量，修复 2 装甲","Already fitted: gain\n+35 energy, repair 2 armor")
		elif there!="": tags[side][1].text=TXT.pick("换上「%s」\n原武装会被拆下","Swap in %s\nThe old part is removed") % run.part_title(id)
		else: tags[side][1].text=TXT.pick("装上「%s」","Mount %s") % run.part_title(id)
		tags[side][0].add_theme_color_override("font_color",tone(side) if open_wing else Color("5f7885"))
	hint.text=TXT.pick("移到内侧或外侧挂点预览，点击装上；下方可换另一件武装","Point at the inner or outer station to preview, click to mount; pick the other part below")
	if touch: hint.text=TXT.pick("按住挂点预览，松手装上；下方可换另一件武装","Hold a station to preview, release to mount; pick the other part below")
	var best: int=run.best_side(id)
	if hover<0 or not allowed(hover): wings[best].grab_focus()
	ghost_key=""
	point_at(hover if hover>=0 and allowed(hover) else best)

## A duplicate can only reinforce the wing that already carries it.
func allowed(side: int) -> bool:
	var id: String=run.offered[picked]
	return not id in run.parts or run.part_at(side)==id

func tone(side: int) -> Color:
	var there: String=run.part_at(side)
	if there=="": return FREE
	return OWNED if there==run.offered[picked] else SWAP

func point_at(side: int) -> void:
	if settling>=0 or not allowed(side): return
	hover=side
	var key:="%s-%d" % [run.offered[picked],side]
	if key==ghost_key: return
	ghost_key=key
	if is_instance_valid(ghost):
		hull_root.remove_child(ghost)
		ghost.queue_free()
	ghost=seat(run.offered[picked],side)
	coat(ghost,ghost_mat)

func confirm(side: int) -> void:
	if not ready_for_input() or not allowed(side): return
	point_at(side)
	if run.w.reduce_fx:
		wing_chosen.emit(side)
		return
	settling=side
	settle_time=0
	run.w.play_sfx("transform",-14)

func _input(event) -> void:
	if not visible: return
	var pointer: bool=event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT)
	if event is InputEventMouseMotion or event is InputEventScreenDrag:
		var over:=target_at(event.position)
		if over in wings: focus_wing(over)
		return
	if not pointer: return
	get_viewport().set_input_as_handled()
	if not ready_for_input(): return
	var target:=target_at(event.position)
	if event.pressed:
		held=target
		if target in wings: focus_wing(target)
		return
	var began:=held
	held=null
	if began==null or target==null: return
	if target in wings and began in wings: confirm(wings.find(target))
	elif target==began:
		if target in tiles: pick(tiles.find(target))
		elif target==recycle: recycled.emit()

func target_at(where: Vector2) -> Control:
	var local:=(where-stage.global_position)/stage.get_global_transform().get_scale()
	if Rect2(Vector2.ZERO,STAGE).has_point(local):
		# Side columns belong to their label; over the ship, distance from the centreline decides.
		var off:=absf(local.x-STAGE.x*.5)
		var station:=0 if local.x<STAGE.x*.27 else (1 if local.x>STAGE.x*.73 or off>split*STAGE.y/camera.size else 0)
		return wings[station] if not wings[station].disabled else null
	for item in tiles+[recycle]:
		if not item.disabled and item.get_global_rect().has_point(where): return item
	return null

func focus_wing(wing: Control) -> void:
	if not wing.has_focus(): wing.grab_focus()
	point_at(wings.find(wing))

func _process(dt: float) -> void:
	if not visible: return
	dt/=maxf(Engine.time_scale,.01)   # hit-stop may still be running when a part is caught
	clock+=dt
	var sway:=0.0 if run.w.reduce_fx else sin(clock*.9)
	camera.position=Vector3(sway*46,-118,300)
	camera.look_at(Vector3(0,-6,0),Vector3.UP)
	for side in 2:
		var goal:=0.0
		if allowed(side): goal=1.0 if side==hover else .16+.07*sin(clock*3)
		if side==settling: goal=1.9
		glow[side]=move_toward(glow[side],goal,dt*7)
	for mat in [hull_mat,ghost_mat]: mat.set_shader_parameter("clock",clock)
	hull_mat.set_shader_parameter("inner_glow",glow[0])
	hull_mat.set_shader_parameter("outer_glow",glow[1])
	hull_mat.set_shader_parameter("inner_tint",tone(0))
	hull_mat.set_shader_parameter("outer_tint",tone(1))
	if is_instance_valid(ghost) and hover>=0:
		var away:=5.0+1.5*sin(clock*3.2)
		var shine:=.55
		if settling>=0:
			settle_time+=dt
			var t:=clampf(settle_time/.18,0,1)
			away=lerpf(5.0,0.0,t*t)
			shine=lerpf(.55,2.0,t) if t<1 else maxf(0,2.0-(settle_time-.18)*8)
		ghost.spread=1.0+away*.045
		ghost.place(run.w.player.branch,run.w.player.form,1.0)
		ghost_mat.set_shader_parameter("inner_tint",tone(hover))
		ghost_mat.set_shader_parameter("inner_glow",shine)
	for rig in fitted+[ghost]:
		if is_instance_valid(rig): rig.advance(dt,run.w.reduce_fx)
	for side in 2:
		if fitted[side]: fitted[side].visible=not (side==hover and is_instance_valid(ghost))
	for i in 2:
		var holder: Node3D=tile_art[i][0].get_node_or_null("Part")
		if holder: holder.rotation=Vector3(-.35,(.6*sin(clock*1.3) if i==picked and not run.w.reduce_fx else .35),0)
	lines.queue_redraw()
	if settling>=0 and settle_time>.42:
		var side:=settling
		settling=-1
		wing_chosen.emit(side)

func draw_lines() -> void:
	for side in 2:
		if not allowed(side): continue
		var bright: bool=side==hover
		var color:=tone(side)
		color.a=.95 if bright else .4
		var edge:=Vector2(250 if side==0 else STAGE.x-250,106)
		var elbow:=Vector2(edge.x+(26 if side==0 else -26),106)
		for wing in 2:
			var at:=camera.unproject_position(spot(side,wing))
			var radius:=23.0+(1.5*sin(clock*6) if bright else 0.0)
			if wing==side: lines.draw_polyline(PackedVector2Array([edge,elbow,at+(elbow-at).normalized()*radius]),color,2.0 if bright else 1.2,true)
			for quarter in 4:
				var from:=quarter*PI/2+.28+(clock*.7 if bright and not run.w.reduce_fx else 0.0)
				lines.draw_arc(at,radius,from,from+PI/2-.56,12,color,2.6 if bright else 1.3,true)
