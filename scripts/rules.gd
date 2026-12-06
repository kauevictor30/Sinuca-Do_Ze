extends RefCounted
## Regras da Bola 8 para os jogadores 0 e 1, em dois sabores:
## - SINUCA DE BOTECO (boteco = true, o padrão): a preta tem que ser CANTADA (cai na caçapa
##   escolhida, senão perde), a falta dá bola na mão só ATRÁS DA LINHA (cabeceira) e a preta
##   que cai na saída volta para o ponto em vez de decidir o jogo.
## - BILHAR (boteco = false): a versão casual de antes, bola na mão em qualquer lugar.
## Guarda só fatos (vez, grupos, falta); quem mostra na tela monta o texto do seu ponto de vista.

var turn := 0
var group := [0, 0] # 0 = indefinido, 1 = grupo de 1-7 (lisas/vermelhas), 2 = 9-15 (listradas/amarelas)
var winner := -1
var ball_in_hand := false
var foul := false
var boteco := true
## Caçapa cantada para a preta (índice de physics.pockets(); -1 = ninguém cantou).
## Quem joga define antes de tacar (main.gd: a caçapa para onde a mira manda a preta).
var called := -1
var shots := 0 ## Tacadas da partida (0 = a próxima é a saída).
## Saída do boteco derrubou a preta: quem desenha a mesa devolve ela ao ponto (respot_ball).
var respot_eight := false
## Por que a preta perdeu o jogo para quem tacou: "" (ganhou ou ninguém derrubou a preta),
## "early" (antes de limpar o grupo), "foul" (com falta) ou "pocket" (caçapa diferente da cantada).
var why := ""

func _init(is_boteco := true) -> void:
	boteco = is_boteco

## Bola na mão só atrás da linha da cabeceira? (no boteco, sim)
func kitchen() -> bool:
	return boteco and ball_in_hand

## Quem joga precisa cantar a caçapa da preta nesta tacada?
func must_call(targets: Array) -> bool:
	return boteco and targets == [8]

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

## targets deve ser calculado ANTES da tacada. eight_pocket = caçapa onde a preta caiu (-1 = não caiu).
func resolve(targets: Array, first_hit: int, potted: Array, eight_pocket := -1) -> void:
	foul = potted.has(0) or first_hit == -1 or not targets.has(first_hit)
	var breaking := shots == 0
	shots += 1
	respot_eight = false
	var cantada := called
	called = -1
	if potted.has(8):
		if boteco and breaking:
			# Preta na saída: no bar ela volta para o ponto e o jogo segue (ninguém ganha na sorte).
			respot_eight = true
			potted = potted.filter(func(n): return n != 8)
		else:
			why = ""
			if targets != [8]:
				why = "early"
			elif foul:
				why = "foul"
			elif boteco and eight_pocket != cantada:
				why = "pocket"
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

## Bola encaçapada "na mão" (trapaça que passou batido): conta como do jogador.
## Com a mesa aberta, ela define o grupo dele, como numa tacada boa.
func cheat_pot(num: int, player: int) -> void:
	if group[player] == 0 and group_of(num) != 0:
		group[player] = group_of(num)
		group[1 - player] = 3 - group[player]

## Para mandar pela rede.
func to_array() -> Array:
	return [turn, group[0], group[1], winner, ball_in_hand, foul, boteco, called, shots]

func from_array(a: Array) -> void:
	turn = int(a[0])
	group = [int(a[1]), int(a[2])]
	winner = int(a[3])
	ball_in_hand = bool(a[4])
	foul = bool(a[5])
	if a.size() >= 9:
		boteco = bool(a[6])
		called = int(a[7])
		shots = int(a[8])
