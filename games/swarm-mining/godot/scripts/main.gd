extends Node2D

const TILE_W := 48.0
const TILE_H := 24.0
const MAP_W := 22
const MAP_H := 18
const MOVE_SPEED := 210.0

var player_grid := Vector2(10, 12)
var player_screen := Vector2.ZERO
var stone := 0
var iron := 0
var crystal := 0
var energy := 100
var status_text := "Explora la isla. Acércate a un nodo y pulsa E para excavar."
var nodes: Array[Dictionary] = []

var hud: Label
var resources_label: Label
var status_label: Label

func _ready() -> void:
	nodes = [
		{"cell": Vector2(7, 7), "kind": "stone", "amount": 12},
		{"cell": Vector2(13, 6), "kind": "iron", "amount": 8},
		{"cell": Vector2(16, 10), "kind": "crystal", "amount": 4},
		{"cell": Vector2(5, 13), "kind": "stone", "amount": 10}
	]
	_build_hud()
	player_screen = _grid_to_screen(player_grid)
	queue_redraw()

func _process(delta: float) -> void:
	var input_dir := Vector2.ZERO
	input_dir.x = Input.get_action_strength("ui_right") - Input.get_action_strength("ui_left")
	input_dir.y = Input.get_action_strength("ui_down") - Input.get_action_strength("ui_up")
	if input_dir.length() > 0.0:
		var iso_dir := Vector2(input_dir.x - input_dir.y, (input_dir.x + input_dir.y) * 0.5)
		player_screen += iso_dir.normalized() * MOVE_SPEED * delta
		player_grid = _screen_to_grid(player_screen)
		queue_redraw()
	_update_hud()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_E:
			_excavate_nearest_node()

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var panel := PanelContainer.new()
	panel.position = Vector2(18, 18)
	panel.custom_minimum_size = Vector2(350, 112)
	layer.add_child(panel)

	var box := VBoxContainer.new()
	panel.add_child(box)

	hud = Label.new()
	hud.text = "DINAMODEV  /  SWARM MINING"
	hud.add_theme_font_size_override("font_size", 18)
	box.add_child(hud)

	resources_label = Label.new()
	box.add_child(resources_label)

	status_label = Label.new()
	status_label.position = Vector2(18, 145)
	status_label.text = status_text
	layer.add_child(status_label)

	var controls := Label.new()
	controls.position = Vector2(18, 174)
	controls.text = "Mover: flechas  |  Excavar: E  |  Módulo 1 · Mina E"
	layer.add_child(controls)

func _draw() -> void:
	_draw_ground()
	_draw_fortress()
	_draw_mining_nodes()
	draw_circle(player_screen, 9.0, Color("#f4d35e"))
	draw_arc(player_screen, 12.0, 0.0, TAU, 24, Color("#17212b"), 2.0)

func _draw_ground() -> void:
	for y in range(MAP_H):
		for x in range(MAP_W):
			var cell := Vector2(x, y)
			var p := _grid_to_screen(cell)
			var color := Color("#527b55")
			if x < 2 or x > MAP_W - 3 or y < 2 or y > MAP_H - 3:
				color = Color("#277f91")
			elif x > 5 and x < 17 and y > 4 and y < 14:
				color = Color("#a69a78")
			if (x + y) % 2 == 0 and color == Color("#527b55"):
				color = Color("#5c865c")
			_draw_diamond(p, color)

func _draw_fortress() -> void:
	# Central courtyard and surrounding stone guild rooms.
	for y in range(5, 12):
		for x in range(6, 16):
			var p := _grid_to_screen(Vector2(x, y))
			_draw_diamond(p, Color("#b7aa91"))
	# Inner keep walls.
	for x in range(6, 16):
		_draw_diamond(_grid_to_screen(Vector2(x, 5)), Color("#77766f"))
		_draw_diamond(_grid_to_screen(Vector2(x, 11)), Color("#77766f"))
	for y in range(5, 12):
		_draw_diamond(_grid_to_screen(Vector2(6, y)), Color("#77766f"))
		_draw_diamond(_grid_to_screen(Vector2(15, y)), Color("#77766f"))
	# Guild hall.
	_draw_diamond(_grid_to_screen(Vector2(10, 8)), Color("#557d68"))
	# Bridge toward the south gate.
	for y in range(14, 18):
		_draw_diamond(_grid_to_screen(Vector2(10, y)), Color("#98734f"))

func _draw_mining_nodes() -> void:
	for node in nodes:
		if int(node.amount) <= 0:
			continue
		var p := _grid_to_screen(node.cell)
		var color := Color("#a5a9ad")
		match node.kind:
			"iron":
				color = Color("#b47b54")
			"crystal":
				color = Color("#79d8e8")
		draw_circle(p, 7.0, color)
		draw_arc(p, 10.0, 0.0, TAU, 20, Color("#263238"), 1.5)

func _draw_diamond(center: Vector2, color: Color) -> void:
	var points := PackedVector2Array([
		center + Vector2(0, -TILE_H * 0.5),
		center + Vector2(TILE_W * 0.5, 0),
		center + Vector2(0, TILE_H * 0.5),
		center + Vector2(-TILE_W * 0.5, 0)
	])
	draw_colored_polygon(points, color)
	draw_polyline(PackedVector2Array([
		points[0], points[1], points[2], points[3], points[0]
	]), Color(0, 0, 0, 0.13), 1.0)

func _grid_to_screen(cell: Vector2) -> Vector2:
	var origin := Vector2(get_viewport_rect().size.x * 0.5, 245.0)
	return origin + Vector2((cell.x - cell.y) * TILE_W * 0.5, (cell.x + cell.y) * TILE_H * 0.5)

func _screen_to_grid(pos: Vector2) -> Vector2:
	var origin := Vector2(get_viewport_rect().size.x * 0.5, 245.0)
	var local := pos - origin
	var gx := local.x / TILE_W + local.y / TILE_H
	var gy := local.y / TILE_H - local.x / TILE_W
	return Vector2(round(gx), round(gy))

func _excavate_nearest_node() -> void:
	if energy < 5:
		status_text = "Energía insuficiente. Descansa o mejora el equipo."
		return
	var nearest_index := -1
	var nearest_distance := 999999.0
	for i in range(nodes.size()):
		if int(nodes[i].amount) <= 0:
			continue
		var distance := player_grid.distance_to(nodes[i].cell)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest_index = i
	if nearest_index == -1 or nearest_distance > 2.5:
		status_text = "No hay yacimiento cercano. Busca los nodos minerales."
		return

	var node: Dictionary = nodes[nearest_index]
	node.amount = int(node.amount) - 1
	nodes[nearest_index] = node
	energy -= 5
	match node.kind:
		"stone":
			stone += 1
		"iron":
			iron += 1
		"crystal":
			crystal += 1
	status_text = "Extracción completada: +1 " + str(node.kind) + ". Recurso local de prueba."
	queue_redraw()
	_update_hud()

func _update_hud() -> void:
	if is_instance_valid(resources_label):
		resources_label.text = "Piedra: %d   Hierro: %d   Cristal: %d   Energía: %d" % [stone, iron, crystal, energy]
	if is_instance_valid(status_label):
		status_label.text = status_text
