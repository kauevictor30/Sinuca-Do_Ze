@tool
extends Node3D
## Um adversário de verdade: em pé ao lado da mesa, com esqueleto e animação (cenas/personagens/*.tscn).
## Todos herdam a mesma cena base (personagem.tscn) e mudam só o inspetor: cores, chapéu,
## penteado, barriga, jeito de se distrair e de jogar. O corpo é montado pelo corpo.gd.
##
## Na trapaça ele é o "fiscal": na sua vez fica de braço cruzado olhando a mesa e de vez em quando
## se distrai (celular, cerveja, TV). Antes de voltar a olhar ele VIRA a cabeça devagar: esse é o
## aviso para você soltar a bola. Se ele estiver OLHANDO com você mexendo numa bola: flagra.
##
## Na vez dele, ele é quem joga: anda em volta da mesa até atrás da branca (andar), se debruça e
## segura o taco com as duas mãos (segurar), ensaia a tacada e taca. Depois volta para o lugar.
##
## Animação procedural: cada estado diz o ângulo de cada osso; os braços que seguram alguma coisa
## (taco, celular, copo, cintura) usam cinemática inversa de dois ossos (ombro-cotovelo-mão).
## A frente do personagem é o +Z local: o jogo vira ele para a mesa.

signal olhar_mudou(estado: int)

const Corpo := preload("res://scripts/personagens/corpo.gd")
const HIP_SHIFT := 0.08 ## Debruçado, o quadril vai para o lado do taco (a cabeça fica em cima dele).
const GRIP := -0.65 ## Onde a mão direita pega o taco (eixo do taco, a partir do meio): 25 cm do fim do cabo.

enum Olhar { MESA, DISTRAIDO, VIRANDO }
enum Chapeu { NENHUM, BONE, PALHA, COROA, CARTOLA }
enum Penteado { CARECA, CURTO, TOPETE }
enum Distracao { CELULAR, CERVEJA, TV }

@export_group("Visual")
@export var pele := Color("e0a370"):
	set(value):
		pele = value
		_rebuild()
@export var camisa := Color("ef233c"):
	set(value):
		camisa = value
		_rebuild()
@export var calca := Color("264653"):
	set(value):
		calca = value
		_rebuild()
@export var sapato := Color("3b2416"):
	set(value):
		sapato = value
		_rebuild()
@export var cabelo := Color("2b1b12"):
	set(value):
		cabelo = value
		_rebuild()
@export var penteado := Penteado.CURTO:
	set(value):
		penteado = value
		_rebuild()
@export var chapeu := Chapeu.NENHUM:
	set(value):
		chapeu = value
		_rebuild()
@export var cor_do_chapeu := Color("ffb703"):
	set(value):
		cor_do_chapeu = value
		_rebuild()
@export var bigode := false:
	set(value):
		bigode = value
		_rebuild()
@export var oculos := false:
	set(value):
		oculos = value
		_rebuild()
@export_range(0.7, 1.6, 0.05) var barriga := 1.0: ## 1 = normal; mais = barrigudo.
	set(value):
		barriga = value
		_rebuild()
@export_range(0.8, 1.2, 0.02) var altura := 1.0:
	set(value):
		altura = value
		scale = Vector3.ONE * altura

@export_group("Atenção (trapaça)")
@export var distracao := Distracao.CELULAR:
	set(value):
		distracao = value
		_show_props()
## Segundos olhando a mesa antes de se distrair (mínimo, máximo).
@export var tempo_olhando := Vector2(3.0, 5.5)
## Segundos distraído (mínimo, máximo).
@export var tempo_distraido := Vector2(1.4, 2.6)
## Segundos virando a cabeça de volta: o aviso. Menor = adversário mais esperto.
@export_range(0.2, 2.0, 0.05) var aviso := 0.8

@export_group("Jogando")
## Velocidade andando em volta da mesa (metros por segundo).
@export_range(0.5, 3.0, 0.1) var passo := 1.4
## Quanto ele se debruça na mesa para tacar (radianos, somando coluna e peito).
@export_range(0.4, 1.4, 0.05) var debrucar := 1.25

var estado := Olhar.MESA
var _watching := false ## É a vez do jogador (o adversário fica de olho e se distrai).
var _timer := 0.0
var _time := 0.0
var _alarm := 0.0 ## Tempo restante do flagra (aponta, pula, boca aberta).
var _mood := 0.0 ## > 0 comemorando, < 0 lamentando (segundos restantes).
var _yaw := 0.0 ## Para onde ele vira (o corpo gira suave até aqui).
var _walking := false
var _step := 0.0 ## Fase da passada.
var _aiming := false ## Debruçado na mesa.
var _stick: Node3D ## Taco que ele está segurando (a mão direita segue o taco).
var _grip := GRIP ## Onde a mão direita está no taco agora (com prolongador, mais para trás).
var _bridge := Vector3.ZERO ## Onde a mão esquerda apoia o taco (fixo na mesa).
var _blink := 2.0
var _route: Tween
var _body := {} ## Peças do corpo.gd (esqueleto, ossos, olhos, boca...).
var _rot := {} ## osso -> rotação atual (suavizada)
var _hip := Vector3.ZERO ## Deslocamento atual do quadril (pulo, passada, debruçar).
var _queued := false
var _gulp := false ## No gole da cerveja (o copo inclina).

@onready var _shout: Label3D = $Flagra

func _ready() -> void:
	_build()
	_yaw = rotation.y
	scale = Vector3.ONE * altura
	if not Engine.is_editor_hint():
		_shout.visible = false

# ---------- Montagem ----------

## Inspetor mudou: remonta o corpo no próximo quadro (várias mudanças juntas = uma montagem).
func _rebuild() -> void:
	if not is_inside_tree() or _queued:
		return
	_queued = true
	_build.call_deferred()

func _build() -> void:
	_queued = false
	var old := get_node_or_null("Esqueleto")
	if old:
		remove_child(old)
		old.free()
	_body = Corpo.new().build(self, {"pele": pele, "camisa": camisa, "calca": calca, "sapato": sapato,
		"cabelo": cabelo, "penteado": penteado, "chapeu": chapeu, "cor_do_chapeu": cor_do_chapeu,
		"bigode": bigode, "oculos": oculos, "barriga": barriga})
	_rot.clear()
	_show_props()
	if not Engine.is_editor_hint():
		_pose(1.0) # já nasce na pose de descanso

## Celular ou copo na mão (some enquanto ele segura o taco).
func _show_props() -> void:
	if _body.is_empty():
		return
	_body.phone.visible = distracao == Distracao.CELULAR and not _aiming
	_body.cup.visible = distracao == Distracao.CERVEJA and not _aiming

# ---------- O que o jogo pede ----------

## Liga a vigia (vez do jogador: ele olha e se distrai) ou desliga (vez dele: só olha a mesa).
func vigiar(on: bool) -> void:
	_watching = on
	_mudar(Olhar.MESA)
	_timer = randf_range(tempo_olhando.x, tempo_olhando.y)

## Está vendo a mesa agora? (só OLHANDO conta; VIRANDO ainda é o aviso)
func vendo() -> bool:
	return estado == Olhar.MESA

## Testes e tutoriais: força um estado e segura ele por "seconds".
func forcar(novo: int, seconds := 999.0) -> void:
	_mudar(novo)
	_timer = seconds

## Pegou no flagra: aponta para você, pula e grita "!".
func flagra() -> void:
	_alarm = 2.0
	_mudar(Olhar.MESA)
	_shout.visible = true

## Encaçapou (ou você errou feio): braços para cima.
func comemorar() -> void:
	_mood = 1.6

## Errou: mão na testa.
func lamentar() -> void:
	_mood = -1.6

## Vira de frente para um ponto (global). instant = sem girar devagar.
func virar_para(alvo: Vector3, instant := false) -> void:
	var d := alvo - global_position
	if Vector2(d.x, d.z).length() < 0.01:
		return
	_yaw = atan2(d.x, d.z) # a frente é o +Z
	if instant:
		rotation.y = _yaw

## Anda pelos pontos (globais) e no fim vira para "olhar". Devolve quantos segundos leva.
func andar(pontos: PackedVector3Array, olhar: Vector3) -> float:
	if _route:
		_route.kill()
	soltar()
	_route = create_tween()
	var total := 0.0
	var prev := global_position
	for p in pontos:
		var d := prev.distance_to(p)
		if d < 0.02:
			continue
		var t := d / passo
		_route.tween_callback(virar_para.bind(p))
		_route.tween_property(self, "global_position", p, t)
		total += t
		prev = p
	_walking = total > 0.0
	_route.tween_callback(func():
		_walking = false
		virar_para(olhar))
	return total

func andando() -> bool:
	return _walking

## Debruça na mesa (true) ou fica em pé (false).
func mirar(on: bool) -> void:
	_aiming = on
	if not on:
		_stick = null
	_show_props()

## Debruçado, segura o taco: a mão direita segue o taco (ensaio e tacada) e a esquerda
## fica apoiada no ponto "ponte" (global). pega = onde a direita segura, no eixo do taco.
func segurar(taco: Node3D, ponte: Vector3, pega := GRIP) -> void:
	_aiming = true
	_stick = taco
	_grip = pega
	_bridge = ponte
	_show_props()

## Larga o taco e fica em pé.
func soltar() -> void:
	mirar(false)

## Mantido para compatibilidade: a tacada agora é o próprio taco andando (o braço segue).
func tacar() -> void:
	pass

## Até onde a frente do corpo (a barriga) vai, a partir dos pés, quando ele está debruçado.
## O jogo usa isso para ele parar longe o bastante da mesa e a barriga não entrar na madeira.
func frente() -> float:
	var b: Vector4 = _body.get("belly", Vector4(1.03, 0.03, 0.18, 0.16))
	var lean := debrucar * 0.55 # parte da coluna (a barriga fica nela)
	var up := b.x - 0.93 # altura da barriga acima do osso da coluna
	return (up * sin(lean) + (b.y + b.w) * cos(lean) - 0.06) * altura

## Quanto ele fica ao lado da linha do taco, debruçado, para o taco passar do lado do quadril e
## da barriga em vez de atravessar o corpo. Vem do mesmo perfil de tronco que monta a malha.
func lado() -> float:
	var widest := 0.0
	for y in [0.86, 0.95, 1.0, 1.05]: # cintura e barriga
		widest = maxf(widest, Corpo.profile(y, barriga).x)
	return (HIP_SHIFT + widest + 0.06) * altura

# ---------- Animação ----------

func _mudar(novo: int) -> void:
	if novo == estado:
		return
	estado = novo
	olhar_mudou.emit(estado)

func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _body.is_empty():
		return
	_time += delta
	if _watching and _alarm <= 0.0:
		_timer -= delta
		if _timer <= 0.0:
			match estado:
				Olhar.MESA:
					_mudar(Olhar.DISTRAIDO)
					_timer = randf_range(tempo_distraido.x, tempo_distraido.y)
				Olhar.DISTRAIDO:
					_mudar(Olhar.VIRANDO)
					_timer = aviso
				Olhar.VIRANDO:
					_mudar(Olhar.MESA)
					_timer = randf_range(tempo_olhando.x, tempo_olhando.y)
	if _alarm > 0.0:
		_alarm -= delta
		_shout.visible = _alarm > 0.0
		_shout.position.y = 2.05 + sin(_time * 18.0) * 0.03
	_mood = move_toward(_mood, 0.0, delta)
	rotation.y = lerp_angle(rotation.y, _yaw, clampf(delta * 10.0, 0.0, 1.0))
	_pose(clampf(delta * 9.0, 0.0, 1.0))
	_orient_props()
	_face(delta)

## Monta a pose do quadro (ângulos por osso + alvos das mãos) e aplica suavizando.
func _pose(k: float) -> void:
	var p := {} # osso -> Vector3 (ângulos em radianos)
	var hands := {} # "D"/"E" -> [alvo local, polo local] (cinemática inversa)
	var hip := Vector3.ZERO
	var b: Vector4 = _body.belly
	# Braço afastado do corpo o bastante para passar pela barriga.
	var open := asin(clampf((b.z - 0.134) / 0.23, 0.0, 0.9)) + 0.05
	p.BracoD = Vector3(0, 0, -open)
	p.BracoE = Vector3(0, 0, open)
	p.AntebracoD = Vector3(-0.15, 0, 0)
	p.AntebracoE = Vector3(-0.15, 0, 0)
	p.Peito = Vector3(sin(_time * 2.2) * 0.02, 0, 0) # respirando
	p.Coluna = Vector3(0, 0, sin(_time * 0.9) * 0.015)
	if _walking:
		_step += get_process_delta_time() * passo * 6.5
		var s := sin(_step)
		var c := cos(_step)
		p.CoxaD = Vector3(-0.5 * s, 0, 0)
		p.CoxaE = Vector3(0.5 * s, 0, 0)
		p.CanelaD = Vector3(maxf(0.0, c) * 0.9 + 0.05, 0, 0)
		p.CanelaE = Vector3(maxf(0.0, -c) * 0.9 + 0.05, 0, 0)
		p.PeD = Vector3(-maxf(0.0, c) * 0.25, 0, 0)
		p.PeE = Vector3(-maxf(0.0, -c) * 0.25, 0, 0)
		p.BracoD = Vector3(0.45 * s, 0, -open)
		p.BracoE = Vector3(-0.45 * s, 0, open)
		p.AntebracoD = Vector3(-0.35 - 0.15 * maxf(0.0, -s), 0, 0)
		p.AntebracoE = Vector3(-0.35 - 0.15 * maxf(0.0, s), 0, 0)
		p.Coluna = Vector3(0.06, 0.1 * s, 0)
		p.Cabeca = Vector3(-0.04, -0.06 * s, 0)
		hip = Vector3(0, -0.035 + absf(c) * 0.03, 0)
	elif _aiming:
		# Pose de tacada de verdade: corpo de lado e bem debruçado, perna da frente dobrada e a de
		# trás esticada, braço da ponte esticado com a mão na mesa, cotovelo do taco para cima e
		# antebraço caído, queixo quase em cima do taco.
		var lean := debrucar
		p.Quadril = Vector3(0, -0.45, 0) # quadril de lado (o direito vai para trás)
		p.Coluna = Vector3(lean * 0.55, 0.2, 0)
		p.Peito = Vector3(lean * 0.45, 0.1, 0) # o ombro esquerdo fica na frente
		p.Pescoco = Vector3(-lean * 0.5, 0.08, 0)
		p.Cabeca = Vector3(-lean * 0.45, 0.07, 0)
		p.CoxaE = Vector3(-0.42, 0.25, 0) # perna da frente dobrada
		p.CanelaE = Vector3(0.5, 0, 0)
		p.PeE = Vector3(-0.1, 0.3, 0)
		p.CoxaD = Vector3(0.22, 0.3, -0.08) # perna de trás esticada
		p.CanelaD = Vector3(0.04, 0, 0)
		p.PeD = Vector3(0.0, -0.2, 0)
		hip = Vector3(-HIP_SHIFT, -0.06, -0.05) # quadril puxado para o lado do taco: a cabeça fica em cima dele
		if _stick and is_instance_valid(_stick):
			hands.D = [to_local(_stick.global_transform * Vector3(0, _grip, 0)), Vector3(-0.3, 1.0, -1.2)]
			hands.E = [to_local(_bridge), Vector3(1.0, 0.6, 0.0)]
	elif _alarm > 0.0:
		# Flagra: aponta para a câmera (você), pula e faz cara de bravo.
		var cam := get_viewport().get_camera_3d()
		var shoulder := Vector3(-0.21, 1.26, 0)
		var aim := Vector3(0, 1.3, 1.0)
		if cam:
			aim = to_local(cam.global_position)
		hands.D = [shoulder + (aim - shoulder).normalized() * 0.7, Vector3(-0.5, -1.0, 0)]
		hands.E = _on_hip(1.0) # mão na cintura
		var look := aim - Vector3(0, 1.6, 0)
		p.Cabeca = Vector3(clampf(-atan2(look.y, Vector2(look.x, look.z).length()), -0.5, 0.5), clampf(atan2(look.x, look.z), -0.9, 0.9), 0)
		p.Coluna = Vector3(-0.08, 0, 0)
		hip = Vector3(0, absf(sin(_alarm * 9.0)) * 0.07 if _alarm > 1.2 else 0.0, 0)
	elif _mood > 0.0:
		# Comemorando: braços para cima e pulinhos.
		hands.D = [Vector3(-0.28, 1.85, 0.08), Vector3(-1, 0, 0)]
		hands.E = [Vector3(0.28, 1.85, 0.08), Vector3(1, 0, 0)]
		p.Cabeca = Vector3(-0.25, 0, 0)
		hip = Vector3(0, absf(sin(_mood * 8.0)) * 0.06, 0)
	elif _mood < 0.0:
		# Lamentando: mão na testa (funciona com qualquer chapéu) e a outra na cintura.
		hands.D = [Vector3(-0.02, 1.64, 0.27), Vector3(-1, -0.4, 0.3)]
		hands.E = _on_hip(1.0)
		p.Cabeca = Vector3(0.35, 0, 0)
		p.Coluna = Vector3(0.12, 0, 0)
	elif _watching:
		var watch := _watch_pose()
		var away := _away_pose()
		var mix := 0.0
		match estado:
			Olhar.DISTRAIDO:
				mix = 1.0
			Olhar.VIRANDO:
				var t := 1.0 - clampf(_timer / maxf(aviso, 0.01), 0.0, 1.0)
				mix = 1.0 - t * t # vira devagar no começo e rápido no fim
		for bone in watch.p.keys() + away.p.keys():
			p[bone] = (watch.p.get(bone, Vector3.ZERO) as Vector3).lerp(away.p.get(bone, Vector3.ZERO), mix)
		for side in ["D", "E"]:
			var a: Array = watch.hands[side]
			var c: Array = away.hands[side]
			hands[side] = [(a[0] as Vector3).lerp(c[0], mix), (a[1] as Vector3).lerp(c[1], mix)]
	if not _aiming: # em pé: nenhuma mão dentro do corpo ou da cabeça
		for side in hands:
			hands[side][0] = _clear(hands[side][0], 0.055)
	_apply(p, hands, hip, k)

## Olhando a mesa de braço cruzado: antebraços na frente do peito, mão perto do outro braço.
func _watch_pose() -> Dictionary:
	var chest := _torso(1.1)
	var front := chest.z + chest.y
	return {"p": {"Cabeca": Vector3(0.18, 0, 0), "Peito": Vector3(0.02, 0, 0)}, "hands": {
		"D": [Vector3(0.15, 1.08, front + 0.06), Vector3(-1.0, -0.7, 0.25)],
		"E": [Vector3(-0.15, 1.12, front + 0.12), Vector3(1.0, -0.7, 0.25)]}}

## Distraído (celular, cerveja ou TV).
func _away_pose() -> Dictionary:
	_gulp = false
	match distracao:
		Distracao.CELULAR:
			var chest := _torso(1.2)
			var front := chest.z + chest.y + 0.2
			return {"p": {"Cabeca": Vector3(0.5, 0.1, 0), "Pescoco": Vector3(0.12, 0, 0)}, "hands": {
				"D": [Vector3(-0.05, 1.27, front), Vector3(-1.0, -0.6, 0)],
				"E": [Vector3(0.05, 1.25, front), Vector3(1.0, -0.6, 0)]}}
		Distracao.CERVEJA:
			_gulp = fmod(_time, 4.0) < 1.3 # de tempos em tempos um gole
			var belly_front := _torso(1.0)
			var cup := Vector3(-0.03, 1.47, 0.27) if _gulp else Vector3(-0.13, 1.0, belly_front.z + belly_front.y + 0.1)
			return {"p": {"Cabeca": Vector3(-0.4 if _gulp else 0.0, 0.3 if not _gulp else 0.0, 0)}, "hands": {
				"D": [cup, Vector3(-1.0, -0.6, 0)],
				"E": _on_hip(1.0)}}
	# TV: vira o rosto para o lado, mão na cintura, rindo.
	return {"p": {"Cabeca": Vector3(-0.1, 0.95, 0), "Pescoco": Vector3(0, 0.35, 0), "Peito": Vector3(0, 0.22, 0)}, "hands": {
		"D": _on_hip(-1.0), "E": _on_hip(1.0)}}

## Mão na cintura (lado -1 direita, 1 esquerda): do lado do quadril, cotovelo para fora.
func _on_hip(side: float) -> Array:
	var t := _torso(0.95)
	return [Vector3(side * (t.x + 0.07), 0.95, t.z), Vector3(side, 0.05, -0.25)]

## Perfil do tronco (o mesmo que o corpo.gd usou para montar a malha).
func _torso(y: float) -> Vector3:
	return Corpo.profile(y, barriga)

## Empurra um ponto (local do personagem, em pé) para fora do tronco e da cabeça.
## margin = raio da mão/cotovelo: o que sobra fica encostado na superfície, não dentro.
func _clear(p: Vector3, margin: float) -> Vector3:
	if p.y > 0.74 and p.y < 1.36:
		var t := _torso(clampf(p.y, 0.8, 1.3))
		var q := Vector2(p.x / (t.x + margin), (p.z - t.z) / (t.y + margin))
		if q.length() < 1.0:
			q = q.normalized() if q.length() > 0.001 else Vector2(0, 1)
			p.x = q.x * (t.x + margin)
			p.z = t.z + q.y * (t.y + margin)
	var c := Vector3(0, 1.38, 0) + Corpo.HEAD
	var r := Corpo.HEAD_R + Vector3.ONE * margin
	var d := (p - c) / r
	if d.length() < 1.0:
		d = d.normalized() if d.length() > 0.001 else Vector3(0, 0, 1)
		p = c + d * r
	return p

## Copo sempre em pé (inclinado no gole) e a tela do celular virada para o rosto.
func _orient_props() -> void:
	var up := global_basis.orthonormalized()
	var cup: Node3D = _body.cup
	if cup.visible:
		var tilt := -1.1 if _gulp and estado == Olhar.DISTRAIDO else 0.0
		cup.global_basis = (up * Basis(Vector3.RIGHT, tilt)).scaled(Vector3.ONE * altura)
	var phone: Node3D = _body.phone
	if phone.visible:
		var eyes: Vector3 = (_body.eyes[0].global_position + _body.eyes[1].global_position) * 0.5
		var to_face := eyes - phone.global_position
		if to_face.length() > 0.01:
			phone.global_basis = Basis.looking_at(-to_face, up.y).scaled(Vector3.ONE * altura)

## Aplica a pose suavizando (k) e resolve os braços com alvo.
func _apply(p: Dictionary, hands: Dictionary, hip: Vector3, k: float) -> void:
	var sk: Skeleton3D = _body.skeleton
	var bones: Dictionary = _body.bones
	_hip = _hip.lerp(hip, k)
	sk.set_bone_pose_position(bones.Quadril, Vector3(0, 0.80, 0) + _hip)
	for bone in bones:
		var side: String = bone.right(1)
		if (bone.begins_with("Braco") or bone.begins_with("Antebraco")) and hands.has(side):
			continue # o braço com alvo é resolvido depois do tronco
		_turn(sk, bones[bone], p.get(bone, Vector3.ZERO), k)
	for side in hands:
		_reach(sk, bones["Braco" + side], bones["Antebraco" + side], hands[side][0], hands[side][1], k)

func _turn(sk: Skeleton3D, bone: int, euler: Vector3, k: float) -> void:
	var target := Quaternion.from_euler(euler)
	var now: Quaternion = _rot.get(bone, target)
	now = now.slerp(target, k)
	_rot[bone] = now
	sk.set_bone_pose_rotation(bone, now)

## Cinemática inversa de dois ossos: põe a mão no alvo (local do personagem) com o cotovelo
## apontando para o "polo".
func _reach(sk: Skeleton3D, upper: int, lower: int, target_local: Vector3, pole_local: Vector3, k: float) -> void:
	var to_sk := sk.transform.affine_inverse() # personagem -> espaço do esqueleto
	var target := to_sk * target_local
	var parent_pose := sk.get_bone_global_pose(sk.get_bone_parent(upper))
	var shoulder := parent_pose * sk.get_bone_rest(upper).origin
	var a := sk.get_bone_rest(lower).origin.length()
	var b := 0.25 + 0.07 # antebraço + meia mão (a mão "pega" no meio da luva)
	var reach := shoulder.distance_to(target)
	var d := clampf(reach, absf(a - b) + 0.01, a + b - 0.005)
	var dir := (target - shoulder).normalized()
	var pole := (to_sk.basis * pole_local).normalized()
	var side := (pole - dir * pole.dot(dir))
	side = side.normalized() if side.length() > 0.001 else Vector3.UP
	var along := (a * a + d * d - b * b) / (2.0 * d)
	var bend := sqrt(maxf(0.0, a * a - along * along))
	var elbow := shoulder + dir * along + side * bend
	if not _aiming: # cotovelo dentro do corpo: gira o cotovelo para fora (mesma mão, outro ângulo)
		var out := _clear(elbow, 0.065)
		if out.distance_to(elbow) > 0.001:
			var push := out - (shoulder + dir * along)
			push -= dir * push.dot(dir)
			if push.length() > 0.001:
				elbow = shoulder + dir * along + push.normalized() * bend
	var hand := shoulder + dir * d
	var up_local := parent_pose.basis.orthonormalized().inverse() * (elbow - shoulder).normalized()
	var q_up := Quaternion(Vector3.DOWN, up_local)
	var now_up: Quaternion = _rot.get(upper, q_up)
	now_up = now_up.slerp(q_up, k)
	_rot[upper] = now_up
	sk.set_bone_pose_rotation(upper, now_up)
	var upper_pose := sk.get_bone_global_pose(upper)
	var low_local := upper_pose.basis.orthonormalized().inverse() * (hand - upper_pose.origin - upper_pose.basis.orthonormalized() * Vector3(0, -a, 0)).normalized()
	var q_low := Quaternion(Vector3.DOWN, low_local)
	var now_low: Quaternion = _rot.get(lower, q_low)
	now_low = now_low.slerp(q_low, k)
	_rot[lower] = now_low
	sk.set_bone_pose_rotation(lower, now_low)

## Rosto: piscar, para onde as pupilas olham, sobrancelha e boca conforme o momento.
func _face(delta: float) -> void:
	_blink -= delta
	var shut := 0.0
	if _blink < 0.0:
		shut = 1.0
		if _blink < -0.12:
			_blink = randf_range(2.0, 4.5)
	var look := Vector2.ZERO
	var brow := 0.0 # > 0 bravo (pontas para dentro), < 0 assustado
	var mouth := Vector3(1.0, 1.0, 1.0)
	var squint := 0.0
	if _alarm > 0.0:
		brow = 0.45
		mouth = Vector3(0.55, 2.6, 1.0) # "Ô!"
	elif _aiming:
		brow = 0.2
		squint = 0.55 # fecha um olho para mirar
		mouth = Vector3(0.6, 0.6, 1.0)
		look = Vector2(0, -0.006)
	elif _mood > 0.0:
		mouth = Vector3(1.25, 2.0, 1.0)
		brow = -0.2
	elif _mood < 0.0:
		mouth = Vector3(0.8, 0.7, 1.0)
		brow = -0.35
	elif _watching:
		match estado:
			Olhar.MESA:
				brow = 0.15
				look = Vector2(0, -0.008)
			Olhar.DISTRAIDO:
				look = Vector2(0.0, -0.012) if distracao == Distracao.CELULAR else Vector2(0.01, 0)
				mouth = Vector3(1.1, 1.6, 1.0) if distracao == Distracao.TV else mouth
			Olhar.VIRANDO:
				look = Vector2(0.01, 0.0)
	var eyes: Array = _body.eyes
	var k := clampf(delta * 14.0, 0.0, 1.0)
	for i in eyes.size():
		var eye: Node3D = eyes[i]
		var open := 1.0 - shut
		if i == 1:
			open *= 1.0 - squint
		eye.scale.y = lerpf(eye.scale.y, maxf(0.08, open), k * 2.0)
		var pupil: Node3D = _body.pupils[i]
		pupil.position.x = lerpf(pupil.position.x, look.x, k)
		pupil.position.y = lerpf(pupil.position.y, look.y, k)
		var brow_node: Node3D = _body.brows[i]
		var s := -1.0 if i == 0 else 1.0
		brow_node.rotation.z = lerpf(brow_node.rotation.z, brow * s, k)
	var m: Node3D = _body.mouth
	m.scale = m.scale.lerp(mouth, k)
