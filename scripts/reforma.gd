extends Node3D
## Modo Reforma: o salão do bar do Zé visto de cima, com a grade no chão.
## Tocar num móvel e arrastar move; os botões giram, vendem, compram móveis e ampliam o salão.
## As regras (onde cabe o quê) são do salao.gd e o desenho do salão é do salao_3d.gd (dentro do bar);
## aqui só ficam a grade, as marcações, o toque e a carteira.

signal closed

const Salao := preload("res://scripts/salao.gd")
const Moveis := preload("res://scripts/moveis.gd")
const Kit := preload("res://scripts/ui_kit.gd")
const View := preload("res://scripts/view.gd")
const Economy := preload("res://scripts/economy.gd")
const Worlds := preload("res://scripts/worlds.gd")
const Salao3D := preload("res://scripts/salao_3d.gd")
const OK_COLOR := Color(0.3, 0.85, 0.4, 0.45)
const BAD_COLOR := Color(0.95, 0.25, 0.2, 0.5)

var view: View
var wallet: Economy
var hud ## hud.gd: janelas de compra e de ampliar.
var active := false
var room3d: Salao3D ## O salão do bar (view.bar.salao).
var salao: Salao ## A planta dele.

var _overlay: Node3D ## Grade, espaço do taco e pegada: só aparecem na reforma.
var _grid: MeshInstance3D
var _zone: MeshInstance3D ## Espaço do taco em volta da mesa.
var _marker: MeshInstance3D ## Pegada do móvel escolhido (verde cabe, vermelho não).
var _selected := -1
var _dragging := false
var _grab := Vector2i.ZERO ## Célula tocada menos a célula do móvel: ele não pula para o dedo.
var _drop := Vector2i.ZERO ## Onde o móvel cairia se soltasse agora.
var _ui: Control
var _info: Label
var _hint: Label

func _ready() -> void:
	room3d = view.bar.salao
	salao = room3d.planta
	_overlay = Node3D.new()
	room3d.room.add_child(_overlay)
	_grid = MeshInstance3D.new()
	_grid.material_override = _overlay_material(Color(1, 0.95, 0.8, 0.35))
	_overlay.add_child(_grid)
	_zone = _flat_quad(Color(1.0, 0.85, 0.3, 0.18), 0.01)
	_marker = _flat_quad(OK_COLOR, 0.012)
	_overlay.visible = false
	_build_ui()

# ---------- Abrir e fechar ----------

func open() -> void:
	active = true
	_ui.visible = true
	_overlay.visible = true
	_selected = -1
	_dragging = false
	_refresh()
	view.framing = true
	_say("Toque num móvel e arraste. A mesa precisa de 1 metro livre em volta.")

func close() -> void:
	active = false
	_ui.visible = false
	_overlay.visible = false
	view.framing = false
	salao.save()
	closed.emit()

# ---------- Desenho ----------

## Remonta o salão (comprou, vendeu, ampliou) e as marcações.
func _rebuild() -> void:
	room3d.rebuild()
	_refresh()

## Depois de mover ou girar: móveis no lugar, grade, espaço do taco, pegada e câmera.
func _refresh() -> void:
	room3d.place()
	_grid.mesh = _grid_lines(salao.size())
	_cover(_zone, salao.rect(salao.items[salao.table_index()]).grow(Salao.CLEARANCE))
	_update_marker()
	_frame_camera()

## Câmera de maquete: alta, um pouco inclinada, enquadrando o salão inteiro (acima do teto,
## que só tem a face de baixo e some visto de cima).
func _frame_camera() -> void:
	var side := salao.size() * Salao.CELL
	var center := Vector3(side * 0.5, 0, side * 0.5)
	var eye := center + Vector3(0, side * 1.15 + 1.0, side * 0.45)
	view.frame = room3d.room.global_transform * Transform3D(Basis.looking_at(center - eye, Vector3.UP), eye)

func _update_marker() -> void:
	_marker.visible = _selected >= 0
	if _selected < 0:
		return
	var item: Dictionary = salao.items[_selected]
	var cell: Vector2i = _drop if _dragging else item.cell
	_cover(_marker, Rect2i(cell, Salao.footprint(item.id, item.rot)))
	var fits := salao.check(item.id, cell, item.rot, _selected) == ""
	(_marker.material_override as StandardMaterial3D).albedo_color = OK_COLOR if fits else BAD_COLOR

## Estica um quadrado deitado no chão para cobrir as células de r.
func _cover(quad: MeshInstance3D, r: Rect2i) -> void:
	var size := Vector2(r.size) * Salao.CELL
	var c := Vector2(r.position) * Salao.CELL + size * 0.5
	quad.scale = Vector3(size.x, 1, size.y)
	quad.position = Vector3(c.x, quad.position.y, c.y)

func _overlay_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	return mat

func _flat_quad(color: Color, height: float) -> MeshInstance3D:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _overlay_material(color)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position.y = height # um por cima do outro, sem piscar
	_overlay.add_child(node)
	return node

func _grid_lines(cells: int) -> ImmediateMesh:
	var mesh := ImmediateMesh.new()
	var side := cells * Salao.CELL
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for k in cells + 1:
		var d := k * Salao.CELL
		for p in [Vector3(d, 0.005, 0), Vector3(d, 0.005, side), Vector3(0, 0.005, d), Vector3(side, 0.005, d)]:
			mesh.surface_add_vertex(p)
	mesh.surface_end()
	return mesh

# ---------- Toque e mouse ----------

func _unhandled_input(event: InputEvent) -> void:
	if not active or hud.is_open():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_R:
				_rotate()
			KEY_DELETE, KEY_BACKSPACE:
				_sell()
			KEY_ESCAPE:
				close()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var cell := _cell_at(event.position)
		if event.pressed:
			_selected = salao.item_at(cell)
			_dragging = _selected >= 0
			if _dragging:
				_grab = cell - salao.items[_selected].cell
				_drop = salao.items[_selected].cell
			_show_selected()
		elif _dragging:
			_dragging = false
			var why := salao.move(_selected, _drop)
			if why != "":
				_say(why)
				view.sfx.play("clink", 0.5)
			_refresh()
	elif event is InputEventMouseMotion and _dragging:
		var drop := _cell_at(event.position) - _grab
		if drop != _drop:
			_drop = drop
			if salao.items[_selected].id != "mesa_sinuca": # a mesa só "anda" ao soltar (é o salão que anda)
				room3d.put(_selected, _drop)
			_update_marker()

## Célula da grade embaixo de um ponto da tela: o raio da câmera cortando o chão.
func _cell_at(screen: Vector2) -> Vector2i:
	var cam := view.camera
	var from := cam.project_ray_origin(screen)
	var dir := cam.project_ray_normal(screen)
	if absf(dir.y) < 0.0001:
		return Vector2i(-1, -1)
	var hit := from + dir * ((Worlds.FLOOR_Y - from.y) / dir.y)
	var local := room3d.room.global_transform.affine_inverse() * hit
	return Vector2i(floori(local.x / Salao.CELL), floori(local.z / Salao.CELL))

# ---------- Ações ----------

func _show_selected() -> void:
	_update_marker()
	if _selected < 0:
		_say("Toque num móvel e arraste.")
		return
	var info := Moveis.info(salao.items[_selected].id)
	_say("%s: %s" % [info.name, info.desc])

func _rotate() -> void:
	if _selected < 0:
		_say("Escolha um móvel pra girar.")
		return
	var why := salao.rotate(_selected)
	_say(why if why != "" else "Girou.")
	_refresh()

func _sell() -> void:
	if _selected < 0:
		_say("Escolha um móvel pra vender.")
		return
	var info := Moveis.info(salao.items[_selected].id)
	if info.get("fixo", false):
		_say("%s não sai daqui." % info.name)
		return
	var refund: int = info.price / 2
	wallet.money += refund
	wallet.save()
	salao.remove(_selected)
	_selected = -1
	salao.save()
	_rebuild()
	_say("Vendeu %s por R$ %d." % [info.name, refund])

func _shop() -> void:
	var options := []
	for id in Moveis.LIST:
		var info: Dictionary = Moveis.LIST[id]
		if info.get("fixo", false):
			continue
		var color := Kit.YELLOW if wallet.money >= info.price else Kit.GRAY
		options.append(["%s  R$ %d" % [info.name, info.price], _buy.bind(id), color])
	options.append(["Voltar", hud.close])
	hud.dialog("O QUE O BAR PRECISA?\nVocê tem R$ %d" % wallet.money, options)

func _buy(id: String) -> void:
	hud.close()
	var info := Moveis.info(id)
	if wallet.money < info.price:
		_say("Tá liso: %s custa R$ %d." % [info.name, info.price])
		return
	var i := salao.add(id)
	if i < 0:
		_say("Não cabe %s. Amplie o salão." % info.name)
		return
	wallet.money -= info.price
	wallet.save()
	salao.save()
	_selected = i
	_rebuild()
	_say("Chegou %s! Arraste pro lugar." % info.name)

func _expand() -> void:
	if not salao.can_expand():
		_say("O salão já está no tamanho máximo.")
		return
	var price := salao.expand_price()
	var next: float = Salao.SIZES[salao.level + 1] * Salao.CELL
	hud.dialog("AMPLIAR O SALÃO?\n%d x %d metros por R$ %d\nVocê tem R$ %d" % [next, next, price, wallet.money], [
		["Quebrar a parede!", _do_expand, Kit.FELT if wallet.money >= price else Kit.GRAY],
		["Voltar", hud.close],
	])

func _do_expand() -> void:
	hud.close()
	var price := salao.expand_price()
	if wallet.money < price:
		_say("Falta dinheiro: ganhe umas partidas primeiro.")
		return
	wallet.money -= price
	wallet.save()
	salao.expand()
	salao.save()
	_selected = -1
	_rebuild()
	_say("Salão ampliado! Agora cabe mais coisa.")

# ---------- Tela ----------

func _say(text: String) -> void:
	_hint.text = text
	_info.text = "R$ %d   •   Salão %d x %d m" % [wallet.money, salao.size() / 2, salao.size() / 2]

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_ui)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	_ui.add_child(margin)
	var column := Kit.vbox(margin, 8)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info = Kit.text(column, "", 30, Kit.LIGHT, true, 8)
	_hint = Kit.text(column, "", 22, Kit.LIGHT, false, 6)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Kit.spacer(column).mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := Kit.hbox(column, 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE # só os botões seguram o toque; o resto vai pro salão
	Kit.button(row, "Comprar", _shop, Kit.YELLOW)
	Kit.button(row, "Girar", _rotate, Kit.CREAM)
	Kit.button(row, "Vender", _sell, Kit.ORANGE)
	Kit.button(row, "Ampliar", _expand, Kit.FELT)
	Kit.button(row, "Pronto", close, Kit.RED)
	_ui.visible = false
