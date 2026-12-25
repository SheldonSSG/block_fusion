extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run_tests")

func _run_tests() -> void:
	print("BLOCK FUSION DIAGNOSTIC TEST RUN")
	var game: Variant = Control.new()
	game.set_script(load("res://scripts/main.gd"))
	game.size = Vector2(720, 1000)
	root.add_child(game)
	await process_frame
	game._start_level(1)

	_expect(game.board.size() == 10, "board has 10 rows")
	_expect(game.board.size() == 10 and game.board[0].size() == 10, "board is 10x10")
	_expect(game._find_auto_matches().is_empty(), "new board has no automatic straight matches")
	_expect(game._has_available_move(), "new board always has a legal chain")

	game.board[0][0] = -1
	game.board[1][1] = -1
	game.board[2][2] = -1
	game._reshuffle_board()
	_expect(game._find_auto_matches().is_empty(), "reshuffled board has no automatic straight matches")
	_expect(game._has_available_move(), "reshuffled board has a legal chain")
	_expect(game.board[0][0] == -1 and game.board[1][1] == -1 and game.board[2][2] == -1, "reshuffle preserves obstacle positions")

	game.board.clear()
	for y in range(10):
		var row: Array = []
		for x in range(10):
			row.append((x % 2) + (y % 2) * 2)
		game.board.append(row)
	game.board[2][2] = 0
	game.board[2][3] = 0
	game.board[3][2] = 0
	_expect(game._has_available_move(), "8-direction L-shaped chain is a valid move")

	game.board.clear()
	for y in range(10):
		var row: Array = []
		for x in range(10):
			row.append((x % 2) + (y % 2) * 2)
		game.board.append(row)
	_expect(not game._has_available_move(), "board without adjacent equal elements has no move")

	game.board.clear()
	for y in range(10):
		var row: Array = []
		for x in range(10):
			row.append(1)
		game.board.append(row)
	game.board[0][0] = 0
	game.board[0][1] = 0
	game.board[0][2] = 0
	game.board[4][4] = 2
	game.board[5][5] = 2
	game.board[6][6] = 2
	var matches: Array = game._find_auto_matches()
	_expect(matches.has(Vector2i(0, 0)) and matches.has(Vector2i(0, 2)), "horizontal automatic match is detected")
	_expect(matches.has(Vector2i(4, 4)) and matches.has(Vector2i(6, 6)), "diagonal automatic match is detected")

	game.board.clear()
	for y in range(10):
		var row: Array = []
		for x in range(10):
			row.append(0)
		game.board.append(row)
	game.board[5][5] = -1
	game.obstacles_left = 1
	var blast_cells: Array[Vector2i] = [Vector2i(4, 4), Vector2i(4, 5)]
	game._damage_adjacent_obstacles(blast_cells)
	_expect(game.board[5][5] == -2 and game.obstacles_left == 0, "one obstacle is removed only once when several blast cells touch it")

	game.board.clear()
	for y in range(10):
		var row: Array = []
		for x in range(10):
			row.append(1)
		game.board.append(row)
	game.board[9][0] = -2
	game.board[8][0] = -2
	game.board[7][0] = -1
	game._collapse_board()
	var valid_board: bool = game.board.size() == 10
	for row in game.board:
		valid_board = valid_board and row.size() == 10
		for cell in row:
			valid_board = valid_board and int(cell) != -2
	_expect(valid_board, "gravity leaves a complete board without removed-cell markers")

	game.unlocked_level = 5
	game.best_stars = {1: 2, 2: 1}
	game._apply_progress_payload({"unlocked_level": 3, "best_stars": {"1": 3, "3": 2}})
	_expect(game.unlocked_level == 5, "cloud progress cannot roll back local unlocked level")
	_expect(game.best_stars[1] == 3 and game.best_stars[3] == 2, "cloud stars merge by best result")

	game.size = Vector2(720, 1000)
	game.show_map()
	var map_first_y: float = game.level_buttons[0].position.y
	game._scroll_map(80.0)
	_expect(game.map_scroll > 0.0 and game.level_buttons[0].position.y < map_first_y, "level map scroll moves the map content")
	game.map_scroll = 0.0
	game._update_map_scroll()
	game._toggle_account_panel()
	_expect(game.account_guest_button.visible and not game.account_logout_button.visible, "guest option is available when signed out")
	game._continue_as_guest()
	game.unlocked_level = 5
	game._logout_account()
	_expect(game.unlocked_level == 5, "logging out preserves local guest progress")

	var levels_valid := true
	for level in range(1, 101):
		var data: Dictionary = game._get_level_data(level)
		var kind := int(data.get("type", -1))
		levels_valid = levels_valid and kind >= 0 and kind <= 3
		if kind == 0:
			levels_valid = levels_valid and int(data.get("obstacles", -1)) == 0
		if kind == 2:
			levels_valid = levels_valid and int(data.get("obstacles", 0)) > 0
		if kind == 3:
			levels_valid = levels_valid and int(data.get("boss_hp", 0)) > 0
		if kind == 1:
			levels_valid = levels_valid and int(data.get("target_score", 99999)) <= 1600
			levels_valid = levels_valid and float(data.get("time", 0.0)) >= 50.0
		if level >= 11 and level <= 30 and kind == 2:
			levels_valid = levels_valid and int(data.get("move_limit", 0)) >= 15
			levels_valid = levels_valid and int(data.get("move_limit", 99)) <= 20
		elif not (level >= 11 and level <= 30 and kind == 2):
			levels_valid = levels_valid and int(data.get("move_limit", 0)) == 0
	_expect(levels_valid, "all 100 levels have valid mission data and move limits")

	# A timed mission must stop on timeout and a retry must fully reset its state.
	print("TEST PHASE: timed retry begin")
	game._start_level(2)
	_expect(int(game.level_data.type) == 1, "level 2 is a timed mission")
	game._process(float(game.level_data.time) + 1.0)
	_expect(game.level_failed, "timed mission fails when its timer expires")
	game._on_action_pressed()
	_expect(not game.level_failed and game.elapsed == 0.0 and game.moves == 0, "retry resets timed mission state")
	print("TEST PHASE: timed retry end")

	# Boss damage is applied for each cleared element in the selected chain.
	print("TEST PHASE: boss damage begin")
	game._start_level(10)
	_expect(int(game.level_data.type) == 3 and game.boss_hp > 0, "level 10 starts with a boss")
	game.board.clear()
	for y in range(10):
		var row: Array = []
		for x in range(10):
			row.append((x + 2 * y) % 4)
		game.board.append(row)
	game.board[0][0] = 0
	game.board[0][1] = 0
	game.board[1][0] = 0
	game.chain.clear()
	game.chain.append(Vector2i(0, 0))
	game.chain.append(Vector2i(1, 0))
	game.chain.append(Vector2i(0, 1))
	var boss_hp_before: int = game.boss_hp
	game._resolve_chain()
	_expect(game.boss_hp < boss_hp_before, "clearing a chain damages the boss")
	_expect(game.moves == 1, "a completed chain counts as one move")
	print("TEST PHASE: boss damage end")

	# A completed all-cells mission awards progress and unlocks the next level.
	print("TEST PHASE: level completion begin")
	game._start_level(1)
	game.visited_cells.clear()
	for y in range(10):
		var visit_row: Array = []
		for x in range(10):
			visit_row.append(true)
		game.visited_cells.append(visit_row)
	game._check_win()
	_expect(game.level_won and game.unlocked_level >= 2, "completing all 100 cells wins and unlocks the next level")
	print("TEST PHASE: level completion end")

	if failures.is_empty():
		print("BLOCK FUSION LOGIC TESTS: PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _expect(condition: bool, description: String) -> void:
	if condition:
		print("PASS: " + description)
	else:
		failures.append("FAIL: " + description)
