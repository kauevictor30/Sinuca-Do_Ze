extends Node3D
## Desenha as armadilhas da mesa (a física fica em physics.gd: table.traps).
## Cada "aparencia" do ArmadilhaDados vira um bonequinho aqui. Para criar uma nova:
## acrescente o nome no @export_enum de scripts/dados/armadilha_dados.gd e um caso em _make().

const Table := preload("res://scripts/physics.gd")
const Toon := preload("res://scripts/toon.gd")

var _nodes: Array[Node3D] = [] ## Mesmo índice de table.traps.
var _covers: Array[Node3D] = [] ## Cartola/coroa em cima das caçapas tampadas.
var _time := 0.0

## Monta uma peça para cada armadilha da mesa (chamado ao montar as bolas).
func build(table: Table) -> void:
	for n in _nodes + _covers:
		n.queue_free()
	_nodes.clear()
	_covers.clear()
	for t in table.traps:
		var node := Node3D.new()
		node.position = Vector3(t.pos.x, 0.0, t.pos.y)
		node.rotation.y = randf() * TAU
		add_child(node)
		_make(node, t.look, t.r)
		_nodes.append(node)

## Por quadro: o bicho anda (e vira para onde vai), a bombinha some quando estoura, a cratera gira.
func sync(table: Table, delta: float) -> void:
	_time += delta
	for i in mini(_nodes.size(), table.traps.size()):
		var t: Dictionary = table.traps[i]
		var node := _nodes[i]
		node.visible = t.alive
		if t.kind == Table.Trap.CRITTER:
			var moving: bool = t.vel.length() > 0.01
			node.position = Vector3(t.pos.x, 0.0, t.pos.y)
			if moving: # caranguejo anda de lado: o corpo fica atravessado no caminho
				node.rotation.y = lerp_angle(node.rotation.y, atan2(t.vel.x, t.vel.y) + PI * 0.5, 0.3)
			var legs := node.get_node_or_null("Pernas")
			if legs:
				legs.rotation.z = sin(_time * 30.0) * (0.25 if moving else 0.03)
		elif t.kind == Table.Trap.PORTAL:
			var swirl := node.get_node_or_null("Redemoinho")
			if swirl:
				swirl.rotation.y = _time * 2.5
		elif t.kind == Table.Trap.BOMB:
			var spark := node.get_node_or_null("Faisca")
			if spark:
				spark.scale = Vector3.ONE * (0.7 + 0.5 * absf(sin(_time * 17.0)))

## Chapéu em cima das caçapas tampadas (table.closed). Ele cai de cima, com um quiquinho.
func cover(table: Table, look: String) -> void:
	for n in _covers:
		n.queue_free()
	_covers.clear()
	var all := table.pockets()
	for i in table.closed:
		var p: Vector2 = all[i]
		var hat := Node3D.new()
		hat.position = Vector3(p.x, 0.5, p.y)
		add_child(hat)
		if look == "coroa":
			Toon.cyl(hat, 0.07, 0.07, 0.05, Vector3(0, 0.025, 0), Color("ffc300"), 0.3)
			for k in 6:
				var a := TAU * k / 6.0
				Toon.cyl(hat, 0.0, 0.018, 0.045, Vector3(cos(a) * 0.062, 0.07, sin(a) * 0.062), Color("ffc300"), 0.3)
				Toon.add(hat, _ball(0.009), Color("ef233c"), Vector3(cos(a) * 0.072, 0.025, sin(a) * 0.072))
		else: # cartola preta com fita vermelha
			Toon.cyl(hat, 0.1, 0.1, 0.012, Vector3(0, 0.006, 0), Color("1d1020"))
			Toon.cyl(hat, 0.062, 0.062, 0.13, Vector3(0, 0.07, 0), Color("1d1020"))
			Toon.cyl(hat, 0.063, 0.063, 0.025, Vector3(0, 0.025, 0), Color("9b2226"))
		var tw := create_tween()
		tw.tween_property(hat, "position:y", 0.0, 0.35).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		_covers.append(hat)

## Leva um "tranco" quando a bola bate (o copo balança, o caranguejo pula).
func bump(table: Table, pos: Vector2) -> void:
	for i in mini(_nodes.size(), table.traps.size()):
		if table.traps[i].pos.distance_to(pos) < table.traps[i].r + 0.02:
			var node := _nodes[i]
			var tw := create_tween()
			tw.tween_property(node, "scale", Vector3(1.15, 0.85, 1.15), 0.05)
			tw.tween_property(node, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _make(node: Node3D, look: String, r: float) -> void:
	match look:
		"copo": # copo americano com cerveja e colarinho
			var glass := Toon.cyl(node, r, r * 0.82, 0.095, Vector3(0, 0.0475, 0), Color("e8f4f8"), 0.15)
			glass.transparency = 0.55
			Toon.cyl(node, r * 0.9, r * 0.75, 0.07, Vector3(0, 0.037, 0), Color("f4a20c"), 0.3)
			Toon.cyl(node, r * 0.92, r * 0.92, 0.016, Vector3(0, 0.078, 0), Color("fffbea"))
		"garrafa": # garrafa de quentão (vidro marrom, rolha)
			Toon.cyl(node, r, r, 0.1, Vector3(0, 0.05, 0), Color("5a2d0c"), 0.2)
			Toon.cyl(node, r * 0.4, r * 0.9, 0.04, Vector3(0, 0.12, 0), Color("5a2d0c"), 0.2)
			Toon.cyl(node, r * 0.35, r * 0.35, 0.03, Vector3(0, 0.155, 0), Color("c8a165"))
			Toon.cyl(node, r * 1.01, r * 1.01, 0.035, Vector3(0, 0.05, 0), Color("fff3c4")) # rótulo
		"balde": # baldinho de praia com areia
			Toon.cyl(node, r, r * 0.8, 0.07, Vector3(0, 0.035, 0), Color("ef233c"))
			Toon.cyl(node, r * 0.95, r * 0.95, 0.008, Vector3(0, 0.066, 0), Color("f2cc8f"))
			var handle := MeshInstance3D.new()
			var ring := TorusMesh.new()
			ring.inner_radius = r * 0.92
			ring.outer_radius = r * 1.0
			handle.mesh = ring
			handle.material_override = Toon.material(Color("ffd60a"))
			handle.position.y = 0.07
			handle.rotation.x = PI * 0.5
			node.add_child(handle)
		"pedra": # pedra lunar torta
			var rock := Toon.add(node, _ball(r), Color("8d99ae"), Vector3(0, r * 0.55, 0), 0.9)
			rock.scale = Vector3(1.0, 0.75, 0.85)
			Toon.add(node, _ball(r * 0.35), Color("6c7689"), Vector3(r * 0.4, r * 0.9, r * 0.3), 0.9)
		"bombinha": # bombinha junina: canudo vermelho, pavio e faísca
			Toon.cyl(node, r * 0.55, r * 0.55, 0.06, Vector3(0, 0.03, 0), Color("d62828"))
			Toon.cyl(node, r * 0.57, r * 0.57, 0.012, Vector3(0, 0.045, 0), Color("fcbf49"))
			Toon.cyl(node, 0.003, 0.003, 0.03, Vector3(0, 0.075, 0), Color("3d2b1f"))
			var spark := Toon.add(node, _ball(0.012), Color.BLACK, Vector3(0, 0.092, 0))
			spark.name = "Faisca"
			spark.material_override = Toon.glow(Color("ffb703"), 4.0)
		"caranguejo": # corpo, olhinhos, garras e perninhas que mexem
			var body := Toon.add(node, _ball(r), Color("e85d04"), Vector3(0, r * 0.55, 0))
			body.scale = Vector3(1.0, 0.55, 0.75)
			for s in [-1.0, 1.0]:
				Toon.cyl(node, 0.003, 0.003, 0.03, Vector3(s * r * 0.3, r * 0.95, r * 0.45), Color("e85d04"))
				Toon.add(node, _ball(0.009), Color.WHITE, Vector3(s * r * 0.3, r * 1.15, r * 0.45))
				Toon.add(node, _ball(0.004), Color("1d1020"), Vector3(s * r * 0.3, r * 1.17, r * 0.45 + 0.007))
				var claw := Toon.add(node, _ball(r * 0.38), Color("dc2f02"), Vector3(s * r * 1.05, r * 0.5, r * 0.6))
				claw.scale = Vector3(0.8, 0.6, 1.1)
			var legs := Node3D.new()
			legs.name = "Pernas"
			node.add_child(legs)
			for s in [-1.0, 1.0]:
				for k in 3:
					var leg := Toon.box(legs, Vector3(r * 0.7, 0.005, 0.006), Vector3(s * r * 1.0, r * 0.25, (k - 1) * r * 0.35), Color("dc2f02"))
					leg.rotation.z = s * 0.5
		"cratera": # buraco com brilho roxo girando (entra numa, sai na outra)
			var rim := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = r * 0.8
			torus.outer_radius = r * 1.05
			rim.mesh = torus
			rim.material_override = Toon.material(Color("5c677d"))
			rim.position.y = 0.004
			rim.scale = Vector3(1, 0.5, 1)
			node.add_child(rim)
			var swirl := Node3D.new()
			swirl.name = "Redemoinho"
			node.add_child(swirl)
			var disc := Toon.cyl(swirl, r * 0.82, r * 0.82, 0.002, Vector3(0, 0.003, 0), Color.BLACK)
			disc.material_override = Toon.glow(Color("7b2cbf"), 1.6)
			for k in 3:
				var arm := Toon.box(swirl, Vector3(r * 0.75, 0.002, 0.008), Vector3.ZERO, Color.WHITE)
				arm.material_override = Toon.glow(Color("e0aaff"), 2.0)
				arm.position = Vector3(0, 0.005, 0)
				arm.rotation.y = k * TAU / 3.0
		"croche": # paninho de crochê da vó: renda branca em anéis, com furinhos
			for ring in 3:
				var rr := r * (0.35 + ring * 0.32)
				var lace := MeshInstance3D.new()
				var torus := TorusMesh.new()
				torus.inner_radius = rr - 0.012
				torus.outer_radius = rr
				lace.mesh = torus
				lace.material_override = Toon.material(Color("fbf3e4"), 0.95)
				lace.scale = Vector3(1, 0.12, 1)
				lace.position.y = 0.002
				node.add_child(lace)
			for k in 12: # biquinhos na borda
				var a := TAU * k / 12.0
				Toon.cyl(node, 0.012, 0.012, 0.002, Vector3(cos(a) * r, 0.002, sin(a) * r), Color("fbf3e4"), 0.95)
			Toon.cyl(node, r * 0.2, r * 0.2, 0.002, Vector3(0, 0.002, 0), Color("fbf3e4"), 0.95)
		_: # zonas que freiam: poça de cerveja, areia, lama (manchas achatadas no pano)
			var colors := {"poca": Color("b8741a"), "areia": Color("cdb48a"), "lama": Color("5e3b1f")}
			var color: Color = colors.get(look, Color("e09f3e"))
			for k in 4:
				var a := k * 1.7
				var off := Vector3(cos(a), 0, sin(a)) * r * (0.0 if k == 0 else 0.45)
				var size := r * (1.0 if k == 0 else 0.55)
				var blob := Toon.cyl(node, size, size, 0.003 if look != "areia" else 0.012, off + Vector3(0, 0.002, 0), color, 0.15 if look == "poca" else 0.9)
				blob.scale = Vector3(1.0, 1.0, 0.75)
				if look == "poca":
					blob.transparency = 0.5

func _ball(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 16
	m.rings = 8
	return m
