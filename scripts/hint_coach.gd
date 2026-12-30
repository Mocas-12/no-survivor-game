extends PanelContainer
## One-time, non-blocking tips. Each appears the first time its situation comes up and is then remembered.
const SAVE=preload("res://scripts/save.gd")
const TXT=preload("res://scripts/module_readout.gd")
var w: Node
var seen: Dictionary={}
var pending: Array[String]=[]
var showing:=""
var left:=0.0
var gap:=0.0
var label: Label
var tick:=0.0

func setup(world: Node) -> void:
	w=world
	name="HintCoach"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	process_mode=Node.PROCESS_MODE_ALWAYS
	seen=SAVE.load_data().get("hints",{}).duplicate()
	add_theme_stylebox_override("panel",preload("res://scripts/visual_ui.gd").style(Color(.05,.11,.17,.88),Color("e7bf78"),10))
	label=Label.new()
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size",22 if w.layout.touch else 17)
	label.add_theme_color_override("font_color",Color("f3e3c3"))
	add_child(label)
	hide()

func text(id: String) -> String:
	var touch: bool=w.layout.touch
	match id:
		"move": return TXT.pick("左半屏拖动驾驶，火力自动","Drag on the left half to fly; guns are automatic") if touch else TXT.pick("移动鼠标或按 WASD 驾驶，火力自动","Move the mouse or press WASD; guns are automatic")
		"gems": return TXT.pick("靠近蓝色晶体吸取经验，升级时选一个模块","Fly near crystals for experience; each level offers a module")
		"element": return TXT.pick("再装一种元素，主炮命中就会触发反应","Add a second element and main-gun hits will react")
		"carrier": return TXT.pick("击破标着“可抢装”的运输舰，靠近掉落物回收武器","Destroy the ship marked SALVAGE, then collect its weapon")
		"burst": return TXT.pick("能量满了！点右下角按钮释放爆发","Energy full! Tap the lower-right button to burst") if touch else TXT.pick("能量满了！按空格释放四秒爆发","Energy full! Press Space for a four-second burst")
		"parts": return TXT.pick("敌舰武器已装上机翼。右下角可以切换爆发方案","Hardware mounted. Change your burst plan at lower right")
		"core": return TXT.pick("靠近金色核心，选择进化方向","Fly to the golden core and choose an evolution")
		"boss": return TXT.pick("Boss 变形时不会开火，抓紧输出","Bosses hold fire while they transform. Press the attack")
		"rule": return TXT.pick("规则改造会改变打法，最多同时装两个","Rule mods change how you fight; two fit at once")
	return ""

func offer(id: String) -> void:
	if seen.has(id) or pending.has(id) or showing==id: return
	pending.append(id)

func finish() -> void:
	if showing=="": return
	showing=""
	gap=1.2
	var tween:=create_tween()
	tween.tween_property(self,"modulate:a",0.0,.25)
	tween.tween_callback(hide)

func watch() -> void:
	if w.run_time>1.0: offer("move")
	if w.xp>0: offer("gems")
	if w.player.element!="normal" and w.player.catalyst=="": offer("element")
	if w.salvage.energy>=100 and w.run_time>8: offer("burst")
	if not w.salvage.parts.is_empty(): offer("parts")
	if not w.player.rule_slots.is_empty(): offer("rule")
	if w.boss_active and w.boss_bar.visible: offer("boss")
	for mob in get_tree().get_nodes_in_group("mobs"):
		if mob.has_meta("salvage_carrier") and not mob.dead: offer("carrier")
	if get_tree().get_first_node_in_group("evolution_cores"): offer("core")

func _process(dt: float) -> void:
	# Menus own the screen: the tip steps aside and its clock waits.
	if get_tree().paused or w.start_panel.visible or w.dying:
		hide()
		return
	if showing!="" and not visible: show()
	tick-=dt
	if tick<=0:
		tick=.25
		watch()
	# A tip ends early once the player has clearly done what it says.
	if showing=="burst" and w.salvage.burst_left>0: finish()
	if showing=="carrier" and w.salvage.collected>0: finish()
	if showing!="":
		left-=dt
		if left<=0: finish()
		return
	gap-=dt
	if pending.is_empty() or gap>0: return
	# Urgent tips jump ahead of general ones that queued earlier.
	for urgent in ["boss","core","burst","carrier"]:
		if urgent in pending:
			pending.erase(urgent)
			pending.push_front(urgent)
			break
	showing=pending.pop_front()
	seen[showing]=true
	SAVE.save_data({"hints":seen})
	label.text=text(showing)
	left=5.5
	reset_size()
	var view: Vector2=get_viewport().get_visible_rect().size
	position=Vector2((view.x-get_combined_minimum_size().x)*.5,view.y-(96 if w.layout.touch else 74))
	modulate.a=0
	show()
	create_tween().tween_property(self,"modulate:a",1.0,.25)
