class_name Explosion
extends Node3D
## 通用爆炸特效：发光球体膨胀 + 冲击波环，短时间后自毁。
## 渲染层由调用方通过 Visibility 指定（攻防双方可见）。

var _t := 0.0
var _life := 0.5
var _core: MeshInstance3D = null
var _ring: MeshInstance3D = null
var _size := 1.0


static func burst(parent: Node, pos: Vector3, color: Color, layers: int, size: float = 1.0) -> Explosion:
	var ex := Explosion.new()
	ex.setup(color, size)
	ex.position = pos
	Visibility.apply_layers(ex, layers)
	parent.add_child(ex)
	return ex


func setup(color: Color, size: float = 1.0) -> void:
	_size = size
	var core := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	core.mesh = sphere
	core.material_override = MeshKit.emissive(color.lightened(0.25), 2.5)
	core.scale = Vector3(0.2, 0.2, 0.2) * size
	add_child(core)
	_core = core

	var ring := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 0.08
	cyl.radial_segments = 24
	ring.mesh = cyl
	var mat := MeshKit.emissive(color, 1.6)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = mat
	ring.scale = Vector3(0.3, 1.0, 0.3) * size
	add_child(ring)
	_ring = ring


func _process(delta: float) -> void:
	_t += delta
	var k := clampf(_t / _life, 0.0, 1.0)
	var expand := (0.4 + 2.6 * k) * _size
	if _core:
		_core.scale = Vector3(expand, expand, expand)
	if _ring:
		var rs := (0.5 + 5.0 * k) * _size
		_ring.scale = Vector3(rs, 1.0, rs)
		var mat := _ring.material_override as StandardMaterial3D
		if mat:
			mat.albedo_color.a = 1.0 - k
			mat.emission_energy_multiplier = 1.6 * (1.0 - k)
	if _t >= _life:
		queue_free()
