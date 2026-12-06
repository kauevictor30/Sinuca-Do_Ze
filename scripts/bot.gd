extends RefCounted
## Bot pela técnica da "bola fantasma": mira onde a branca precisa estar no impacto.

const Table := preload("res://scripts/physics.gd")
const ERROR := [0.045, 0.018, 0.004] # radianos: fácil, médio, difícil

static func _clear(table: Table, from: Vector2, to: Vector2, ignore: Array) -> bool:
	for b in table.balls:
		if not b.alive or ignore.has(b.num):
			continue
		var close := Geometry2D.get_closest_point_to_segment(b.pos, from, to)
		if close.distance_to(b.pos) < 2.0 * Table.R * 0.95:
			return false
	for t in table.traps: # copo, garrafa, caranguejo... no caminho: tacada ruim
		if Table.is_solid(t):
			var close := Geometry2D.get_closest_point_to_segment(t.pos, from, to)
			if close.distance_to(t.pos) < t.r + Table.R:
				return false
	return true

static func choose(table: Table, targets: Array, level: int) -> Dictionary:
	var cue: Dictionary = table.ball(0)
	var best := {}
	var best_score := -INF
	for num in targets:
		var obj: Dictionary = table.ball(num)
		for p in table.open_pockets():
			var to_pocket: Vector2 = (p - obj.pos).normalized()
			var ghost: Vector2 = obj.pos - to_pocket * 2.0 * Table.R
			var aim: Vector2 = ghost - cue.pos
			var cut := aim.normalized().dot(to_pocket)
			if cut < 0.25:
				continue
			if not _clear(table, cue.pos, ghost, [0, num]) or not _clear(table, obj.pos, p, [0, num]):
				continue
			var d_pocket: float = obj.pos.distance_to(p)
			var score := cut * 2.0 - aim.length() * 0.4 - d_pocket * 0.5
			if score > best_score:
				best_score = score
				var power := clampf(0.22 + (aim.length() + d_pocket / cut) * 0.17, 0.2, 0.9)
				best = {"dir": aim.normalized(), "power": power}
	if best.is_empty():
		# Sem tacada boa: ao menos acerta direto uma bola alvo com o caminho livre (bater noutra
		# antes é falta — na Sinuca do Bar, encostar numa bola dele mesmo dá sopro para você).
		var free := targets.filter(func(n): return _clear(table, cue.pos, table.ball(n).pos, [0, n]))
		var target: Dictionary = table.ball((free if not free.is_empty() else targets).pick_random())
		var fallback: Vector2 = target.pos - cue.pos
		best = {"dir": fallback.normalized(), "power": 0.45}
	best.dir = best.dir.rotated(randfn(0.0, ERROR[level]))
	return best
