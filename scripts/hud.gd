extends Control
## Interface na tela: texto de status, telas de menu, janelas e os controles da partida.
## Não decide nada do jogo: mostra o que o main manda e repassa os toques por sinais.
##
## Duas camadas de menu, nunca as duas ao mesmo tempo:
## - page(): tela cheia estilo jogo de sinuca (barra no topo com voltar, título e fichas; conteúdo embaixo).
##   O bar 3D continua passando atrás, escurecido nas bordas.
## - popup()/dialog(): janela no meio com faixa de placa de bar no topo (pausa, Zé, radiola, resultados).
## Quem monta o conteúdo das telas é o menus.gd, com as peças do ui_kit.gd.

const Widgets := preload("res://scripts/widgets.gd")
const Kit := preload("res://scripts/ui_kit.gd")
const Placar := preload("res://scripts/placar.gd")
const INK := Kit.INK
## Opções de janela que significam "voltar": o O do controle e o voltar do Android apertam elas.
const BACK_WORDS := ["Voltar", "Cancelar", "Agora não", "Continuar", "Sair da sala", "Fico", "Menu principal", "Foi mal"]

signal shot(power: float)
signal power_changed(power: float)
signal spin_changed(spin: Vector2)
signal tilt_changed(elevation: float) ## Inclinação do taco (radianos): pulo e massé.
signal fine(angle: float)
signal pause_pressed
signal camera_pressed
signal cheat_pressed
signal catch_pressed
signal walk_pressed

var _pocket_bar: HBoxContainer ## Fichas no topo (dinheiro, cervejas, giz) andando pelo bar. Na partida quem fala é o placar.
var placar: Placar ## Placar da partida no topo (duelo ou desafio).
var _callout: PanelContainer ## Aviso no rodapé (bola na mão).
var _callout_label: Label
var hint: Label ## Dica de botões (do controle ou do toque) no rodapé.
var _clock: Label ## Segundos que faltam para tacar na sua vez.
var pad_mode := false ## Último toque veio do controle: menus ganham foco para o D-pad.
var power_bar: Widgets.PowerBar
var spin_pad: Widgets.SpinPad
var wheel: Widgets.FineWheel
var cam_button: Button
var cheat_button: Button ## Trapacear / Pronto (só contra adversário com personagem).
var catch_button: Button ## PEGA LADRÃO! (o adversário malandro mexeu numa bola).
var walk_button: Button ## Celular, na sua vez: "Andar" pelo bar / "Jogar" (voltar pra mesa).
var eye: Widgets.Eye ## Para onde o adversário está olhando.
var _balao: Kit.Balao ## Pitaco de quem está no bar (say()).
var _say_tween: Tween
var _pause_button: Button
var _shade: ColorRect ## Escurece o jogo atrás da janela (e segura os toques).
var _center: CenterContainer
var _panel: PanelContainer
var _ribbon: PanelContainer
var _ribbon_label: Label
var _box: VBoxContainer
var _page: Control
var _back := Callable() ## O que o "voltar" faz na tela/janela aberta agora.
var _focus_name := "" ## Botão que tinha o foco antes de redesenhar (o D-pad não "pula" pro topo).

func _ready() -> void:
	# "and_offsets": só ancorar manteria o tamanho atual (0x0) e tudo ficaria espremido num canto.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = _cartoon_theme()

	_pocket_bar = Kit.hbox(self, 12)
	_pocket_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_pocket_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pocket_bar.offset_top = 14
	_pocket_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	placar = Placar.new()
	_place(placar, Vector4(0.5, 0, 0.5, 0), Vector4(-430, 12, 430, 200))

	_callout = PanelContainer.new()
	var cs := Kit.placa(Kit.YELLOW, 12, Kit.RED, 5.0)
	cs.gap = 3
	cs.content_margin_left = 24
	cs.content_margin_right = 24
	_callout.add_theme_stylebox_override("panel", cs)
	_callout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_callout_label = Kit.text(_callout, "", 22, INK, true)
	_callout_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_callout, Vector4(0.5, 1, 0.5, 1), Vector4(-300, -118, 300, -62))
	_callout.visible = false

	hint = Label.new()
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 20)
	hint.add_theme_color_override("font_color", Kit.LIGHT)
	hint.add_theme_color_override("font_outline_color", INK)
	hint.add_theme_constant_override("outline_size", 8)
	_place(hint, Vector4(0, 1, 1, 1), Vector4(160, -44, -160, -12))

	_clock = Label.new()
	_clock.add_theme_font_size_override("font_size", 34)
	_clock.add_theme_color_override("font_outline_color", INK)
	_clock.add_theme_constant_override("outline_size", 10)
	_place(_clock, Vector4(0, 0, 0, 0), Vector4(20, 92, 140, 140))
	_clock.visible = false

	_pause_button = Kit.icon_button(self, "pause", pause_pressed.emit, Kit.CREAM, 68)
	_place(_pause_button, Vector4(0, 0, 0, 0), Vector4(16, 16, 84, 84))
	cam_button = Kit.button(self, "Câmera", camera_pressed.emit, Kit.CREAM, 24)
	_place(cam_button, Vector4(1, 0, 1, 0), Vector4(-196, 16, -16, 84))

	power_bar = Widgets.PowerBar.new()
	_place(power_bar, Vector4(0, 0.5, 0, 0.5), Vector4(16, -190, 100, 170))
	power_bar.changed.connect(power_changed.emit)
	power_bar.released.connect(shot.emit)
	wheel = Widgets.FineWheel.new()
	_place(wheel, Vector4(1, 0.5, 1, 0.5), Vector4(-84, -150, -16, 150))
	wheel.turned.connect(fine.emit)
	spin_pad = Widgets.SpinPad.new()
	_place(spin_pad, Vector4(1, 1, 1, 1), Vector4(-140, -140, -20, -20))
	spin_pad.changed.connect(spin_changed.emit)
	spin_pad.tilted.connect(tilt_changed.emit)
	cheat_button = Kit.button(self, "Trapacear", cheat_pressed.emit, Kit.RED, 24, "trapacear")
	_place(cheat_button, Vector4(0, 1, 0, 1), Vector4(16, -84, 216, -16))
	catch_button = Kit.button(self, "PEGA LADRÃO!", catch_pressed.emit, Kit.RED, 34, "pega")
	_place(catch_button, Vector4(0.5, 1, 0.5, 1), Vector4(-190, -130, 190, -40))
	catch_button.visible = false
	walk_button = Kit.button(self, "Andar", walk_pressed.emit, Kit.YELLOW, 24, "andar")
	_place(walk_button, Vector4(1, 1, 1, 1), Vector4(-340, -84, -156, -16))
	walk_button.visible = false
	eye = Widgets.Eye.new()
	_place(eye, Vector4(1, 0, 1, 0), Vector4(-150, 96, -20, 226))
	_balao = Kit.Balao.new()
	_place(_balao, Vector4(1, 0, 1, 0), Vector4(-440, 236, -100, 236))
	_balao.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_balao.visible = false

	_build_page_layer()
	_build_popup_layer()
	show_match(false)
	close()

## anchors e offsets em ordem esquerda, topo, direita, baixo.
func _place(node: Control, anchors: Vector4, offsets: Vector4) -> void:
	if node.get_parent() == null:
		add_child(node)
	node.anchor_left = anchors.x
	node.anchor_top = anchors.y
	node.anchor_right = anchors.z
	node.anchor_bottom = anchors.w
	node.offset_left = offsets.x
	node.offset_top = offsets.y
	node.offset_right = offsets.z
	node.offset_bottom = offsets.w

## Pausa e câmera aparecem durante toda a partida.
func show_match(on: bool) -> void:
	_pause_button.visible = on
	cam_button.visible = on
	placar.visible = on
	if on:
		show_pocket({})
	if not on:
		placar.clear()
		callout("")
		show_aim_controls(false)
		show_cheat(false, false)
		catch_button.visible = false
		walk_button.visible = false
		_balao.visible = false

## Pitaco: balão de fala embaixo do olho do adversário. Some sozinho (frase longa fica mais tempo).
func say(who: String, line: String) -> void:
	if line == "":
		return
	_balao.who.text = who
	_balao.line.text = line
	_balao.visible = true
	_balao.reset_size()
	_balao.pivot_offset = Vector2(_balao.size.x * _balao.tail_x, 0)
	if _say_tween:
		_say_tween.kill()
	_balao.scale = Vector2(0.6, 0.6)
	_balao.modulate.a = 0.0
	_say_tween = create_tween()
	_say_tween.tween_property(_balao, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_say_tween.parallel().tween_property(_balao, "modulate:a", 1.0, 0.12)
	_say_tween.tween_interval(2.2 + line.length() * 0.04)
	_say_tween.tween_property(_balao, "modulate:a", 0.0, 0.3)
	_say_tween.tween_callback(func(): _balao.visible = false)

## Relógio da tacada (negativo esconde). Vermelho nos últimos 10 segundos.
func show_clock(seconds: float) -> void:
	_clock.visible = seconds >= 0.0
	if _clock.visible:
		_clock.text = "%ds" % ceili(seconds)
		_clock.add_theme_color_override("font_color", Kit.RED if seconds <= 10.0 else Kit.LIGHT)

## Aviso amarelo no rodapé ("" esconde).
func callout(text: String) -> void:
	_callout_label.text = text
	_callout.visible = text != ""

## Botão de trapacear e o olho do adversário (o main liga a cada quadro, conforme a vez).
func show_cheat(button: bool, watch: bool) -> void:
	cheat_button.visible = button
	eye.visible = watch

## Força, efeito e ajuste fino só quando é a sua vez de mirar.
func show_aim_controls(on: bool) -> void:
	power_bar.visible = on
	wheel.visible = on
	spin_pad.visible = on
	if not on:
		spin_pad.open(false)

# ---------- Telas cheias ----------

func _build_page_layer() -> void:
	_page = Control.new()
	_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_page.mouse_filter = Control.MOUSE_FILTER_STOP # o toque não atravessa para o bar
	add_child(_page)

## Abre uma tela cheia e devolve a área de conteúdo para quem chamou montar.
## back: o que o "voltar" faz (seta no canto, O do controle, voltar do Android, Esc).
## pocket: fichas no canto ({"money": 100, "beers": 2, "chalk": 30}); só as chaves presentes aparecem.
## arrow = false esconde a seta (tela inicial), mas o "voltar" continua valendo.
func page(title: String, back: Callable, pocket := {}, arrow := true) -> VBoxContainer:
	var was_open := _page.visible
	_remember_focus()
	_hide_popup()
	_empty(_page)
	_back = back

	# Degradê: escuro em cima (barra) e embaixo (dock), o bar aparecendo no meio.
	var fade := TextureRect.new()
	var grad := GradientTexture2D.new()
	grad.fill_from = Vector2(0, 0)
	grad.fill_to = Vector2(0, 1)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.22, 0.6, 1.0])
	g.colors = PackedColorArray([Color(INK, 0.85), Color(INK, 0.35), Color(INK, 0.3), Color(INK, 0.85)])
	grad.gradient = g
	fade.texture = grad
	fade.stretch_mode = TextureRect.STRETCH_SCALE
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.add_child(fade)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 20)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.add_child(margin)
	var column := Kit.vbox(margin, 16)

	var top := Kit.hbox(column, 16)
	top.custom_minimum_size.y = 64
	if arrow and back.is_valid():
		Kit.icon_button(top, "back", back, Kit.CREAM, 64, "voltar")
	if title != "":
		var t := Kit.headline(top, title, 44)
		t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	Kit.spacer(top, false)
	_chips(top, pocket)

	var body := Kit.vbox(column, 16)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.visible = true
	if not was_open: # entrando na tela: aparece suave (redesenhar a mesma tela não pisca)
		_page.modulate.a = 0.0
		create_tween().tween_property(_page, "modulate:a", 1.0, 0.18)
	_settle.call_deferred(_page)
	return body

## Fichas do bolso ({"money": 100, "beers": 2, "chalk": 30}); só as chaves presentes aparecem.
func _chips(parent: Control, pocket: Dictionary) -> void:
	if pocket.has("money"):
		Kit.chip(parent, "cash", "R$ %d" % pocket.money).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if pocket.has("beers"):
		Kit.chip(parent, "beer", str(pocket.beers)).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if pocket.has("chalk"):
		Kit.chip(parent, "chalk", "%d giz" % pocket.chalk).size_flags_vertical = Control.SIZE_SHRINK_CENTER

## As mesmas fichas da tela inicial, no topo, andando pelo bar ({} esconde).
func show_pocket(pocket: Dictionary) -> void:
	_empty(_pocket_bar)
	_chips(_pocket_bar, pocket)

# ---------- Janelas ----------

func _build_popup_layer() -> void:
	_shade = ColorRect.new()
	_shade.color = Color(INK, 0.55)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_shade)
	_center = CenterContainer.new()
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_center)
	_panel = PanelContainer.new()
	_panel.custom_minimum_size.x = 480
	_center.add_child(_panel)
	var frame := VBoxContainer.new()
	frame.add_theme_constant_override("separation", 0)
	_panel.add_child(frame)
	_ribbon = PanelContainer.new()
	frame.add_child(_ribbon)
	_ribbon_label = Kit.headline(_ribbon, "", 38)
	_ribbon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 26)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 24)
	frame.add_child(margin)
	_box = Kit.vbox(margin, 12)

## Abre uma janela vazia e devolve o miolo para montar. A primeira linha do título vai na faixa
## (placa de bar); as outras viram texto no corpo. color = fundo; accent = cor da faixa.
func popup(title: String, color := Kit.CREAM, accent := Kit.RED) -> VBoxContainer:
	var was_open := _panel.visible
	_remember_focus()
	_hide_page()
	_empty(_box)
	_back = Callable()
	var lines := title.split("\n")
	_ribbon_label.text = lines[0]
	_ribbon.visible = lines[0] != ""
	var style := Kit.placa(color, 20, Kit.trim_for(color), 10.0, 5)
	style.set_content_margin_all(5) # a faixa encosta na borda
	_panel.add_theme_stylebox_override("panel", style)
	var band := Kit.box(accent, 0, 0, 0)
	band.corner_radius_top_left = 15
	band.corner_radius_top_right = 15
	band.border_width_bottom = 5
	band.content_margin_top = 12
	band.content_margin_bottom = 14
	_ribbon.add_theme_stylebox_override("panel", band)
	if lines.size() > 1:
		var rest := "\n".join(lines.slice(1)).strip_edges()
		if rest != "":
			var dark := color.get_luminance() < 0.45
			var l := Kit.text(_box, rest, 28, Kit.LIGHT if dark else INK, false, 6 if dark else 0)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size.x = 420
	_shade.visible = true
	_panel.visible = true
	if not was_open: # a janela "pula" na tela, como placa caindo no lugar
		_panel.scale = Vector2(0.85, 0.85)
		_panel.modulate.a = 0.0
		_pop_in.call_deferred()
	_settle.call_deferred(_box)
	return _box

## Janelas montadas fora do dialog() dizem aqui o que o "voltar" faz.
func set_back(action: Callable) -> void:
	_back = action

func _pop_in() -> void:
	_panel.pivot_offset = _panel.size * 0.5
	var tw := create_tween().set_parallel()
	tw.tween_property(_panel, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_panel, "modulate:a", 1.0, 0.12)

## Janela com título e uma lista de [texto, ação].
## Uma opção que seja lista de [texto, ação] vira uma linha de botões lado a lado.
## Uma opção [texto, ação, cor] pinta o botão. Opções de "voltar" (BACK_WORDS) saem em creme
## e viram o voltar da janela.
func dialog(title: String, options: Array, accent := Kit.RED) -> void:
	popup(title, Kit.CREAM, accent)
	for option in options:
		if option[0] is Array:
			var row := Kit.hbox(_box, 10)
			for pair in option:
				_option(row, pair).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			_option(_box, option)

func _option(parent: Control, option: Array) -> Button:
	var text: String = option[0]
	var is_back := BACK_WORDS.any(func(w): return text.begins_with(w))
	var color: Color = option[2] if option.size() > 2 else (Kit.CREAM if is_back else Kit.YELLOW)
	var b := Kit.button(parent, text, option[1], color, 26)
	if is_back and not _back.is_valid():
		_back = option[1]
	return b

## Janela com campo de texto (ex.: código da sala).
func ask(title: String, placeholder: String, ok_text: String, on_ok: Callable, on_back: Callable) -> void:
	popup(title)
	var field := LineEdit.new()
	field.placeholder_text = placeholder
	field.custom_minimum_size = Vector2(400, 72)
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.add_theme_font_size_override("font_size", 38)
	field.text_submitted.connect(func(text): on_ok.call(text))
	_box.add_child(field)
	var row := Kit.hbox(_box, 10)
	Kit.button(row, "Voltar", on_back, Kit.CREAM).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Kit.button(row, ok_text, func(): on_ok.call(field.text), Kit.FELT).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_back = on_back
	field.grab_focus.call_deferred()

# ---------- Abrir, fechar, foco e voltar ----------

func close() -> void:
	_hide_page()
	_hide_popup()
	_back = Callable()

func _hide_page() -> void:
	_page.visible = false

func _hide_popup() -> void:
	_panel.visible = false
	_shade.visible = false

func is_open() -> bool:
	return _panel.visible or _page.visible

## O do controle / voltar do Android / Esc: faz o "voltar" da tela aberta, se ela tiver um.
func press_back() -> bool:
	if not is_open() or not _back.is_valid():
		return false
	_back.call()
	return true

## Dá foco ao primeiro item da tela (o D-pad anda a partir dele e o X aperta).
## Um item marcado com meta "first" ganha a vez (ex.: o primeiro modo de jogo, e não a seta de voltar).
func focus_first() -> void:
	var root := _active()
	if root == null:
		return
	var items := _focusables(root)
	for c in items:
		if c.has_meta("first"):
			c.grab_focus.call_deferred()
			return
	if not items.is_empty():
		items[0].grab_focus.call_deferred()

func _active() -> Control:
	if _page.visible:
		return _page
	if _panel.visible:
		return _box
	return null

func _focusables(root: Control) -> Array:
	return root.find_children("*", "Control", true, false).filter(func(c: Control):
		return c.focus_mode != Control.FOCUS_NONE and c.is_visible_in_tree() and not c.is_queued_for_deletion())

func _remember_focus() -> void:
	var f := get_viewport().gui_get_focus_owner()
	_focus_name = str(f.name) if f and is_ancestor_of(f) else ""

## Depois de montar: no controle, devolve o foco ao mesmo botão (pelo nome) ou ao primeiro.
func _settle(root: Control) -> void:
	if not pad_mode or not root.is_visible_in_tree():
		return
	if _focus_name != "":
		var again := root.find_child(_focus_name, true, false)
		if again is Control and again.focus_mode != Control.FOCUS_NONE:
			again.grab_focus()
			return
	focus_first()

## Tira os filhos já (e não só no fim do quadro): os nomes ficam livres para a tela nova.
func _empty(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

func button(parent: Control, text: String, action: Callable) -> Button:
	return Kit.button(parent, text, action)

## Tema base: botões amarelos de boteco, fonte de letreiro e moldura vermelha no foco do controle.
func _cartoon_theme() -> Theme:
	var t := Theme.new()
	t.default_font = Kit.display()
	t.default_font_size = 26
	t.set_stylebox("normal", "Button", Kit.placa(Kit.YELLOW, 14, Kit.RED))
	t.set_stylebox("hover", "Button", Kit.placa(Kit.YELLOW.lightened(0.12), 14, Kit.RED, 7.0))
	t.set_stylebox("pressed", "Button", Kit.placa(Kit.YELLOW.darkened(0.1), 14, Kit.RED, 1.0))
	# Com o D-pad é o foco que mostra onde você está: moldura vermelha grossa por cima.
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.set_border_width_all(6)
	focus.border_color = Kit.RED
	focus.set_corner_radius_all(16)
	focus.set_expand_margin_all(4)
	for type in ["Button", "HSlider", "LineEdit"]:
		t.set_stylebox("focus", type, focus)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(state, "Button", INK)
	t.set_color("font_color", "Label", INK)
	t.set_stylebox("normal", "LineEdit", Kit.box(Kit.PAPER, 12, 4, 0))
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("font_placeholder_color", "LineEdit", Color(INK, 0.35))
	t.set_color("caret_color", "LineEdit", INK)
	return t
