extends Node3D
## Troca o cenário do roguelite. Cada mundo é uma cena (raiz com mundo.gd, em cenas/mundos/), ligada
## ao mundo pelo campo "cena" do MundoDados; sem cena = o bar (cenas/bar.tscn), que já está na main.
## Aqui não se monta nada: só liga/desliga cenas, passa o céu para o WorldEnvironment do bar
## e repassa o vento para as birutas. A regra de cada mundo (vento, ladeira, gravidade) mora no run.gd.

const FLOOR_Y := -0.81 ## Altura do chão (pé da mesa): o y = 0 das cenas de mundo.
## Cores da mesa no bar (os mundos trazem as deles, no inspetor da cena).
const BUTECO_TABLE := [Color("128a6c"), Color("0f7b60"), Color("6e3b1c")] ## Pano verde-azulado de mesa de bar e friso marrom.

var bar: Node3D ## O buteco (cenas/bar.tscn): some quando um cenário de fora está ligado.
var current: Node3D ## Cenário ligado (null = o bar).
var _ambient: WorldEnvironment
var _bar_sky: Environment
var _lamp: SpotLight3D
var _scenes := {} ## caminho da cena -> mundo.gd já instanciado (cada um é montado uma vez só)

func _ready() -> void:
	_ambient = bar.get_node("%Ambiente")
	_bar_sky = _ambient.environment
	_lamp = bar.get_node("%LuzDaMesa")

## Liga um cenário (null = o bar). second = 2º andar do mundo (praia à noite, fogos, trono).
func show_world(scene: PackedScene, second := false) -> void:
	var outdoor := scene != null
	bar.set_outdoor(outdoor) # do bar só fica a iluminação da mesa
	for other in _scenes:
		_scenes[other].visible = false
	current = _world(scene) if outdoor else null
	if not outdoor:
		_ambient.environment = _bar_sky
		bar.set_mood(bar.current_mood()) # a luz do bar volta ao normal
		return
	current.visible = true
	current.set_andar(second)
	_ambient.environment = current.ceu(second)
	var lamp: Array = current.lampada(second)
	_lamp.light_color = lamp[0]
	_lamp.light_energy = lamp[1]

## Cores da mesa (pano, tabela, madeira) do cenário ligado.
func table_colors() -> Array:
	return current.cores_da_mesa() if current else BUTECO_TABLE

## Onde o adversário fica em pé: o marcador %LugarDoAdversario do cenário ligado (ou do bar).
func rival_spot() -> Vector3:
	var scene: Node = current if current else bar
	var marker := scene.get_node_or_null("%LugarDoAdversario") as Node3D
	return marker.global_position if marker else Vector3(0.9, FLOOR_Y, -1.3)

## Vento atual: as birutas (grupo "birutas") apontam para onde ele sopra.
func set_wind(wind: Vector2) -> void:
	get_tree().call_group("birutas", "apontar", wind)

func _world(scene: PackedScene) -> Node3D:
	var key := scene.resource_path
	if not _scenes.has(key):
		var world: Node3D = scene.instantiate()
		world.position.y = FLOOR_Y
		add_child(world)
		_scenes[key] = world
	return _scenes[key]
