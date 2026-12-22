extends RefCounted
## Materiais "de verdade" (estilizados, mas com luz contínua, relevo e brilho) para a mesa e as
## bolas. O cenário e a mesa usam estes; os personagens continuam cartoon (toon.gd).
##
## Cada material tem três camadas: a cor (albedo, tingida pela cor do mundo), o relevo
## (normal map: a luz "acha" o veio da madeira e a fibra do feltro) e a rugosidade (o que brilha
## e o que é fosco). As texturas são geradas e moram em res://texturas.

const WOOD := preload("res://texturas/madeira.png")
const WOOD_N := preload("res://texturas/madeira_n.png")
const WOOD_R := preload("res://texturas/madeira_r.png")
const FELT := preload("res://texturas/feltro.png")
const FELT_N := preload("res://texturas/feltro_n.png")

## Madeira envernizada: veio em relevo e uma camada de verniz (clearcoat) que reflete a luz.
static func madeira(color: Color, verniz := 0.7) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.albedo_texture = WOOD
	m.normal_enabled = true
	m.normal_texture = WOOD_N
	m.roughness_texture = WOOD_R
	m.clearcoat_enabled = verniz > 0.0
	m.clearcoat = verniz
	m.clearcoat_roughness = 0.25
	m.uv1_triplanar = true # o veio segue a peça (coordenadas do objeto), em qualquer face
	m.uv1_scale = Vector3.ONE * 1.2
	return m

## Feltro: fosco, com fibrinha em relevo e um brilho de tecido na borda (rim) quando a luz raspa.
static func feltro(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.albedo_texture = FELT
	m.normal_enabled = true
	m.normal_texture = FELT_N
	m.normal_scale = 0.6
	m.roughness = 1.0
	m.metallic_specular = 0.15 # tecido quase não reflete: sem isso o pano "lava" de longe
	m.rim_enabled = true
	m.rim = 0.08 # só um fiapo de brilho de veludo quando a luz raspa
	m.rim_tint = 0.8
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * 3.0
	return m

## Bola de sinuca: resina lisa, brilho forte e reflexo do bar (verniz por cima).
## Jogo primeiro, realismo depois: a luz "abraça" a bola (lambert wrap) e ela tem um brilho
## próprio fraquinho da própria cor. Sem isso, o lado longe da luminária ficava cinza e a branca
## parecia encardida (dava para confundir com bola colorida).
static func bola(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 0.45
	m.roughness = 0.18
	m.clearcoat_enabled = true
	m.clearcoat = 1.0
	m.clearcoat_roughness = 0.05
	m.rim_enabled = true
	m.rim = 0.15
	m.rim_tint = 0.3
	return m

## Couro escuro das caçapas e borrachas.
static func couro(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.55
	m.normal_enabled = true
	m.normal_texture = FELT_N
	m.normal_scale = 1.5
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 6.0
	return m

## Fórmica (laminado de mesa de bar): lisa, meio acetinada, com um brilho de verniz por cima.
static func formica(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.32
	m.clearcoat_enabled = true
	m.clearcoat = 0.35
	m.clearcoat_roughness = 0.3
	return m

## Alumínio fundido das cantoneiras e da caixa da ficha: metal fosco (o bar não tem muito o que refletir,
## então ele fica só meio metálico: senão sai preto).
static func metal(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = 0.55
	m.roughness = 0.38
	return m

## Peça com material e malha prontos, posicionada.
static func peca(parent: Node, mesh: Mesh, material: Material, pos: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = pos
	parent.add_child(node)
	return node
