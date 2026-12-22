extends "res://scripts/rules.gd"
## SINUCA DO BAR (o jogo padrão, o da mesa de ficha do boteco).
##
## - A branca começa no centro da mesa; cada jogador tem 4 bolas (jogador 0: vermelhas, 1: amarelas).
## - Objetivo: derrubar as 4 bolas do ADVERSÁRIO. Quem fica sem bola na mesa perde.
## - Toda tacada é na branca, e ela tem que encostar em pelo menos uma bola do adversário.
## - FALTA: a branca não encostou em nenhuma bola do adversário, ou encostou numa bola sua
##   (em qualquer momento da tacada). A vez passa e o adversário ganha um SOPRO: derruba uma
##   bola sua de graça, sem tacar, e depois joga a vez dele normalmente.
## - Branca na caçapa: quem tacou PERDE NA HORA.
## - Derrubou bola do adversário sem falta: continua jogando. Senão, a vez passa.
##
## Por dentro a numeração é a mesma do resto do jogo (grupo 1 = 1-4, grupo 2 = 9-12), então a
## física, o bot e a trapaça funcionam sem saber que o jogo é outro. As cores vêm de estilo.gd.

const MINE := [[1, 2, 3, 4], [9, 10, 11, 12]] ## Bolas de cada jogador.
const VAO := 0.035 ## Espaço entre as duas bolas da tabela curta: uns 2 dedos (3,5 cm), não encostadas.

func _init() -> void:
	group = [1, 2] # os grupos já nascem definidos: não existe "mesa aberta"

## Mesa montada como no bar: a branca no centro e as bolas ENCOSTADAS NAS TABELAS, cada cor
## na sua metade (jogador 0 à esquerda, jogador 1 à direita): 2 no meio da tabela curta, com
## 2 dedos de vão entre elas (VAO), e 1 em cada tabela comprida. Medidas da física (meia largura, meia altura, raio).
## Devolve a lista de [num, posição].
static func layout(half_w: float, half_h: float, r: float) -> Array:
	var list: Array = []
	for player in 2:
		var side := -1.0 if player == 0 else 1.0
		var end_x := side * (half_w - r) # encostada na tabela curta
		var long_x := side * half_w * 0.45 # no meio da sua metade, longe da caçapa do meio
		var mid := r + VAO * 0.5 # centro de cada bola até o meio da tabela
		var spots := [Vector2(end_x, -mid), Vector2(end_x, mid),
			Vector2(long_x, -(half_h - r)), Vector2(long_x, half_h - r)]
		for i in 4:
			list.append([MINE[player][i], spots[i]])
	return list

static func _alive(balls: Array, g: int) -> Array:
	var list: Array = []
	for b in balls:
		if b.alive and b.num != 0 and group_of(b.num) == g:
			list.append(b.num)
	return list

## Na Sinuca do Bar o alvo é sempre a bola do adversário.
func legal_targets(balls: Array, player: int) -> Array:
	return _alive(balls, group[1 - player])

func resolve_shot(_targets: Array, table) -> void:
	var mine: int = group[turn]
	var theirs: int = group[1 - turn]
	var hits: Array = table.cue_hits
	var scratch: bool = table.potted.has(0)
	foul = scratch or not hits.any(func(n): return group_of(n) == theirs) \
		or hits.any(func(n): return group_of(n) == mine)
	ball_in_hand = false
	if scratch: # branca na caçapa: perde direto
		why = "scratch"
		winner = 1 - turn
		return
	check_end(table.balls)
	if winner >= 0:
		return
	var scored: bool = table.potted.any(func(n): return group_of(n) == theirs)
	if foul:
		turn = 1 - turn
		sopro = true
	elif not scored:
		turn = 1 - turn

## Tempo esgotado é falta como outra qualquer: a vez passa com sopro.
func time_out() -> void:
	foul = true
	turn = 1 - turn
	sopro = true

## Quem fica sem bola perde. Se as duas acabarem juntas, ganha quem tem a vez (foi ele quem derrubou).
func check_end(balls: Array) -> void:
	if _alive(balls, group[1 - turn]).is_empty():
		why = "sopro" if sopro else ""
		winner = turn
	elif _alive(balls, group[turn]).is_empty():
		why = "own"
		winner = 1 - turn

## Placar: quantas bolas do adversário o jogador já derrubou.
func score(player: int, balls: Array) -> int:
	var n := 0
	for b in balls:
		if not b.alive and b.num != 0 and group_of(b.num) == group[1 - player]:
			n += 1
	return n

## No cartão de cada jogador aparecem as 4 bolas dele (apagadas as que já caíram).
func card_balls(player: int) -> Array:
	return MINE[player]

## O sopro derruba uma bola de quem fez a falta (o adversário de quem tem a vez).
func sopro_choices(balls: Array) -> Array:
	return legal_targets(balls, turn) if sopro else []

## A trapaça na Sinuca do Bar: derrubar na mão uma bola do adversário pode acabar o jogo.
func cheat_pot(_num: int, _player: int) -> void:
	pass
