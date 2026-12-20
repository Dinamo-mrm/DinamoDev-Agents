extends Node2D

const TILE_W := 64.0
const TILE_H := 32.0
const MAP_W := 12
const MAP_H := 9
const MOVE_SPEED := 220.0

var player_grid := Vector2(5, 5)
var player_screen := Vector2.ZERO
var ore := 0
var gold := 0
var message := "Bienvenido a la Guild. Acércate al yacimiento y pulsa E."
var mine_stock := 12
var hud: Label
var hint: Label
var mine_grid := Vector2(8, 3)
var market_grid := Vector2(4, 5)

func _ready() -> void:
    player_screen = grid_to_screen(player_grid)
    _build_hud()
    queue_redraw()

func _build_hud() -> void:
    var panel := PanelContainer.new()
    panel.position = Vector2(18, 18)
    panel.custom_minimum_size = Vector2(340, 112)
    add_child(panel)

    var column := VBoxContainer.new()
    panel.add_child(column)

    var title := Label.new()
    title.text = "DINAMODEV GUILD  |  RANGO E"
    title.add_theme_font_size_override("font_size", 18)
    column.add_child(title)

    hud = Label.new()
    hud.text = "Mineral: 0   Oro: 0   Energía: 100"
    column.add_child(hud)

    hint = Label.new()
    hint.text = message
    hint.position = Vector2(18, 620)
    hint.add_theme_font_size_override("font_size", 16)
    add_child(hint)

func grid_to_screen(cell: Vector2) -> Vector2:
    var origin := Vector2(640, 300)
    return origin + Vector2((cell.x - cell.y) * TILE_W * 0.5, (cell.x + cell.y) * TILE_H * 0.5)

func _process(delta: float) -> void:
    var input_dir := Vector2.ZERO
    if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
        input_dir.x -= 1.0
    if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
        input_dir.x += 1.0
    if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
        input_dir.y -= 1.0
    if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
        input_dir.y += 1.0

    if input_dir != Vector2.ZERO:
        player_grid += input_dir.normalized() * (MOVE_SPEED * delta / 96.0)
        player_grid.x = clampf(player_grid.x, 0.0, MAP_W - 1.0)
        player_grid.y = clampf(player_grid.y, 0.0, MAP_H - 1.0)
        player_screen = grid_to_screen(player_grid)
        queue_redraw()


func _unhandled_key_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        if event.keycode == KEY_E:
            _try_mine()
        elif event.keycode == KEY_F:
            _sell_ore()

func _try_mine() -> void:
    if player_grid.distance_to(mine_grid) > 1.8:
        message = "Acércate al yacimiento azul para extraer mineral."
    elif mine_stock <= 0:
        message = "Yacimiento agotado. Explora otra zona."
    else:
        mine_stock -= 1
        ore += 1
        message = "¡Mineral extraído! Stock restante: %d" % mine_stock
    hud.text = "Mineral: %d   Oro: %d   Mina: %d" % [ore, gold, mine_stock]
    hint.text = message
    queue_redraw()

func _sell_ore() -> void:
    if player_grid.distance_to(market_grid) > 1.8:
        message = "Acércate al puesto del mercado y pulsa F para vender."
    elif ore <= 0:
        message = "No tienes mineral para vender."
    else:
        var sold := mini(5, ore)
        ore -= sold
        gold += sold * 3
        message = "Venta completada: %d mineral por %d oro demo." % [sold, sold * 3]
    hud.text = "Mineral: %d   Oro demo: %d   Mina: %d" % [ore, gold, mine_stock]
    hint.text = message
    queue_redraw()

func _draw() -> void:
    # Isometric grass tiles.
    for x in range(MAP_W):
        for y in range(MAP_H):
            var p := grid_to_screen(Vector2(x, y))
            var points := PackedVector2Array([
                p + Vector2(0, -TILE_H * 0.5),
                p + Vector2(TILE_W * 0.5, 0),
                p + Vector2(0, TILE_H * 0.5),
                p + Vector2(-TILE_W * 0.5, 0)
            ])
            draw_colored_polygon(points, Color(0.16, 0.29, 0.22) if (x + y) % 2 == 0 else Color(0.19, 0.33, 0.24))
            draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[3], points[0]]), Color(0.32, 0.46, 0.32, 0.8), 1.0)

    # Guild hall.
    var hall := grid_to_screen(Vector2(4, 2))
    draw_rect(Rect2(hall + Vector2(-68, -55), Vector2(136, 74)), Color(0.31, 0.30, 0.28))
    draw_rect(Rect2(hall + Vector2(-60, -48), Vector2(120, 60)), Color(0.48, 0.43, 0.34))
    draw_string(ThemeDB.fallback_font, hall + Vector2(-45, -62), "GUILD HALL", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 0.88, 0.63))

    # Mine node.
    var mine := grid_to_screen(mine_grid)
    draw_circle(mine + Vector2(0, -8), 17, Color(0.12, 0.68, 0.86))
    draw_circle(mine + Vector2(-8, -12), 6, Color(0.68, 0.93, 1.0))
    draw_string(ThemeDB.fallback_font, mine + Vector2(-34, -32), "ORE VEIN", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.75, 0.94, 1.0))

    # Internal market stall.
    var market := grid_to_screen(market_grid)
    draw_rect(Rect2(market + Vector2(-22, -24), Vector2(44, 28)), Color(0.48, 0.28, 0.16))
    draw_rect(Rect2(market + Vector2(-27, -30), Vector2(54, 8)), Color(0.78, 0.61, 0.32))
    draw_string(ThemeDB.fallback_font, market + Vector2(-30, -38), "MARKET [F]", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 0.88, 0.63))

    # Player.
    draw_colored_polygon(PackedVector2Array([
        player_screen + Vector2(0, -24),
        player_screen + Vector2(13, -5),
        player_screen + Vector2(0, 10),
        player_screen + Vector2(-13, -5)
    ]), Color(0.94, 0.76, 0.34))
    draw_circle(player_screen + Vector2(0, -25), 7, Color(0.95, 0.84, 0.67))
