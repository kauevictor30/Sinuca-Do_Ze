@tool
extends Node3D
## Menu em 1ª pessoa: o Zé andando pelo bar dele. Começa encostado no balcão, olhando a mesa.
## Andar: WASD, analógico esquerdo ou o joystick da tela (celular). Olhar: mouse, analógico
## direito ou arrastar o dedo. Tocar (ou E) interage com o que está na mira:
## garrafa = beber (ou pedir uma pro Zé), radiola = controles da música, mesa de sinuca = menu de modos.

signal picked(id: String) ## "mesa", "radiola" ou "freezer": o main abre a janela certa.

const View := preload("res://scripts/view.gd")
const Toon := preload("res://scripts/toon.gd")
const Economy := preload("res://scripts/economy.gd")
const Discoteca := preload("res://scripts/discoteca.gd")
const Kit := preload("res://scripts/ui_kit.gd")
const SIPS := 3
const TARGETS := {
	"mesa": {"prompt": "Jogar sinuca", "radius": 1.3},
	"radiola": {"prompt": "Mexer na radiola", "radius": 0.7},
	"garrafa": {"prompt": "Tomar uma", "radius": 0.13},
}
const EYE := 1.6 ## Altura do olho do Zé.
const SPEED := 1.6 ## Metros por segundo, andando sem pressa.
const REACH := 2.2 ## Garrafa e radiola: só de perto. A mesa vale de qualquer canto do bar.

var view: View
var wallet: Economy ## economy.gd: cervejas compradas e o quanto o jogador já bebeu.
var music: AudioStreamPlayer3D ## O player da cena (com a playlist); pode faltar.
## Ligado = sentado olhando o bar. No PC o mouse fica capturado (some e vira olhar);
## desligado (janela aberta, partida) ele volta para clicar nos botões.
var active := false:
	set(value):
		active = value
		if value and not in_match:
			refresh_spots()
		if not value:
			_release_fingers()
		_capture(value)
## Andando no meio de uma partida (o main liga): continua de onde parou e a mesa diz table_prompt.
var in_match := false
var table_prompt := "" ## "" = a mesa não chama (vez do adversário).
var show_keys := true ## Painel de teclas do PC (o main desliga quando o controle está em uso).

## Lugares lidos do salão (salao_3d.gd): mudam quando a reforma mexe no balcão ou na radiola.
var _feet: Vector3 ## Onde o Zé pisa (o salão diz se dá pra pisar: salao_3d.free_at).
var _eye: Vector3
var _bottle_home: Vector3
var _base_yaw := 0.0 ## Olhando para a mesa ao entrar no bar; _yaw gira a partir daqui.
var _stride := 0.0 ## Quanto já andou: balança a cabeça a cada passo.
var discos := Discoteca.new() ## As músicas da radiola (as do jogo e as importadas).
var _track := 0
var _music_off := false
var volume := 0.8 ## 0 a 1; vai no bus "Musica" (a distância da radiola é o nó 3D que calcula).
var _yaw := 0.0
var _pitch := -0.25
var _time := 0.0
var _sips := 0 ## Goles que restam na garrafa aberta (começa sem nenhuma).
var _busy := false
var _bottle: Node3D
var _aimed := ""
var _press_pos := Vector2.ZERO
var _dragged := false
var _look_finger := -1 ## Dedo que está olhando (celular); o outro pode estar no joystick.
var _move_finger := -1
var _stick: Stick ## Joystick da tela (só no celular).
var _hud: Control
var _cross: Reticle
var _prompt: PanelContainer ## Plaquinha "[E] Jogar sinuca" embaixo da mira.
var _prompt_key: Label
var _prompt_text: Label
var _keys: PanelContainer ## Painel de teclas no canto (PC).
var _keys_shown := "" ## O que o painel mostra agora (só remonta quando muda).

func _ready() -> void:
	_build_bottle()
	if Engine.is_editor_hint():
		_bottle.visible = false # no editor o salão não é montado: a garrafa não tem balcão
		return
	refresh_spots()
	_build_hud()
	if music == null:
		return
	discos.load_all(PLAYLISTS)
	music.finished.connect(music_next)
	_apply_volume()
	if has_music():
		_play_track()

## Relê do salão onde o Zé fica, a garrafa e a radiola (e leva o som até ela).
func refresh_spots() -> void:
	var salao = view.bar.salao
	if salao == null:
		return
	_feet = salao.start_spot()
	_eye = _feet + Vector3.UP * EYE
	_bottle_home = salao.bottle_spot()
	_bottle.global_position = _bottle_home
	_base_yaw = atan2(-_feet.z, -_feet.x) # a mesa fica na origem
	_yaw = 0.0
	_pitch = -0.25
	if music:
		music.global_position = salao.music_spot()

# ---------- Olhar e mira ----------

func _process(delta: float) -> void:
	if Engine.is_editor_hint() or view == null:
		return
	_time += delta
	if active and not _busy: # controle: analógico direito olha, o esquerdo anda
		_turn(Input.get_vector("fine_left", "fine_right", "fine_up", "fine_down") * delta * 2.2)
		_walk(_move_input(), delta)
	# Depois de uns goles o olhar balança sozinho (uma cerveja já se sente; seis é o máximo do balanço).
	var drunk := minf(wallet.drunk / 3.0, 2.0)
	var yaw := _base_yaw + _yaw + sin(_time * 1.1) * 0.07 * drunk
	var pitch := _pitch + sin(_time * 0.8) * 0.05 * drunk
	var forward := Vector3(cos(pitch) * cos(yaw), sin(pitch), cos(pitch) * sin(yaw))
	var basis := Basis.looking_at(forward, Vector3.UP).rotated(forward, sin(_time * 0.7) * 0.06 * drunk)
	view.seat = Transform3D(basis, _eye + Vector3.UP * sin(_stride * 7.0) * 0.025)
	_aimed = _target_on(forward) if active and not _busy else ""
	_hud.visible = active
	_bottle.visible = _busy or _sips > 0 or wallet.beers > 0
	_show_prompt(_prompt_for(_aimed))
	_cross.hot = _aimed != ""
	_show_keys()

## Alvo mais perto do centro da mira: distância do alvo até a linha do olhar, dividida pelo tamanho dele.
func _target_on(forward: Vector3) -> String:
	var best := ""
	var best_miss := 1.0
	for id in TARGETS:
		if id == "radiola" and not view.bar.salao.has_radiola():
			continue
		if id != "mesa" and _target_pos(id).distance_to(_eye) > REACH:
			continue
		var rel := _target_pos(id) - _eye
		var along := rel.dot(forward)
		if along <= 0.0:
			continue
		var miss: float = (rel - forward * along).length() / TARGETS[id].radius
		if miss < best_miss:
			best_miss = miss
			best = id
	return best

func _target_pos(id: String) -> Vector3:
	match id:
		"garrafa":
			return _bottle.global_position + Vector3(0, 0.15, 0)
		"radiola":
			return view.bar.salao.radiola_spot()
	return Vector3.ZERO

## Celular não tem mouse: lá o olhar é por arrastar o dedo.
func uses_mouse_look() -> bool:
	return not DisplayServer.is_touchscreen_available()

func _capture(on: bool) -> void:
	if Engine.is_editor_hint() or not uses_mouse_look():
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE

func _unhandled_input(event: InputEvent) -> void:
	if Engine.is_editor_hint() or not active or _busy:
		return
	if uses_mouse_look():
		_mouse_look(event)
	else:
		_touch_look(event)
	if (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E) \
			or event.is_action_pressed("pad_confirm"):
		interact()

## PC: mexer o mouse olha, clicar interage, Esc solta o mouse e um clique prende de novo.
func _mouse_look(event: InputEvent) -> void:
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and captured:
		_turn(event.relative * 0.003)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if captured:
			interact()
		else:
			_capture(true)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_capture(false)

func _turn(amount: Vector2) -> void:
	_yaw = wrapf(_yaw + amount.x, -PI, PI)
	_pitch = clampf(_pitch - amount.y, -1.1, 0.7)

## Celular: um dedo no canto de baixo à esquerda anda (joystick); outro dedo arrastando olha,
## e um toque sem arrastar interage. Cada dedo tem seu número (index): dá pra andar e olhar juntos.
## Os eventos de "mouse de mentira" que o celular também manda ficam de fora.
func _touch_look(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			if _move_finger < 0 and _stick.grabs(event.position):
				_move_finger = event.index
				_stick.press(event.position)
			elif _look_finger < 0:
				_look_finger = event.index
				_press_pos = event.position
				_dragged = false
		elif event.index == _move_finger:
			_move_finger = -1
			_stick.release()
		elif event.index == _look_finger:
			_look_finger = -1
			if not _dragged:
				interact()
	elif event is InputEventScreenDrag:
		if event.index == _move_finger:
			_stick.drag(event.position)
		elif event.index == _look_finger:
			# Só vira "arrastar" depois de andar uns pixels; senão um toque tremido não interagiria.
			if event.position.distance_to(_press_pos) > 12.0:
				_dragged = true
			if _dragged:
				_turn(event.relative * 0.005)

## Fora do bar ninguém avisa que o dedo levantou: solta tudo, senão o Zé voltaria andando sozinho.
func _release_fingers() -> void:
	_move_finger = -1
	_look_finger = -1
	if _stick:
		_stick.release()

# ---------- Andar ----------

## Para onde andar: x = para a direita, y = para a frente (comprimento até 1).
func _move_input() -> Vector2:
	var keys := Vector2(
		float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT))
			- float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)),
		float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP))
			- float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)))
	var pad := Input.get_vector("aim_left", "aim_right", "aim_down", "aim_up")
	return (keys + pad + _stick.value).limit_length(1.0)

## Dá o passo. Cada eixo é testado sozinho: andando torto contra a parede (ou a mesa) o Zé
## escorrega rente a ela em vez de travar.
func _walk(move: Vector2, delta: float) -> void:
	if move == Vector2.ZERO:
		return
	var yaw := _base_yaw + _yaw
	var ahead := Vector3(cos(yaw), 0, sin(yaw))
	var right := Vector3(-sin(yaw), 0, cos(yaw))
	var step := (ahead * move.y + right * move.x) * SPEED * delta
	var salao = view.bar.salao
	for part in [Vector3(step.x, 0, 0), Vector3(0, 0, step.z)]:
		if salao.free_at(_feet + part):
			_feet += part
	_eye = _feet + Vector3.UP * EYE
	_stride += step.length()

## Joystick da tela: aparece num canto e segue o dedo que encostar na área de baixo à esquerda.
class Stick extends Control:
	const RADIUS := 80.0
	var value := Vector2.ZERO ## x = direita, y = frente; comprimento até 1.
	var _held := false
	var _center := Vector2.ZERO
	var _knob := Vector2.ZERO

	func grabs(p: Vector2) -> bool:
		var screen := get_viewport_rect().size
		return p.x < screen.x * 0.4 and p.y > screen.y * 0.4

	func press(p: Vector2) -> void:
		_held = true
		_center = p
		drag(p)

	func drag(p: Vector2) -> void:
		_knob = (p - _center).limit_length(RADIUS)
		value = Vector2(_knob.x, -_knob.y) / RADIUS
		queue_redraw()

	func release() -> void:
		_held = false
		_knob = Vector2.ZERO
		value = Vector2.ZERO
		queue_redraw()

	func _draw() -> void:
		var c := _center if _held else Vector2(RADIUS + 50.0, get_viewport_rect().size.y - RADIUS - 70.0)
		draw_circle(c, RADIUS, Color(0.13, 0.08, 0.06, 0.35))
		draw_arc(c, RADIUS, 0.0, TAU, 48, Color(1.0, 0.95, 0.82, 0.6), 4.0, true)
		draw_circle(c + _knob, 34.0, Color(1.0, 0.95, 0.82, 0.85))

func _prompt_for(id: String) -> String:
	if id == "mesa" and in_match:
		return table_prompt
	if id != "garrafa":
		return TARGETS[id].prompt if id != "" else ""
	if _sips > 0:
		return "Tomar uma"
	if wallet.beers > 0:
		return "Abrir uma gelada (%d no balcão)" % wallet.beers
	return "Pegar uma no freezer (R$ %d)" % Economy.BEER

func interact() -> void:
	match _aimed:
		"":
			return
		"garrafa":
			if _sips > 0:
				_drink()
			elif wallet.beers > 0:
				wallet.beers -= 1
				wallet.save()
				_sips = SIPS
				view.sfx.play("clink", 0.7)
				_drink()
			else:
				picked.emit("freezer")
		_:
			picked.emit(_aimed)

## O Zé tirou uma do freezer (o main já descontou do caixa).
func served() -> void:
	view.sfx.play("clink", 0.8)
	view.fx.popup("TRINCANDO DE GELADA!", _bottle_home + Vector3(0, 0.45, 0), Color("ffd60a"), 0.8)

# ---------- Garrafa ----------

func _build_bottle() -> void:
	_bottle = Node3D.new()
	_bottle.position = _bottle_home
	add_child(_bottle)
	var glass := Color("7f4f24")
	Toon.cyl(_bottle, 0.036, 0.036, 0.21, Vector3(0, 0.105, 0), glass, 0.15)
	Toon.cyl(_bottle, 0.013, 0.033, 0.11, Vector3(0, 0.265, 0), glass, 0.15)
	Toon.cyl(_bottle, 0.0375, 0.0375, 0.08, Vector3(0, 0.11, 0), Color("ffd60a")) # rótulo
	Toon.cyl(_bottle, 0.015, 0.015, 0.012, Vector3(0, 0.326, 0), Color("c1121f"), 0.3) # tampinha

## Leva a garrafa até a boca (inclinada para o rosto), dá os goles e devolve à mesa.
func _drink() -> void:
	_busy = true
	var home := _bottle.global_transform
	var cam := view.seat
	# Girar a base da câmera em volta do próprio "direita" aponta o gargalo para o rosto.
	var tilted := cam.basis.rotated(cam.basis.x, 1.35)
	var mouth := Transform3D(tilted, cam * Vector3(0.02, -0.14, -0.42))
	var tw := create_tween()
	tw.tween_property(_bottle, "global_transform", mouth, 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for i in 3:
		tw.tween_callback(view.sfx.play.bind("gulp", 0.8))
		tw.tween_interval(0.22)
	tw.tween_property(_bottle, "global_transform", home, 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(_after_sip)

func _after_sip() -> void:
	_busy = false
	_sips -= 1
	wallet.sip()
	var text := "AHHH!" if _sips > 0 else "Acabou..."
	view.fx.popup(text, _bottle_home + Vector3(0, 0.45, 0), Color("ffd60a") if _sips > 0 else Color("adb5bd"), 0.8)

# ---------- Radiola (músicas da playlist do nó de áudio) ----------

## Os discos do Bar do Zé (originais, vão em toda versão) e a radiola.tres, só de quem tem as mp3 dela.
const PLAYLISTS := ["res://musicas/boteco.tres", "res://musicas/radiola.tres"]

func has_music() -> bool:
	return music != null and not discos.is_empty()

## Sem o player na cena não há onde tocar: nem adianta importar.
func can_import() -> bool:
	return music != null

func track_index() -> int:
	return _track

## Toca a faixa atual. Arquivo estragado (apagado ou corrompido por fora) é pulado;
## se nenhum tocar, a radiola desliga em vez de ficar tentando em loop.
func _play_track() -> void:
	for _try in discos.size():
		var s := discos.stream(_track)
		if s:
			music.stream = s
			music.stream_paused = false
			music.play()
			_sync_radiola()
			return
		_track = (_track + 1) % discos.size()
	_music_off = true
	music.stop()
	_sync_radiola()

func music_next() -> void:
	if not has_music():
		return
	_track = (_track + 1) % discos.size()
	_music_off = false
	_play_track()

## Toca um disco escolhido na lista.
func play_index(i: int) -> void:
	if i < 0 or i >= discos.size():
		return
	_track = i
	_music_off = false
	_play_track()

func music_pause() -> void:
	if not has_music() or _music_off:
		return
	music.stream_paused = not music.stream_paused
	_sync_radiola()

func music_power() -> void:
	if not has_music():
		return
	_music_off = not _music_off
	if _music_off:
		music.stop()
		_sync_radiola()
	else:
		_play_track()

## Importa os arquivos escolhidos e já toca o primeiro disco novo. Devolve o relatório da Discoteca.
func import_music(paths: PackedStringArray) -> Dictionary:
	var report := discos.import_files(paths)
	if report.first >= 0:
		play_index(report.first)
	return report

## Tira um disco importado. Se era o que tocava, passa pro próximo (ou cala, se acabou o disco).
func remove_music(i: int) -> void:
	if not discos.is_imported(i):
		return
	var was_current := i == _track
	discos.remove(i)
	if i < _track:
		_track -= 1
	if not has_music():
		_track = 0
		music.stop()
		music.stream = null
		_sync_radiola()
		return
	_track = _track % discos.size()
	if was_current and not _music_off:
		_play_track()

func music_volume(step: float) -> void:
	volume = clampf(snappedf(volume + step, 0.1), 0.0, 1.0)
	_apply_volume()

## Valor exato (barra de volume): sem arredondar de 10 em 10.
func set_volume(value: float) -> void:
	volume = clampf(value, 0.0, 1.0)
	_apply_volume()

## Mexe no bus da música; se a cena não tiver bus próprio, mexe só no nó (nunca no Master, que tem os sons da sinuca).
func _apply_volume() -> void:
	var db := linear_to_db(maxf(volume, 0.0001))
	var bus := AudioServer.get_bus_index(music.bus)
	if bus > 0:
		AudioServer.set_bus_volume_db(bus, db)
	else:
		music.volume_db = db

func is_paused() -> bool:
	return music != null and music.stream_paused

func is_off() -> bool:
	return _music_off

func music_status() -> String:
	if not has_music():
		return "Sem disco na radiola"
	if _music_off:
		return "Desligada"
	return ("Pausada: " if music.stream_paused else "Tocando: ") + song_name()

## Nome da faixa atual ("Artista - Título" ou o nome do arquivo); "" sem disco.
func song_name() -> String:
	return discos.label(_track)

func _sync_radiola() -> void:
	view.bar.music_on = not _music_off and not music.stream_paused

# ---------- Mira na tela ----------

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud = Control.new()
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_hud)
	_cross = Reticle.new()
	_cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_cross.offset_left = -20
	_cross.offset_top = -20
	_cross.offset_right = 20
	_cross.offset_bottom = 20
	_hud.add_child(_cross)

	_prompt = _plate(Color("ffd60a", 0.6))
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt.offset_top = 34
	_prompt.offset_bottom = 34
	_hud.add_child(_prompt)
	var row := Kit.hbox(_prompt, 12)
	_prompt_key = _keycap(row, "E")
	_prompt_text = Kit.text(row, "", 26, Kit.LIGHT, true, 6)
	_prompt_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	_keys = _plate(Color(Kit.CREAM, 0.45))
	_keys.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_keys.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_keys.offset_left = 16
	_hud.add_child(_keys)

	_stick = Stick.new()
	_stick.set_anchors_preset(Control.PRESET_FULL_RECT)
	_stick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stick.visible = not uses_mouse_look() # no PC anda no teclado
	_hud.add_child(_stick)

## Placa escura translúcida por cima do 3D (a mesma das fichas do topo).
func _plate(trim: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var s := Kit.placa(Kit.SHADE, 12, trim, 0.0, 3)
	s.gap = 3
	s.stripe_width = 1
	s.strokes = false
	s.content_margin_left = 14
	s.content_margin_right = 18
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

## Tecla de teclado desenhada: quadradinho creme com a letra preta.
func _keycap(parent: Node, key: String, width := 0.0) -> Label:
	var cap := PanelContainer.new()
	cap.custom_minimum_size.x = width # no painel todas iguais: os textos ficam alinhados
	var s := Kit.box(Kit.CREAM, 7, 3, 3)
	s.content_margin_left = 9
	s.content_margin_right = 9
	s.content_margin_top = 1
	s.content_margin_bottom = 3
	cap.add_theme_stylebox_override("panel", s)
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(cap)
	var l := Kit.text(cap, key, 18, Kit.INK, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

## O que a mira está chamando ("" esconde). No PC mostra a tecla; no celular é só tocar.
func _show_prompt(text: String) -> void:
	_prompt.visible = text != ""
	if not _prompt.visible:
		return
	_prompt_text.text = text
	_prompt_key.get_parent().visible = uses_mouse_look()
	_prompt_key.text = "F" if in_match and _aimed == "mesa" else "E"
	# Centrada na mira pela largura do conteúdo (o texto muda de tamanho a cada alvo).
	var half := _prompt.get_combined_minimum_size().x * 0.5
	_prompt.offset_left = -half
	_prompt.offset_right = half

## Painel de teclas do PC: o que dá pra fazer andando, conforme o momento (menu ou partida).
func _show_keys() -> void:
	var rows: Array = []
	if show_keys and uses_mouse_look():
		rows = [["WASD", "Andar"], ["MOUSE", "Olhar"]]
		if not in_match:
			rows += [["E", "Usar o que está na mira"], ["ESC", "Soltar o mouse"]]
		elif table_prompt != "":
			rows.append(["F", "Voltar para a mesa"])
	_keys.visible = not rows.is_empty()
	_keys.offset_bottom = -100 if in_match else -16 # na partida o Trapacear fica no canto de baixo
	var shown := str(rows)
	if shown == _keys_shown:
		return
	_keys_shown = shown
	for child in _keys.get_children():
		child.queue_free()
	var list := Kit.vbox(_keys, 8)
	for r in rows:
		var line := Kit.hbox(list, 10)
		_keycap(line, r[0], 76.0)
		Kit.text(line, r[1], 20, Kit.LIGHT, true, 5).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_keys.reset_size()

## Mira do meio da tela: pontinho com anel; em cima de algo que dá pra usar, cresce e fica amarela.
class Reticle extends Control:
	var hot := false:
		set(value):
			if value != hot:
				hot = value
				queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var ink := Color(0, 0, 0, 0.7)
		if hot:
			var gold := Color("ffd107")
			draw_arc(c, 13.0, 0.0, TAU, 40, ink, 7.0, true)
			draw_arc(c, 13.0, 0.0, TAU, 40, gold, 3.5, true)
			draw_circle(c, 4.5, ink)
			draw_circle(c, 3.0, gold)
		else:
			draw_arc(c, 9.0, 0.0, TAU, 32, Color(1, 1, 1, 0.35), 2.0, true)
			draw_circle(c, 4.0, ink)
			draw_circle(c, 2.5, Color(1, 0.97, 0.88, 0.9))
