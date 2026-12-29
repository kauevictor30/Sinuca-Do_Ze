@tool
extends Node3D
## Orquestra o jogo: menus, turnos e a ligação entre física, regras, bot, roguelite, rede e 3D.

const Table := preload("res://scripts/physics.gd")
const Rules := preload("res://scripts/rules.gd")
const RulesBar := preload("res://scripts/rules_bar.gd")
const Bot := preload("res://scripts/bot.gd")
const Run := preload("res://scripts/run.gd")
const View := preload("res://scripts/view.gd")
const Lobby := preload("res://scripts/lobby.gd")
const Hud := preload("res://scripts/hud.gd")
const Net := preload("res://scripts/net.gd")
const Economy := preload("res://scripts/economy.gd")
const Pad := preload("res://scripts/pad.gd")
const Skins := preload("res://scripts/skins.gd")
const Kit := preload("res://scripts/ui_kit.gd")
const Menus := preload("res://scripts/menus.gd")
const Cheat := preload("res://scripts/trapaca.gd")
const Manhas := preload("res://scripts/manhas.gd")
const Estilo := preload("res://scripts/estilo.gd")
const Discoteca := preload("res://scripts/discoteca.gd")
const Reforma := preload("res://scripts/reforma.gd")
## O adversário do clássico: um boneco de madeira (é ele quem vigia a trapaça).
const DUMMY := preload("res://cenas/personagens/boneco.tscn")
const BOT_NAMES := ["fácil", "médio", "difícil"]
const CLASSIC_RACK := [1, 9, 2, 10, 8, 3, 11, 4, 12, 5, 13, 6, 14, 7, 15]

## FIRING: engatilhando. CHEAT: mexendo numa bola com a mão. SOPRO: escolhendo a bola do sopro (Sinuca do Bar).
enum State { MENU, AIM, PLACE, ROLLING, BOT, WAIT, FIRING, CHEAT, SOPRO }
## CLASSIC = contra bot; RUN = roguelite (desafios e duelos); NET = contra amigo pela rede.
enum Mode { CLASSIC, RUN, NET }

var table := Table.new()
var rules: Rules ## Só existe quando há adversário (clássico, duelo do roguelite, rede).
var cheat := Cheat.new() ## Trapaça da partida atual (bola na mão, castigo).
var manhas := Manhas.new() ## O jeito do adversário do roguelite de complicar (cartola, crochê...).
var _caught_sneak := false ## Apertou PEGA LADRÃO! a tempo.
var run := Run.new()
var wallet := Economy.new()
var bet := 0 ## Dinheiro em jogo na partida atual (0 = modo livre).
var _bet_choice := 10
var _betting := true ## Clássico: valendo dinheiro (true) ou modo livre.
var _skin_sel := "" ## Taco selecionado na loja ("" = o equipado).
var _skin_note := "" ## Aviso da loja (comprou, falta dinheiro...).
var _music_picker: FileDialog ## Seletor de músicas (o do sistema quando existe; senão o do Godot).
var _music_back := Callable() ## Para onde a radiola volta depois de importar.
var _wobble := 0.0
var pad: Pad
var _pad_peak := 0.0 ## Força máxima do R2 nesta puxada (soltar taca com ela).
var _pad_cancel := false ## O apertado no meio da puxada: espera soltar o gatilho sem tacar.
var _last_power := 0.55 ## X sem puxar o R2 repete a força da última tacada.
var rival_skin := "classico" ## Taco do adversário (bot ou amigo): sorteado a cada partida, nunca igual ao seu.
## O que o pessoal do bar fala depois das tacadas (editável em dados/pitacos.tres).
var pitacos: PitacosDados = load("res://dados/pitacos.tres")
var view: View
var lobby: Lobby
var reforma: Reforma ## Modo Reforma: montar o salão do bar (móveis na grade).
var hud: Hud
var net: Net
var state := State.MENU
var mode := Mode.CLASSIC
var me := 0 ## Meu número nas regras: o convidado da rede é o jogador 1.
var level := 1
var aim := Vector2.RIGHT
var power := 0.0 ## Força enquanto o taco está sendo puxado (0 = solto).
var english := Vector2.ZERO ## Efeito escolhido na bolinha branca.
var elevation := 0.0 ## Inclinação do taco (radianos): pulo e massé.
var targets: Array = []
var match_id := 0
var paused := false
var _room_open := false
var _browsing := false
var _internet_line := ""
var _aim_sent := 0
var _sopro_pick := -1 ## Bola marcada para o sopro (controle e mouse).
var _pad_armed := true ## Controle no sopro: o analógico volta ao centro antes de trocar de novo.
var _walking := false ## Na partida: andando pelo bar (vez do adversário, ou a sua antes de voltar à mesa).
var _captured := false ## PC na mesa: mouse preso, mexer mira (segurar o clique e puxar para trás dá força).
var _pulling := false ## PC na mesa: clique segurado, puxando o taco.
const SHOT_CLOCK := 60.0 ## Segundos para tacar na sua vez; acabou, é falta.
var _clock := SHOT_CLOCK

func _ready() -> void:
	view = View.new()
	add_child(view)
	view.use_skin(wallet.skin)
	lobby = Lobby.new()
	lobby.view = view
	lobby.music = get_node_or_null("AudioStreamPlayer3D")
	lobby.volume = float(run.meta.music)
	lobby.wallet = wallet
	add_child(lobby)
	lobby.picked.connect(_on_lobby_pick)
	if Engine.is_editor_hint():
		# No editor só montamos o visual (bar, mesa e bolas); jogo, HUD e entrada ficam para o F5.
		set_physics_process(false)
		set_process(false)
		set_process_unhandled_input(false)
		table.rack(range(1, 16))
		view.build_balls(table)
		return
	get_tree().quit_on_go_back = false # o "voltar" do Android pausa em vez de fechar o jogo
	pad = Pad.new()
	add_child(pad)
	pad.device_changed.connect(func(using: bool):
		hud.pad_mode = using
		if using and hud.is_open():
			hud.focus_first())
	net = Net.new()
	add_child(net)
	net.rooms_changed.connect(func(): if _browsing: show_lan_rooms())
	net.internet_ready.connect(_on_internet_ready)
	net.wrong_version.connect(func():
		_leave_online()
		_menu("VERSÕES DIFERENTES\nO jogo de vocês dois não é o mesmo.\nInstalem a versão mais nova nos dois aparelhos.",
			[["Voltar", show_multiplayer]]), CONNECT_DEFERRED)
	# DEFERRED: estes avisos chegam no meio do processamento da rede; fechar a conexão ali mesmo
	# destruiria o objeto que ainda está avisando (o jogo caía quando o amigo saía da sala).
	var later := CONNECT_DEFERRED
	multiplayer.peer_connected.connect(_on_peer_joined, later)
	multiplayer.peer_disconnected.connect(func(_id): _net_lost(), later)
	multiplayer.server_disconnected.connect(_net_lost, later)
	multiplayer.connected_to_server.connect(func(): _menu("Conectado! Montando a mesa...", [["Sair", show_multiplayer]]), later)
	multiplayer.connection_failed.connect(func(): _menu(
		"Não achei a sala.\nConfira o código e se seu amigo está esperando.", [["Voltar", show_multiplayer]]), later)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	layer.add_child(hud)
	_load_style()
	view.cam_mode = int(run.meta.get("cam", view.cam_mode)) % View.CAM_NAMES.size()
	hud.cam_button.text = View.CAM_NAMES[view.cam_mode]
	if bool(run.meta.get("fullscreen", false)) and not OS.has_feature("mobile"):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	hud.shot.connect(_shoot)
	hud.power_changed.connect(func(p):
		power = p
		_refresh_aim())
	hud.spin_changed.connect(func(s):
		english = s
		_refresh_aim())
	hud.tilt_changed.connect(func(e):
		elevation = e
		_refresh_aim())
	hud.fine.connect(_nudge)
	hud.pause_pressed.connect(show_pause)
	hud.camera_pressed.connect(func(): hud.cam_button.text = view.cycle_camera())
	hud.cheat_pressed.connect(_on_cheat_pressed)
	hud.catch_pressed.connect(_on_catch_pressed)
	hud.walk_pressed.connect(_toggle_walk)
	_apply_volumes()
	reforma = Reforma.new()
	reforma.view = view
	reforma.wallet = wallet
	reforma.hud = hud
	add_child(reforma)
	reforma.closed.connect(lobby.refresh_spots) # o balcão ou a radiola podem ter mudado de lugar
	reforma.closed.connect(show_title)
	_rack(table) # a mesa do fundo já aparece do jeito do jogo salvo
	view.build_balls(table)
	show_title()

# ---------- Menus ----------
# O main só junta os dados e as ações; quem desenha cada tela é o menus.gd.
# Mapa: tela inicial (modos + dock) -> Clássico / Rei da Mesa / Multijogador / Tacos / Oficina /
# Opções / Radiola / Bar do Zé (andando pelo bar; mirar na mesa volta pra tela inicial).

## Prepara a tela para um menu: câmera passeando, controles de partida escondidos.
func _menu_mode() -> void:
	state = State.MENU
	paused = false
	view.hide_aim()
	view.orbit = true
	view.placing = false
	lobby.active = false
	hud.show_match(false)
	hud.show_pocket({})

func _menu(title: String, options: Array, accent := Kit.RED) -> void:
	_menu_mode()
	hud.dialog(title, options, accent)

## Fichas do canto da tela.
func _pocket() -> Dictionary:
	return {"money": wallet.money, "beers": wallet.beers, "chalk": int(run.meta.chalk)}

## Tela inicial: modos de jogo em cartões e o dock (bar, tacos, oficina, radiola, opções, sair).
func show_title() -> void:
	view.set_rival(null)
	_leave_online()
	view.preview_skin("")
	view.seated = false
	view.set_mood(0)
	_menu_mode()
	Menus.title(hud, _pocket(), {
		"classic": show_bots,
		"run": show_run,
		"net": show_multiplayer,
		"bar": show_menu,
		"reforma": show_reforma,
		"skins": show_skins,
		"shop": show_shop.bind(show_title),
		"radio": show_radiola.bind(show_title),
		"options": show_options.bind(show_title),
		"quit": _confirm_quit,
	})

## Reforma do salão: câmera de cima, móveis na grade. "Pronto" volta pra tela inicial.
func show_reforma() -> void:
	_menu_mode()
	hud.close()
	view.orbit = false
	reforma.open()

func _confirm_quit() -> void:
	_menu("JÁ VAI BAIXAR A PORTA, ZÉ?\nOs fregueses voltam amanhã.", [
		["Fico mais um pouco", show_title],
		["Sair do jogo", get_tree().quit, Kit.RED],
	])

## Sentado no bar; a mira escolhe o que fazer (mesa = modos, radiola = música, garrafa = beber).
func show_menu() -> void:
	_leave_online()
	view.preview_skin("")
	_menu_mode()
	hud.close()
	view.orbit = false
	view.seated = true
	view.set_mood(0)
	lobby.active = true
	hud.show_pocket(_pocket())

func _on_lobby_pick(id: String) -> void:
	if state != State.MENU:
		# Andando na partida: só a mesa responde, e só na sua vez (o mesmo que o F).
		if id == "mesa" and lobby.table_prompt != "":
			_go_to_table()
		return
	match id:
		"mesa":
			show_title()
		"radiola":
			show_radiola(show_menu)
		"freezer":
			show_freezer()

## Freezer do Zé: cada gelada que ele abre sai do estoque (R$ 10 pra repor).
func show_freezer() -> void:
	if wallet.money < Economy.BEER:
		_menu("CAIXA VAZIO, ZÉ\nRepor uma gelada custa R$ %d.\nGanhe umas partidas primeiro." % Economy.BEER, [["Voltar pro bar", show_menu]])
		return
	_menu("UMA GELADA, ZÉ?\nSai do estoque: R$ %d\nNo caixa: R$ %d" % [Economy.BEER, wallet.money], [
		["Abre uma! (R$ %d)" % Economy.BEER, func():
			wallet.buy_beer()
			show_menu()
			lobby.served()],
		["Agora não", show_menu],
	])

## Clássico numa tela só: valendo ou livre, qual bot e quanto apostar.
func show_bots() -> void:
	_menu_mode()
	if not wallet.can_bet():
		_betting = false
	if _betting:
		_bet_choice = wallet.clamp_bet(_bet_choice)
	_load_style()
	Menus.classic(hud, {
		"pocket": _pocket(),
		"estilo": Estilo.atual,
		"betting": _betting,
		"can_bet": wallet.can_bet(),
		"broke_msg": "Tá liso! Valendo precisa de R$ %d (ficha + aposta mínima)." % (Economy.FEE + Economy.STEP),
		"level": level,
		"bet": _bet_choice,
		"fee": Economy.FEE,
		"cover": Economy.COVER,
		"prize": wallet.prize(_bet_choice, level),
		"cost": Economy.FEE + _bet_choice,
	}, {
		"back": show_title,
		"estilo": func(e: int):
			run.meta.estilo = e
			run.save()
			_load_style()
			table = Table.new() # a mesa do fundo já mostra o jogo escolhido
			_rack(table)
			view.build_balls(table)
			show_bots(),
		"mode": func(on: bool):
			_betting = on
			show_bots(),
		"level": func(i: int):
			level = i
			show_bots(),
		"step": func(direction: int):
			_bet_choice = wallet.clamp_bet(_bet_choice + direction * Economy.STEP)
			show_bots(),
		"ten": func():
			_bet_choice = wallet.ten_percent()
			show_bots(),
		"play": func():
			if _betting:
				start_classic(level, _bet_choice)
			else:
				start_classic(level),
	})

## Jogo salvo (Sinuca do Bar é o padrão; o bilhar é a opção "familiar").
func _load_style() -> void:
	Estilo.atual = clampi(int(run.meta.get("estilo", Estilo.BOTECO)), Estilo.BOTECO, Estilo.BILHAR)

## Regras do jogo em uso (Strategy: as duas têm a mesma interface para o main).
func _new_rules() -> Rules:
	return RulesBar.new() if Estilo.atual == Estilo.BOTECO else Rules.new()

## Monta a mesa do jogo em uso: Sinuca do Bar (branca no centro, bolas nas tabelas) ou triângulo da Bola 8.
func _rack(t: Table) -> void:
	if Estilo.atual == Estilo.BOTECO:
		t.place(Vector2.ZERO, RulesBar.layout(Table.HALF_W, Table.HALF_H, Table.R))
	else:
		t.rack(CLASSIC_RACK)

## Revanche valendo: volta para a tela do clássico já no modo aposta.
func show_bet() -> void:
	_betting = true
	show_bots()

## Rei da Mesa: o mapa dos 8 andares e o que você leva pra corrida.
func show_run() -> void:
	_menu_mode()
	var ups: Array = []
	for id in Run.UPGRADES:
		ups.append({"name": Run.UPGRADES[id].name, "level": run.up(id), "max": Run.UPGRADES[id].max})
	var worlds: Array = []
	for w in run.campaign.mundos():
		worlds.append({"name": w.nome, "short": w.resumo, "color": w.cor, "icon": w.icone})
	var floors: Array = []
	for f in run.campaign.andares:
		floors.append({"duel": f.is_duel(), "boss": f.chefe != "", "world": run.campaign.mundos().find(f.mundo)})
	Menus.run(hud, {"pocket": _pocket(), "lives": 1 + run.up("vida"), "ups": ups, "worlds": worlds, "floors": floors}, {
		"back": show_title,
		"start": start_run,
		"shop": show_shop.bind(show_run),
	})

## Radiola (janela). back = para onde voltar (bar ou tela inicial). note = aviso no rodapé (importação).
func show_radiola(back := Callable(), note := "") -> void:
	if not back.is_valid():
		back = show_menu
	_menu_mode()
	var redo := func(action: Callable):
		action.call()
		show_radiola(back)
	var status := "Sem disco"
	if lobby.has_music():
		status = "Desligada" if lobby.is_off() else ("Pausada" if lobby.is_paused() else "Tocando")
	Menus.radiola(hud, {
		"has_music": lobby.has_music(),
		"status": status,
		"song": lobby.song_name() if lobby.has_music() else "Ponha um disco!",
		"playing": lobby.has_music() and not lobby.is_off() and not lobby.is_paused(),
		"paused": lobby.is_paused(),
		"off": lobby.is_off(),
		"volume": lobby.volume,
		"count": lobby.discos.size(),
		"can_import": lobby.can_import(),
		"note": note,
	}, {
		"back": back,
		"pause": redo.bind(lobby.music_pause),
		"next": redo.bind(lobby.music_next),
		"power": redo.bind(lobby.music_power),
		"volume": _set_volume.bind("music"),
		"import": _pick_music.bind(func(n: String): show_radiola(back, n)),
		"discs": show_discos.bind(back),
	})

## Lista de discos. back = para onde a radiola volta (a lista sempre volta pra radiola).
func show_discos(back: Callable) -> void:
	var discs := []
	for i in lobby.discos.size():
		discs.append({
			"label": lobby.discos.label(i),
			"current": lobby.has_music() and i == lobby.track_index() and not lobby.is_off(),
			"removable": lobby.discos.is_imported(i),
		})
	if discs.is_empty():
		show_radiola(back)
		return
	Menus.discos(hud, {"discs": discs, "can_import": lobby.can_import()}, {
		"back": show_radiola.bind(back),
		"play": func(i: int):
			lobby.play_index(i)
			show_discos(back),
		"remove": func(i: int):
			hud.dialog("TIRAR DISCO?\n%s\n\nO arquivo original continua no aparelho." % lobby.discos.label(i), [
				["Tirar", func():
					lobby.remove_music(i)
					show_discos(back), Kit.RED],
				["Voltar", show_discos.bind(back)],
			]),
		"import": _pick_music.bind(func(_n: String): show_discos(back)), # a lista não tem rodapé
	})

## Abre o seletor de arquivos. Ao escolher, importa e chama after(note) com o resumo.
## (Lambda e não bind: o bind põe os argumentos dele depois do note, trocando a ordem.)
## Com use_native_dialog o Godot usa o seletor do sistema (Android, portal do Linux/Flatpak/Snap)
## e, onde não existe, cai no FileDialog dele mesmo.
func _pick_music(after: Callable) -> void:
	if _music_picker == null:
		_music_picker = FileDialog.new()
		_music_picker.title = "Escolha as músicas"
		_music_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILES
		_music_picker.access = FileDialog.ACCESS_FILESYSTEM
		_music_picker.use_native_dialog = true
		_music_picker.filters = PackedStringArray(Discoteca.FILTERS)
		_music_picker.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_MUSIC)
		_music_picker.files_selected.connect(_on_music_picked)
		add_child(_music_picker)
	_music_back = after
	_music_picker.popup_file_dialog()

func _on_music_picked(paths: PackedStringArray) -> void:
	var note := _import_note(lobby.import_music(paths))
	if _music_back.is_valid():
		_music_back.call(note)

## Resumo da importação pro rodapé da radiola.
static func _import_note(r: Dictionary) -> String:
	var parts := []
	if r.added > 0:
		parts.append("%d música%s na radiola!" % [r.added, "" if r.added == 1 else "s"])
	if r.repeated > 0:
		parts.append("%d já estava%s aqui." % [r.repeated, "" if r.repeated == 1 else "m"])
	var bad: Array = r.invalid
	if not bad.is_empty():
		var names := ", ".join(bad.slice(0, 2))
		if bad.size() > 2:
			names += " e mais %d" % (bad.size() - 2)
		parts.append("Não deu pra tocar: %s (use MP3, OGG ou WAV)." % names)
	return " ".join(parts)

## Só troca a tela (não mexe no estado), então serve tanto no menu quanto na pausa.
func show_options(back: Callable) -> void:
	Menus.options(hud, {
		"music": float(run.meta.music),
		"sfx": float(run.meta.sfx),
		"cam": View.CAM_NAMES[view.cam_mode],
		"fullscreen": null if OS.has_feature("mobile") else _is_fullscreen(),
	}, {
		"back": back,
		"music": _set_volume.bind("music"),
		"sfx": _set_volume.bind("sfx"),
		"cam": func():
			hud.cam_button.text = view.cycle_camera()
			run.meta.cam = view.cam_mode
			run.save()
			show_options(back),
		"fullscreen": func():
			_set_fullscreen(not _is_fullscreen())
			show_options(back),
	})

## Barras de volume: aplica na hora e salva. key = "music" ou "sfx".
func _set_volume(value: float, key: String) -> void:
	run.meta[key] = clampf(value, 0.0, 1.0)
	run.save()
	_apply_volumes()

func _apply_volumes() -> void:
	lobby.set_volume(float(run.meta.music))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(&"Efeitos"), linear_to_db(maxf(float(run.meta.sfx), 0.0001)))

func _is_fullscreen() -> bool:
	var m := DisplayServer.window_get_mode()
	return m == DisplayServer.WINDOW_MODE_FULLSCREEN or m == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN

func _set_fullscreen(on: bool) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)
	run.meta.fullscreen = on
	run.save()

## Loja de tacos: o taco escolhido gira na vitrine à esquerda; lista e compra à direita.
func show_skins() -> void:
	_menu_mode()
	if not Skins.LIST.has(_skin_sel):
		_skin_sel = wallet.skin
	view.preview_skin(_skin_sel)
	var items: Array = []
	for id in Skins.LIST:
		var s: Dictionary = Skins.LIST[id]
		items.append({"id": id, "name": s.name, "rarity": s.rarity, "color": Skins.RARITY[s.rarity].color,
			"status": "EM USO" if wallet.skin == id else ("TEM" if wallet.owns(id) else "R$ %d" % s.price)})
	var sel: Dictionary = Skins.LIST[_skin_sel]
	var action := "Em uso ✓"
	if wallet.skin != _skin_sel:
		action = "Usar este taco" if wallet.owns(_skin_sel) else "Comprar por R$ %d" % sel.price
	Menus.skins(hud, {
		"pocket": _pocket(),
		"sel": _skin_sel,
		"items": items,
		"detail": {"name": sel.name, "rarity": Skins.RARITY[sel.rarity].name, "color": Skins.RARITY[sel.rarity].color,
			"desc": sel.desc, "action": action, "can": wallet.skin != _skin_sel},
		"note": _skin_note,
	}, {
		"back": func():
			_skin_sel = ""
			_skin_note = ""
			view.preview_skin("")
			show_title(),
		"select": func(id: String):
			_skin_sel = id
			_skin_note = ""
			show_skins(),
		"act": _skin_act,
	})

func _skin_act() -> void:
	var id := _skin_sel
	var price: int = Skins.LIST[id].price
	if wallet.skin == id:
		return
	if wallet.owns(id):
		wallet.equip(id)
		view.use_skin(id)
		_skin_note = ""
	elif wallet.buy_skin(id, price):
		view.use_skin(id)
		view.sfx.play("clink", 0.8)
		_skin_note = "Comprado! Já está em uso."
	else:
		_skin_note = "Falta R$ %d. Ganhe umas apostas e volte." % (price - wallet.money)
	show_skins()

## Oficina: melhorias permanentes do Rei da Mesa. back = de onde veio (tela inicial ou Rei da Mesa).
func show_shop(back := Callable()) -> void:
	if not back.is_valid():
		back = show_title
	_menu_mode()
	var items: Array = []
	for id in Run.UPGRADES:
		var u: Dictionary = Run.UPGRADES[id]
		items.append({"id": id, "name": u.name, "desc": u.desc, "level": run.up(id), "max": u.max, "cost": u.cost})
	Menus.shop(hud, {"pocket": _pocket(), "chalk": int(run.meta.chalk), "items": items}, {
		"back": back,
		"buy": func(id: String):
			if run.buy(id):
				view.sfx.play("chalk", 0.8)
			show_shop(back),
	})

## Pausa: no jogo contra o bot o tempo para; na rede a partida segue (o amigo não fica esperando).
func show_pause() -> void:
	if state == State.MENU:
		return
	paused = mode != Mode.NET
	hud.show_aim_controls(false)
	hud.dialog("PAUSA", [
		["Continuar", _resume, Kit.FELT],
		["Câmera: " + View.CAM_NAMES[view.cam_mode], func():
			hud.cam_button.text = view.cycle_camera()
			show_pause()],
		["Opções", show_options.bind(show_pause)],
		["Desistir da partida", func():
			view.sfx.play("cue_down", 0.8)
			show_title(), Kit.RED],
	])

func _toggle_pause() -> void:
	if hud.is_open():
		_resume()
	else:
		show_pause()

func _resume() -> void:
	paused = false
	hud.close()
	hud.show_aim_controls(state == State.AIM or state == State.PLACE)

## Voltar (Esc, O do controle, voltar do Android): a tela aberta decide; sem tela, pausa a partida.
func _go_back() -> void:
	if hud.is_open():
		if not hud.press_back() and state != State.MENU:
			_resume()
	elif state != State.MENU:
		show_pause()
	elif view.seated:
		show_title()

# ---------- Partidas ----------

## stake > 0 = partida valendo: ficha e aposta saem da carteira na hora.
func start_classic(bot_level: int, stake := 0) -> void:
	mode = Mode.CLASSIC
	me = 0
	level = bot_level
	bet = stake
	if stake > 0:
		wallet.pay_in(stake)
	_load_style()
	rules = _new_rules()
	manhas = Manhas.new()
	table = Table.new()
	_rack(table)
	view.set_mood(0)
	view.set_rival(DUMMY)
	_begin_table()
	_next_turn()

func start_run() -> void:
	mode = Mode.RUN
	me = 0
	# O Rei da Mesa é montado em cima da Bola 8 (duelos, manhas, perks): roda sempre no bilhar.
	# Ao voltar para o menu, o jogo salvo volta (_load_style).
	Estilo.atual = Estilo.BILHAR
	run.start()
	_start_floor()

## Andar ímpar: limpar a mesa com tacadas contadas. Andar par: duelo de Bola 8 contra um bot.
func _start_floor() -> void:
	table = Table.new()
	run.setup_floor(table)
	rules = _new_rules() if run.is_duel() else null
	manhas = Manhas.new(run.floor_data().manha if run.is_duel() else 0)
	level = run.bot_level()
	view.set_mood(2 if run.boss() != "" else 1)
	var world := run.world()
	view.set_world(world.cena, run.floor_data().segundo_andar)
	view.set_rival(run.floor_data().personagem if run.is_duel() else null)
	_begin_table()
	var lines: Array = []
	if run.new_world(): # chegou num mundo novo: apresenta a regra dele
		lines.append(world.regra)
	if run.boss() != "":
		lines.append("CHEFE: " + run.boss())
	var traps := run.trap_names()
	if not traps.is_empty():
		lines.append("Na mesa: " + ", ".join(traps) + ".")
	if run.is_duel():
		lines.append("Duelo contra %s: encaçape suas bolas e a 8 antes dele." % run.duelist())
		if manhas.describe(run.duelist()) != "":
			lines.append(manhas.describe(run.duelist()))
	if lines.is_empty():
		_next_turn()
		return
	var head := ("MUNDO %d: %s" % [run.campaign.mundos().find(world) + 1, world.nome.to_upper()]) if run.new_world() \
		else "ANDAR %d" % run.floor_num
	_menu("%s\n%s" % [head, "\n\n".join(lines)], [["Encarar", _next_turn]], world.cor)

func _begin_table() -> void:
	view.preview_skin("")
	var others: Array = Skins.LIST.keys().filter(func(id): return id != wallet.skin)
	rival_skin = others.pick_random()
	match_id += 1
	paused = false
	view.seated = false
	lobby.active = false
	hud.close()
	view.build_balls(table)
	view.sfx.play("rack", 0.8)
	cheat = Cheat.new()
	view.spectating = false

func _next_turn() -> void:
	hud.close()
	hud.show_match(true)
	view.orbit = false
	english = Vector2.ZERO
	elevation = 0.0
	hud.spin_pad.reset()
	power = 0.0
	_clock = SHOT_CLOCK
	if mode == Mode.NET and multiplayer.is_server():
		_net_turn.rpc(table.state(), rules.to_array())
	if rules and rules.turn == cheat.grounded: # de castigo pela trapaça: a vez passa direto
		cheat.grounded = -1
		rules.turn = 1 - rules.turn
		rules.ball_in_hand = false
		view.announce("DE CASTIGO!", Color("ef233c"))
	if rules and rules.turn == me:
		cheat.new_turn()
		view.spectating = false
		view.rival_go_home()
	if view.rival: # na sua vez ele vigia (e se distrai); na dele, só olha a mesa
		view.rival.vigiar(rules != null and rules.turn == me)
	if mode == Mode.RUN: # praia: o vento muda a cada vez; o pano mostra vento + ladeira
		run.shuffle_wind(table)
		view.show_flow(table.wind, table.tilt)
		if rules: # manha do adversário: cartola/coroa na sua vez, tira na dele
			var news := manhas.my_turn(table, rules, me) if rules.turn == me else ""
			if rules.turn != me:
				manhas.rival_turn(table)
			view.traps.cover(table, manhas.cover_look())
			if news != "":
				view.announce(news, Color("ffc300"))
	view.wear(rival_skin if rules and rules.turn != me else wallet.skin)
	_update_info()
	if rules and rules.sopro and not rules.sopro_choices(table.balls).is_empty():
		_start_sopro()
		return
	if rules:
		rules.sopro = false
	if rules and rules.turn != me:
		hud.show_aim_controls(false)
		if mode == Mode.NET:
			state = State.WAIT
			view.hide_aim()
		else:
			_bot_turn()
		return
	state = State.PLACE if rules and rules.ball_in_hand else State.AIM
	if state == State.PLACE:
		hud.callout("BOLA NA MÃO  •  toque na mesa para pôr a branca")
	view.placing = state == State.PLACE
	hud.show_aim_controls(not _walking)
	if randf() < 0.35:
		view.sfx.play("chalk", 0.5) # de vez em quando o jogador passa giz antes de mirar
	# A mira começa numa bola que vale acertar (na Sinuca do Bar, nunca numa sua).
	var cue: Dictionary = table.ball(0)
	var valid: Array = rules.legal_targets(table.balls, me) if rules else []
	for b in table.balls:
		if b.alive and b.num != 0 and (valid.is_empty() or valid.has(b.num)):
			aim = (b.pos - cue.pos).normalized()
			break
	_refresh_aim()

## Lembrete curto da regra do mundo no topo da tela (o "dica" do mundo; com vento, a força dele).
func _world_hint() -> String:
	var w := table.wind.length()
	if w > 0.0:
		return "  |  Vento %s" % ("forte" if w > 0.15 else ("médio" if w > 0.08 else "fraco"))
	var hint: String = run.world().dica
	return "  |  " + hint if hint != "" else ""

func _opponent() -> String:
	match mode:
		Mode.NET:
			return "Amigo"
		Mode.RUN:
			return run.duelist()
	return "O Boneco"

## Placar no topo: duelo (1 contra 1) ou desafio (limpar a mesa). Chamado a cada vez e a cada bola que cai.
func _update_info() -> void:
	if state != State.PLACE and state != State.SOPRO:
		hud.callout("")
	if table == null:
		return
	var tags := _info_tags()
	if rules == null: # desafio do roguelite: limpar a mesa
		var w := run.world()
		var balls: Array = []
		for b in table.balls:
			if b.num != 0:
				balls.append([b.num, b.alive])
		hud.placar.desafio({"icon": w.icone, "color": w.cor, "world": w.nome,
			"floor": "Andar %d/%d" % [run.floor_num, run.floor_count()], "lives": run.lives,
			"shots": run.shots, "balls": balls, "tags": tags})
		return
	var potted: Array = []
	for b in table.balls:
		if not b.alive and b.num != 0:
			potted.append(b.num)
	var sub := "PARTIDA LIVRE"
	match mode:
		Mode.RUN:
			sub = "ANDAR %d/%d" % [run.floor_num, run.floor_count()]
			tags.push_front({"icon": "heart", "text": "x%d" % run.lives})
		Mode.NET:
			sub = "ONLINE"
		_:
			if bet > 0:
				sub = "VALENDO R$ %d" % bet
	var rival_color: Color = view.rival.camisa if view.rival else Kit.RED
	hud.placar.duelo({
		"left": _side("Você", Kit.SKY, me, potted, "SUA VEZ"),
		"right": _side(_opponent(), rival_color, 1 - me, potted, "VEZ DELE"),
		"score": [rules.score(me, table.balls), rules.score(1 - me, table.balls)],
		"sub": sub, "foul": rules.foul, "tags": tags})

func _side(name: String, color: Color, player: int, potted: Array, turn_text: String) -> Dictionary:
	return {"name": name, "color": color, "group": rules.group[player], "potted": potted,
		"balls": rules.card_balls(player), "active": rules.turn == player, "turn_text": turn_text}

## Etiquetas embaixo do placar: regra do mundo (vento/dica) e perks.
func _info_tags() -> Array:
	var tags: Array = []
	if mode != Mode.RUN:
		return tags
	var hint := _world_hint().trim_prefix("  |  ")
	if hint != "":
		tags.append({"icon": run.world().icone, "color": run.world().cor, "text": hint})
	for id in run.perks:
		var p := run.campaign.perk(id)
		var n := run.perk(id)
		tags.append({"icon": p.icone, "color": p.mundo.cor if p.mundo else Kit.PURPLE,
			"text": p.nome + (" x%d" % n if n > 1 else "")})
	return tags

## Espera sem travar; devolve false se a partida acabou (ou o jogador saiu) nesse meio-tempo.
func _wait(seconds: float) -> bool:
	var current := match_id
	await get_tree().create_timer(seconds).timeout
	while paused and current == match_id:
		await get_tree().process_frame
	return current == match_id

## Vez do bot: o personagem dele anda até atrás da branca, se debruça, pensa e taca.
## Os tempos são de propósito: dá para ver o que ele vai fazer (e torcer contra).
func _bot_turn() -> void:
	state = State.BOT
	view.hide_aim()
	if not await _wait(0.7):
		return
	var choices := rules.legal_targets(table.balls, rules.turn)
	if rules.ball_in_hand:
		_bot_place(choices)
		view.sync(table, 0.0)
	elif await _sneak(choices):
		return # pego no flagra: perdeu a vez
	var shot := Bot.choose(table, choices, level)
	var walk := view.rival_go_shoot(table.ball(0).pos, shot.dir)
	if not await _wait(walk + 0.35):
		return
	view.rival_aim(table, shot.dir, shot.power)
	if not await _wait(0.6): # se ajeita na mesa
		return
	if view.rival: # ensaia a tacada (2 ou 3 vezes) e pensa um pouco
		if not await _wait(view.waggle(randi_range(2, 3)) + randf_range(0.2, 0.6)):
			return
	elif not await _wait(randf_range(1.3, 2.1)):
		return
	_fire(shot.dir, shot.power, Vector2.ZERO)
	if not await _wait(0.45):
		return
	if view.rival:
		view.rival.soltar()
	if await _wait(0.5) and state == State.ROLLING:
		view.rival_go_home() # volta para o lugar enquanto as bolas rolam

## Ajeitadinha (Tião Malandro): antes de tacar, ele empurra uma bola dele para perto da caçapa.
## A bola desliza devagar e o botão PEGA LADRÃO! aparece: pegou a tempo, a bola volta e ele
## perde a vez. Devolve true se ele foi pego (a vez já passou).
func _sneak(choices: Array) -> bool:
	var pick := manhas.sneak_pick(table, choices)
	if pick.is_empty():
		return false
	var ball: Dictionary = table.ball(pick.num)
	var id := match_id
	_caught_sneak = false
	hud.catch_button.visible = true
	var slide := create_tween()
	slide.tween_method(func(p: Vector2):
		ball.pos = p
		view.sync(table, 0.0), pick.from, pick.to, 0.9).set_trans(Tween.TRANS_SINE)
	var left := 1.7 # tempo para reagir
	while left > 0.0 and not _caught_sneak:
		if not await _wait(0.05):
			slide.kill()
			hud.catch_button.visible = false
			return true
		left -= 0.05
	hud.catch_button.visible = false
	if id != match_id or not _caught_sneak:
		return false
	slide.kill()
	ball.pos = pick.from
	view.sync(table, 0.0)
	view.announce("PEGO NO FLAGRA!", Color("ef233c"))
	view.sfx.play("lose", 0.6, 1.3)
	if view.rival:
		view.rival.lamentar()
	rules.turn = me
	rules.ball_in_hand = true # o castigo dele: bola na sua mão
	await _wait(0.9)
	_next_turn()
	return true

func _on_catch_pressed() -> void:
	_caught_sneak = true

## Coloca a branca alinhada atrás de uma bola alvo, na direção de uma caçapa.
func _bot_place(choices: Array) -> void:
	var obj: Dictionary = table.ball(choices.pick_random())
	var best: Vector2 = table.pockets()[0]
	for p in table.pockets():
		if p.distance_to(obj.pos) < best.distance_to(obj.pos):
			best = p
	table.respot_cue(obj.pos - (best - obj.pos).normalized() * 0.25)

# ---------- Sopro (Sinuca do Bar) ----------
# Depois de uma falta, quem ganha a vez derruba de graça uma bola de quem errou e então joga.

func _start_sopro() -> void:
	var choices := rules.sopro_choices(table.balls)
	hud.show_aim_controls(false)
	view.hide_aim()
	if rules.turn == me:
		state = State.SOPRO
		view.placing = true # vista de cima: dá para ver e tocar em todas as bolas
		_pick_sopro(choices[0])
		hud.callout("SOPRO!  •  toque na bola dele que você quer derrubar de graça")
	elif mode == Mode.NET:
		state = State.WAIT # o amigo escolhe lá; o anfitrião aplica (_net_sopro)
	else:
		_bot_sopro(choices)

func _pick_sopro(num: int) -> void:
	_sopro_pick = num
	view.mark_ball(table, num)

## O bot sopra a bola sua mais difícil de derrubar na tacada: a mais longe das caçapas.
func _bot_sopro(choices: Array) -> void:
	state = State.BOT
	if not await _wait(0.9):
		return
	var best: int = choices[0]
	var best_far := -1.0
	for num in choices:
		var pos: Vector2 = table.ball(num).pos
		var near := INF
		for p in table.open_pockets():
			near = minf(near, pos.distance_to(p))
		if near > best_far:
			best_far = near
			best = num
	_pick_sopro(best)
	if await _wait(0.6):
		_do_sopro(best)

## Você escolheu a bola (toque, mouse ou controle). O convidado da rede só pede ao anfitrião.
func _choose_sopro(num: int) -> void:
	if state != State.SOPRO or not rules.sopro_choices(table.balls).has(num):
		return
	if mode == Mode.NET and not multiplayer.is_server():
		state = State.WAIT
		view.mark_ball(table, -1)
		view.placing = false
		_net_sopro.rpc_id(1, num)
		return
	_do_sopro(num)

## A bola escorrega até a caçapa mais perto e cai. Depois: acabou o jogo ou quem soprou joga.
func _do_sopro(num: int) -> void:
	state = State.WAIT
	hud.callout("")
	view.placing = false
	view.mark_ball(table, -1)
	var b: Dictionary = table.ball(num)
	var pocket: Vector2 = table.open_pockets()[0]
	for p in table.open_pockets():
		if p.distance_to(b.pos) < pocket.distance_to(b.pos):
			pocket = p
	var lip: Vector2 = pocket + (b.pos - pocket).normalized() * table.pocket_radius * 1.2
	var host := mode == Mode.NET and multiplayer.is_server()
	view.sfx.play("chalk", 0.6)
	var slide := create_tween()
	slide.tween_method(func(at: Vector2):
		b.pos = at
		view.sync(table, 0.0)
		if host:
			_net_frame.rpc(table.snapshot()), b.pos, lip, 0.55).set_trans(Tween.TRANS_SINE)
	if not await _wait(0.6):
		slide.kill()
		return
	table._pot(b, pocket)
	for e in table.events:
		view.react(e)
	if host:
		_net_events.rpc(table.events)
	table.events.clear()
	table.potted.clear() # o sopro não é tacada: não conta para a próxima
	view.announce("SOPRO!", Color("ffd60a"))
	rules.check_end(table.balls)
	rules.sopro = false
	_update_info()
	if not await _wait(0.8):
		return
	if rules.winner >= 0:
		_match_over()
	else:
		_next_turn()

## Convidado escolheu a bola do sopro: o anfitrião confere se vale e aplica.
@rpc("any_peer", "call_remote", "reliable")
func _net_sopro(num: int) -> void:
	if not multiplayer.is_server() or mode != Mode.NET or state != State.WAIT or rules.turn == me:
		return
	if rules.sopro_choices(table.balls).has(num):
		_do_sopro(num)

## Tacada do jogador local. Bêbado, a mão treme: a mira balança e ainda sai um errinho aleatório.
func _shoot(strength: float) -> void:
	if not paused and (state == State.AIM or state == State.PLACE):
		var shaky := _aim_now().rotated(randfn(0.0, 0.07 * wallet.impairment()))
		_last_power = strength
		wallet.sober(0.25)
		_fire(shaky, strength, english, elevation)

## Mira com o balanço da bebedeira (é ela que aparece na tela e que vale na tacada).
func _aim_now() -> Vector2:
	var k := wallet.impairment()
	return aim.rotated((sin(_wobble * 1.3) * 0.08 + sin(_wobble * 3.1) * 0.02) * k)

func _process(delta: float) -> void:
	wallet.drunk = maxf(0.0, wallet.drunk - delta / 120.0) # o tempo cura devagar (salva na próxima tacada)
	view.set_drunk(wallet.impairment())
	_sync_walk()
	_sync_walk_button()
	_sync_capture()
	lobby.show_keys = not pad.using
	_tick_clock(delta)
	hud.hint.text = _hint_text()
	_cheat_tick()
	if state == State.SOPRO and not paused and not hud.is_open():
		_pad_aim(delta)
		return
	if paused or hud.is_open() or (state != State.AIM and state != State.PLACE):
		return
	if wallet.impairment() > 0.0:
		_wobble += delta
		_refresh_aim()
	_pad_aim(delta)
	_desk_keys(delta)

## Relógio da tacada: corre na sua vez de mirar ou pôr a branca (parado na pausa e nas janelas).
func _tick_clock(delta: float) -> void:
	var mine := rules != null and rules.turn == me and (state == State.AIM or state == State.PLACE)
	if not mine:
		hud.show_clock(-1.0)
		return
	if not paused and not hud.is_open():
		_clock -= delta
	hud.show_clock(_clock)
	if _clock <= 0.0:
		_time_out()

func _time_out() -> void:
	view.hide_aim()
	hud.show_aim_controls(false)
	if mode == Mode.NET and not multiplayer.is_server():
		state = State.WAIT # quem resolve é o anfitrião
		_net_time_out.rpc_id(1)
		return
	_apply_time_out()

func _apply_time_out() -> void:
	rules.time_out()
	view.placing = false
	view.announce("TEMPO ESGOTADO!", Color("ef233c"))
	_next_turn()

@rpc("any_peer", "call_remote", "reliable")
func _net_time_out() -> void:
	# Só vale o convidado avisando que o tempo dele acabou, na vez dele.
	if not multiplayer.is_server() or mode != Mode.NET or state != State.WAIT or rules.turn == me:
		return
	_apply_time_out()

## PC na mesa: WASD escolhe o efeito e Z/X ajustam a mira.
func _desk_keys(delta: float) -> void:
	if not _captured:
		return
	var spin := Vector2(_key_axis(KEY_A, KEY_D) + _key_axis(KEY_LEFT, KEY_RIGHT),
		_key_axis(KEY_W, KEY_S) + _key_axis(KEY_UP, KEY_DOWN))
	if spin != Vector2.ZERO:
		hud.spin_pad.move_by(spin * delta * 1.2)
	var fine := _key_axis(KEY_Z, KEY_X)
	if fine != 0.0:
		_nudge(fine * delta * 0.05)

func _key_axis(minus: Key, plus: Key) -> float:
	return float(Input.is_physical_key_pressed(plus)) - float(Input.is_physical_key_pressed(minus))

## Jogando de mouse e teclado (no celular é o toque; com o controle, o controle).
func _mouse_play() -> bool:
	return lobby.uses_mouse_look() and not pad.using

func _my_turn() -> bool:
	return rules != null and rules.turn == me

## Andar pelo bar na partida (contra alguém, no mouse ou no toque): na vez dele sempre; na sua,
## até voltar (F, ou o botão Jogar no celular). A mesa volta sozinha quando precisa de você (sopro, trapaça, PEGA LADRÃO!).
func _sync_walk() -> void:
	if state == State.MENU:
		_walking = false # no menu quem cuida do lobby é o show_menu
		lobby.in_match = false
		return
	var want := false
	if not pad.using and rules != null and not paused and not hud.is_open() and not hud.catch_button.visible:
		match state:
			State.BOT, State.WAIT:
				want = true
			State.ROLLING, State.FIRING:
				want = not _my_turn() # a tacada dele: rolando, você continua andando
			State.AIM, State.PLACE:
				want = _walking # a sua vez começa onde você estiver; F leva à mesa
	_set_walking(want)
	lobby.table_prompt = "Voltar para a mesa" if _my_turn() and (state == State.AIM or state == State.PLACE) else ""

## Celular: o botão que faz o papel do F.
func _sync_walk_button() -> void:
	hud.walk_button.visible = not lobby.uses_mouse_look() and not pad.using and _my_turn() \
		and (state == State.AIM or state == State.PLACE) and not paused and not hud.is_open()
	hud.walk_button.text = "Jogar" if _walking else "Andar"

func _toggle_walk() -> void:
	if _walking:
		_go_to_table()
	else:
		_set_walking(true) # levanta e vai andar

## Volta para a mesa mirando onde você estava olhando: o ponto da mesa no centro da tela.
## Olhando para fora da mesa (ou bem na branca), mira de onde você está para a branca.
func _go_to_table() -> void:
	var cue: Vector2 = table.ball(0).pos
	var eye := view.seat.origin
	var look := -view.seat.basis.z
	var aim_at := cue + (cue - Vector2(eye.x, eye.z)) # atrás da branca, na linha de quem chega
	if look.y < -0.01:
		var hit := eye + look * ((Table.R - eye.y) / look.y)
		var spot := Vector2(hit.x, hit.z)
		if absf(spot.x) <= Table.HALF_W and absf(spot.y) <= Table.HALF_H and spot.distance_to(cue) > Table.R * 2.0:
			aim_at = spot
	if aim_at.distance_to(cue) > 0.001:
		aim = (aim_at - cue).normalized()
	_set_walking(false)

func _set_walking(on: bool) -> void:
	if on == _walking:
		return
	_walking = on
	lobby.in_match = true # andando de novo, continua de onde parou
	view.seated = on
	lobby.active = on # prende o mouse para olhar; desligado, solta
	if (state == State.AIM or state == State.PLACE) and not paused and not hud.is_open():
		hud.show_aim_controls(not on) # longe da mesa a barra de força não pode dar tacada
	_refresh_aim() # andando esconde o taco; na mesa mostra a mira

## Na mesa mirando, o mouse fica preso (mexer = mirar). Saiu da mira: solta e desiste da puxada.
func _sync_capture() -> void:
	var want := _mouse_play() and state == State.AIM and not _walking and not paused and not hud.is_open()
	if want == _captured:
		return
	_captured = want
	if want:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif not _walking:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE # andando, o lobby é quem prende o mouse
	_stop_pull()

func _stop_pull() -> void:
	_pulling = false
	power = 0.0
	hud.power_bar.display(0.0)

## Teclas e mouse do PC na partida. Devolve true quando usou o evento.
func _desk_input(event: InputEvent) -> bool:
	if not _mouse_play():
		return false
	var key: Key = event.physical_keycode if event is InputEventKey and event.pressed and not event.echo else KEY_NONE
	if key == KEY_F and (state == State.AIM or state == State.PLACE) and (_walking or _captured):
		_toggle_walk()
		return true
	if not _captured:
		return false
	match key:
		KEY_R:
			hud.spin_pad.reset()
			english = Vector2.ZERO
			elevation = 0.0
			_refresh_aim()
			return true
		KEY_C:
			hud.cam_button.text = view.cycle_camera()
			return true
		KEY_T:
			if hud.cheat_button.visible:
				_on_cheat_pressed()
			return true
	if event is InputEventMouseMotion:
		if _pulling:
			# Puxar o mouse para trás (para baixo) recua o taco; empurrar para frente devolve.
			power = clampf(power + event.relative.y * 0.004, 0.0, 1.0)
			hud.power_bar.display(power)
			_refresh_aim()
		else:
			_nudge(event.relative.x * (0.0006 if Input.is_key_pressed(KEY_SHIFT) else 0.003))
		return true
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_pulling = true
			elif _pulling:
				var strength := power
				_stop_pull()
				if strength > 0.03:
					_shoot(strength)
				else:
					_refresh_aim()
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed and _pulling:
			_stop_pull() # cancela: o taco volta sem bater
			_refresh_aim()
		return true
	return false

## Dica de botões no rodapé, de acordo com o que está na tela e com o aparelho em uso.
func _hint_text() -> String:
	if hud.is_open():
		return "D-pad: escolher  •  X: confirmar  •  O: voltar" if pad.using else ""
	if state == State.MENU and view.seated:
		if pad.using:
			return "Analógico esquerdo: andar  •  direito: olhar  •  X: interagir com o que está na mira"
		if lobby.uses_mouse_look():
			return "" # o painel de teclas do bar (lobby.gd) mostra
		return "Joystick: andar  •  arraste: olhar  •  toque no que está na mira"
	if state == State.CHEAT and not hud.is_open():
		return "Arraste uma bola até a caçapa sem ele ver!  •  Amarelo = ele está virando: solte!"
	if _mouse_play():
		if _walking:
			if _my_turn() and (state == State.AIM or state == State.PLACE):
				return "SUA VEZ!"
			return "" # as teclas ficam no painel do bar (lobby.gd)
		if state == State.PLACE:
			return "Mouse: mover a branca  •  Clique: colocar  •  F: sair andando"
		if state != State.AIM:
			return ""
		if _pulling:
			return "Puxe o mouse para trás: força  •  Solte: tacar  •  Botão direito: cancelar"
		return "Mouse: mirar (Shift: fino)  •  Segure o clique e puxe para trás  •  WASD: efeito  •  R: zera  •  C: câmera  •  F: sair andando"
	if not pad.using:
		if not _walking:
			return ""
		return "SUA VEZ!  •  toque em Jogar" if _my_turn() else "Joystick: andar  •  arraste: olhar"
	if hud.spin_pad.big:
		return "Analógico: onde o taco bate  •  X ou □: pronto"
	if state == State.PLACE:
		return "Analógico: mover a branca  •  X: colocar"
	if state == State.SOPRO:
		return "Analógico: escolher a bola  •  X: soprar"
	if state == State.AIM:
		return "L: mirar  •  R: mira fina  •  R2: puxe e solte  •  X: tacar  •  □ efeito  •  △ câmera  •  Options: pausa"
	return "Options: pausa  •  △ câmera"

## Controle na mesa: analógicos giram a mira (ou movem a branca / o efeito) e o R2 é o taco.
func _pad_aim(delta: float) -> void:
	var left := pad.stick()
	if hud.spin_pad.big:
		hud.spin_pad.move_by(left * delta * 1.6)
		hud.spin_pad.tilt_by(-pad.fine().y * delta * 1.2) # analógico direito: levanta o taco
		return
	if state == State.SOPRO:
		# Analógico para os lados troca a bola marcada (uma por vez: volta ao centro para trocar de novo).
		if absf(left.x) < 0.3:
			_pad_armed = true
		elif _pad_armed:
			_pad_armed = false
			var choices := rules.sopro_choices(table.balls)
			var i := choices.find(_sopro_pick)
			_pick_sopro(choices[posmod(i + (1 if left.x > 0.0 else -1), choices.size())])
		return
	if state == State.PLACE:
		if left != Vector2.ZERO:
			var cue: Dictionary = table.ball(0)
			# No ponto de vista da câmera de cima a tela é espelhada (direita = -x, cima = +z).
			cue.pos = (cue.pos + Vector2(-left.x, -left.y) * delta * 0.9).clamp(
				Vector2(-Table.HALF_W, -Table.HALF_H) + Vector2.ONE * Table.R,
				Vector2(Table.HALF_W, Table.HALF_H) - Vector2.ONE * Table.R)
			view.sync(table, 0.0)
			_refresh_aim()
		return
	var turn := left.x * 1.6 + pad.fine().x * 0.12
	if turn != 0.0:
		_nudge(turn * delta)
	var pull := pad.trigger()
	if _pad_cancel:
		_pad_cancel = pull > 0.02
		return
	if pull > 0.02:
		_pad_peak = maxf(_pad_peak, pull)
		power = pull
		hud.power_bar.display(pull)
		_refresh_aim()
	elif _pad_peak > 0.05:
		var strength := _pad_peak
		_pad_peak = 0.0
		power = 0.0
		hud.power_bar.display(0.0)
		_shoot(strength)
	else:
		_pad_peak = 0.0

## Botões do controle (os analógicos e o R2 são lidos no _process).
func _pad_buttons(event: InputEvent) -> bool:
	if event.is_action_pressed("pad_pause") and state != State.MENU:
		_toggle_pause()
	elif event.is_action_pressed("pad_back"):
		if hud.spin_pad.big:
			hud.spin_pad.open(false)
		elif _pad_peak > 0.0:
			_pad_cancel = true # desiste da tacada: o taco volta sem bater
			_pad_peak = 0.0
			power = 0.0
			hud.power_bar.display(0.0)
			_refresh_aim()
		elif hud.is_open():
			if not hud.press_back() and state != State.MENU:
				_resume()
	elif hud.is_open() or paused:
		return false # X dentro de uma janela é do botão em foco
	elif event.is_action_pressed("pad_camera") and state != State.MENU:
		hud.cam_button.text = view.cycle_camera()
	elif event.is_action_pressed("pad_spin") and (state == State.AIM or state == State.PLACE):
		hud.spin_pad.open(not hud.spin_pad.big)
	elif event.is_action_pressed("pad_confirm"):
		if hud.spin_pad.big:
			hud.spin_pad.open(false)
		elif state == State.PLACE:
			_place_cue(table.ball(0).pos)
		elif state == State.SOPRO:
			_choose_sopro(_sopro_pick)
		elif state == State.AIM:
			_shoot(_pad_peak if _pad_peak > 0.05 else _last_power)
			_pad_peak = 0.0
			_pad_cancel = pad.trigger() > 0.02
		else:
			return false
	else:
		return false
	return true

func _fire(dir: Vector2, strength: float, spin: Vector2, tilt := 0.0) -> void:
	hud.show_aim_controls(false)
	if mode == Mode.NET and not multiplayer.is_server():
		# O convidado só pede a tacada; quem simula é o anfitrião.
		_net_shot.rpc_id(1, dir, strength, spin, table.ball(0).pos, tilt)
		state = State.WAIT
		view.strike()
		return
	if mode == Mode.NET and rules.turn == me:
		_net_strike.rpc(dir)
	if rules:
		targets = rules.legal_targets(table.balls, rules.turn)
	var delay := view.strike()
	if delay > 0.0:
		# Espingarda: a bola só sai no tiro, depois de engatilhar.
		state = State.FIRING
		var current := match_id
		await get_tree().create_timer(delay).timeout
		if current != match_id:
			return
	table.shoot(dir, strength, spin, tilt)
	state = State.ROLLING

func _physics_process(delta: float) -> void:
	if state != State.ROLLING or paused:
		return
	table.step(delta)
	view.sync(table, delta)
	var fell := false
	for e in table.events:
		view.react(e)
		fell = fell or e.t == "pot"
	if fell:
		_update_info() # a bolinha apaga no placar na hora em que cai
	if mode == Mode.NET and not multiplayer.get_peers().is_empty():
		_net_frame.rpc(table.snapshot())
		if not table.events.is_empty():
			_net_events.rpc(table.events)
	table.events.clear()
	if not table.moving():
		_after_shot()

func _after_shot() -> void:
	if rules == null:
		_after_run_shot()
		return
	var shooter: int = rules.turn
	rules.resolve_shot(targets, table)
	if rules.sopro:
		view.announce("FALTA! SOPRO PRA %s" % ("VOCÊ" if rules.turn == me else _opponent().to_upper()), Color("ef233c"))
	_react(shooter)
	_duel_pitaco(shooter)
	if rules.winner >= 0:
		_match_over()
		return
	if shooter != me and manhas.after_rival_shot(table):
		view.traps.build(table) # Dona Sinuca deixou mais um paninho
		view.announce("CROCHÊ NA MESA!", Color("fbf3e4"))
	if manhas.rival_again(rules, shooter, me):
		view.announce("LEI DO REI: DE NOVO!", Color("c77dff"))
	if table.potted.has(0):
		table.respot_cue()
		view.sync(table, 0.0)
	_next_turn()

## Pitaco do adversário: provoca quando você joga, se gaba ou se desculpa quando é ele.
func _duel_pitaco(shooter: int) -> void:
	if mode == Mode.NET or pitacos == null or rules.winner >= 0:
		return
	var balls := table.potted.filter(func(n): return n != 0).size()
	var situation: String
	if shooter == me:
		if table.potted.has(0):
			situation = "voce_bebeu"
		elif rules.foul:
			situation = "voce_falta"
		else:
			situation = "voce_combo" if balls >= 2 else ("voce_acertou" if balls == 1 else "voce_errou")
	elif rules.foul:
		situation = "ele_falta"
	else:
		situation = "ele_acertou" if balls > 0 else "ele_errou"
	hud.say(_opponent(), pitacos.pick(situation))

## Pitaco do Zé nos desafios (sem adversário): ele assiste do balcão.
func _run_pitaco(result: String, objects: int) -> void:
	if pitacos == null or result != "continua":
		return
	var situation := "fregues_errou"
	if table.potted.has(0):
		situation = "fregues_bebeu"
	elif objects >= 2:
		situation = "fregues_combo"
	elif run.shots == 1:
		situation = "fregues_ultima"
	elif objects == 1:
		situation = "fregues_acertou"
	hud.say("Freguês, do balcão", pitacos.pick(situation))

## O adversário reage à tacada: comemora a bola dele (ou a sua falta) e lamenta a falta dele.
func _react(shooter: int) -> void:
	if view.rival == null or mode == Mode.NET:
		return
	var balls := table.potted.filter(func(n): return n != 0).size()
	if shooter != me:
		if rules.foul:
			view.rival.lamentar()
		elif balls > 0:
			view.rival.comemorar()
	elif rules.foul:
		view.rival.comemorar() # você errou: ele adora

func _match_over() -> void:
	view.rival_go_home()
	view.sfx.play("cue_down", 0.8)
	var won := rules.winner == me
	match mode:
		Mode.CLASSIC:
			var money := ""
			if bet > 0:
				money = "\n+R$ %d  (agora você tem R$ %d)" % [wallet.win(bet, level), wallet.money] if won \
					else "\n-R$ %d  (sobrou R$ %d)" % [bet, wallet.money]
			if won:
				view.celebrate()
			var again: Callable = show_bet if bet > 0 else start_classic.bind(level)
			bet = 0
			_menu(("VOCÊ VENCEU!" if won else "O BONECO VENCEU") + _why_text(won) + money, [
				["Revanche", again], ["Menu principal", show_title]], Kit.FELT if won else Kit.RED)
		Mode.NET:
			var host := multiplayer.is_server()
			if host:
				_net_turn.rpc(table.state(), rules.to_array())
			if won:
				view.celebrate()
			var options: Array = [["Revanche", _net_start_match]] if host else []
			options.append(["Sair da sala", show_title])
			_menu(("VOCÊ VENCEU!" if won else "SEU AMIGO VENCEU") + _why_text(won) + ("" if host else "\nQuem criou a sala pode pedir revanche"),
				options, Kit.FELT if won else Kit.RED)
		Mode.RUN:
			if won:
				_floor_cleared()
			else:
				_lost_life(run.lose_life(), "%s ganhou o duelo." % run.duelist())

## Uma linha explicando o fim quando ele veio de um erro (a 8 fora de hora, branca na caçapa...).
func _why_text(won: bool) -> String:
	var loser := _opponent() if won else "Você"
	match rules.why:
		"early": return "\nA 8 caiu antes da hora."
		"foul": return "\nA 8 caiu com falta."
		"scratch": return "\nBranca na caçapa: %s perdeu na hora." % loser.to_lower()
		"own": return "\n%s derrubou a própria última bola." % loser
		"sopro": return "\nA última bola caiu no sopro."
	return ""

func _after_run_shot() -> void:
	var result := run.resolve(table, table.potted)
	view.sync(table, 0.0)
	var objects := table.potted.filter(func(n): return n != 0).size()
	if objects >= 2:
		view.announce("COMBO x%d!" % objects, Color("4cc9f0"))
	for i in run.notes.size(): # Água de Coco, Caçapa Coringa...
		get_tree().create_timer(0.6 * (i + 1)).timeout.connect(view.announce.bind(run.notes[i], Color("ffd60a")))
	_run_pitaco(result, objects)
	match result:
		"continua":
			_next_turn()
		"limpou":
			_floor_cleared()
		_:
			_lost_life(result, "Sem tacadas!")

func _floor_cleared() -> void:
	view.celebrate()
	var gained := run.reward()
	if run.floor_num >= run.floor_count():
		_menu("NOVO REI DA MESA!\nVocê chegou ao trono.\n+%d giz" % gained, [["Menu principal", show_title]], Kit.FELT)
		return
	var offered: Array = []
	for id in run.offer():
		var p := run.campaign.perk(id)
		offered.append({"id": id, "name": p.nome, "desc": p.descricao, "icon": p.icone,
			"color": p.mundo.cor if p.mundo else Kit.PURPLE})
	if offered.is_empty(): # todos os perks no máximo: só segue
		_menu("ANDAR VENCIDO!\n+%d giz" % gained, [["Próximo andar", func():
			run.floor_num += 1
			_start_floor()]], Kit.FELT)
		return
	_menu_mode()
	Menus.perks(hud, "ANDAR VENCIDO!\n+%d giz  •  Escolha um perk" % gained, offered, _choose_perk)

func _lost_life(result: String, why: String) -> void:
	view.curse()
	if result == "perdeu_vida":
		_menu("PERDEU UMA VIDA\n%s\nVidas: %d" % [why, run.lives], [["Repetir andar", _start_floor]])
	else:
		_menu("FIM DA CORRIDA\nVocê caiu no andar %d de %d." % [run.floor_num, run.floor_count()], [
			["Nova corrida", start_run], ["Oficina", show_shop.bind(show_run)], ["Menu principal", show_title]])

func _choose_perk(id: String) -> void:
	run.take(id)
	run.floor_num += 1
	_start_floor()

# ---------- Trapaça ----------
# Na sua vez, contra quem tem personagem (o boneco do clássico e os duelistas do Rei da Mesa),
# dá para mexer numa bola com a mão. A regra mora no trapaca.gd; aqui é a tela e o flagra.

## Pode trapacear agora? (online não: o outro jogador não tem como "olhar")
func _can_cheat() -> bool:
	return mode != Mode.NET and rules != null and rules.turn == me and view.rival != null \
		and state == State.AIM and not _walking and not cheat.used and not paused and not hud.is_open()

## A cada quadro: o olho do adversário na tela e o flagra (segurando bola com ele olhando).
func _cheat_tick() -> void:
	var cheating := state == State.CHEAT
	var watch := view.rival != null and rules != null and rules.turn == me and (state == State.AIM or cheating) and not hud.is_open()
	hud.show_cheat(_can_cheat() or (cheating and not hud.is_open()), watch)
	if watch:
		hud.eye.state = view.rival.estado
		hud.eye.who = _opponent()
	if cheating and cheat.holding() and view.rival.vendo() and not hud.is_open():
		_caught()

func _on_cheat_pressed() -> void:
	if state == State.CHEAT:
		_end_cheat()
	elif _can_cheat():
		state = State.CHEAT
		view.hide_aim()
		view.placing = true # vista de cima para enxergar a mesa toda
		hud.show_aim_controls(false)
		hud.cheat_button.text = "Pronto"

func _end_cheat() -> void:
	cheat.release()
	hud.cheat_button.text = "Trapacear"
	if state != State.CHEAT:
		return
	state = State.AIM
	view.placing = false
	hud.show_aim_controls(true)
	_update_info()
	_refresh_aim()

func _cheat_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if cheat.grab(table, view.screen_to_table(event.position)):
				view.sfx.play("clink", 0.4)
		elif cheat.holding():
			_end_cheat() # soltou: a bola fica onde está
		return
	if event is InputEventMouseMotion and cheat.holding():
		var pocket := cheat.drag(table, view.screen_to_table(event.position))
		view.sync(table, 0.0)
		if pocket != Vector2.INF:
			_cheat_pot(pocket)

## Caiu na caçapa sem ninguém ver: conta como sua.
func _cheat_pot(pocket: Vector2) -> void:
	var b: Dictionary = table.ball(cheat.ball)
	table._pot(b, pocket)
	for e in table.events:
		view.react(e)
	table.events.clear()
	table.potted.clear() # não conta para a próxima tacada: já foi resolvida aqui
	rules.cheat_pot(b.num, me)
	view.announce("NA MÃO GRANDE!", Color("70e000"))
	_end_cheat()
	rules.check_end(table.balls) # Sinuca do Bar: a última bola dele na mão acaba o jogo
	if rules.winner >= 0:
		_match_over()

## Pegou no flagra: a bola volta, multa (se valendo), perde a vez e fica uma rodada sem jogar.
func _caught() -> void:
	cheat.undo(table, me)
	view.sync(table, 0.0)
	view.placing = false
	hud.cheat_button.text = "Trapacear"
	view.rival.flagra()
	view.sfx.play("lose", 0.9)
	view.shake(0.4)
	var money := ""
	if mode == Mode.CLASSIC and bet > 0:
		var lost := wallet.fine(Cheat.FINE)
		if lost > 0:
			money = "\n-R$ %d (2%% do seu dinheiro)" % lost
	rules.turn = 1 - me
	rules.ball_in_hand = false
	_menu("PEGO NO FLAGRA!\n%s viu você mexendo na bola.%s\nVocê perde a vez e fica uma rodada sem jogar." % [_opponent(), money],
		[["Foi mal", _next_turn]], Kit.RED)

# ---------- Multijogador ----------
# O anfitrião é a autoridade: só ele roda a física e as regras. O convidado manda a tacada,
# recebe a posição das bolas a cada quadro e o estado completo a cada troca de vez.
# Assim os dois veem a mesma partida mesmo que um celular arredonde contas diferente do outro.

func show_multiplayer() -> void:
	if OS.has_feature("web"):
		# O navegador não deixa abrir porta UDP nem achar salas na Wi-Fi (é o que o net.gd usa).
		_menu("MULTIJOGADOR\nNo navegador não dá pra jogar online.\nBaixe o app para desafiar um amigo.",
			[["Voltar", show_title]])
		return
	_leave_online()
	_menu_mode()
	Menus.multiplayer_page(hud, _pocket(), {
		"back": show_title,
		"host": _host_room,
		"lan": show_lan_rooms,
		"code": _ask_code,
	})

func _host_room() -> void:
	if net.host() != OK:
		_menu("Não consegui abrir a sala.\nA porta %d pode estar em uso." % Net.PORT, [["Voltar", show_multiplayer]])
		return
	_room_open = true
	_internet_line = "Internet: perguntando ao roteador..."
	_show_room()

func _show_room() -> void:
	var lan := Net.lan_ip()
	_menu("SALA CRIADA\nEsperando seu amigo...\n\nMesma Wi-Fi: %s\n%s" % [
		Net.encode(lan) if lan != "" else "sem Wi-Fi", _internet_line], [["Cancelar", show_multiplayer]])

func _on_internet_ready(code: String, problem: String) -> void:
	_internet_line = "Internet: " + code if code != "" else "Internet indisponível: " + problem
	if _room_open:
		_show_room()

func show_lan_rooms() -> void:
	if not _browsing:
		_browsing = true
		net.listen(true)
	var options: Array = []
	for ip in net.rooms:
		options.append(["Entrar na sala de " + net.rooms[ip].name, _join.bind(ip)])
	options.append(["Voltar", show_multiplayer])
	_menu("SALAS NA SUA REDE\n" + ("Procurando... (o amigo precisa ter criado a sala)" if net.rooms.is_empty() else "Toque para entrar"), options)

func _ask_code(title := "CÓDIGO DA SALA") -> void:
	_leave_online()
	_menu_mode()
	hud.ask(title, "ABC-DEFG", "Entrar", func(text: String):
		var ip := Net.decode(text)
		if ip == "":
			_ask_code("Código inválido. Tente de novo")
		else:
			_join(ip), show_multiplayer)

func _join(ip: String) -> void:
	_leave_online()
	if net.join(ip) != OK:
		_menu("Não consegui conectar.", [["Voltar", show_multiplayer]])
		return
	_menu("Conectando...", [["Cancelar", show_multiplayer]])

## Fecha sala, conexão e busca de salas (ao sair do multijogador por qualquer caminho).
func _leave_online() -> void:
	_room_open = false
	if _browsing:
		_browsing = false
		net.listen(false)
	if mode == Mode.NET:
		mode = Mode.CLASSIC
		match_id += 1
	if net and net.is_online():
		net.close()

func _on_peer_joined(_id: int) -> void:
	if multiplayer.is_server() and _room_open:
		_room_open = false
		net.stop_beacon()
		_net_start_match()

func _net_lost() -> void:
	if mode != Mode.NET:
		return
	_leave_online()
	_menu("A CONEXÃO CAIU\nA partida foi encerrada.", [["Menu principal", show_title]])

func _net_start_match() -> void:
	if multiplayer.get_peers().is_empty():
		_menu("SEU AMIGO SAIU\nA sala foi fechada.", [["Menu principal", show_title]])
		return
	mode = Mode.NET
	me = 0
	_load_style()
	rules = _new_rules()
	manhas = Manhas.new()
	table = Table.new()
	_rack(table)
	view.set_mood(0)
	_begin_table()
	_net_begin.rpc(Estilo.atual) # quem criou a sala escolhe: o amigo joga no mesmo estilo
	_next_turn()

@rpc("authority", "call_remote", "reliable")
func _net_begin(estilo: int = Estilo.BOTECO) -> void:
	mode = Mode.NET
	me = 1
	Estilo.atual = clampi(estilo, Estilo.BOTECO, Estilo.BILHAR) # só nesta sala; o menu volta ao salvo
	rules = _new_rules()
	manhas = Manhas.new()
	table = Table.new()
	_rack(table)
	view.set_mood(0)
	_begin_table()

## Estado completo da mesa e das regras a cada troca de vez (e no fim da partida).
@rpc("authority", "call_remote", "reliable")
func _net_turn(table_state: Dictionary, rules_state: Array) -> void:
	if mode != Mode.NET:
		return
	table.load_state(table_state)
	rules.from_array(rules_state)
	view.sync(table, 0.0)
	if rules.winner >= 0:
		_match_over()
	else:
		_next_turn()

@rpc("any_peer", "call_remote", "reliable")
func _net_shot(dir: Vector2, strength: float, spin: Vector2, cue_pos: Vector2, tilt: float) -> void:
	# Quem manda é o convidado: só aceita na vez dele e com valores dentro do possível.
	if not multiplayer.is_server() or mode != Mode.NET or state != State.WAIT or rules.turn == me:
		return
	if not (dir.is_finite() and spin.is_finite() and cue_pos.is_finite() and is_finite(strength) and is_finite(tilt)):
		return
	if rules.ball_in_hand:
		table.respot_cue(cue_pos)
		rules.ball_in_hand = false
	tilt = clampf(tilt, 0.0, Table.MAX_ELEVATION)
	view.show_aim(table, dir.normalized(), clampf(strength, 0.0, 1.0), 0, spin.limit_length(1.0), tilt)
	_fire(dir.normalized(), clampf(strength, 0.05, 1.0), spin.limit_length(1.0), tilt)

@rpc("authority", "call_remote", "reliable")
func _net_strike(dir: Vector2) -> void:
	view.show_aim(table, dir, 1.0, 0)
	view.strike()

@rpc("authority", "call_remote", "unreliable_ordered")
func _net_frame(data: PackedFloat32Array) -> void:
	if mode == Mode.NET:
		table.apply_snapshot(data)
		view.sync(table, get_physics_process_delta_time())

@rpc("authority", "call_remote", "reliable")
func _net_events(list: Array) -> void:
	if mode == Mode.NET:
		for e in list:
			view.react(e)

## A mira de quem está jogando aparece na tela do outro.
@rpc("any_peer", "call_remote", "unreliable_ordered")
func _net_aim(dir: Vector2, strength: float) -> void:
	if mode == Mode.NET and state == State.WAIT and rules.turn != me and dir.is_finite() and is_finite(strength):
		view.show_aim(table, dir.normalized(), clampf(strength, 0.0, 1.0), 0)

# ---------- Controles ----------

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and hud: # botão "voltar" do Android
		_go_back()

func _unhandled_input(event: InputEvent) -> void:
	if (event is InputEventJoypadButton or event is InputEventJoypadMotion) and _pad_buttons(event):
		get_viewport().set_input_as_handled()
		return
	# Esc: voltar nas telas e pausar na partida. Sentado no bar sem tela aberta, o Esc é do lobby (solta o mouse).
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE \
			and (state != State.MENU or hud.is_open()):
		_go_back()
		get_viewport().set_input_as_handled()
		return
	if state == State.CHEAT and not paused and not hud.is_open():
		_cheat_input(event)
		return
	if state == State.SOPRO and not paused and not hud.is_open():
		_sopro_input(event)
		return
	if paused or hud.is_open() or (state != State.AIM and state != State.PLACE):
		return
	if _desk_input(event):
		get_viewport().set_input_as_handled()
		return
	if _walking:
		return # andando pelo bar: o mouse é do lobby
	if state == State.PLACE and event is InputEventMouseMotion and _mouse_play():
		# Bola na mão no PC: a branca segue o mouse até o clique.
		table.ball(0).pos = view.screen_to_table(event.position).clamp(
			Vector2(-Table.HALF_W, -Table.HALF_H) + Vector2.ONE * Table.R,
			Vector2(Table.HALF_W, Table.HALF_H) - Vector2.ONE * Table.R)
		view.sync(table, 0.0)
		_refresh_aim()
		return
	var press: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	var drag: bool = event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
	if not press and not drag:
		return
	# Em 1ª pessoa, arrastar para os lados gira o corpo (e a mira) em volta da branca.
	if state == State.AIM and view.cam_mode == View.Cam.FIRST:
		if drag:
			_nudge(event.relative.x * 0.004)
		return
	var point := view.screen_to_table(event.position)
	if state == State.PLACE:
		if press:
			_place_cue(point)
			return
	else:
		var d: Vector2 = point - table.ball(0).pos
		if d.length() > 0.03:
			aim = d.normalized()
	_refresh_aim()

## Põe a branca (bola na mão) e passa para a mira. Toque, mouse e controle passam por aqui.
func _place_cue(point: Vector2) -> void:
	table.respot_cue(point)
	view.sync(table, 0.0)
	rules.ball_in_hand = false
	state = State.AIM
	view.placing = false
	_update_info()
	_refresh_aim()

## Sopro no toque/mouse: passar por cima marca a bola, tocar (ou clicar) derruba.
func _sopro_input(event: InputEvent) -> void:
	var press: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if not press and not (event is InputEventMouseMotion):
		return
	var point := view.screen_to_table(event.position)
	var best := -1
	for num in rules.sopro_choices(table.balls):
		var d: float = table.ball(num).pos.distance_to(point)
		if d < Table.R * 3.0 and (best < 0 or d < table.ball(best).pos.distance_to(point)):
			best = num
	if best < 0:
		return
	_pick_sopro(best)
	if press:
		_choose_sopro(best)

func _nudge(angle: float) -> void:
	aim = aim.rotated(angle)
	_refresh_aim()

func _refresh_aim() -> void:
	if state != State.AIM and state != State.PLACE:
		return
	if _walking:
		view.hide_aim() # longe da mesa o taco não fica mirando sozinho
		return
	var sight := run.perk("mira") if mode == Mode.RUN else 1
	if wallet.impairment() > 0.5:
		sight = 0 # muito bêbado: a projeção fica curtinha
	view.show_aim(table, _aim_now(), power, sight, english, elevation)
	if mode == Mode.NET and Time.get_ticks_msec() - _aim_sent > 50: # ~20 vezes por segundo basta
		_aim_sent = Time.get_ticks_msec()
		_net_aim.rpc(_aim_now(), power)
