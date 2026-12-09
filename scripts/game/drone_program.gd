class_name DroneProgram
extends RefCounted
## 无人机积木程序：有序积木列表 + 循环次数。纯数据/JSON，不执行任何动态代码。

var name := "新程序"
var repeat := 1
var blocks: Array = []


static func default_program() -> DroneProgram:
	return from_dict(GameConst.DRONE_PROGRAM_DEFAULT.duplicate(true))


func to_dict() -> Dictionary:
	return {"name": name, "repeat": repeat, "blocks": blocks.duplicate(true)}


func to_json() -> String:
	return JSON.stringify(to_dict())


static func from_dict(d: Dictionary) -> DroneProgram:
	var p := DroneProgram.new()
	p.name = String(d.get("name", "新程序"))
	p.repeat = clampi(int(d.get("repeat", 1)), 1, GameConst.DRONE_PROGRAM_MAX_REPEAT)
	var raw: Array = d.get("blocks", [])
	for b in raw:
		if typeof(b) != TYPE_DICTIONARY:
			continue
		var block: Dictionary = (b as Dictionary).duplicate(true)
		if String(block.get("type", "")) == "":
			continue
		p.blocks.append(block)
		if p.blocks.size() >= GameConst.DRONE_PROGRAM_MAX_BLOCKS:
			break
	return p


static func from_json(text: String) -> DroneProgram:
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return default_program()
	return from_dict(parsed)


## 积木重排：把 from 处的积木移到 to 位置（0-based）。越界或 from == to 时返回 false 且不改动。
func move_block(from: int, to: int) -> bool:
	if from < 0 or from >= blocks.size():
		return false
	if to < 0 or to >= blocks.size():
		return false
	if from == to:
		return false
	var block: Dictionary = blocks[from]
	blocks.remove_at(from)
	blocks.insert(to, block)
	return true


## 在 at 位置插入一块积木（at 允许 0..blocks.size()）；已满上限时返回 false。积木会先深拷贝。
func insert_block(at: int, block: Dictionary) -> bool:
	if at < 0 or at > blocks.size():
		return false
	if blocks.size() >= GameConst.DRONE_PROGRAM_MAX_BLOCKS:
		return false
	if String(block.get("type", "")) == "":
		return false
	blocks.insert(at, block.duplicate(true))
	return true


## 删除 at 处的积木（0-based）；越界返回 false。
func remove_block(at: int) -> bool:
	if at < 0 or at >= blocks.size():
		return false
	blocks.remove_at(at)
	return true


## 返回空字符串表示合法，否则返回错误提示。
func validate() -> String:
	if blocks.is_empty():
		return "程序至少需要一块积木"
	if blocks.size() > GameConst.DRONE_PROGRAM_MAX_BLOCKS:
		return "积木数量超过上限（最多 %d 块）" % GameConst.DRONE_PROGRAM_MAX_BLOCKS
	if repeat < 1 or repeat > GameConst.DRONE_PROGRAM_MAX_REPEAT:
		return "循环次数需要在 1-%d 之间" % GameConst.DRONE_PROGRAM_MAX_REPEAT
	for b in blocks:
		var t := String((b as Dictionary).get("type", ""))
		match t:
			"goto":
				if not _target_valid(String((b as Dictionary).get("target", ""))):
					return "前往目标无效"
			"wait":
				if not GameConst.DRONE_BLOCKS[1]["values"].has(float((b as Dictionary).get("seconds", 1.0))):
					return "等待时间无效"
			"drop_bomb":
				if not GameConst.DRONE_BLOCKS[2]["whens"].has(String((b as Dictionary).get("when", "in_range"))):
					return "投放条件无效"
			"return_home":
				pass
			_:
				return "未知积木类型：%s" % t
	return ""


func summary() -> String:
	var parts: Array = []
	for b in blocks:
		parts.append(block_text(b))
	return " → ".join(parts) if not parts.is_empty() else "（空程序）"


func block_text(b: Dictionary) -> String:
	match String(b.get("type", "")):
		"goto":
			return "前往%s" % _target_name(String(b.get("target", "")))
		"wait":
			return "等待%.1f秒" % float(b.get("seconds", 1.0))
		"drop_bomb":
			return "投放航弹（%s）" % _when_name(String(b.get("when", "in_range")))
		"return_home":
			return "返航"
	return "?"


static func _target_valid(target: String) -> bool:
	return GameConst.DRONE_BLOCKS[0]["targets"].has(target)


static func _target_name(target: String) -> String:
	var idx: int = GameConst.DRONE_BLOCKS[0]["targets"].find(target)
	if idx < 0:
		return target
	return String(GameConst.DRONE_BLOCKS[0]["target_names"][idx])


static func _when_name(when: String) -> String:
	var idx: int = GameConst.DRONE_BLOCKS[2]["whens"].find(when)
	if idx < 0:
		return when
	return String(GameConst.DRONE_BLOCKS[2]["when_names"][idx])


# ---------------------------------------------------------------- 持久化（user://，纯 JSON）

static func save_for_player(player_index: int, program: DroneProgram) -> void:
	var path := "user://drone_program_%d.json" % player_index
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(program.to_json())
		f.close()


static func load_for_player(player_index: int) -> DroneProgram:
	var path := "user://drone_program_%d.json" % player_index
	if not FileAccess.file_exists(path):
		return default_program()
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return default_program()
	var text := f.get_as_text()
	f.close()
	return from_json(text)
