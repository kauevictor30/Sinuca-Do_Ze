extends RefCounted
## Malhas feitas no código que o Godot não tem pronto.
##
## rounded_box: caixa com quinas arredondadas. A ideia é simples: cada face é uma grade cujas
## linhas se concentram perto das bordas; depois cada vértice é "puxado" para a superfície de
## uma caixa menor inflada por uma esfera de raio r (o ponto mais perto na caixa interna + r na
## direção do vértice). O resultado tem sombreado liso nas quinas, e é a quina que pega luz:
## é ela que dá volume (caixa de quina viva fica chapada, desenho de papel).

static var _cache := {}

## size = tamanho total; radius = raio das quinas; seg = fatias em cada quina (4 já fica liso).
static func rounded_box(size: Vector3, radius: float, seg := 4) -> ArrayMesh:
	var key := "%s|%.4f|%d" % [size, radius, seg]
	if _cache.has(key):
		return _cache[key]
	var h := size * 0.5
	var r := minf(radius, minf(h.x, minf(h.y, h.z)) * 0.999)
	var inner := h - Vector3.ONE * r
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Para cada face: eixo normal (n), sinal, e os dois eixos da grade (u, v) em ordem que deixa
	# o triângulo virado para fora.
	var faces := [[0, 1.0, 2, 1], [0, -1.0, 1, 2], [1, 1.0, 0, 2], [1, -1.0, 2, 0], [2, 1.0, 1, 0], [2, -1.0, 0, 1]]
	for f in faces:
		var n: int = f[0]
		var sgn: float = f[1]
		var ua: int = f[2]
		var va: int = f[3]
		var us := _samples(h[ua], inner[ua], r, seg)
		var vs := _samples(h[va], inner[va], r, seg)
		var grid := []
		for i in us.size():
			var row := []
			for j in vs.size():
				var p := Vector3.ZERO
				p[n] = h[n] * sgn
				p[ua] = us[i]
				p[va] = vs[j]
				var q := p.clamp(-inner, inner)
				var d := p - q
				var normal := d.normalized() if d.length() > 0.00001 else Vector3.ZERO
				if normal == Vector3.ZERO:
					normal[n] = sgn
				row.append([q + normal * r, normal, Vector2(us[i] / size[ua] + 0.5, vs[j] / size[va] + 0.5)])
			grid.append(row)
		for i in us.size() - 1:
			for j in vs.size() - 1:
				var a = grid[i][j]
				var b = grid[i + 1][j]
				var c = grid[i + 1][j + 1]
				var d2 = grid[i][j + 1]
				for v in [a, b, c, a, c, d2]:
					st.set_normal(v[1])
					st.set_uv(v[2])
					st.add_vertex(v[0])
	st.generate_tangents()
	var mesh := st.commit()
	_cache[key] = mesh
	return mesh

## Coordenadas de um eixo da face: densas nas duas quinas (curva) e uma faixa reta no meio.
static func _samples(half: float, inner: float, r: float, seg: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for k in seg + 1:
		out.append(-inner - r * cos(PI * 0.5 * k / seg))
	for k in seg + 1:
		out.append(inner + r * sin(PI * 0.5 * k / seg))
	return out

## Tronco de pirâmide: caixa com o topo (top, em x e z) de um tamanho e a base (bottom) de outro,
## centrada na origem. Faces chapadas (cada uma com a sua normal): é o corpo inclinado da mesa
## de bar e os pés em trapézio.
static func frustum(top: Vector2, bottom: Vector2, height: float) -> ArrayMesh:
	var key := "frustum|%s|%s|%.4f" % [top, bottom, height]
	if _cache.has(key):
		return _cache[key]
	var y := height * 0.5
	var t := top * 0.5
	var b := bottom * 0.5
	# Cantos em volta (vistos de cima, sentido horário olhando para baixo): topo e base.
	var up := [Vector3(-t.x, y, -t.y), Vector3(t.x, y, -t.y), Vector3(t.x, y, t.y), Vector3(-t.x, y, t.y)]
	var down := [Vector3(-b.x, -y, -b.y), Vector3(b.x, -y, -b.y), Vector3(b.x, -y, b.y), Vector3(-b.x, -y, b.y)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quads := [[up[0], up[1], up[2], up[3]], [down[3], down[2], down[1], down[0]]]
	for i in 4:
		var j := (i + 1) % 4
		quads.append([up[j], up[i], down[i], down[j]])
	for q in quads:
		var normal: Vector3 = (q[2] - q[0]).cross(q[1] - q[0]).normalized()
		var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_normal(normal)
			st.set_uv(uvs[k])
			st.add_vertex(q[k])
	st.generate_tangents()
	var mesh := st.commit()
	_cache[key] = mesh
	return mesh
