@tool
extends RefCounted
## Monta o corpo cartoon de um personagem: esqueleto (Skeleton3D), uma malha só com "pele"
## (skinning: cotovelo, joelho e coluna dobram sem quebrar), rosto e acessórios.
## Não anima nada: devolve as referências e quem mexe nos ossos é o personagem.gd.
##
## Proporções de desenho animado: cabeça grande, barriga redonda, mão de luva, sapatão.
## Pose de descanso: em pé, braços caídos, olhando para +Z. A direita do personagem é o -X.

const Toon := preload("res://scripts/toon.gd")
const SIDES := 16 ## Lados de cada anel dos tubos (braço, perna, tronco).

## Ossos: nome, pai, posição em relação ao pai.
const BONES := [
	["Quadril", "", Vector3(0, 0.80, 0)],
	["Coluna", "Quadril", Vector3(0, 0.13, 0)],
	["Peito", "Coluna", Vector3(0, 0.19, 0)],
	["Pescoco", "Peito", Vector3(0, 0.19, 0)],
	["Cabeca", "Pescoco", Vector3(0, 0.07, 0)],
	["BracoD", "Peito", Vector3(-0.21, 0.14, 0)],
	["AntebracoD", "BracoD", Vector3(0, -0.27, 0)],
	["MaoD", "AntebracoD", Vector3(0, -0.25, 0)],
	["BracoE", "Peito", Vector3(0.21, 0.14, 0)],
	["AntebracoE", "BracoE", Vector3(0, -0.27, 0)],
	["MaoE", "AntebracoE", Vector3(0, -0.25, 0)],
	["CoxaD", "Quadril", Vector3(-0.1, -0.02, 0)],
	["CanelaD", "CoxaD", Vector3(0, -0.37, 0)],
	["PeD", "CanelaD", Vector3(0, -0.36, 0)],
	["CoxaE", "Quadril", Vector3(0.1, -0.02, 0)],
	["CanelaE", "CoxaE", Vector3(0, -0.37, 0)],
	["PeE", "CanelaE", Vector3(0, -0.36, 0)],
]
const HEAD := Vector3(0, 0.19, 0.005) ## Centro da cabeça, a partir do osso Cabeca.
const HEAD_R := Vector3(0.205, 0.215, 0.2)

var _sk: Skeleton3D
var _bone := {} ## nome -> índice
var _st := {} ## superfície -> SurfaceTool
var _n := {} ## superfície -> vértices já criados
var _look: Dictionary
var belly := Vector4.ZERO ## Barriga: y, z do centro, raio x, raio z (o personagem usa para afastar braços e mesa).

## Monta tudo dentro de "parent" e devolve as peças que o personagem anima.
func build(parent: Node3D, look: Dictionary) -> Dictionary:
	_look = look
	_sk = Skeleton3D.new()
	_sk.name = "Esqueleto"
	parent.add_child(_sk)
	for b in BONES:
		var i := _sk.add_bone(b[0])
		_bone[b[0]] = i
		if b[1] != "":
			_sk.set_bone_parent(i, _bone[b[1]])
		_sk.set_bone_rest(i, Transform3D(Basis.IDENTITY, b[2]))
	_sk.reset_bone_poses()
	_body()
	var mi := MeshInstance3D.new()
	mi.name = "Corpo"
	var mesh := ArrayMesh.new()
	var mats: Array = []
	for surface in _st:
		var st: SurfaceTool = _st[surface]
		st.generate_normals()
		st.commit(mesh)
		mats.append(_material(surface))
	mi.mesh = mesh
	for i in mats.size():
		mi.set_surface_override_material(i, mats[i])
	_sk.add_child(mi)
	mi.skeleton = NodePath("..")
	mi.skin = _sk.create_skin_from_rest_transforms()
	var refs := {"skeleton": _sk, "bones": _bone, "belly": belly}
	refs.merge(_face())
	refs.merge(_hand_props())
	return refs

# ---------- Corpo (malha com pele) ----------

func _body() -> void:
	var b: float = _look.barriga - 1.0 # 0 = normal, + = barrigudo
	# Tronco (camisa): anéis tirados de um perfil suave (torso_at), do quadril ao ombro.
	var rings: Array = []
	for i in 13:
		var y := lerpf(0.86, 1.32, i / 12.0)
		var t := torso_at(y)
		if y < 0.9:
			rings.append(_ring(y, t.x, t.y, t.z, "Quadril", "Coluna", 0.5))
		else: # da coluna para o peito aos poucos: dobra redondo
			rings.append(_ring(y, t.x, t.y, t.z, "Coluna", "Peito", clampf((y - 0.95) / 0.25, 0.0, 1.0)))
	_tube("camisa", rings, 0.55) # ombro largo e caído, não uma cúpula alta
	var mid := torso_at(1.0)
	belly = Vector4(1.0, mid.z, mid.x, mid.y)
	# Calça no quadril, um pouco maior que a camisa (a camisa fica por dentro, sem brigar pelo pixel).
	var hip := torso_at(0.86)
	var top := torso_at(0.92)
	_tube("calca", [
		_ring(0.74, hip.x - 0.005, hip.y - 0.005, hip.z, "Quadril"),
		_ring(0.84, hip.x + 0.012, hip.y + 0.012, hip.z, "Quadril"),
		_ring(0.92, top.x + 0.014, top.y + 0.014, top.z, "Quadril", "Coluna", 0.4),
	], 0.12) # tampa chata: vira o cós (uma cúpula subiria por dentro da camisa e cortaria ela)
	_tube("pele", [_ring(1.27, 0.056, 0.056, 0.0, "Peito", "Pescoco", 0.5), _ring(1.41, 0.052, 0.052, 0.0, "Pescoco", "Cabeca", 0.3)])
	var head := Vector3(0, 1.38, 0) + HEAD
	_ellipsoid("pele", head, HEAD_R, "Cabeca")
	match int(_look.penteado):
		1, 2: # curto / topete: uma touca de cabelo inclinada para trás (testa de fora)
			_ellipsoid("cabelo", head + Vector3(0, 0.02, -0.012), HEAD_R + Vector3(0.012, 0.0, 0.016), "Cabeca", 0.0, 1.85, Basis(Vector3.RIGHT, -0.5))
			if int(_look.penteado) == 2:
				_ellipsoid("cabelo", head + Vector3(0, 0.19, 0.1), Vector3(0.09, 0.07, 0.11), "Cabeca", 0.0, PI, Basis(Vector3.RIGHT, 0.5))
	for s in [-1.0, 1.0]:
		var side := "D" if s < 0.0 else "E"
		var x: float = 0.21 * s
		# Manga (camisa) e braço (pele): o cotovelo mistura os dois ossos para dobrar redondo.
		_tube("camisa", [
			_ring(1.27, 0.074, 0.074, 0.0, "Peito", "Braco" + side, 0.6, x),
			_ring(1.20, 0.071, 0.071, 0.0, "Braco" + side, "", 0.0, x),
			_ring(1.12, 0.067, 0.067, 0.0, "Braco" + side, "", 0.0, x),
			_ring(1.06, 0.065, 0.065, 0.0, "Braco" + side, "", 0.0, x),
		], 0.6) # a tampa de cima fica quase toda dentro do ombro do tronco
		_tube("pele", [
			_ring(1.10, 0.05, 0.05, 0.0, "Braco" + side, "", 0.0, x),
			_ring(1.03, 0.05, 0.05, 0.0, "Braco" + side, "Antebraco" + side, 0.25, x),
			_ring(0.99, 0.049, 0.049, 0.0, "Braco" + side, "Antebraco" + side, 0.5, x),
			_ring(0.95, 0.047, 0.047, 0.0, "Braco" + side, "Antebraco" + side, 0.8, x),
			_ring(0.86, 0.045, 0.045, 0.0, "Antebraco" + side, "", 0.0, x),
			_ring(0.77, 0.04, 0.04, 0.0, "Antebraco" + side, "Mao" + side, 0.3, x),
		])
		# Mão de luva (cartoon) e o polegar para a frente.
		_ellipsoid("pele", Vector3(x, 0.675, 0.0), Vector3(0.047, 0.066, 0.037), "Mao" + side)
		_ellipsoid("pele", Vector3(x - 0.012 * s, 0.70, 0.035), Vector3(0.02, 0.032, 0.02), "Mao" + side)
		# Perna (calça) com joelho e o sapatão.
		var lx: float = 0.1 * s
		_tube("calca", [
			_ring(0.80, 0.088, 0.088, 0.0, "Quadril", "Coxa" + side, 0.6, lx),
			_ring(0.70, 0.085, 0.085, 0.0, "Coxa" + side, "", 0.0, lx),
			_ring(0.55, 0.077, 0.077, 0.0, "Coxa" + side, "", 0.0, lx),
			_ring(0.45, 0.072, 0.072, 0.0, "Coxa" + side, "Canela" + side, 0.3, lx),
			_ring(0.41, 0.07, 0.07, 0.0, "Coxa" + side, "Canela" + side, 0.5, lx),
			_ring(0.37, 0.067, 0.067, 0.0, "Coxa" + side, "Canela" + side, 0.7, lx),
			_ring(0.25, 0.062, 0.062, 0.0, "Canela" + side, "", 0.0, lx),
			_ring(0.12, 0.058, 0.058, 0.0, "Canela" + side, "", 0.0, lx),
			_ring(0.075, 0.056, 0.056, 0.0, "Canela" + side, "Pe" + side, 0.4, lx),
		])
		_ellipsoid("sapato", Vector3(lx, 0.055, 0.045), Vector3(0.066, 0.056, 0.118), "Pe" + side)

## Perfil do tronco na altura y: (raio x, raio z, avanço z). A barriga é uma curva suave em
## volta de y = 1.0 que cresce com o campo "barriga". O personagem usa o mesmo perfil para as
## mãos não entrarem no corpo.
func torso_at(y: float) -> Vector3:
	return profile(y, _look.barriga)

static func profile(y: float, barriga: float) -> Vector3:
	const KEYS := [[0.80, 0.16, 0.122, 0.0], [0.86, 0.165, 0.125, 0.0], [0.95, 0.17, 0.135, 0.005],
		[1.03, 0.175, 0.145, 0.01], [1.12, 0.185, 0.14, 0.01], [1.22, 0.198, 0.13, 0.0], [1.28, 0.19, 0.118, 0.0], [1.32, 0.165, 0.105, 0.0]]
	var base := Vector3(KEYS[0][1], KEYS[0][2], KEYS[0][3])
	for i in KEYS.size() - 1:
		var a: Array = KEYS[i]
		var c: Array = KEYS[i + 1]
		if y >= a[0] and y <= c[0]:
			var t := smoothstep(a[0], c[0], y)
			base = Vector3(lerpf(a[1], c[1], t), lerpf(a[2], c[2], t), lerpf(a[3], c[3], t))
		elif y > c[0]:
			base = Vector3(c[1], c[2], c[3])
	var g := exp(-pow((y - 1.0) / 0.095, 2.0)) * maxf(0.0, barriga - 1.0)
	return base + Vector3(0.09, 0.16, 0.1) * g

## Anel de um tubo: altura, raios (x, z), avanço em z, ossos e quanto do 2º osso (0..1).
func _ring(y: float, rx: float, rz: float, z: float, bone_a: String, bone_b := "", t := 0.0, x := 0.0) -> Dictionary:
	var bones := PackedInt32Array([_bone[bone_a], 0, 0, 0])
	var weights := PackedFloat32Array([1.0, 0.0, 0.0, 0.0])
	if bone_b != "" and t > 0.0:
		bones[1] = _bone[bone_b]
		weights[0] = 1.0 - t
		weights[1] = t
	return {"c": Vector3(x, y, z), "rx": rx, "rz": rz, "bones": bones, "weights": weights}

## Tubo vertical pelos anéis (de baixo para cima), fechado nas pontas com meia esfera.
## lid = altura das tampas (1 = meia esfera; perto de 0 = tampa chata, como o cós da calça).
func _tube(surface: String, rings: Array, lid := 1.0) -> void:
	if rings[0].c.y > rings[rings.size() - 1].c.y: # veio de cima para baixo (braço, perna): inverte
		rings = rings.duplicate()
		rings.reverse()
	var all: Array = []
	var lo: Dictionary = rings[0]
	var hi: Dictionary = rings[rings.size() - 1]
	for i in [3, 2, 1]: # tampa de baixo (do polo para o primeiro anel)
		all.append(_cap(lo, -1.0, i, lid))
	all.append_array(rings)
	for i in [1, 2, 3]:
		all.append(_cap(hi, 1.0, i, lid))
	var st := _surface(surface)
	var base: int = _n[surface]
	# Polos
	_vertex(st, lo.c - Vector3(0, (lo.rx + lo.rz) * 0.45 * lid, 0), lo)
	_vertex(st, hi.c + Vector3(0, (hi.rx + hi.rz) * 0.45 * lid, 0), hi)
	for r in all:
		for k in SIDES:
			var a := TAU * k / SIDES
			_vertex(st, r.c + Vector3(cos(a) * r.rx, 0, sin(a) * r.rz), r)
	var first := base + 2
	for j in all.size() - 1:
		for k in SIDES:
			var k2 := (k + 1) % SIDES
			var a0 := first + j * SIDES + k
			var a1 := first + j * SIDES + k2
			var b0 := a0 + SIDES
			var b1 := a1 + SIDES
			_tri(st, a0, b0, a1)
			_tri(st, a1, b0, b1)
	var last := first + (all.size() - 1) * SIDES
	for k in SIDES:
		var k2 := (k + 1) % SIDES
		_tri(st, base, first + k, first + k2)
		_tri(st, base + 1, last + k2, last + k)
	_n[surface] = base + 2 + all.size() * SIDES

## Anel da tampa: encolhe em direção ao polo (step 1 perto do anel, 3 perto do polo).
func _cap(r: Dictionary, dir: float, step: int, lid := 1.0) -> Dictionary:
	var a := step / 4.0 * PI * 0.5
	var h: float = (r.rx + r.rz) * 0.45 * lid
	var c: Dictionary = r.duplicate()
	c.c = r.c + Vector3(0, dir * h * sin(a), 0)
	c.rx = r.rx * cos(a)
	c.rz = r.rz * cos(a)
	return c

## Elipsoide preso a um osso só. lat_from/lat_to cortam a esfera (0 = topo, PI = base).
func _ellipsoid(surface: String, center: Vector3, radii: Vector3, bone: String, lat_from := 0.0, lat_to := PI, rot := Basis.IDENTITY) -> void:
	var st := _surface(surface)
	var base: int = _n[surface]
	var w := _ring(0.0, 0.0, 0.0, 0.0, bone)
	var rows := 12
	for i in rows + 1:
		var lat := lerpf(lat_from, lat_to, float(i) / rows)
		for k in SIDES + 1:
			var lon := TAU * k / SIDES
			var p := Vector3(sin(lat) * cos(lon) * radii.x, cos(lat) * radii.y, sin(lat) * sin(lon) * radii.z)
			_vertex(st, center + rot * p, w)
	for i in rows:
		for k in SIDES:
			var a := base + i * (SIDES + 1) + k
			var c := a + SIDES + 1
			_tri(st, a, a + 1, c)
			_tri(st, a + 1, c + 1, c)
	_n[surface] = base + (rows + 1) * (SIDES + 1)

func _surface(surface: String) -> SurfaceTool:
	if not _st.has(surface):
		var st := SurfaceTool.new()
		st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS) # antes do begin()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_st[surface] = st
		_n[surface] = 0
	return _st[surface]

func _vertex(st: SurfaceTool, p: Vector3, r: Dictionary) -> void:
	st.set_bones(r.bones)
	st.set_weights(r.weights)
	st.add_vertex(p)

## Triângulo com a frente para fora (Godot desenha no sentido horário).
func _tri(st: SurfaceTool, a: int, b: int, c: int) -> void:
	st.add_index(a)
	st.add_index(c)
	st.add_index(b)

func _material(surface: String) -> StandardMaterial3D:
	var color: Color = {"pele": _look.pele, "camisa": _look.camisa, "calca": _look.calca,
		"cabelo": _look.cabelo, "sapato": _look.sapato}[surface]
	return Toon.material(color, 0.55 if surface == "cabelo" else 0.75)

# ---------- Rosto (peças soltas presas ao osso da cabeça, para animar) ----------

func _attach(bone: String) -> BoneAttachment3D:
	var a := BoneAttachment3D.new()
	a.name = "Preso" + bone
	a.bone_name = bone
	_sk.add_child(a)
	return a

func _face() -> Dictionary:
	var head := _attach("Cabeca")
	var c := HEAD
	var skin: Color = _look.pele
	var dark := Color("1d1020")
	var eyes: Array = []
	var pupils: Array = []
	var brows: Array = []
	for s in [-1.0, 1.0]:
		# Olho colado na cabeça: na superfície e virado para a normal dali. Antes era uma esfera
		# solta num ponto fixo e a borda saía pelo lado da cabeça (mancha branca de perfil).
		var eye := Node3D.new()
		eye.name = "Olho"
		var at := _on_head(0.074 * s, 0.03, -0.009)
		eye.position = at[0]
		eye.rotation = at[1]
		head.add_child(eye)
		var white := Toon.add(eye, _sphere(0.054), Color("fffbea"), Vector3.ZERO, 0.4)
		white.scale = Vector3(0.95, 1.15, 0.45)
		var pupil := Node3D.new()
		pupil.position = Vector3(0, 0, 0.017)
		eye.add_child(pupil)
		var dot := Toon.add(pupil, _sphere(0.024), dark, Vector3.ZERO, 0.3)
		dot.scale = Vector3(1, 1, 0.5)
		Toon.add(pupil, _sphere(0.008), Color.WHITE, Vector3(-0.008, 0.01, 0.01), 0.2)
		eyes.append(eye)
		pupils.append(pupil)
		# Sobrancelha deitada na testa (metade dentro da pele), não flutuando na frente.
		var b := _on_head(0.074 * s, 0.098, 0.0)
		var brow := Toon.box(head, Vector3(0.075, 0.018, 0.02), b[0], _look.cabelo if int(_look.penteado) > 0 else skin.darkened(0.45))
		brow.rotation = b[1]
		brows.append(brow)
		var ear := Toon.add(head, _sphere(0.048), skin, c + Vector3(0.2 * s, -0.01, 0.0))
		ear.scale = Vector3(0.45, 1.0, 0.75)
	Toon.add(head, _sphere(0.047), skin.darkened(0.06), c + Vector3(0, -0.03, 0.2)) # nariz de bolinha
	var mouth := Node3D.new()
	mouth.name = "Boca"
	mouth.position = c + Vector3(0, -0.105, 0.172)
	head.add_child(mouth)
	var lips := Toon.add(mouth, _sphere(0.05), Color("5a1a24"), Vector3.ZERO, 0.5)
	lips.scale = Vector3(1.0, 0.32, 0.45)
	if _look.bigode:
		for s in [-1.0, 1.0]:
			var m := Toon.add(head, _sphere(0.05), _look.cabelo if int(_look.penteado) > 0 else Color("3b2416"), c + Vector3(0.042 * s, -0.07, 0.19))
			m.scale = Vector3(1.0, 0.42, 0.5)
			m.rotation.z = -0.3 * s
	if _look.oculos:
		for eye in eyes:
			var ring := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = 0.052
			torus.outer_radius = 0.064
			ring.mesh = torus
			ring.material_override = Toon.material(dark, 0.3)
			ring.position = eye.position + Vector3(0, 0, 0.03)
			ring.rotation.x = PI * 0.5
			head.add_child(ring)
		Toon.box(head, Vector3(0.03, 0.01, 0.01), c + Vector3(0, 0.035, 0.205), dark)
	_hat(head, c)
	return {"eyes": eyes, "pupils": pupils, "brows": brows, "mouth": mouth}

## Ponto na superfície da cabeça na altura (x, y) do rosto, "out" para fora da pele, e a
## rotação que vira o eixo Z da peça para a normal da cabeça ali.
func _on_head(x: float, y: float, out: float) -> Array:
	var r := HEAD_R
	var z := r.z * sqrt(maxf(0.0, 1.0 - pow(x / r.x, 2.0) - pow(y / r.y, 2.0)))
	var n := Vector3(x / (r.x * r.x), y / (r.y * r.y), z / (r.z * r.z)).normalized()
	var p := HEAD + Vector3(x, y, z) + n * out
	return [p, Vector3(-asin(n.y), atan2(n.x, n.z), 0.0)]

func _hat(head: Node3D, c: Vector3) -> void:
	var color: Color = _look.cor_do_chapeu
	var top := c + Vector3(0, HEAD_R.y, 0)
	match int(_look.chapeu):
		1: # boné
			var crown := Toon.add(head, _half_sphere(), color, top + Vector3(0, -0.075, -0.005))
			crown.scale = Vector3(0.222, 0.15, 0.222)
			var visor := Toon.add(head, _disc(0.12, 0.016), color.darkened(0.15), top + Vector3(0, -0.07, 0.19))
			visor.scale = Vector3(1.0, 1.0, 0.85)
		2: # palha
			Toon.cyl(head, 0.37, 0.37, 0.016, top + Vector3(0, -0.06, 0), color)
			Toon.cyl(head, 0.16, 0.19, 0.13, top + Vector3(0, 0.01, 0), color)
			Toon.cyl(head, 0.192, 0.192, 0.035, top + Vector3(0, -0.035, 0), Color("9b2226"))
		3: # coroa
			Toon.cyl(head, 0.16, 0.16, 0.07, top + Vector3(0, -0.015, 0), color)
			for i in 6:
				var a := TAU * i / 6.0
				var spike := Toon.cyl(head, 0.0, 0.035, 0.09, top + Vector3(cos(a) * 0.145, 0.06, sin(a) * 0.145), color)
				spike.name = "Ponta%d" % i
				Toon.add(head, _sphere(0.017), Color("ef233c"), top + Vector3(cos(a) * 0.162, 0.0, sin(a) * 0.162))
		4: # cartola
			Toon.cyl(head, 0.27, 0.27, 0.016, top + Vector3(0, -0.04, 0), color)
			Toon.cyl(head, 0.15, 0.15, 0.3, top + Vector3(0, 0.11, 0), color)
			Toon.cyl(head, 0.152, 0.152, 0.04, top + Vector3(0, -0.01, 0), Color("9b2226"))

## Celular e copo na mão direita (o personagem liga um ou outro conforme a distração).
func _hand_props() -> Dictionary:
	var hand := _attach("MaoD")
	var phone := Node3D.new()
	phone.name = "Celular"
	phone.position = Vector3(0, -0.07, 0.04)
	phone.rotation = Vector3(-1.2, 0, 0)
	hand.add_child(phone)
	Toon.box(phone, Vector3(0.065, 0.12, 0.012), Vector3.ZERO, Color("1d1020"))
	var screen := MeshInstance3D.new()
	var quad := BoxMesh.new()
	quad.size = Vector3(0.055, 0.1, 0.002)
	screen.mesh = quad
	screen.material_override = Toon.glow(Color("4cc9f0"), 1.5)
	screen.position = Vector3(0, 0, 0.007)
	phone.add_child(screen)
	var cup := Node3D.new()
	cup.name = "Copo"
	cup.position = Vector3(0, -0.08, 0.045)
	hand.add_child(cup)
	var glass := Toon.cyl(cup, 0.036, 0.03, 0.11, Vector3.ZERO, Color("ffb703"), 0.2)
	glass.transparency = 0.15
	Toon.cyl(cup, 0.037, 0.037, 0.025, Vector3(0, 0.065, 0), Color("fffbea"))
	return {"phone": phone, "cup": cup}

func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 16
	m.rings = 8
	return m

func _half_sphere() -> SphereMesh:
	var m := _sphere(1.0)
	m.is_hemisphere = true
	return m

func _disc(r: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	return m
