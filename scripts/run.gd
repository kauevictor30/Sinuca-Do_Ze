extends RefCounted
## Roguelite: estado da corrida + progresso permanente (o que faz ser "lite").

const SAVE_PATH := "user://save.json"
const Table := preload("res://scripts/physics.gd")
## Andares, mundos e perks são dados editáveis no inspetor (scripts/dados/*.gd):
## dados/campanha.tres lista os andares em ordem e os perks; cada andar aponta para o seu mundo.
## Aqui fica só a regra do jogo que usa esses números.
const CAMPAIGN_PATH := "res://dados/campanha.tres"

const UPGRADES := {
	"vida": {"name": "Coração de Feltro", "desc": "Começa com +1 vida", "cost": 30, "max": 2},
	"tacada": {"name": "Pulso Firme", "desc": "+1 tacada em todo andar", "cost": 25, "max": 3},
	"sorte": {"name": "Amuleto", "desc": "Começa com um perk aleatório", "cost": 40, "max": 1},
}

var campaign: Campanha = load(CAMPAIGN_PATH)
var meta := {"chalk": 0, "up": {}, "music": 0.8, "sfx": 1.0}
var floor_num := 1
var lives := 1
var perks := {}
var shots := 0
var notes: Array = [] ## Avisos da última tacada ("ÁGUA DE COCO! +1"): o main mostra na tela.
var _coco_ready := false
var _golden_hit := false

func _init() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
		if data is Dictionary:
			meta.merge(data, true)

func save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(meta))

func up(id: String) -> int:
	return int(meta.up.get(id, 0))

func perk(id: String) -> int:
	return int(perks.get(id, 0))

func buy(id: String) -> bool:
	var u: Dictionary = UPGRADES[id]
	if up(id) >= u.max or int(meta.chalk) < u.cost:
		return false
	meta.chalk = int(meta.chalk) - u.cost
	meta.up[id] = up(id) + 1
	save()
	return true

func start() -> void:
	floor_num = 1
	perks = {}
	lives = 1 + up("vida")
	if up("sorte") > 0:
		take(offer()[0])

func offer() -> Array:
	var pool: Array = []
	var worlds := campaign.mundos()
	var next := worlds.find(floor_at(floor_num + 1).mundo)
	for p in campaign.perks:
		if p.mundo and worlds.find(p.mundo) < next:
			continue # o mundo desse perk já passou
		if perk(p.id) < p.maximo:
			pool.append(p.id)
	pool.shuffle()
	return pool.slice(0, 3)

func take(id: String) -> void:
	if id == "vida":
		lives += 1
	perks[id] = perk(id) + 1

# ---------- O andar atual (dados/andares/*.tres) ----------

func floor_count() -> int:
	return campaign.andares.size()

## Dados de um andar (1 = primeiro). Fora da lista, repete o último.
func floor_at(n: int) -> AndarDados:
	return campaign.andares[clampi(n - 1, 0, floor_count() - 1)]

func floor_data() -> AndarDados:
	return floor_at(floor_num)

func world() -> MundoDados:
	return floor_data().mundo

## Primeiro andar de um mundo novo (mostra a abertura do mundo).
func new_world() -> bool:
	return floor_num > 1 and floor_at(floor_num - 1).mundo != world()

func boss() -> String:
	return floor_data().chefe

func is_duel() -> bool:
	return floor_data().is_duel()

func duelist() -> String:
	return floor_data().adversario if is_duel() else ""

func bot_level() -> int:
	return floor_data().nivel_do_bot

func ball_count() -> int:
	return floor_data().bolas

func setup_floor(table) -> void:
	var f := floor_data()
	var w := f.mundo
	var numbers: Array
	if f.is_duel():
		# Mini Bola 8: k lisas, k listradas e a 8 no meio do triângulo.
		var k := clampi(f.bolas, 1, 7)
		var solids := range(1, 8)
		var stripes := range(9, 16)
		solids.shuffle()
		stripes.shuffle()
		numbers = []
		for i in k:
			numbers.append_array([solids[i], stripes[i]])
		numbers.insert(mini(4, numbers.size()), 8)
	else:
		numbers = range(1, 16)
		numbers.erase(8)
		numbers.shuffle()
		numbers = numbers.slice(0, clampi(f.bolas, 1, 14))
	table.rack(numbers)
	table.pocket_radius = 0.065 * (1.0 + 0.12 * perk("boca")) * f.cacapas
	table.friction = (0.45 - 0.09 * perk("liso") + f.atrito_extra) * w.atrito
	table.bounce = w.quique
	table.gravity = Table.G * w.gravidade
	table.blast = 0.9 * perk("bomba")
	table.magnet = 1.1 * perk("ima")
	table.kick = 0.15 * perk("quentao")
	table.cue_drag = 0.3 * perk("bota")
	# Ladeira na diagonal, para um canto sorteado; o 2º andar do mundo usa a força maior.
	var slope := (w.ladeira.y if f.segundo_andar else w.ladeira.x) * (1.0 - 0.5 * perk("nivel"))
	var corner := Vector2([-1.0, 1.0].pick_random(), [-1.0, 1.0].pick_random()).normalized()
	table.tilt = corner * slope
	shuffle_wind(table)
	place_traps(table)
	table.golden = randi() % 6 if perk("coringa") > 0 and not f.is_duel() else -1
	_coco_ready = perk("coco") > 0
	_golden_hit = false
	notes = []
	shots = 0 if f.is_duel() else numbers.size() + f.tacadas_extras + 2 * perk("folego") + up("tacada")

## Armadilhas do mundo (e as extras do andar) em lugares sorteados. O tipo no recurso segue a
## mesma ordem do enum Trap da física.
func place_traps(table) -> void:
	var f := floor_data()
	for a: ArmadilhaDados in f.mundo.armadilhas + f.armadilhas_extras:
		for i in a.count(f.segundo_andar):
			if a.tipo == Table.Trap.PORTAL:
				table.place_portals(a.raio, a.aparencia)
			else:
				table.place_trap(a.tipo, a.raio, a.forca, a.aparencia)

## Nomes das armadilhas deste andar, para a abertura ("Copo americano, Poça de cerveja").
func trap_names() -> Array:
	var f := floor_data()
	var names: Array = []
	for a: ArmadilhaDados in f.mundo.armadilhas + f.armadilhas_extras:
		if a.count(f.segundo_andar) > 0 and a.nome != "" and not names.has(a.nome):
			names.append(a.nome)
	return names

## Vento do mundo: troca de lado a cada tacada (o main chama antes de cada vez).
func shuffle_wind(table) -> void:
	var f := floor_data()
	var strength := (f.mundo.vento.y if f.segundo_andar else f.mundo.vento.x) * (1.0 - 0.5 * perk("sol"))
	table.wind = Vector2.RIGHT.rotated(randf() * TAU) * strength

func reward() -> int:
	var amount := 5 + floor_num * 2 + shots
	if _golden_hit:
		amount *= 2 # Caçapa Coringa: giz em dobro
	meta.chalk = int(meta.chalk) + amount
	save()
	return amount

## Processa uma tacada. Devolve "continua", "limpou", "perdeu_vida" ou "fim".
func resolve(table, potted: Array) -> String:
	notes = []
	shots -= 1
	if potted.has(0):
		if perk("anjo") == 0:
			shots -= 1
		table.respot_cue()
	var objects := potted.filter(func(n): return n != 0)
	if perk("combo") > 0 and objects.size() >= 2:
		shots += 1
	if _coco_ready and not objects.is_empty():
		_coco_ready = false
		shots += 1
		notes.append("ÁGUA DE COCO! +1")
	if table.golden_pots > 0:
		_golden_hit = true
		shots += table.golden_pots
		notes.append("CAÇAPA CORINGA! +%d" % table.golden_pots)
	var left: Array = table.balls.filter(func(b): return b.alive and b.num != 0)
	if left.is_empty():
		return "limpou"
	if shots > 0:
		return "continua"
	return lose_life()

## Devolve "perdeu_vida" ou "fim".
func lose_life() -> String:
	lives -= 1
	return "perdeu_vida" if lives > 0 else "fim"
