extends RefCounted
## Estilo da partida: SINUCA DE BOTECO (o padrão do jogo) ou BILHAR (Bola 8 numerada).
##
## Por dentro, os dois usam a MESMA numeração: 0 = branca, 1-7 = um grupo, 8 = a preta,
## 9-15 = o outro grupo. Por isso física, bot, trapaça e regras não precisam saber das cores.
## Este arquivo é o único lugar que diz como cada número aparece na tela e como se chama.
##
## Sinuca de boteco: 7 vermelhas, 7 amarelas e a preta, todas lisas e sem número, como na
## mesa de ficha do bar. Bilhar: lisas 1-7 e listradas 9-15, cada uma com sua cor e número.

enum { BOTECO, BILHAR }

const NOMES := ["SINUCA DE BOTECO", "BILHAR"]

## Estilo em uso agora (a mesa, o placar e os menus leem daqui). O main.gd é quem troca.
static var atual := BOTECO

## Cores do boteco (iguais às da foto da mesa de bar: vermelho-rosado, amarelo-gema e a preta).
const VERMELHA := Color("e0435f")
const AMARELA := Color("ffb627")
const PRETA := Color("161616")
const BRANCA := Color("fffbea")

## Bilhar: índice = número da bola (lisas 1-8; as listradas 9-15 repetem as cores de 1-7).
const BILHAR_CORES := [Color("fffbea"), Color("ffc300"), Color("1b5fe6"), Color("ef233c"), Color("8e2de2"),
	Color("ff7b00"), Color("13a34a"), Color("9b2226"), Color("161616")]

## estilo = -1 em todas as funções: usa o estilo em uso (atual).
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

## Número pintado na bola (só no bilhar; na sinuca de boteco as bolas são lisas).
static func numerada(num: int, estilo := -1) -> bool:
	return _qual(estilo) == BILHAR and num > 0

## Nome do grupo (1 ou 2) para o placar e os avisos.
static func grupo(g: int, estilo := -1) -> String:
	if g == 0:
		return "mesa aberta"
	if _qual(estilo) == BOTECO:
		return "vermelhas" if g == 1 else "amarelas"
	return "lisas" if g == 1 else "listradas"

## Nome da bola decisiva.
static func nome_da_oito(estilo := -1) -> String:
	return "a preta" if _qual(estilo) == BOTECO else "a 8"
