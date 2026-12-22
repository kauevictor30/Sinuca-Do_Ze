extends RefCounted
## O salão do bar do Zé: uma grade de células de meio metro e os móveis em cima dela.
## Só regra e dados (nada de 3D nem dinheiro): quem desenha e cobra é o reforma.gd.
## Célula (0, 0) é o canto do salão; x vai para a direita e y para o fundo (o z do 3D).

const Moveis := preload("res://scripts/moveis.gd")
const SAVE_PATH := "user://salao.json"
const CELL := 0.5 ## Metros por célula.
const SIZES := [10, 12, 14, 16] ## Lado do salão em células: 5 m, 6 m, 7 m e 8 m.
const EXPAND_PRICE := [0, 500, 1200, 2500] ## Preço para chegar a cada tamanho.
const CLEARANCE := 2 ## Células livres em volta da mesa de sinuca: o espaço do taco (1 m).
## O bar do primeiro dia: a mesa, o balcão, o freezer velho e dois engradados.
const START := [
	{"id": "mesa_sinuca", "cell": Vector2i(2, 3), "rot": 0},
	{"id": "balcao_cimento", "cell": Vector2i(3, 0), "rot": 0},
	{"id": "freezer_velho", "cell": Vector2i(0, 9), "rot": 0},
	{"id": "engradado", "cell": Vector2i(9, 9), "rot": 0},
	{"id": "engradado", "cell": Vector2i(8, 9), "rot": 0},
]

var level := 0 ## Índice em SIZES.
var items: Array = [] ## {"id": String, "cell": Vector2i, "rot": 0..3}

func _init() -> void:
	reset()

func reset() -> void:
	level = 0
	items = START.duplicate(true)

func size() -> int:
	return SIZES[level]

## Pegada na grade: largura e fundo trocam quando o móvel está de lado.
static func footprint(id: String, rot: int) -> Vector2i:
	var s: Vector2i = Moveis.info(id).size
	return Vector2i(s.y, s.x) if rot % 2 == 1 else s

func rect(item: Dictionary) -> Rect2i:
	return Rect2i(item.cell, footprint(item.id, item.rot))

## Centro do móvel em metros, no chão do salão (x, z).
func center(item: Dictionary) -> Vector2:
	var r := rect(item)
	return (Vector2(r.position) + Vector2(r.size) * 0.5) * CELL

func table_index() -> int:
	for i in items.size():
		if items[i].id == "mesa_sinuca":
			return i
	return -1

## Móvel que está na célula (-1 = chão vazio).
func item_at(cell: Vector2i) -> int:
	for i in items.size():
		if rect(items[i]).has_point(cell):
			return i
	return -1

## Chão livre para andar: dentro do salão e sem móvel (a mesa de sinuca também é móvel).
func walkable(cell: Vector2i) -> bool:
	return Rect2i(0, 0, size(), size()).has_point(cell) and item_at(cell) < 0

## "" se o móvel cabe ali; senão o motivo, para mostrar ao jogador. ignore = o próprio móvel
## sendo movido. wall = false pula a regra da parede (ao carregar: ampliar desencosta móveis).
func check(id: String, cell: Vector2i, rot: int, ignore := -1, wall := true) -> String:
	var r := Rect2i(cell, footprint(id, rot))
	var room := Rect2i(0, 0, size(), size())
	if not room.encloses(r):
		return "Não cabe aí: fica pra fora do salão."
	var table: bool = Moveis.info(id).regra == "centro"
	if table and not room.encloses(r.grow(CLEARANCE)):
		return "A mesa precisa de 1 metro livre em volta pro taco."
	for i in items.size():
		if i == ignore:
			continue
		var other := rect(items[i])
		if other.intersects(r):
			return "Já tem um móvel aí."
		if table and other.intersects(r.grow(CLEARANCE)):
			return "Tira os móveis de perto: a mesa precisa de espaço pro taco."
		if items[i].id == "mesa_sinuca" and other.grow(CLEARANCE).intersects(r):
			return "Esse lugar é de quem está jogando sinuca."
	if wall and Moveis.info(id).regra == "parede" and not _touches_wall(r):
		return "Esse vai encostado na parede."
	return ""

func _touches_wall(r: Rect2i) -> bool:
	return r.position.x == 0 or r.position.y == 0 or r.end.x == size() or r.end.y == size()

func move(i: int, cell: Vector2i) -> String:
	var why := check(items[i].id, cell, items[i].rot, i)
	if why == "":
		items[i].cell = cell
	return why

## Gira um quarto de volta em torno do centro (se couber).
func rotate(i: int) -> String:
	var item: Dictionary = items[i]
	var rot: int = (item.rot + 1) % 4
	var cell: Vector2i = item.cell + (footprint(item.id, item.rot) - footprint(item.id, rot)) / 2
	var why := check(item.id, cell, rot, i)
	if why == "":
		item.cell = cell
		item.rot = rot
	return why

## Primeiro lugar livre para um móvel novo (-1 na célula = não cabe em lugar nenhum).
func free_spot(id: String) -> Dictionary:
	for rot in 2:
		for y in size():
			for x in size():
				if check(id, Vector2i(x, y), rot) == "":
					return {"cell": Vector2i(x, y), "rot": rot}
	return {"cell": Vector2i(-1, -1), "rot": 0}

## Põe um móvel novo; devolve o índice (-1 = não coube).
func add(id: String) -> int:
	var spot := free_spot(id)
	if spot.cell.x < 0:
		return -1
	items.append({"id": id, "cell": spot.cell, "rot": spot.rot})
	return items.size() - 1

func remove(i: int) -> void:
	items.remove_at(i)

func can_expand() -> bool:
	return level + 1 < SIZES.size()

func expand_price() -> int:
	return EXPAND_PRICE[level + 1] if can_expand() else 0

## O salão cresce uma célula para cada lado; os móveis ficam onde estavam no chão.
func expand() -> void:
	if not can_expand():
		return
	var grow: int = (SIZES[level + 1] - size()) / 2
	level += 1
	for item in items:
		item.cell += Vector2i(grow, grow)

# ---------- Salvar ----------

func save() -> void:
	var list := []
	for item in items:
		list.append({"id": item.id, "x": item.cell.x, "y": item.cell.y, "rot": item.rot})
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"level": level, "items": list}))

## Lê o salão salvo. Arquivo estragado (móvel que não existe, sobreposto, sem mesa) volta ao bar do primeiro dia.
func load_saved() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not (data is Dictionary and data.get("items") is Array):
		return
	level = clampi(int(data.get("level", 0)), 0, SIZES.size() - 1)
	items = []
	for raw in data.items:
		var id := str(raw.get("id", "")) if raw is Dictionary else ""
		var cell := Vector2i(int(raw.get("x", -99)), int(raw.get("y", -99))) if raw is Dictionary else Vector2i(-99, -99)
		var rot := posmod(int(raw.get("rot", 0)), 4) if raw is Dictionary else 0
		if not Moveis.LIST.has(id) or check(id, cell, rot, -1, false) != "":
			reset()
			return
		items.append({"id": id, "cell": cell, "rot": rot})
	if table_index() < 0:
		reset()
