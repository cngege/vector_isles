extends RefCounted
## 跨场景共享的本局玩家名单（静态存储，场景切换后保持）。
## 由各场景通过 preload 引用，避免依赖自动加载/全局类名缓存。

static var players: Array = []


static func reset() -> void:
	players.clear()


static func add_player(kind: String, joy_device: int, display_name: String, color: Color) -> void:
	players.append({
		"kind": kind,
		"joy_device": joy_device,
		"name": display_name,
		"color": color,
	})


## 编辑器直接运行 game.tscn 时的调试名单（正式流程由集结界面写入）。
static func setup_debug(count: int) -> void:
	reset()
	var n: int = clampi(count, GameConst.MIN_PLAYERS, GameConst.MAX_PLAYERS)
	for i in range(n):
		players.append({
			"kind": "keyboard" if i == 0 else "gamepad",
			"joy_device": i - 1,
			"name": GameConst.player_name(i),
			"color": GameConst.player_color(i),
		})
