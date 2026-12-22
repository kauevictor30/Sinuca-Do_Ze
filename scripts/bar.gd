@tool
extends Node3D
## O bar do Zé em volta da mesa. Desde a 2.0 o salão é montado pelo jogador (salao_3d.gd, a partir
## da planta salva na reforma). Da cena res://cenas/bar.tscn o jogo usa só a iluminação, a luminária
## da mesa (%Teto) e o marcador %LugarDoAdversario; o resto é o bar antigo, que fica na cena para o
## editor mas some ao rodar (LEGACY). Tudo dentro de %Teto vai para a camada visual 2
## (CEILING_LAYER) para não tapar as câmeras de cima; o teto do salão também.

const Salao3D := preload("res://scripts/salao_3d.gd")
const CEILING_LAYER := 2
## O que sobra da cena ao rodar: o resto é o bar antigo.
const KEEP := ["Iluminacao", "Teto", "LugarDoAdversario"]

var music_on := true ## A radiola só gira e pulsa com o som ligado.
## Fora do bar (mundos do roguelite): quem cuida da luz e do céu é o worlds.gd.
var outdoor := false
var salao: Salao3D ## O salão montado (só ao rodar; no editor aparece o bar antigo).
var _time := 0.0
var _mood := 0

@onready var _env: Environment = (%Ambiente as WorldEnvironment).environment
@onready var _lamp: SpotLight3D = %LuzDaMesa

func _ready() -> void:
	_set_layer(%Teto, CEILING_LAYER)
	if Engine.is_editor_hint():
		return
	for child in get_children():
		if not KEEP.has(str(child.name)):
			child.visible = false
	# Do teto antigo só fica a luminária: as bandeirinhas e o ventilador eram do salão de 8 metros.
	for child in %Teto.get_children():
		if child.name.begins_with("Bandeirinha") or child == %Ventilador:
			child.visible = false
	salao = Salao3D.new()
	salao.ceiling_layer = CEILING_LAYER
	# O salão veste os materiais da sala antiga: mudar a textura no editor muda o salão também.
	salao.materials = {
		"chao": $Sala/Caixa.material_override, # caquinho
		"azulejo": $Sala/Caixa2.material_override,
		"parede": $Sala/Caixa3.material_override,
		"friso": $Sala/Caixa10.material_override, # o roda-meio de madeira
		"teto": $Sala/Caixa14.material_override,
	}
	add_child(salao)

func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return # no editor nada gira: senão a cena ficaria sempre "modificada"
	_time += delta
	# Disco girando a 33 rpm de cartoon e alto-falantes batendo a 120 bpm (radiola comprada na reforma).
	var beat := 1.0 + 0.12 * pow(1.0 - fmod(_time * 2.0, 1.0), 3.0) if music_on else 1.0
	for vinyl in get_tree().get_nodes_in_group("vinil"):
		if music_on:
			vinyl.rotate_y(delta * 3.5)
	for woofer in get_tree().get_nodes_in_group("falantes"):
		woofer.scale = Vector3(beat, beat, beat)

## Liga e desliga o bar (o roguelite leva a mesa para a praia, o arraial e a lua).
## Só a iluminação da mesa fica nos mundos de fora.
func set_outdoor(on: bool) -> void:
	outdoor = on
	%Teto.visible = not on
	salao.visible = not on

## 0 = clássico, 1 = roguelite, 2 = chefe.
func set_mood(mood: int) -> void:
	_mood = mood
	if outdoor:
		return
	var lamp: Color = [Color("ffd9a0"), Color("e9b8ff"), Color("ff4040")][mood]
	var fog: Color = [Color("5a3d2b"), Color("3c2a5d"), Color("5a0d1a")][mood]
	var ambient: Color = [Color("ffe2c2"), Color("d9c8ff"), Color("ff9a9a")][mood]
	var tw := create_tween().set_parallel()
	tw.tween_property(_lamp, "light_color", lamp, 0.8)
	tw.tween_property(_env, "fog_light_color", fog, 0.8)
	tw.tween_property(_env, "ambient_light_color", ambient, 0.8)

func current_mood() -> int:
	return _mood

func _set_layer(node: Node, layer: int) -> void:
	if node is VisualInstance3D:
		node.layers = 1 << (layer - 1)
	for child in node.get_children():
		_set_layer(child, layer)
