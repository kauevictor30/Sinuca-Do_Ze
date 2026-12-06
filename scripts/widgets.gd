extends RefCounted
## Controles de toque estilo mesa de sinuca de celular. Funcionam igual com mouse.
## Cada um desenha a si mesmo em _draw() e conversa com o jogo só por sinais.

const INK := Color("1d1020")

## Barra de força: puxe o taco para baixo e solte para tacar. Voltar ao topo cancela.
class PowerBar extends Control:
	signal changed(power: float)
	signal released(power: float)
	var power := 0.0
	var _pulling := false

	func _init() -> void:
		custom_minimum_size = Vector2(84, 360)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_pulling = true
				_set_from(event.position.y)
			elif _pulling:
				_pulling = false
				if power > 0.03:
					released.emit(power)
				power = 0.0
				changed.emit(power)
				queue_redraw()
			accept_event()
		elif event is InputEventMouseMotion and _pulling:
			_set_from(event.position.y)
			accept_event()

	## Só desenha (força vinda do gatilho do controle; quem taca é o main).
	func display(value: float) -> void:
		power = value
		queue_redraw()

	func _set_from(y: float) -> void:
		power = clampf((y - 30.0) / (size.y - 60.0), 0.0, 1.0)
		changed.emit(power)
		queue_redraw()

	func _draw() -> void:
		var slot := Rect2(Vector2(18, 10), Vector2(size.x - 36, size.y - 20))
		draw_style_box(_box(Color("3d2a1e")), slot)
		var fill := Rect2(slot.position + Vector2(6, 6), Vector2(slot.size.x - 12, (slot.size.y - 12) * power))
		draw_rect(fill, Color("70e000").lerp(Color("ef233c"), power))
		# O taco desce junto com a força (a ponta fica embaixo do dedo).
		var tip := slot.position.y + 40.0 + (slot.size.y - 56.0) * power
		var x := size.x * 0.5
		draw_line(Vector2(x, slot.position.y + 8.0), Vector2(x, tip), Color("e9c46a"), 10.0)
		draw_line(Vector2(x, tip - 6), Vector2(x, tip), Color("3a86ff"), 10.0)
		var font := get_theme_default_font()
		draw_string(font, Vector2(0, size.y + 4), "%d%%" % roundi(power * 100) if power > 0.0 else "PUXE",
			HORIZONTAL_ALIGNMENT_CENTER, size.x, 22, Color("fff3c4"))

	func _box(color: Color) -> StyleBoxFlat:
		var s := StyleBoxFlat.new()
		s.bg_color = color
		s.set_border_width_all(4)
		s.border_color = INK
		s.set_corner_radius_all(14)
		return s

## Bola branca de efeito: um toque abre a bola grande para escolher onde o taco bate e quanto o
## taco fica inclinado (vista de lado, ao lado da bola). Bater bem embaixo ou inclinar o taco faz a
## branca pular; inclinado e de lado, ela faz curva (massé).
class SpinPad extends Control:
	signal changed(spin: Vector2)
	signal tilted(elevation: float) ## Inclinação do taco em radianos (0 = deitado).
	const MAX_TILT := 1.13 ## 65°, igual ao limite da física (physics.gd MAX_ELEVATION).
	## Até onde a sola bate sem escorregar (o cone do giz, em unidades da bolinha): em cima/lados e
	## embaixo (embaixo o alcance é maior; passou da linha, a sola cava a bola e ela pula).
	const SAFE_UP := 0.73
	const SAFE_LOW := 0.54
	var spin := Vector2.ZERO
	var elevation := 0.0
	var big := false
	var _corner: Array = []
	var _dragging_tilt := false

	func _init() -> void:
		custom_minimum_size = Vector2(110, 110)
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _ball() -> Array:
		if not big:
			return [size * 0.5, minf(size.x, size.y) * 0.45]
		var wide := size.x > size.y * 1.2 # paisagem: bola à esquerda, o taco de lado à direita
		var r := minf(size.y * 0.3, size.x * 0.17) if wide else minf(size.x, size.y) * 0.26
		return [Vector2(size.x * 0.4, size.y * 0.5) if wide else Vector2(size.x * 0.5, size.y * 0.4), r]

	## Vista de lado: [centro da bolinha, raio dela, comprimento do taco].
	func _side() -> Array:
		var ball := _ball()
		var r: float = ball[1]
		var wide := size.x > size.y * 1.2
		var at: Vector2 = ball[0] + (Vector2(r * 1.6, r * 0.45) if wide else Vector2(-r * 0.6, r * 2.3))
		return [at, r * 0.22, r * 1.1]

	func _gui_input(event: InputEvent) -> void:
		var pressed: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
		var drag: bool = event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
		if event is InputEventMouseButton and not event.pressed:
			_dragging_tilt = false
		if not pressed and not drag:
			return
		accept_event()
		if not big:
			if pressed:
				open(true)
			return
		var ball := _ball()
		var side := _side()
		var near_side: bool = event.position.distance_to(side[0]) < side[1] + side[2] * 1.3 and event.position.x > ball[0].x + ball[1] * 1.15
		if pressed:
			_dragging_tilt = near_side
		if _dragging_tilt:
			# Arraste o taco para cima: o ângulo é o da linha entre a bolinha e o dedo.
			var rel: Vector2 = event.position - side[0]
			_set_tilt(atan2(-rel.y, maxf(rel.x, 0.001)))
			return
		var rel: Vector2 = (event.position - ball[0]) / ball[1]
		if pressed and rel.length() > 1.25:
			open(false) # toque fora da bola fecha
			return
		spin = rel.limit_length(0.85)
		if spin.length() < 0.1:
			spin = Vector2.ZERO # perto do centro gruda no meio
		# Na tela o "+y" é para baixo; no jogo +y é bater em cima da bola.
		changed.emit(Vector2(spin.x, -spin.y))
		queue_redraw()

	func _set_tilt(value: float) -> void:
		value = clampf(value, 0.0, MAX_TILT)
		if value < deg_to_rad(4.0):
			value = 0.0 # perto de deitado gruda no zero
		if value != elevation:
			elevation = value
			tilted.emit(elevation)
			queue_redraw()

	func reset() -> void:
		spin = Vector2.ZERO
		elevation = 0.0
		queue_redraw()

	## Analógico do controle: empurra o ponto de batida (mesmo sentido da tela).
	func move_by(amount: Vector2) -> void:
		spin = (spin + amount).limit_length(0.85)
		changed.emit(Vector2(spin.x, -spin.y))
		queue_redraw()

	## Analógico direito do controle: + levanta o taco.
	func tilt_by(amount: float) -> void:
		_set_tilt(elevation + amount)

	## Aberta, ocupa a tela toda; fechada, volta às âncoras do canto (que acompanham o tamanho da tela).
	func open(on: bool) -> void:
		if on == big:
			return
		big = on
		var sides := [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]
		if on:
			_corner = []
			for side in sides:
				_corner.append([get_anchor(side), get_offset(side)])
			set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			move_to_front()
		else:
			for i in 4:
				set_anchor(sides[i], _corner[i][0])
				set_offset(sides[i], _corner[i][1])
		queue_redraw()

	func _draw() -> void:
		var ball := _ball()
		var c: Vector2 = ball[0]
		var r: float = ball[1]
		var font := get_theme_default_font()
		if big:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))
			draw_string(font, Vector2(0, c.y - r - 40), "ONDE O TACO BATE NA BRANCA?", HORIZONTAL_ALIGNMENT_CENTER, size.x, 30, Color("fff3c4"))
			draw_multiline_string(font, Vector2(0, c.y + r + 40),
				"em cima: segue  •  embaixo: volta  •  bem embaixo: cava e pula  •  lados: muda a tabela\n"
				+ "taco inclinado: pula a bola  •  inclinado e de lado: faz curva (massé)  •  toque fora para fechar",
				HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, -1, Color("fff3c4"))
		draw_circle(c, r + 4.0, INK)
		draw_circle(c, r, Color("fffbea"))
		if big:
			# Zona da cavada (embaixo, além do giz): a sola pega por baixo e a branca sobe.
			var low := PackedVector2Array()
			for i in 25:
				var t := PI * i / 24.0
				low.append(c + Vector2(cos(t), sin(t)) * r * 0.85)
			for i in 25:
				var t := PI - PI * i / 24.0
				low.append(c + Vector2(cos(t) * SAFE_UP, sin(t) * SAFE_LOW) * r)
			draw_colored_polygon(low, Color(0.56, 0.79, 0.9, 0.35))
			draw_string(font, c + Vector2(-r, r * 0.74), "PULO", HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 18, Color("1d5c7a"))
			# Linha do giz: dentro dela a sola não escorrega.
			var safe := PackedVector2Array()
			for i in 49:
				var t := TAU * i / 48.0
				safe.append(c + Vector2(cos(t) * SAFE_UP, sin(t) * (SAFE_LOW if sin(t) > 0.0 else SAFE_UP)) * r)
			draw_polyline(safe, Color(0, 0, 0, 0.25), 2.0, true)
		else:
			draw_arc(c, r * 0.85, 0, TAU, 48, Color(0, 0, 0, 0.12), 2.0)
		draw_line(c - Vector2(r, 0), c + Vector2(r, 0), Color(0, 0, 0, 0.12), 2.0)
		draw_line(c - Vector2(0, r), c + Vector2(0, r), Color(0, 0, 0, 0.12), 2.0)
		draw_circle(c + spin * r, r * 0.16 + 2.0, INK)
		draw_circle(c + spin * r, r * 0.16, Color("ef233c"))
		if big:
			_draw_side(font)
		elif elevation > 0.0: # fechada: lembrete pequeno de que o taco está inclinado
			var tip := c + Vector2(-r * 0.95, -r * 0.1) # para a esquerda: no canto da tela não some
			draw_line(tip, tip + Vector2(-cos(elevation), -sin(elevation)) * r * 0.9, Color("e9c46a"), 5.0)
			draw_string_outline(font, c + Vector2(-r, -r - 8), "%d°" % roundi(rad_to_deg(elevation)), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 20, 6, INK)
			draw_string(font, c + Vector2(-r, -r - 8), "%d°" % roundi(rad_to_deg(elevation)), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 20, Color("fff3c4"))

	## Vista de lado: a branca no pano e o taco com a inclinação escolhida (arraste para mudar).
	func _draw_side(font: Font) -> void:
		var side := _side()
		var at: Vector2 = side[0]
		var rb: float = side[1]
		var length: float = side[2]
		var floor_y := at.y + rb
		draw_line(Vector2(at.x - rb * 2.0, floor_y), Vector2(at.x + rb + length * 1.1, floor_y), Color("2d6a4f"), 6.0)
		# Marcas de 0°, 15°, 30°, 45° e 60°.
		for deg in [0, 15, 30, 45, 60]:
			var a := deg_to_rad(deg)
			var d := Vector2(cos(a), -sin(a))
			draw_line(at + d * (rb + length * 1.02), at + d * (rb + length * 1.1), Color("fff3c4"), 2.0)
			draw_string(font, at + d * (rb + length * 1.18) + Vector2(-12, 7), "%d°" % deg, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("fff3c4"))
		draw_circle(at, rb + 3.0, INK)
		draw_circle(at, rb, Color("fffbea"))
		var dir := Vector2(cos(elevation), -sin(elevation))
		var tip := at + dir * (rb + 3.0)
		draw_line(tip, tip + dir * length, INK, 12.0)
		draw_line(tip, tip + dir * length, Color("e9c46a"), 7.0)
		draw_line(tip, tip + dir * 8.0, Color("3a86ff"), 7.0)
		var label := "TACO DEITADO" if elevation == 0.0 else ("INCLINADO %d° — PULA" % roundi(rad_to_deg(elevation)))
		if elevation > deg_to_rad(50.0):
			label = "EM PÉ %d° — MASSÉ" % roundi(rad_to_deg(elevation))
		draw_string(font, Vector2(at.x - rb * 2.0, at.y - length * 1.2 - 20), "INCLINAÇÃO DO TACO", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("fff3c4"))
		draw_string(font, Vector2(at.x - rb * 2.0, floor_y + 28), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("8ecae6"))
		draw_string(font, Vector2(at.x - rb * 2.0, floor_y + 50), "arraste o taco", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 0.95, 0.77, 0.7))

## Roda de ajuste fino: arrastar para cima/baixo gira a mira bem devagar.
class FineWheel extends Control:
	signal turned(angle: float)
	var _offset := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(64, 300)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_offset = fposmod(_offset + event.relative.y, 24.0)
			turned.emit(event.relative.y * 0.0012)
			queue_redraw()
			accept_event()
		elif event is InputEventMouseButton:
			accept_event()

	func _draw() -> void:
		var box := StyleBoxFlat.new()
		box.bg_color = Color("6f3b18")
		box.set_border_width_all(4)
		box.border_color = INK
		box.set_corner_radius_all(14)
		draw_style_box(box, Rect2(Vector2.ZERO, size))
		var y := 10.0 + _offset
		while y < size.y - 8.0:
			draw_line(Vector2(10, y), Vector2(size.x - 10, y), Color("2b1a10"), 4.0)
			y += 24.0

## Olho do adversário (trapaça): mostra se ele está vendo a mesa.
## state: 0 = olhando (vermelho: não mexa!), 1 = distraído (verde: agora!), 2 = virando (amarelo: solte!).
class Eye extends Control:
	const COLORS := [Color("ef233c"), Color("70e000"), Color("ffd60a")]
	const WORDS := ["OLHANDO", "DISTRAÍDO", "VIRANDO!"]
	var state := 0:
		set(value):
			state = value
			queue_redraw()
	var who := "" ## Nome do adversário, embaixo do olho.
	var _time := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(130, 130)

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_time += delta
		if state == 2:
			queue_redraw() # o amarelo pisca

	func _draw() -> void:
		var font: Font = load("res://scripts/ui_kit.gd").display()
		var c := Vector2(size.x * 0.5, 50)
		var col: Color = COLORS[state]
		if state == 2 and fmod(_time, 0.3) < 0.15:
			col = col.lightened(0.5)
		draw_circle(c, 46, INK, true, -1.0, true)
		draw_circle(c, 41, col, true, -1.0, true)
		# Olho em amêndoa: branco, íris e pupila. Distraído = olhando para o lado.
		var almond := PackedVector2Array()
		for i in 24:
			var t := TAU * i / 24.0
			almond.append(c + Vector2(cos(t) * 30, sin(t) * 17 * (1.0 - 0.15 * absf(cos(t)))))
		draw_colored_polygon(almond, Color("fffbea"))
		almond.append(almond[0])
		draw_polyline(almond, INK, 4, true)
		var look := Vector2.ZERO
		match state:
			1: look = Vector2(17, -3)
			2: look = Vector2(8 + sin(_time * 20.0) * 3.0, 0)
		draw_circle(c + look, 12, Color("3a86ff") if state != 0 else Color("1d1020"), true, -1.0, true)
		draw_circle(c + look, 6, INK, true, -1.0, true)
		draw_circle(c + look + Vector2(-4, -4), 2.5, Color.WHITE, true, -1.0, true)
		var word: String = WORDS[state]
		for line in [[word, 100.0, 20], [who, 122.0, 15]]:
			if line[0] == "":
				continue
			var w := font.get_string_size(line[0], HORIZONTAL_ALIGNMENT_LEFT, -1, line[2]).x
			var at := Vector2((size.x - w) * 0.5, line[1])
			draw_string_outline(font, at, line[0], HORIZONTAL_ALIGNMENT_LEFT, -1, line[2], 7, INK)
			draw_string(font, at, line[0], HORIZONTAL_ALIGNMENT_LEFT, -1, line[2], Color("fff3c4") if line[0] == who else col.lightened(0.2))
