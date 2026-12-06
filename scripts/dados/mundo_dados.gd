class_name MundoDados
extends Resource
## Um mundo do Rei da Mesa: nome, cara no menu, cenário e a regra de física.
## Crie um novo com "Novo Recurso > MundoDados" e use-o nos andares (AndarDados).

@export var id := "" ## Nome curto e único (sem espaço). Os perks de mundo usam este id.
@export var nome := "" ## Como aparece no jogo ("Barraca de Praia").
@export var resumo := "" ## Uma linha no mapa da corrida ("o vento muda a cada tacada.").
@export_multiline var regra := "" ## Texto da janela ao chegar no mundo.
@export var cor := Color.WHITE ## Cor do mundo no mapa, nas janelas e nos perks dele.
@export_enum("ball8", "ball", "crown", "duo", "cue", "chalk", "note", "gear", "beer", "heart", "star", "bar", "camera", "vinyl", "wrench", "sun", "palm", "fire", "moon", "coco", "level", "boot", "power", "cash", "key", "plus") var icone := "star"
@export var cena: PackedScene ## Cenário (cenas/mundos/*.tscn). Vazio = o bar do Zé.

@export_group("Física")
## Força do vento no andar normal (x) e no andar forte (y). 0 = sem vento. Muda de direção a cada tacada.
## Mantenha abaixo de ~0.25 (o atrito do pano): acima disso a bola pode não parar.
@export var vento := Vector2.ZERO
## Inclinação da mesa no andar normal (x) e no forte (y), para um canto sorteado. Mesmo limite do vento.
@export var ladeira := Vector2.ZERO
@export_range(0.2, 2.0, 0.05) var atrito := 1.0 ## Multiplica o atrito do pano (0.5 = bola desliza o dobro).
@export_range(0.3, 1.0, 0.01) var quique := 0.78 ## Quanto a tabela devolve da velocidade (0.78 = normal).
@export_range(0.1, 1.0, 0.05) var gravidade := 1.0 ## Multiplica a gravidade: a bola pulada voa mais alto e mais longe (Lua).
@export var dica := "" ## Lembrete no topo da tela ("Mesa torta"). Com vento, o jogo escreve a força sozinho.

@export_group("Armadilhas")
## Armadilhas da mesa deste mundo (copo, poça, caranguejo...). A quantidade de cada uma muda
## no 2º andar do mundo. O lugar é sorteado a cada andar.
@export var armadilhas: Array[ArmadilhaDados] = []
