extends Control
## Placar da partida, no topo da tela. Só desenha o que o main.gd manda (dicionários simples);
## não sabe nada de regra.
##
## Dois formatos:
## - duelo(): 1 contra 1 (clássico, duelo do roguelite, online). Um cartão por jogador com nome,
##   bolas do grupo dele (as encaçapadas apagam) e o placar no meio. Quem joga fica com a borda
##   amarela e a etiqueta "SUA VEZ" / "VEZ DELE" embaixo.
## - desafio(): limpar a mesa (andares do roguelite). Mundo e andar, vidas, tacadas e bolas.
## Embaixo dos dois vai uma linha de etiquetas pequenas (perks, vento, regra do mundo).

const Kit := preload("res://scripts/ui_kit.gd")
const SOLIDS := [1, 2, 3, 4, 5, 6, 7]
const STRIPES := [9, 10, 11, 12, 13, 14, 15]
const MINI := 24.0 ## Tamanho das bolinhas nos cartões.

var _root: VBoxContainer
var _pulse: Tween

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root = VBoxContainer.new()
	_root.alignment = BoxContainer.ALIGNMENT_BEGIN
	_root.add_theme_constant_override("separation", 6)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

func clear() -> void:
	if _pulse:
		_pulse.kill()
	for child in _root.get_children():
		child.queue_free()

## 1 contra 1. data = {
##   left/right: {name, color, group (0 aberta, 1 = bolas 1-7, 2 = bolas 9-15), potted: [números], active: bool},
##   balls (opcional): bolas fixas do cartão (Sinuca do Bar: as 4 do jogador); sem ela, as do grupo.
##   (as cores das bolinhas vêm do jogo em uso: estilo.gd)
##   score: [esquerda, direita], sub: texto embaixo do placar, foul: bool, tags: [{icon, color, text}] }
func duelo(data: Dictionary) -> void:
	clear()
	var row := _row(_root, 10)
	_player(row, data.left, false)
	var mid := Kit.vbox(row, 0)
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.custom_minimum_size.x = 150
	var pill := _box(mid, Kit.SHADE, Kit.INK, 14)
	var inner := Kit.vbox(pill, -4)
	var score := Kit.text(inner, "%d  ×  %d" % [data.score[0], data.score[1]], 40, Kit.YELLOW, true, 10)
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sub := Kit.text(inner, data.sub, 15, Kit.LIGHT, true, 5)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_player(row, data.right, true)
	# Etiqueta da vez embaixo do cartão de quem joga; FALTA embaixo do placar.
	var under := _row(_root, 10)
	for side in [[data.left], [data.right]]:
		var slot := Control.new()
		slot.custom_minimum_size = Vector2(280, 30) # mesma largura do cartão
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if side[0].active:
			var tag := _tag(slot, side[0].get("turn_text", "SUA VEZ"), Kit.YELLOW, Kit.INK)
			tag.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_KEEP_SIZE)
			_breathe(tag)
		under.add_child(slot)
		if side[0] == data.left:
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(150, 30)
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if data.get("foul", false):
				var foul := _tag(gap, "FALTA!", Kit.RED, Kit.LIGHT)
				foul.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_KEEP_SIZE)
			under.add_child(gap)
	_tags(data.get("tags", []))

## Limpar a mesa. data = { icon, color, world, floor: "Andar 3/8", lives, shots,
##   balls: [[número, viva], ...], tags: [...] }
func desafio(data: Dictionary) -> void:
	clear()
	var row := _row(_root, 10)
	# Mundo, andar e vidas.
	var world := _box(row, Kit.SHADE, Kit.INK, 18)
	var wrow := Kit.hbox(world, 10)
	Kit.icon(wrow, data.icon, 44, data.color)
	var wcol := Kit.vbox(wrow, -2)
	Kit.text(wcol, data.world, 20, Kit.LIGHT, true, 6)
	var line := Kit.hbox(wcol, 4)
	Kit.text(line, data.floor, 15, Kit.GRAY, true, 4)
	for i in data.lives:
		Kit.icon(line, "heart", 20)
	# Tacadas: o número grande, vermelho quando está acabando.
	var shots := _box(row, Kit.SHADE, Kit.RED if data.shots <= 2 else Kit.INK, 18)
	var scol := Kit.vbox(shots, -6)
	var s1 := Kit.text(scol, "TACADAS", 14, Kit.GRAY, true, 4)
	s1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var s2 := Kit.text(scol, str(data.shots), 38, Kit.RED if data.shots <= 2 else Kit.YELLOW, true, 10)
	s2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if data.shots <= 2:
		_breathe(shots)
	# Bolas: quantas faltam e quais (as que caíram apagam).
	var balls := _box(row, Kit.SHADE, Kit.INK, 18)
	var bcol := Kit.vbox(balls, 2)
	var left := 0
	for b in data.balls:
		if b[1]:
			left += 1
	Kit.text(bcol, "BOLAS  %d / %d" % [data.balls.size() - left, data.balls.size()], 15, Kit.GRAY, true, 4)
	var brow := Kit.hbox(bcol, 2)
	for b in data.balls:
		_mini(brow, b[0], not b[1])
	_tags(data.get("tags", []))

# ---------- Peças ----------

## Cartão de um jogador. mirror = avatar do lado direito (o adversário).
func _player(parent: Control, p: Dictionary, mirror: bool) -> PanelContainer:
	var card := _box(parent, Kit.SHADE, Kit.YELLOW if p.active else Kit.INK, 18)
	card.custom_minimum_size.x = 280
	card.modulate = Color.WHITE if p.active else Color(1, 1, 1, 0.72)
	var row := Kit.hbox(card, 10)
	var avatar := Avatar.new()
	var bare: String = p.name
	for article in ["O ", "A ", "Os ", "As "]:
		bare = bare.trim_prefix(article) # "O Boneco" -> B
	avatar.letter = bare.left(1).to_upper()
	avatar.tint = p.color
	var col := Kit.vbox(row, 2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if mirror:
		row.add_child(avatar) # depois do texto: avatar à direita
	else:
		row.add_child(avatar)
		row.move_child(avatar, 0)
	var name := Kit.text(col, p.name.to_upper(), 20, Kit.LIGHT, true, 6)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if mirror else HORIZONTAL_ALIGNMENT_LEFT
	var balls := Kit.hbox(col, 1)
	balls.alignment = BoxContainer.ALIGNMENT_END if mirror else BoxContainer.ALIGNMENT_BEGIN
	var fixed: Array = p.get("balls", [])
	if not fixed.is_empty():
		for n in fixed:
			_mini(balls, n, p.potted.has(n))
		return card
	match int(p.group):
		0:
			var open := Kit.text(balls, "mesa aberta", 15, Kit.GRAY, true, 4)
			open.custom_minimum_size.y = MINI
			open.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_:
			var group: Array = SOLIDS if int(p.group) == 1 else STRIPES
			var potted: Array = p.potted
			if group.all(func(n): return potted.has(n)):
				_mini(balls, 8, false)
				var go := Kit.text(balls, " agora a 8!", 15, Kit.YELLOW, true, 4)
				go.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			else:
				for n in group:
					_mini(balls, n, potted.has(n))
	return card

## Bolinha numerada; "gone" = já caiu (fica apagada).
func _mini(parent: Control, num: int, gone: bool) -> void:
	var ball := Kit.icon(parent, "ball", MINI, Color.TRANSPARENT, num)
	ball.custom_minimum_size = Vector2(MINI, MINI)
	if gone:
		ball.modulate = Color(1, 1, 1, 0.22)

## Linha de etiquetas pequenas embaixo do placar (perks, vento, regra do mundo).
func _tags(tags: Array) -> void:
	if tags.is_empty():
		return
	var row := _row(_root, 6)
	for t in tags:
		var chip := _box(row, Kit.SHADE, Kit.INK, 14, 3)
		var r := Kit.hbox(chip, 4)
		if t.get("icon", "") != "":
			Kit.icon(r, t.icon, 22, t.get("color", Color.TRANSPARENT))
		if t.get("text", "") != "":
			var l := Kit.text(r, t.text, 14, Kit.LIGHT, true, 4)
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func _row(parent: Control, gap: int) -> HBoxContainer:
	var row := Kit.hbox(parent, gap)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return row

## Plaquinha escura de placar: aro na cor pedida (amarelo = quem joga) e filete creme apagado.
func _box(parent: Control, fill: Color, border: Color, radius := 12, width := 4, trim := true) -> PanelContainer:
	var p := PanelContainer.new()
	var s := Kit.placa(fill, radius, Color(Kit.CREAM, 0.32) if trim else Color.TRANSPARENT, 0.0, width)
	s.rim = border
	s.gap = 3
	s.stripe_width = 1
	s.strokes = false
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 7
	s.content_margin_bottom = 7
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p

## Etiqueta de letreiro (SUA VEZ, FALTA!).
func _tag(parent: Control, value: String, fill: Color, ink: Color) -> PanelContainer:
	var p := _box(parent, fill, Kit.INK, 8, 3, false)
	p.get_theme_stylebox("panel").content_margin_top = 1
	p.get_theme_stylebox("panel").content_margin_bottom = 2
	Kit.text(p, value, 16, ink, true, 0 if ink == Kit.INK else 5)
	return p

## Pisca devagar para chamar o olho.
func _breathe(node: Control) -> void:
	if _pulse:
		_pulse.kill()
	_pulse = create_tween().set_loops()
	_pulse.tween_property(node, "modulate:a", 0.55, 0.6)
	_pulse.tween_property(node, "modulate:a", 1.0, 0.6)

## Rostinho redondo com a inicial do jogador.
class Avatar extends Control:
	var letter := "?"
	var tint := Color("4cc9f0")

	func _init() -> void:
		custom_minimum_size = Vector2(46, 46)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var kit = load("res://scripts/ui_kit.gd")
		var c := size * 0.5
		draw_circle(c, 23, kit.INK, true, -1.0, true)
		draw_circle(c, 19, tint, true, -1.0, true)
		var font: Font = kit.display()
		var w := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		var at := c + Vector2(-w * 0.5, 9)
		draw_string_outline(font, at, letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 6, kit.INK)
		draw_string(font, at, letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("fffbea"))
