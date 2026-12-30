extends RefCounted
## Volume sliders in the pause menu and the language switch on the title screen.
const TXT=preload("res://scripts/module_readout.gd")
const I18N=preload("res://scripts/i18n.gd")

static func install(w: Node) -> void:
	var box: VBoxContainer=w.get_node("UI/PausePanel/Box")
	box.add_theme_constant_override("separation",8)
	box.offset_top=-136
	box.offset_bottom=218
	for child in box.get_children(): child.custom_minimum_size.y=44
	w.get_node("UI/PausePanel/Title").offset_top=-204
	w.get_node("UI/PausePanel/Title").offset_bottom=-150
	var at:=2
	for entry in [["music",TXT.pick("音乐","Music"),w.music_volume],["sfx",TXT.pick("音效","Effects"),w.sfx_volume]]:
		var row:=HBoxContainer.new()
		row.name="Volume_"+entry[0]
		row.custom_minimum_size=Vector2(280,34)
		row.add_theme_constant_override("separation",12)
		var label:=Label.new()
		label.text=entry[1]
		label.custom_minimum_size.x=64
		label.add_theme_font_size_override("font_size",17)
		label.add_theme_color_override("font_color",Color("b3c8d4"))
		row.add_child(label)
		var slider:=HSlider.new()
		slider.name="Slider"
		slider.min_value=0
		slider.max_value=1
		slider.step=.05
		slider.value=entry[2]
		slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		slider.custom_minimum_size.y=28
		style(slider)
		row.add_child(slider)
		var value:=Label.new()
		value.custom_minimum_size.x=44
		value.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		value.text="%d%%" % roundi(entry[2]*100)
		value.add_theme_font_size_override("font_size",15)
		row.add_child(value)
		var kind: String=entry[0]
		slider.value_changed.connect(func(v: float):
			value.text="%d%%" % roundi(v*100)
			w.set_volume(kind,v)
			w.save_volumes()
			if kind=="sfx": w.play_sfx("pickup",-8,.02))
		# The project disables touch-to-mouse emulation, so sliders need their own touch path.
		slider.gui_input.connect(func(event: InputEvent):
			if event is InputEventScreenDrag or (event is InputEventScreenTouch and event.pressed):
				slider.ratio=clampf(event.position.x/slider.size.x,0,1)
				slider.accept_event())
		box.add_child(row)
		box.move_child(row,at)
		at+=1
	var lang:=Button.new()
	lang.name="LanguageButton"
	lang.text="EN" if I18N.lang()=="zh" else "中文"
	lang.theme=preload("res://scripts/visual_ui.gd").theme()
	lang.add_theme_font_size_override("font_size",15)
	lang.position=Vector2(1050,24)
	lang.size=Vector2(78,38)
	w.start_panel.add_child(lang)
	lang.pressed.connect(func():
		I18N.choose("en" if I18N.lang()=="zh" else "zh")
		w.get_tree().paused=false
		w.get_tree().reload_current_scene())
	w.director.touch_buttons.append(lang)

static func style(slider: HSlider) -> void:
	var rail:=StyleBoxFlat.new()
	rail.bg_color=Color("263847")
	rail.set_corner_radius_all(3)
	rail.content_margin_top=3
	rail.content_margin_bottom=3
	var fill: StyleBoxFlat=rail.duplicate()
	fill.bg_color=Color("6ee5ed")
	slider.add_theme_stylebox_override("slider",rail)
	slider.add_theme_stylebox_override("grabber_area",fill)
	slider.add_theme_stylebox_override("grabber_area_highlight",fill)
