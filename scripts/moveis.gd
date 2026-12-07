extends RefCounted
## Catálogo de móveis do bar do Zé. Móvel novo = uma linha em LIST + o desenho em build().
## size = células de meio metro (largura em x, fundo em z) com o móvel na rotação 0.
## regra: "centro" (precisa de espaço em volta: a mesa de sinuca), "parede" (encostado numa
## parede) ou "livre". fixo = não vende e não compra outro (o bar começa com ele).

const Toon := preload("res://scripts/toon.gd")

const LIST := {
	"mesa_sinuca": {"name": "Mesa de Sinuca", "price": 0, "size": Vector2i(6, 4), "regra": "centro", "fixo": true,
		"desc": "O primeiro investimento do Zé. Pra lembrar dos tempos de campeão."},
	"balcao_cimento": {"name": "Balcão de Cimento", "price": 0, "size": Vector2i(4, 1), "regra": "livre", "fixo": true,
		"desc": "Cimento queimado vermelho. O Zé fica atrás dele."},
	"freezer_velho": {"name": "Freezer Velho", "price": 200, "size": Vector2i(2, 1), "regra": "parede",
		"desc": "Comprado de um amigo por R$ 200. Faz um barulho estranho de madrugada."},
	"engradado": {"name": "Engradado de Cerveja", "price": 40, "size": Vector2i(1, 1), "regra": "livre",
		"desc": "Dois engradados de casco empilhados."},
	"mesa_plastico": {"name": "Mesa de Plástico", "price": 80, "size": Vector2i(2, 2), "regra": "livre",
		"desc": "Mesa amarela com quatro cadeiras. Cabe no canto."},
	"banqueta": {"name": "Banqueta", "price": 25, "size": Vector2i(1, 1), "regra": "livre",
		"desc": "Pra sentar no balcão e dar palpite na sinuca dos outros."},
	"prateleira": {"name": "Prateleira de Pinga", "price": 120, "size": Vector2i(2, 1), "regra": "parede",
		"desc": "Três tábuas e as garrafas que ninguém lembra quando abriu."},
	"tv_tubo": {"name": "TV de Tubo", "price": 150, "size": Vector2i(2, 1), "regra": "parede",
		"desc": "29 polegadas no rack de ferro. Passa o futebol de domingo."},
	"radiola": {"name": "Radiola", "price": 180, "size": Vector2i(2, 1), "regra": "parede",
		"desc": "Móvel de madeira com toca-discos. A música do bar passa a sair dela."},
}

static func info(id: String) -> Dictionary:
	return LIST[id]

## Desenha o móvel em parent, centrado na pegada, com o pé no chão (y = 0) e a frente para +z.
## A mesa de sinuca não desenha nada: quem desenha é o view.gd (ela é a mesa do jogo).
static func build(id: String, parent: Node3D) -> void:
	match id:
		"balcao_cimento":
			Toon.box(parent, Vector3(1.95, 1.0, 0.45), Vector3(0, 0.5, 0), Color("9a958c"))
			Toon.box(parent, Vector3(2.0, 0.06, 0.5), Vector3(0, 1.03, 0), Color("a4493d"), 0.008, 0.35)
		"freezer_velho":
			Toon.box(parent, Vector3(0.95, 0.82, 0.46), Vector3(0, 0.41, 0), Color("e6e0cf"), 0.01, 0.4)
			Toon.box(parent, Vector3(0.97, 0.05, 0.48), Vector3(0, 0.845, 0), Color("d4cdb8"), 0.008, 0.4)
			Toon.box(parent, Vector3(0.18, 0.04, 0.03), Vector3(0, 0.78, 0.24), Color("6c757d"), 0.004)
			Toon.box(parent, Vector3(0.22, 0.12, 0.005), Vector3(-0.3, 0.2, 0.232), Color("8a5a2b"), 0.0) # ferrugem
			var label := Label3D.new()
			label.text = "GELADA"
			label.font_size = 48
			label.pixel_size = 0.004
			label.modulate = Color("1f5a96")
			label.position = Vector3(0.12, 0.5, 0.235)
			parent.add_child(label)
		"engradado":
			for i in 2:
				var y := 0.15 + i * 0.3
				Toon.box(parent, Vector3(0.44, 0.28, 0.33), Vector3(0, y, 0), Color("c62a22") if i == 0 else Color("f2b51d"))
			for x in 4:
				for z in 3:
					Toon.cyl(parent, 0.025, 0.025, 0.05, Vector3(-0.15 + x * 0.1, 0.62, -0.1 + z * 0.1), Color("7f4f24"), 0.0, 0.2)
		"mesa_plastico":
			Toon.box(parent, Vector3(0.7, 0.04, 0.7), Vector3(0, 0.72, 0), Color("f2b51d"), 0.008, 0.5)
			for c in [Vector2(-0.3, -0.3), Vector2(0.3, -0.3), Vector2(-0.3, 0.3), Vector2(0.3, 0.3)]:
				Toon.cyl(parent, 0.025, 0.025, 0.7, Vector3(c.x, 0.35, c.y), Color("f2b51d"), 0.004)
			for dir in [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0)]:
				var chair := Node3D.new()
				chair.position = Vector3(dir.x * 0.45, 0, dir.y * 0.45)
				chair.rotation.y = atan2(dir.x, dir.y)
				parent.add_child(chair)
				Toon.box(chair, Vector3(0.36, 0.04, 0.34), Vector3(0, 0.44, 0), Color("e9e4d4"), 0.006)
				Toon.box(chair, Vector3(0.36, 0.38, 0.04), Vector3(0, 0.64, 0.17), Color("e9e4d4"), 0.006)
		"banqueta":
			Toon.cyl(parent, 0.18, 0.18, 0.06, Vector3(0, 0.72, 0), Color("c62a22"), 0.006, 0.4)
			Toon.cyl(parent, 0.03, 0.03, 0.7, Vector3(0, 0.35, 0), Color("6c757d"), 0.004, 0.3)
			Toon.cyl(parent, 0.16, 0.2, 0.03, Vector3(0, 0.015, 0), Color("6c757d"), 0.004, 0.3)
		"prateleira":
			for i in 3:
				Toon.box(parent, Vector3(0.95, 0.04, 0.3), Vector3(0, 0.9 + i * 0.4, -0.05), Color("7f4f24"))
				for b in 5:
					var glass: Color = [Color("2d6a4f"), Color("7f4f24"), Color("f2e6c9")][(b + i) % 3]
					Toon.cyl(parent, 0.035, 0.035, 0.26, Vector3(-0.36 + b * 0.18, 1.05 + i * 0.4, -0.05), glass, 0.003, 0.15)
		"radiola":
			# O bar.gd gira tudo do grupo "vinil" e faz pulsar o grupo "falantes" com a música.
			for x in [-0.38, 0.38]:
				Toon.cyl(parent, 0.025, 0.02, 0.2, Vector3(x, 0.1, 0), Color("4a2c14"), 0.003)
			Toon.box(parent, Vector3(0.95, 0.55, 0.42), Vector3(0, 0.47, 0), Color("7f4f24"))
			for x in [-0.25, 0.25]:
				var woofer := Node3D.new()
				woofer.position = Vector3(x, 0.47, 0.215)
				woofer.add_to_group("falantes")
				parent.add_child(woofer)
				Toon.box(woofer, Vector3(0.3, 0.38, 0.01), Vector3.ZERO, Color("c9b48a"), 0.0, 0.9)
			var vinyl := Node3D.new()
			vinyl.position = Vector3(0, 0.76, 0)
			vinyl.add_to_group("vinil")
			parent.add_child(vinyl)
			Toon.cyl(vinyl, 0.16, 0.16, 0.012, Vector3.ZERO, Color("1d1020"), 0.0, 0.3)
			Toon.cyl(vinyl, 0.05, 0.05, 0.014, Vector3.ZERO, Color("c62a22"), 0.0)
		"tv_tubo":
			Toon.box(parent, Vector3(0.6, 0.9, 0.42), Vector3(0, 0.45, 0), Color("4a4e57"), 0.006)
			Toon.box(parent, Vector3(0.72, 0.58, 0.46), Vector3(0, 1.19, -0.02), Color("2b2d31"))
			Toon.box(parent, Vector3(0.56, 0.42, 0.01), Vector3(0, 1.2, 0.21), Color("3d6b5a"), 0.0, 0.2)
