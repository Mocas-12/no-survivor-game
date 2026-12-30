extends Node
## Crossfades between the act themes and the boss theme; ducks while a menu holds the game.
const TRACKS={
	"act1":preload("res://assets/sounds/music/act1.ogg"),
	"act2":preload("res://assets/sounds/music/act2.ogg"),
	"act3":preload("res://assets/sounds/music/act3.ogg"),
	"boss":preload("res://assets/sounds/music/boss.ogg")}
const LEVEL:=-7.0
var w: Node
var decks: Array[AudioStreamPlayer]=[]
var live:=0
var current:=""
var fades: Array[float]=[0.0,0.0]
var duck:=1.0
var queue: Array=[]

func _ready() -> void:
	w=get_parent()
	process_mode=Node.PROCESS_MODE_ALWAYS
	for i in 2:
		var deck:=AudioStreamPlayer.new()
		deck.bus=&"Music"
		deck.volume_db=-60
		add_child(deck)
		decks.append(deck)
	# Web builds hand whole samples to the browser. Register them on the title screen, one per
	# half second, so the boss theme never decodes in the middle of a fight.
	if OS.has_feature("web"):
		for id in TRACKS: queue.append(id)
		warm()
	change("act1")

func warm() -> void:
	while not queue.is_empty() and is_inside_tree():
		await get_tree().create_timer(.5,true,false,true).timeout
		if not is_inside_tree(): return
		var stream: AudioStream=TRACKS[queue.pop_front()]
		if not AudioServer.is_stream_registered_as_sample(stream): AudioServer.register_stream_as_sample(stream)

func wanted() -> String:
	if w.boss_active: return "boss"
	return "act%d" % (clampi(w.campaign.act if w.campaign else 0,0,2)+1)

func change(id: String) -> void:
	if id==current: return
	current=id
	live=1-live
	decks[live].stream=TRACKS[id]
	decks[live].play()

## Browsers only unlock audio after a gesture; restart the audible deck from the start button.
func unlock() -> void:
	decks[live].play()

func _process(dt: float) -> void:
	dt=minf(dt,.1)
	if not w.start_panel.visible and not w.dying: change(wanted())
	var menu: bool=get_tree().paused and not w.start_panel.visible
	duck=move_toward(duck,.45 if menu or w.dying else 1.0,dt*1.8)
	for i in 2:
		fades[i]=move_toward(fades[i],1.0 if i==live else 0.0,dt/(.9 if current=="boss" else 1.8))
		if fades[i]<=0.0 and decks[i].playing and i!=live: decks[i].stop()
		decks[i].volume_db=LEVEL+linear_to_db(maxf(sin(fades[i]*PI/2)*duck,.001))
