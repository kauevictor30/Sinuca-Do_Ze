@tool
extends RefCounted
## Física pura da mesa (plano 2D). Não conhece nada de tela: o 3D só desenha o resultado.

const HALF_W := 1.27
const HALF_H := 0.635
const R := 0.0286
const SUBSTEPS := 10
const MAX_SPEED := 5.0
const RAIL_BOUNCE := 0.78
const FOLLOW := 0.7   ## Quanto o efeito alto/baixo empurra a branca depois do choque.
const SIDE_K := 0.5   ## Quanto o efeito lateral desvia a branca na tabela.
const SIDE_KEEP := 0.5 ## Fração do efeito lateral que sobra depois de cada tabela.
## Linha da cabeceira (a "linha" do bar): na sinuca de boteco, a bola na mão vai atrás dela (x < HEAD_X).
const HEAD_X := -HALF_W * 0.5
## Ponto da preta (centro do triângulo): onde ela volta se cair na saída do boteco.
const FOOT_SPOT := Vector2(0.55 + 2 * R * 1.75, 0.0)

var balls: Array = []
var pocket_radius := 0.065
var friction := 0.45
var magnet := 0.0
var blast := 0.0
# Regras dos mundos do roguelite (valores neutros = mesa normal do bar).
var wind := Vector2.ZERO ## Brisa da praia: aceleração constante nas bolas que estão rolando.
var tilt := Vector2.ZERO ## Mesa torta do arraial: idem, a ladeira puxa as bolas que rolam.
var bounce := RAIL_BOUNCE ## Quanto a tabela devolve (Lua: mais elástica).
var cue_drag := 0.0 ## Bota de Astronauta: atrito extra só na branca.
var kick := 0.0 ## Quentão: a branca empurra mais forte as bolas que acerta.
var golden := -1 ## Caçapa Coringa: índice da caçapa dourada (-1 = nenhuma).
var golden_pots := 0 ## Bolas que caíram na caçapa dourada nesta tacada.
## Efeito da branca: x = lado (+ direita), y = altura (+ em cima segue, - embaixo volta).
var spin := Vector2.ZERO
## Armadilhas do roguelite (copo, poça, caranguejo, bombinha, cratera...). Cada uma é um
## dicionário {kind, pos, r, power, look, alive}; quem cria é place_trap(), a partir dos dados
## (scripts/dados/armadilha_dados.gd). O 3D só desenha (scripts/armadilhas.gd).
enum Trap { POST, STICKY, CRITTER, BOMB, PORTAL }
var traps: Array = []
var closed: Array = [] ## Caçapas tampadas (índices de pockets()): a cartola do Avarento, a coroa do Rei.
var _clock := 0.0 ## Tempo de bola rolando: o bicho só anda enquanto a mesa está viva.
# Registro da tacada atual
var first_hit := -1
var potted: Array = []
var pocket_of := {} ## num -> índice da caçapa (em pockets()) onde a bola caiu nesta tacada.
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
	balls.append({"num": num, "pos": pos, "vel": Vector2.ZERO, "alive": true})

func ball(num: int) -> Dictionary:
	for b in balls:
		if b.num == num:
			return b
	return {}

func shoot(dir: Vector2, power: float, english := Vector2.ZERO) -> void:
	first_hit = -1
	potted = []
	pocket_of = {}
	blast_used = false
	golden_pots = 0
	spin = english.limit_length(1.0)
	ball(0).vel = dir.normalized() * clampf(power, 0.05, 1.0) * MAX_SPEED
	events.append({"t": "cue", "pos": ball(0).pos, "power": power})

func moving() -> bool:
	for b in balls:
		if b.alive and b.vel.length_squared() > 0.0:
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

func _move(dt: float) -> void:
	for b in balls:
		if not b.alive or b.vel == Vector2.ZERO:
			continue
		b.pos += b.vel * dt
		# Vento e ladeira só empurram quem já rola (bola parada fica parada, senão a vez nunca acaba).
		# O roguelite garante que essa força é menor que o atrito, então a bola sempre acaba parando.
		b.vel += (wind + tilt) * dt
		var speed: float = b.vel.length()
		var drag := friction + (cue_drag if b.num == 0 else 0.0) + _sticky(b.pos)
		var new_speed := maxf(0.0, speed - (drag + speed * 0.25) * dt)
		b.vel = b.vel * (new_speed / speed) if new_speed > 0.01 else Vector2.ZERO
		if b.num == 0:
			spin *= exp(-speed * dt * 0.4) # o efeito se gasta conforme a branca rola
		var mouth = null
		for p in open_pockets():
			var dist: float = b.pos.distance_to(p)
			if dist < pocket_radius:
				_pot(b, p)
				break
			if dist < pocket_radius * 1.7:
				mouth = p
				if magnet > 0.0 and b.num != 0:
					b.vel += (p - b.pos).normalized() * magnet * dt
		if not b.alive:
			continue
		if mouth != null:
			# Na boca da caçapa não há tabela; se escapar da mesa ali, caiu.
			if absf(b.pos.x) > HALF_W or absf(b.pos.y) > HALF_H:
				_pot(b, mouth)
			continue
		for axis in 2:
			var limit := (HALF_W if axis == 0 else HALF_H) - R
			if absf(b.pos[axis]) > limit:
				b.pos[axis] = signf(b.pos[axis]) * limit
				events.append({"t": "rail", "pos": b.pos, "speed": absf(b.vel[axis])})
				b.vel = bank(b.vel, axis, spin.x if b.num == 0 else 0.0, bounce)
				if b.num == 0:
					spin.x *= SIDE_KEEP

## Rebote na tabela. O efeito lateral empurra a bola para o lado do efeito
## (visto por quem tacou), proporcional à força com que ela bateu.
static func bank(v: Vector2, axis: int, side: float, k := RAIL_BOUNCE) -> Vector2:
	var right := v.rotated(PI * 0.5)
	var push := absf(v[axis]) * side * SIDE_K
	v[axis] *= -k
	v[1 - axis] += signf(right[1 - axis]) * push
	return v

func _pot(b: Dictionary, pocket: Vector2) -> void:
	b.alive = false
	events.append({"t": "pot", "pos": b.pos, "num": b.num, "speed": b.vel.length(), "pocket": pocket})
	if golden >= 0 and b.num != 0 and pockets()[golden].distance_to(pocket) < 0.001:
		golden_pots += 1
		events.append({"t": "golden", "pos": pocket})
	b.vel = Vector2.ZERO
	potted.append(b.num)
	pocket_of[b.num] = nearest_pocket(pocket)

## Índice (em pockets()) da caçapa mais perto de um ponto.
func nearest_pocket(p: Vector2) -> int:
	var all := pockets()
	var best := 0
	for i in all.size():
		if all[i].distance_to(p) < all[best].distance_to(p):
			best = i
	return best

## Caçapa para onde a tacada manda a bola `num` (a mesma conta da mira).
## É assim que a preta é "cantada": a caçapa da linha amarela no momento da tacada.
## Se a mira não acerta a bola, vale a caçapa mais perto dela.
func aimed_pocket(dir: Vector2, english: Vector2, num: int) -> int:
	var plan := predict(dir, english, 0)
	var target: PackedVector2Array = plan.target
	var b := ball(num)
	if plan.ghost != null and target.size() == 2 and b.pos.distance_to(target[0]) < 0.001:
		# Rumo da bola atingida: a caçapa mais alinhada com ele (mesmo que a linha passe de leve).
		var d: Vector2 = (target[1] - target[0]).normalized()
		var all := pockets()
		var best := -1
		var best_score := -INF
		for i in all.size():
			var to: Vector2 = all[i] - target[0]
			var score := d.dot(to.normalized()) - to.length() * 0.05
			if score > best_score:
				best_score = score
				best = i
		return best
	return nearest_pocket(b.pos)

func _collide() -> void:
	for i in balls.size():
		var a: Dictionary = balls[i]
		if not a.alive:
			continue
		for j in range(i + 1, balls.size()):
			var b: Dictionary = balls[j]
			if not b.alive:
				continue
			var d: Vector2 = b.pos - a.pos
			var dist := d.length()
			if dist >= 2.0 * R or dist == 0.0:
				continue
			# Descobrimos o choque já com as bolas sobrepostas, e a linha dos centros sai torta
			# (uns 2 graus num corte). Então voltamos as duas ao instante exato do encosto:
			# |d - w*s| = 2R é uma equação do 2º grau em s (s = quanto tempo voltar).
			var w: Vector2 = b.vel - a.vel
			var dw := d.dot(w)
			var back := 0.0
			if dw < 0.0:
				var ww := w.length_squared()
				back = (dw + sqrt(dw * dw - ww * (dist * dist - 4.0 * R * R))) / ww
				a.pos -= a.vel * back
				b.pos -= b.vel * back
				d = b.pos - a.pos
				dist = d.length()
			var n := d / dist
			var rel: float = (a.vel - b.vel).dot(n)
			if rel <= 0.0:
				# Encostadas sem se aproximar (ex.: no triângulo): só desgruda.
				var overlap := 2.0 * R - dist
				a.pos -= n * overlap * 0.5
				b.pos += n * overlap * 0.5
				continue
			events.append({"t": "ball", "pos": a.pos + n * R, "speed": rel})
			var cue_dir: Vector2 = a.vel.normalized() if a.num == 0 else b.vel.normalized()
			var impulse := n * rel * 0.975
			a.vel -= impulse
			b.vel += impulse
			if kick > 0.0 and (a.num == 0) != (b.num == 0): # Quentão: a bola acertada sai mais forte
				var other: Dictionary = b if a.num == 0 else a
				other.vel += (n if a.num == 0 else -n) * rel * kick
			a.pos += a.vel * back # devolve o tempo que voltamos, já com as velocidades novas
			b.pos += b.vel * back
			if first_hit == -1 and (a.num == 0 or b.num == 0):
				first_hit = b.num if a.num == 0 else a.num
				# Efeito alto/baixo: no primeiro choque a rotação da branca vira "segue" ou "volta".
				var cue: Dictionary = a if a.num == 0 else b
				cue.vel += cue_dir * spin.y * rel * FOLLOW
				spin.y = 0.0
				if blast > 0.0 and not blast_used:
					blast_used = true
					_explode(a.pos + n * R)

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

## Caminho da branca (rebatendo em até `banks` tabelas), bola fantasma no contato, rumo da
## bola atingida e desvio da branca depois do choque. Usa as mesmas regras de step(),
## então a mira mostra o que a física vai fazer (menos o atrito, que só encurta o caminho).
func predict(dir: Vector2, english: Vector2, banks: int) -> Dictionary:
	var pos: Vector2 = ball(0).pos
	var d := dir.normalized()
	var side := english.x
	var out := {"path": PackedVector2Array([pos]), "ghost": null, "target": PackedVector2Array(),
		"after": PackedVector2Array(), "pocket": false, "blocked": false}
	for i in banks + 1:
		var wall := _trace(pos, d)
		var hit := _cast(pos, d, pos.distance_to(wall.to))
		var block := _cast_trap(pos, d)
		if block < hit.t: # um copo (ou caranguejo) no caminho: a linha para nele
			out.path.append(pos + d * block)
			out.blocked = true
			return out
		if not hit.ball.is_empty():
			var ghost: Vector2 = pos + d * hit.t
			out.path.append(ghost)
			out.ghost = ghost
			var n: Vector2 = (hit.ball.pos - ghost).normalized()
			var obj := _trace(hit.ball.pos, n)
			out.target = PackedVector2Array([hit.ball.pos, obj.to])
			out.pocket = obj.pocket
			# Mesmo choque do _collide (com velocidade 1): perde a parte na linha dos centros e ganha o efeito.
			var hit_cos := d.dot(n)
			var v := d - n * hit_cos * 0.975 + d * english.y * hit_cos * FOLLOW
			if v.length() > 0.03:
				var leave := _trace(ghost, v.normalized())
				var reach := minf(ghost.distance_to(leave.to), 0.45 * v.length())
				out.after = PackedVector2Array([ghost, ghost + v.normalized() * reach])
			return out
		out.path.append(wall.to)
		if wall.pocket:
			return out
		d = bank(d, wall.axis, side, bounce).normalized()
		side *= SIDE_KEEP
		pos = wall.to
	return out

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

## Posição, velocidade e "viva" de cada bola, na ordem de `balls` (o outro lado usa a mesma ordem).
func snapshot() -> PackedFloat32Array:
	var data := PackedFloat32Array()
	for b in balls:
		data.append_array([b.pos.x, b.pos.y, b.vel.x, b.vel.y, 1.0 if b.alive else 0.0])
	return data

func apply_snapshot(data: PackedFloat32Array) -> void:
	for i in mini(balls.size(), data.size() / 5):
		var b: Dictionary = balls[i]
		b.pos = Vector2(data[i * 5], data[i * 5 + 1])
		b.vel = Vector2(data[i * 5 + 2], data[i * 5 + 3])
		b.alive = data[i * 5 + 4] > 0.5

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
## max_x limita até onde ela pode ir (HEAD_X = atrás da linha da cabeceira).
func free_spot(want: Vector2, max_x := INF) -> Vector2:
	var right := minf(HALF_W - R, max_x)
	var p := Vector2(clampf(want.x, -HALF_W + R, right), clampf(want.y, -HALF_H + R, HALF_H - R))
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
		p = Vector2(randf_range(-1.0, minf(1.0, right)), randf_range(-0.45, 0.45))
	return p

func respot_cue(want: Vector2 = Vector2(-0.65, 0.0), max_x := INF) -> void:
	var cue := ball(0)
	cue.alive = true
	cue.vel = Vector2.ZERO
	cue.pos = free_spot(want, max_x)

## Devolve uma bola encaçapada à mesa, o mais perto possível de `want` (a preta no ponto dela).
func respot_ball(num: int, want: Vector2 = FOOT_SPOT) -> void:
	var b := ball(num)
	b.vel = Vector2.ZERO
	# Como no bar: se o ponto está ocupado, ela vai para trás dele (rumo ao fundo da mesa).
	var p := want
	while p.x < HALF_W - R and not _spot_clear(p, b):
		p.x += R * 0.5
	if not _spot_clear(p, b):
		p = free_spot(want)
	b.pos = p
	b.alive = true

func _spot_clear(p: Vector2, me: Dictionary) -> bool:
	for other in balls:
		if other.num != me.num and other.alive and other.pos.distance_to(p) < 2.05 * R:
			return false
	return true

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
