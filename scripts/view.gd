@tool
extends Node3D
## Apresentação 3D: buteco, mesa, bolas, taco, mira e câmeras, tudo gerado por código.
## Também traduz os eventos da física em som (sempre) e efeitos especiais (no roguelite).

const Table := preload("res://scripts/physics.gd")
const Toon := preload("res://scripts/toon.gd")
const Bar := preload("res://scripts/bar.gd")
const Fx := preload("res://scripts/fx.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Worlds := preload("res://scripts/worlds.gd")
const Malhas := preload("res://scripts/malhas.gd")
const Materiais := preload("res://scripts/materiais.gd")
const Estilo := preload("res://scripts/estilo.gd")

enum Cam { FIRST, OPEN, TOP }
const CAM_NAMES := ["1ª pessoa", "Aberta", "De cima"]

var camera: Camera3D
var cam_mode: int = Cam.FIRST
var orbit := false   ## Menus: a câmera passeia pelo bar.
var placing := false ## Bola na mão: força a vista de cima para tocar na mesa.
var seated := false  ## Menu: olhar do jogador sentado no bar (o lobby atualiza "seat").
var seat := Transform3D()
var framing := false ## Reforma: câmera parada em "frame", vendo o salão de cima (o reforma.gd atualiza).
var frame := Transform3D()
var fx: Fx
var sfx: Sfx
var mood := 0        ## 0 clássico, 1 roguelite, 2 chefe.

var bar: Bar
var _balls := {}
var _pockets: Array = []
var _extras: Array = []
var _trail: CPUParticles3D
var _lines: Array[MeshInstance3D] = [] ## Segmentos da projeção da mira.
var _stick_gap := 0.0 ## Distância da sola até a branca na mira (o taco anda isso na tacada).
var _ghost: MeshInstance3D ## Anel da "bola fantasma": onde a branca vai encostar.
var _falling := {} ## num -> Tween da bola descendo na caçapa.
var _stick: Node3D
var skin := "classico" ## Taco equipado (skins.gd).
var preview := "" ## Taco na vitrine da loja ("" = sem vitrine).
var _hammer: Node3D ## Cão da espingarda (gira ao engatilhar).
var _built := "" ## Skin montada agora: a de quem está tacando (jogador, bot ou amigo).
var _aim_from := Vector2(-0.65, 0.0)
var _aim_dir := Vector2.RIGHT
var _watching := false ## Depois da tacada a 1ª pessoa sobe um pouco para ver as bolas.
var _view := Transform3D()
var _fov := 60.0
var _trauma := 0.0
var _orbit_angle := 0.0
var _drunk := 0.0 ## 0 sóbrio .. 1 "modo impossível": balança a câmera, borra e fecha os olhos.
var _vignette: ShaderMaterial
var worlds: Worlds ## Cenários do roguelite (praia, arraial, lua).
const Traps := preload("res://scripts/armadilhas.gd")
var traps: Traps ## Armadilhas da mesa (desenho; a física fica em table.traps).
var _table: Table ## Mesa que está sendo desenhada (as armadilhas leem dela).
var rival: Node3D ## Adversário em pé ao lado da mesa (cenas/personagens/*.tscn), ou null.
var spectating := false ## Vez do adversário: câmera do outro lado da mesa, olhando ele jogar.
var _spectate_from := Vector2.ZERO ## Onde ele vai tacar (a câmera fica do lado oposto).
var _hole := 0.0 ## Raio do buraco no adversário em volta da branca (shaders/recorte.gdshader), em alturas de tela.
var _bot_tip := 0.05 ## Distância da ponta do taco até a branca quando o adversário segura.
## Pose de tacada do personagem (personagem.gd): a mão do taco fica GRIP_FWD à frente dos pés
## (negativo = atrás) e a mão da ponte BRIDGE_FROM_GRIP mais à frente, no taco.
## Medidas de gente: o ombro direito fica uns 40 cm à frente da mão do taco (braço vai para trás,
## antebraço cai na vertical) e a ponte fica uns 20 cm atrás da ponta.
const GRIP_FWD := -0.25 ## A mão do taco fica do lado do quadril, atrás dos pés.
const BRIDGE_FROM_GRIP := 0.95 ## Da mão do taco até a ponte (braço da ponte quase esticado).
const TIP_TO_GRIP := 1.203 ## Da ponta do taco até a mão (0.553 + 0.65, ver GRIP do personagem).
const BOT_TILT := 0.06 ## Inclinação do taco do adversário: quase nivelado, só o bastante para passar a borda.
const CUE_SPARE := 0.2 ## Quanto a mão ainda pode descer no cabo antes de precisar do prolongador.
const REST_BACK := 0.24 ## A aranha apoia o taco essa distância atrás da ponta.
var _extension: Node3D ## Prolongador no cabo (bola longe do adversário), filho do taco.
var _rest: Node3D ## Aranha: o suporte que apoia o taco comprido perto da branca.
const MIN_STAND := 0.86 ## Distância mínima da branca até os pés (o taco precisa caber).
## Medidas da mesa em volta do pano (a mesa é montada em _build_table).
const CUSHION := 0.072 ## Largura da tabela (a borracha forrada), do pano até a madeira.
const RAIL := 0.15 ## Largura da grade de madeira.
const RAIL_OUT := CUSHION + RAIL ## Borda de fora da madeira, a partir do pano.
## Retângulo em volta da mesa por onde o adversário anda: fora da madeira, com folga para a barriga
## dele (cada personagem tem a sua: rival.frente()).
var _walk := Vector2(Table.HALF_W + 0.5, Table.HALF_H + 0.5)
var _felt: MeshInstance3D
var _cushions: Array[MeshInstance3D] = []
var _woods: Array[MeshInstance3D] = []
var _flow_mat: ShaderMaterial ## Pano "vivo": linhas de vento passando e sombra do lado baixo da ladeira.
var _aim_mat := ShaderMaterial.new() ## Fita lisa das linhas da mira (shaders/mira.gdshader).
## Desenhado por cima do pano (sem setas): o vento vira traços de desenho animado que passam no
## sentido dele; a ladeira escurece o lado baixo da mesa, como uma mesa torta de verdade.
const FLOW_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec2 wind = vec2(0.0);
uniform vec2 tilt = vec2(0.0);
uniform vec2 half_size = vec2(1.27, 0.635);
varying vec2 p;
float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }
void vertex() { p = VERTEX.xz; }
void fragment() {
	float a = 0.0;
	vec3 col = vec3(0.0);
	// Ladeira: lado baixo mais escuro (até ~30%), suave como sombra.
	// Sombra de contato: o pano escurece colado nas tabelas (a borracha tapa a luz que vem de lado).
	float edge = min(half_size.x - abs(p.x), half_size.y - abs(p.y));
	a = (1.0 - smoothstep(0.0, 0.075, edge)) * 0.3;
	float ts = length(tilt);
	if (ts > 0.001) {
		vec2 d = tilt / ts;
		float k = clamp(dot(p / half_size, d) * 0.5 + 0.5, 0.0, 1.0);
		a = max(a, smoothstep(0.0, 1.0, k) * clamp(ts / 0.17, 0.5, 1.0) * 0.5);
	}
	// Vento (traços brancos rápidos) e ladeira (traços escuros lentos descendo): faixas finas que
	// passam no sentido do puxão, cada uma no seu ritmo, ondulando um pouco.
	float ws = length(wind);
	float dark = 0.0;
	if (ws < 0.001 && ts > 0.001) { ws = ts * 0.35; dark = 1.0; }
	if (ws > 0.001) {
		vec2 d = (dark > 0.5 ? tilt / ts : wind / ws);
		vec2 n = vec2(-d.y, d.x);
		float across = dot(p, n);
		float lane = floor(across / 0.075);
		float r = hash(lane);
		if (r > 0.45) {
			float along = dot(p, d) + sin(across * 9.0 + TIME * 1.7 + r * 6.0) * 0.02;
			float speed = 0.35 + r * 0.45 + ws * 2.0;
			float f = fract((along - TIME * speed) / 1.3 + r * 7.0);
			float len = 0.18 + hash(lane + 3.0) * 0.14;
			float body = smoothstep(0.0, len * 0.35, f) * (1.0 - smoothstep(len * 0.5, len, f));
			float thin = 1.0 - smoothstep(0.0025, 0.006, abs(fract(across / 0.075) - 0.5) * 0.075);
			float w = body * thin * clamp(ws / 0.2, 0.45, 1.0) * (dark > 0.5 ? 0.4 : 0.55);
			col = mix(col, mix(vec3(1.0), vec3(1.0, 0.86, 0.45), dark), w / max(a + w, 0.0001));
			a = max(a, w);
		}
	}
	ALBEDO = col;
	ALPHA = a;
}
"""
const VIGNETTE := """
shader_type canvas_item;
uniform float amount = 0.0;
void fragment() {
	float r = length((UV - 0.5) * vec2(1.7, 1.0));
	float blink = 0.5 + 0.5 * sin(TIME * 0.8); // as pálpebras pesam e abrem de novo
	float edge = smoothstep(0.85 - amount * 0.55 - blink * amount * 0.2, 1.0, r);
	COLOR = vec4(0.04, 0.0, 0.03, edge * min(1.0, amount * 1.5));
}
"""

func _ready() -> void:
	bar = get_parent().get_node("Bar") # o bar é a cena cenas/bar.tscn, editável no editor
	if not Engine.is_editor_hint(): # som e efeitos só durante o jogo
		fx = Fx.new()
		fx.add_to_group("fx") # peças de cenário (fogos do arraial) acham os efeitos por aqui
		add_child(fx)
		sfx = Sfx.new()
		add_child(sfx)
		worlds = Worlds.new()
		worlds.bar = bar
		add_child(worlds)
	camera = Camera3D.new()
	camera.near = 0.02
	camera.attributes = CameraAttributesPractical.new()
	add_child(camera)
	_build_outline()
	if not Engine.is_editor_hint():
		var layer := CanvasLayer.new()
		layer.layer = 0 # acima do 3D, abaixo do HUD
		add_child(layer)
		var veil := ColorRect.new()
		veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_vignette = ShaderMaterial.new()
		_vignette.shader = Shader.new()
		_vignette.shader.code = VIGNETTE
		veil.material = _vignette
		layer.add_child(veil)
	_build_table()
	traps = Traps.new()
	traps.name = "Armadilhas"
	add_child(traps)
	_aim_mat.shader = preload("res://shaders/mira.gdshader")
	_aim_mat.render_priority = 1 # depois do contorno preto, que cobre a tela toda
	_ghost = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = Table.R * 0.75
	ring.outer_radius = Table.R
	_ghost.mesh = ring
	_ghost.material_override = _flat(Color.WHITE)
	_ghost.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA # fora do contorno preto, como as linhas
	_ghost.material_override.render_priority = 1
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ghost)
	_build_stick()
	hide_aim()
	_view = _camera_target(0.0)

# ---------- Construção ----------

## A mesa: tudo com quina arredondada e material de verdade (malhas.gd e materiais.gd). A luz da
## luminária desliza pela quina das grades e acha o veio da madeira: é isso que dá volume.
## Medidas: feltro no y = 0; tabelas (borracha forrada de feltro) até y = 0.05; grade de madeira
## com o topo na mesma altura das tabelas, deixando a boca das caçapas livre.
func _build_table() -> void:
	var w := Table.HALF_W * 2.0
	var h := Table.HALF_H * 2.0
	var hw := Table.HALF_W
	var hh := Table.HALF_H
	var colors: Array = Worlds.BUTECO_TABLE
	var wood := Materiais.madeira(colors[2])
	var felt_mat := Materiais.feltro(colors[0])
	var cushion_mat := Materiais.feltro(colors[1])
	var leather := Materiais.couro(Color("161616")) # boca da caçapa: plástico preto
	_felt = Materiais.peca(self, Malhas.rounded_box(Vector3(w + 0.06, 0.05, h + 0.06), 0.01), felt_mat, Vector3(0, -0.025, 0))
	var flow := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(w, h)
	flow.mesh = plane
	_flow_mat = ShaderMaterial.new()
	_flow_mat.shader = Shader.new()
	_flow_mat.shader.code = FLOW_SHADER
	flow.material_override = _flow_mat
	flow.position.y = 0.0015
	flow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flow)
	# Mesa de bar (a de ficha): tampo de fórmica branca em volta do pano, friso de madeira
	# arredondado por fora, cantoneiras de alumínio nas caçapas, corpo preto mais largo em cima e
	# dois pés em trapézio com a face branca. A fórmica deixa as bocas das caçapas livres: dois
	# pedaços em cada lado comprido (a caçapa do meio fica no vão) e um em cada cabeceira.
	const IN := CUSHION
	const TRIM := 0.045 ## Largura do friso de madeira por fora da fórmica.
	var formica := Materiais.formica(Color("eceee8"))
	var long_len := hw - 0.085 + 0.03
	for side in [-1.0, 1.0]:
		var z: float = side * (hh + IN + RAIL * 0.5)
		for half in [-1.0, 1.0]:
			Materiais.peca(self, Malhas.rounded_box(Vector3(long_len, 0.05, RAIL), 0.006),
				formica, Vector3(half * (0.085 + long_len * 0.5), 0.025, z))
		Materiais.peca(self, Malhas.rounded_box(Vector3(RAIL, 0.05, h), 0.006),
			formica, Vector3(side * (hw + IN + RAIL * 0.5), 0.025, 0))
	# Friso de madeira: contorna a mesa inteira, um tiquinho abaixo da fórmica, com a quina bem redonda.
	var outer := Vector2(hw + RAIL_OUT, hh + RAIL_OUT) # borda de fora da fórmica
	for side in [-1.0, 1.0]:
		_woods.append(Materiais.peca(self, Malhas.rounded_box(Vector3(2.0 * (outer.x + TRIM), 0.075, TRIM), 0.022),
			wood, Vector3(0, 0.01, side * (outer.y + TRIM * 0.5))))
		_woods.append(Materiais.peca(self, Malhas.rounded_box(Vector3(TRIM, 0.075, 2.0 * outer.y), 0.022),
			wood, Vector3(side * (outer.x + TRIM * 0.5), 0.01, 0)))
	# Cantoneiras de alumínio: um "L" em cada canto (o vão do L é a boca da caçapa) e uma plaqueta
	# em cima de cada caçapa do meio.
	var alu := Materiais.metal(Color("c7cacd"))
	const CLEAR := 0.09 ## Da beira do pano até onde a cantoneira começa (a caçapa tem 0,065 de raio).
	var arm := RAIL_OUT - CLEAR
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			Materiais.peca(self, Malhas.rounded_box(Vector3(RAIL_OUT + 0.03, 0.012, arm), 0.005), alu,
				Vector3(sx * (hw + (RAIL_OUT - 0.03) * 0.5), 0.054, sz * (hh + CLEAR + arm * 0.5)))
			Materiais.peca(self, Malhas.rounded_box(Vector3(arm, 0.012, CLEAR + 0.03), 0.005), alu,
				Vector3(sx * (hw + CLEAR + arm * 0.5), 0.054, sz * (hh + (CLEAR - 0.03) * 0.5)))
		Materiais.peca(self, Malhas.rounded_box(Vector3(0.24, 0.012, arm), 0.005), alu,
			Vector3(0, 0.054, sx * (hh + CLEAR + arm * 0.5)))
	# Corpo preto (madeira pintada), mais largo em cima: do friso até a altura dos pés.
	var black := StandardMaterial3D.new() # tinta preta fosca: com verniz o chão claro refletia e ela ficava cinza
	black.albedo_color = Color("19191b")
	black.roughness = 0.75
	black.metallic_specular = 0.25
	var top := Vector2(outer.x + TRIM, outer.y + TRIM) * 2.0 - Vector2(0.02, 0.02)
	const BODY_H := 0.3
	const TAPER := 0.07 ## Quanto cada lado do corpo entra até embaixo.
	var body_y := -0.025 - BODY_H * 0.5
	Materiais.peca(self, Malhas.frustum(top, top - Vector2.ONE * TAPER * 2.0, BODY_H), black, Vector3(0, body_y, 0))
	# Pés: dois blocos atravessando a mesa, em trapézio vistos do lado comprido (largos em cima),
	# pretos com a face branca, e os pezinhos de rosca embaixo.
	var floor_y := maxf(Worlds.FLOOR_Y, -0.8)
	var leg_top := body_y - BODY_H * 0.5
	var leg_h := leg_top - (floor_y + 0.045)
	var leg_depth := h * 0.62
	for sx in [-1.0, 1.0]:
		var x: float = sx * hw * 0.62
		Materiais.peca(self, Malhas.frustum(Vector2(0.3, leg_depth), Vector2(0.13, leg_depth), leg_h), black,
			Vector3(x, leg_top - leg_h * 0.5, 0))
		for sz in [-1.0, 1.0]:
			Materiais.peca(self, Malhas.frustum(Vector2(0.26, 0.008), Vector2(0.1, 0.008), leg_h - 0.03), formica,
				Vector3(x, leg_top - leg_h * 0.5 - 0.005, sz * (leg_depth * 0.5 + 0.004)))
			var rod := CylinderMesh.new()
			rod.top_radius = 0.014
			rod.bottom_radius = 0.014
			rod.height = 0.035
			Materiais.peca(self, rod, alu, Vector3(x, floor_y + 0.0275, sz * leg_depth * 0.38))
			var foot := CylinderMesh.new()
			foot.top_radius = 0.026
			foot.bottom_radius = 0.032
			foot.height = 0.012
			Materiais.peca(self, foot, Materiais.couro(Color("2a2a2a")), Vector3(x, floor_y + 0.006, sz * leg_depth * 0.38))
	_build_coin_box(top, TAPER, BODY_H, body_y, alu, formica)
	# Sombra da mesa no chão (de qualquer mundo): sem ela a mesa parece flutuar. É a mesma sombra
	# das peças do bar (cenas/pecas/sombra_de_contato.tscn): escala = a base (a madeira toda).
	# Fica no piso do bar (-0,80), que é 1 cm acima do chão dos outros mundos (Worlds.FLOOR_Y).
	var shade: GeometryInstance3D = preload("res://cenas/pecas/sombra_de_contato.tscn").instantiate()
	shade.scale = Vector3(w + 2 * RAIL_OUT, 1, h + 2 * RAIL_OUT)
	shade.position = Vector3(0, maxf(Worlds.FLOOR_Y, -0.8), 0)
	shade.set_instance_shader_parameter("espalha", 0.45)
	shade.set_instance_shader_parameter("forca", 0.7)
	add_child(shade)
	for p in Table.new().pockets():
		# Boca de couro atrás de cada caçapa (no canto e no meio do lado comprido), por fora do feltro.
		var out := Vector2(signf(p.x) if absf(p.x) > 0.01 else 0.0, signf(p.y)) * 0.085
		Materiais.peca(self, Malhas.rounded_box(Vector3(0.17, 0.135, 0.17), 0.06), leather, Vector3(p.x + out.x, -0.0175, p.y + out.y))
		Materiais.peca(self, Malhas.rounded_box(Vector3(0.15, 0.1, 0.15), 0.06), leather, Vector3(p.x, -0.06, p.y))
		var disc := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 1.0
		mesh.bottom_radius = 1.0
		mesh.height = 0.004
		disc.mesh = mesh
		disc.material_override = _flat(Color("0a0608"))
		disc.position = Vector3(p.x, 0.003, p.y)
		add_child(disc)
		_pockets.append(disc)

## Caixa da ficha num dos lados compridos: moldura de alumínio, a fenda da ficha e duas
## plaquetas brancas com fechadura (como a das mesas de bar). Vai colada na face inclinada do corpo.
func _build_coin_box(top: Vector2, taper: float, body_h: float, body_y: float, alu: Material, white: Material) -> void:
	var tilt := atan2(taper, body_h) # a face desce entrando para dentro
	var y := body_y + 0.03
	var z := top.y * 0.5 - taper * (0.5 - (y - body_y) / body_h) # onde a face está nessa altura
	var box := Node3D.new()
	box.position = Vector3(0.45, y, z + 0.004)
	box.rotation.x = -tilt
	add_child(box)
	Materiais.peca(box, Malhas.rounded_box(Vector3(0.44, 0.17, 0.012), 0.006), alu, Vector3.ZERO)
	var ink := _flat(Color("0b0b0c"))
	Materiais.peca(box, Malhas.rounded_box(Vector3(0.4, 0.13, 0.006), 0.004), Materiais.madeira(Color("232326"), 0.2), Vector3(0, 0, 0.007))
	Materiais.peca(box, Malhas.rounded_box(Vector3(0.09, 0.012, 0.004), 0.003), ink, Vector3(-0.12, 0.04, 0.011)) # fenda da ficha
	for x in [-0.09, 0.1]:
		Materiais.peca(box, Malhas.rounded_box(Vector3(0.15, 0.05, 0.006), 0.004), white, Vector3(x, -0.025, 0.011))
		var lock := CylinderMesh.new()
		lock.top_radius = 0.009
		lock.bottom_radius = 0.009
		lock.height = 0.004
		Materiais.peca(box, lock, ink, Vector3(x, -0.025, 0.015)).rotation.x = PI * 0.5

func _flat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	return m

func _aim_line() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = QuadMesh.new()
	node.material_override = _aim_mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	add_child(node)
	return node

func _build_stick() -> void:
	_stick = Node3D.new()
	add_child(_stick)
	_build_skin(skin)

## Troca o taco equipado (a loja chama ao comprar/equipar).
func use_skin(id: String) -> void:
	skin = id
	_build_skin(id)

## Monta o taco de quem vai tacar (só remonta se mudou).
func wear(id: String) -> void:
	if id != _built:
		_build_skin(id)

## Vitrine da loja: o taco gira em cima da mesa com a câmera parada olhando para ele.
func preview_skin(id: String) -> void:
	preview = id
	_build_skin(id if id != "" else skin)
	_stick.visible = id != ""

## Modelo de cada skin, ao longo do eixo Y local (+Y = ponta, sempre em 0.555; +Z = para cima).
## Taco de verdade: 1,46 m, da ponta (0.555) até o fim do cabo (-0.9).
func _build_skin(id: String) -> void:
	for part in _stick.get_children():
		part.free()
	_hammer = null
	_built = id
	match id:
		"vassoura":
			Toon.cyl(_stick, 0.011, 0.011, 1.38, Vector3(0, -0.135, 0), Color("e8c07d"))
			Toon.cyl(_stick, 0.0125, 0.0125, 0.07, Vector3(0, -0.86, 0), Color("3a86ff")) # ponteira de plástico
			Toon.cyl(_stick, 0.0115, 0.0115, 0.012, Vector3(0, 0.549, 0), Color("ef233c")) # rosca
		"brasil":
			_classic_shape(Color("009c3b"), Color("ffdf00"), Color("ffdf00"), Color("002776"))
			for y in [0.0, 0.12, 0.24, 0.36]:
				Toon.cyl(_stick, 0.0112, 0.0112, 0.025, Vector3(0, y, 0), Color("009c3b"))
		"neon":
			_classic_shape(Color("1b1622"), Color("1b1622"), Color("2b2d42"), Color("4cc9f0"))
			for i in 5:
				var band := Toon.cyl(_stick, 0.0122, 0.0122, 0.018, Vector3(0, -0.4 + i * 0.2, 0), Color.WHITE)
				band.material_override = Toon.glow(Color("4cc9f0") if i % 2 == 0 else Color("ff4dd8"), 3.0)
		"ouro":
			_classic_shape(Color("b8860b"), Color("fff3b0"), Color("ffd60a"), Color("fff3b0"))
			for part in _stick.get_children():
				var m: StandardMaterial3D = part.material_override
				m.metallic = 0.85
				m.roughness = 0.25
				m.emission_enabled = true
				m.emission = Color("ffb703")
				m.emission_energy_multiplier = 0.35
		"espingarda":
			var steel := Color("2b2d42")
			var wood := Color("5c3317") # nogueira (a luz cartoon clareia bastante)
			Toon.cyl(_stick, 0.012, 0.012, 0.5, Vector3(0, 0.305, 0), steel, 0.25) # cano
			Toon.cyl(_stick, 0.0145, 0.0145, 0.02, Vector3(0, 0.545, 0), Color("14141a"), 0.25) # boca
			Toon.box(_stick, Vector3(0.004, 0.008, 0.006), Vector3(0, 0.535, 0.014), Color("ffd60a")) # mira
			Toon.box(_stick, Vector3(0.03, 0.2, 0.024), Vector3(0, 0.2, -0.017), wood) # telha de madeira
			Toon.box(_stick, Vector3(0.032, 0.11, 0.045), Vector3(0, 0.0, -0.005), Color("3d405b"), 0.3) # culatra
			Toon.box(_stick, Vector3(0.006, 0.05, 0.02), Vector3(0, -0.01, -0.04), Color("14141a")) # guarda-mato
			Toon.box(_stick, Vector3(0.036, 0.3, 0.05), Vector3(0, -0.2, -0.03), wood) # coronha
			Toon.box(_stick, Vector3(0.04, 0.02, 0.07), Vector3(0, -0.355, -0.04), Color("2b1a10"))
			_hammer = Node3D.new()
			_hammer.position = Vector3(0, -0.035, 0.018)
			_stick.add_child(_hammer)
			Toon.box(_hammer, Vector3(0.008, 0.01, 0.022), Vector3(0, 0, 0.01), Color("14141a"))
		_:
			_classic_shape(Color("2b1a10"), Color("ffc300"), Color("e9c46a"), Color("3a86ff"))

## O formato do taco do bar (cabo, anel, haste, virola e ponta), com as cores de cada skin.
func _classic_shape(butt: Color, ring: Color, shaft: Color, tip: Color) -> void:
	Toon.cyl(_stick, 0.0118, 0.0165, 0.68, Vector3(0, -0.56, 0), butt)
	Toon.cyl(_stick, 0.0115, 0.0118, 0.03, Vector3(0, -0.205, 0), ring)
	Toon.cyl(_stick, 0.0075, 0.0115, 0.72, Vector3(0, 0.17, 0), shaft)
	Toon.cyl(_stick, 0.0075, 0.0075, 0.015, Vector3(0, 0.5375, 0), Color("fffbea"))
	Toon.cyl(_stick, 0.007, 0.0075, 0.008, Vector3(0, 0.549, 0), tip)

## Base com Y ao longo do taco e Z sempre "para cima" (a coronha da espingarda não gira de lado).
static func _along(axis: Vector3) -> Basis:
	var y := axis.normalized()
	var x := y.cross(Vector3.UP).normalized()
	return Basis(x, y, x.cross(y))

static func ball_color(num: int) -> Color:
	return Estilo.cor(num)

## Sopro da Sinuca do Bar: o anel da mira (o da bola fantasma) abraça a bola escolhida.
## num < 0 esconde.
func mark_ball(table: Table, num: int) -> void:
	var b := table.ball(num) if num >= 0 else {}
	_ghost.visible = not b.is_empty() and b.alive
	if _ghost.visible:
		# Anel maior que a bola, deitado no pano (do tamanho dela, ficaria escondido por dentro).
		_ghost.scale = Vector3.ONE * 1.8
		_ghost.position = Vector3(b.pos.x, 0.004, b.pos.y)
		_ghost.material_override.albedo_color = Color("ffd60a")

func build_balls(table: Table) -> void:
	_table = table
	traps.build(table)
	for node in _balls.values():
		node.queue_free()
	for node in _extras:
		node.queue_free()
	for tw in _falling.values():
		tw.kill()
	_falling = {}
	_balls = {}
	_extras = []
	_trail = null
	var fancy := mood > 0
	for b in table.balls:
		var num: int = b.num
		var striped := Estilo.listrada(num)
		var color := ball_color(num)
		var node := Materiais.peca(self, _sphere(Table.R), Materiais.bola(Estilo.BRANCA if striped else color), Vector3.ZERO)
		if striped:
			var band := CylinderMesh.new()
			band.top_radius = Table.R * 1.012
			band.bottom_radius = Table.R * 1.012
			band.height = Table.R
			band.radial_segments = 32
			band.rings = 1
			var ring := MeshInstance3D.new()
			ring.mesh = band
			ring.material_override = Materiais.bola(color)
			node.add_child(ring)
		if Estilo.numerada(num):
			var label := Label3D.new()
			label.text = str(num)
			label.font_size = 48
			label.pixel_size = 0.0006
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.outline_modulate = Toon.INK
			label.outline_size = 14
			label.position = Vector3(0, Table.R * 1.3, 0)
			node.add_child(label)
		if num == 0 and fx: # no roguelite sempre; fora dele só na tacada do Taco de Ouro (ver sync)
			var trail_color := (Color("c77dff") if mood == 1 else Color("ff4d4d")) if fancy else Color("ffd60a")
			if table.kick > 0.0:
				trail_color = Color("ff7b00") # Quentão: rastro de fogo
			_trail = fx.trail(node, trail_color)
			if table.blast > 0.0: # Giz Explosivo: a branca fica em brasa
				var mat: StandardMaterial3D = node.material_override
				mat.emission_enabled = true
				mat.emission = Color("ff7b00")
				mat.emission_energy_multiplier = 0.5
		_balls[num] = node
	if fancy and table.magnet > 0.0:
		for p in table.pockets():
			_extras.append(fx.swirl(Vector3(p.x, 0.01, p.y), Color("4cc9f0")))
	# Caçapa Coringa: a dourada brilha (as outras voltam ao preto).
	for i in _pockets.size():
		(_pockets[i].material_override as StandardMaterial3D).albedo_color = Color("ffd60a") if i == table.golden else Color("0a0608")
	if fx and table.golden >= 0:
		var gp: Vector2 = table.pockets()[table.golden]
		_extras.append(fx.swirl(Vector3(gp.x, 0.01, gp.y), Color("ffd60a")))
	sync(table, 0.0)

func _sphere(radius: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	return s

func set_mood(value: int) -> void:
	mood = value
	bar.set_mood(value)
	if value == 0:
		set_world(null) # clássico, rede e menus: sempre no bar

## Troca o cenário (cenas/mundos/<id>.tscn) e as cores da mesa, que vêm do inspetor da cena. second = 2º andar do mundo.
func set_world(scene: PackedScene, second := false) -> void:
	if worlds == null:
		return
	worlds.show_world(scene, second)
	var colors: Array = worlds.table_colors()
	_felt.material_override.albedo_color = colors[0]
	for c in _cushions:
		c.material_override.albedo_color = colors[1]
	for w in _woods:
		w.material_override.albedo_color = colors[2]
	if scene == null:
		show_flow(Vector2.ZERO)
	_place_rival()

## Põe um adversário em pé ao lado da mesa (null tira). Devolve o personagem (personagem.gd).
func set_rival(scene: PackedScene) -> Node3D:
	if rival:
		rival.queue_free()
		rival = null
	if scene == null or worlds == null:
		return null
	rival = scene.instantiate()
	add_child(rival) # o corpo dele é montado aqui (no _ready do personagem)
	Toon.cutout(rival) # abre buraco em volta da mira e some colado na câmera
	_place_rival()
	return rival

## No marcador do cenário, sempre de frente para a mesa.
func _place_rival() -> void:
	if rival == null:
		return
	rival.andar(PackedVector3Array(), to_global(Vector3.ZERO)) # para qualquer caminhada no meio
	rival.global_position = worlds.rival_spot()
	rival.virar_para(to_global(Vector3.ZERO), true)

## Vez do adversário: ele anda em volta da mesa até atrás da branca, de frente para a tacada.
## Devolve quantos segundos leva para chegar (0 sem adversário).
func rival_go_shoot(from: Vector2, dir: Vector2) -> float:
	_fit_walk()
	var exit := _stand_point(from, dir)
	# Bola perto da borda: ele fica mais para trás, senão o taco não cabe entre ele e a bola.
	var t := maxf(from.distance_to(exit), MIN_STAND)
	# O taco corre do lado direito do corpo (junto do quadril), não pelo meio da barriga:
	# ele fica à esquerda da linha da tacada, o quanto a largura do corpo dele pede.
	var left := Vector2(dir.y, -dir.x).normalized()
	var side: float = rival.lado() if rival else 0.27
	var stand := from - dir.normalized() * t + left * side
	_bot_tip = t - GRIP_FWD - TIP_TO_GRIP
	_spectate_from = stand
	spectating = true
	if rival == null:
		return 0.0
	var at := _on_floor(rival.global_position)
	var points := _path(_route(at, exit))
	points.append(_path(PackedVector2Array([stand]))[0])
	var ahead := stand + dir.normalized() * 2.0 # de frente para a linha do taco (paralelo a ela)
	return rival.andar(points, to_global(Vector3(ahead.x, 0, ahead.y)))

## Debruçado atrás da branca: o taco vai para as mãos dele (a ponta perto da bola) e ele segura.
## Sem adversário na tela é a mira normal.
func rival_aim(table: Table, dir: Vector2, power: float) -> void:
	show_aim(table, dir, power, 0)
	if rival == null:
		return
	var from: Vector2 = table.ball(0).pos
	# A sola fica a um recuo da branca, esteja ela onde estiver. O que faltar de braço (extra) vira
	# taco: a mão desce no cabo e, longe mesmo, entram o prolongador e a aranha.
	var gun := _built == "espingarda" # essa não precisa encostar na bola
	_stick_gap = _bot_tip if gun else minf(_bot_tip, _stick_gap)
	var extra := _bot_tip - _stick_gap
	# Mais comprido, menos inclinado: a mão dele fica sempre na mesma altura.
	var axis := Vector3(dir.x, -BOT_TILT * TIP_TO_GRIP / (TIP_TO_GRIP + extra), dir.y).normalized()
	var tip := Vector3(from.x, Table.R, from.y) - Vector3(dir.x, 0, dir.y) * _stick_gap
	_stick.basis = _along(axis)
	_stick.position = tip - axis * 0.553 # 0.553 = do meio do taco até a ponta
	var grip: float = rival.GRIP - extra
	var bridge: Vector3 = _stick.position + axis * (grip + BRIDGE_FROM_GRIP) + Vector3(0, -0.035, 0)
	if extra > CUE_SPARE:
		_extend_cue(extra)
		_place_rest(bridge, tip - axis * REST_BACK)
	rival.segurar(_stick, to_global(bridge), grip)

## Prolongador: emenda no fim do cabo (y = -0.9) com o anel de rosca.
func _extend_cue(length: float) -> void:
	_extension = Node3D.new()
	_stick.add_child(_extension)
	Toon.cyl(_extension, 0.0165, 0.0165, length, Vector3(0, -0.9 - length * 0.5, 0), Color("2b1a10"))
	Toon.cyl(_extension, 0.0175, 0.0175, 0.03, Vector3(0, -0.9, 0), Color("e9c46a"), 0.3)

## Aranha: cabo da mão dele até perto da branca e a cabeça em V segurando o taco por baixo.
func _place_rest(hand: Vector3, under_cue: Vector3) -> void:
	_rest = Node3D.new()
	add_child(_rest)
	var foot := Vector3(under_cue.x, 0.008, under_cue.z)
	var handle := foot - hand
	var pole := Node3D.new()
	pole.basis = _along(handle.normalized())
	pole.position = (foot + hand) * 0.5
	_rest.add_child(pole)
	Toon.cyl(pole, 0.007, 0.009, handle.length(), Vector3.ZERO, Color("c98b4a"))
	var side := handle.cross(Vector3.UP).normalized()
	for s in [-1.0, 1.0]: # pernas abertas embaixo, cruzando logo abaixo do taco
		var from: Vector3 = foot + side * 0.045 * s
		var to: Vector3 = under_cue - side * 0.018 * s
		var leg := Node3D.new()
		leg.basis = _along((to - from).normalized())
		leg.position = (from + to) * 0.5
		_rest.add_child(leg)
		Toon.cyl(leg, 0.004, 0.004, from.distance_to(to), Vector3.ZERO, Color("e9c46a"), 0.3)

## Guarda o prolongador e a aranha (o taco volta ao tamanho normal).
func _drop_reach() -> void:
	for node in [_extension, _rest]:
		if is_instance_valid(node):
			node.free()
	_extension = null
	_rest = null

func _hide_stick() -> void:
	_stick.visible = false
	_drop_reach()

## Ensaio da tacada: o taco vai e volta algumas vezes (a mão dele vai junto). Devolve a duração.
func waggle(times: int) -> float:
	var axis := _stick.basis.y
	var rest := _stick.position
	var tw := create_tween()
	for i in times:
		tw.tween_property(_stick, "position", rest - axis * 0.11, 0.38).set_trans(Tween.TRANS_SINE)
		tw.tween_property(_stick, "position", rest, 0.3).set_trans(Tween.TRANS_SINE)
	return times * 0.68

## Volta para o lugar dele (o marcador do cenário).
func rival_go_home() -> void:
	if rival == null or worlds == null:
		return
	_fit_walk()
	var home := worlds.rival_spot()
	var at := _on_floor(rival.global_position)
	var spot := _on_floor(home)
	if at.distance_to(spot) < 0.05:
		return
	var points := _path(_route(at, spot))
	points.append(home)
	rival.andar(points, to_global(Vector3.ZERO))

## O caminho em volta da mesa fica a "barriga + 3 cm" da madeira.
func _fit_walk() -> void:
	var gap: float = RAIL_OUT + (rival.frente() if rival else 0.35) + 0.03
	_walk = Vector2(Table.HALF_W + gap, Table.HALF_H + gap)

## Ponto em volta da mesa atrás da branca, na linha da tacada.
func _stand_point(from: Vector2, dir: Vector2) -> Vector2:
	var d := -dir.normalized()
	var t := INF
	if absf(d.x) > 0.0001:
		t = minf(t, (signf(d.x) * _walk.x - from.x) / d.x)
	if absf(d.y) > 0.0001:
		t = minf(t, (signf(d.y) * _walk.y - from.y) / d.y)
	return from + d * t

## Caminho pela beira do retângulo _walk (sem atravessar a mesa), pelo lado mais curto.
func _route(a: Vector2, b: Vector2) -> PackedVector2Array:
	var qa := _snap(a)
	var qb := _snap(b)
	var w := _walk.x
	var h := _walk.y
	var total := 4.0 * (w + h)
	var sa := _perimeter(qa)
	var forward := fposmod(_perimeter(qb) - sa, total)
	var sense := 1.0 if forward <= total * 0.5 else -1.0
	var dist := forward if sense > 0.0 else total - forward
	var corners := {0.0: Vector2(w, h), 2.0 * w: Vector2(-w, h), 2.0 * w + 2.0 * h: Vector2(-w, -h), 4.0 * w + 2.0 * h: Vector2(w, -h)}
	var ahead := [] # [distância, canto]
	for s in corners:
		var k := fposmod((s - sa) * sense, total)
		if k > 0.001 and k < dist - 0.001:
			ahead.append([k, corners[s]])
	ahead.sort_custom(func(x, y): return x[0] < y[0])
	var points := PackedVector2Array([qa])
	for c in ahead:
		points.append(c[1])
	points.append(qb)
	return points

## Ponto mais perto na beira do retângulo _walk.
func _snap(p: Vector2) -> Vector2:
	var q := Vector2(clampf(p.x, -_walk.x, _walk.x), clampf(p.y, -_walk.y, _walk.y))
	if absf(q.x) < _walk.x and absf(q.y) < _walk.y: # dentro: empurra para a beira mais perto
		if _walk.x - absf(q.x) < _walk.y - absf(q.y):
			q.x = _walk.x * (1.0 if q.x >= 0.0 else -1.0)
		else:
			q.y = _walk.y * (1.0 if q.y >= 0.0 else -1.0)
	return q

## Distância andada pela beira, a partir do canto (+x, +z), no sentido anti-horário visto de cima.
func _perimeter(q: Vector2) -> float:
	var w := _walk.x
	var h := _walk.y
	if absf(q.y - h) < 0.001:
		return w - q.x
	if absf(q.x + w) < 0.001:
		return 2.0 * w + (h - q.y)
	if absf(q.y + h) < 0.001:
		return 2.0 * w + 2.0 * h + (q.x + w)
	return 4.0 * w + 2.0 * h + (q.y + h)

## Pontos da mesa (x, z) no chão onde o adversário pisa (globais).
func _path(points: PackedVector2Array) -> PackedVector3Array:
	var y := worlds.rival_spot().y if worlds else Worlds.FLOOR_Y
	var out := PackedVector3Array()
	for p in points:
		var g := to_global(Vector3(p.x, 0, p.y))
		out.append(Vector3(g.x, y, g.z))
	return out

func _on_floor(g: Vector3) -> Vector2:
	var l := to_local(g)
	return Vector2(l.x, l.z)

## O pano mostra o que puxa as bolas: traços de vento e a sombra da ladeira (zero = pano limpo).
func show_flow(wind: Vector2, tilt := Vector2.ZERO) -> void:
	if worlds:
		worlds.set_wind(wind)
	_flow_mat.set_shader_parameter("wind", wind)
	_flow_mat.set_shader_parameter("tilt", tilt)

# ---------- Por quadro ----------

func sync(table: Table, delta: float) -> void:
	traps.sync(table, delta)
	for disc in _pockets:
		disc.scale = Vector3(table.pocket_radius, 1.0, table.pocket_radius)
	for b in table.balls:
		var node: MeshInstance3D = _balls[b.num]
		if _falling.has(b.num):
			if not b.alive:
				continue # a animação da caçapa cuida dela
			_falling[b.num].kill() # voltou para a mesa (branca reposta) antes de terminar de cair
			_falling.erase(b.num)
			node.scale = Vector3.ONE
		node.visible = b.alive
		node.position = Vector3(b.pos.x, Table.R + b.h, b.pos.y)
		# A física guarda a rotação de verdade (ω, nos eixos do Godot): rolando, escorregando
		# com efeito (a bola gira contra o movimento na puxada) ou girando em pé.
		var w: Vector3 = b.w
		if w.length() > 0.01:
			node.global_rotate(w.normalized(), w.length() * delta)
	if _trail:
		_trail.emitting = table.ball(0).alive and table.ball(0).vel.length() > 0.3 and (mood > 0 or _built == "ouro")

func _process(delta: float) -> void:
	var target := _camera_target(delta)
	# Sentado, a câmera segue o olhar quase na hora; nas transições ela "caminha" devagar.
	var speed := 25.0 if seated and _view.origin.distance_to(seat.origin) < 0.1 else 5.0
	var weight := 1.0 - exp(-delta * speed)
	_view = _view.interpolate_with(target, weight)
	camera.fov = lerpf(camera.fov, _fov, weight)
	# Tremida: "trauma" cai com o tempo; o quadrado deixa tremidas pequenas quase invisíveis.
	_trauma = maxf(0.0, _trauma - delta * 1.6)
	var s := _trauma * _trauma
	var jitter := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * s * 0.025
	var basis := _view.basis.rotated(Vector3.FORWARD, randf_range(-1, 1) * s * 0.03)
	if _drunk > 0.0 and not seated: # sentado, quem balança o olhar é o lobby
		var t := Time.get_ticks_msec() / 1000.0
		basis = basis.rotated(Vector3.UP, sin(t * 0.9) * 0.05 * _drunk).rotated(_view.basis.z, sin(t * 0.6) * 0.07 * _drunk)
	camera.transform = Transform3D(basis, _view.origin + jitter)
	_update_dof()
	_cut_rival(delta)

## Buraco no adversário em volta da branca (shaders/recorte.gdshader): na sua vez o corpo dele nunca
## tapa a mira. Na vez dele o buraco fecha: é ele que a gente quer ver jogando.
func _cut_rival(delta: float) -> void:
	var cue: Node3D = _balls.get(0)
	var aiming := rival != null and cue != null and not (orbit or seated or framing or spectating or preview != "")
	_hole = move_toward(_hole, 0.22 if aiming else 0.0, delta * 1.5)
	RenderingServer.global_shader_parameter_set("recorte_raio", _hole)
	if cue and not camera.is_position_behind(cue.global_position):
		var screen := get_viewport().get_visible_rect().size
		RenderingServer.global_shader_parameter_set("recorte_centro", camera.unproject_position(cue.global_position) / screen)

## Contorno preto de tudo num passe de tela só (shaders/contorno.gdshader): um quadrado preso na
## frente da câmera que o shader estica para cobrir a tela inteira.
func _build_outline() -> void:
	var quad := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2(2, 2)
	quad.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/contorno.gdshader")
	quad.material_override = mat
	quad.position = Vector3(0, 0, -1)
	quad.extra_cull_margin = 16384.0 # o tamanho de verdade é a tela: nunca "sai" do enquadramento
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	camera.add_child(quad)

## Desfoque de fundo só nos menus (o bar vira pano de fundo e o letreiro salta) e na bebedeira.
## Na partida, não: no renderizador de celular (Mobile) o desfoque de longe borrou a tela inteira
## nos testes, mesa junto, e a mesa tem que estar sempre nítida. Barato: só propriedades.
func _update_dof() -> void:
	var attr: CameraAttributesPractical = camera.attributes
	attr.dof_blur_far_enabled = orbit or _drunk > 0.05
	attr.dof_blur_far_distance = lerpf(_view.origin.length() + 0.9, 0.9, _drunk) # a mesa fica na origem
	attr.dof_blur_far_transition = lerpf(2.5, 1.5, _drunk)
	attr.dof_blur_amount = (0.03 if orbit else 0.04) + 0.1 * _drunk

func _camera_target(delta: float) -> Transform3D:
	var eye: Vector3
	var look: Vector3
	var all_layers := 0xFFFFF
	camera.cull_mask = all_layers
	if preview != "":
		_fov = 40.0
		_stick.visible = true
		_stick.position = Vector3(0, 0.3, 0)
		var a := Time.get_ticks_msec() / 1000.0 * 0.9
		_stick.basis = _along(Vector3(cos(a), 0.3, sin(a)))
		eye = Vector3(0.0, 0.55, 1.35)
		look = Vector3(0.38, 0.28, 0.0) # olha à direita do taco: ele fica à esquerda e a janela da loja à direita
		return Transform3D(Basis.looking_at(look - eye, Vector3.UP), eye)
	if framing:
		camera.cull_mask = all_layers & ~(1 << (Bar.CEILING_LAYER - 1)) # a luminária taparia a mesa vista de cima
		_fov = 60.0
		return frame
	if seated:
		_fov = 70.0
		return seat
	if orbit:
		_orbit_angle += delta * 0.12
		eye = Vector3(cos(_orbit_angle) * 2.7, 1.1, sin(_orbit_angle) * 2.1)
		look = Vector3(0, -0.05, 0)
		_fov = 55.0
	elif spectating and not placing:
		# Do lado comprido oposto ao dele, alta e afastada: a mesa inteira cabe e ele aparece
		# jogando do outro lado. A luminária (camada do teto) ficaria na frente: some nessa vista.
		camera.cull_mask = all_layers & ~(1 << (Bar.CEILING_LAYER - 1))
		var side := -signf(_spectate_from.y) if absf(_spectate_from.y) > 0.01 else 1.0
		eye = Vector3(0, 1.7, 2.0 * side)
		look = Vector3(0, -0.1, -0.15 * side)
		_fov = 52.0
	elif placing or cam_mode != Cam.FIRST:
		# Luminária e bandeirinhas (camada 2) sumiriam na frente da mesa vista de cima.
		camera.cull_mask = all_layers & ~(1 << (Bar.CEILING_LAYER - 1))
		_fov = 44.0
		if placing or cam_mode == Cam.TOP:
			eye = Vector3(0, 2.6, 0.01)
			look = Vector3(0, 0, 0.05)
		else:
			# Mais baixa e mais afastada: a mesa inteira cabe e o boteco aparece atrás (balcão,
			# banquetas, radiola). Quase de cima a partida virava um tabuleiro sem lugar nenhum.
			eye = Vector3(0, 1.55, 1.95)
			look = Vector3(0, -0.1, -0.1)
			_fov = 50.0
	else:
		var dir := Vector3(_aim_dir.x, 0, _aim_dir.y)
		var from := Vector3(_aim_from.x, Table.R, _aim_from.y)
		if _watching:
			eye = from - dir * 1.05 + Vector3(0, 0.8, 0)
			look = from + dir * 0.9
		else:
			eye = from - dir * 0.7 + Vector3(0, 0.24, 0)
			look = from + dir * 0.8
		_fov = 62.0
	return Transform3D(Basis.looking_at(look - eye, Vector3.UP), eye)

## Bebedeira de 0 a 1 (a carteira calcula). Barato chamar todo quadro.
func set_drunk(amount: float) -> void:
	_drunk = amount
	if _vignette:
		_vignette.set_shader_parameter("amount", amount)
	_update_dof()

func cycle_camera() -> String:
	cam_mode = (cam_mode + 1) % CAM_NAMES.size()
	return CAM_NAMES[cam_mode]

func shake(amount: float) -> void:
	_trauma = minf(1.0, _trauma + amount)

# ---------- Mira e taco ----------

## Um segmento da mira. h0/h1 = altura da bola nas pontas (no pulo a linha sobe junto).
func _line(node: MeshInstance3D, from: Vector2, to: Vector2, color: Color, h0 := 0.0, h1 := 0.0) -> void:
	var a := Vector3(from.x, Table.R + h0, from.y)
	var b := Vector3(to.x, Table.R + h1, to.y)
	var d := b - a
	var length := d.length()
	node.visible = length > 0.001
	if not node.visible:
		return
	# Base com x ao longo do segmento (a caixa da linha é comprida em x) e a largura deitada.
	var x := d / length
	var z := x.cross(Vector3.UP).normalized()
	var y := z.cross(x)
	node.position = (a + b) * 0.5
	node.basis = Basis(x * length, y, z)
	node.set_instance_shader_parameter("color", color)

## Segmento número i da mira (cria mais se a curva do efeito pedir).
func _seg(i: int) -> MeshInstance3D:
	while _lines.size() <= i:
		_lines.append(_aim_line())
	return _lines[i]

## Desenha uma linha quebrada (com alturas) até `reach` metros. Devolve o próximo segmento livre.
func _polyline(points: PackedVector2Array, heights: PackedFloat32Array, color: Color, used: int, reach := INF) -> int:
	var left := reach
	for i in points.size() - 1:
		if left <= 0.0:
			break
		var a := points[i]
		var b := points[i + 1]
		var h0 := heights[i] if i < heights.size() else 0.0
		var h1 := heights[i + 1] if i + 1 < heights.size() else 0.0
		var length := a.distance_to(b)
		if length > left: # corta o último pedaço no limite
			var k := left / length
			b = a.lerp(b, k)
			h1 = lerpf(h0, h1, k)
			length = left
		if length < 0.0005:
			continue
		_line(_seg(used), a, b, color, h0, h1)
		used += 1
		left -= length
	return used

func hide_aim() -> void:
	for node in _lines:
		node.visible = false
	_ghost.visible = false
	_hide_stick()

## Taco avança até a bola e some; a câmera sobe para acompanhar.
## Devolve quanto tempo falta até a bola sair (a espingarda engatilha antes de atirar).
func strike() -> float:
	for node in _lines:
		node.visible = false
	_ghost.visible = false
	_stick.visible = true
	_watching = true
	var dir := Vector3(_aim_dir.x, 0, _aim_dir.y)
	var tw := create_tween()
	if _built == "espingarda" and _hammer:
		const COCK := 0.4
		if sfx:
			tw.tween_callback(sfx.play.bind("cock", 0.9))
		tw.tween_property(_hammer, "rotation:x", -1.0, 0.12) # puxa o cão para trás
		tw.parallel().tween_property(_stick, "position", _stick.position - dir * 0.03, 0.12)
		tw.tween_interval(COCK - 0.12)
		tw.tween_callback(_gunshot)
		tw.tween_property(_hammer, "rotation:x", 0.0, 0.03)
		tw.parallel().tween_property(_stick, "position", _stick.position - dir * 0.15, 0.06).set_ease(Tween.EASE_OUT) # coice
		tw.tween_interval(0.35)
		tw.tween_callback(_hide_stick)
		return COCK
	var tip_gap := _stick_gap
	tw.tween_property(_stick, "position", _stick.position + _stick.basis.y.normalized() * tip_gap, clampf(0.06 + tip_gap * 0.12, 0.06, 0.16))
	if _built == "ouro" and fx:
		tw.tween_callback(func():
			fx.burst(Vector3(_aim_from.x, Table.R, _aim_from.y), Color("ffd60a"), 28, 1.0, 0.035)
			sfx.play("magic", 0.45))
	tw.tween_interval(0.25)
	tw.tween_callback(_hide_stick)
	return 0.0

## Estampido: som, fogo saindo do cano, clarão e a tela tremendo.
func _gunshot() -> void:
	if fx == null:
		return
	var muzzle := _stick.global_transform * Vector3(0, 0.58, 0)
	sfx.play("shot", 1.0)
	fx.burst(muzzle, Color("ff9f1c"), 36, 1.6, 0.05)
	fx.burst(muzzle, Color("fff3b0"), 14, 0.7, 0.07)
	shake(0.55)
	var flash := OmniLight3D.new()
	flash.light_color = Color("ffb703")
	flash.light_energy = 8.0
	flash.omni_range = 1.6
	add_child(flash)
	flash.global_position = muzzle
	var tw := flash.create_tween()
	tw.tween_property(flash, "light_energy", 0.0, 0.15)
	tw.tween_callback(flash.queue_free)

## Projeção estilo mesa de bar profissional: caminho da branca (com tabelas), bola fantasma,
## rumo da bola atingida (amarelo) e para onde a branca escapa depois do choque (azul).
## level = qualidade da mira: 0 curta, 1 normal, 2+ mais tabelas (perk Olho de Águia).
func show_aim(table: Table, dir: Vector2, power: float, level: int, english := Vector2.ZERO, elevation := 0.0) -> void:
	var from: Vector2 = table.ball(0).pos
	_aim_from = from
	_aim_dir = dir
	_watching = false
	hide_aim()
	var plan := table.predict(dir, english, mini(level, 2), power, elevation)
	var white := Color.WHITE
	var used := _polyline(plan.path, plan.air, white, 0)
	if plan.ghost != null:
		_ghost.visible = true
		_ghost.scale = Vector3.ONE # o sopro aumenta o anel; na mira ele é do tamanho da bola
		_ghost.position = Vector3(plan.ghost.x, Table.R, plan.ghost.y)
		_ghost.material_override.albedo_color = white
		var reach := 0.3 if level == 0 else 99.0
		var air: PackedFloat32Array = plan.air
		_ghost.position.y += air[-1] # encostou ainda no ar (pulo)
		var target: PackedVector2Array = plan.target
		_line(_seg(used), target[0], target[0] + (target[1] - target[0]).limit_length(reach), Color("ffe100"))
		used += 1
		# Para onde a branca vai depois do choque (já com a curva da puxada / seguida).
		_polyline(plan.after, PackedFloat32Array(), Color("6fe3ff"), used, minf(reach * 0.5, 0.6))
	# O taco encosta onde a sola vai bater (efeito) e com a inclinação escolhida (pulo / massé).
	# Deitado ele ainda desce um tiquinho (0.1), como na mão de alguém.
	var hit := Table.cue_contact(dir, english, maxf(elevation, 0.1))
	var axis: Vector3 = hit.axis
	_stick_gap = 0.02 + power * 0.18
	_stick.visible = true
	_stick.basis = _along(axis)
	_stick.position = Vector3(from.x, Table.R, from.y) + hit.at - axis * (0.553 + _stick_gap)

## Converte um toque na tela em um ponto sobre a mesa.
func screen_to_table(screen: Vector2) -> Vector2:
	var origin := camera.project_ray_origin(screen)
	var ray := camera.project_ray_normal(screen)
	if ray.y > -0.001:
		return Vector2(origin.x, origin.z)
	var t := (Table.R - origin.y) / ray.y
	var p := origin + ray * t
	return Vector2(p.x, p.z)

# ---------- Eventos: som + efeitos ----------

func react(e: Dictionary) -> void:
	var fancy := mood > 0
	var p := Vector3(e.pos.x, Table.R, e.pos.y)
	match e.t:
		"cue":
			sfx.play("cue", 0.4 + e.power * 0.6)
			if e.get("jump", 0.0) > 0.3 and fancy:
				fx.popup("PULOU!", p + Vector3(0, 0.12, 0), Color("8ecae6"), 0.9)
			if fancy and e.power > 0.75:
				fx.shockwave(p, Color("ffd54a"), 0.3)
				fx.popup("POW!", p + Vector3(0, 0.12, 0), Color("ffd54a"))
				shake(0.35)
		"ball":
			var k := clampf(e.speed / 3.0, 0.0, 1.0)
			sfx.play("clack", 0.12 + k * 0.88, 1.0 + k * 0.1)
			if fancy and e.speed > 1.5:
				fx.burst(p, Color.WHITE, 10, 0.8, 0.05)
				shake(0.12)
		"land": # a bola cai de um pulo: batida seca na ardósia
			if e.speed > 0.2:
				sfx.play("rail", clampf(e.speed / 2.5, 0.08, 0.7), 0.55)
				if e.speed > 1.0:
					shake(0.08)
		"rail":
			if e.speed > 0.05:
				sfx.play("rail", clampf(e.speed / 3.0, 0.05, 0.8))
		"pot":
			_drop(e)
			if fancy:
				var cue: bool = e.num == 0
				var color := Color("ff4d4d") if cue else ball_color(e.num)
				fx.burst(p, color, 30, 1.4, 0.06)
				fx.popup("BRANCA!" if cue else "+1", p + Vector3(0, 0.1, 0), color)
				fx.flash(color, 0.12)
		"trap":
			var k := clampf(e.speed / 2.5, 0.1, 1.0)
			match e.look:
				"copo", "garrafa":
					sfx.play("clink", 0.25 + k * 0.6, 1.0 + randf() * 0.2)
				_:
					sfx.play("rail", 0.2 + k * 0.6, 0.7)
			if _table:
				traps.bump(_table, e.pos)
			if fancy and e.look == "caranguejo":
				fx.popup("AI!", p + Vector3(0, 0.12, 0), Color("e85d04"), 0.8)
		"warp":
			sfx.play("magic", 0.5, 1.4)
			fx.burst(p, Color("c77dff"), 20, 0.9, 0.04)
			var out := Vector3(e.to.x, Table.R, e.to.y)
			fx.burst(out, Color("c77dff"), 20, 0.9, 0.04)
			if fancy:
				fx.popup("VUPT!", out + Vector3(0, 0.12, 0), Color("c77dff"), 0.9)
		"golden":
			sfx.play("magic", 0.7)
			fx.burst(p, Color("ffd60a"), 40, 1.6, 0.07)
			fx.popup("CORINGA!", p + Vector3(0, 0.15, 0), Color("ffd60a"), 1.2)
		"blast":
			sfx.play("boom", 1.0)
			fx.shockwave(p, Color("ff7b00"), 0.7)
			fx.burst(p, Color("ff9f1c"), 50, 2.0, 0.07)
			fx.popup("KABOOM!", p + Vector3(0, 0.15, 0), Color("ff5400"), 1.4)
			fx.flash(Color("ff9f1c"), 0.35)
			shake(0.8)

## A bola rola até a boca da caçapa e afunda. Tudo depende da velocidade com que chegou:
## devagar ela "pinga" lá dentro, rápida ela entra seca e bate no fundo.
func _drop(e: Dictionary) -> void:
	var node: MeshInstance3D = _balls[e.num]
	var speed := maxf(e.speed, 0.25)
	var start := Vector3(e.pos.x, Table.R, e.pos.y)
	var heading := Vector3(e.pos.x - e.pocket.x, 0, e.pos.y - e.pocket.y).normalized() * -1.0
	var lip := Vector3(e.pocket.x, Table.R, e.pocket.y) + heading * minf(speed * 0.006, 0.02)
	var roll := clampf(start.distance_to(lip) / speed, 0.03, 0.35)
	var fall := 0.18 + 0.3 / (1.0 + speed * 2.0)
	node.visible = true
	node.position = start
	var tw := create_tween()
	_falling[e.num] = tw
	tw.tween_property(node, "position", lip, roll)
	tw.tween_callback(sfx.play.bind("pocket", clampf(0.35 + speed * 0.25, 0.35, 1.0)))
	tw.tween_property(node, "position", lip + Vector3(0, -0.14, 0), fall).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(node, "scale", Vector3.ONE * 0.75, fall)
	tw.tween_callback(func():
		node.visible = false
		node.scale = Vector3.ONE
		_falling.erase(e.num))

## Anúncio grande no meio da mesa (combo, andar limpo, vida perdida).
func announce(text: String, color: Color) -> void:
	fx.popup(text, Vector3(0, 0.35, 0), color, 1.3)

func celebrate() -> void:
	sfx.play("magic", 0.9)
	fx.confetti(Vector3(0, 0.05, 0))
	fx.flash(Color("fff3b0"), 0.35)
	announce("LIMPOU!", Color("ffd60a"))

func curse() -> void:
	sfx.play("lose", 0.9)
	fx.flash(Color("d00000"), 0.45)
	shake(0.5)
	announce("-1 VIDA", Color("ff4d4d"))
