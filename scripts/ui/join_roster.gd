class_name JoinRoster
extends RefCounted
## 集结名单的纯逻辑层（不含界面），便于独立单元测试。
## 规则：键鼠最多 1 席、手柄各 1 席，最多 4 人；至少 2 人且全部准备才能开战；
## close() 之后拒绝任何加入/离开，保证对局中途无法加入。

var entries: Array = [] ## [{kind: String, joy_device: int, ready: bool}]
var closed := false


func _find(kind: String, joy_device: int) -> int:
	for i in range(entries.size()):
		var e: Dictionary = entries[i]
		if e["kind"] == kind and int(e["joy_device"]) == joy_device:
			return i
	return -1


func has_device(kind: String, joy_device: int) -> bool:
	return _find(kind, joy_device) >= 0


func player_count() -> int:
	return entries.size()


func ready_count() -> int:
	var c := 0
	for e in entries:
		if bool(e["ready"]):
			c += 1
	return c


func all_ready() -> bool:
	return entries.size() >= GameConst.MIN_PLAYERS and ready_count() == entries.size()


func can_start() -> bool:
	return not closed and all_ready()


## 按下加入键：未加入则加入（未准备），已加入则切换准备状态。
func press(kind: String, joy_device: int) -> String:
	if closed:
		return "CLOSED"
	var idx := _find(kind, joy_device)
	if idx >= 0:
		entries[idx]["ready"] = not bool(entries[idx]["ready"])
		return "READY_ON" if bool(entries[idx]["ready"]) else "READY_OFF"
	if entries.size() >= GameConst.MAX_PLAYERS:
		return "FULL"
	entries.append({"kind": kind, "joy_device": joy_device, "ready": false})
	return "JOINED"


func leave(kind: String, joy_device: int) -> bool:
	if closed:
		return false
	var idx := _find(kind, joy_device)
	if idx < 0:
		return false
	entries.remove_at(idx)
	return true


## 对局开始时锁定名单：此后不再接受新玩家。
func close() -> void:
	closed = true
