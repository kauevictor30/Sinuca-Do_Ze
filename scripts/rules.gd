extends RefCounted
## Regras da Bola 8 (versão casual, o modo BILHAR) para os jogadores 0 e 1.
## Guarda só fatos (vez, grupos, falta); quem mostra na tela monta o texto do seu ponto de vista.
##
## É também a base das outras regras (padrão Strategy): o main.gd só conversa com esta interface
## (legal_targets, resolve_shot, score, sopro...), e cada jogo sobrescreve o que muda.
## A Sinuca do Bar (rules_bar.gd) herda daqui.

var turn := 0
var group := [0, 0] # 0 = indefinido, 1 = bolas 1-7, 2 = bolas 9-15
var winner := -1
var ball_in_hand := false
var foul := false
## Por que o jogo acabou contra quem tacou ("" = ganhou na boa). Bola 8: "early" (a 8 antes da
## hora) ou "foul" (a 8 com falta). Sinuca do Bar: "scratch", "own" e "sopro" (ver rules_bar.gd).
var why := ""
## Quem tem a vez ganhou um sopro (derrubar uma bola de graça). Só a Sinuca do Bar usa.
var sopro := false

## Resolve a tacada lendo o que a física registrou. targets deve ser calculado ANTES da tacada.
func resolve_shot(targets: Array, table) -> void:
	resolve(targets, table.first_hit, table.potted)

## Bolas que contam no placar para o jogador (as do grupo dele que já caíram).
func score(player: int, balls: Array) -> int:
	if group[player] == 0:
		return 0
	var n := 0
	for b in balls:
		if not b.alive and b.num != 0 and b.num != 8 and group_of(b.num) == group[player]:
			n += 1
	return n

## Bolas que o placar mostra no cartão do jogador ([] = as do grupo, padrão da Bola 8).
func card_balls(_player: int) -> Array:
	return []

## Bolas que quem tem a vez pode soprar (nenhuma na Bola 8).
func sopro_choices(_balls: Array) -> Array:
	return []

## Depois de uma bola sair da mesa fora de uma tacada (sopro, trapaça): o jogo acabou?
func check_end(_balls: Array) -> void:
	pass

static func group_of(num: int) -> int:
	if num >= 1 and num <= 7:
		return 1
	if num >= 9:
		return 2
	return 0

## Bolas que o jogador pode acertar primeiro.
func legal_targets(balls: Array, player: int) -> Array:
	var own: Array = []
	var any: Array = []
	for b in balls:
		if not b.alive or b.num == 0 or b.num == 8:
			continue
		any.append(b.num)
		if group_of(b.num) == group[player]:
			own.append(b.num)
	if group[player] == 0:
		return any if not any.is_empty() else [8]
	return own if not own.is_empty() else [8]

## targets deve ser calculado ANTES da tacada.
func resolve(targets: Array, first_hit: int, potted: Array) -> void:
	foul = potted.has(0) or first_hit == -1 or not targets.has(first_hit)
	if potted.has(8):
		why = "early" if targets != [8] else ("foul" if foul else "")
		winner = turn if why == "" else 1 - turn
		return
	if group[turn] == 0 and not foul:
		for n in potted:
			if group_of(n) != 0:
				group[turn] = group_of(n)
				group[1 - turn] = 3 - group[turn]
				break
	var scored := false
	for n in potted:
		if group[turn] != 0 and group_of(n) == group[turn]:
			scored = true
	ball_in_hand = foul
	if foul or not scored:
		turn = 1 - turn

## O relógio da tacada acabou: falta de quem tinha a vez (na Bola 8, bola na mão para o outro).
func time_out() -> void:
	foul = true
	ball_in_hand = true
	turn = 1 - turn

## Bola encaçapada "na mão" (trapaça que passou batido): conta como do jogador.
## Com a mesa aberta, ela define o grupo dele, como numa tacada boa.
func cheat_pot(num: int, player: int) -> void:
	if group[player] == 0 and group_of(num) != 0:
		group[player] = group_of(num)
		group[1 - player] = 3 - group[player]

## Para mandar pela rede.
func to_array() -> Array:
	return [turn, group[0], group[1], winner, ball_in_hand, foul, why, sopro]

func from_array(a: Array) -> void:
	turn = int(a[0])
	group = [int(a[1]), int(a[2])]
	winner = int(a[3])
	ball_in_hand = bool(a[4])
	foul = bool(a[5])
	if a.size() >= 8:
		why = str(a[6])
		sopro = bool(a[7])
