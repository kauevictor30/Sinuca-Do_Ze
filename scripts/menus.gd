extends RefCounted
## Telas do jogo (layout). Cada função recebe:
## - hud: onde desenhar (page() para tela cheia, popup() para janela);
## - d: os dados a mostrar (dinheiro, nível do bot, músicas...);
## - on: as ações dos botões (Callables do main).
## Nada aqui decide regra de jogo: o main calcula, a tela só mostra. Assim trocar o visual
## não mexe na lógica, e mexer na lógica não quebra o visual.

const Kit := preload("res://scripts/ui_kit.gd")
const Estilo := preload("res://scripts/estilo.gd")

const BOTS := [
	{"name": "FÁCIL", "flavor": "Tá aprendendo ainda", "ball": 1, "color": Color("13a34a")},
	{"name": "MÉDIO", "flavor": "Joga toda sexta", "ball": 9, "color": Color("fb8500")},
	{"name": "DIFÍCIL", "flavor": "Mora no bar", "ball": 8, "color": Color("ef233c")},
]

# ---------- Tela inicial ----------

## Hub estilo jogo de sinuca: letreiro à esquerda, cartões dos modos e o dock embaixo.
static func title(hud, pocket: Dictionary, on: Dictionary) -> void:
	var body: VBoxContainer = hud.page("", on.quit, pocket, false)
	var row := Kit.hbox(body, 26)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := Kit.vbox(row, 0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	var sign := Kit.Sign.new()
	sign.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(sign)

	var cards := Kit.hbox(row, 18)
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	cards.size_flags_vertical = Control.SIZE_SHRINK_CENTER # a fileira fica do tamanho do cartão mais alto
	var first := _mode_card(cards, "CLÁSSICO", "Sinuca do bar (ou bilhar) contra o bot. Valendo dinheiro ou só pela honra.",
		"ball8", Kit.FELT, "JOGAR", on.classic, "classico", ["VS BOT", "APOSTAS"])
	first.set_meta("first", true)
	_mode_card(cards, "REI DA MESA", "Roguelite: 8 andares, perks e chefes. Chegue ao trono!",
		"crown", Kit.PURPLE, "CORRIDA", on.run, "rei", ["8 ANDARES", "CHEFES"])
	_mode_card(cards, "MULTIJOGADOR", "Desafie um amigo na mesma Wi-Fi ou pela internet.",
		"duo", Kit.BLUE, "DESAFIAR", on.net, "multi", ["WI-FI", "ONLINE"])

	var dock := Kit.hbox(body, 14)
	dock.alignment = BoxContainer.ALIGNMENT_CENTER
	_dock(dock, "bar", "Bar do Zé", on.bar)
	_dock(dock, "wrench", "Reforma", on.reforma)
	_dock(dock, "cue", "Tacos", on.skins)
	_dock(dock, "chalk", "Oficina", on.shop)
	_dock(dock, "note", "Radiola", on.radio)
	_dock(dock, "gear", "Opções", on.options)
	_dock(dock, "exit", "Sair", on.quit)

static func _mode_card(parent: Control, name: String, desc: String, icon: String, color: Color,
		cta: String, action: Callable, id: String, tags: Array = [], min_size := Vector2(232, 420)) -> Button:
	var parts := Kit.card(parent, action, Kit.CREAM, min_size, id)
	var b: Button = parts[0]
	b.size_flags_vertical = Control.SIZE_FILL # todos com a altura do mais alto (o texto maior não desalinha)
	var v: VBoxContainer = parts[1]
	var head := Kit.banner(v, color, 130)
	Kit.icon(head, icon, 100)
	var t := Kit.text(v, name, 28, Kit.INK, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var d := Kit.text(v, desc, 19, Color("5c4b51"))
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Kit.spacer(v)
	if not tags.is_empty():
		var row := Kit.hbox(v, 6)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		for tag in tags:
			_pill(row, tag, color.lightened(0.7), 16)
	_pill(v, cta, color)
	return b

## "Botão" de mentira dentro de um cartão (o cartão todo é que é clicável).
static func _pill(parent: Control, label: String, color: Color, size := 26) -> PanelContainer:
	var p := PanelContainer.new()
	var big := size >= 22
	var s := Kit.placa(color, 10 if big else 8, Kit.trim_for(color) if big else Color.TRANSPARENT, 4.0 if big else 0.0, 4 if big else 3)
	s.gap = 3
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 7 if big else 3
	s.content_margin_bottom = 9 if big else 4
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	var dark := color.get_luminance() < 0.45
	var l := Kit.text(p, label, size, Kit.LIGHT if dark else Kit.INK, true, 8 if dark else 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return p

static func _dock(parent: Control, icon: String, label: String, action: Callable) -> Button:
	var parts := Kit.card(parent, action, Color("3a2530"), Vector2(132, 104), "dock_" + icon)
	var v: VBoxContainer = parts[1]
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 4)
	Kit.icon(v, icon, 48)
	var t := Kit.text(v, label, 20, Kit.LIGHT, true, 6)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return parts[0]

# ---------- Clássico ----------

## d: pocket, estilo (Estilo.BOTECO/BILHAR), betting (valendo?), can_bet, broke_msg, level, bet, fee, cover[3], prize, cost.
## on: back, estilo(int), mode(bool), level(int), step(int), ten, play.
static func classic(hud, d: Dictionary, on: Dictionary) -> void:
	var body: VBoxContainer = hud.page("CLÁSSICO • " + Estilo.NOMES[d.estilo], on.back, d.pocket)
	var row := Kit.hbox(body, 24)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := Kit.vbox(row, 14)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# Seletor do jogo: Sinuca do Bar (padrão) ou bilhar (Bola 8 numerada). Vale também para a
	# sala do multijogador (quem cria escolhe). O Rei da Mesa é sempre Bola 8.
	var games := Kit.hbox(left, 10)
	for e in [Estilo.BOTECO, Estilo.BILHAR]:
		var on_e: bool = d.estilo == e
		var b := Kit.button(games, Estilo.NOMES[e], on.estilo.bind(e), Kit.YELLOW if on_e else Color("3a2530"), 24,
			"estilo_boteco" if e == Estilo.BOTECO else "estilo_bilhar")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rule := "Branca no meio e 4 bolas pra cada. Derrube as 4 dele! A branca tem que bater numa bola dele: " \
		+ "bateu na sua ou em nenhuma, ele ganha um sopro. Branca na caçapa = perdeu."
	if d.estilo == Estilo.BILHAR:
		rule = "Lisas contra listradas, bolas numeradas. Falta = bola na mão em qualquer lugar."
	var how := Kit.text(left, rule, 18, Kit.LIGHT, true, 6)
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	# Seletor "valendo / livre" (segmentado, o escolhido fica aceso).
	var seg := Kit.hbox(left, 10)
	var bet_b := Kit.button(seg, "VALENDO DINHEIRO", on.mode.bind(true), Kit.YELLOW if d.betting else Color("3a2530"), 24, "seg_valendo")
	var free_b := Kit.button(seg, "MODO LIVRE", on.mode.bind(false), Kit.YELLOW if not d.betting else Color("3a2530"), 24, "seg_livre")
	for b in [bet_b, free_b]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bet_b.disabled = not d.can_bet
	if not d.can_bet:
		Kit.text(left, d.broke_msg, 20, Kit.LIGHT, true, 6)

	Kit.text(left, "ESCOLHA O ADVERSÁRIO", 26, Kit.LIGHT, true, 8)
	var bots := Kit.hbox(left, 16)
	bots.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for i in BOTS.size():
		var info: Dictionary = BOTS[i]
		var chosen: bool = i == d.level
		var parts := Kit.card(bots, on.level.bind(i), Color("ffe8a3") if chosen else Kit.CREAM, Vector2(0, 0), "bot_%d" % i)
		var card: Button = parts[0]
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if chosen:
			card.set_meta("first", true)
		var v: VBoxContainer = parts[1]
		var head := Kit.banner(v, info.color, 104)
		Kit.icon(head, "ball", 84, Color.TRANSPARENT, info.ball)
		var t := Kit.text(v, "BOT " + info.name, 26, Kit.INK, true)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var f := Kit.text(v, info.flavor, 18, Color("5c4b51"))
		f.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var stars := Kit.hbox(v, 2)
		stars.alignment = BoxContainer.ALIGNMENT_CENTER
		for s in 3:
			Kit.icon(stars, "star" if s <= i else "star_off", 30)
		if d.betting:
			var c := Kit.text(v, "Banca %.1fx" % d.cover[i], 20, Kit.FELT_DARK, true)
			c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		Kit.spacer(v)
		_pill(v, "ESCOLHIDO" if chosen else "ESCOLHER", Kit.INK if chosen else Color("e9dcc0"), 20)

	# Painel da direita: aposta e o botão de jogar.
	var side := Kit.panel(row, Kit.CREAM, 24, 20)
	side.custom_minimum_size.x = 360
	var v := Kit.vbox(side, 12)
	if d.betting:
		_center_text(v, "SUA APOSTA", 26, Kit.INK)
		var stepper := Kit.hbox(v, 10)
		stepper.alignment = BoxContainer.ALIGNMENT_CENTER
		Kit.button(stepper, "-5", on.step.bind(-1), Kit.RED, 28, "menos")
		var amount := Kit.text(stepper, "R$ %d" % d.bet, 46, Kit.INK, true)
		amount.custom_minimum_size.x = 150
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		Kit.button(stepper, "+5", on.step.bind(1), Kit.FELT, 28, "mais")
		Kit.button(v, "10% do que você tem", on.ten, Kit.CREAM, 20, "dez")
		_line(v, "Ficha (não volta)", "R$ %d" % d.fee)
		_line(v, "Bot banca", "%.1fx" % d.cover[d.level])
		var win := Kit.panel(v, Color("d8f3dc"), 16, 10)
		var wv := Kit.vbox(win, 0)
		_center_text(wv, "SE GANHAR, LEVA", 20, Kit.FELT_DARK)
		_center_text(wv, "R$ %d" % d.prize, 44, Kit.FELT_DARK)
		Kit.spacer(v)
		Kit.button(v, "VALENDO! (R$ %d)" % d.cost, on.play, Kit.RED, 30, "jogar").custom_minimum_size.y = 72
	else:
		_center_text(v, "SÓ PELA HONRA", 30, Kit.INK)
		var p := _center_text(v, "Sem ficha e sem aposta.\nBom pra treinar a mira antes de arriscar o dinheiro.", 20, Color("5c4b51"))
		p.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var ball := Kit.icon(v, "ball8", 120)
		ball.size_flags_vertical = Control.SIZE_EXPAND_FILL
		Kit.button(v, "JOGAR", on.play, Kit.FELT, 32, "jogar").custom_minimum_size.y = 72

static func _center_text(parent: Control, value: String, size: int, color: Color) -> Label:
	var l := Kit.text(parent, value, size, color, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

## Linha "rótulo .......... valor".
static func _line(parent: Control, label: String, value: String) -> void:
	var h := Kit.hbox(parent, 8)
	Kit.text(h, label, 20, Color("5c4b51"))
	Kit.spacer(h, false)
	Kit.text(h, value, 22, Kit.INK, true)

# ---------- Rei da Mesa (roguelite) ----------

## d: pocket, lives, ups [{name, level, max}], worlds [{name, short, color, icon}],
## floors [{duel, boss, world}] (world = índice em worlds). on: back, start, shop.
static func run(hud, d: Dictionary, on: Dictionary) -> void:
	var body: VBoxContainer = hud.page("O REI DA MESA", on.back, d.pocket)
	var row := Kit.hbox(body, 24)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var map := Kit.panel(row, Kit.SHADE, 24, 22)
	map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var mv := Kit.vbox(map, 12)
	Kit.text(mv, "A ESCADA ATÉ O TRONO", 30, Kit.YELLOW, true, 8)
	var path := Kit.FloorPath.new()
	path.size_flags_vertical = Control.SIZE_EXPAND_FILL
	path.worlds = d.worlds
	path.floors = d.floors
	mv.add_child(path)
	for w in d.worlds: # um mundo por linha: ícone, nome e a regra
		var h := Kit.hbox(mv, 12)
		Kit.icon(h, w.icon, 36)
		var l := Kit.text(h, "%s: %s" % [w.name, w.short], 19, Kit.LIGHT, false, 6)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var legend := Kit.text(mv, "Desafio = limpe a mesa  •  Anel vermelho = duelo  •  Coroa = chefe  •  Venceu? Escolha um perk.",
		16, Kit.YELLOW, false, 6)
	legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var side := Kit.panel(row, Kit.CREAM, 20, 20)
	side.custom_minimum_size.x = 340
	var v := Kit.vbox(side, 12)
	_center_text(v, "SUA BAGAGEM", 28, Kit.INK)
	var hearts := Kit.hbox(v, 4)
	hearts.alignment = BoxContainer.ALIGNMENT_CENTER
	for i in d.lives:
		Kit.icon(hearts, "heart", 40)
	_center_text(v, "%d vida%s na largada" % [d.lives, "s" if d.lives > 1 else ""], 20, Color("5c4b51"))
	for u in d.ups:
		var h := Kit.hbox(v, 8)
		Kit.text(h, u.name, 20, Kit.INK, true)
		Kit.spacer(h, false)
		var pips := Kit.Pips.new()
		pips.value = u.level
		pips.total = u.max
		pips.custom_minimum_size.x = u.max * 28
		h.add_child(pips)
	Kit.spacer(v)
	Kit.button(v, "OFICINA", on.shop, Kit.SKY, 24, "oficina")
	var go := Kit.button(v, "COMEÇAR CORRIDA", on.start, Kit.RED, 25, "comecar")
	go.custom_minimum_size.y = 72
	go.set_meta("first", true)

# ---------- Oficina ----------

## d: pocket, chalk, items [{id, name, desc, level, max, cost}]. on: back, buy(id).
static func shop(hud, d: Dictionary, on: Dictionary) -> void:
	var body: VBoxContainer = hud.page("OFICINA", on.back, d.pocket)
	Kit.text(body, "Melhorias permanentes: valem em toda corrida do Rei da Mesa. Giz se ganha vencendo andares.",
		21, Kit.LIGHT, false, 6).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var row := Kit.hbox(body, 20)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var icons := {"vida": "heart", "tacada": "cue", "sorte": "star"}
	var colors := {"vida": Color("ffccd5"), "tacada": Kit.WOOD, "sorte": Kit.PURPLE}
	var first := true
	for item in d.items:
		var maxed: bool = item.level >= item.max
		var broke: bool = d.chalk < item.cost
		var parts := Kit.card(row, on.buy.bind(item.id), Kit.CREAM, Vector2(300, 400), "up_" + item.id)
		var card: Button = parts[0]
		card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		card.disabled = maxed or broke
		if first:
			card.set_meta("first", true)
			first = false
		var v: VBoxContainer = parts[1]
		var head := Kit.banner(v, colors.get(item.id, Kit.BLUE), 120)
		Kit.icon(head, icons.get(item.id, "star"), 90)
		_center_text(v, item.name, 28, Kit.INK)
		var desc := _center_text(v, item.desc, 20, Color("5c4b51"))
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var pips := Kit.Pips.new()
		pips.value = item.level
		pips.total = item.max
		pips.custom_minimum_size.x = item.max * 28
		pips.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(pips)
		Kit.spacer(v)
		if maxed:
			_pill(v, "NO MÁXIMO", Kit.FELT, 22)
		elif broke:
			_pill(v, "FALTA GIZ (%d)" % item.cost, Kit.GRAY, 22)
		else:
			_pill(v, "COMPRAR • %d GIZ" % item.cost, Kit.YELLOW, 22)

# ---------- Multijogador ----------

## on: back, host, lan, code.
static func multiplayer_page(hud, pocket: Dictionary, on: Dictionary) -> void:
	var body: VBoxContainer = hud.page("MULTIJOGADOR", on.back, pocket)
	Kit.text(body, "Um cria a sala, o outro entra. Na mesma Wi-Fi é só achar a sala; pela internet, passe o código.",
		21, Kit.LIGHT, false, 6).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var row := Kit.hbox(body, 22)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER # centrada, do tamanho do cartão mais alto
	var size := Vector2(270, 400)
	var host := _mode_card(row, "CRIAR SALA", "Abre a mesa e mostra o código pro seu amigo entrar.",
		"plus", Kit.FELT, "CRIAR", on.host, "criar", ["MESMA WI-FI", "INTERNET"], size)
	host.set_meta("first", true)
	_mode_card(row, "MESMA WI-FI", "Acha sozinho a sala de quem está na mesma rede.",
		"wifi", Kit.BLUE, "PROCURAR", on.lan, "wifi", ["SEM CÓDIGO"], size)
	_mode_card(row, "COM CÓDIGO", "Digite o código que seu amigo passou (vale pela internet).",
		"key", Kit.ORANGE, "DIGITAR", on.code, "codigo", ["INTERNET"], size)

# ---------- Loja de tacos ----------

## O taco escolhido gira na vitrine 3D à esquerda; a loja fica à direita.
## d: pocket, sel (id), items [{id, name, rarity, color, status, price}], detail {name, rarity, color, desc,
## action, can}, note. on: back, select(id), act.
static func skins(hud, d: Dictionary, on: Dictionary) -> void:
	var body: VBoxContainer = hud.page("LOJA DE TACOS", on.back, d.pocket)
	var row := Kit.hbox(body, 20)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	Kit.spacer(row, false) # vitrine
	var right := Kit.vbox(row, 14)
	right.custom_minimum_size.x = 640

	var det: Dictionary = d.detail
	var card := Kit.panel(right, Kit.CREAM, 24, 18)
	var cv := Kit.vbox(card, 8)
	var head := Kit.hbox(cv, 12)
	Kit.text(head, det.name, 34, Kit.INK, true)
	Kit.spacer(head, false)
	_pill(head, det.rarity.to_upper(), det.color, 20)
	var desc := Kit.text(cv, det.desc, 21, Color("5c4b51"))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if d.note != "":
		Kit.text(cv, d.note, 21, Kit.RED_DARK, true)
	var act := Kit.button(cv, det.action, on.act, Kit.FELT if det.can else Kit.CREAM, 28, "acao")
	act.disabled = not det.can and det.action.begins_with("Em uso")

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 14)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	for item in d.items:
		var chosen: bool = item.id == d.sel
		var parts := Kit.card(grid, on.select.bind(item.id), Color("ffe8a3") if chosen else Kit.CREAM, Vector2(200, 118), "taco_" + item.id)
		var tile: Button = parts[0]
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if chosen:
			tile.set_meta("first", true)
		var v: VBoxContainer = parts[1]
		v.add_theme_constant_override("separation", 2)
		var top := Kit.hbox(v, 6)
		Kit.icon(top, "cue", 36, item.color if item.rarity != "comum" else Color.TRANSPARENT)
		var n := Kit.text(top, item.name, 18, Kit.INK, true)
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Kit.spacer(v)
		var status_color := Kit.FELT if item.status == "EM USO" else (Kit.BLUE if item.status == "TEM" else Kit.YELLOW)
		_pill(v, item.status, status_color, 18)

# ---------- Opções ----------

## d: music, sfx (0..1), cam (nome), fullscreen (null = não existe nesse aparelho).
## on: back, music(v), sfx(v), cam, fullscreen.
static func options(hud, d: Dictionary, on: Dictionary) -> void:
	var body: VBoxContainer = hud.page("OPÇÕES", on.back)
	var row := Kit.hbox(body, 24)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := Kit.panel(row, Kit.CREAM, 24, 24)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := Kit.vbox(left, 18)
	_center_text(v, "SOM", 26, Kit.RED_DARK)
	var music := _volume_row(v, "note", "Música", d.music, on.music, "musica")
	music.set_meta("first", true)
	_volume_row(v, "ball8", "Efeitos", d.sfx, on.sfx, "efeitos")
	_center_text(v, "JOGO", 26, Kit.RED_DARK)
	var cam := _setting_row(v, "camera", "Câmera da partida")
	Kit.button(cam, "‹  %s  ›" % d.cam, on.cam, Kit.YELLOW, 24, "camera").custom_minimum_size.x = 260
	if d.fullscreen != null:
		var fs := _setting_row(v, "screen", "Tela cheia")
		Kit.button(fs, "LIGADA" if d.fullscreen else "DESLIGADA", on.fullscreen,
			Kit.FELT if d.fullscreen else Kit.CREAM, 24, "tela").custom_minimum_size.x = 260

	var credits := Kit.panel(row, Kit.SHADE, 24, 22)
	credits.custom_minimum_size.x = 380
	var cv := Kit.vbox(credits, 10)
	Kit.text(cv, "CRÉDITOS", 30, Kit.YELLOW, true, 8)
	for line in ["Um jogo da Lost Boys Studio", "Sons de sinuca: alex_jauk e freesound_community (Pixabay)",
			"Fontes: Ga Maamli (Sorkin Type), Alfa Slab One (JM Solé) e Shrikhand (Jonny Pinhorn), licença OFL", "Feito com Godot Engine"]:
		var l := Kit.text(cv, line, 20, Kit.LIGHT, false, 6)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Kit.spacer(cv)
	var ball := Kit.icon(cv, "ball8", 90)
	ball.size_flags_horizontal = Control.SIZE_SHRINK_CENTER

static func _setting_row(parent: Control, icon: String, label: String) -> HBoxContainer:
	var h := Kit.hbox(parent, 14)
	Kit.icon(h, icon, 44)
	var l := Kit.text(h, label, 26, Kit.INK, true)
	l.custom_minimum_size.x = 230
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	Kit.spacer(h, false)
	return h

## Linha de volume: ícone, nome, barra e a porcentagem (que muda junto, sem redesenhar a tela).
static func _volume_row(parent: Control, icon: String, label: String, value: float, on_change: Callable, id: String) -> HSlider:
	var h := Kit.hbox(parent, 14)
	Kit.icon(h, icon, 44)
	var l := Kit.text(h, label, 26, Kit.INK, true)
	l.custom_minimum_size.x = 150
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var pct := Label.new()
	var s := Kit.slider(h, value, func(v: float):
		pct.text = "%d%%" % roundi(v * 100)
		on_change.call(v), id)
	pct.text = "%d%%" % roundi(value * 100)
	pct.custom_minimum_size.x = 80
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pct.add_theme_font_size_override("font_size", 26)
	h.add_child(pct)
	return s

# ---------- Radiola (janela) ----------

## d: has_music, status, song, playing, paused, off, volume, count (discos), can_import, note.
## on: back, pause, next, power, volume(v), import, discs.
static func radiola(hud, d: Dictionary, on: Dictionary) -> void:
	var box: VBoxContainer = hud.popup("RADIOLA", Kit.WOOD, Kit.WOOD_DARK)
	hud.set_back(on.back)
	var row := Kit.hbox(box, 20)
	var disc := Kit.Vinyl.new()
	disc.custom_minimum_size = Vector2(170, 170)
	disc.playing = d.playing
	row.add_child(disc)
	var col := Kit.vbox(row, 12)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Visor de rádio antigo: fundo escuro, letras verdes.
	var lcd := Kit.panel(col, Color("16241a"), 12, 14)
	lcd.custom_minimum_size.x = 340
	var lv := Kit.vbox(lcd, 2)
	Kit.text(lv, d.status.to_upper(), 18, Color("9ef01a"), true)
	var song := Kit.text(lv, d.song, 30, Color("ccff33"), true)
	song.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	song.custom_minimum_size.x = 300
	song.clip_text = true
	var vol := Kit.hbox(col, 10)
	Kit.icon(vol, "note", 38)
	var pct := Kit.text(vol, "", 24, Kit.LIGHT, true, 6)
	var slider := Kit.slider(vol, d.volume, func(v: float):
		pct.text = "%d%%" % roundi(v * 100)
		on.volume.call(v), "volume")
	slider.custom_minimum_size.x = 200
	vol.move_child(pct, -1)
	pct.text = "%d%%" % roundi(d.volume * 100)
	pct.custom_minimum_size.x = 70

	var keys := Kit.hbox(box, 12)
	keys.alignment = BoxContainer.ALIGNMENT_CENTER
	var play := Kit.icon_button(keys, "play" if d.paused or d.off else "pause", on.pause, Kit.YELLOW, 76, "tocar")
	var nxt := Kit.icon_button(keys, "next", on.next, Kit.YELLOW, 76, "proxima")
	var pwr := Kit.icon_button(keys, "power", on.power, Kit.CREAM if d.off else Kit.RED, 76, "ligar")
	for k in [play, nxt, pwr]:
		k.disabled = not d.has_music
	play.disabled = not d.has_music or d.off

	# Discos: trazer músicas do aparelho e ver/escolher/tirar as que estão na radiola.
	var shelf := Kit.hbox(box, 12)
	var add := Kit.button(shelf, "Pôr disco", on.import, Kit.FELT, 24, "importar")
	add.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add.disabled = not d.can_import
	var list := Kit.button(shelf, "Discos (%d)" % d.count, on.discs, Kit.YELLOW, 24, "discos")
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.disabled = d.count == 0
	if d.note != "":
		var note := Kit.text(box, d.note, 20, Kit.INK, true)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.custom_minimum_size.x = 420
	(play if d.has_music else add).set_meta("first", true)
	Kit.button(box, "Voltar", on.back, Kit.CREAM, 26)

## Lista dos discos da radiola. Tocar no nome toca a música; "Tirar" só aparece nos importados.
## d: discs [{label, current, removable}], can_import. on: back, play(i), remove(i), import.
static func discos(hud, d: Dictionary, on: Dictionary) -> void:
	var box: VBoxContainer = hud.popup("DISCOS", Kit.WOOD, Kit.WOOD_DARK)
	hud.set_back(on.back)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(620, 330)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var rows := Kit.vbox(scroll, 8)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in d.discs.size():
		var disc: Dictionary = d.discs[i]
		var row := Kit.hbox(rows, 8)
		var pick := Kit.button(row, ("♪ " if disc.current else "") + disc.label, on.play.bind(i),
			Kit.YELLOW if disc.current else Kit.CREAM, 22, "disco_%d" % i)
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		pick.clip_text = true
		if disc.current:
			pick.set_meta("first", true)
		if disc.removable:
			Kit.button(row, "Tirar", on.remove.bind(i), Kit.RED, 20, "tirar_%d" % i)
	if not d.discs.any(func(x): return x.current) and not d.discs.is_empty():
		rows.get_child(0).get_child(0).set_meta("first", true)
	var keys := Kit.hbox(box, 12)
	Kit.button(keys, "Voltar", on.back, Kit.CREAM, 26).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var add := Kit.button(keys, "Pôr disco", on.import, Kit.FELT, 26, "importar")
	add.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add.disabled = not d.can_import

# ---------- Perks do roguelite (janela) ----------

## Três cartões lado a lado; tocar escolhe. perks: [{id, name, desc, icon, color}].
static func perks(hud, title: String, perks: Array, pick: Callable) -> void:
	var box: VBoxContainer = hud.popup(title, Kit.CREAM, Kit.FELT)
	var row := Kit.hbox(box, 16)
	var first := true
	for p in perks:
		var parts := Kit.card(row, pick.bind(p.id), Kit.CREAM, Vector2(230, 260), "perk_" + p.id)
		if first:
			parts[0].set_meta("first", true)
			first = false
		var v: VBoxContainer = parts[1]
		var head := Kit.banner(v, p.color, 96)
		Kit.icon(head, p.icon, 72, Color.TRANSPARENT, 0 if p.id == "anjo" else 6)
		_center_text(v, p.name, 24, Kit.INK)
		var d := _center_text(v, p.desc, 18, Color("5c4b51"))
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		Kit.spacer(v)
		_pill(v, "ESCOLHER", Kit.YELLOW, 20)
