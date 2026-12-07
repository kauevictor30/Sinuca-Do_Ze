@tool
extends RefCounted
## Fábrica de malhas com visual cartoon: luz em degraus (toon) e brilho seco.
## O contorno preto não é feito aqui: um passe de tela só (shaders/contorno.gdshader, ligado no
## view.gd) desenha a borda de tudo a partir da profundidade. Nada de casca duplicada por objeto.

const INK := Color("1d1020")
const RECORTE := preload("res://shaders/recorte.gdshader")

static func material(color: Color, gloss := 0.7) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_TOON
	m.roughness = gloss
	m.rim_enabled = true
	m.rim = 0.25
	m.rim_tint = 0.6
	return m

## Material que brilha sozinho (neon, lâmpadas, tela de TV).
static func glow(color: Color, energy := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.BLACK
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m

static func add(parent: Node, mesh: Mesh, color: Color, pos := Vector3.ZERO, gloss := 0.7) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	node.material_override = material(color, gloss)
	parent.add_child(node)
	return node

static func box(parent: Node, size: Vector3, pos: Vector3, color: Color, gloss := 0.8) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return add(parent, mesh, color, pos, gloss)

static func cyl(parent: Node, top: float, bottom: float, height: float, pos: Vector3, color: Color, gloss := 0.7) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 20
	return add(parent, mesh, color, pos, gloss)

## Troca os materiais cartum de um personagem pelo de recorte (shaders/recorte.gdshader): ele abre
## buraco em volta da mira e some colado na câmera. O que brilha sozinho (emission) fica como está.
static func cutout(root: Node) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.material_override:
			mi.material_override = _cut(mi.material_override)
		elif mi.mesh:
			for i in mi.mesh.get_surface_count():
				var m := mi.get_surface_override_material(i)
				if m == null:
					m = mi.mesh.surface_get_material(i)
				if m:
					mi.set_surface_override_material(i, _cut(m))

static func _cut(m: Material) -> Material:
	var base := m as BaseMaterial3D
	if base == null or base.emission_enabled:
		return m
	var cut := ShaderMaterial.new()
	cut.shader = RECORTE
	cut.set_shader_parameter("albedo", base.albedo_color)
	if base.albedo_texture:
		cut.set_shader_parameter("albedo_texture", base.albedo_texture)
	cut.set_shader_parameter("roughness", base.roughness)
	return cut
