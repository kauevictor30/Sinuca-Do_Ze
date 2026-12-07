extends RefCounted
## Kit visual do jogo: cores, fontes e peças prontas (botão, cartão, ficha, ícones desenhados).
## Toda tela e janela monta a interface com estas peças, então o jogo inteiro fala a mesma "língua":
## placa de boteco pintada à mão (o trabalho do abridor de letras): tinta de esmalte chapada,
## filete fino por dentro com pingo nos cantos, letra cheia com sombra projetada.

## Paleta do design system "Bar do Zé" (o cartaz do bar): amarelo, vermelhão e preto 100%.
const INK := Color("000000") ## Preto do cartaz.
const CREAM := Color("ffe46b") ## Painel: um tom acima do amarelo.
const PAPER := Color("fff8e1") ## Cal: branco de parede caiada.
const LIGHT := Color("fff8e1") ## Texto claro (sobre fundo escuro ou sobre o vermelho).
const YELLOW := Color("ffd107") ## Amarelo do Zé.
const ORANGE := Color("e2711d")
const RED := Color("d71011") ## Vermelhão do Zé.
const RED_DARK := Color("a80c0d")
const FELT := Color("2f7d43") ## Verde-bandeira apagado.
const FELT_DARK := Color("1d5530")
const WOOD := Color("7f4f24")
const WOOD_DARK := Color("4a2c14")
const BLUE := Color("1f5a96") ## Azul-anil.
const PURPLE := Color("6d3a8c")
const SKY := Color("4f9fc4")
const GRAY := Color("a8a294")
const SHADE := Color(0, 0, 0, 0.84) ## INK translúcido: fichas e barras sobre o 3D.
## Cores e nomes das bolas: ficam em estilo.gd (sinuca de boteco ou bilhar).
const Estilo := preload("res://scripts/estilo.gd")

static var _display: Font
static var _script: Font

## Letra do cartaz do Bar do Zé (Ga Maamli, licença OFL em fonts/): botões, números e o texto do jogo.
## Alfa Slab One cobre o que faltar nela.
static func display() -> Font:
	if _display == null:
		_display = _font("res://fonts/GaMaamli-Regular.ttf", "res://fonts/AlfaSlabOne-Regular.woff2")
	return _display

## Títulos e o nome do jogo: a mesma Ga Maamli, com Shrikhand de reserva.
static func script_font() -> Font:
	if _script == null:
		_script = _font("res://fonts/GaMaamli-Regular.ttf", "res://fonts/Shrikhand-Regular.woff2")
	return _script

## Se o arquivo faltar, usa a reserva e depois a fonte padrão do Godot; símbolos que nenhuma
## das duas tem (✓) vêm da padrão.
static func _font(path: String, reserve := "") -> Font:
	var chain: Array[Font] = []
	for p in [path, reserve]:
		if p != "" and ResourceLoader.exists(p):
			chain.append(load(p))
	if chain.is_empty():
		return ThemeDB.fallback_font
	var f: FontFile = chain[0].duplicate()
	f.fallbacks = chain.slice(1) + [ThemeDB.fallback_font]
	return f

## Cor escura (pede letra clara por cima)?
static func is_dark(color: Color) -> bool:
	return color.get_luminance() < 0.45

## Cor do filete de uma placa: vermelho sobre fundo claro, creme sobre fundo escuro.
static func trim_for(color: Color) -> Color:
	if is_dark(color):
		return Color(CREAM, 0.85)
	return RED if color.get_luminance() > 0.6 else Color(INK, 0.55)

# ---------- Estilos ----------

## Caixa simples de cartum (cor chapada, contorno e sombra dura). Peças que precisam mexer
## em cantos e bordas um a um (faixas, abas) usam esta; o resto usa placa().
static func box(color: Color, radius := 16, border := 4, shadow := 5) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_border_width_all(border)
	s.border_color = INK
	s.set_corner_radius_all(radius)
	s.anti_aliasing = true
	if shadow > 0:
		s.shadow_color = Color(0, 0, 0, 0.45)
		s.shadow_size = 1
		s.shadow_offset = Vector2(0, shadow)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s

## Placa pintada (ver a classe Placa lá embaixo). trim = cor do filete (transparente: sem filete).
static func placa(color: Color, radius := 14, trim := Color.TRANSPARENT, shadow := 5.0, rim := 4) -> Placa:
	var s := Placa.new()
	s.fill = color
	s.radius = radius
	s.stripe = trim
	s.shadow = shadow
	s.rim_width = rim
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s

## Pinta um botão inteiro (normal, passando o mouse, apertado, desligado) a partir de uma cor.
## Apertado: a sombra encolhe e o texto desce, parece que a placa afundou na parede.
static func paint(b: Control, color: Color, radius := 14) -> void:
	var trim := trim_for(color)
	b.add_theme_stylebox_override("normal", placa(color, radius, trim))
	b.add_theme_stylebox_override("hover", placa(color.lightened(0.12), radius, trim, 7.0))
	var pressed := placa(color.darkened(0.1), radius, trim, 1.0)
	pressed.content_margin_top += 3
	pressed.content_margin_bottom -= 3
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_stylebox_override("disabled", placa(color.lerp(Color("7d7466"), 0.65), radius, Color.TRANSPARENT, 1.0))
	var dark := is_dark(color)
	var ink := LIGHT if dark else INK
	if b is SignButton:
		b.ink = ink
		# letra clara: sombra preta; letra escura: sombra na cor do fundo, mais escura (como o pintor faz)
		b.shade = INK if dark else Color(color.darkened(0.55), 0.6)
		b.queue_redraw()
		return
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, ink)
	b.add_theme_color_override("font_disabled_color", Color(ink, 0.55))
	b.add_theme_color_override("font_outline_color", INK)
	b.add_theme_constant_override("outline_size", 8 if dark else 0)

# ---------- Peças ----------

## Botão de cartum. id vira o nome do nó: com ele a tela sabe devolver o foco do controle
## ao mesmo botão depois de se redesenhar (ex.: apertar "+5" várias vezes seguidas).
static func button(parent: Node, text: String, action: Callable, color := YELLOW, font_size := 26, id := "") -> Button:
	var b := SignButton.new()
	b.text = text
	b.name = _node_name(id if id != "" else text)
	b.custom_minimum_size = Vector2(64, 58)
	b.add_theme_font_override("font", display())
	b.add_theme_font_size_override("font_size", font_size)
	paint(b, color)
	if action.is_valid():
		b.pressed.connect(action)
	parent.add_child(b)
	return b

## Botão só com ícone (voltar, ±, play...). Quadrado.
static func icon_button(parent: Node, kind: String, action: Callable, color := YELLOW, side := 64, id := "") -> Button:
	var b := button(parent, "", action, color, 20, id if id != "" else "icon_" + kind)
	b.custom_minimum_size = Vector2(side, side)
	var ico := icon(b, kind, side * 0.62)
	ico.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	return b

static func text(parent: Node, value: String, size := 24, color := INK, letreiro := false, outline := 0) -> Label:
	var l := Label.new()
	l.text = value
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if letreiro:
		l.add_theme_font_override("font", display())
	if outline > 0:
		l.add_theme_color_override("font_outline_color", INK)
		l.add_theme_constant_override("outline_size", outline)
		if letreiro: # letra de placa com contorno ganha a sombra projetada, igual letreiro pintado
			shadow(l, outline)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

## Sombra projetada da letra (a "sombra" do abridor de letras): um degrau escuro para baixo e à direita.
static func shadow(l: Label, outline := 6, color := INK) -> void:
	var step := maxi(2, outline / 2 + 1)
	l.add_theme_color_override("font_shadow_color", color)
	l.add_theme_constant_override("shadow_offset_x", step - 1)
	l.add_theme_constant_override("shadow_offset_y", step)
	l.add_theme_constant_override("shadow_outline_size", outline)

## Título de letreiro: cursiva de placa, amarela, com contorno e sombra projetada.
static func headline(parent: Node, value: String, size := 44, color := YELLOW) -> Label:
	var l := text(parent, value, size, color, true, maxi(6, size / 6))
	l.add_theme_font_override("font", script_font())
	return l

static func panel(parent: Node, color := CREAM, radius := 18, margin := 20) -> PanelContainer:
	var p := PanelContainer.new()
	var s := placa(color, radius, trim_for(color), 6.0)
	s.set_content_margin_all(margin)
	p.add_theme_stylebox_override("panel", s)
	parent.add_child(p)
	return p

static func vbox(parent: Node, gap := 10) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	parent.add_child(v)
	return v

static func hbox(parent: Node, gap := 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	parent.add_child(h)
	return h

static func spacer(parent: Node, vertical := true) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if vertical:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	else:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(c)
	return c

## Ficha de dinheiro/cerveja/giz: pílula escura com ícone e valor (fica em cima do 3D).
static func chip(parent: Node, kind: String, value: String) -> PanelContainer:
	var p := PanelContainer.new()
	var s := placa(SHADE, 10, Color(CREAM, 0.45), 0.0, 3)
	s.gap = 3
	s.stripe_width = 1
	s.strokes = false
	s.content_margin_left = 10
	s.content_margin_right = 18
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	var row := hbox(p, 8)
	icon(row, kind, 34)
	var l := text(row, value, 24, LIGHT, true, 6)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return p

## Cartão clicável (modo de jogo, bot, perk, sala...): o cartão inteiro é um botão
## e o conteúdo vai num VBox por cima que não rouba o toque. Devolve [botão, conteúdo].
static func card(parent: Node, action: Callable, color := CREAM, min_size := Vector2(240, 300), id := "") -> Array:
	var b := Button.new()
	b.name = _node_name(id) if id != "" else "card"
	b.custom_minimum_size = min_size
	var trim := trim_for(color)
	b.add_theme_stylebox_override("normal", placa(color, 18, trim, 7.0, 5))
	b.add_theme_stylebox_override("hover", placa(color.lightened(0.12), 18, trim, 10.0, 5))
	b.add_theme_stylebox_override("pressed", placa(color.darkened(0.08), 18, trim, 2.0, 5))
	b.add_theme_stylebox_override("hover_pressed", placa(color.darkened(0.08), 18, trim, 2.0, 5))
	b.add_theme_stylebox_override("disabled", placa(color.lerp(Color("7d7466"), 0.5), 18, Color.TRANSPARENT, 2.0, 5))
	if action.is_valid():
		b.pressed.connect(action)
	parent.add_child(b)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 17) # por dentro do filete
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(m)
	var v := vbox(m, 8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Button não é container: sozinho ele não cresce com o conteúdo, e texto grande vazaria do cartão.
	# Então o cartão acompanha o mínimo do conteúdo (sem nunca ficar menor que min_size).
	var fit := func():
		var need := m.get_combined_minimum_size()
		b.custom_minimum_size = Vector2(maxf(min_size.x, need.x), maxf(min_size.y, need.y))
	m.minimum_size_changed.connect(fit)
	fit.call()
	return [b, v]

## Faixa colorida dentro do cartão (cabeçalho com ícone grande).
static func banner(parent: Node, color: Color, height := 120.0) -> PanelContainer:
	var p := PanelContainer.new()
	var s := placa(color, 12, trim_for(color), 0.0)
	p.add_theme_stylebox_override("panel", s)
	p.custom_minimum_size.y = height
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p

static func icon(parent: Node, kind: String, side := 48.0, color := Color.TRANSPARENT, num := -1) -> Icon:
	var i := Icon.new()
	i.kind = kind
	i.tint = color
	i.num = num
	i.custom_minimum_size = Vector2(side, side)
	i.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	i.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(i)
	return i

## Barra deslizante de cartum (volume etc.). on_change recebe 0..1.
static func slider(parent: Node, value: float, on_change: Callable, id := "slider") -> HSlider:
	var s := HSlider.new()
	s.name = _node_name(id)
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = value
	s.custom_minimum_size = Vector2(260, 48)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var track := box(WOOD_DARK, 10, 3, 0)
	track.content_margin_top = 7
	track.content_margin_bottom = 7
	s.add_theme_stylebox_override("slider", track)
	var fill := box(YELLOW, 10, 3, 0)
	fill.content_margin_top = 7
	fill.content_margin_bottom = 7
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)
	s.add_theme_icon_override("grabber", _knob(Color("fffbea")))
	s.add_theme_icon_override("grabber_highlight", _knob(Color("ffd166")))
	s.value_changed.connect(on_change)
	parent.add_child(s)
	return s

static var _knobs := {}

## Pegador redondo da barra (uma bolinha com contorno), desenhado em pixels uma vez só.
static func _knob(color: Color) -> Texture2D:
	if _knobs.has(color):
		return _knobs[color]
	var n := 40
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := Vector2(n, n) * 0.5
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			var col := Color.TRANSPARENT
			if d <= 19.0:
				col = INK
			if d <= 15.0:
				col = color
			# meio pixel de borda suave
			if d > 19.0 and d < 20.0:
				col = Color(INK, 20.0 - d)
			img.set_pixel(x, y, col)
	var tex := ImageTexture.create_from_image(img)
	_knobs[color] = tex
	return tex

static func _node_name(raw: String) -> String:
	var clean := raw.validate_node_name().replace(" ", "_").replace("%", "pct")
	return clean if clean != "" else "item"

# ---------- Ícones desenhados ----------

## Ícone vetorial de cartum. Desenha num quadrado de -50..50 (escalado para o tamanho real),
## então cada ícone é só um punhado de formas com contorno preto.
class Icon extends Control:
	var kind := "ball8"
	var tint := Color.TRANSPARENT ## Cor principal (algumas peças usam).
	var num := -1 ## Número da bola (ícone "ball").
	var spin := 0.0 ## Disco girando (ícone "vinyl").

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var s := minf(size.x, size.y) / 100.0
		draw_set_transform(size * 0.5, 0.0, Vector2(s, s))
		match kind:
			"ball8": _ball(Vector2.ZERO, 40, 8)
			"ball": _ball(Vector2.ZERO, 40, num, true)
			"crown": _crown(Vector2(0, 6), 1.0)
			"duo":
				_ball(Vector2(-16, 8), 30, 9)
				_ball(Vector2(18, -6), 30, 3)
			"cue": _cue()
			"chalk": _chalk()
			"note": _note()
			"gear": _gear()
			"beer": _beer()
			"exit": _exit()
			"back": _arrow(-1)
			"next": _next()
			"play": _poly([Vector2(-18, -26), Vector2(28, 0), Vector2(-18, 26)], _c(Color("70e000")))
			"pause":
				_rect(Rect2(-24, -26, 16, 52), _c(YELLOW_C))
				_rect(Rect2(8, -26, 16, 52), _c(YELLOW_C))
			"power": _power()
			"cash": _cash()
			"heart": _heart(Vector2.ZERO, 1.0, _c(Color("ef233c")))
			"wifi": _wifi()
			"plus": _plus()
			"key": _key()
			"star": _star(Vector2.ZERO, 40, _c(Color("ffd60a")))
			"star_off": _star(Vector2.ZERO, 40, Color("5c4b51"))
			"lock": _lock()
			"bar": _bar()
			"camera": _camera()
			"screen": _screen()
			"vinyl": _vinyl()
			"wrench": _wrench()
			"sun": _sun()
			"palm": _palm()
			"fire": _fire()
			"moon": _moon()
			"coco": _coco()
			"level": _level()
			"boot": _boot()
		draw_set_transform(Vector2.ZERO)

	func _sun() -> void:
		var col := _c(Color("ffd60a"))
		for i in 8:
			var a := TAU * i / 8.0
			draw_line(Vector2(cos(a), sin(a)) * 26, Vector2(cos(a), sin(a)) * 44, INK_C, 13, true)
			draw_line(Vector2(cos(a), sin(a)) * 27, Vector2(cos(a), sin(a)) * 42, Color("ff9f1c"), 6, true)
		_disc(Vector2.ZERO, 24, col)

	func _palm() -> void:
		draw_line(Vector2(-6, 44), Vector2(4, -14), INK_C, 16, true)
		draw_line(Vector2(-6, 42), Vector2(4, -14), Color("a0703e"), 8, true)
		for a in [-2.6, -1.9, -1.2, -0.5, 0.2]:
			var tip := Vector2(4, -14) + Vector2(cos(a), sin(a) * 0.7) * 40 + Vector2(0, 14)
			draw_line(Vector2(4, -14), tip, INK_C, 14, true)
			draw_line(Vector2(4, -14), tip, _c(Color("38b000")), 7, true)
		_disc(Vector2(-2, -6), 7, Color("6b3e1f"), 3.0)
		_disc(Vector2(10, -6), 7, Color("6b3e1f"), 3.0)

	func _fire() -> void:
		draw_line(Vector2(-30, 38), Vector2(30, 26), INK_C, 14, true)
		draw_line(Vector2(-30, 26), Vector2(30, 38), INK_C, 14, true)
		draw_line(Vector2(-30, 38), Vector2(30, 26), Color("8a5a2b"), 7, true)
		draw_line(Vector2(-30, 26), Vector2(30, 38), Color("8a5a2b"), 7, true)
		_poly([Vector2(-24, 26), Vector2(-20, -6), Vector2(-8, 4), Vector2(0, -40), Vector2(10, 0), Vector2(20, -12), Vector2(24, 26)], _c(Color("ff7b00")))
		_poly([Vector2(-10, 26), Vector2(-6, 6), Vector2(0, -14), Vector2(8, 8), Vector2(10, 26)], Color("ffd60a"), 4.0)

	func _moon() -> void:
		_disc(Vector2.ZERO, 38, _c(Color("dee2e6")))
		for c in [[Vector2(-12, -10), 9.0], [Vector2(14, 8), 12.0], [Vector2(-6, 20), 6.0]]:
			draw_circle(c[0], c[1], Color("adb5bd"), true, -1.0, true)
			draw_arc(c[0], c[1], 0, TAU, 20, INK_C, 3, true)

	func _coco() -> void:
		_disc(Vector2(0, 8), 32, _c(Color("6b3e1f")))
		draw_circle(Vector2(0, -2), 18, Color("fffbea"), true, -1.0, true)
		draw_line(Vector2(6, -6), Vector2(24, -44), INK_C, 11, true)
		draw_line(Vector2(6, -6), Vector2(24, -44), Color("ff4dd8"), 5, true)

	func _level() -> void:
		_rect(Rect2(-44, -14, 88, 28), _c(Color("ffd60a")))
		_rect(Rect2(-18, -8, 36, 16), Color("b9fbc0"), 4.0)
		_disc(Vector2(4, 0), 5, Color("fffbea"), 3.0)

	func _boot() -> void:
		_poly([Vector2(-22, -36), Vector2(10, -36), Vector2(12, 14), Vector2(38, 18), Vector2(38, 36), Vector2(-24, 36)], _c(Color("dee2e6")))
		_rect(Rect2(-24, 26, 62, 10), Color("6c757d"), 4.0)
		_rect(Rect2(-22, -36, 32, 10), Color("1b5fe6"), 4.0)

	const YELLOW_C := Color("ffb703")
	const INK_C := Color("1d1020")

	func _c(fallback: Color) -> Color:
		return tint if tint.a > 0.0 else fallback

	func _disc(c: Vector2, r: float, color: Color, line := 5.0) -> void:
		draw_circle(c, r + line, INK_C, true, -1.0, true)
		draw_circle(c, r, color, true, -1.0, true)

	func _poly(points: Array, color: Color, line := 5.0) -> void:
		var p := PackedVector2Array(points)
		draw_colored_polygon(p, color)
		p.append(p[0])
		draw_polyline(p, INK_C, line, true)

	func _rect(r: Rect2, color: Color, line := 5.0) -> void:
		_poly([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)], color, line)

	## Bola de sinuca. styled = segue o estilo da partida (Estilo.atual): no boteco, lisa vermelha,
	## amarela ou preta, sem número; no bilhar, listradas (9-15) com faixa branca e número.
	## Sem styled é o desenho do logo (a 8 numerada), igual nos dois estilos.
	func _ball(c: Vector2, r: float, n: int, styled := false) -> void:
		var estilo: int = Estilo.atual if styled else Estilo.BILHAR
		var striped := Estilo.listrada(n, estilo)
		var color: Color = Estilo.cor(n, estilo)
		_disc(c, r, Color("fffbea") if striped else color)
		if striped:
			var h := r * 0.55
			var a := asin(h / r)
			var band := PackedVector2Array()
			for i in 13:
				var t := lerpf(-a, a, i / 12.0)
				band.append(c + Vector2(cos(t), sin(t)) * r)
			for i in 13:
				var t := lerpf(PI - a, PI + a, i / 12.0)
				band.append(c + Vector2(cos(t), sin(t)) * r)
			draw_colored_polygon(band, color)
		if Estilo.numerada(n, estilo):
			draw_circle(c + Vector2(-2, -2), r * 0.42, Color("fffbea"), true, -1.0, true)
			var font := get_theme_default_font()
			var fs := int(r * 0.62)
			var label := str(n)
			var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(font, c + Vector2(-2 - w * 0.5, -2 + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, INK_C)
		draw_circle(c + Vector2(-r * 0.45, -r * 0.5), r * 0.16, Color(1, 1, 1, 0.75), true, -1.0, true)


	func _crown(c: Vector2, k: float) -> void:
		var pts := [Vector2(-38, 22), Vector2(-42, -22), Vector2(-18, 0), Vector2(0, -32), Vector2(18, 0),
			Vector2(42, -22), Vector2(38, 22)]
		_poly(pts.map(func(p): return c + p * k), _c(Color("ffd60a")))
		for tip in [Vector2(-42, -22), Vector2(0, -32), Vector2(42, -22)]:
			_disc(c + tip * k, 6 * k, Color("ef233c"), 3.0)
		_rect(Rect2(c + Vector2(-38, 12) * k, Vector2(76, 10) * k), Color("ff9f1c"), 4.0)

	func _cue() -> void:
		var a := Vector2(-40, 40)
		var b := Vector2(36, -36)
		draw_line(a, b, INK_C, 18, true)
		draw_line(a, a.lerp(b, 0.45), _c(Color("7f4f24")), 10, true) # cabo: pega a cor da raridade
		draw_line(a.lerp(b, 0.45), b, Color("e9c46a"), 10, true)
		draw_line(b.lerp(a, 0.08), b, Color("3a86ff"), 10, true)
		_disc(Vector2(26, 26), 14, Color("fffbea"), 4.0)

	func _chalk() -> void:
		var blue := _c(Color("3a86ff"))
		_poly([Vector2(-30, -14), Vector2(0, -30), Vector2(30, -14), Vector2(0, 2)], blue.lightened(0.35))
		_poly([Vector2(-30, -14), Vector2(0, 2), Vector2(0, 34), Vector2(-30, 18)], blue)
		_poly([Vector2(0, 2), Vector2(30, -14), Vector2(30, 18), Vector2(0, 34)], blue.darkened(0.25))
		draw_circle(Vector2(0, -14), 7, blue.darkened(0.4), true, -1.0, true)

	func _note() -> void:
		var col := _c(YELLOW_C)
		_poly([Vector2(-16, -30), Vector2(30, -40), Vector2(30, -26), Vector2(-16, -16)], col, 4.0)
		draw_line(Vector2(-16, -30), Vector2(-16, 24), INK_C, 10, true)
		draw_line(Vector2(30, -40), Vector2(30, 14), INK_C, 10, true)
		_disc(Vector2(-26, 26), 12, col, 4.0)
		_disc(Vector2(20, 16), 12, col, 4.0)

	func _gear() -> void:
		var pts := []
		for i in 32:
			var t := TAU * i / 32.0
			var r := 40.0 if (i / 2) % 2 == 0 else 30.0
			pts.append(Vector2(cos(t), sin(t)) * r)
		_poly(pts, _c(Color("adb5bd")))
		_disc(Vector2.ZERO, 12, Color("4a2c14"), 4.0)

	func _beer() -> void:
		draw_arc(Vector2(24, 4), 15, -PI * 0.5, PI * 0.5, 16, INK_C, 13, true)
		draw_arc(Vector2(24, 4), 15, -PI * 0.5, PI * 0.5, 16, Color("fff3c4"), 5, true)
		_rect(Rect2(-28, -24, 52, 62), _c(Color("ffb703")))
		for x in [-14, 0, 12]:
			draw_line(Vector2(x, -12), Vector2(x, 28), Color(1, 1, 1, 0.45), 4, true)
		for p in [Vector2(-20, -28), Vector2(-4, -32), Vector2(14, -28)]:
			_disc(p, 11, Color("fffbea"), 4.0)
		draw_rect(Rect2(-26, -28, 48, 8), Color("fffbea"))

	func _exit() -> void:
		_rect(Rect2(-34, -40, 44, 80), _c(Color("7f4f24")))
		draw_circle(Vector2(2, 2), 4, YELLOW_C, true, -1.0, true)
		_arrow(1, Vector2(16, 0), 0.6)

	func _arrow(dir: int, at := Vector2.ZERO, k := 1.0) -> void:
		var pts := [Vector2(-34, 0), Vector2(-4, -30), Vector2(-4, -12), Vector2(34, -12),
			Vector2(34, 12), Vector2(-4, 12), Vector2(-4, 30)]
		_poly(pts.map(func(p): return at + Vector2(p.x * -dir, p.y) * k), _c(Color("fffbea")))

	func _next() -> void:
		var col := _c(Color("fffbea"))
		_poly([Vector2(-34, -26), Vector2(4, 0), Vector2(-34, 26)], col)
		_poly([Vector2(-2, -26), Vector2(36, 0), Vector2(-2, 26)], col)

	func _power() -> void:
		var col := _c(Color("ef233c"))
		draw_arc(Vector2(0, 4), 30, -PI * 0.32, PI * 1.32, 32, INK_C, 18, true)
		draw_arc(Vector2(0, 4), 30, -PI * 0.32, PI * 1.32, 32, col, 9, true)
		draw_line(Vector2(0, -38), Vector2(0, 4), INK_C, 18, true)
		draw_line(Vector2(0, -36), Vector2(0, 2), col, 9, true)

	func _cash() -> void:
		_rect(Rect2(-42, -26, 84, 52), _c(Color("70e000")))
		_disc(Vector2.ZERO, 16, Color("38b000"), 4.0)
		var font := get_theme_default_font()
		draw_string(font, Vector2(-8, 10), "$", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, INK_C)

	func _heart(c: Vector2, k: float, col: Color) -> void:
		var pts := []
		for i in 40:
			var t := TAU * i / 40.0
			# coração paramétrico clássico
			var x := 16.0 * pow(sin(t), 3)
			var y := -(13.0 * cos(t) - 5.0 * cos(2 * t) - 2.0 * cos(3 * t) - cos(4 * t))
			pts.append(c + Vector2(x, y) * 2.4 * k)
		_poly(pts, col)

	func _wifi() -> void:
		var col := _c(Color("4cc9f0"))
		for r in [14.0, 30.0, 46.0]:
			draw_arc(Vector2(0, 30), r, -PI * 0.78, -PI * 0.22, 20, INK_C, 14, true)
			draw_arc(Vector2(0, 30), r, -PI * 0.78, -PI * 0.22, 20, col, 6, true)
		_disc(Vector2(0, 30), 6, col, 4.0)

	func _plus() -> void:
		_disc(Vector2.ZERO, 38, _c(Color("70e000")))
		_rect(Rect2(-6, -24, 12, 48), Color("fffbea"), 4.0)
		_rect(Rect2(-24, -6, 48, 12), Color("fffbea"), 4.0)
		draw_rect(Rect2(-4, -4, 8, 8), Color("fffbea"))

	func _key() -> void:
		var col := _c(Color("ffd60a"))
		_rect(Rect2(-6, -6, 46, 12), col)
		_rect(Rect2(24, 4, 8, 14), col, 4.0)
		_rect(Rect2(34, 4, 6, 10), col, 4.0)
		_disc(Vector2(-20, 0), 20, col)
		draw_circle(Vector2(-20, 0), 7, INK_C, true, -1.0, true)

	func _star(c: Vector2, r: float, col: Color) -> void:
		var pts := []
		for i in 10:
			var t := -PI * 0.5 + TAU * i / 10.0
			pts.append(c + Vector2(cos(t), sin(t)) * (r if i % 2 == 0 else r * 0.45))
		_poly(pts, col)

	func _lock() -> void:
		draw_arc(Vector2(0, -8), 18, PI, TAU, 16, INK_C, 16, true)
		draw_arc(Vector2(0, -8), 18, PI, TAU, 16, Color("adb5bd"), 7, true)
		_rect(Rect2(-28, -8, 56, 44), _c(Color("ffb703")))
		draw_circle(Vector2(0, 10), 6, INK_C, true, -1.0, true)

	## Garrafa de cerveja: o ícone do bar.
	func _bar() -> void:
		var glass := Color("7f4f24")
		_rect(Rect2(-18, -8, 36, 52), glass)
		_poly([Vector2(-18, -8), Vector2(-7, -28), Vector2(7, -28), Vector2(18, -8)], glass)
		_rect(Rect2(-7, -42, 14, 16), glass)
		_rect(Rect2(-9, -48, 18, 8), Color("c1121f"), 4.0)
		_rect(Rect2(-18, 6, 36, 20), _c(Color("ffd60a")), 4.0)

	func _camera() -> void:
		_rect(Rect2(-40, -22, 80, 54), _c(Color("adb5bd")))
		_rect(Rect2(-18, -34, 30, 14), Color("6c757d"), 4.0)
		_disc(Vector2(0, 5), 17, Color("1d3557"))
		draw_circle(Vector2(-5, 0), 5, Color(1, 1, 1, 0.8), true, -1.0, true)

	func _screen() -> void:
		_rect(Rect2(-42, -32, 84, 56), Color("1d3557"))
		_rect(Rect2(-14, 28, 28, 10), _c(Color("adb5bd")), 4.0)
		for corner in [Vector2(-30, -20), Vector2(30, -20), Vector2(-30, 12), Vector2(30, 12)]:
			draw_line(corner, corner * 0.6, Color("fff3c4"), 5, true)

	func _wrench() -> void:
		var col := _c(Color("adb5bd"))
		draw_line(Vector2(-30, 30), Vector2(14, -14), INK_C, 22, true)
		draw_line(Vector2(-30, 30), Vector2(14, -14), col, 12, true)
		_disc(Vector2(20, -20), 20, col)
		_rect(Rect2(18, -40, 16, 22), Color("1d1020"), 0.0)

	## Disco de vinil (gira com spin): sulcos, rótulo vermelho e um brilho que gira junto.
	func _vinyl() -> void:
		_disc(Vector2.ZERO, 46, Color("161616"), 4.0)
		for r in [40.0, 34.0, 28.0]:
			draw_arc(Vector2.ZERO, r, 0, TAU, 48, Color("2b2b2b"), 2, true)
		draw_arc(Vector2.ZERO, 38, spin, spin + 0.7, 12, Color(1, 1, 1, 0.25), 6, true)
		draw_arc(Vector2.ZERO, 38, spin + PI, spin + PI + 0.7, 12, Color(1, 1, 1, 0.25), 6, true)
		_disc(Vector2.ZERO, 16, _c(Color("ef233c")), 3.0)
		draw_circle(Vector2(cos(spin), sin(spin)) * 9, 3, Color("ffd60a"), true, -1.0, true)
		draw_circle(Vector2.ZERO, 3, INK_C, true, -1.0, true)

## Disco girando (radiola): só um Icon "vinyl" que gira enquanto toca.
class Vinyl extends Icon:
	var playing := true

	func _init() -> void:
		super()
		kind = "vinyl"

	func _process(delta: float) -> void:
		if playing:
			spin = wrapf(spin + delta * 3.5, 0.0, TAU)
			queue_redraw()

## Bolinhas de nível (melhorias da Oficina): cheias até "value", vazias até "total".
class Pips extends Control:
	var value := 0
	var total := 3
	var color := Color("70e000")

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, 28)

	func _draw() -> void:
		var r := 10.0
		for i in total:
			var c := Vector2(14 + i * 28, size.y * 0.5)
			draw_circle(c, r + 3, Color("1d1020"), true, -1.0, true)
			draw_circle(c, r, color if i < value else Color("e5d9b6"), true, -1.0, true)

## Placa pintada à mão, como as de boteco feitas pelo abridor de letras: fundo chapado com
## pinceladas de leve, aro escuro, filete fino por dentro com um pingo em cada canto e
## sombra dura embaixo (placa pregada na parede). Monte com Kit.placa().
## As peças internas são montadas no primeiro desenho: mude os campos antes de usar.
class Placa extends StyleBox:
	var fill := Color("f2e6c9")
	var rim := Color("21140f") ## Aro (borda grossa).
	var rim_width := 4
	var radius := 14
	var stripe := Color.TRANSPARENT ## Filete; transparente = sem filete.
	var stripe_width := 2
	var gap := 5 ## Do aro até o filete.
	var shadow := 5.0 ## Sombra dura, em pixels para baixo.
	var strokes := true ## Pinceladas no fundo (a tinta não é perfeita).
	var _base: StyleBoxFlat
	var _shade: StyleBoxFlat
	var _line: StyleBoxFlat

	func _build() -> void:
		_base = _flat(fill, radius)
		_base.set_border_width_all(rim_width)
		_base.border_color = rim
		_shade = _flat(Color(0.08, 0.04, 0.02, 0.5), radius)
		_line = _flat(Color.TRANSPARENT, maxi(radius - rim_width - gap / 2, 2))
		_line.draw_center = false
		_line.set_border_width_all(stripe_width)
		_line.border_color = stripe

	func _flat(color: Color, r: int) -> StyleBoxFlat:
		var f := StyleBoxFlat.new()
		f.bg_color = color
		f.set_corner_radius_all(r)
		f.anti_aliasing = true
		return f

	func _draw(item: RID, rect: Rect2) -> void:
		if _base == null:
			_build()
		if shadow > 0.0:
			_shade.draw(item, Rect2(rect.position + Vector2(shadow * 0.35, shadow), rect.size))
		_base.draw(item, rect)
		if strokes:
			_brush(item, rect)
		if stripe.a <= 0.0 or rect.size.x < 40 or rect.size.y < 30:
			return
		var inner := rect.grow(-(rim_width + gap))
		_line.draw(item, inner)
		if minf(inner.size.x, inner.size.y) < 44:
			return
		# pingo em cada canto, por dentro da curva do filete
		var d := _line.corner_radius_top_left * 0.3 + stripe_width + 5.0
		var r := stripe_width + 1.4
		for c in [inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)]:
			var inward := Vector2(signf(inner.get_center().x - c.x), signf(inner.get_center().y - c.y))
			RenderingServer.canvas_item_add_circle(item, c + inward * d, r, stripe, true)

	## Pinceladas: riscos horizontais um tiquinho mais claros/escuros que o fundo. A semente vem
	## do tamanho da placa, então o desenho não "ferve" a cada quadro.
	func _brush(item: RID, rect: Rect2) -> void:
		var area := Rect2(rect.position.x + radius, rect.position.y + rim_width + 2,
			rect.size.x - radius * 2, rect.size.y - rim_width * 2 - 4)
		if area.size.x < 10 or area.size.y < 6:
			return
		var rng := RandomNumberGenerator.new()
		rng.seed = int(rect.size.x) * 7919 + int(rect.size.y) * 104729
		var light := fill.get_luminance() < 0.5
		for i in int(area.size.y / 9.0):
			var y := area.position.y + rng.randf() * area.size.y
			var x0 := area.position.x + rng.randf() * area.size.x * 0.4
			var x1 := minf(area.end.x, x0 + area.size.x * rng.randf_range(0.3, 0.9))
			var tone := Color(1, 1, 1, 0.025) if (rng.randf() < 0.5) == light else Color(0, 0, 0, 0.022)
			RenderingServer.canvas_item_add_line(item, Vector2(x0, y), Vector2(x1, y), tone, rng.randf_range(3.0, 7.0), true)

## Botão com letra de placa: o texto ganha a sombra projetada do letreiro pintado, que o Button
## do Godot não sabe fazer. O Button continua medindo e posicionando tudo (o texto dele fica
## invisível); este _draw só pinta a letra por cima, lendo a mesma margem do estilo da vez
## (por isso o texto também "afunda" quando aperta).
class SignButton extends Button:
	var ink := Color("21140f")
	var shade := Color(0, 0, 0, 0) ## Sombra da letra (a = 0: sem sombra).

	func _init() -> void:
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color",
				"font_hover_pressed_color", "font_disabled_color"]:
			add_theme_color_override(state, Color.TRANSPARENT)
		add_theme_constant_override("outline_size", 0)

	func _draw() -> void:
		if text == "":
			return
		var font := get_theme_font("font")
		var fs := get_theme_font_size("font_size")
		var style := get_theme_stylebox(_style_name())
		var left := style.get_margin(SIDE_LEFT)
		var top := style.get_margin(SIDE_TOP)
		var w := size.x - left - style.get_margin(SIDE_RIGHT)
		var h := size.y - top - style.get_margin(SIDE_BOTTOM)
		var at := Vector2(left, top + (h - font.get_height(fs)) * 0.5 + font.get_ascent(fs))
		var col := ink if not disabled else Color(ink, 0.5)
		if shade.a > 0.0 and not disabled:
			var step := Vector2(maxf(1.0, fs / 14.0), maxf(2.0, fs / 11.0))
			draw_string(font, at + step, text, HORIZONTAL_ALIGNMENT_CENTER, w, fs, shade)
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, w, fs, col)

	func _style_name() -> String:
		match get_draw_mode():
			DRAW_PRESSED: return "pressed"
			DRAW_HOVER: return "hover"
			DRAW_DISABLED: return "disabled"
			DRAW_HOVER_PRESSED: return "hover_pressed"
		return "normal"

## Balão de fala pintado (os pitacos do boteco): placa creme com o nome de quem fala em letra
## cursiva e o rabinho saindo da borda de cima, apontando para a pessoa.
class Balao extends PanelContainer:
	const KIT := preload("res://scripts/ui_kit.gd")
	var tail_x := 0.82 ## Onde sai o rabinho, na borda de cima (0 = esquerda, 1 = direita).
	var who: Label
	var line: Label

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var s := KIT.placa(KIT.CREAM, 16, KIT.RED, 6.0, 4)
		s.gap = 4
		s.strokes = false # pincelada atrás de texto parece rasura
		s.content_margin_left = 22
		s.content_margin_right = 22
		s.content_margin_top = 12
		s.content_margin_bottom = 16
		add_theme_stylebox_override("panel", s)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", -2)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(v)
		who = KIT.text(v, "", 20, KIT.RED, true)
		who.add_theme_font_override("font", KIT.script_font())
		line = KIT.text(v, "", 22, KIT.INK, true)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.custom_minimum_size.x = 250

	func _draw() -> void:
		var x := size.x * tail_x
		var tip := Vector2(x + 12, -20)
		var fill := PackedVector2Array([Vector2(x - 14, 5), tip, Vector2(x + 16, 5)])
		draw_colored_polygon(fill, KIT.CREAM)
		draw_line(Vector2(x - 14, 3), tip, KIT.INK, 4, true)
		draw_line(tip, Vector2(x + 16, 3), KIT.INK, 4, true)

## Letreiro do jogo (tela inicial): placa de fachada pintada à mão, pendurada por duas correntes
## e balançando de leve. Nome em letra cursiva com sombra projetada, faixa creme embaixo e a bola 8.
class Sign extends Control:
	const KIT := preload("res://scripts/ui_kit.gd")
	var title := "Sinuca do Zé"
	var subtitle := "CERVEJA GELADA • TIRA-GOSTO"
	var since := "desde 1987"
	var _t := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(360, 300)

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var ink := KIT.INK
		var c := size * 0.5
		var w := minf(size.x - 30.0, 500.0)
		var plate := Rect2(-w * 0.5, -78, w, 150)
		# correntes até o prego (desenhadas antes de girar: o prego não balança)
		var swing := deg_to_rad(-2.5 + sin(_t * 1.1) * 1.2)
		for side in [-1.0, 1.0]:
			var hook := c + Vector2(side * w * 0.3, -size.y * 0.5 + 8)
			var ring := c + (Vector2(side * w * 0.3, plate.position.y + 6)).rotated(swing)
			draw_line(hook, ring, ink, 5, true)
			draw_line(hook, ring, Color("8d8578"), 2, true)
			draw_circle(hook, 6, ink, true, -1.0, true)
			draw_circle(hook, 3.5, Color("b8ad9a"), true, -1.0, true)
		draw_set_transform(c, swing, Vector2.ONE)
		var board := KIT.placa(KIT.RED, 16, KIT.YELLOW, 10.0, 6)
		board.stripe_width = 3
		board.gap = 7
		draw_style_box(board, plate)
		# nome: contorno grosso, sombra projetada em degrau e a letra amarela por cima
		var font: Font = KIT.script_font()
		var fs := int(clampf(w / 6.4, 40.0, 76.0))
		var tw := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var pos := Vector2(-tw * 0.5, plate.position.y + 58 + fs * 0.32)
		for i in range(6, 0, -1):
			draw_string_outline(font, pos + Vector2(i * 0.6, i), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 12, ink)
		draw_string_outline(font, pos, title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 12, ink)
		draw_string(font, pos, title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, KIT.YELLOW)
		var small: Font = KIT.display()
		var since_w := font.get_string_size(since, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		var since_at := Vector2(plate.end.x - since_w - 26, plate.end.y - 16)
		draw_string_outline(font, since_at, since, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 5, ink)
		draw_string(font, since_at, since, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, KIT.CREAM)
		# faixa creme com o que o bar vende
		var ss := 17
		var sw := small.get_string_size(subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, ss).x + 44
		var ribbon := Rect2(-sw * 0.5, plate.end.y + 8, sw, 40)
		var band := KIT.placa(KIT.CREAM, 8, KIT.RED, 6.0, 4)
		band.gap = 3
		band.stripe_width = 1
		draw_style_box(band, ribbon)
		draw_string(small, Vector2(-sw * 0.5 + 22, ribbon.position.y + 27), subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, ss, KIT.RED_DARK)
		# bola 8 encostada no canto da placa
		var b := Vector2(plate.end.x - 6, plate.position.y + 2)
		draw_circle(b + Vector2(3, 6), 33, Color(0, 0, 0, 0.35), true, -1.0, true)
		draw_circle(b, 33, ink, true, -1.0, true)
		draw_circle(b, 29, Color("161616"), true, -1.0, true)
		draw_circle(b + Vector2(-3, -3), 13, Color("fffbea"), true, -1.0, true)
		draw_string(small, b + Vector2(-9, 5), "8", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, ink)
		draw_circle(b + Vector2(-14, -16), 5, Color(1, 1, 1, 0.6), true, -1.0, true)
		draw_set_transform(Vector2.ZERO)

## Mapa da corrida do roguelite: os andares ligados por um caminho, agrupados por mundo
## (faixa com a cor e o nome do mundo por trás). Duelos ganham anel vermelho; chefes, coroa.
class FloorPath extends Control:
	var floors: Array = [] ## [{duel, boss, world}] em ordem; world = índice em worlds.
	var worlds: Array = [] ## [{name, color}] na ordem em que aparecem.

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(560, 210)

	func _point(i: int) -> Vector2:
		var x := lerpf(50.0, size.x - 50.0, i / float(maxi(floors.size() - 1, 1)))
		var y := size.y * 0.58 + (-1.0 if i % 2 == 0 else 1.0) * size.y * 0.1
		return Vector2(x, y)

	func _draw() -> void:
		var ink := Color("1d1020")
		var font: Font = load("res://scripts/ui_kit.gd").display()
		# Faixas dos mundos por trás do caminho: do primeiro ao último andar de cada mundo.
		for w in worlds.size():
			var first := -1
			var last := -1
			for i in floors.size():
				if floors[i].world == w:
					last = i
					if first < 0:
						first = i
			if first < 0:
				continue
			var a := _point(first)
			var b := _point(last)
			var band := Rect2(a.x - 44, 4, b.x - a.x + 88, size.y - 8)
			var box := StyleBoxFlat.new()
			box.bg_color = Color(worlds[w].color, 0.28)
			box.border_color = Color(worlds[w].color, 0.8)
			box.set_border_width_all(3)
			box.set_corner_radius_all(16)
			draw_style_box(box, band)
			var name: String = worlds[w].name.to_upper()
			var fs := 17
			var tw := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var at := Vector2(band.position.x + (band.size.x - tw) * 0.5, 28)
			draw_string_outline(font, at, name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, ink)
			draw_string(font, at, name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, worlds[w].color.lightened(0.45))
		var pts := PackedVector2Array()
		for i in floors.size():
			pts.append(_point(i))
		if pts.size() > 1:
			draw_polyline(pts, ink, 14, true)
			draw_polyline(pts, Color("e9c46a"), 6, true)
		for i in floors.size():
			var p := _point(i)
			var boss: bool = floors[i].boss
			var duel: bool = floors[i].duel
			var r := 27.0 if boss else 22.0
			var wi: int = floors[i].world
			var col: Color = worlds[wi].color if wi >= 0 and wi < worlds.size() else Color("13a34a")
			draw_circle(p, r + 5, ink, true, -1.0, true)
			if duel: # anel vermelho = duelo contra alguém do bar
				draw_circle(p, r + 1, Color("ef233c"), true, -1.0, true)
				draw_circle(p, r - 5, col, true, -1.0, true)
			else:
				draw_circle(p, r, col, true, -1.0, true)
			draw_circle(p + Vector2(-r * 0.35, -r * 0.4), r * 0.2, Color(1, 1, 1, 0.5), true, -1.0, true)
			var label := str(i + 1)
			var fs := 28 if boss else 24
			var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string_outline(font, p + Vector2(-w * 0.5, fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, ink)
			draw_string(font, p + Vector2(-w * 0.5, fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("fff3c4"))
			if boss:
				_crown(p + Vector2(0, -r - 16))
			var tag := "CHEFE" if boss else ("DUELO" if duel else "DESAFIO")
			var ts := 15
			var tw := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, ts).x
			var ty := p.y + r + 22
			draw_string_outline(font, Vector2(p.x - tw * 0.5, ty), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, ts, 6, ink)
			draw_string(font, Vector2(p.x - tw * 0.5, ty), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, ts, Color("fff3c4"))

	func _crown(c: Vector2) -> void:
		var pts := PackedVector2Array([c + Vector2(-17, 9), c + Vector2(-19, -9), c + Vector2(-8, 0), c + Vector2(0, -14),
			c + Vector2(8, 0), c + Vector2(19, -9), c + Vector2(17, 9)])
		draw_colored_polygon(pts, Color("ffd60a"))
		pts.append(pts[0])
		draw_polyline(pts, Color("1d1020"), 4, true)
