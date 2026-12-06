@tool
extends RefCounted
## Física pura da mesa. Não conhece nada de tela: o 3D só desenha o resultado.
##
## Cada bola tem posição e velocidade no plano do pano (Vector2), altura acima do pano (h, vh: a
## bola pode pular) e a ROTAÇÃO DE VERDADE, um vetor ω em 3D (w). Todo efeito sai dessa rotação
## e do atrito, como numa mesa de verdade, sem regra inventada para cada caso:
##  - taco em cima da bola: ela roda para a frente e "segue" depois do choque;
##  - taco embaixo: roda para trás e "volta"; bem embaixo a sola cava a bola e ela pula;
##  - taco no lado: gira em pé (efeito lateral), muda o ângulo na tabela e "joga" a bola acertada;
##  - taco inclinado: empurra a bola contra a ardósia e ela quica (pulo); inclinado e de lado, faz
##    curva (massé) para contornar uma bola no caminho.
##
## Eixos: o plano (x, y) do pano é o (x, z) do Godot, e "para cima" é o +Y do Godot. Assim w e os
## pontos de contato usam a mesma convenção do 3D, e o view.gd gira a bola direto com w.

const HALF_W := 1.27
const HALF_H := 0.635
const R := 0.0286
const SUBSTEPS := 10
const MAX_SPEED := 6.0
const RAIL_BOUNCE := 0.78
const G := 9.81 ## Gravidade da Terra (m/s²). A da mesa (gravity) muda na Lua.
# Atritos e quiques (valores de mesa de verdade; ver o README, seção "Física das bolas").
const MU_SLIDE := 0.2 ## Pano x bola escorregando (puxada, seguida, massé e o começo de toda tacada).
const MU_RAIL := 0.14 ## Tabela x bola: é ele que faz o efeito lateral abrir ou fechar o ângulo.
const MU_TIP := 0.6 ## Sola do taco com giz. Define até onde dá para bater fora do centro sem escorregar.
const E_BALL := 0.95 ## Quanto um choque entre bolas devolve (resina é quase perfeita).
const E_SLATE := 0.5 ## Quanto a ardósia devolve quando a bola cai de um pulo.
const SPIN_DECAY := 10.0 ## rad/s²: o efeito lateral (bola girando em pé) se gasta no pano.
const RAIL_LIFT := 0.4 ## Altura do bico da tabela acima do centro da bola, em raios (7R/5 do pano).
const HOP_MIN := 0.12 ## Abaixo disso (m/s para cima) a bola nem sai do pano.
const TIP_REACH := 0.7 ## Efeito máximo (1.0 na bolinha) = 70% do raio em cima e dos lados...
const TIP_REACH_LOW := 0.95 ## ...e 95% embaixo: dá para "cavar" a bola (pulo sem inclinar o taco).
const MAX_ELEVATION := 1.13 ## 65°: taco quase em pé (massé).

var balls: Array = []
var pocket_radius := 0.065
var friction := 0.45
var magnet := 0.0
var blast := 0.0
# Regras dos mundos do roguelite (valores neutros = mesa normal do bar).
var wind := Vector2.ZERO ## Brisa da praia: aceleração constante nas bolas que estão rolando.
var tilt := Vector2.ZERO ## Mesa torta do arraial: idem, a ladeira puxa as bolas que rolam.
var bounce := RAIL_BOUNCE ## Quanto a tabela devolve (Lua: mais elástica).
var gravity := G ## Puxa a bola pulada de volta para o pano (Lua: ela voa longe).
var cue_drag := 0.0 ## Bota de Astronauta: atrito extra só na branca.
var kick := 0.0 ## Quentão: a branca empurra mais forte as bolas que acerta.
var golden := -1 ## Caçapa Coringa: índice da caçapa dourada (-1 = nenhuma).
var golden_pots := 0 ## Bolas que caíram na caçapa dourada nesta tacada.
## Armadilhas do roguelite (copo, poça, caranguejo, bombinha, cratera...). Cada uma é um
## dicionário {kind, pos, r, power, look, alive}; quem cria é place_trap(), a partir dos dados
## (scripts/dados/armadilha_dados.gd). O 3D só desenha (scripts/armadilhas.gd).
enum Trap { POST, STICKY, CRITTER, BOMB, PORTAL }
var traps: Array = []
var closed: Array = [] ## Caçapas tampadas (índices de pockets()): a cartola do Avarento, a coroa do Rei.
var _clock := 0.0 ## Tempo de bola rolando: o bicho só anda enquanto a mesa está viva.
# Registro da tacada atual
var first_hit := -1
var cue_hits: Array = [] ## Todas as bolas que a branca encostou nesta tacada (na ordem).
var potted: Array = []
var blast_used := false
# Acontecimentos da tacada (sons e efeitos leem isto). Quem consome limpa a lista.
var events: Array = []

func pockets() -> Array:
	return [Vector2(-HALF_W, -HALF_H), Vector2(0, -HALF_H - 0.012), Vector2(HALF_W, -HALF_H),
		Vector2(-HALF_W, HALF_H), Vector2(0, HALF_H + 0.012), Vector2(HALF_W, HALF_H)]

## Caçapas abertas (sem cartola em cima). Na tampada a bola bate como numa tabela.
func open_pockets() -> Array:
	if closed.is_empty():
		return pockets()
	var list: Array = []
	var all := pockets()
	for i in all.size():
		if not closed.has(i):
			list.append(all[i])
	return list

func add_ball(num: int, pos: Vector2) -> void:
	balls.append({"num": num, "pos": pos, "vel": Vector2.ZERO, "alive": true,
		"w": Vector3.ZERO, "h": 0.0, "vh": 0.0})

func ball(num: int) -> Dictionary:
	for b in balls:
		if b.num == num:
			return b
	return {}

## Tacada. english = onde a sola bate na branca, vista por quem taca (x: + direita, y: + em cima),
## de -1 a 1 (a bolinha de efeito). elevation = inclinação do taco em radianos (0 = deitado).
func shoot(dir: Vector2, power: float, english := Vector2.ZERO, elevation := 0.0) -> void:
	first_hit = -1
	cue_hits = []
	potted = []
	blast_used = false
	golden_pots = 0
	var cue := ball(0)
	var hop := _launch(cue, dir, power, english, elevation)
	events.append({"t": "cue", "pos": cue.pos, "power": power, "jump": hop})

## Põe a branca em movimento como a sola do taco manda. Devolve a velocidade do pulo (0 = no pano).
func _launch(cue: Dictionary, dir: Vector2, power: float, english: Vector2, elevation: float) -> float:
	var hit := strike(dir, power, english, elevation)
	var v: Vector3 = hit.vel
	cue.vel = Vector2(v.x, v.z)
	cue.w = hit.w
	cue.h = 0.0
	cue.vh = 0.0
	if v.y < 0.0:
		_bounce_slate(cue, -v.y) # taco inclinado: a bola é prensada na ardósia e quica
	elif v.y > HOP_MIN:
		cue.vh = v.y # a sola pegou por baixo e levantou a bola ("cavada")
	return cue.vh

## Onde a sola encosta na branca (relativo ao centro, eixos do Godot) e o eixo do taco (apontando
## para dentro da bola). O view.gd usa isto para desenhar o taco no lugar certo.
static func cue_contact(dir: Vector2, english: Vector2, elevation: float) -> Dictionary:
	var f := Vector3(dir.x, 0.0, dir.y).normalized()
	var right := f.cross(Vector3.UP)
	var el := clampf(elevation, 0.0, MAX_ELEVATION)
	var axis := f * cos(el) - Vector3.UP * sin(el)
	var up := right.cross(axis)
	var e := english.limit_length(1.0)
	var off := Vector2(e.x * TIP_REACH, e.y * (TIP_REACH if e.y > 0.0 else TIP_REACH_LOW)).limit_length(0.95)
	var at := Vector3.ZERO
	for i in 20:
		at = (right * off.x + up * off.y - axis * sqrt(1.0 - off.length_squared())) * R
		if at.y > -0.8 * R: # o taco não atravessa o pano: com ele inclinado, não dá para ir tão embaixo
			break
		off.y += 0.05
	return {"at": at, "axis": axis}

## O choque do taco: velocidade (3D, a parte y é vertical) e rotação que a branca ganha.
## A sola só empurra de lado até o limite do atrito do giz (cone de MU_TIP em volta da normal da
## bola). Bem fora do centro, o empurrão vira para a normal: embaixo a bola sobe (pulo), dos lados
## ela espirra um pouco para fora e sai mais fraca (quase um "escorregão" do taco).
static func strike(dir: Vector2, power: float, english := Vector2.ZERO, elevation := 0.0) -> Dictionary:
	var hit := cue_contact(dir, english, elevation)
	var at: Vector3 = hit.at
	var axis: Vector3 = hit.axis
	var inward := -at / R
	var speed := clampf(power, 0.05, 1.0) * MAX_SPEED
	var push := axis
	var angle := axis.angle_to(inward)
	var cone := atan(MU_TIP)
	if angle > cone:
		var slide := (axis - inward * axis.dot(inward)).normalized()
		push = (inward * cos(cone) + slide * sin(cone)).normalized()
		speed *= cos(angle - cone)
	# Bola maciça: I = 2/5 m R², então ω = (r × J) / I = 5/(2R²) · (r × v).
	return {"vel": push * speed, "w": at.cross(push) * speed * 2.5 / (R * R), "miscue": angle > cone}

## Parada de verdade: sem andar, sem pular e sem escorregar (girar em pé não segura a vez).
static func resting(b: Dictionary) -> bool:
	return b.vel == Vector2.ZERO and b.h == 0.0 and b.vh == 0.0 and b.w.x == 0.0 and b.w.z == 0.0

func moving() -> bool:
	for b in balls:
		if b.alive and not resting(b):
			return true
	return false

func step(delta: float) -> void:
	var dt := delta / SUBSTEPS
	for i in SUBSTEPS:
		_clock += dt
		_walk_critters(dt)
		_move(dt)
		_collide()
		_hit_traps()

# ---------- Movimento de uma bola ----------

## Velocidade do ponto da bola que encosta no pano. Zero = rolando; outra coisa = escorregando.
static func slip(b: Dictionary) -> Vector2:
	return Vector2(b.vel.x + R * b.w.z, b.vel.y - R * b.w.x)

## Impulso (por unidade de massa, eixos do Godot) aplicado no ponto `at` da superfície da bola.
static func _impulse(b: Dictionary, at: Vector3, j: Vector3) -> void:
	b.vel += Vector2(j.x, j.z)
	b.vh += j.y
	b.w += at.cross(j) * (2.5 / (R * R))

## Atrito do pano: puxa o ponto de contato contra o escorregão. O ponto de contato muda 7/2 vezes
## mais rápido que o centro (o atrito também gira a bola), daí o 3.5. Devolve true se já rola.
static func _grip(b: Dictionary, most: float) -> bool:
	var u := slip(b)
	var us := u.length()
	if us == 0.0:
		return true
	var f := minf(most, us / 3.5)
	_impulse(b, Vector3(0.0, -R, 0.0), Vector3(-u.x / us * f, 0.0, -u.y / us * f))
	return f < most

## A bola bate no pano vindo de cima (ou é prensada pelo taco) com velocidade `into`.
func _bounce_slate(b: Dictionary, into: float) -> void:
	_grip(b, MU_SLIDE * (1.0 + E_SLATE) * into) # o quique também morde o pano
	var up := E_SLATE * into
	b.vh = up if up > HOP_MIN else 0.0

## Anda um passo: no ar (voo) ou no pano (escorregando até pegar o rolamento, depois rolando).
## ideal = sem vento, ladeira e resistência ao rolamento (a mira mostra só a geometria do efeito).
func _advance(b: Dictionary, dt: float, ideal := false) -> void:
	b.pos += b.vel * dt
	if not ideal:
		# Vento e ladeira só empurram quem já se mexe (bola parada fica parada, senão a vez nunca
		# acaba). O roguelite garante que essa força é menor que o atrito: a bola sempre para.
		b.vel += (wind + tilt) * dt
	if b.h > 0.0 or b.vh > 0.0:
		b.h += b.vh * dt
		b.vh -= gravity * dt
		if b.h <= 0.0:
			var into: float = -b.vh
			b.h = 0.0
			b.vh = 0.0
			_bounce_slate(b, into)
			if not ideal:
				events.append({"t": "land", "pos": b.pos, "speed": into, "num": b.num})
		return
	var scale := clampf(friction / 0.45, 0.3, 2.0) # perks e mundos que mexem no pano valem aqui também
	if _grip(b, MU_SLIDE * G * scale * dt) and not ideal:
		# Rolando: só a resistência ao rolamento (o pano afunda um tiquinho na frente da bola).
		var speed: float = b.vel.length()
		var drag := friction + (cue_drag if b.num == 0 else 0.0) + _sticky(b.pos)
		var new_speed := maxf(0.0, speed - (drag + speed * 0.25) * dt)
		b.vel = b.vel * (new_speed / speed) if new_speed > 0.01 else Vector2.ZERO
		b.w.x = b.vel.y / R
		b.w.z = -b.vel.x / R
	b.w.y = move_toward(b.w.y, 0.0, SPIN_DECAY * dt)
	if b.vel == Vector2.ZERO:
		b.w = Vector3.ZERO

## Tabela. O bico fica acima do centro da bola, então o choque também mexe na rotação: a bola que
## chega rolando sai meio "freada", e o atrito com o efeito lateral abre ou fecha o ângulo.
## Devolve true se bateu (estava indo contra ela).
func _cushion(b: Dictionary, axis: int, side: float) -> bool:
	var n := Vector3(side, 0.0, 0.0) if axis == 0 else Vector3(0.0, 0.0, side)
	var into: float = b.vel[axis] * side
	if into <= 0.0:
		return false
	var at := (n * sqrt(1.0 - RAIL_LIFT * RAIL_LIFT) + Vector3.UP * RAIL_LIFT) * R
	var jn := (1.0 + bounce) * into
	_impulse(b, at, -n * jn)
	var u: Vector3 = Vector3(b.vel.x, b.vh, b.vel.y) + b.w.cross(at)
	u -= n * u.dot(n)
	var ul := u.length()
	if ul > 0.0:
		_impulse(b, at, -u / ul * minf(MU_RAIL * jn, ul / 3.5))
	if b.h == 0.0 and b.vh < HOP_MIN:
		b.vh = 0.0 # o pano segura: só uma pancada forte faz a bola saltar da tabela
	return true

func _move(dt: float) -> void:
	for b in balls:
		if not b.alive or resting(b):
			continue
		_advance(b, dt)
		var mouth = null
		var low: bool = b.h < R # no ar, a bola passa por cima da caçapa
		for p in open_pockets():
			var dist: float = b.pos.distance_to(p)
			if dist < pocket_radius and low:
				_pot(b, p)
				break
			if dist < pocket_radius * 1.7:
				mouth = p
				if magnet > 0.0 and b.num != 0:
					b.vel += (p - b.pos).normalized() * magnet * dt
		if not b.alive:
			continue
		if mouth != null and low:
			# Na boca da caçapa não há tabela; se escapar da mesa ali, caiu.
			if absf(b.pos.x) > HALF_W or absf(b.pos.y) > HALF_H:
				_pot(b, mouth)
			continue
		for axis in 2:
			var limit := (HALF_W if axis == 0 else HALF_H) - R
			if absf(b.pos[axis]) > limit:
				var side := signf(b.pos[axis])
				b.pos[axis] = side * limit
				var speed := absf(b.vel[axis])
				if _cushion(b, axis, side):
					events.append({"t": "rail", "pos": b.pos, "speed": speed})

func _pot(b: Dictionary, pocket: Vector2) -> void:
	b.alive = false
	events.append({"t": "pot", "pos": b.pos, "num": b.num, "speed": b.vel.length(), "pocket": pocket})
	if golden >= 0 and b.num != 0 and pockets()[golden].distance_to(pocket) < 0.001:
		golden_pots += 1
		events.append({"t": "golden", "pos": pocket})
	b.vel = Vector2.ZERO
	b.w = Vector3.ZERO
	b.h = 0.0
	b.vh = 0.0
	potted.append(b.num)

## Choque entre duas bolas, já encostadas (centros a 2R, em 3D: uma pode estar no ar).
## Normal: troca de velocidade quase perfeita (E_BALL). Tangente: o atrito entre as bolas "joga" a
## bola acertada um pouco para o lado do corte (e do efeito lateral) — o "throw" de verdade.
## Devolve a velocidade de aproximação (0 = não estavam se aproximando).
static func _hit(a: Dictionary, b: Dictionary, kick := 0.0) -> float:
	var d := Vector3(b.pos.x - a.pos.x, b.h - a.h, b.pos.y - a.pos.y)
	var n := d.normalized()
	var va := Vector3(a.vel.x, a.vh, a.vel.y)
	var vb := Vector3(b.vel.x, b.vh, b.vel.y)
	var rel := (va - vb).dot(n)
	if rel <= 0.0:
		return 0.0
	var jn := rel * (1.0 + E_BALL) * 0.5
	_impulse(a, n * R, -n * jn)
	_impulse(b, -n * R, n * jn)
	var s: Vector3 = (Vector3(a.vel.x, a.vh, a.vel.y) + a.w.cross(n * R)) - (Vector3(b.vel.x, b.vh, b.vel.y) + b.w.cross(-n * R))
	s -= n * s.dot(n)
	var sl := s.length()
	if sl > 0.0:
		# Atrito bola-bola cai com a velocidade de escorregão (medido em bolas de resina).
		var mu := 0.00995 + 0.108 * exp(-1.088 * sl)
		var jt := minf(mu * jn, sl / 7.0) # 7 = 3.5 de cada bola
		_impulse(a, n * R, -s / sl * jt)
		_impulse(b, -n * R, s / sl * jt)
	if kick > 0.0 and (a.num == 0) != (b.num == 0): # Quentão: a bola acertada sai mais forte
		var other: Dictionary = b if a.num == 0 else a
		var push := (n if a.num == 0 else -n) * rel * kick
		other.vel += Vector2(push.x, push.z)
	for x in [a, b]:
		if x.h == 0.0 and x.vh < HOP_MIN:
			x.vh = 0.0 # bola no pano: a mesa segura o empurrão para baixo
	return rel

func _collide() -> void:
	for i in balls.size():
		var a: Dictionary = balls[i]
		if not a.alive:
			continue
		for j in range(i + 1, balls.size()):
			var b: Dictionary = balls[j]
			if not b.alive:
				continue
			var d := Vector3(b.pos.x - a.pos.x, b.h - a.h, b.pos.y - a.pos.y)
			var dist := d.length()
			if dist >= 2.0 * R or dist == 0.0:
				continue
			# Descobrimos o choque já com as bolas sobrepostas, e a linha dos centros sai torta
			# (uns 2 graus num corte). Então voltamos as duas ao instante exato do encosto:
			# |d - w*s| = 2R é uma equação do 2º grau em s (s = quanto tempo voltar).
			var w := Vector3(b.vel.x - a.vel.x, b.vh - a.vh, b.vel.y - a.vel.y)
			var dw := d.dot(w)
			var back := 0.0
			if dw < 0.0:
				var ww := w.length_squared()
				back = (dw + sqrt(maxf(0.0, dw * dw - ww * (dist * dist - 4.0 * R * R)))) / ww
				_rewind(a, back)
				_rewind(b, back)
			var rel := _hit(a, b, kick)
			if rel <= 0.0:
				# Encostadas sem se aproximar (ex.: no triângulo): só desgruda, no plano.
				var flat := Vector2(d.x, d.z)
				if flat == Vector2.ZERO:
					continue
				var n := flat.normalized()
				var overlap := 2.0 * R - dist
				a.pos -= n * overlap * 0.5
				b.pos += n * overlap * 0.5
				continue
			events.append({"t": "ball", "pos": (a.pos + b.pos) * 0.5, "speed": rel})
			_climb(a, back)
			_climb(b, back)
			a.pos += a.vel * back # devolve o tempo que voltamos, já com as velocidades novas
			b.pos += b.vel * back
			if a.num == 0 or b.num == 0:
				var touched: int = b.num if a.num == 0 else a.num
				if not cue_hits.has(touched):
					cue_hits.append(touched)
			if first_hit == -1 and (a.num == 0 or b.num == 0):
				first_hit = b.num if a.num == 0 else a.num
				if blast > 0.0 and not blast_used:
					blast_used = true
					_explode((a.pos + b.pos) * 0.5)

## Volta a bola `s` segundos em linha reta (no plano e na altura).
static func _rewind(b: Dictionary, s: float) -> void:
	b.pos -= b.vel * s
	_climb(b, -s)

## Só a altura: anda `s` segundos com a velocidade vertical (nunca abaixo do pano).
static func _climb(b: Dictionary, s: float) -> void:
	if b.h > 0.0 or b.vh != 0.0:
		b.h = maxf(0.0, b.h + b.vh * s)

func _explode(center: Vector2) -> void:
	events.append({"t": "blast", "pos": center})
	for b in balls:
		var d: float = b.pos.distance_to(center)
		if b.alive and b.num != 0 and d < 0.3:
			b.vel += (b.pos - center).normalized() * blast * (1.0 - d / 0.3)

# ---------- Armadilhas ----------

## Põe uma armadilha num lugar livre e justo: longe das caçapas, das bolas, das outras armadilhas
## e da linha da saída (a primeira tacada nunca fica bloqueada). Devolve {} se não coube.
func place_trap(kind: int, r: float, power := 1.0, look := "") -> Dictionary:
	for attempt in 400:
		var p := Vector2(randf_range(-HALF_W + 0.2, HALF_W - 0.2), randf_range(-HALF_H + 0.15, HALF_H - 0.15))
		if not _trap_spot_ok(p, r, kind):
			continue
		var t := {"kind": kind, "pos": p, "vel": Vector2.ZERO, "r": r, "power": power, "look": look, "alive": true}
		if kind == Trap.CRITTER: # atravessa a mesa no sentido curto, de lá para cá
			t.a = Vector2(p.x, -HALF_H + 0.1)
			t.b = Vector2(p.x, HALF_H - 0.1)
			t.phase = acos(clampf(1.0 - 2.0 * inverse_lerp(t.a.y, t.b.y, p.y), -1.0, 1.0))
		traps.append(t)
		return t
	return {}

## Duas crateras ligadas: a bola que entra numa sai pela outra, com a mesma velocidade.
func place_portals(r: float, look := "") -> void:
	var a := place_trap(Trap.PORTAL, r, 1.0, look)
	var b := place_trap(Trap.PORTAL, r, 1.0, look)
	if a.is_empty() or b.is_empty():
		traps.erase(a)
		traps.erase(b)
		return
	a.partner = traps.find(b)
	b.partner = traps.find(a)

func _trap_spot_ok(p: Vector2, r: float, kind: int) -> bool:
	for q in pockets():
		if q.distance_to(p) < 0.24 + r:
			return false
	var room := r + R + (0.0 if kind == Trap.STICKY else 0.07)
	for b in balls:
		if b.alive and b.pos.distance_to(p) < room:
			return false
	for t in traps:
		if t.pos.distance_to(p) < r + t.r + 0.1:
			return false
	# Linha da saída (da branca até o triângulo): só a poça pode ficar nela.
	if kind != Trap.STICKY and absf(p.y) < r + 0.08 and p.x > -0.85 and p.x < 0.62:
		return false
	return true

## Armadilhas que a bola não atravessa (a mira e o bot também olham para elas).
static func is_solid(t: Dictionary) -> bool:
	return t.alive and (t.kind == Trap.POST or t.kind == Trap.CRITTER or t.kind == Trap.BOMB)

func _sticky(p: Vector2) -> float:
	var extra := 0.0
	for t in traps:
		if t.kind == Trap.STICKY and p.distance_to(t.pos) < t.r:
			extra += t.power
	return extra

func _walk_critters(dt: float) -> void:
	for t in traps:
		if t.kind != Trap.CRITTER or not t.alive:
			continue
		var w: float = 1.6 * t.power # rad/s: uma travessia em ~2 s
		var k := 0.5 - 0.5 * cos(t.phase + _clock * w)
		var now: Vector2 = t.a.lerp(t.b, k)
		t.vel = (now - t.pos) / dt
		t.pos = now

func _hit_traps() -> void:
	for b in balls:
		if not b.alive:
			continue
		if b.has("warp") and traps[b.warp].pos.distance_to(b.pos) > traps[b.warp].r + R:
			b.erase("warp") # saiu da cratera de chegada: pode entrar de novo
		for i in traps.size():
			var t: Dictionary = traps[i]
			if not t.alive:
				continue
			var d: Vector2 = b.pos - t.pos
			var dist := d.length()
			if t.kind == Trap.PORTAL:
				if dist < t.r * 0.7 and b.get("warp", -1) != i and t.has("partner"):
					var out: Dictionary = traps[t.partner]
					b.pos = out.pos
					b.warp = t.partner
					events.append({"t": "warp", "pos": t.pos, "to": out.pos, "num": b.num})
				continue
			if not is_solid(t) or dist >= t.r + R or dist == 0.0:
				continue
			var n := d / dist
			b.pos = t.pos + n * (t.r + R) # desgruda
			var vn: float = (b.vel - t.vel).dot(n)
			if vn >= 0.0:
				continue
			b.vel -= n * vn * 1.65 # devolve 65%: copo e balde não são tabela
			events.append({"t": "trap", "pos": t.pos + n * t.r, "speed": -vn, "look": t.look, "num": b.num})
			if t.kind == Trap.BOMB and -vn > 0.15:
				t.alive = false
				_boom(t.pos, t.power)

## Bombinha junina: empurra tudo em volta (a bola que acendeu também).
func _boom(center: Vector2, power: float) -> void:
	events.append({"t": "blast", "pos": center})
	for b in balls:
		var d: float = b.pos.distance_to(center)
		if b.alive and d < 0.38:
			b.vel += (b.pos - center).normalized() * power * 1.3 * (1.0 - d / 0.38)

## Distância até a primeira armadilha sólida no caminho (INF se nenhuma).
func _cast_trap(from: Vector2, d: Vector2) -> float:
	var best := INF
	for t in traps:
		if not is_solid(t):
			continue
		var rel: Vector2 = t.pos - from
		var along := rel.dot(d)
		var reach: float = pow(t.r + R, 2.0)
		var miss := rel.length_squared() - along * along
		if along > 0.0 and miss < reach:
			best = minf(best, along - sqrt(reach - miss))
	return best

# ---------- Previsão (mira) ----------

## Caminho da branca (rebatendo em até `banks` tabelas), bola fantasma no contato, rumo da bola
## atingida e o caminho da branca depois do choque. Não é uma conta à parte: é a MESMA física de
## step() rodando numa cópia da branca (sem vento, ladeira e resistência ao rolamento, que só
## encurtam o caminho). Por isso a linha faz a curva do massé, o arco do pulo, o "joga" da bola
## acertada e a volta/seguida da branca exatamente como vai acontecer.
## `air` traz a altura de cada ponto de `path` (o view levanta a linha onde a branca voa).
func predict(dir: Vector2, english: Vector2, banks: int, power := 0.0, elevation := 0.0) -> Dictionary:
	var out := {"path": PackedVector2Array(), "air": PackedFloat32Array(), "ghost": null,
		"target": PackedVector2Array(), "after": PackedVector2Array(), "pocket": false, "blocked": false}
	var me := _copy(ball(0))
	_launch(me, dir, power if power > 0.05 else 0.5, english, elevation)
	var run := _trail(me, out.path, out.air, banks, true)
	out.pocket = run.end == "pocket"
	out.blocked = run.end == "trap"
	if run.end != "ball":
		return out
	var obj := _copy(run.ball)
	_hit(me, obj)
	out.ghost = Vector2(out.path[-1])
	var heading: Vector2 = obj.vel.normalized() if obj.vel != Vector2.ZERO else Vector2(obj.pos - out.ghost).normalized()
	var line := _trace(obj.pos, heading)
	out.target = PackedVector2Array([obj.pos, line.to])
	out.pocket = line.pocket
	var heights := PackedFloat32Array()
	out.after.append(me.pos)
	heights.append(me.h)
	_trail(me, out.after, heights, 1, false, 0.6)
	return out

## Cópia solta de uma bola (mexer nela não mexe na mesa).
static func _copy(b: Dictionary) -> Dictionary:
	return {"num": b.num, "pos": b.pos, "vel": b.vel, "alive": true, "w": b.w, "h": b.h, "vh": b.vh}

## Roda a física só para `me` (as outras bolas paradas), anotando os pontos do caminho onde ele
## faz curva, bate ou muda de altura. Para na bola encostada (end = "ball"), na caçapa, numa
## armadilha sólida, depois de `banks` tabelas + 1, quando para ou ao andar `reach` metros.
func _trail(me: Dictionary, path: PackedVector2Array, air: PackedFloat32Array, banks: int, hits: bool, reach := 8.0) -> Dictionary:
	const DT := 1.0 / 300.0
	path.append(me.pos)
	air.append(me.h)
	var heading: Vector2 = me.vel.normalized()
	var rails := 0
	var walked := 0.0
	var mark: Vector2 = me.pos
	for i in 1500: # 5 s de bola andando
		var before: Vector2 = me.pos
		_advance(me, DT, true)
		walked += before.distance_to(me.pos)
		if resting(me) or walked > reach:
			break
		if hits:
			for b in balls:
				if not b.alive or b.num == 0:
					continue
				var d := Vector3(b.pos.x - me.pos.x, b.h - me.h, b.pos.y - me.pos.y)
				if d.length() < 2.0 * R:
					# Volta ao encosto exato (mesma conta do _collide, com a outra bola parada).
					var v := Vector3(-me.vel.x, -me.vh, -me.vel.y)
					var dv := d.dot(v)
					var vv := v.length_squared()
					if dv < 0.0 and vv > 0.0:
						_rewind(me, (dv + sqrt(maxf(0.0, dv * dv - vv * (d.length_squared() - 4.0 * R * R)))) / vv)
					path.append(me.pos)
					air.append(me.h)
					return {"end": "ball", "ball": b}
			for t in traps:
				if is_solid(t) and me.pos.distance_to(t.pos) < t.r + R:
					path.append(me.pos)
					air.append(me.h)
					return {"end": "trap"}
		if me.h < R:
			for p in open_pockets():
				var dist: float = me.pos.distance_to(p)
				if dist < pocket_radius or (dist < pocket_radius * 1.7 and (absf(me.pos.x) > HALF_W or absf(me.pos.y) > HALF_H)):
					path.append(me.pos)
					air.append(me.h)
					return {"end": "pocket"}
		var bumped := false
		for axis in 2:
			var limit := (HALF_W if axis == 0 else HALF_H) - R
			if absf(me.pos[axis]) > limit and not _near_pocket(me.pos):
				var side := signf(me.pos[axis])
				me.pos[axis] = side * limit
				bumped = _cushion(me, axis, side) or bumped
		var now: Vector2 = me.vel.normalized()
		var flying: bool = me.h > 0.0
		# Ponto novo onde a linha dobra: tabela, curva do efeito ou, no ar, a cada 2 cm (o arco).
		if bumped or now.dot(heading) < 0.9994 or (flying and me.pos.distance_to(mark) > 0.02) or (flying != (air[-1] > 0.0)):
			path.append(me.pos)
			air.append(me.h)
			heading = now
			mark = me.pos
		if bumped:
			rails += 1
			if rails > banks:
				return {"end": "rail"}
	path.append(me.pos)
	air.append(me.h)
	return {"end": "stop"}

func _near_pocket(p: Vector2) -> bool:
	for q in open_pockets():
		if p.distance_to(q) < pocket_radius * 1.7:
			return true
	return false

## Até onde a bola anda em linha reta antes de bater na tabela ou cair numa caçapa.
func _trace(from: Vector2, d: Vector2) -> Dictionary:
	var t := INF
	var axis := 0
	for k in 2:
		if absf(d[k]) > 0.0001:
			var limit := (HALF_W if k == 0 else HALF_H) - R
			var tk := (signf(d[k]) * limit - from[k]) / d[k]
			if tk < t:
				t = tk
				axis = k
	var to := from + d * t
	var r2 := pocket_radius * pocket_radius
	for p in open_pockets():
		var rel: Vector2 = p - from
		var along := rel.dot(d)
		var miss := rel.length_squared() - along * along
		if along > 0.0 and along < t + pocket_radius and miss < r2:
			return {"to": from + d * maxf(0.0, along - sqrt(r2 - miss)), "axis": axis, "pocket": true}
	for p in open_pockets():
		if to.distance_to(p) < pocket_radius * 1.7: # sem tabela na boca da caçapa
			return {"to": to, "axis": axis, "pocket": true}
	return {"to": to, "axis": axis, "pocket": false}

## Primeira bola que a branca encostaria andando de `from` na direção `d`, até `max_t`.
func _cast(from: Vector2, d: Vector2, max_t: float) -> Dictionary:
	var best := {}
	var best_t := max_t
	var reach := 4.0 * R * R
	for b in balls:
		if not b.alive or b.num == 0:
			continue
		var rel: Vector2 = b.pos - from
		var along := rel.dot(d)
		var miss := rel.length_squared() - along * along
		if along > 0.0 and miss < reach:
			var t := along - sqrt(reach - miss)
			if t < best_t:
				best_t = t
				best = b
	return {"t": best_t, "ball": best}

# ---------- Rede ----------

## Posição, velocidade, "viva", altura e rotação de cada bola, na ordem de `balls` (o outro lado
## usa a mesma ordem). A rotação vai junto para o convidado ver a bola girar e pular igual.
const SNAP := 9

func snapshot() -> PackedFloat32Array:
	var data := PackedFloat32Array()
	for b in balls:
		data.append_array([b.pos.x, b.pos.y, b.vel.x, b.vel.y, 1.0 if b.alive else 0.0,
			b.h, b.w.x, b.w.y, b.w.z])
	return data

func apply_snapshot(data: PackedFloat32Array) -> void:
	for i in mini(balls.size(), data.size() / SNAP):
		var b: Dictionary = balls[i]
		var k := i * SNAP
		b.pos = Vector2(data[k], data[k + 1])
		b.vel = Vector2(data[k + 2], data[k + 3])
		b.alive = data[k + 4] > 0.5
		b.h = data[k + 5]
		b.w = Vector3(data[k + 6], data[k + 7], data[k + 8])

func state() -> Dictionary:
	var list: Array = []
	for b in balls:
		list.append([b.num, b.pos.x, b.pos.y, b.alive])
	return {"balls": list, "pocket_radius": pocket_radius, "friction": friction}

func load_state(s: Dictionary) -> void:
	balls = []
	for e in s.balls:
		add_ball(int(e[0]), Vector2(e[1], e[2]))
		balls[-1].alive = bool(e[3])
	pocket_radius = s.pocket_radius
	friction = s.friction

## Posição livre mais próxima do ponto desejado (bola na mão / reposição).
func free_spot(want: Vector2) -> Vector2:
	var p := Vector2(clampf(want.x, -HALF_W + R, HALF_W - R), clampf(want.y, -HALF_H + R, HALF_H - R))
	for attempt in 200:
		var ok := true
		for b in balls:
			if b.alive and b.num != 0 and b.pos.distance_to(p) < 2.1 * R:
				ok = false
		for q in pockets():
			if q.distance_to(p) < pocket_radius * 1.7:
				ok = false
		for t in traps:
			if (is_solid(t) or t.kind == Trap.PORTAL) and t.pos.distance_to(p) < t.r + R * 1.5:
				ok = false
		if ok:
			return p
		p = Vector2(randf_range(-1.0, 1.0), randf_range(-0.45, 0.45))
	return p

func respot_cue(want: Vector2 = Vector2(-0.65, 0.0)) -> void:
	var cue := ball(0)
	cue.alive = true
	cue.vel = Vector2.ZERO
	cue.w = Vector3.ZERO
	cue.h = 0.0
	cue.vh = 0.0
	cue.pos = free_spot(want)

## Monta a mesa com posições livres: branca em `cue` e cada bola em [num, Vector2].
## (A Sinuca do Bar usa isto: a branca no centro e as bolas de cada jogador no seu lado.)
func place(cue: Vector2, list: Array) -> void:
	balls = []
	add_ball(0, cue)
	for e in list:
		add_ball(int(e[0]), e[1])

## Monta um triângulo com as bolas informadas.
func rack(numbers: Array) -> void:
	balls = []
	add_ball(0, Vector2(-0.65, 0.0))
	var i := 0
	var row := 0
	while i < numbers.size():
		for k in row + 1:
			if i >= numbers.size():
				break
			var x := 0.55 + row * R * 1.75
			var y := (k - row * 0.5) * R * 2.02
			add_ball(numbers[i], Vector2(x, y))
			i += 1
		row += 1
