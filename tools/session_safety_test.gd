extends SceneTree
## Regressions for saves, modal exclusivity, input, fire cadence and surplus evolution cores.
const SAVE=preload("res://scripts/save.gd")
var failures: Array[String]=[]
var checks:=0
func _init() -> void: run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok: failures.append(label);printerr("FAIL ",label)

func fresh():
	if current_scene: current_scene.free()
	var w=load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	current_scene=w
	await process_frame
	w._on_start_pressed()
	w.get_node("Timer").stop()
	w.director.set_process(false)
	w.campaign.set_process(false)
	return w

func run() -> void:
	root.size=Vector2i(1152,648)
	# Work on a throwaway save; the real one is restored at the end.
	var path:="user://save.json"
	var original:=FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	SAVE.disabled=false
	var f:=FileAccess.open(path,FileAccess.WRITE)
	f.store_string(JSON.stringify({"high":100,"music_volume":.5,"sfx_volume":0.0}))
	f.close()

	var w=await fresh()
	check(is_equal_approx(w.music_volume,.5),"Stored music volume is restored")
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")),"Zero effects volume mutes the bus")
	check(w.music.decks[0].bus==&"Music" and w._sfx_pool[0].bus==&"SFX","Players use their own buses")

	w.score=5000
	w.omega_slain=true
	w._show_victory()
	check(w.victory_panel.visible,"Victory panel opens")
	check(int(SAVE.load_data().get("high",0))==5000,"Winning stores the high score before any button")
	w._continue_endless()
	w.score=6000
	w.game_over()
	check(w.is_new_record,"Endless death after a win still reports a new record")
	check(int(SAVE.load_data().high)==6000,"Endless score replaces the victory score")
	paused=false

	w=await fresh()
	w.omega_slain=true
	w.salvage.present("cannon")
	w._show_victory()
	await process_frame
	check(not w.victory_panel.visible,"Victory waits for an open retrofit choice")
	w._open_pause()
	check(not w.pause_panel.visible,"Pause menu cannot stack on a retrofit choice")
	w.salvage.recycle_offer()
	await process_frame
	await process_frame
	check(w.victory_panel.visible,"Victory follows once the choice closes")
	paused=false

	w=await fresh()
	w.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(w.pause_panel.visible and paused,"Losing focus pauses the run")
	w._close_pause()

	w.director.evolution_count=3
	w.health=2
	var levels: int=w.pending_level_ups
	w.director.request_evolution(19)
	check(w.health==6 and w.pending_level_ups==levels+1,"Surplus evolution cores repair and grant an upgrade")
	check(w.director.evolution_queue.is_empty(),"Surplus cores never open a fourth evolution")
	w.pending_level_ups=0

	# Cadence: average fire interval must match the stat instead of rounding up to physics ticks.
	w.player.set_physics_process(false)
	w.player.fire_cooldown=.055
	w.player.weapon="pulse"
	w.player.branch="escort"
	w.player.auxiliary=""
	w.player.fire_timer=0
	var shots:=0
	for i in 600:
		var before: float=w.player.fire_timer
		w.player._physics_process(1.0/60)
		if w.player.fire_timer>before: shots+=1
	check(absf(shots-10.0/.055)<4,"Ten seconds of fire honours the 55 ms interval (%d shots)" % shots)

	var counted: int=get_nodes_in_group("player_bullets").filter(func(b):return b._active).size()
	check(w.player.BulletScript.active_count==counted,"Live round counter matches the scene")
	w.player.position=Vector3.ZERO
	Input.parse_input_event(key(KEY_D,true))
	await process_frame
	for i in 30: w.player._physics_process(1.0/60)
	Input.parse_input_event(key(KEY_D,false))
	check(w.player.position.x>200,"Keyboard steering moves the fighter")
	var armor: int=w.health
	w.last_hurt_ms=-10000
	w.take_damage(1)
	check(w.health==armor-1 and w.hurt_overlay.hit>0 and w.player.hit_flash>0,"Damage gives visible feedback")
	current_scene.free()
	check(load("res://scripts/bullet.gd").active_count==0,"Leaving a run returns every live round")

	SAVE.disabled=true
	if original!="":
		f=FileAccess.open(path,FileAccess.WRITE);f.store_string(original);f.close()
	else: DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("SESSION_SAFETY ","OK" if failures.is_empty() else "FAILED"," checks=",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)

func key(code: Key,pressed: bool) -> InputEventKey:
	var event:=InputEventKey.new()
	event.physical_keycode=code
	event.keycode=code
	event.pressed=pressed
	return event
