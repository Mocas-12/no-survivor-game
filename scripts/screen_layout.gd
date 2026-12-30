extends Node
## Keeps the 1152x648 HUD attached to the real screen edges, enlarges it for touch
## and fades the parts a fighter is currently flying behind.
const BASE:=Vector2(1152,648)
var w: Node
var items: Array=[]
var margin:=0.0
var fade_groups: Array=[]
var touch:=DisplayServer.is_touchscreen_available()

func setup(world: Node) -> void:
	w=world
	name="ScreenLayout"
	process_mode=Node.PROCESS_MODE_ALWAYS
	if touch: enlarge()
	var ui: Node=w.get_node("UI")
	for key in ["ScorePanel","ScoreLabel","LevelLabel","AbilityChip","BuffBar"]: pin(ui.get_node(key),0,0)
	pin(w.salvage.hud,0,0)
	for node in [w.warning_label,w.ability_label,w.director.overlay_label,w.campaign.status,w.salvage.event_label]: pin(node,.5,0)
	pin(w.pause_button,1,0)
	pin(w.salvage.burst_button,1,1)
	pin(w.salvage.source_button,1,1)
	pin(w.director.panel,.5,.5)
	pin(w.director.archive_panel,.5,.5)
	pin(w.director.discovery_label,.5,.5)
	pin(w.game_over_panel.get_node("FirepowerBoard"),.5,.5)
	pin(w.victory_panel.get_node("FirepowerBoard"),.5,.5)
	for child in w.start_panel.get_children():
		if child.name!="HangarArt": pin(child,1.0 if child.name=="LanguageButton" else 0.0,0.0 if child.name=="LanguageButton" else .5)
	fade_groups=[
		[Rect2(-576,120,330,210),[ui.get_node("ScorePanel"),w.score_label,w.level_label,w.ability_chip,w.buff_bar,w.salvage.hud]],
		[Rect2(380,-324,200,150),[w.salvage.burst_button,w.salvage.source_button]]]
	get_viewport().size_changed.connect(apply)
	apply()

func pin(node: Control,x: float,y: float) -> void:
	items.append([node,node.position,x,y])

## Phones show the canvas at roughly half size, so small print needs its own scale.
func enlarge() -> void:
	for entry in [[w.salvage.hud,19],[w.campaign.status,20],[w.salvage.event_label,20],[w.director.overlay_label,18],[w.ability_label,27],[w.salvage.source_button,17],[w.salvage.burst_button,24],[w.pause_button,24]]:
		entry[0].add_theme_font_size_override("font_size",entry[1])
	w.salvage.hud.size=Vector2(420,90)
	w.pause_button.position=Vector2(1012,84)
	w.pause_button.size=Vector2(124,64)
	w.salvage.burst_button.position=Vector2(918,474)
	w.salvage.burst_button.size=Vector2(214,100)
	w.salvage.source_button.position=Vector2(918,582)
	w.salvage.source_button.size=Vector2(214,46)

func apply() -> void:
	var extra: Vector2=(get_viewport().get_visible_rect().size-BASE).max(Vector2.ZERO)
	margin=notch()
	for item in items:
		if not is_instance_valid(item[0]): continue
		var side: float=margin*(1.0-item[2]*2.0)
		item[0].position=item[1]+Vector2(extra.x*item[2]+side,extra.y*item[3])
	var hud: Control=w.get_node("UI/CombatHUD")
	hud.centre=extra.x*.5
	hud.right=extra.x-margin
	hud.queue_redraw()

## Notch or rounded-corner inset, converted from CSS pixels to canvas units.
func notch() -> float:
	if not OS.has_feature("web"): return 0.0
	var value=JavaScriptBridge.eval("(function(){var d=document.createElement('div');d.style.cssText='position:fixed;visibility:hidden;padding-left:env(safe-area-inset-left);padding-right:env(safe-area-inset-right)';document.body.appendChild(d);var s=getComputedStyle(d),v=Math.max(parseFloat(s.paddingLeft)||0,parseFloat(s.paddingRight)||0)/Math.max(1,window.innerWidth);d.remove();return v;})()",true)
	return clampf(float(value) if value!=null else 0.0,0,.1)*get_viewport().get_visible_rect().size.x

func _process(dt: float) -> void:
	if get_tree().paused: return
	var here:=Vector2(w.player.position.x,w.player.position.y)
	for group in fade_groups:
		var area: Rect2=group[0]
		var goal:=.32 if area.has_point(here) else 1.0
		for node in group[1]: node.modulate.a=move_toward(node.modulate.a,goal,dt*4)
