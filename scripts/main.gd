extends Control

const GRID := 10
const ELEMENT_COLORS := [Color("#38bde8"), Color("#ff7547"), Color("#8bc65a"), Color("#f5d34f")]
const ELEMENT_NAMES := ["ВОДА", "ОГОНЬ", "ЗЕМЛЯ", "МОЛНИЯ"]
const BG := Color("#10182b")
const PANEL := Color("#1c2942")
const TEXT := Color("#f4f6ff")
const MUTED := Color("#a8b5ce")

var screen := "map"
var current_level := 1
var unlocked_level := 1
var board: Array = []
var visited_cells: Array = []
var chain: Array[Vector2i] = []
var dragging := false
var board_rect := Rect2()
var cell_size := 0.0
var elapsed := 0.0
var time_limit := 60.0
var moves := 0
var score := 0
var boss_hp := 0
var boss_max_hp := 0
var obstacles_left := 0
var level_won := false
var level_failed := false
var message := ""
var message_timer := 0.0
var level_data: Dictionary = {}
var map_scroll := 0.0
var map_content_height := 0.0
var map_item_positions: Array[Vector2] = []
var map_touch_active := false
var map_touch_last_y := 0.0
var map_touch_start_y := 0.0
var map_touch_scrolling := false
var status_refresh_timer := 0.0
var best_stars: Dictionary = {}
var account_button: Button
var account_panel: PanelContainer
var account_username_input: LineEdit
var account_password_input: LineEdit
var account_status_label: Label
var account_guest_button: Button
var account_logout_button: Button

var title_label: Label
var subtitle_label: Label
var action_button: Button
var back_button: Button
var status_label: Label
var level_buttons: Array[Control] = []

func _ready() -> void:
	_randomize_board_seed()
	_load_progress()
	_build_ui()
	show_map()
	await AccountService.wait_until_initialized()
	if AccountService.is_authenticated():
		_sync_cloud_on_start()

func _load_progress() -> void:
	var save := ConfigFile.new()
	if save.load("user://block_fusion_save.cfg") != OK:
		return
	unlocked_level = clampi(int(save.get_value("progress", "unlocked_level", 1)), 1, 100)
	var saved_stars: Dictionary = save.get_value("progress", "best_stars", {})
	best_stars.clear()
	for key in saved_stars.keys():
		best_stars[int(key)] = clampi(int(saved_stars[key]), 0, 3)

func _save_progress() -> void:
	var save := ConfigFile.new()
	save.set_value("progress", "unlocked_level", unlocked_level)
	save.set_value("progress", "best_stars", best_stars)
	var error := save.save("user://block_fusion_save.cfg")
	if error != OK:
		push_warning("Не удалось сохранить прогресс BLOCK FUSION: %s" % error)

func _randomize_board_seed() -> void:
	randomize()

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title_label = Label.new()
	title_label.add_theme_font_size_override("font_size", 34)
	title_label.add_theme_color_override("font_color", TEXT)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(title_label)
	title_label.position = Vector2(20, 28)
	title_label.size = Vector2(680, 54)

	subtitle_label = Label.new()
	subtitle_label.add_theme_font_size_override("font_size", 18)
	subtitle_label.add_theme_color_override("font_color", MUTED)
	subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(subtitle_label)
	subtitle_label.position = Vector2(20, 82)
	subtitle_label.size = Vector2(680, 40)

	status_label = Label.new()
	status_label.add_theme_font_size_override("font_size", 18)
	status_label.add_theme_color_override("font_color", TEXT)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(status_label)
	status_label.position = Vector2(24, 126)
	status_label.size = Vector2(672, 76)

	back_button = _make_button("← К КАРТЕ", Vector2(24, 28), Vector2(150, 54))
	back_button.pressed.connect(show_map)
	back_button.visible = false
	action_button = _make_button("ИГРАТЬ", Vector2(210, 1080), Vector2(300, 76))
	action_button.pressed.connect(_on_action_pressed)
	_build_account_ui()

func _build_account_ui() -> void:
	account_button = _make_button("АККАУНТ", Vector2(520, 28), Vector2(176, 54))
	account_button.add_theme_font_size_override("font_size", 17)
	account_button.pressed.connect(_toggle_account_panel)
	account_panel = PanelContainer.new()
	account_panel.position = Vector2(55, 300)
	account_panel.size = Vector2(610, 500)
	account_panel.custom_minimum_size = Vector2(610, 500)
	account_panel.visible = false
	add_child(account_panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 14)
	account_panel.add_child(layout)
	var heading := Label.new()
	heading.text = "АККАУНТ BLOCK FUSION"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 24)
	layout.add_child(heading)
	account_username_input = LineEdit.new()
	account_username_input.placeholder_text = "Уникальный логин"
	account_username_input.custom_minimum_size.y = 54
	layout.add_child(account_username_input)
	account_password_input = LineEdit.new()
	account_password_input.placeholder_text = "Пароль (не менее 8 символов)"
	account_password_input.secret = true
	account_password_input.custom_minimum_size.y = 54
	layout.add_child(account_password_input)
	var buttons := HBoxContainer.new()
	layout.add_child(buttons)
	var login := Button.new()
	login.text = "ВОЙТИ"
	login.custom_minimum_size = Vector2(0, 58)
	login.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	login.pressed.connect(_on_account_login)
	buttons.add_child(login)
	var register := Button.new()
	register.text = "РЕГИСТРАЦИЯ"
	register.custom_minimum_size = Vector2(0, 58)
	register.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	register.pressed.connect(_on_account_register)
	buttons.add_child(register)
	account_status_label = Label.new()
	account_status_label.text = "Для облачного аккаунта потребуется настроить сервер."
	account_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	account_status_label.custom_minimum_size.y = 70
	layout.add_child(account_status_label)
	account_guest_button = Button.new()
	account_guest_button.text = "ПРОДОЛЖИТЬ КАК ГОСТЬ"
	account_guest_button.custom_minimum_size.y = 54
	account_guest_button.pressed.connect(_continue_as_guest)
	layout.add_child(account_guest_button)
	account_logout_button = Button.new()
	account_logout_button.text = "ВЫЙТИ ИЗ АККАУНТА"
	account_logout_button.custom_minimum_size.y = 54
	account_logout_button.pressed.connect(_logout_account)
	layout.add_child(account_logout_button)
	var close := Button.new()
	close.text = "ЗАКРЫТЬ"
	close.custom_minimum_size.y = 52
	close.pressed.connect(func(): account_panel.visible = false)
	layout.add_child(close)

func _toggle_account_panel() -> void:
	account_panel.visible = not account_panel.visible
	if account_panel.visible:
		var authenticated := AccountService.is_authenticated()
		account_guest_button.visible = not authenticated
		account_logout_button.visible = authenticated
		if authenticated:
			account_status_label.text = "Вы вошли как %s. Прогресс синхронизируется с облаком." % AccountService.get_username()
		else:
			account_status_label.text = "Гостевой режим сохраняет прогресс только на этом устройстве."
			
func _continue_as_guest() -> void:
	account_panel.visible = false
	show_map()

func _logout_account() -> void:
	AccountService.logout()
	account_panel.visible = false
	show_map()

func _on_account_login() -> void:
	_account_authenticate(false)

func _on_account_register() -> void:
	_account_authenticate(true)

func _account_authenticate(create_account: bool) -> void:
	var username := account_username_input.text.strip_edges()
	var password := account_password_input.text
	account_status_label.text = "Подключаемся..."
	var result: Dictionary
	if create_account:
		result = await AccountService.register_user(username, password)
	else:
		result = await AccountService.login_user(username, password)
	if not bool(result.get("ok", false)):
		account_status_label.text = str(result.get("error", "Не удалось выполнить запрос."))
		return
	account_status_label.text = "Вход выполнен: %s. Загружаем прогресс..." % AccountService.get_username()
	var cloud := await AccountService.load_progress()
	if bool(cloud.get("ok", false)):
		_apply_progress_payload(cloud.get("progress", {}))
		_save_progress()
		account_status_label.text = "Аккаунт %s подключён. Прогресс синхронизирован." % AccountService.get_username()
	else:
		account_status_label.text = "Вход выполнен, но облачный прогресс не загружен: %s" % str(cloud.get("error", "ошибка"))
	_sync_cloud_progress()
	account_panel.visible = false
	show_map()

func _sync_cloud_on_start() -> void:
	var cloud := await AccountService.load_progress()
	if not bool(cloud.get("ok", false)):
		push_warning("Не удалось загрузить облачный прогресс: %s" % str(cloud.get("error", "ошибка")))
		await _sync_cloud_progress()
		return
	_apply_progress_payload(cloud.get("progress", {}))
	_save_progress()
	await _sync_cloud_progress()
	show_map()

func _apply_progress_payload(payload: Dictionary) -> void:
	unlocked_level = max(unlocked_level, clampi(int(payload.get("unlocked_level", 1)), 1, 100))
	var cloud_stars: Dictionary = payload.get("best_stars", {})
	for key in cloud_stars.keys():
		var level := int(key)
		best_stars[level] = max(int(best_stars.get(level, 0)), clampi(int(cloud_stars[key]), 0, 3))

func _progress_payload() -> Dictionary:
	return {"unlocked_level": unlocked_level, "best_stars": best_stars}

func _sync_cloud_progress() -> void:
	if not AccountService.is_authenticated():
		return
	var result := await AccountService.save_progress(_progress_payload())
	if not bool(result.get("ok", false)):
		push_warning("Не удалось синхронизировать прогресс: %s" % str(result.get("error", "ошибка")))

func _make_button(caption: String, pos: Vector2, dimensions: Vector2) -> Button:
	var b := Button.new()
	b.text = caption
	b.position = pos
	b.size = dimensions
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_stylebox_override("normal", _button_style(Color("#355b91")))
	b.add_theme_stylebox_override("hover", _button_style(Color("#4778b8")))
	b.add_theme_stylebox_override("pressed", _button_style(Color("#263f68")))
	add_child(b)
	return b

func _button_style(color: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.corner_radius_top_left = 18
	s.corner_radius_top_right = 18
	s.corner_radius_bottom_left = 18
	s.corner_radius_bottom_right = 18
	s.border_width_bottom = 4
	s.border_color = color.darkened(0.25)
	return s

func show_map() -> void:
	screen = "map"
	for node in level_buttons:
		if is_instance_valid(node): node.visible = true
	back_button.visible = false
	action_button.visible = false
	account_button.visible = true
	title_label.text = "BLOCK FUSION"
	subtitle_label.text = "ГЛАВА 1 · ПРОБУЖДЕНИЕ СТИХИЙ"
	status_label.text = "Открыт уровень: %d / 100" % unlocked_level
	for node in level_buttons:
		if is_instance_valid(node): node.queue_free()
	level_buttons.clear()
	var zone_names := ["ЗЕЛЁНЫЕ РАВНИНЫ", "ОГНЕННЫЕ ЗЕМЛИ", "ВОДНЫЕ РУИНЫ", "КАМЕННЫЕ ГОРЫ", "ГРОЗОВОЙ КРАЙ"]
	var zone_starts := [1, 10, 30, 50, 75]
	var zone_ends := [9, 29, 49, 74, 100]
	var y := 205.0
	for z in range(zone_names.size()):
		var zone_label := Label.new()
		zone_label.text = zone_names[z]
		zone_label.position = Vector2(30, y)
		zone_label.size = Vector2(660, 32)
		zone_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		zone_label.add_theme_font_size_override("font_size", 18)
		zone_label.add_theme_color_override("font_color", ELEMENT_COLORS[z % 4])
		add_child(zone_label)
		level_buttons.append(zone_label)
		y += 36
		var start_level: int = zone_starts[z]
		var end_level: int = zone_ends[z]
		var count := end_level - start_level + 1
		var columns := 10
		for offset in range(count):
			var level := start_level + offset
			var col := offset % columns
			var row := int(offset / columns)
			var x := 42.0 + col * 65.0
			var by := y + row * 58.0
			var btn := _make_button(str(level), Vector2(x, by), Vector2(55, 46))
			btn.add_theme_font_size_override("font_size", 16)
			btn.disabled = level > unlocked_level
			if level <= unlocked_level:
				var stars := int(best_stars.get(level, 0))
				btn.text = "%d ★" % level if stars > 0 else str(level)
				btn.pressed.connect(_start_level.bind(level))
			else:
				btn.text = "🔒"
			level_buttons.append(btn)
			var rows := int(ceil(float(count) / float(columns)))
		y += rows * 58.0 + 20.0
	map_content_height = y
	map_item_positions.clear()
	for node in level_buttons:
		map_item_positions.append(node.position)
	_update_map_scroll()
	queue_redraw()

func _update_map_scroll() -> void:
	var visible_height := maxf(0.0, size.y - 120.0)
	var max_scroll := maxf(0.0, map_content_height - visible_height)
	map_scroll = clampf(map_scroll, 0.0, max_scroll)
	for i in range(level_buttons.size()):
		var node := level_buttons[i]
		if is_instance_valid(node):
			node.position = Vector2(map_item_positions[i].x, map_item_positions[i].y - map_scroll)

func _scroll_map(amount: float) -> void:
	if screen != "map" or account_panel.visible:
		return
	map_scroll += amount
	_update_map_scroll()
	queue_redraw()

func _start_level(level: int) -> void:
	account_panel.visible = false
	account_button.visible = false
	action_button.visible = false
	for node in level_buttons:
		if is_instance_valid(node): node.visible = false
	current_level = level
	level_data = _get_level_data(level)
	board.clear()
	visited_cells.clear()
	chain.clear()
	elapsed = 0.0
	status_refresh_timer = 0.0
	moves = 0
	score = 0
	boss_max_hp = int(level_data.get("boss_hp", 0))
	boss_hp = boss_max_hp
	obstacles_left = 0
	level_won = false
	level_failed = false
	message = ""
	for y in range(GRID):
		var visit_row: Array = []
		for x in range(GRID):
			visit_row.append(false)
		visited_cells.append(visit_row)
	_generate_clean_board()
	var obstacle_count := int(level_data.get("obstacles", 0))
	while obstacle_count > 0:
		var ox := randi_range(0, GRID - 1)
		var oy := randi_range(0, GRID - 1)
		if board[oy][ox] != -1:
			board[oy][ox] = -1
			obstacle_count -= 1
	obstacles_left = int(level_data.get("obstacles", 0))
	if not _has_available_move():
		_reshuffle_board()
	screen = "game"
	back_button.visible = true
	action_button.visible = false
	title_label.text = "УРОВЕНЬ %d" % level
	subtitle_label.text = _zone_for_level(level)
	_update_status()
	queue_redraw()

func _get_level_data(level: int) -> Dictionary:
	# Four mission types only: spread energy, timed score, clear obstacles, boss.
	var kind := 0
	if level <= 10:
		kind = [0, 1, 0, 2, 0, 1, 0, 2, 0, 3][level - 1]
	elif level <= 30:
		kind = [0, 1, 2, 0, 1, 3][(level - 11) % 6]
	elif level <= 50:
		kind = [2, 0, 1, 0, 3][(level - 31) % 5]
	elif level <= 75:
		kind = [2, 1, 0, 3, 2][(level - 51) % 5]
	else:
		kind = [1, 2, 0, 3, 1][(level - 76) % 5]
	var obstacle_count := 5 + int(level / 5) if kind == 2 else 0
	var move_limit := 0
	if level >= 11 and level <= 30 and kind == 2:
		move_limit = maxi(15, 20 - int((level - 11) / 5))
	var d := {"type": kind, "time": max(50.0, 70.0 - float(level) * 0.2), "target_score": 350 + level * 12, "obstacles": obstacle_count, "boss_hp": 0, "move_limit": move_limit}
	if kind == 0:
		d["description"] = "Затронь энергией все 100 клеток"
	elif kind == 1:
		d["description"] = "Набери %d очков за %d секунд" % [d["target_score"], int(ceil(float(d["time"])))]
	elif kind == 2:
		d["description"] = "Уничтожь все препятствия: %d" % d["obstacles"]
	elif kind == 3:
		d["boss_hp"] = 8 + int(level / 3)
		d["description"] = "Победи босса · %d HP" % d["boss_hp"]
	return d

func _zone_for_level(level: int) -> String:
	if level < 10: return "ЗЕЛЁНЫЕ РАВНИНЫ"
	if level < 30: return "ОГНЕННЫЕ ЗЕМЛИ"
	if level < 50: return "ВОДНЫЕ РУИНЫ"
	if level < 75: return "КАМЕННЫЕ ГОРЫ"
	return "ГРОЗОВОЙ КРАЙ"

func _process(delta: float) -> void:
	if screen == "game" and not level_won and not level_failed and int(level_data.type) == 1:
		elapsed += delta
		status_refresh_timer += delta
		if status_refresh_timer >= 0.25:
			status_refresh_timer = 0.0
			_update_status()
		if elapsed >= float(level_data.time):
			_fail_level("ВРЕМЯ ВЫШЛО")
	if message_timer > 0.0:
		message_timer -= delta
		if message_timer <= 0.0 and message != "":
			message = ""
			queue_redraw()

func _update_status() -> void:
	if screen != "game": return
	var objective := str(level_data.description)
	var extra := ""
	match int(level_data.type):
		0: extra = "Затронуто клеток: %d / 100" % _visited_count()
		1: extra = "Очки: %d / %d · Осталось: %d сек" % [score, int(level_data.target_score), max(0, int(ceil(float(level_data.time) - elapsed)))]
		2: extra = "Преград осталось: %d" % obstacles_left
		3: extra = "Босс: %d / %d HP" % [boss_hp, boss_max_hp]
	var move_limit := int(level_data.get("move_limit", 0))
	if move_limit > 0:
		extra += "\nОсталось ходов: %d" % max(0, move_limit - moves)
	status_label.text = objective + "\n" + extra

func _visited_count() -> int:
	var count := 0
	for row in visited_cells:
		for v in row:
			if v: count += 1
	return count

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	if screen == "map":
		_draw_map_backdrop()
	elif screen == "game":
		_draw_board()
		if message != "":
			draw_rect(Rect2(Vector2(70, 530), Vector2(580, 110)), Color("#17243b"))
			draw_string(ThemeDB.fallback_font, Vector2(100, 595), message, HORIZONTAL_ALIGNMENT_CENTER, 520, 32, Color("#ffffff"))
		if level_won or level_failed:
			_draw_result()

func _draw_map_backdrop() -> void:
	for i in range(12):
		var y := 180.0 + i * 95.0
		draw_circle(Vector2(40 + (i % 3) * 320, y), 55, Color("#20314b"))
		draw_circle(Vector2(650 - (i % 2) * 260, y + 30), 38, Color("#1a2a43"))

func _draw_board() -> void:
	var available_w: float = minf(size.x - 36.0, size.y - 390.0)
	cell_size = available_w / float(GRID)
	var left: float = (size.x - available_w) / 2.0
	var top := 260.0
	board_rect = Rect2(Vector2(left, top), Vector2(available_w, available_w))
	draw_rect(board_rect.grow(10), Color("#263a58"), true, 22)
	for y in range(GRID):
		for x in range(GRID):
			var rect := Rect2(Vector2(left + x * cell_size + 3, top + y * cell_size + 3), Vector2(cell_size - 6, cell_size - 6))
			var value: int = board[y][x]
			if value == -1:
				draw_rect(rect, Color("#68748a"), true, 7)
				draw_rect(rect.grow(-7), Color("#8794a8"), false, 3, true)
				draw_line(rect.position + Vector2(10, 10), rect.end - Vector2(10, 10), Color("#d5dce8"), 3)
				draw_line(Vector2(rect.end.x - 10, rect.position.y + 10), Vector2(rect.position.x + 10, rect.end.y - 10), Color("#d5dce8"), 3)
			else:
				var c: Color = ELEMENT_COLORS[value]
				draw_rect(rect, c.darkened(0.23), true, 8)
				draw_rect(rect.grow(-4), c, true, 7)
				draw_circle(rect.get_center(), cell_size * 0.17, c.lightened(0.25))
			if visited_cells[y][x]:
				draw_rect(rect.grow(-2), Color(1, 1, 1, 0.28), false, 3, true)
	for p in chain:
		var center := Vector2(left + (p.x + 0.5) * cell_size, top + (p.y + 0.5) * cell_size)
		draw_circle(center, cell_size * 0.18, Color.WHITE)
		if chain.size() > 1:
			var idx := chain.find(p)
			if idx > 0:
				var prev := chain[idx - 1]
				var prev_center := Vector2(left + (prev.x + 0.5) * cell_size, top + (prev.y + 0.5) * cell_size)
				draw_line(prev_center, center, Color.WHITE, 7, true)

func _draw_result() -> void:
	var panel := Rect2(Vector2(65, 490), Vector2(590, 290))
	draw_rect(panel, Color("#1b2b47"), true, 24)
	var heading := "УРОВЕНЬ ПРОЙДЕН!" if level_won else "ПОПЫТКА НЕ УДАЛАСЬ"
	draw_string(ThemeDB.fallback_font, Vector2(95, 555), heading, HORIZONTAL_ALIGNMENT_CENTER, 530, 30, TEXT)
	if level_won:
		var stars := _calculate_stars()
		draw_string(ThemeDB.fallback_font, Vector2(95, 620), "★  " .repeat(stars) + "☆  ".repeat(3 - stars), HORIZONTAL_ALIGNMENT_CENTER, 530, 42, Color("#ffd85c"))
		draw_string(ThemeDB.fallback_font, Vector2(95, 675), "Очки: %d" % score, HORIZONTAL_ALIGNMENT_CENTER, 530, 23, TEXT)
	else:
		draw_string(ThemeDB.fallback_font, Vector2(95, 640), "Попробуй ещё раз!", HORIZONTAL_ALIGNMENT_CENTER, 530, 25, MUTED)

func _calculate_stars() -> int:
	if int(level_data.type) == 1:
		var ratio: float = float(score) / maxf(1.0, float(level_data.target_score))
		if ratio >= 1.8: return 3
		if ratio >= 1.3: return 2
		return 1
	if moves <= 8: return 3
	if moves <= 14: return 2
	return 1

func _input(event: InputEvent) -> void:
	if screen == "map":
		if account_panel.visible:
			return
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_scroll_map(-110.0)
				get_viewport().set_input_as_handled()
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_scroll_map(110.0)
				get_viewport().set_input_as_handled()
		elif event is InputEventScreenTouch:
			if event.pressed:
				map_touch_active = event.position.y > 160.0
				map_touch_last_y = event.position.y
				map_touch_start_y = event.position.y
				map_touch_scrolling = false
			else:
				map_touch_active = false
				map_touch_scrolling = false
		elif event is InputEventScreenDrag and map_touch_active:
			if absf(event.position.y - map_touch_start_y) > 12.0:
				map_touch_scrolling = true
			if map_touch_scrolling:
				_scroll_map(map_touch_last_y - event.position.y)
				get_viewport().set_input_as_handled()
			map_touch_last_y = event.position.y
		return
	if screen != "game" or level_won or level_failed: return
	if event is InputEventScreenTouch:
		if event.pressed: _begin_drag(event.position)
		else: _finish_drag()
	elif event is InputEventScreenDrag:
		_update_drag(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed: _begin_drag(event.position)
		else: _finish_drag()
	elif event is InputEventMouseMotion and dragging:
		_update_drag(event.position)

func _cell_at(pos: Vector2) -> Vector2i:
	if not board_rect.has_point(pos): return Vector2i(-1, -1)
	var x := int((pos.x - board_rect.position.x) / cell_size)
	var y := int((pos.y - board_rect.position.y) / cell_size)
	return Vector2i(x, y)

func _begin_drag(pos: Vector2) -> void:
	var cell := _cell_at(pos)
	if cell.x < 0: return
	if board[cell.y][cell.x] < 0: return
	dragging = true
	chain.clear()
	chain.append(cell)
	queue_redraw()

func _update_drag(pos: Vector2) -> void:
	if not dragging: return
	var cell := _cell_at(pos)
	if cell.x < 0 or cell.y < 0 or chain.has(cell): return
	var last: Vector2i = chain[-1]
	if abs(cell.x - last.x) > 1 or abs(cell.y - last.y) > 1: return
	if board[cell.y][cell.x] != board[chain[0].y][chain[0].x]: return
	chain.append(cell)
	queue_redraw()

func _finish_drag() -> void:
	if not dragging: return
	dragging = false
	if chain.size() >= 3:
		_resolve_chain()
	chain.clear()
	_update_status()
	queue_redraw()

func _resolve_chain() -> void:
	moves += 1
	var element: int = board[chain[0].y][chain[0].x]
	var targets: Array[Vector2i] = []
	for p in chain:
		targets.append(p)
		if int(level_data.type) == 0:
			visited_cells[p.y][p.x] = true
	if chain.size() >= 5:
		var center: Vector2i = chain[-1]
		match element:
			0: # Water: cardinal cross
				for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]: targets.append(center + d)
			1: # Fire: diagonals
				for d in [Vector2i(-1,-1), Vector2i(1,-1), Vector2i(-1,1), Vector2i(1,1)]: targets.append(center + d)
			2: # Earth: 3x3 area
				for yy in range(-1, 2):
					for xx in range(-1, 2): targets.append(center + Vector2i(xx, yy))
			3: # Lightning: row and column
				for i in range(GRID):
					targets.append(Vector2i(i, center.y))
					targets.append(Vector2i(center.x, i))
	var removed := 0
	var unique := {}
	var destroyed_cells: Array[Vector2i] = []
	for p in targets:
		if p.x < 0 or p.y < 0 or p.x >= GRID or p.y >= GRID: continue
		var key := str(p.x) + ":" + str(p.y)
		if unique.has(key): continue
		unique[key] = true
		if board[p.y][p.x] == -1:
			obstacles_left = max(0, obstacles_left - 1)
			removed += 1
		elif board[p.y][p.x] >= 0:
			removed += 1
			destroyed_cells.append(p)
			if int(level_data.type) == 0: visited_cells[p.y][p.x] = true
			if int(level_data.type) == 3 and boss_hp > 0: boss_hp -= 1
		board[p.y][p.x] = -2
	_damage_adjacent_obstacles(destroyed_cells)
	score += removed * 10 + chain.size() * 5
	_collapse_board()
	_process_cascades()
	if not _has_available_move():
		_reshuffle_board()
	_check_win()
	var move_limit := int(level_data.get("move_limit", 0))
	if not level_won and move_limit > 0 and moves >= move_limit:
		_fail_level("ХОДЫ ЗАКОНЧИЛИСЬ")
	_update_status()

func _collapse_board() -> void:
	for x in range(GRID):
		var kept: Array = []
		for y in range(GRID - 1, -1, -1):
			if board[y][x] != -2: kept.append(board[y][x])
		while kept.size() < GRID: kept.append(randi_range(0, 3))
		for y in range(GRID - 1, -1, -1):
			board[y][x] = kept[GRID - 1 - y]

func _damage_adjacent_obstacles(destroyed_cells: Array[Vector2i]) -> void:
	# A blast damages each adjacent obstacle once. Diagonal neighbours count too.
	var directions: Array[Vector2i] = [
		Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
		Vector2i(-1, 0), Vector2i(1, 0),
		Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)
	]
	for cell in destroyed_cells:
		for direction in directions:
			var neighbour: Vector2i = cell + direction
			if neighbour.x < 0 or neighbour.y < 0 or neighbour.x >= GRID or neighbour.y >= GRID:
				continue
			if board[neighbour.y][neighbour.x] == -1:
				board[neighbour.y][neighbour.x] = -2
				obstacles_left = max(0, obstacles_left - 1)

func _generate_clean_board() -> void:
	# A repeating four-colour pattern avoids horizontal, vertical and diagonal runs.
	# Random colour remapping keeps the initial board from looking identical every time.
	var palette: Array[int] = [0, 1, 2, 3]
	palette.shuffle()
	board.clear()
	for y in range(GRID):
		var row: Array = []
		for x in range(GRID):
			row.append(palette[(x + 2 * y) % 4])
		board.append(row)
	_add_guaranteed_chain(false)

func _add_guaranteed_chain(preserve_obstacles: bool) -> void:
	# Place three connected equal elements while rejecting any straight auto-match.
	var base: Array = board.duplicate(true)
	for y in range(GRID - 1):
		for x in range(GRID - 1):
			var cells: Array[Vector2i] = [
				Vector2i(x, y), Vector2i(x + 1, y),
				Vector2i(x, y + 1), Vector2i(x + 1, y + 1)
			]
			for omitted in range(4):
				var chain_cells: Array[Vector2i] = []
				for i in range(4):
					if i == omitted:
						continue
					var cell: Vector2i = cells[i]
					if preserve_obstacles and base[cell.y][cell.x] == -1:
						chain_cells.clear()
						break
					chain_cells.append(cell)
				if chain_cells.size() != 3:
					continue
				for element in range(4):
					board = base.duplicate(true)
					for cell in chain_cells:
						board[cell.y][cell.x] = element
					if _find_auto_matches().is_empty() and _has_available_move():
						return
	board = base

func _has_available_move() -> bool:
	# A legal chain exists whenever any 8-connected component has at least 3 cells.
	var visited := {}
	var directions: Array[Vector2i] = [
		Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
		Vector2i(-1, 0), Vector2i(1, 0),
		Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)
	]
	for y in range(GRID):
		for x in range(GRID):
			var start := Vector2i(x, y)
			var element: int = board[y][x]
			if element < 0 or visited.has(start):
				continue
			var stack: Array[Vector2i] = [start]
			visited[start] = true
			var component_size := 0
			while not stack.is_empty():
				var cell: Vector2i = stack.pop_back()
				component_size += 1
				if component_size >= 3:
					return true
				for direction in directions:
					var neighbour := cell + direction
					if neighbour.x < 0 or neighbour.y < 0 or neighbour.x >= GRID or neighbour.y >= GRID:
						continue
					if visited.has(neighbour) or board[neighbour.y][neighbour.x] != element:
						continue
					visited[neighbour] = true
					stack.append(neighbour)
	return false

func _reshuffle_board() -> void:
	# Keep obstacle positions and rebuild a match-free pattern with one legal chain.
	for y in range(GRID):
		for x in range(GRID):
			if board[y][x] != -1:
				board[y][x] = (x + 2 * y) % 4
	_add_guaranteed_chain(true)
	message = "НЕТ ХОДОВ · ПОЛЕ ПЕРЕМЕШАНО"
	message_timer = 2.0

func _find_auto_matches() -> Array[Vector2i]:
	# Automatic cascades use straight runs of 3+ (horizontal, vertical, or diagonal).
	var found := {}
	var directions: Array[Vector2i] = [
		Vector2i.RIGHT, Vector2i.DOWN,
		Vector2i(1, 1), Vector2i(-1, 1)
	]
	for y in range(GRID):
		for x in range(GRID):
			var start := Vector2i(x, y)
			var element: int = board[y][x]
			if element < 0:
				continue
			for direction in directions:
				var previous := start - direction
				if previous.x >= 0 and previous.y >= 0 and previous.x < GRID and previous.y < GRID:
					if board[previous.y][previous.x] == element:
						continue
				var run: Array[Vector2i] = [start]
				var next := start + direction
				while next.x >= 0 and next.y >= 0 and next.x < GRID and next.y < GRID and board[next.y][next.x] == element:
					run.append(next)
					next += direction
				if run.size() >= 3:
					for cell in run:
						found[cell] = true
	var result: Array[Vector2i] = []
	for cell in found.keys():
		result.append(cell)
	return result

func _process_cascades() -> void:
	# Resolve straight automatic matches, capped to prevent endless cascades.
	for wave in range(10):
		var found := _find_auto_matches()
		if found.is_empty():
			break
		for cell in found:
			if int(level_data.type) == 0:
				visited_cells[cell.y][cell.x] = true
			if int(level_data.type) == 3 and boss_hp > 0:
				boss_hp -= 1
			board[cell.y][cell.x] = -2
		_damage_adjacent_obstacles(found)
		score += found.size() * 10
		_collapse_board()

func _check_win() -> void:
	match int(level_data.type):
		0:
			if _visited_count() >= 100: _win_level()
		1:
			if score >= int(level_data.target_score): _win_level()
		2:
			if obstacles_left <= 0: _win_level()
		3:
			if boss_hp <= 0: _win_level()

func _fail_level(reason: String) -> void:
	if level_won or level_failed:
		return
	level_failed = true
	action_button.visible = true
	action_button.position = Vector2(210, 1050)
	action_button.text = "ПОПРОБОВАТЬ ЕЩЁ РАЗ"
	message = reason
	_update_status()
	queue_redraw()

func _win_level() -> void:
	level_won = true
	action_button.visible = true
	action_button.position = Vector2(210, 800)
	action_button.text = "СЛЕДУЮЩИЙ УРОВЕНЬ" if current_level < 100 else "НА КАРТУ"
	var stars := _calculate_stars()
	best_stars[current_level] = max(int(best_stars.get(current_level, 0)), stars)
	unlocked_level = max(unlocked_level, min(100, current_level + 1))
	_save_progress()
	_sync_cloud_progress()
	message = ""
	_update_status()
	queue_redraw()

func _on_action_pressed() -> void:
	if level_won:
		if current_level < 100: _start_level(current_level + 1)
		else: show_map()
	elif level_failed:
		_start_level(current_level)
