class_name PitacosDados
extends Resource
## Os pitacos do boteco: o que o adversário (nos duelos) e um freguês (nos desafios) falam depois de
## cada tacada. Cada lista é sorteada; a mesma frase nunca sai duas vezes seguidas.
## Edite à vontade em dados/pitacos.tres: uma frase por linha, curtinha (cabe num balão).

## Chance de alguém comentar uma tacada comum (acertou/errou). Momentos especiais
## (branca na caçapa, combo, última tacada) sempre ganham comentário.
@export_range(0.0, 1.0, 0.05) var chance := 0.55

@export_group("Adversário vendo você jogar")
@export var voce_acertou: PackedStringArray = []
@export var voce_combo: PackedStringArray = []
@export var voce_errou: PackedStringArray = []
@export var voce_bebeu: PackedStringArray = [] ## Você encaçapou a branca.
@export var voce_falta: PackedStringArray = [] ## Outras faltas (não bateu na sua bola primeiro).

@export_group("Adversário falando da própria tacada")
@export var ele_acertou: PackedStringArray = []
@export var ele_errou: PackedStringArray = [] ## As desculpas.
@export var ele_falta: PackedStringArray = []

@export_group("Freguês, do balcão, torcendo pelo Zé (desafios do roguelite)")
@export var fregues_acertou: PackedStringArray = []
@export var fregues_combo: PackedStringArray = []
@export var fregues_errou: PackedStringArray = []
@export var fregues_bebeu: PackedStringArray = []
@export var fregues_ultima: PackedStringArray = [] ## Falta uma tacada só.

## Situações que sempre ganham comentário (não passam pela chance).
const SEMPRE := ["voce_combo", "voce_bebeu", "fregues_combo", "fregues_bebeu", "fregues_ultima"]

var _last := ""

## Sorteia uma frase da situação ("voce_errou", "fregues_ultima"...). "" = desta vez ninguém fala.
func pick(situation: String) -> String:
	var lines = get(situation) # null se a situação não existir
	if not lines is PackedStringArray or lines.is_empty():
		return ""
	if not SEMPRE.has(situation) and randf() > chance:
		return ""
	var options := Array(lines).filter(func(l): return l != _last)
	if options.is_empty():
		options = Array(lines)
	_last = options.pick_random()
	return _last
