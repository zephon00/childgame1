extends Node2D
## ホッケー対戦ゲームの本体。ルール・物理・CPU・入力をここで扱う。
## 見た目は court_view.gd / disc_view.gd / ui_view.gd に分けてあり、あとで画像に差し替えやすい。

enum State { MENU, PLAYING, GOAL, EXTRA, GAME_OVER }

const CENTER := Vector2(640.0, 360.0)
const RINK := Rect2(70.0, 40.0, 1140.0, 640.0)
const GOAL_HEIGHT := 240.0
## 4つの角を斜めに切る大きさ(px)。パックが角にはまらないようにするため
const CORNER := 90.0
const SQRT2 := 1.41421356
const CORNER_POINTS: Array[Vector2] = [
	Vector2(70.0, 40.0), Vector2(1210.0, 40.0), Vector2(70.0, 680.0), Vector2(1210.0, 680.0),
]
const CORNER_DIRS: Array[Vector2] = [
	Vector2(1.0, 1.0), Vector2(-1.0, 1.0), Vector2(1.0, -1.0), Vector2(-1.0, -1.0),
]

const PUCK_RADIUS := 26.0
const MALLET_RADIUS := 48.0
const PUCK_MAX_SPEED := 1500.0
## 1秒たったときに残る速度の割合
const PUCK_FRICTION := 0.8
const WALL_BOUNCE := 0.95
const MALLET_BOUNCE := 0.9
## プレイヤーのマレットの最高速度(px/秒)
const PLAYER_SPEED := 2000.0
const SUBSTEPS := 4

## 試合時間(秒)。同点なら延長戦(先に点を取った方が勝ち)、それでも同点なら引き分け
const MATCH_TIME := 120.0
const OVERTIME_TIME := 30.0
const GOAL_PAUSE := 1.4
const EXTRA_PAUSE := 1.6

const MENU_BUTTONS: Array[Rect2] = [
	Rect2(340.0, 340.0, 260.0, 170.0),
	Rect2(680.0, 340.0, 260.0, 170.0),
]
const OVER_BUTTONS: Array[Rect2] = [
	Rect2(400.0, 430.0, 220.0, 130.0),
	Rect2(660.0, 430.0, 220.0, 130.0),
]

## CPUの強さ(星1つ・星2つ)
## speed: 最高速度(px/秒)、error: 守るときの位置のずれ(px)、
## predict: パックの動きを先読みして守るか、aim_error: ゴールをねらうときのずれ(px)
const DIFFICULTIES := [
	{"speed": 380.0, "error": 90.0, "predict": false, "aim_error": 220.0},
	{"speed": 700.0, "error": 55.0, "predict": true, "aim_error": 130.0},
]

var state := State.MENU
var difficulty := 0
var score_player := 0
var score_cpu := 0
var last_scorer_is_player := true
var goal_timer := 0.0
var time_left := MATCH_TIME
var in_overtime := false
## "win" / "lose" / "draw"
var result := "win"

var puck_pos := CENTER
var puck_vel := Vector2.ZERO
var player_pos := Vector2.ZERO
var player_vel := Vector2.ZERO
var player_target := Vector2.ZERO
var cpu_pos := Vector2.ZERO
var cpu_vel := Vector2.ZERO
var cpu_target := Vector2.ZERO
var cpu_error := 0.0
var cpu_aim_error := 0.0
var cpu_error_timer := 0.0
var dragging := false

var court: CourtView
var puck_view: DiscView
var player_view: DiscView
var cpu_view: DiscView
var ui: UiView


func _ready() -> void:
	RenderingServer.set_default_clear_color(Palette.BACKGROUND)

	court = CourtView.new()
	court.setup(RINK, GOAL_HEIGHT, CORNER)
	add_child(court)

	puck_view = _make_disc(PUCK_RADIUS, Palette.PUCK, Palette.PUCK_RIM)
	player_view = _make_disc(MALLET_RADIUS, Palette.PLAYER, Palette.PLAYER_DARK)
	cpu_view = _make_disc(MALLET_RADIUS, Palette.CPU, Palette.CPU_DARK)

	ui = UiView.new()
	ui.menu_buttons = MENU_BUTTONS
	ui.over_buttons = OVER_BUTTONS
	add_child(ui)

	_reset_positions(true)
	_set_state(State.MENU)


func _make_disc(radius: float, body: Color, rim: Color) -> DiscView:
	var disc := DiscView.new()
	disc.setup(radius, body, rim)
	add_child(disc)
	return disc


# --- 状態 ---------------------------------------------------------------

func _set_state(new_state: State) -> void:
	state = new_state
	match state:
		State.MENU:
			ui.mode = "menu"
		State.PLAYING:
			ui.mode = "play"
		State.GOAL:
			ui.mode = "goal"
		State.EXTRA:
			ui.mode = "extra"
		State.GAME_OVER:
			ui.mode = "over"
	ui.result = result
	ui.last_scorer_is_player = last_scorer_is_player
	ui.refresh()
	court.set_score(score_player, score_cpu)
	_update_time_bar()


func _start_game(level: int) -> void:
	difficulty = level
	score_player = 0
	score_cpu = 0
	time_left = MATCH_TIME
	in_overtime = false
	dragging = false
	_reset_positions(true)
	_set_state(State.PLAYING)


func _reset_positions(puck_on_player_side: bool) -> void:
	player_pos = Vector2(RINK.position.x + 200.0, CENTER.y)
	cpu_pos = Vector2(RINK.end.x - 200.0, CENTER.y)
	player_target = player_pos
	cpu_target = cpu_pos
	player_vel = Vector2.ZERO
	cpu_vel = Vector2.ZERO
	var side := -1.0 if puck_on_player_side else 1.0
	puck_pos = CENTER + Vector2(side * 200.0, 0.0)
	puck_vel = Vector2.ZERO
	_sync_views()


func _on_goal(player_scored: bool) -> void:
	if player_scored:
		score_player += 1
	else:
		score_cpu += 1
	last_scorer_is_player = player_scored
	puck_vel = Vector2.ZERO
	goal_timer = GOAL_PAUSE
	_set_state(State.GOAL)


func _finish_goal() -> void:
	# 延長戦は、先に点を取った方の勝ち
	if in_overtime:
		_end_game()
		return
	# 点を取られた側にパックを置く
	_reset_positions(not last_scorer_is_player)
	_set_state(State.PLAYING)


func _end_game() -> void:
	if score_player > score_cpu:
		result = "win"
	elif score_player < score_cpu:
		result = "lose"
	else:
		result = "draw"
	_set_state(State.GAME_OVER)


func _on_time_up() -> void:
	# 点差がある、または延長戦でも同点なら、そこで終わり
	if score_player != score_cpu or in_overtime:
		_end_game()
		return
	# 同点なら延長戦へ(パックを置く側はランダム)
	in_overtime = true
	time_left = OVERTIME_TIME
	_reset_positions(randf() < 0.5)
	goal_timer = EXTRA_PAUSE
	_set_state(State.EXTRA)


func _update_time_bar() -> void:
	court.set_time(time_left, OVERTIME_TIME if in_overtime else MATCH_TIME, in_overtime)


# --- 入力 ---------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index != MOUSE_BUTTON_LEFT:
			return
		if button.pressed:
			_on_press(_field_pos(button))
		else:
			dragging = false
			player_target = player_pos
	elif event is InputEventMouseMotion and dragging and state == State.PLAYING:
		player_target = _clamp_player(_field_pos(event as InputEventMouseMotion))


func _field_pos(event: InputEventMouse) -> Vector2:
	return (make_input_local(event) as InputEventMouse).position


func _on_press(pos: Vector2) -> void:
	match state:
		State.MENU:
			for i in MENU_BUTTONS.size():
				if MENU_BUTTONS[i].has_point(pos):
					_start_game(i)
					return
		State.PLAYING:
			dragging = true
			player_target = _clamp_player(pos)
		State.GAME_OVER:
			if OVER_BUTTONS[0].has_point(pos):
				_start_game(difficulty)
			elif OVER_BUTTONS[1].has_point(pos):
				_reset_positions(true)
				_set_state(State.MENU)


# --- 毎フレームの更新 ---------------------------------------------------

func _physics_process(delta: float) -> void:
	match state:
		State.PLAYING:
			_update_cpu_target(delta)
			var step := delta / SUBSTEPS
			for i in SUBSTEPS:
				_move_player(step)
				_move_cpu(step)
				_step_puck(step)
				if state != State.PLAYING:
					break
			if state == State.PLAYING:
				time_left = maxf(time_left - delta, 0.0)
				_update_time_bar()
				if time_left <= 0.0:
					_on_time_up()
		State.GOAL:
			goal_timer -= delta
			if goal_timer <= 0.0:
				_finish_goal()
		State.EXTRA:
			goal_timer -= delta
			if goal_timer <= 0.0:
				_set_state(State.PLAYING)
	_sync_views()


func _sync_views() -> void:
	puck_view.position = puck_pos
	player_view.position = player_pos
	cpu_view.position = cpu_pos


func _approach(from: Vector2, to: Vector2, speed: float, dt: float) -> Vector2:
	var diff := to - from
	var step := speed * dt
	if diff.length() <= step:
		return to
	return from + diff.normalized() * step


func _clamp_player(p: Vector2) -> Vector2:
	var clamped := Vector2(
		clampf(p.x, RINK.position.x + MALLET_RADIUS, CENTER.x - MALLET_RADIUS),
		clampf(p.y, RINK.position.y + MALLET_RADIUS, RINK.end.y - MALLET_RADIUS)
	)
	return _avoid_corners(clamped, MALLET_RADIUS)


func _clamp_cpu(p: Vector2) -> Vector2:
	var clamped := Vector2(
		clampf(p.x, CENTER.x + MALLET_RADIUS, RINK.end.x - MALLET_RADIUS),
		clampf(p.y, RINK.position.y + MALLET_RADIUS, RINK.end.y - MALLET_RADIUS)
	)
	return _avoid_corners(clamped, MALLET_RADIUS)


## 斜めに切った角の壁から、円(半径 radius)がめりこんでいる深さ。0以下ならめりこんでいない
func _corner_depth(p: Vector2, radius: float, index: int) -> float:
	var local := p - CORNER_POINTS[index]
	var dirs := CORNER_DIRS[index]
	var u := local.x * dirs.x + local.y * dirs.y
	return (CORNER + radius * SQRT2 - u) / SQRT2


func _avoid_corners(p: Vector2, radius: float) -> Vector2:
	for i in 4:
		var depth := _corner_depth(p, radius, i)
		if depth > 0.0:
			p += CORNER_DIRS[i] / SQRT2 * depth
	return p


func _move_player(dt: float) -> void:
	var new_pos := _approach(player_pos, _clamp_player(player_target), PLAYER_SPEED, dt)
	player_vel = (new_pos - player_pos) / dt
	player_pos = new_pos


func _move_cpu(dt: float) -> void:
	var speed: float = DIFFICULTIES[difficulty]["speed"]
	var new_pos := _approach(cpu_pos, _clamp_cpu(cpu_target), speed, dt)
	cpu_vel = (new_pos - cpu_pos) / dt
	cpu_pos = new_pos


# --- CPU ----------------------------------------------------------------

func _update_cpu_target(delta: float) -> void:
	var level: Dictionary = DIFFICULTIES[difficulty]
	cpu_error_timer -= delta
	if cpu_error_timer <= 0.0:
		cpu_error_timer = 0.6
		cpu_error = randf_range(-1.0, 1.0) * float(level["error"])
		cpu_aim_error = randf_range(-1.0, 1.0) * float(level["aim_error"])

	var home_x := RINK.end.x - 170.0
	if puck_pos.x < CENTER.x + 10.0:
		# パックがプレイヤー側にある: ゴール前で待ちかまえる
		var guard_y := puck_pos.y
		if bool(level["predict"]):
			if puck_vel.x > 50.0:
				guard_y = _predict_puck_y(home_x)
			else:
				guard_y = lerpf(CENTER.y, puck_pos.y, 0.5)
		cpu_target = Vector2(home_x, guard_y + cpu_error)
		return

	# パックが自分側にある: プレイヤーのゴールをねらって打つ
	var aim := Vector2(RINK.position.x, CENTER.y + cpu_aim_error)
	var dir := (aim - puck_pos).normalized()
	var rel := cpu_pos - puck_pos
	var behind_dist := MALLET_RADIUS + PUCK_RADIUS + 20.0
	if rel.dot(dir) < 0.0 and absf(rel.cross(dir)) < 40.0:
		# パックのうしろで、ねらう向きに合っている: 打ちぬく
		cpu_target = puck_pos + dir * 140.0
	else:
		# まずパックのうしろへ回りこむ
		cpu_target = puck_pos - dir * behind_dist


## パックがCPU側の守りの位置(x)に来るときの高さ(y)を、壁の反射も入れて予想する
func _predict_puck_y(x: float) -> float:
	var t := (x - puck_pos.x) / puck_vel.x
	var y := puck_pos.y + puck_vel.y * t
	var top := RINK.position.y + PUCK_RADIUS
	var height := (RINK.end.y - PUCK_RADIUS) - top
	var folded := fposmod(y - top, 2.0 * height)
	if folded > height:
		folded = 2.0 * height - folded
	return top + folded


# --- パックの物理 -------------------------------------------------------

func _step_puck(dt: float) -> void:
	puck_pos += puck_vel * dt
	puck_vel *= pow(PUCK_FRICTION, dt)
	_bounce_walls()
	_bounce_corners()
	_collide_mallet(player_pos, player_vel)
	_collide_mallet(cpu_pos, cpu_vel)
	_bounce_walls()
	_bounce_corners()
	_check_goal()


func _bounce_walls() -> void:
	var goal_top := CENTER.y - GOAL_HEIGHT / 2.0
	var goal_bottom := goal_top + GOAL_HEIGHT
	var in_slot := puck_pos.y > goal_top + PUCK_RADIUS and puck_pos.y < goal_bottom - PUCK_RADIUS

	if puck_pos.y - PUCK_RADIUS < RINK.position.y:
		puck_pos.y = RINK.position.y + PUCK_RADIUS
		puck_vel.y = absf(puck_vel.y) * WALL_BOUNCE
	elif puck_pos.y + PUCK_RADIUS > RINK.end.y:
		puck_pos.y = RINK.end.y - PUCK_RADIUS
		puck_vel.y = -absf(puck_vel.y) * WALL_BOUNCE

	# ゴールの幅の中なら、左右の壁を通りぬけてゴールに入る
	if in_slot:
		return
	if puck_pos.x - PUCK_RADIUS < RINK.position.x:
		puck_pos.x = RINK.position.x + PUCK_RADIUS
		puck_vel.x = absf(puck_vel.x) * WALL_BOUNCE
	elif puck_pos.x + PUCK_RADIUS > RINK.end.x:
		puck_pos.x = RINK.end.x - PUCK_RADIUS
		puck_vel.x = -absf(puck_vel.x) * WALL_BOUNCE


func _bounce_corners() -> void:
	for i in 4:
		var depth := _corner_depth(puck_pos, PUCK_RADIUS, i)
		if depth <= 0.0:
			continue
		var normal := CORNER_DIRS[i] / SQRT2
		puck_pos += normal * depth
		var along := puck_vel.dot(normal)
		if along < 0.0:
			puck_vel -= (1.0 + WALL_BOUNCE) * along * normal


func _collide_mallet(mallet_pos: Vector2, mallet_vel: Vector2) -> void:
	var offset := puck_pos - mallet_pos
	var dist := offset.length()
	var min_dist := PUCK_RADIUS + MALLET_RADIUS
	if dist >= min_dist:
		return
	var normal := Vector2.RIGHT if dist < 0.001 else offset / dist
	puck_pos = mallet_pos + normal * min_dist
	var along := (puck_vel - mallet_vel).dot(normal)
	if along < 0.0:
		puck_vel -= (1.0 + MALLET_BOUNCE) * along * normal
	puck_vel = puck_vel.limit_length(PUCK_MAX_SPEED)


func _check_goal() -> void:
	if puck_pos.x < RINK.position.x - PUCK_RADIUS:
		_on_goal(false)
	elif puck_pos.x > RINK.end.x + PUCK_RADIUS:
		_on_goal(true)
