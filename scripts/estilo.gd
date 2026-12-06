extends RefCounted
## Jogo da partida: SINUCA DO BAR (o padrão) ou BILHAR (Bola 8 numerada).
##
## Os dois usam a MESMA numeração por dentro: 0 = branca, 1-7 = um grupo, 8 = a 8, 9-15 = o outro.
## Por isso física, bot e trapaça não precisam saber qual jogo está valendo. Este arquivo é o
## único lugar que diz como cada número aparece na tela e como se chama; quem diz as regras é
## rules.gd (bilhar) ou rules_bar.gd (sinuca do bar).
##
## Sinuca do Bar: branca no centro e 4 bolas lisas para cada um (vermelhas e amarelas), como na
## mesa de ficha do boteco. Bilhar: lisas 1-7 e listradas 9-15, cada uma com sua cor e número.

enum { BOTECO, BILHAR }

const NOMES := ["SINUCA DO BAR", "BILHAR"]

## Jogo em uso agora (a mesa, o placar e os menus leem daqui). O main.gd é quem troca.
static var atual := BOTECO

## Cores do boteco (as da foto da mesa de bar: vermelho-rosado e amarelo-gema).
const VERMELHA := Color("e0435f")
const AMARELA := Color("ffb627")
const PRETA := Color("161616")
const BRANCA := Color("fffbea")

## Bilhar: índice = número da bola (lisas 1-8; as listradas 9-15 repetem as cores de 1-7).
const BILHAR_CORES := [Color("fffbea"), Color("ffc300"), Color("1b5fe6"), Color("ef233c"), Color("8e2de2"),
	Color("ff7b00"), Color("13a34a"), Color("9b2226"), Color("161616")]

## estilo = -1 em todas as funções: usa o jogo em uso (atual).
static func _qual(estilo: int) -> int:
	return atual if estilo < 0 else estilo

static func cor(num: int, estilo := -1) -> Color:
	if _qual(estilo) == BOTECO:
		if num == 0:
			return BRANCA
		if num == 8:
			return PRETA
		return VERMELHA if num < 8 else AMARELA
	return BILHAR_CORES[num - 8 if num > 8 else clampi(num, 0, 8)]

## Listrada = faixa branca em volta da cor (só no bilhar).
static func listrada(num: int, estilo := -1) -> bool:
	return _qual(estilo) == BILHAR and num > 8

## Número pintado na bola (só no bilhar; na sinuca do bar as bolas são lisas).
static func numerada(num: int, estilo := -1) -> bool:
	return _qual(estilo) == BILHAR and num > 0
