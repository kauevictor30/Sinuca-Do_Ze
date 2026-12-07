extends Node3D
## O salão do bar do Zé em 3D: chão, paredes, teto e móveis montados a partir da planta (salao.gd).
## Mora dentro do bar (bar.gd) e é o bar de verdade: aparece no menu, nas partidas e na reforma.
##
## A mesa de sinuca do jogo fica sempre na origem (view.gd e a física dependem disso). Então
## quem se ajusta é o salão: o nó room é o inverso do lugar da mesa na planta.
## Paredes e teto só têm a face de dentro (casa de bonecas): câmera de fora enxerga através.

const Salao := preload("res://scripts/salao.gd")
const Moveis := preload("res://scripts/moveis.gd")
const Toon := preload("res://scripts/toon.gd")
const Worlds := preload("res://scripts/worlds.gd")
const HEIGHT := 3.81 ## Pé-direito: o teto fica onde a luminária da mesa está pendurada.
const TILE_H := 1.4 ## Altura do azulejo na parede.
const BODY := 0.2 ## Meia largura do corpo do Zé andando: ele não encosta o nariz na parede.

var planta := Salao.new()
var ceiling_layer := 1 ## Camada visual do teto (o bar passa a dele, que as câmeras de cima escondem).
## Materiais da sala antiga (bar.gd passa os de cenas/bar.tscn): chao, azulejo, parede, friso, teto.
var materials := {}
var room: Node3D ## Tudo do salão, em metros a partir do canto (0, 0) da planta.
var nodes: Array[Node3D] = [] ## Desenho de cada móvel, na mesma ordem de planta.items.
var _shell: Node3D
var _furniture: Node3D

func _ready() -> void:
	planta.load_saved()
	room = Node3D.new()
	add_child(room)
	_shell = Node3D.new()
	room.add_child(_shell)
	_furniture = Node3D.new()
	room.add_child(_furniture)
	rebuild()

## Remonta tudo (depois de comprar, vender ou ampliar).
func rebuild() -> void:
	for child in _shell.get_children():
		child.free()
	for child in _furniture.get_children():
		child.free()
	nodes.clear()
	var side := planta.size() * Salao.CELL
	var mid := side * 0.5
	var floor_node := _quad(Vector2(side, side), Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(mid, 0, mid)))
	floor_node.material_override = materials.get("chao")
	var ceiling := _quad(Vector2(side, side), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(mid, HEIGHT, mid)))
	ceiling.material_override = materials.get("teto")
	ceiling.layers = 1 << (ceiling_layer - 1)
	# Cada parede olha para dentro: [giro em y, ponto do pé no meio da parede].
	for wall in [[0.0, Vector3(mid, 0, 0)], [PI, Vector3(mid, 0, side)], [PI * 0.5, Vector3(0, 0, mid)], [-PI * 0.5, Vector3(side, 0, mid)]]:
		var basis := Basis(Vector3.UP, wall[0])
		var foot: Vector3 = wall[1]
		_quad(Vector2(side, TILE_H), Transform3D(basis, foot + Vector3.UP * TILE_H * 0.5)).material_override = materials.get("azulejo")
		_quad(Vector2(side, HEIGHT - TILE_H), Transform3D(basis, foot + Vector3.UP * (TILE_H + HEIGHT) * 0.5)).material_override = materials.get("parede")
		# Friso de madeira onde o azulejo acaba (o roda-meio da sala antiga).
		var trim := Toon.box(_shell, Vector3(side, 0.06, 0.04), Vector3.ZERO, Color.WHITE)
		trim.transform = Transform3D(basis, foot + Vector3.UP * TILE_H + basis.z * 0.02)
		trim.material_override = materials.get("friso")
	for item in planta.items:
		var node := Node3D.new()
		_furniture.add_child(node)
		Moveis.build(item.id, node)
		nodes.append(node)
	place()

## Reposiciona os móveis e o salão em volta da mesa (depois de mover ou girar).
func place() -> void:
	for i in planta.items.size():
		put(i, planta.items[i].cell)
	var table: Dictionary = planta.items[planta.table_index()]
	var at := planta.center(table)
	var table_pose := Transform3D(Basis(Vector3.UP, table.rot * PI * 0.5), Vector3(at.x, 0, at.y))
	room.transform = Transform3D(Basis.IDENTITY, Vector3(0, Worlds.FLOOR_Y, 0)) * table_pose.affine_inverse()

## Desenho do móvel i com a célula de canto em cell (a mesa não tem desenho: é a do jogo).
func put(i: int, cell: Vector2i) -> void:
	var item: Dictionary = planta.items[i]
	var r := Rect2i(cell, Salao.footprint(item.id, item.rot))
	var c := (Vector2(r.position) + Vector2(r.size) * 0.5) * Salao.CELL
	nodes[i].transform = Transform3D(Basis(Vector3.UP, item.rot * PI * 0.5), Vector3(c.x, 0, c.y))

# ---------- Lugares (o lobby lê daqui; mudam quando a reforma mexe nos móveis) ----------

func _first(id: String) -> int:
	for i in planta.items.size():
		if planta.items[i].id == id:
			return i
	return -1

# ---------- Andar (o lobby pergunta aqui onde o Zé pode pisar) ----------

## Célula da planta embaixo de um ponto do mundo.
func cell_at(world: Vector3) -> Vector2i:
	var local := room.global_transform.affine_inverse() * world
	return Vector2i(floori(local.x / Salao.CELL), floori(local.z / Salao.CELL))

## Dá pra ficar em pé aqui? Os quatro cantos do corpo têm que cair em chão livre.
func free_at(feet: Vector3) -> bool:
	for corner in [Vector3(-BODY, 0, -BODY), Vector3(BODY, 0, -BODY), Vector3(-BODY, 0, BODY), Vector3(BODY, 0, BODY)]:
		if not planta.walkable(cell_at(feet + corner)):
			return false
	return true

## Onde o Zé começa (pé no chão): encostado na frente do balcão, ou no chão livre mais perto dali.
func start_spot() -> Vector3:
	var want := nodes[_first("balcao_cimento")].global_transform * Vector3(0, 0, 0.75)
	if free_at(want):
		return want
	var best := want
	var best_d := INF
	for y in planta.size():
		for x in planta.size():
			var p := room.global_transform * Vector3((x + 0.5) * Salao.CELL, 0, (y + 0.5) * Salao.CELL)
			if free_at(p) and p.distance_to(want) < best_d:
				best_d = p.distance_to(want)
				best = p
	return best

## Onde a garrafa dele fica: na beirada da frente do balcão, à direita (entra na vista de cara).
func bottle_spot() -> Vector3:
	return nodes[_first("balcao_cimento")].global_transform * Vector3(0.5, 1.06, 0.17)

func has_radiola() -> bool:
	return _first("radiola") >= 0

## Ponto de mirar na radiola (só vale com has_radiola()).
func radiola_spot() -> Vector3:
	return nodes[_first("radiola")].global_transform * Vector3(0, 0.9, 0)

## De onde a música sai: da radiola, ou do radinho no balcão enquanto o Zé não compra uma.
func music_spot() -> Vector3:
	return radiola_spot() if has_radiola() else bottle_spot()

func _quad(size: Vector2, at: Transform3D) -> MeshInstance3D:
	var mesh := QuadMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.transform = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shell.add_child(node)
	return node
