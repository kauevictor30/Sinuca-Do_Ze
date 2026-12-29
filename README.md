# Sinuca do Zé

Sinuca 3D para Android feita em Godot 4.4.
**Atenção:** o código ainda não foi executado no Godot. Trate como primeira versão.

## Rodar
1. Abra o Godot 4.4+, clique em Importar e escolha `project.godot`.
2. Aperte F5.

## Gerar o APK
1. Editor > Gerenciar Modelos de Exportação > Baixar e instalar.
2. Instale o JDK 17 e o Android SDK (o Android Studio já traz o SDK).
3. Editor > Configurações do Editor > Exportar > Android: aponte o JDK e o SDK.
4. Projeto > Exportar > Adicionar > Android. Defina o nome do pacote.
5. Exportar Projeto (com "Exportar com Depuração" marcado) e instale o `.apk` no celular.

## Releases automáticos (APK + AppImage)
O workflow `.github/workflows/release.yml` gera o **APK** (Android) e o **AppImage** (Linux) e anexa os dois
ao release do GitHub, junto do executável Linux solto (usado pelo Flatpak) e um `SHA256SUMS.txt`.

- **Publicar uma versão:** `git tag v1.1 && git push origin v1.1`. O `versionCode` do Android sai da tag (`v1.2.3` → `10203`).
- **Só testar o build:** Actions > Release > Run workflow, com a tag vazia (os arquivos ficam nos artefatos da execução).
- **Assinatura do APK:** cadastre em Settings > Secrets and variables > Actions o mesmo keystore usado no editor:
  `ANDROID_KEYSTORE_BASE64` (`base64 -w0 minha.keystore`), `ANDROID_KEYSTORE_ALIAS` e `ANDROID_KEYSTORE_PASSWORD`.
  Sem eles o APK sai com uma chave descartável: instala, mas não atualiza por cima de uma versão anterior.
- Toda versão leva os discos do Bar do Zé (`musicas/boteco/`, originais). As mp3 da `radiola.tres` são de terceiros: não estão no repositório nem nos builds.
- AppImage na mão: `packaging/appimage/build-appimage.sh build/lojas/SinucaDoZe.x86_64 build/SinucaDoZe-x86_64.AppImage`
  (precisa do [appimagetool](https://github.com/AppImage/appimagetool/releases)).

## Radiola: discos do Bar do Zé
O jogo vem com 6 músicas originais, alternando pagode, forró e sertanejo. Elas são compostas e sintetizadas por
`musicas/compor.py` (precisa de numpy e ffmpeg): `python3 musicas/compor.py` refaz todas, `python3 musicas/compor.py Saideira` só uma.

## Radiola: músicas do jogador
Na radiola (no bar ou no dock da tela inicial), **Pôr disco** abre o seletor de arquivos do aparelho e
importa músicas **MP3, OGG (Vorbis) ou WAV**. Dá pra escolher várias de uma vez. **Discos** lista tudo:
tocar no nome toca a música e **Tirar** remove.
- O arquivo é copiado para `user://musicas/`, então continua tocando mesmo que o original seja apagado ou movido.
- Título e artista vêm das etiquetas do arquivo (ID3 no MP3); sem etiqueta, vale o nome do arquivo.
- A mesma música importada duas vezes não duplica (o arquivo é identificado pelo conteúdo).
- Spotify e YouTube Music não entram: nenhum dos dois deixa um jogo tocar o áudio deles.

## Como jogar
Arraste na mesa para mirar, use `<` e `>` para ajuste fino, escolha a força e toque em TACADA.

## Jogo
Escolha no topo da tela do Clássico (vale também para a sala do multijogador, onde quem cria escolhe):
- **Sinuca do Bar** (padrão): a da mesa de ficha do boteco. Branca no centro da mesa e 4 bolas lisas encostadas nas tabelas
  para cada jogador (você: vermelhas; ele: amarelas).
  - Objetivo: derrubar as 4 bolas do adversário. Quem fica sem bola perde.
  - Toda tacada é na branca, e ela tem que encostar em pelo menos uma bola do adversário.
  - **Falta** (a branca não encostou em bola dele, ou encostou numa sua): a vez passa e ele ganha um
    **sopro** — derruba uma bola sua de graça, sem tacar, e depois joga.
  - **Branca na caçapa:** quem tacou perde na hora.
  - Derrubou bola dele sem falta: continua jogando.
- **Bilhar**: a Bola 8 de bolas numeradas (lisas × listradas), bola na mão em qualquer lugar.

O Rei da Mesa é montado em cima da Bola 8 e roda sempre no bilhar.

`scripts/estilo.gd` diz cor e nome de cada bola em cada jogo; `rules.gd` (Bola 8) e `rules_bar.gd`
(Sinuca do Bar, filha de `rules.gd`) dizem as regras. Física, bot e trapaça usam a mesma numeração nos dois.

## Modos
- **Clássico:** Sinuca do Bar (ou bilhar) contra o Boneco (3 níveis).
- **Roguelite:** 8 andares em 4 mundos. Limpe a mesa antes de acabarem as tacadas, escolha 1 de 3 perks,
  enfrente chefes nos andares 4 e 8. O giz ganho compra melhorias permanentes na Oficina.
  - **Buteco do Zé** (1-2): a mesa de casa, sem surpresa.
  - **Barraca de Praia** (3-4): o vento empurra as bolas que rolam e muda a cada tacada (olhe a biruta e as setas no pano).
  - **Arraial Junino** (5-6): mesa torta, a bola desce a ladeira para um canto.
  - **A Lua** (7-8): gravidade baixa, a bola desliza longe e a tabela devolve mais.
  - Perks de mundo: Protetor Solar, Água de Coco, Nível de Pedreiro, Quentão, Bota de Astronauta e Caçapa Coringa.
- **Trapaça** (clássico e duelos do roguelite): o adversário fica em pé ao lado da mesa e, na sua vez,
  se distrai (celular, cerveja, TV). Toque em **Trapacear** e arraste uma bola (menos a branca e a 8):
  - numa caçapa, sem ele ver, ela conta como sua; em outro lugar, ela fica onde você soltou;
  - o olho no canto mostra para onde ele olha: **verde** = distraído, **amarelo** = virando (solte!), **vermelho** = olhando;
  - pego no flagra: a bola volta, você paga **2% do seu dinheiro** (só valendo) e fica **uma rodada sem jogar**.

## Arquitetura
| Arquivo | Responsabilidade |
|---|---|
| `physics.gd` | Simulação no plano, sem depender de tela: efeito na branca, colisão contínua, previsão da mira e snapshot para a rede |
| `rules.gd` | Regras da Bola 8 (bilhar) e a interface que o `main.gd` usa para qualquer jogo |
| `rules_bar.gd` | Regras da Sinuca do Bar (herda de `rules.gd`): montagem da mesa, falta, sopro, branca na caçapa |
| `estilo.gd` | Sinuca do Bar × bilhar: cor, listra e número de cada bola (a mesa, o placar e os ícones leem daqui) |
| `bot.gd` | IA por "bola fantasma" |
| `run.gd` | Regra da corrida: lê a campanha (`dados/`), monta cada andar, aplica perks e física do mundo, salva o progresso |
| `dados/*.tres` + `scripts/dados/` | Campanha, andares, mundos e perks como Resources (`Campanha`, `AndarDados`, `MundoDados`, `PerkDados`) |
| `trapaca.gd` | Regra da trapaça: pegar/arrastar bola, caçapa na mão, flagra, multa e castigo |
| `cenas/personagens/` + `personagens/personagem.gd` | Adversários (base + variantes herdadas): comportamento, poses e cinemática inversa; o "fiscal" da trapaça e quem joga na vez do bot |
| `personagens/corpo.gd` | Monta o corpo cartoon: esqueleto, malha com pele, rosto, chapéus, celular e copo |
| `view.gd` | Mesa, bolas, taco, mira, câmeras (1ª pessoa / aberta / de cima) e reação aos eventos |
| `toon.gd` | Fábrica de malhas cartoon: luz toon + contorno preto (personagens e peças) |
| `materiais.gd` + `malhas.gd` | Materiais com relevo e brilho da mesa e das bolas (madeira envernizada, feltro, couro, resina) e a caixa de quinas arredondadas |
| `texturas/` | Texturas do bar e da mesa, cada uma com mapa de relevo (`_n`) e de brilho (`_r`), geradas sem emenda |
| `worlds.gd` | Gerente de cenários: liga a cena do mundo, passa o céu e a luz para o bar, acha o lugar do adversário |
| `cenas/mundos/` + `mundos/mundo.gd` | Cenários do roguelite (praia, arraial, lua) montados com peças |
| `cenas/pecas/` + `mundos/*.gd` | Peças de cenário reaproveitáveis e comportamentos pequenos (gira, onda, chama, balança, biruta, varal, fogos, céu estrelado) |
| `bar.gd` | O buteco: ambiente, móveis, placas, luzes e clima (clássico / roguelite / chefe) |
| `sfx.gd` | Trechos das gravações de `fx/` (tacada, choque, caçapa, triângulo, giz) + sons sintetizados |
| `fx.gd` | Efeitos especiais do roguelite: brilhos, ondas de choque, textos de impacto, confete |
| `main.gd` | Estados, modos (clássico, roguelite, rede), menus, pausa e entrada |
| `hud.gd` | Interface: status, controles da partida e as duas camadas de menu (tela cheia `page()` e janela `popup()`/`dialog()`) |
| `placar.gd` | Placar no topo da partida: duelo (cartão de cada jogador, bolas do grupo, placar, de quem é a vez) ou desafio (mundo, vidas, tacadas, bolas) + perks |
| `discoteca.gd` | Músicas da radiola: importa (valida o formato pelos bytes, lê título/artista), salva a lista e entrega a faixa pra tocar. Sem tela e sem player |
| `menus.gd` | Telas: tela inicial (modos + dock), Clássico, Rei da Mesa, Multijogador, Oficina, Loja de tacos, Opções, Radiola e perks. Só layout: recebe dados e ações do `main.gd` |
| `ui_kit.gd` | Kit visual: cores, fonte de letreiro, botões, cartões, fichas e ícones desenhados em código |
| `widgets.gd` | Controles de toque: barra de força (puxar e soltar), bola de efeito, roda de ajuste fino |
| `net.gd` | Multijogador sem servidor: salas na mesma Wi-Fi (broadcast) e código de sala pela internet (UPnP) |
| `economy.gd` | Carteira: dinheiro, apostas, cerveja, bebedeira e tacos comprados |
| `skins.gd` | Catálogo da loja de tacos (nome, raridade, preço); os modelos ficam em `view.gd` |
| `pad.gd` | Controle (DualShock e outros): ações no InputMap e detecção de qual aparelho está em uso |

Em **1ª pessoa**, arraste para os lados para girar a mira; o botão "Câm" alterna as câmeras.

## Física das bolas
A `physics.gd` simula a bola como uma esfera maciça de verdade: além de posição e velocidade no pano,
cada bola tem **altura** (ela pode pular) e **rotação 3D** (o vetor ω). Nenhum efeito é uma regra
inventada: todos saem da rotação e do atrito, como numa mesa real.

**Na bolinha de efeito** (toque nela para abrir) você escolhe onde a sola bate e a **inclinação do taco**
(arraste o taco desenhado de lado; no controle, analógico direito):

| Onde bate / como | O que acontece | Por quê |
|---|---|---|
| Centro, de perto | A branca **para** no lugar do choque | Chega escorregando sem girar e entrega toda a velocidade |
| Em cima | A branca **segue** a bola e vai junto (pode empurrá-la de novo) | Gira para a frente; depois do choque o atrito com o pano a puxa para a frente |
| Embaixo | A branca **volta** | Gira para trás; o atrito inverte o movimento |
| Bem embaixo (faixa **PULO**) | A sola **cava** a bola e ela **pula** | Passou do limite do giz: o empurrão vira para cima |
| Lados | Muda o ângulo na **tabela** e "joga" um pouco a bola acertada | Gira em pé; o atrito com a tabela/bola puxa para o lado |
| Taco **inclinado** (~30–50°) | A branca **pula** por cima de uma bola no caminho | Prensada contra a ardósia, ela quica |
| Taco **em pé** + lado | **Massé**: a branca faz **curva** para contornar uma bola | O eixo de rotação deitado faz o atrito do pano curvar o caminho |

A **linha da mira** é a própria física rodando numa cópia da branca: ela mostra a curva do massé, o arco
do pulo (a linha sobe), o rumo real da bola acertada (com o "throw") e o caminho da branca depois do choque.
O bot usa a mesma previsão para compensar o throw nos cortes.

Valores (constantes no topo de `physics.gd`): atrito do pano escorregando 0,2; tabela 0,14; giz 0,6
(limite de ~0,5 raio fora do centro sem escorregar); bola-bola ~0,01–0,12 (cai com a velocidade);
quique bola-bola 0,95, ardósia 0,5; bico da tabela 0,4 raio acima do centro. Cada mundo do roguelite pode
mudar a **gravidade** (`MundoDados.gravidade`): na Lua a bola pulada voa mais alto e mais longe.
Na rede, o snapshot leva altura e rotação de cada bola (9 números por bola).

## Guia do level designer
Tudo que é cenário, andar, mundo, perk e personagem se edita no editor do Godot, sem programar.

**Mexer num cenário** — abra `cenas/mundos/praia.tscn` (ou `arraial`, `lua`).
- O chão fica em `y = 0` e aparece uma **mesa fantasma** só no editor, para você ter noção do espaço.
- Arraste peças de `cenas/pecas/` para dentro de `Pecas`. Duplique com Ctrl+D e mova, gire e escale à vontade.
- Peças com `adereco.gd` (guarda-sol, barraca, quiosque, bandeira, trono...) mudam **cor** e **texto** pelo inspetor.
- `Andar1` / `Andar2`: o que só aparece no 1º ou no 2º andar do mundo (ex.: as tochas da praia à noite).
  Marque `previa_segundo_andar` na raiz para ver como fica.
- `Ceu` (WorldEnvironment) é o céu do 1º andar. O do 2º andar fica em `ceu_segundo_andar`, na raiz.
  As cores da mesa e da luminária também ficam na raiz.
- `LugarDoAdversario` (marcador): onde o adversário fica em pé. Ele sempre vira de frente para a mesa.
  O bar tem o mesmo marcador em `cenas/bar.tscn`.
- Varal de bandeirinhas: mude `ponta_a` e `ponta_b` no inspetor e o varal se refaz na hora.
- **Sombra no pé das coisas** (o celular não tem oclusão de ambiente, então a gente pinta):
  - `cenas/pecas/sombra_de_contato.tscn`: ponha no chão, no meio do objeto, com escala X/Z = tamanho da base
    em metros. Em *Instance Shader Parameters*: `forca` (escuridão), `espalha` (até onde vai, em metros) e
    `redonda` (0 = base quadrada, 1 = redonda). A mesa de sinuca já tem a dela (`view.gd`).
  - `cenas/pecas/sombra_de_quina.tscn`: faixa onde a parede (ou o balcão) encontra o chão. Ponha na quina,
    com o Z apontando para dentro da sala (gire só em Y), e estique em X do comprimento da parede.

**Peça nova** — crie uma cena 3D em `cenas/pecas/` com o pé em `y = 0`.
- Para mudar a cor pelo inspetor: coloque o script `scripts/mundos/adereco.gd` na raiz.
  Ponha as malhas que vão ser pintadas no grupo `cor`, com material marcado como "Local To Scene".
- Para ter texto: um `Label3D` chamado `Placa`.
- Para dar vida: cole um dos scripts de `scripts/mundos/` (`gira.gd`, `onda.gd`, `chama.gd`, `balanca.gd`) no nó que deve se mexer.

**Andares e ordem da corrida** — abra `dados/campanha.tres`.
- Na lista `andares`, reordene, duplique ou apague. Cada andar (`dados/andares/*.tres`) define:
  - mundo e tipo (desafio ou duelo);
  - quantidade de bolas e tacadas extras;
  - adversário, nível do bot e personagem;
  - se é chefe (caçapas menores, pano mais pesado);
  - `segundo_andar`, que liga a regra forte e o `Andar2` do cenário.
- O mapa da corrida se desenha sozinho a partir dessa lista.

**Mundo novo**
1. Duplique uma cena de `cenas/mundos/`.
2. Crie um recurso **Novo Recurso > MundoDados** em `dados/mundos/`: nome, cor, ícone, a cena e a física
   (vento, ladeira, atrito, quique).
3. Aponte andares para ele.

Vento e ladeira acima de ~0.25 podem fazer a bola não parar.

**Perks** — `dados/perks/*.tres`: nome, texto, máximo, ícone e o mundo (opcional: só aparece até o mundo passar).
O efeito é programado pelo `id`, então um id novo precisa de código (`run.gd` / `physics.gd`).

**Personagens** — `cenas/personagens/personagem.tscn` é a base. O corpo é montado por código
(`scripts/personagens/corpo.gd`): esqueleto com 17 ossos e uma malha com pele, então cotovelo,
joelho e coluna dobram redondo. Para um personagem novo, use **Nova Cena Herdada** a partir da base
e ajuste no inspetor (o corpo se refaz na hora, no editor):
- visual: pele, camisa, calça, sapato, cabelo e `penteado` (careca, curto, topete), chapéu e cor,
  bigode, óculos, `barriga` (1 = normal) e `altura`;
- atenção: quanto tempo olha, quanto se distrai, jeito de se distrair (celular, cerveja, TV) e o
  `aviso` (tempo virando a cabeça; menor = mais esperto);
- jogando: `passo` (velocidade andando em volta da mesa) e `debrucar` (quanto ele se inclina para tacar).

As poses ficam no `personagem.gd`: cada estado diz o ângulo dos ossos, e os braços que seguram
alguma coisa (taco, celular, copo, cintura) usam cinemática inversa. As mãos e os cotovelos
nunca entram no corpo: eles são empurrados para fora pelo mesmo perfil de tronco usado na malha.

Na vez do bot é o personagem quem joga: anda pela beira da mesa até atrás da branca, se debruça,
segura o taco com as duas mãos (ponte na mesa, cotovelo para cima), ensaia a tacada e taca;
depois volta para o `LugarDoAdversario`. Ele comemora quando encaçapa (ou quando você erra) e põe
a mão na testa quando faz falta.

Depois escolha o personagem no campo `personagem` do andar. O adversário do clássico é o `boneco.tscn`.
