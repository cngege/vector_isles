class_name Interceptor
extends Node3D
## “苍穹”防卫系统发射的拦截导弹：飞向来袭目标，命中后销毁目标。

var target_node: Node3D = null
var target_pos := Vector3.ZERO
var on_hit: Callable
var speed := GameConst.INTERCEPTOR_SPEED
var layers := Visibility.PUBLIC_LAYER
var _t := 0.0


static func launch(parent: Node, from: Vector3, target: Node3D, color: Color, p_layers: int, p_on_hit: Callable) -> Interceptor:
	var missile := Interceptor.new()
	missile.setup(from, target, color, p_layers, p_on_hit)
	Visibility.apply_layers(missile, p_layers)
	parent.add_child(missile)
	missile.global_position = from
	# 先入树再朝向，避免 "Node not inside tree" 错误
	if is_instance_valid(target):
		missile.look_at(target.global_position, Vector3.UP)
	return missile


func setup(from: Vector3, target: Node3D, color: Color, p_layers: int, p_on_hit: Callable) -> void:
	position = from
	target_node = target
	layers = p_layers
	on_hit = p_on_hit
	if is_instance_valid(target_node):
		target_pos = target_node.global_position
	_build_visual(color)


func _build_visual(color: Color) -> void:
	var body := MeshKit.cylinder(self, 0.16, 0.22, 2.2, 8, Vector3.ZERO, Color(0.82, 0.86, 0.9))
	body.rotation_degrees = Vector3(90, 0, 0)
	var tip := MeshKit.cylinder(self, 0.0, 0.22, 0.7, 8, Vector3(0, 0, 1.25), color)
	tip.rotation_degrees = Vector3(90, 0, 0)
	var flame := MeshKit.sphere(self, 0.3, Vector3(0, 0, -1.3), color)
	flame.material_override = MeshKit.emissive(color.lightened(0.3), 3.0)


func _process(delta: float) -> void:
	_t += delta
	if is_instance_valid(target_node):
		target_pos = target_node.global_position
	if _t > 8.0:
		queue_free()
		return
	var to_target := target_pos - global_position
	var dist := to_target.length()
	if dist <= 3.0:
		Explosion.burst(get_parent(), global_position, Color(0.65, 0.9, 1.0), layers, 0.9)
		if on_hit.is_valid():
			on_hit.call()
		queue_free()
		return
	var dir := to_target.normalized()
	global_position += dir * speed * delta
	if dir.length() > 0.01:
		look_at(target_pos, Vector3.UP)
