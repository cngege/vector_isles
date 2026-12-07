class_name Projectile
extends Node3D
## 弩炮弩箭：抛物线飞向敌方基地，命中时爆炸 + 伤害回调。可被“苍穹”系统拦截。

var from := Vector3.ZERO
var to := Vector3.ZERO
var duration := 2.4
var arc_height := 24.0
var elapsed := 0.0
var on_hit: Callable
var layers := Visibility.PUBLIC_LAYER

var attacker_index := 0
var defender_index := 0
var damage := 0

var _hit_done := false
var _mesh: MeshInstance3D = null


func setup(p_from: Vector3, p_to: Vector3, color: Color, p_layers: int, p_on_hit: Callable, duration_s: float = 2.4, arc: float = 24.0) -> void:
	from = p_from
	to = p_to
	layers = p_layers
	on_hit = p_on_hit
	duration = duration_s
	arc_height = arc
	position = from
	_build_visual(color)


func _build_visual(color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.45
	sphere.height = 0.9
	sphere.radial_segments = 8
	sphere.rings = 4
	mesh.mesh = sphere
	mesh.material_override = MeshKit.emissive(color, 2.0)
	add_child(mesh)
	_mesh = mesh


func _process(delta: float) -> void:
	if _hit_done:
		return
	elapsed += delta
	var t: float = clampf(elapsed / duration, 0.0, 1.0)
	position = from.lerp(to, t) + Vector3.UP * sin(t * PI) * arc_height
	if t >= 1.0:
		_arrive()


func _arrive() -> void:
	if _hit_done:
		return
	_hit_done = true
	set_process(false)
	Explosion.burst(get_parent(), global_position, Color(1.0, 0.62, 0.2), layers, 1.3)
	if on_hit.is_valid():
		on_hit.call()
	queue_free()


## 被拦截：不触发伤害，仅播放小爆炸。
func intercept() -> void:
	if _hit_done:
		return
	_hit_done = true
	set_process(false)
	Explosion.burst(get_parent(), global_position, Color(0.65, 0.9, 1.0), layers, 0.8)
	queue_free()
