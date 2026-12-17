extends Node2D

const TILE: int = 40
const COLS: int = 30
const ROWS: int = 15
const FIELD_X: int = 40
const FIELD_Y: int = 42
const FLOOR: int = 14
const LEVEL_COUNT: int = 10

# One distinct palette and title for each hand-built stage.
const BIOME_COLORS: Array[Color] = [
    Color(0.62, 0.84, 1.0),   # Ice mines
    Color(0.48, 0.82, 0.48),  # Lost temple
    Color(0.78, 0.52, 1.0),   # Violet abyss
    Color(0.68, 0.72, 0.76),  # Abandoned factory
    Color(0.94, 0.72, 0.42),  # Sand catacombs
    Color(0.30, 0.78, 0.86),  # Sunken city
    Color(1.0, 0.38, 0.18),   # Fire dungeon
    Color(0.38, 0.62, 1.0),   # Space station
    Color(1.0, 0.82, 0.30),   # Golden palace
    Color(1.0, 0.62, 0.34)    # Copper caves
]
const BIOME_NAMES: Array[String] = [
    "FROST MINES", "LOST TEMPLE", "VIOLET ABYSS", "ABANDONED FACTORY",
    "SAND CATACOMBS", "SUNKEN CITY", "FIRE DUNGEON", "SPACE STATION",
    "GOLDEN PALACE", "COPPER CAVES"
]
const ENEMY_DELAYS: Array[float] = [0.25, 0.25, 0.25]

var grid: Array = []
var ladders: Array[Vector2i] = []
var gold: Array[Vector2i] = []
var player: Vector2i = Vector2i(1, 13)
var enemies: Array[Vector2i] = []
var enemy_bosses: Array[bool] = []
var bonuses: Dictionary = {}
var speed_boost_timer: float = 0.0
var freeze_timer: float = 0.0
var high_score: int = 0
var enemy_routes: Array[Array] = []
var facing: int = 1
var move_clock: float = 0.0
var gravity_clock: float = 0.0
var enemy_clock: float = 0.0
var enemy_grace: float = 0.0
var second_clock: float = 0.0
var lives: int = 3
var score: int = 0
var seconds: int = 180
var game_over: bool = false
var won: bool = false
var paused: bool = false
var menu_screen: bool = true
var level: int = 1
var difficulty: int = 1
var dig_holes: Dictionary = {}
var bg: Texture2D
var metal: Texture2D
var ledge: Texture2D
var ladder_tex: Texture2D
var hero_tex: Texture2D
var guard_tex: Texture2D
var gold_tex: Texture2D
var nugget_tex: Texture2D
var wall_tex: Texture2D
var anim: float = 0.0
var level_intro: float = 2.4
var death_timer: float = 0.0
var dying: bool = false
var enemy_move_count: int = 0
var player_step_phase: float = 0.0
var enemy_step_phase: float = 0.0
var enemy_run_timer: float = 0.0
var player_motion: String = "idle"# idle, walk, climb, fall
var player_last_direction: Vector2i = Vector2i.ZERO
var dig_animation_timer: float = 0.0
var dig_animation_target: Vector2i = Vector2i.ZERO
var event_clock: float = 0.0
var event_duration: float = 0.0
var event_name: String = ""
var event_message_timer: float = 0.0
var enemy_speed_event: float = 1.0
var blackout_event: bool = false
var collapsing_tiles: Dictionary = {}
# One readable, non-lethal signature hazard per biome.
var biome_hazard_cells: Array[Vector2i] = []
var biome_hazard_clock: float = 0.0
var biome_hazard_warning: float = 0.0
var biome_hazard_active: float = 0.0
var biome_hazard_slow: float = 0.0
var biome_hazard_triggered: bool = false
var biome_hazard_name: String = ""
var biome_hazard_hint: String = ""
var biome_hazard_color: Color = Color(1.0, 0.8, 0.25)
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

func _ready() -> void:
    rng.randomize()
    bg = load("res://assets/cave_backdrop.png") as Texture2D
    metal = load("res://assets/metal.png") as Texture2D
    ledge = load("res://assets/ledge.png") as Texture2D
    ladder_tex = load("res://assets/ladder.png") as Texture2D
    hero_tex = load("res://assets/hero.png") as Texture2D
    guard_tex = load("res://assets/guard.png") as Texture2D
    gold_tex = load("res://assets/gold.png") as Texture2D
    nugget_tex = load("res://assets/nugget.png") as Texture2D
    wall_tex = load("res://assets/wall.png") as Texture2D
    _load_record()
    _new_level()

func _process(delta: float) -> void:
    anim += delta
    if menu_screen or game_over or won or paused:
        queue_redraw()
        return
    if level_intro > 0.0:
        level_intro = maxf(0.0, level_intro - delta)
        queue_redraw()
        return
    if dying:
        death_timer += delta
        if death_timer >= 0.85:
            dying = false
            death_timer = 0.0
            _respawn_after_hit()
        queue_redraw()
        return

    second_clock += delta
    enemy_grace = maxf(0.0, enemy_grace - delta)
    enemy_run_timer = maxf(0.0, enemy_run_timer - delta)
    dig_animation_timer = maxf(0.0, dig_animation_timer - delta)
    speed_boost_timer = maxf(0.0, speed_boost_timer - delta)
    freeze_timer = maxf(0.0, freeze_timer - delta)
    event_message_timer = maxf(0.0, event_message_timer - delta)
    biome_hazard_slow = maxf(0.0, biome_hazard_slow - delta)
    _update_biome_hazard(delta)
    if event_duration > 0.0:
        event_duration = maxf(0.0, event_duration - delta)
        if event_duration <= 0.0:
            _end_random_event()
    event_clock += delta
    if event_clock >= 18.0 and event_duration <= 0.0:
        event_clock = 0.0
        _trigger_random_event()
    for tile in collapsing_tiles.keys():
        var collapse_left: float = float(collapsing_tiles[tile]) - delta
        if collapse_left <= 0.0:
            var cell: Vector2i = tile
            if cell != player and not enemies.has(cell):
                _set_wall(cell, false)
            collapsing_tiles.erase(tile)
        else:
            collapsing_tiles[tile] = collapse_left
    if second_clock >= 1.0:
        second_clock -= 1.0
        seconds = maxi(0, seconds - 1)
    # Gravity is its own physics clock: it runs even when the player gives no input.
    # This prevents characters from hovering when movement input is released.
    gravity_clock += delta
    if gravity_clock >= 0.12:
        gravity_clock = 0.0
        _apply_player_gravity()
        if not dying and not game_over:
            for enemy_index in range(enemies.size()):
                _apply_enemy_gravity(enemy_index)
                if dying or game_over:
                    break

    move_clock += delta
    enemy_clock += delta
    var player_delay: float = 0.075 if speed_boost_timer > 0.0 else 0.115
    if biome_hazard_slow > 0.0:
        player_delay *= 1.55
    if move_clock >= player_delay:
        move_clock = 0.0
        if not dying and not game_over:
            _move_player()
    # Restore the normal enemy pace; later stages become gradually tougher.
    # A gentle 25% speed increase, paired with the existing shortest-path AI.
    var enemy_delay: float = 0.34 / (1.25 * enemy_speed_event)
    if enemy_grace <= 0.0 and freeze_timer <= 0.0 and enemy_clock >= enemy_delay:
        enemy_clock = 0.0
        _move_enemies()
    for key in dig_holes.keys():
        var hole_pos: Vector2i = key
        var remaining: float = float(dig_holes[key]) - delta
        if remaining <= 0.0:
            # Keep the opening clear while a character is inside it; restore
            # the brick only after the pit has been vacated.
            if player == hole_pos or enemies.has(hole_pos):
                dig_holes[key] = 0.25
            else:
                _set_wall(hole_pos, true)
                dig_holes.erase(key)
        else:
            dig_holes[key] = remaining
    _check_biome_hazard()
    if seconds <= 0:
        _lose()
    if gold.is_empty():
        if level < LEVEL_COUNT:
            level += 1
            _new_level()
        else:
            won = true
    queue_redraw()

func _input(event: InputEvent) -> void:
    if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
        if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN and Rect2(1178, 12, 90, 32).has_point(event.position):
            _toggle_fullscreen()
            get_viewport().set_input_as_handled()
            return
    if event is InputEventKey and event.pressed and not event.echo:
        if event.keycode == KEY_F11 or (event.keycode == KEY_ENTER and event.alt_pressed):
            _toggle_fullscreen()
            return
        if event.keycode == KEY_ESCAPE:
            if not menu_screen and not game_over and not won:
                paused = not paused
            queue_redraw()
            return
        if event.keycode == KEY_R and (game_over or won):
            _restart()
            return
        if event.keycode == KEY_1:
            difficulty = 0
            return
        if event.keycode == KEY_2:
            difficulty = 1
            return
        if event.keycode == KEY_3:
            difficulty = 2
            return
        if game_over or won or paused or level_intro > 0.0 or dying:
            return
        if event.keycode == KEY_SPACE or event.keycode == KEY_Z or event.keycode == KEY_X:
            if event.keycode == KEY_X:
                facing = -1
            elif event.keycode == KEY_Z:
                facing = 1
            _dig()
    if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
        var mouse_pos: Vector2 = get_global_mouse_position()
        if menu_screen and Rect2(470, 405, 340, 76).has_point(mouse_pos):
            menu_screen = false
            level_intro = 0.0
            queue_redraw()
        elif (game_over or won) and Rect2(470, 405, 340, 70).has_point(mouse_pos):
            _restart()
        elif paused and Rect2(470, 405, 340, 70).has_point(mouse_pos):
            paused = false

func _restart() -> void:
    menu_screen = false
    lives = 3
    score = 0
    level = 1
    _new_level()

func _set_wall(c: Vector2i, value: bool) -> void:
    if c.x >= 0 and c.x < COLS and c.y >= 0 and c.y < ROWS:
        grid[c.y][c.x] = value

func _new_level() -> void:
    # Every new stage starts with a full set of three hearts.
    lives = 3
    grid.clear()
    ladders.clear()
    gold.clear()
    dig_holes.clear()
    enemies.clear()
    enemy_routes.clear()
    enemy_bosses.clear()
    bonuses.clear()
    speed_boost_timer = 0.0
    freeze_timer = 0.0
    event_clock = 0.0
    event_duration = 0.0
    event_name = ""
    enemy_speed_event = 1.0
    blackout_event = false
    collapsing_tiles.clear()
    biome_hazard_cells.clear()
    biome_hazard_clock = 0.0
    biome_hazard_warning = 0.0
    biome_hazard_active = 0.0
    biome_hazard_slow = 0.0
    biome_hazard_triggered = false
    biome_hazard_name = ""
    biome_hazard_hint = ""
    for y in range(ROWS):
        var row: Array[bool] = []
        for x in range(COLS):
            row.append(y == FLOOR or x == 0 or x == COLS - 1)
        grid.append(row)

    var platforms: Array = []
    var ladder_spans: Array = []
    var enemy_spawns: Array[Vector2i] = []
    var gold_positions: Array[Vector2i] = []
    match level:
        1:
            # Beginner: open shelves and clear ladder connections, based on the red-brick Level 01 reference.
            platforms = [
                [1,2,7],[12,2,19],[22,2,28],
                [1,5,10],[14,5,28],
                [1,8,12],[17,8,28],
                [4,11,25],
                [0,14,29]
            ]
            ladder_spans = [[4,1,5],[16,1,5],[7,4,8],[23,4,8],[11,7,11],[25,7,13]]
            enemy_spawns = [Vector2i(25,1), Vector2i(15,4)]
            gold_positions = [Vector2i(3,1),Vector2i(15,1),Vector2i(25,1),Vector2i(5,4),Vector2i(20,4),Vector2i(7,7),Vector2i(22,7),Vector2i(14,10)]
        2:
            # Level 02: offset platforms, tall shafts and a long central route from the blue reference.
            platforms = [
                [1,1,6],[1,4,6],[1,9,11],[13,2,21],[23,3,28],
                [13,7,18],[19,5,28],[1,12,16],[23,10,28],
                [0,14,29]
            ]
            ladder_spans = [[1,1,14],[6,1,9],[13,2,12],[21,2,7],[28,0,10],[18,5,10],[24,3,14],[9,9,14]]
            enemy_spawns = [Vector2i(16,6),Vector2i(26,2)]
            gold_positions = [Vector2i(3,0),Vector2i(3,3),Vector2i(15,6),Vector2i(25,2),Vector2i(15,11),Vector2i(26,9),Vector2i(5,11)]
        3:
            # Level 03: denser brick corridors and several vertical transfers, based on the Level 3 screenshot.
            platforms = [
                [1,2,8],[12,2,23],[25,2,28],
                [1,5,6],[8,5,16],[19,5,27],
                [2,8,10],[12,8,20],[23,8,28],
                [0,11,7],[9,11,18],[21,11,29],
                [0,14,29]
            ]
            ladder_spans = [[2,1,5],[7,2,8],[14,1,5],[20,2,8],[26,1,5],[4,7,11],[16,7,11],[24,7,11],[10,10,14]]
            enemy_spawns = [Vector2i(15,7),Vector2i(25,4),Vector2i(5,10)]
            gold_positions = [Vector2i(4,1),Vector2i(17,1),Vector2i(26,1),Vector2i(4,4),Vector2i(12,4),Vector2i(23,4),Vector2i(6,7),Vector2i(16,7),Vector2i(25,7),Vector2i(13,10),Vector2i(24,10)]
        4:
            # Level 04: enclosed pockets and staggered ladders, inspired by the tan-brick reference.
            platforms = [
                [0,2,5],[8,2,12],[17,2,23],[26,2,29],
                [0,5,8],[11,5,16],[20,5,29],
                [2,8,10],[14,8,19],[23,8,27],
                [0,11,6],[9,11,15],[19,11,29],
                [0,14,29]
            ]
            ladder_spans = [[3,1,5],[9,1,8],[18,1,5],[27,1,8],[6,4,11],[15,4,8],[24,4,11],[12,10,14]]
            enemy_spawns = [Vector2i(8,10),Vector2i(22,10),Vector2i(16,7)]
            gold_positions = [Vector2i(2,1),Vector2i(10,1),Vector2i(20,1),Vector2i(27,1),Vector2i(4,4),Vector2i(13,4),Vector2i(25,4),Vector2i(5,10),Vector2i(12,10),Vector2i(22,10)]
        5:
            # Level 05: longer traversals and a central tower, from the orange-brick references.
            platforms = [
                [1,1,17],[19,3,28],[1,5,8],[10,5,20],[22,7,29],
                [0,8,5],[7,8,14],[17,9,26],[2,11,12],[15,12,29],
                [0,14,29]
            ]
            ladder_spans = [[1,1,8],[8,1,5],[16,1,8],[20,3,9],[28,3,12],[5,7,11],[12,5,11],[23,6,12],[17,11,14]]
            enemy_spawns = [Vector2i(7,7),Vector2i(18,8),Vector2i(26,6),Vector2i(13,10)]
            gold_positions = [Vector2i(3,0),Vector2i(12,0),Vector2i(24,2),Vector2i(4,4),Vector2i(14,4),Vector2i(25,6),Vector2i(10,7),Vector2i(21,8),Vector2i(7,10),Vector2i(23,11)]
        6:
            # Level 06: compact maze with many ladder intersections, based on the brown Level 06 reference.
            platforms = [
                [0,1,10],[13,1,20],[23,1,29],
                [2,4,12],[15,4,27],
                [0,7,8],[11,7,19],[22,7,29],
                [3,10,14],[17,10,26],
                [0,14,29]
            ]
            ladder_spans = [[3,1,7],[8,1,4],[17,1,7],[25,1,4],[5,4,10],[13,4,10],[22,4,10],[27,7,14],[10,7,14],[19,7,10]]
            enemy_spawns = [Vector2i(5,6),Vector2i(17,6),Vector2i(25,6),Vector2i(14,9),Vector2i(22,9)]
            gold_positions = [Vector2i(5,0),Vector2i(17,0),Vector2i(25,0),Vector2i(6,3),Vector2i(20,3),Vector2i(5,6),Vector2i(15,6),Vector2i(25,6),Vector2i(8,9),Vector2i(21,9)]
        7:
            # Level 07: narrow passages and offset landings.
            platforms = [
                [1,2,6],[9,2,15],[18,2,28],
                [3,5,12],[15,5,22],[25,5,29],
                [0,8,5],[8,8,17],[20,8,28],
                [2,11,10],[13,11,21],[24,11,29],
                [0,14,29]
            ]
            ladder_spans = [[4,1,5],[12,1,8],[21,1,5],[27,1,8],[8,4,11],[17,4,8],[25,4,11],[5,7,11],[19,7,11],[14,10,14]]
            enemy_spawns = [Vector2i(10,1),Vector2i(20,1),Vector2i(16,4),Vector2i(26,10),Vector2i(7,10)]
            gold_positions = [Vector2i(3,1),Vector2i(12,1),Vector2i(23,1),Vector2i(7,4),Vector2i(18,4),Vector2i(27,4),Vector2i(3,7),Vector2i(12,7),Vector2i(23,7),Vector2i(17,10),Vector2i(27,10)]
        8:
            # Level 08: several stacked corridors and long detours.
            platforms = [
                [0,1,5],[8,1,18],[21,1,29],
                [2,4,10],[13,4,23],[26,4,29],
                [0,7,7],[10,7,17],[20,7,29],
                [3,10,13],[16,10,26],
                [0,14,29]
            ]
            ladder_spans = [[2,1,7],[9,1,4],[17,1,7],[24,1,4],[6,4,10],[14,4,10],[21,4,10],[28,4,14],[11,7,10],[19,7,14],[4,10,14]]
            enemy_spawns = [Vector2i(15,3),Vector2i(25,3),Vector2i(5,6),Vector2i(15,6),Vector2i(24,9),Vector2i(8,9)]
            gold_positions = [Vector2i(4,0),Vector2i(13,0),Vector2i(25,0),Vector2i(5,3),Vector2i(18,3),Vector2i(27,3),Vector2i(3,6),Vector2i(14,6),Vector2i(25,6),Vector2i(8,9),Vector2i(20,9)]
        9:
            # Level 09: high density, split routes and trap-like pockets.
            platforms = [
                [1,1,8],[11,1,18],[21,1,28],
                [0,4,5],[7,4,14],[16,4,23],[25,4,29],
                [2,7,10],[12,7,19],[21,7,28],
                [0,10,6],[8,10,15],[17,10,24],
                [0,14,29]
            ]
            ladder_spans = [[3,1,7],[13,1,4],[24,1,7],[8,3,7],[18,3,7],[27,3,10],[5,6,10],[15,6,10],[22,6,10],[11,9,14],[20,9,14]]
            enemy_spawns = [Vector2i(6,3),Vector2i(18,3),Vector2i(26,3),Vector2i(9,9),Vector2i(19,9),Vector2i(24,9),Vector2i(14,6)]
            gold_positions = [Vector2i(4,0),Vector2i(14,0),Vector2i(25,0),Vector2i(3,3),Vector2i(10,3),Vector2i(20,3),Vector2i(27,3),Vector2i(6,6),Vector2i(16,6),Vector2i(25,6),Vector2i(11,9),Vector2i(21,9)]
        _:
            # Level 10: hardest finale — dense maze, narrow landings and many guards.
            platforms = [
                [0,1,6],[8,1,14],[16,1,22],[24,1,29],
                [2,4,9],[11,4,17],[19,4,27],
                [0,7,5],[7,7,13],[15,7,21],[23,7,29],
                [2,10,8],[10,10,16],[18,10,24],[26,10,29],
                [0,14,29]
            ]
            ladder_spans = [[2,1,7],[10,1,4],[18,1,7],[26,1,4],[6,3,10],[14,3,7],[22,3,10],[4,6,10],[11,6,10],[19,6,10],[27,6,14],[8,9,14],[16,9,14],[23,9,14]]
            enemy_spawns = [Vector2i(4,3),Vector2i(13,3),Vector2i(21,3),Vector2i(27,6),Vector2i(5,9),Vector2i(13,9),Vector2i(21,9),Vector2i(25,9)]
            gold_positions = [Vector2i(3,0),Vector2i(11,0),Vector2i(19,0),Vector2i(27,0),Vector2i(5,3),Vector2i(14,3),Vector2i(23,3),Vector2i(3,6),Vector2i(10,6),Vector2i(18,6),Vector2i(26,6),Vector2i(5,9),Vector2i(13,9),Vector2i(21,9),Vector2i(27,9)]

    # Later stages add more guards while preserving classic hand-built layouts.
    for platform in platforms:
        var py: int = int(platform[1])
        for px in range(int(platform[0]), int(platform[2]) + 1):
            _set_wall(Vector2i(px, py), true)

    # Guaranteed route to the surface on every map:
    # add a small top landing and a continuous ladder reachable from the spawn floor.
    # The ladder cuts through its own platform tile, while the neighboring tiles
    # remain solid so the player can step off safely at the top.
    for px in range(1, 6):
        _set_wall(Vector2i(px, 2), true)
    ladder_spans.append([2, 1, FLOOR - 1])

    # Hand-authored ladder shafts: different heights and offsets on every map.
    # Some ladders pass through several platforms, others stop at a landing,
    # matching the classic Lode Runner layouts instead of repeating short ladders.
    for span in ladder_spans:
        var lx: int = int(span[0])
        var top_y: int = int(span[1])
        var bottom_y: int = int(span[2])
        for ly in range(top_y, bottom_y + 1):
            var ladder_cell: Vector2i = Vector2i(lx, ly)
            if lx > 0 and lx < COLS - 1 and ly > 0 and ly < FLOOR:
                # A ladder can cross a brick floor; open that tile so the climb is continuous.
                _set_wall(ladder_cell, false)
                if not ladders.has(ladder_cell):
                    ladders.append(ladder_cell)


    player = Vector2i(1, 13)
    # Keep every gold piece on a walkable tile that the player can actually reach.
    # First calculate the movement graph from the spawn point.
    var reachable: Array[Vector2i] = _get_reachable_cells(player)
    var occupied_gold: Array[Vector2i] = []
    for g in gold_positions:
        if not _solid(g) and reachable.has(g) and (_has_support(g) or _ladder(g)) and not occupied_gold.has(g):
            gold.append(g)
            occupied_gold.append(g)

    # Any gold placed inside a wall, in mid-air, or behind an impossible route
    # is relocated to the nearest unused reachable standing tile.
    var safe_gold_spots: Array[Vector2i] = []
    for cell in reachable:
        if cell != player and not _solid(cell) and (_has_support(cell) or _ladder(cell)) and not occupied_gold.has(cell):
            safe_gold_spots.append(cell)
    for g in gold_positions:
        if _solid(g) or not reachable.has(g) or not (_has_support(g) or _ladder(g)) or gold.count(g) == 0:
            if safe_gold_spots.is_empty():
                continue
            safe_gold_spots.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
                var da: int = abs(a.y - g.y) * 3 + abs(a.x - g.x)
                var db: int = abs(b.y - g.y) * 3 + abs(b.x - g.x)
                return da < db
            )
            var replacement: Vector2i = safe_gold_spots.pop_front()
            gold.append(replacement)
            occupied_gold.append(replacement)
    for spawn in enemy_spawns:
        if not _solid(spawn) and not enemies.has(spawn):
            enemies.append(spawn)
            enemy_bosses.append(false)
    if enemies.is_empty():
        enemies.append(Vector2i(COLS - 2, 1))
        enemy_bosses.append(false)

    if level % 5 == 0 and not enemy_bosses.is_empty():
        enemy_bosses[enemy_bosses.size() - 1] = true

    if level >= 2:
        var bonus_types: Array[String] = ["boots", "clock", "heart"]
        var bonus_indices: Array[int] = [2, 6, 9]
        var safe_bonus_spots: Array[Vector2i] = []
        for cell in reachable:
            if cell != player and not _solid(cell) and (_has_support(cell) or _ladder(cell)) and not enemies.has(cell) and not gold.has(cell):
                safe_bonus_spots.append(cell)
        for b in range(bonus_types.size()):
            if safe_bonus_spots.is_empty():
                break
            var preferred: Vector2i = gold_positions[mini(bonus_indices[b], gold_positions.size() - 1)]
            safe_bonus_spots.sort_custom(func(a: Vector2i, other: Vector2i) -> bool:
                return abs(a.x - preferred.x) + abs(a.y - preferred.y) < abs(other.x - preferred.x) + abs(other.y - preferred.y)
            )
            var bonus_pos: Vector2i = safe_bonus_spots.pop_front()
            bonuses[bonus_pos] = bonus_types[b]

    for i in range(enemies.size()):
        enemy_routes.append([])

    game_over = false
    won = false
    paused = false
    dying = false
    seconds = 600 + level * 60
    level_intro = 2.4
    enemy_grace = 0.65
    enemy_run_timer = 0.0
    move_clock = 0.0
    gravity_clock = 0.0
    enemy_clock = 0.0
    second_clock = 0.0
    queue_redraw()

func _get_reachable_cells(start: Vector2i) -> Array[Vector2i]:
    var visited: Array[Vector2i] = [start]
    var queue: Array[Vector2i] = [start]
    var directions: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
    while not queue.is_empty():
        var current: Vector2i = queue.pop_front()
        for direction in directions:
            var next: Vector2i = current + direction
            if visited.has(next) or not _can_step(current, next):
                continue
            visited.append(next)
            queue.append(next)
    return visited

func _update_biome_hazard(delta: float) -> void:
    # Give players a quiet opening, then schedule a short warning before each hazard.
    if level_intro > 0.0 or game_over or won or dying:
        return
    if biome_hazard_warning > 0.0:
        biome_hazard_warning = maxf(0.0, biome_hazard_warning - delta)
        if biome_hazard_warning <= 0.0:
            biome_hazard_active = 4.2
        return
    if biome_hazard_active > 0.0:
        biome_hazard_active = maxf(0.0, biome_hazard_active - delta)
        if not biome_hazard_triggered:
            _check_biome_hazard()
        if biome_hazard_active <= 0.0:
            biome_hazard_cells.clear()
            biome_hazard_name = ""
            biome_hazard_hint = ""
            biome_hazard_clock = 0.0
        return
    biome_hazard_clock += delta
    if biome_hazard_clock >= 13.0:
        biome_hazard_clock = 0.0
        _start_biome_hazard()

func _start_biome_hazard() -> void:
    var candidates: Array[Vector2i] = []
    var reachable: Array[Vector2i] = _get_reachable_cells(player)
    for cell in reachable:
        var distance: int = abs(cell.x - player.x) + abs(cell.y - player.y)
        if distance >= 3 and distance <= 8 and cell != player and not _solid(cell) and (_has_support(cell) or _ladder(cell)) and not _ladder(cell) and not enemies.has(cell) and not gold.has(cell) and not bonuses.has(cell):
            candidates.append(cell)
    if candidates.is_empty():
        return
    # Prefer a reachable location ahead of the player, but keep the target varied.
    candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
        var da: int = abs(a.x - player.x) + abs(a.y - player.y)
        var db: int = abs(b.x - player.x) + abs(b.y - player.y)
        return da < db
    )
    var pool_size: int = mini(8, candidates.size())
    var target: Vector2i = candidates[rng.randi_range(0, pool_size - 1)]
    biome_hazard_cells = [target]
    biome_hazard_triggered = false
    biome_hazard_warning = 1.6
    biome_hazard_active = 0.0
    match level:
        1:
            biome_hazard_name = "SLIPPERY ICE"
            biome_hazard_hint = "FROST PATCH — WATCH YOUR STEP"
            biome_hazard_color = Color(0.45, 0.88, 1.0)
        2:
            biome_hazard_name = "FALLING TEMPLE TILE"
            biome_hazard_hint = "ANCIENT TILE IS CRUMBLING"
            biome_hazard_color = Color(0.62, 0.86, 0.42)
        3:
            biome_hazard_name = "CRYSTAL PULSE"
            biome_hazard_hint = "ENERGY PULSE INCOMING"
            biome_hazard_color = Color(0.78, 0.48, 1.0)
        4:
            biome_hazard_name = "STEAM VENT"
            biome_hazard_hint = "STEAM PRESSURE RISING"
            biome_hazard_color = Color(0.82, 0.9, 0.92)
        5:
            biome_hazard_name = "SINKING SAND"
            biome_hazard_hint = "SAND IS SHIFTING UNDERFOOT"
            biome_hazard_color = Color(0.94, 0.72, 0.36)
        6:
            biome_hazard_name = "UNDERWATER CURRENT"
            biome_hazard_hint = "STRONG CURRENT APPROACHING"
            biome_hazard_color = Color(0.32, 0.88, 0.94)
        7:
            biome_hazard_name = "LAVA GEYSER"
            biome_hazard_hint = "HEAT BUILDUP — MOVE AWAY"
            biome_hazard_color = Color(1.0, 0.38, 0.12)
        8:
            biome_hazard_name = "GRAVITY DISTORTION"
            biome_hazard_hint = "GRAVITY FIELD DESTABILIZING"
            biome_hazard_color = Color(0.42, 0.76, 1.0)
        9:
            biome_hazard_name = "CURSED TREASURE"
            biome_hazard_hint = "THE GOLD IS GIVING OFF AN ODD GLOW"
            biome_hazard_color = Color(1.0, 0.82, 0.32)
        _:
            biome_hazard_name = "MINE SHAFT ROCKFALL"
            biome_hazard_hint = "LOOSE ROCKS ABOVE — KEEP MOVING"
            biome_hazard_color = Color(0.92, 0.48, 0.28)
    queue_redraw()

func _check_biome_hazard() -> void:
    if biome_hazard_triggered or biome_hazard_active <= 0.0:
        return
    if not biome_hazard_cells.has(player):
        return
    biome_hazard_triggered = true
    # All ten hazards are non-lethal: contact briefly slows movement, never removes a heart.
    biome_hazard_slow = 2.0
    # Underwater currents nudge the player one safe tile sideways, then apply the same slow.
    if level == 6:
        var push_dir: int = -1 if player.x > COLS / 2 else 1
        var pushed: Vector2i = player + Vector2i(push_dir, 0)
        if _can_step(player, pushed) and not enemies.has(pushed):
            player = pushed
    # A short message makes the consequence clear without interrupting control.
    event_name = biome_hazard_name + " — SLOWED"
    event_message_timer = 2.0
    queue_redraw()

func _trigger_random_event() -> void:
    var choices: Array[String] = ["collapse", "blackout", "extra_gold", "enemy_rush"]
    var event: String = choices[rng.randi_range(0, choices.size() - 1)]
    event_duration = 7.0
    match event:
        "collapse":
            event_name = "GROUND COLLAPSE!"
            var candidates: Array[Vector2i] = []
            for y in range(2, FLOOR):
                for x in range(1, COLS - 1):
                    var cell := Vector2i(x, y)
                    if _solid(cell) and cell != player and not enemies.has(cell) and not _ladder(cell):
                        candidates.append(cell)
            candidates.shuffle()
            for i in range(mini(3, candidates.size())):
                collapsing_tiles[candidates[i]] = 1.2
        "blackout":
            event_name = "LIGHTS OUT!"
            blackout_event = true
        "extra_gold":
            event_name = "GOLD RUSH!"
            event_duration = 1.5
            var candidates: Array[Vector2i] = []
            var reachable_cells: Array[Vector2i] = _get_reachable_cells(player)
            for cell in reachable_cells:
                # Bonus gold must be on a real standing tile or ladder, never floating in mid-air.
                if not _solid(cell) and (_has_support(cell) or _ladder(cell)) and not gold.has(cell) and not enemies.has(cell) and cell != player and not bonuses.has(cell):
                    candidates.append(cell)
            candidates.shuffle()
            for i in range(mini(4, candidates.size())):
                gold.append(candidates[i])
        "enemy_rush":
            event_name = "GUARD RUSH!"
            enemy_speed_event = 1.65
    event_message_timer = 3.0
    queue_redraw()

func _end_random_event() -> void:
    blackout_event = false
    enemy_speed_event = 1.0
    event_name = ""
    queue_redraw()

func _solid(c: Vector2i) -> bool:
    return c.x < 0 or c.x >= COLS or c.y < 0 or c.y >= ROWS or bool(grid[c.y][c.x])

func _ladder(c: Vector2i) -> bool:
    return ladders.has(c)

func _has_support(cell: Vector2i) -> bool:
    # A character is supported by a solid tile beneath it or by a ladder
    # running through its current tile. Leaving the ladder removes that support.
    return _solid(cell + Vector2i.DOWN) or _ladder(cell)

func _can_step(from: Vector2i, to: Vector2i) -> bool:
    if to.x < 0 or to.x >= COLS or to.y < 0 or to.y >= ROWS:
        return false
    if _solid(to):
        return false

    var delta: Vector2i = to - from
    if delta.y < 0:
        # Normal climbing uses ladders. From a freshly dug pocket, the player
        # can also pull up onto the supported ledge directly above.
        if _ladder(from) or _ladder(to):
            return true
        return dig_holes.has(from) and _has_support(to)
    if delta.y > 0:
        # Downward movement is allowed on ladders and when gravity pulls
        # the character into an empty tile.
        return _ladder(from) or _ladder(to) or not _has_support(from)

    # Horizontal movement requires a floor or ladder under the character.
    # This still permits stepping off a ladder/platform edge; gravity takes
    # over on the next physics tick.
    return _has_support(from)

func _apply_player_gravity() -> void:
    if _ladder(player):
        return
    var below: Vector2i = player + Vector2i.DOWN
    if not _solid(below):
        player = below
        player_motion = "fall"
        player_last_direction = Vector2i.DOWN
        _collect_gold()
        if enemies.has(player) and enemy_grace <= 0.0:
            _lose()

func _apply_enemy_gravity(index: int) -> void:
    if index < 0 or index >= enemies.size():
        return
    var enemy: Vector2i = enemies[index]
    if _ladder(enemy):
        return
    var below: Vector2i = enemy + Vector2i.DOWN
    if not _solid(below):
        enemies[index] = below
        enemy_step_phase += 1.0
        if enemies[index] == player and enemy_grace <= 0.0:
            _lose()

func _move_player() -> void:
    var direction: Vector2i = Vector2i.ZERO
    if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
        direction.x = -1
        facing = -1
    elif Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
        direction.x = 1
        facing = 1
    elif Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W):
        direction.y = -1
    elif Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S):
        direction.y = 1
    if direction == Vector2i.ZERO:
        if not _ladder(player) and not _solid(player + Vector2i.DOWN):
            player_motion = "fall"
        else:
            player_motion = "idle"
        return

    var target: Vector2i = player + direction
    if direction.y != 0:
        if direction.y < 0 and not (_ladder(player) or _ladder(target)):
            return
        if _can_step(player, target):
            player = target
            player_motion = "climb"
            player_last_direction = direction
            player_step_phase += 1.0
            _collect_gold()
            if enemies.has(player) and enemy_grace <= 0.0:
                _lose()
        return

    if _can_step(player, target):
        player = target
        player_motion = "walk"
        player_last_direction = direction
        player_step_phase += 1.0
        _collect_gold()
        if enemies.has(player) and enemy_grace <= 0.0:
            _lose()
    else:
        player_motion = "idle"

func _collect_gold() -> void:
    var index: int = gold.find(player)
    if index >= 0:
        gold.remove_at(index)
        score += 100
        _update_record()
    _collect_bonus()

func _collect_bonus() -> void:
    if not bonuses.has(player):
        return
    var kind: String = str(bonuses[player])
    bonuses.erase(player)
    match kind:
        "boots":
            speed_boost_timer = 8.0
            score += 250
        "clock":
            freeze_timer = 6.0
            score += 250
        "heart":
            lives = mini(lives + 1, 3)
            score += 250
    _update_record()

func _load_record() -> void:
    var config := ConfigFile.new()
    if config.load("user://lode_runner.cfg") == OK:
        high_score = int(config.get_value("records", "high_score", 0))

func _update_record() -> void:
    if score > high_score:
        high_score = score
        var config := ConfigFile.new()
        config.set_value("records", "high_score", high_score)
        config.save("user://lode_runner.cfg")

func _enemy_goal_for(index: int, enemy: Vector2i) -> Vector2i:
    # Guards pursue the player and gently anticipate the last movement direction.
    # The predicted tile is used only when it is a legal standing/climbing cell,
    # so the AI stays fair and never targets a point inside a wall or in mid-air.
    var predicted: Vector2i = player + player_last_direction
    if player_last_direction != Vector2i.ZERO and not _solid(predicted) and (_has_support(predicted) or _ladder(predicted)):
        if abs(predicted.x - enemy.x) + abs(predicted.y - enemy.y) <= abs(player.x - enemy.x) + abs(player.y - enemy.y) + 2:
            return predicted
    if not _solid(player) and (_has_support(player) or _ladder(player)):
        return player
    var offsets: Array[Vector2i] = [
        Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1),
        Vector2i(0, 1), Vector2i(-2, 0), Vector2i(2, 0)
    ]
    for offset in offsets:
        var goal: Vector2i = player + offset
        if not _solid(goal) and (_has_support(goal) or _ladder(goal)):
            return goal
    return enemy


func _find_path_step(start: Vector2i, goal: Vector2i, enemy_index: int) -> Vector2i:
    if start == goal:
        return start
    var queue: Array[Vector2i] = [start]
    var came_from: Dictionary = {start: start}
    var found: bool = false
    # Randomized neighbor order gives guards different shortest paths when
    # several routes are equally good, instead of marching in a single file.
    var directions: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
    # Stable neighbor order prevents guards from changing their minds every step.
    # They still use shortest-path BFS, so they can navigate ladders and corridors.
    while not queue.is_empty() and queue.size() < COLS * ROWS:
        var current: Vector2i = queue.pop_front()
        if current == goal:
            found = true
            break
        for step in directions:
            var next: Vector2i = current + step
            if came_from.has(next) or not _can_step(current, next):
                continue
            came_from[next] = current
            queue.append(next)
    if not found:
        return start
    var cursor: Vector2i = goal
    while came_from.has(cursor) and came_from[cursor] != start:
        cursor = came_from[cursor]
    return cursor

func _move_enemies() -> void:
    enemy_move_count += 1
    var order: Array[int] = []
    for i in range(enemies.size()):
        order.append(i)
    order.shuffle()
    var reserved: Array[Vector2i] = []
    for i in order:
        var enemy: Vector2i = enemies[i]
        var goal: Vector2i = _enemy_goal_for(i, enemy)
        var next: Vector2i = _find_path_step(enemy, goal, i)
        if next == enemy and goal != player:
            next = _find_path_step(enemy, player, i)
        # Avoid multiple guards occupying the same next cell unless that cell
        # is the player's tile (where contact should trigger the hit).
        if next != player and reserved.has(next):
            var alternatives: Array[Vector2i] = [enemy + Vector2i.LEFT, enemy + Vector2i.RIGHT, enemy + Vector2i.UP, enemy + Vector2i.DOWN]
            alternatives.shuffle()
            for alternative in alternatives:
                if _can_step(enemy, alternative) and not reserved.has(alternative) and not enemies.has(alternative):
                    next = alternative
                    break
        if next != enemy:
            enemies[i] = next
            enemy_step_phase += 1.0
            enemy_run_timer = 0.24
        reserved.append(enemies[i])
        if enemies[i] == player and enemy_grace <= 0.0:
            _lose()
            return

func _dig() -> void:
    # Lode Runner-style excavation: remove the lower diagonal brick beside
    # the hero, creating a one-cell pocket rather than destroying a whole row.
    var target: Vector2i = player + Vector2i(facing, 1)
    if target.x <= 0 or target.x >= COLS - 1 or target.y <= 0 or target.y > FLOOR:
        return
    if _solid(target) and not dig_holes.has(target):
        _set_wall(target, false)
        dig_holes[target] = 2.4
        dig_animation_target = target
        dig_animation_timer = 0.24
        player_motion = "dig"
        queue_redraw()

func _lose() -> void:
    if dying or game_over:
        return
    lives -= 1
    _update_record()
    dying = true
    death_timer = 0.0
    if lives <= 0:
        game_over = true
        dying = false

func _toggle_fullscreen() -> void:
    var mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
    if mode == DisplayServer.WINDOW_MODE_FULLSCREEN:
        DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
        DisplayServer.window_set_size(Vector2i(1100, 700))
    else:
        DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

func _respawn_after_hit() -> void:
    # Put the player at the start and move every guard away from the respawn area.
    # Guards are placed only on real support tiles or ladder cells, never in mid-air.
    player = Vector2i(1, 13)
    player_motion = "idle"
    player_last_direction = Vector2i.ZERO
    gravity_clock = 0.0
    enemy_grace = 2.5
    enemy_clock = 0.0

    var candidates: Array[Vector2i] = []
    for y in range(1, FLOOR):
        for x in range(1, COLS - 1):
            var cell := Vector2i(x, y)
            if _solid(cell):
                continue
            if cell == player or not (_solid(cell + Vector2i.DOWN) or _ladder(cell)):
                continue
            if cell.distance_to(player) < 9.0:
                continue
            candidates.append(cell)

    candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
        return a.distance_squared_to(player) > b.distance_squared_to(player)
    )

    var used: Array[Vector2i] = []
    for i in range(enemies.size()):
        var placed := false
        for candidate in candidates:
            if not used.has(candidate):
                enemies[i] = candidate
                used.append(candidate)
                placed = true
                break
        if not placed:
            # Fallback to the far corner; gravity will settle the guard naturally.
            enemies[i] = Vector2i(COLS - 2, 1)

func _draw() -> void:
    var biome_index: int = clampi(level - 1, 0, BIOME_COLORS.size() - 1)
    var biome: Color = BIOME_COLORS[biome_index]
    if bg != null:
        draw_texture_rect(bg, Rect2(0, 0, 1280, 720), false, Color(0.82, 0.84, 0.88))
    else:
        draw_rect(Rect2(0, 0, 1280, 720), Color(0.10, 0.055, 0.035))
    _draw_biome_atmosphere(biome_index)
    _draw_biome_decorations(biome_index, biome)
    draw_rect(Rect2(10, 10, 1260, 700), Color(0.035, 0.025, 0.02), true)
    draw_rect(Rect2(15, 14, 1250, 690), biome.darkened(0.48), false, 5)
    for x in range(28, 1260, 24):
        draw_circle(Vector2(x, 24), 3, Color(0.12, 0.11, 0.09))
        draw_circle(Vector2(x, 694), 3, Color(0.12, 0.11, 0.09))
    draw_rect(Rect2(FIELD_X - 8, FIELD_Y - 8, COLS * TILE + 16, ROWS * TILE + 16), Color(0.06, 0.035, 0.025))
    draw_rect(Rect2(FIELD_X - 4, FIELD_Y - 4, COLS * TILE + 8, ROWS * TILE + 8), biome.darkened(0.25), false, 3)
    # Draw every solid tile with a biome-specific material. This is purely
    # visual: grid occupancy, digging, gravity and collision remain unchanged.
    for y in range(ROWS):
        for x in range(COLS):
            if bool(grid[y][x]):
                _draw_biome_block(Vector2i(x, y), biome_index)
    for tile in collapsing_tiles.keys():
        var cp: Vector2 = Vector2(FIELD_X + tile.x * TILE, FIELD_Y + tile.y * TILE)
        draw_rect(Rect2(cp.x, cp.y, TILE, TILE), Color(1.0, 0.25, 0.08, 0.45), true)
    # The exposed cavity has a dark inner face and a chipped rim.
    for hole_key in dig_holes.keys():
        var hp: Vector2 = Vector2(FIELD_X + hole_key.x * TILE, FIELD_Y + hole_key.y * TILE)
        draw_rect(Rect2(hp.x + 2.0, hp.y + 2.0, TILE - 4.0, TILE - 4.0), Color(0.025, 0.018, 0.014, 0.42), true)
        draw_line(hp + Vector2(2, 2), hp + Vector2(TILE - 2, 2), Color(0.92, 0.58, 0.25, 0.75), 2.0)
    for ladder_pos in ladders:
        _draw_ladder(ladder_pos, biome)
    for gold_pos in gold:
        _draw_gold(gold_pos)
    for i in range(enemies.size()):
        _draw_enemy(enemies[i], enemy_bosses[i] if i < enemy_bosses.size() else false)
    for bonus_pos in bonuses.keys():
        _draw_bonus(bonus_pos, str(bonuses[bonus_pos]))
    _draw_biome_hazard()
    _draw_player(player)
    _draw_hud(biome)
    if blackout_event:
        draw_rect(Rect2(FIELD_X, FIELD_Y, COLS * TILE, ROWS * TILE), Color(0.005, 0.004, 0.012, 0.88), true)
        # A small emergency light around the player preserves basic visibility.
        draw_circle(Vector2(FIELD_X + player.x * TILE + 20, FIELD_Y + player.y * TILE + 20), 105, Color(0.9, 0.72, 0.35, 0.12))
    if event_message_timer > 0.0 and event_name != "":
        draw_rect(Rect2(430, 52, 420, 42), Color(0.08, 0.035, 0.015, 0.9), true)
        draw_string(ThemeDB.fallback_font, Vector2(0, 81), event_name, HORIZONTAL_ALIGNMENT_CENTER, 1280, 23, Color(1.0, 0.76, 0.28))
    if menu_screen:
        _draw_main_menu()
    elif paused or game_over or won:
        _draw_overlay()
    elif level_intro > 0.0:
        _draw_level_intro(biome)
    _draw_fullscreen_button()

func _draw_biome_atmosphere(biome_index: int) -> void:
    # Multi-hue atmospheric layers: each world has a primary, secondary and accent color.
    match biome_index:
        0: # icy blue, pale cyan and snow-white
            draw_rect(Rect2(18, 18, 1244, 205), Color("#5eb6d8").darkened(0.28), true)
            draw_rect(Rect2(18, 190, 1244, 32), Color("#d8f6ff"), true)
            draw_rect(Rect2(18, 223, 1244, 4), Color("#86d8ee"), true)
        1: # jungle green, warm stone and leaf gold
            draw_rect(Rect2(18, 18, 1244, 205), Color("#284b38"), true)
            draw_rect(Rect2(18, 190, 1244, 32), Color("#82965b"), true)
            draw_rect(Rect2(18, 223, 1244, 4), Color("#c1a66b"), true)
        2: # violet, indigo and pink glow
            draw_rect(Rect2(18, 18, 1244, 205), Color("#211b42"), true)
            draw_rect(Rect2(18, 190, 1244, 32), Color("#68418c"), true)
            draw_rect(Rect2(18, 223, 1244, 4), Color("#d18cff"), true)
        3: # steel, hazard amber and rust
            draw_rect(Rect2(18, 18, 1244, 205), Color("#303b47"), true)
            draw_rect(Rect2(18, 190, 1244, 32), Color("#777f7e"), true)
            draw_rect(Rect2(18, 223, 1244, 4), Color("#d6a64b"), true)
        4: # sandstone, sunlit cream and terracotta
            draw_rect(Rect2(18, 18, 1244, 205), Color("#8a603e"), true)
            draw_rect(Rect2(18, 190, 1244, 32), Color("#d9b477"), true)
            draw_rect(Rect2(18, 223, 1244, 4), Color("#f0d49b"), true)
        5: # deep ocean, turquoise and coral
            draw_rect(Rect2(18, 18, 1244, 205), Color("#16465a"), true)
            draw_rect(Rect2(18, 190, 1244, 32), Color("#328b91"), true)
            draw_rect(Rect2(18, 223, 1244, 4), Color("#efaa83"), true)
        6: # charcoal, lava orange and molten gold
            draw_rect(Rect2(18, 18, 1244, 205), Color("#271f28"), true)
            draw_rect(Rect2(18, 190, 1244, 32), Color("#8f3828"), true)
            draw_rect(Rect2(18, 223, 1244, 4), Color("#ff9a42"), true)
        7: # navy, electric cyan and cosmic violet
            draw_rect(Rect2(18, 18, 1244, 205), Color("#172a45"), true)
            draw_rect(Rect2(18, 190, 1244, 32), Color("#315c83"), true)
            draw_rect(Rect2(18, 223, 1244, 4), Color("#53dbea"), true)
        8: # royal blue, gold and ivory
            draw_rect(Rect2(18, 18, 1244, 205), Color("#4d3a25"), true)
            draw_rect(Rect2(18, 190, 1244, 32), Color("#b58a37"), true)
            draw_rect(Rect2(18, 223, 1244, 4), Color("#ffe39a"), true)
        _: # copper, dark umber and turquoise mineral glints
            draw_rect(Rect2(18, 18, 1244, 205), Color("#4d2d27"), true)
            draw_rect(Rect2(18, 190, 1244, 32), Color("#a85f3e"), true)
            draw_rect(Rect2(18, 223, 1244, 4), Color("#6fc0ae"), true)

func _draw_biome_hazard() -> void:
    if biome_hazard_cells.is_empty() or (biome_hazard_warning <= 0.0 and biome_hazard_active <= 0.0):
        return
    var warning_phase: float = 0.5 + 0.5 * sin(anim * 10.0)
    for cell in biome_hazard_cells:
        var rect: Rect2 = Rect2(FIELD_X + cell.x * TILE + 2, FIELD_Y + cell.y * TILE + 2, TILE - 4, TILE - 4)
        if biome_hazard_warning > 0.0:
            draw_rect(rect, Color(biome_hazard_color.r, biome_hazard_color.g, biome_hazard_color.b, 0.12 + warning_phase * 0.20), true)
            draw_rect(rect, biome_hazard_color, false, 3.0)
            draw_circle(rect.position + rect.size * 0.5, 5.0 + warning_phase * 3.0, biome_hazard_color)
        else:
            draw_rect(rect, Color(biome_hazard_color.r, biome_hazard_color.g, biome_hazard_color.b, 0.22), true)
            draw_rect(rect, biome_hazard_color.lightened(0.18), false, 2.0)
            match level:
                1: # Ice: frost shards
                    for shard in range(3):
                        var sx: float = rect.position.x + 8.0 + float(shard) * 11.0
                        draw_line(Vector2(sx, rect.position.y + 8), Vector2(sx + 4, rect.position.y + 17), Color(0.88, 0.98, 1.0), 2.0)
                2: # Temple: cracked rune plate
                    draw_line(rect.position + Vector2(8, 8), rect.position + Vector2(20, 20), biome_hazard_color, 2.0)
                    draw_line(rect.position + Vector2(20, 20), rect.position + Vector2(29, 11), biome_hazard_color, 2.0)
                3: # Violet: expanding pulse rings
                    draw_arc(rect.position + rect.size * 0.5, 10.0 + warning_phase * 5.0, 0.0, TAU, 24, biome_hazard_color, 2.0)
                4: # Factory: steam jets
                    for jet in range(3):
                        var jx: float = rect.position.x + 9.0 + float(jet) * 10.0
                        draw_line(Vector2(jx, rect.position.y + 27), Vector2(jx + 2, rect.position.y + 8), Color(0.9, 0.96, 1.0, 0.85), 3.0)
                5: # Sand: sinking spiral
                    draw_arc(rect.position + rect.size * 0.5, 10.0, 0.0, TAU * 0.8, 20, biome_hazard_color, 2.0)
                6: # Water: directional current arrows
                    for arrow in range(2):
                        var ay: float = rect.position.y + 13.0 + float(arrow) * 13.0
                        draw_line(Vector2(rect.position.x + 7, ay), Vector2(rect.position.x + 30, ay), biome_hazard_color, 2.0)
                        draw_line(Vector2(rect.position.x + 25, ay - 4), Vector2(rect.position.x + 30, ay), biome_hazard_color, 2.0)
                7: # Fire: geyser plume
                    draw_colored_polygon(PackedVector2Array([rect.position + Vector2(8, 30), rect.position + Vector2(20, 5), rect.position + Vector2(32, 30)]), Color(1.0, 0.34, 0.08, 0.75))
                8: # Space: gravity field rings
                    draw_arc(rect.position + rect.size * 0.5, 12.0, 0.0, TAU, 24, biome_hazard_color, 2.0)
                    draw_circle(rect.position + rect.size * 0.5, 3.0, Color.WHITE)
                9: # Palace: false treasure glint
                    draw_circle(rect.position + rect.size * 0.5, 8.0, Color(1.0, 0.82, 0.25, 0.8))
                    draw_line(rect.position + Vector2(20, 5), rect.position + Vector2(20, 35), Color(1.0, 0.96, 0.65), 2.0)
                _: # Copper: falling rubble marker
                    draw_colored_polygon(PackedVector2Array([rect.position + Vector2(8, 9), rect.position + Vector2(18, 5), rect.position + Vector2(28, 12), rect.position + Vector2(23, 23), rect.position + Vector2(11, 22)]), Color(0.72, 0.38, 0.22, 0.9))
    if biome_hazard_warning > 0.0:
        draw_rect(Rect2(350, 98, 580, 34), Color(0.035, 0.025, 0.02, 0.9), true)
        draw_rect(Rect2(350, 98, 580, 34), biome_hazard_color, false, 2.0)
        draw_string(ThemeDB.fallback_font, Vector2(0, 121), "WARNING: " + biome_hazard_hint, HORIZONTAL_ALIGNMENT_CENTER, 1280, 17, Color.WHITE)
    elif biome_hazard_active > 0.0 and not biome_hazard_triggered:
        draw_rect(Rect2(430, 98, 420, 30), Color(0.035, 0.025, 0.02, 0.82), true)
        draw_string(ThemeDB.fallback_font, Vector2(0, 119), biome_hazard_name, HORIZONTAL_ALIGNMENT_CENTER, 1280, 16, biome_hazard_color)

func _draw_biome_decorations(biome_index: int, biome: Color) -> void:
    # Lightweight procedural scenery: each stage has its own recognizable motif.
    var accent: Color = biome.lightened(0.22)
    var dim: Color = biome.darkened(0.42)
    match biome_index:
        0: # Frost: icicles and snow crystals
            for i in range(13):
                var x: float = 34.0 + float(i) * 100.0
                draw_colored_polygon(PackedVector2Array([Vector2(x, 28), Vector2(x + 13, 28), Vector2(x + 6, 62 + float(i % 3) * 8)]), Color(0.55, 0.82, 1.0, 0.42))
                draw_circle(Vector2(x + 31, 92 + float(i % 4) * 29), 2.0, Color(0.82, 0.94, 1.0, 0.55))
        1: # Temple: mossy pillars and carved marks
            for i in range(8):
                var x: float = 48.0 + float(i) * 165.0
                draw_rect(Rect2(x, 38, 13, 78), Color(0.20, 0.43, 0.25, 0.38), true)
                draw_line(Vector2(x - 5, 48), Vector2(x + 18, 48), accent, 3.0)
                draw_line(Vector2(x + 3, 68), Vector2(x + 10, 78), Color(0.65, 0.85, 0.48, 0.5), 2.0)
        2: # Violet abyss: glowing crystal clusters
            for i in range(12):
                var x: float = 25.0 + float(i) * 105.0
                var y: float = 85.0 + float((i * 37) % 115)
                draw_colored_polygon(PackedVector2Array([Vector2(x, y + 18), Vector2(x + 10, y - 15), Vector2(x + 21, y + 18)]), Color(0.72, 0.40, 1.0, 0.34))
                draw_line(Vector2(x + 10, y - 12), Vector2(x + 10, y + 15), accent, 1.5)
        3: # Factory: pipes, rivets and warning stripes
            for i in range(7):
                var x: float = 55.0 + float(i) * 180.0
                draw_rect(Rect2(x, 32, 38, 8), Color(0.42, 0.49, 0.54, 0.48), true)
                draw_line(Vector2(x + 4, 40), Vector2(x + 4, 92), accent.darkened(0.25), 5.0)
                draw_circle(Vector2(x + 19, 36), 3.0, Color(0.95, 0.72, 0.28, 0.75))
        4: # Sand: dunes and sandstone bands
            for i in range(9):
                var x: float = float(i) * 150.0 - 20.0
                draw_arc(Vector2(x + 65, 135), 48.0, PI, TAU, 20, Color(0.92, 0.67, 0.36, 0.32), 3.0)
                draw_line(Vector2(x, 174), Vector2(x + 85, 174), Color(0.88, 0.65, 0.37, 0.24), 2.0)
        5: # Sunken city: bubbles and coral silhouettes
            for i in range(16):
                var x: float = 28.0 + float((i * 79) % 1200)
                var y: float = 60.0 + float((i * 43) % 130)
                draw_circle(Vector2(x, y), 3.0 + float(i % 3), Color(0.58, 0.91, 1.0, 0.30), false, 1.5)
                draw_line(Vector2(x - 8, 180), Vector2(x - 8, 195 + float(i % 4) * 5), Color(0.20, 0.64, 0.66, 0.35), 3.0)
        6: # Fire: embers and lava cracks
            for i in range(18):
                var x: float = 20.0 + float((i * 67) % 1230)
                var y: float = 55.0 + float((i * 31) % 135)
                draw_circle(Vector2(x, y), 2.0 + float(i % 3), Color(1.0, 0.38, 0.12, 0.55))
                if i % 3 == 0:
                    draw_line(Vector2(x, y + 10), Vector2(x + 9, y + 22), Color(1.0, 0.28, 0.08, 0.35), 2.0)
        7: # Space: stars and small orbital rings
            for i in range(30):
                var x: float = 22.0 + float((i * 97) % 1230)
                var y: float = 28.0 + float((i * 53) % 190)
                draw_circle(Vector2(x, y), 1.5 + float(i % 2), Color(0.78, 0.88, 1.0, 0.72))
            draw_arc(Vector2(1110, 125), 43.0, 0.0, TAU, 40, Color(0.38, 0.65, 1.0, 0.32), 2.0)
        8: # Golden palace: gold trim and diamond ornaments
            for i in range(10):
                var x: float = 35.0 + float(i) * 132.0
                draw_line(Vector2(x, 30), Vector2(x + 18, 48), Color(1.0, 0.82, 0.32, 0.48), 3.0)
                draw_line(Vector2(x + 18, 48), Vector2(x + 36, 30), Color(1.0, 0.82, 0.32, 0.48), 3.0)
                draw_circle(Vector2(x + 18, 48), 4.0, Color(1.0, 0.88, 0.48, 0.65))
        _: # Copper caves: ore seams and warm mineral flecks
            for i in range(15):
                var x: float = 25.0 + float((i * 83) % 1220)
                var y: float = 45.0 + float((i * 29) % 145)
                draw_line(Vector2(x, y), Vector2(x + 15, y + 7), Color(0.95, 0.48, 0.24, 0.38), 3.0)
                draw_circle(Vector2(x + 20, y + 12), 3.0, Color(1.0, 0.68, 0.34, 0.42))

func _draw_fullscreen_button() -> void:
    if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN:
        return
    var rect: Rect2 = Rect2(1178, 12, 90, 32)
    draw_rect(rect, Color(0.025, 0.02, 0.016, 0.62), true)
    draw_rect(rect, Color(0.72, 0.62, 0.48, 0.45), false, 1.0)
    draw_string(ThemeDB.fallback_font, Vector2(1187, 33), "↙ WINDOW", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.88, 0.82, 0.72, 0.82))

func _draw_platform_run(x: int, y: int, count: int, biome: Color) -> void:
    var rect: Rect2 = Rect2(FIELD_X + x * TILE, FIELD_Y + y * TILE, count * TILE, TILE)
    if ledge != null:
        draw_texture_rect(ledge, rect, false, biome)
    else:
        draw_rect(rect, biome.darkened(0.38))
        draw_rect(Rect2(rect.position.x, rect.position.y, rect.size.x, 8), biome.lightened(0.15))
    draw_line(rect.position + Vector2(0, 38), rect.position + Vector2(rect.size.x, 38), Color(0.12, 0.035, 0.02, 0.85), 3)
    draw_line(rect.position + Vector2(0, 1), rect.position + Vector2(rect.size.x, 1), biome.lightened(0.2), 2)


func _draw_biome_block(cell: Vector2i, biome_index: int) -> void:
    # Five coordinated hues per biome keep the material colorful rather than monochrome.
    var palettes: Array = [
        [Color("#8ccfe8"), Color("#d9f5ff"), Color("#4e9dbd"), Color("#a5c9e8"), Color("#f0fbff")], # ice
        [Color("#667d55"), Color("#b0a078"), Color("#354b36"), Color("#91a36a"), Color("#d1c28a")], # temple
        [Color("#563b79"), Color("#c18cff"), Color("#241b3c"), Color("#7252a8"), Color("#e5c7ff")], # violet
        [Color("#59646d"), Color("#d0a34a"), Color("#303941"), Color("#87959b"), Color("#c45e43")], # factory
        [Color("#bd925b"), Color("#f0d39a"), Color("#805b38"), Color("#d6ad70"), Color("#a66f45")], # sand
        [Color("#397f83"), Color("#8bd9cf"), Color("#204d5c"), Color("#4d9eae"), Color("#f0c98b")], # sunken
        [Color("#39343a"), Color("#f07835"), Color("#17171e"), Color("#a7442e"), Color("#ffc05a")], # magma
        [Color("#35475d"), Color("#4dd7e8"), Color("#182638"), Color("#8a72d6"), Color("#c8eaff")], # space
        [Color("#b28a35"), Color("#f4d36b"), Color("#70501d"), Color("#fff0a1"), Color("#9b6330")], # palace
        [Color("#98553b"), Color("#d58a55"), Color("#583323"), Color("#c17a52"), Color("#e6bb79")]  # copper
    ]
    var palette: Array = palettes[clampi(biome_index, 0, palettes.size() - 1)]
    var variant: int = posmod(cell.x * 7 + cell.y * 11 + biome_index * 3, 3)
    var base: Color = palette[variant]
    var accent: Color = palette[(variant + 1) % palette.size()]
    var shadow: Color = palette[(variant + 2) % palette.size()]
    var secondary: Color = palette[(variant + 3) % palette.size()]
    var rect := Rect2(FIELD_X + cell.x * TILE, FIELD_Y + cell.y * TILE, TILE, TILE)

    # Shaded tile body and bevels create a detailed pixel-art material.
    draw_rect(rect, base, true)
    draw_rect(Rect2(rect.position.x + 1, rect.position.y + 1, TILE - 2, 4), accent, true)
    draw_line(rect.position + Vector2(1, 5), rect.position + Vector2(1, TILE - 2), accent.lightened(0.10), 2.0)
    draw_line(rect.position + Vector2(2, TILE - 2), rect.position + Vector2(TILE - 2, TILE - 2), shadow, 3.0)
    draw_line(rect.position + Vector2(TILE - 2, 2), rect.position + Vector2(TILE - 2, TILE - 2), shadow.darkened(0.12), 2.0)
    draw_rect(Rect2(rect.position.x + 2, rect.position.y + 7, TILE - 4, TILE - 10), base.darkened(0.08), false, 1.0)
    draw_line(rect.position + Vector2(6, TILE - 7), rect.position + Vector2(17, TILE - 7), secondary, 2.0)

    match biome_index:
        0: # Ice: frost veins and small glints.
            draw_line(rect.position + Vector2(7, 12), rect.position + Vector2(17, 20), accent.lightened(0.22), 2.0)
            draw_line(rect.position + Vector2(17, 20), rect.position + Vector2(12, 31), accent, 2.0)
            draw_line(rect.position + Vector2(17, 20), rect.position + Vector2(29, 13), accent, 2.0)
            draw_circle(rect.position + Vector2(29, 29), 2.0, Color("#e8fbff"))
        1: # Temple: moss cap, carved grooves and roots.
            draw_line(rect.position + Vector2(4, 10), rect.position + Vector2(35, 10), Color("#b2c47a"), 3.0)
            draw_line(rect.position + Vector2(11, 16), rect.position + Vector2(11, 29), shadow, 2.0)
            draw_line(rect.position + Vector2(11, 29), rect.position + Vector2(19, 33), accent, 2.0)
            if variant == 1:
                draw_circle(rect.position + Vector2(30, 8), 3.0, Color("#527a42"))
        2: # Violet crystal: angular glowing facets.
            var crystal := PackedVector2Array([rect.position + Vector2(8, 29), rect.position + Vector2(15, 11), rect.position + Vector2(22, 27)])
            draw_colored_polygon(crystal, Color(0.77, 0.57, 1.0, 0.78))
            draw_line(rect.position + Vector2(15, 12), rect.position + Vector2(15, 29), Color("#ead8ff"), 1.5)
            draw_line(rect.position + Vector2(25, 13), rect.position + Vector2(33, 21), accent, 2.0)
        3: # Factory: rivets, seams and warning paint.
            draw_line(rect.position + Vector2(4, 19), rect.position + Vector2(36, 19), shadow.lightened(0.25), 2.0)
            draw_circle(rect.position + Vector2(7, 8), 2.0, accent)
            draw_circle(rect.position + Vector2(33, 8), 2.0, accent)
            if variant == 2:
                for stripe in range(4):
                    draw_line(rect.position + Vector2(8 + stripe * 7, 25), rect.position + Vector2(13 + stripe * 7, 32), Color("#e5b64a"), 2.0)
        4: # Sandstone: layered sediment and chisel marks.
            draw_line(rect.position + Vector2(4, 15), rect.position + Vector2(35, 15), accent, 2.0)
            draw_line(rect.position + Vector2(7, 28), rect.position + Vector2(30, 25), shadow.lightened(0.18), 2.0)
            draw_line(rect.position + Vector2(14, 8), rect.position + Vector2(19, 11), accent, 1.0)
        5: # Sunken city: coral flecks and shell-like arcs.
            draw_arc(rect.position + Vector2(20, 23), 8.0, PI, TAU, 12, accent, 2.0)
            draw_circle(rect.position + Vector2(9, 12), 2.5, Color("#b6eee0"))
            draw_circle(rect.position + Vector2(31, 31), 2.0, Color("#9ce0e5"))
        6: # Magma basalt: glowing fissures.
            draw_line(rect.position + Vector2(7, 8), rect.position + Vector2(18, 19), Color("#ff9a42"), 3.0)
            draw_line(rect.position + Vector2(18, 19), rect.position + Vector2(12, 32), Color("#ff6a2c"), 2.0)
            draw_line(rect.position + Vector2(18, 19), rect.position + Vector2(32, 13), Color("#ffb04d"), 2.0)
        7: # Space alloy: neon circuitry and panel bolts.
            draw_line(rect.position + Vector2(7, 13), rect.position + Vector2(25, 13), accent, 2.0)
            draw_line(rect.position + Vector2(25, 13), rect.position + Vector2(25, 29), accent, 2.0)
            draw_circle(rect.position + Vector2(8, 31), 2.0, Color("#7df5ff"))
            draw_circle(rect.position + Vector2(32, 7), 2.0, Color("#7df5ff"))
        8: # Golden marble: ornamental inlay and gem glint.
            draw_line(rect.position + Vector2(6, 12), rect.position + Vector2(20, 6), accent, 2.0)
            draw_line(rect.position + Vector2(20, 6), rect.position + Vector2(34, 12), accent, 2.0)
            draw_colored_polygon(PackedVector2Array([rect.position + Vector2(29, 20), rect.position + Vector2(33, 25), rect.position + Vector2(29, 30), rect.position + Vector2(25, 25)]), Color("#fff0a1"))
        _: # Copper ore: mineral seams and flecks.
            draw_line(rect.position + Vector2(5, 25), rect.position + Vector2(15, 17), Color("#f0a06a"), 3.0)
            draw_line(rect.position + Vector2(15, 17), rect.position + Vector2(28, 22), Color("#e5a16b"), 2.0)
            draw_circle(rect.position + Vector2(31, 10), 3.0, Color("#f0b47a"))

    # Subtle grout keeps neighboring blocks readable as separate tiles.
    draw_rect(rect, Color(0.035, 0.025, 0.035, 0.30), false, 1.0)

func _draw_ladder(c: Vector2i, biome: Color) -> void:
    var p: Vector2 = Vector2(FIELD_X + c.x * TILE + 3, FIELD_Y + c.y * TILE)
    if ladder_tex != null:
        draw_texture_rect(ladder_tex, Rect2(p.x, p.y, 34, TILE), false, biome.lightened(0.18))
    else:
        draw_line(p + Vector2(8, 0), p + Vector2(8, 40), Color(0.75, 0.72, 0.62), 3)
        draw_line(p + Vector2(26, 0), p + Vector2(26, 40), Color(0.75, 0.72, 0.62), 3)
        for yy in range(5, 40, 9):
            draw_line(p + Vector2(8, yy), p + Vector2(26, yy), Color(0.8, 0.78, 0.68), 2)


func _draw_player(c: Vector2i) -> void:
    var p: Vector2 = Vector2(FIELD_X + c.x * TILE - 3, FIELD_Y + c.y * TILE - 9)
    var moving: bool = player_motion != "idle"
    var phase: float = sin(anim * 13.0 + player_step_phase * 1.7)
    var bob: float = 0.0
    var sway: float = 0.0
    if player_motion == "climb":
        # Clear alternating climbing cycle while keeping the original hero artwork.
        var climb_phase: float = sin(anim * 13.0 + player_step_phase * 1.5)
        bob = climb_phase * 3.0
        sway = climb_phase * 1.5
    elif player_motion == "walk":
        bob = absf(phase) * 1.5
    elif player_motion == "fall":
        bob = 2.0
    elif player_motion == "dig":
        bob = absf(sin((0.24 - dig_animation_timer) * 13.0)) * 1.0
    # Death starts visibly on the very first frame: keep the hero full-sized,
    # shake rapidly and flash red instead of shrinking into nothing.
    var death_shake: float = sin(death_timer * 58.0) * 5.0 if dying else 0.0
    var dest: Rect2 = Rect2(p.x + sway + death_shake, p.y + bob, 48.0, 54.0)
    var hero_tint: Color = Color(1.0, 0.28, 0.22, 1.0) if dying and int(death_timer * 18.0) % 2 == 0 else Color.WHITE
    if hero_tex != null:
        if facing < 0:
            draw_set_transform(Vector2(dest.position.x + dest.size.x, dest.position.y), 0.0, Vector2(-1, 1))
            draw_texture_rect(hero_tex, Rect2(0, 0, dest.size.x, dest.size.y), false, hero_tint)
            draw_set_transform(Vector2.ZERO)
        else:
            draw_texture_rect(hero_tex, dest, false, hero_tint)
    else:
        draw_circle(p + Vector2(20, 20), 12, Color(0.8, 0.6, 0.35))
    # Refined independent leg cycle: alternating knees and feet, with a
    # planted-foot feel instead of two straight swinging lines.
    if player_motion == "walk":
        var walk_t: float = anim * 16.0 + player_step_phase * 1.7
        var leg_a: float = sin(walk_t) * 7.0
        var leg_b: float = sin(walk_t + PI) * 7.0
        var hip_walk: Vector2 = Vector2(p.x + 23.0 + sway, p.y + 39.0 + bob)
        var knee_a: Vector2 = hip_walk + Vector2(-5.0 + leg_a * 0.35, 7.0)
        var knee_b: Vector2 = hip_walk + Vector2(5.0 + leg_b * 0.35, 7.0)
        draw_line(hip_walk + Vector2(-4, 0), knee_a, Color(0.16, 0.20, 0.24), 4.0)
        draw_line(hip_walk + Vector2(4, 0), knee_b, Color(0.16, 0.20, 0.24), 4.0)
        draw_line(knee_a, knee_a + Vector2(leg_a, 5.0 - absf(leg_a) * 0.25), Color(0.10, 0.13, 0.17), 4.0)
        draw_line(knee_b, knee_b + Vector2(leg_b, 5.0 - absf(leg_b) * 0.25), Color(0.10, 0.13, 0.17), 4.0)
        draw_line(knee_a + Vector2(leg_a, 5.0), knee_a + Vector2(leg_a + 4.0, 5.0), Color(0.07, 0.08, 0.10), 3.0)
        draw_line(knee_b + Vector2(leg_b, 5.0), knee_b + Vector2(leg_b + 4.0, 5.0), Color(0.07, 0.08, 0.10), 3.0)
    elif player_motion == "fall":
        var fall_splay: float = sin(anim * 9.0) * 3.0
        var hip_fall: Vector2 = Vector2(p.x + 23.0, p.y + 39.0)
        draw_line(hip_fall + Vector2(-4, 0), hip_fall + Vector2(-9.0 - fall_splay, 9), Color(0.12, 0.16, 0.20), 4.0)
        draw_line(hip_fall + Vector2(4, 0), hip_fall + Vector2(9.0 + fall_splay, 9), Color(0.12, 0.16, 0.20), 4.0)
    # Tool swing during excavation. The pickaxe arcs toward the target brick.
    if dig_animation_timer > 0.0:
        var progress: float = 1.0 - dig_animation_timer / 0.24
        var shoulder: Vector2 = Vector2(p.x + (33.0 if facing > 0 else 14.0), p.y + 27.0 + bob)
        var hand: Vector2 = shoulder + Vector2(float(facing) * (8.0 + 8.0 * progress), -5.0 + 12.0 * sin(progress * PI))
        var tool_tip: Vector2 = hand + Vector2(float(facing) * 9.0, 7.0 + 8.0 * sin(progress * PI))
        draw_line(shoulder, hand, Color(0.78, 0.57, 0.39), 4.0)
        draw_line(hand, tool_tip, Color(0.45, 0.32, 0.22), 3.0)
        draw_line(tool_tip + Vector2(-4.0, -3.0), tool_tip + Vector2(4.0, 3.0), Color(0.72, 0.75, 0.78), 4.0)
        draw_line(tool_tip + Vector2(-4.0, 3.0), tool_tip + Vector2(4.0, -3.0), Color(0.72, 0.75, 0.78), 4.0)
    # Extra limb motion makes climbing readable without recoloring/replacing the original skin.
    if player_motion == "climb":
        var a: float = sin(anim * 13.0 + player_step_phase * 1.5)
        var cx: float = p.x + 23.0 + sway
        var cy: float = p.y + 25.0 + bob
        draw_line(Vector2(cx - 9, cy), Vector2(cx - 13, cy - 8.0 * a), Color(0.82, 0.61, 0.43), 3.0)
        draw_line(Vector2(cx + 9, cy), Vector2(cx + 13, cy + 8.0 * a), Color(0.82, 0.61, 0.43), 3.0)
        draw_line(Vector2(cx - 5, cy + 16), Vector2(cx - 8, cy + 24.0 + 4.0 * a), Color(0.18, 0.23, 0.27), 4.0)
        draw_line(Vector2(cx + 5, cy + 16), Vector2(cx + 8, cy + 24.0 - 4.0 * a), Color(0.18, 0.23, 0.27), 4.0)


func _draw_gold(c: Vector2i) -> void:
    # Draw one collectible gold piece centered inside its tile.
    var p: Vector2 = Vector2(FIELD_X + c.x * TILE, FIELD_Y + c.y * TILE)
    var rect: Rect2 = Rect2(p.x + 5.0, p.y + 5.0, 30.0, 30.0)
    if gold_tex != null:
        draw_texture_rect(gold_tex, rect, false)
    else:
        draw_circle(p + Vector2(20.0, 20.0), 11.0, Color(1.0, 0.72, 0.18))
        draw_circle(p + Vector2(16.0, 15.0), 3.0, Color(1.0, 0.92, 0.55))

func _draw_enemy(c: Vector2i, is_boss: bool = false) -> void:
    # Keep the original human guard skin; only scale it down slightly.
    var p: Vector2 = Vector2(FIELD_X + c.x * TILE + 2, FIELD_Y + c.y * TILE + 1)
    var phase: float = sin(anim * 11.0 + float(c.x) * 0.7 + enemy_step_phase)
    var bob: float = absf(phase) * 1.2
    var enemy_size: Vector2 = Vector2(44.0, 50.0) if is_boss else Vector2(36.0, 42.0)
    var dest: Rect2 = Rect2(p.x - (enemy_size.x - 36.0) * 0.5, p.y + bob - (enemy_size.y - 42.0), enemy_size.x, enemy_size.y)
    var tint: Color = Color(1.0, 0.72, 0.62) if is_boss else Color.WHITE
    if guard_tex != null:
        draw_texture_rect(guard_tex, dest, false, tint)
    else:
        draw_circle(dest.position + Vector2(18, 14), 7, Color(0.78, 0.2, 0.15))
    if is_boss:
        draw_rect(Rect2(dest.position.x + 7, dest.position.y - 5, dest.size.x - 14, 4), Color(0.88, 0.23, 0.12))
    # Animate the guard's legs only while it is actually moving.
    if enemy_run_timer > 0.0:
        var stride: float = sin(anim * 24.0 + enemy_step_phase * 2.0) * 5.0
        var hip: Vector2 = dest.position + Vector2(18, 29)
        draw_line(hip + Vector2(-4, 0), hip + Vector2(-6 - stride, 10), Color(0.16, 0.14, 0.13), 4.0)
        draw_line(hip + Vector2(4, 0), hip + Vector2(6 + stride, 10), Color(0.16, 0.14, 0.13), 4.0)
        draw_line(hip + Vector2(-6 - stride, 10), hip + Vector2(-2 - stride, 11), Color(0.07, 0.06, 0.05), 3.0)
        draw_line(hip + Vector2(6 + stride, 10), hip + Vector2(11 + stride, 11), Color(0.07, 0.06, 0.05), 3.0)

func _draw_bonus(c: Vector2i, kind: String) -> void:
    var center: Vector2 = Vector2(FIELD_X + c.x * TILE + 20, FIELD_Y + c.y * TILE + 20)
    var color: Color = Color(0.94, 0.78, 0.22)
    var symbol: String = "B"
    if kind == "clock":
        color = Color(0.48, 0.78, 1.0)
        symbol = "T"
    elif kind == "heart":
        color = Color(0.88, 0.25, 0.20)
        symbol = "+"
    draw_rect(Rect2(center.x - 11, center.y - 11, 22, 22), Color(0.12, 0.08, 0.04), true)
    draw_rect(Rect2(center.x - 11, center.y - 11, 22, 22), color, false, 2.0)
    draw_string(ThemeDB.fallback_font, center + Vector2(-5, 6), symbol, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, color)

func _draw_hud(biome: Color) -> void:
    if metal != null:
        draw_texture_rect(metal, Rect2(0, 650, 1280, 70), false)
    draw_rect(Rect2(18, 656, 1244, 48), Color(0.035, 0.03, 0.025, 0.94))
    draw_line(Vector2(20, 657), Vector2(1260, 657), biome.lightened(0.15), 2)
    var font: Font = ThemeDB.fallback_font
    draw_string(font, Vector2(38, 687), "LIVES", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(0.95, 0.83, 0.63))
    for heart_index in range(3):
        var heart_color: Color = Color(1.0, 0.18, 0.24) if heart_index < lives else Color(0.30, 0.22, 0.20)
        var hx: float = 112.0 + heart_index * 28.0
        draw_circle(Vector2(hx - 4.0, 678.0), 6.0, heart_color)
        draw_circle(Vector2(hx + 4.0, 678.0), 6.0, heart_color)
        draw_colored_polygon(PackedVector2Array([Vector2(hx - 10.0, 680.0), Vector2(hx + 10.0, 680.0), Vector2(hx, 692.0)]), heart_color)
    draw_string(font, Vector2(280, 687), "LEVEL  %02d/%02d" % [level, LEVEL_COUNT], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.95, 0.83, 0.63))
    draw_string(font, Vector2(500, 687), "SCORE  %07d" % score, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.95, 0.83, 0.63))
    draw_string(font, Vector2(790, 687), "TIME  %03d" % seconds, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.95, 0.83, 0.63))
    draw_string(font, Vector2(1030, 687), "GOLD  %02d" % gold.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 0.72, 0.3))
    draw_string(font, Vector2(835, 632), "SPACE / Z: DIG RIGHT    X: DIG LEFT", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.94, 0.82, 0.65))
    draw_string(font, Vector2(48, 632), "BEST  %07d" % high_score, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.96, 0.83, 0.55))
    if speed_boost_timer > 0.0:
        draw_string(font, Vector2(280, 632), "BOOTS %.0f" % ceilf(speed_boost_timer), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 0.82, 0.25))
    if freeze_timer > 0.0:
        draw_string(font, Vector2(410, 632), "GUARDS FROZEN %.0f" % ceilf(freeze_timer), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.5, 0.82, 1.0))
    if enemy_speed_event > 1.0:
        draw_string(font, Vector2(570, 632), "GUARD RUSH!", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 0.35, 0.2))


func _draw_main_menu() -> void:
    draw_rect(Rect2(0, 0, 1280, 720), Color(0.01, 0.006, 0.003, 0.88), true)
    draw_rect(Rect2(250, 150, 780, 430), Color(0.10, 0.055, 0.028, 0.98), true)
    draw_rect(Rect2(250, 150, 780, 430), Color(0.82, 0.54, 0.22), false, 5)
    draw_string(ThemeDB.fallback_font, Vector2(0, 270), "LODE RUNNER", HORIZONTAL_ALIGNMENT_CENTER, 1280, 58, Color(1.0, 0.76, 0.28))
    draw_string(ThemeDB.fallback_font, Vector2(0, 325), "10 BIOMES EDITION", HORIZONTAL_ALIGNMENT_CENTER, 1280, 24, Color(0.94, 0.82, 0.65))
    draw_rect(Rect2(470, 405, 340, 76), Color(0.58, 0.25, 0.07), true)
    draw_rect(Rect2(470, 405, 340, 76), Color(1.0, 0.72, 0.32), false, 3)
    draw_string(ThemeDB.fallback_font, Vector2(0, 453), "PLAY", HORIZONTAL_ALIGNMENT_CENTER, 1280, 30, Color(1.0, 0.93, 0.72))
    draw_string(ThemeDB.fallback_font, Vector2(0, 525), "ESC: PAUSE / RESUME", HORIZONTAL_ALIGNMENT_CENTER, 1280, 18, Color(0.82, 0.75, 0.62))

func _draw_overlay() -> void:
    draw_rect(Rect2(0, 0, 1280, 720), Color(0.015, 0.008, 0.004, 0.82), true)
    draw_rect(Rect2(300, 190, 680, 360), Color(0.10, 0.055, 0.028, 0.98), true)
    draw_rect(Rect2(300, 190, 680, 360), Color(0.76, 0.48, 0.22), false, 5)
    var title: String = "PAUSED" if paused else ("ALL LEVELS CLEARED" if won else "TRY AGAIN")
    draw_string(ThemeDB.fallback_font, Vector2(0, 285), title, HORIZONTAL_ALIGNMENT_CENTER, 1280, 42, Color(1, 0.76, 0.39))
    var subtitle: String = "Press ESC to continue" if paused else ("You conquered every biome" if won else "The guards caught you")
    draw_string(ThemeDB.fallback_font, Vector2(0, 335), subtitle, HORIZONTAL_ALIGNMENT_CENTER, 1280, 22, Color(0.88, 0.79, 0.64))
    draw_rect(Rect2(470, 405, 340, 70), Color(0.58, 0.25, 0.07), true)
    draw_rect(Rect2(470, 405, 340, 70), Color(1, 0.72, 0.32), false, 3)
    draw_string(ThemeDB.fallback_font, Vector2(0, 450), "RETRY  [R]" if not paused else "RESUME  [ESC]", HORIZONTAL_ALIGNMENT_CENTER, 1280, 25, Color(1, 0.9, 0.7))

func _draw_level_intro(biome: Color) -> void:
    draw_rect(Rect2(0, 0, 1280, 720), Color(0.01, 0.008, 0.006, 0.58), true)
    draw_string(ThemeDB.fallback_font, Vector2(0, 285), "LEVEL %02d" % level, HORIZONTAL_ALIGNMENT_CENTER, 1280, 34, Color(1, 0.85, 0.65))
    draw_string(ThemeDB.fallback_font, Vector2(0, 330), BIOME_NAMES[(level - 1) % BIOME_NAMES.size()], HORIZONTAL_ALIGNMENT_CENTER, 1280, 28, biome.lightened(0.2))
    draw_string(ThemeDB.fallback_font, Vector2(0, 390), "GET READY  %.0f" % ceilf(level_intro), HORIZONTAL_ALIGNMENT_CENTER, 1280, 24, Color(1, 0.92, 0.78))
