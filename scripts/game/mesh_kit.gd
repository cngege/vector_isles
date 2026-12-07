class_name MeshKit
extends RefCounted
## 通用网格 / 材质 / 3D 标签工具库（从 IslandBuilder 抽出的「画模型」原语）。
## 注意：本层不负责渲染层；调用方在构建完子树后统一用 Visibility.apply_layers。

static var _font_cache: Font = null


static func material(color: Color, metallic: float = 0.0, roughness: float = 0.85) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = roughness
	return mat


static func emissive(color: Color, energy: float = 2.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat


static func box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material(color)
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


static func cylinder(parent: Node3D, top_r: float, bottom_r: float, height: float, segments: int, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bottom_r
	mesh.height = height
	mesh.radial_segments = segments
	mi.mesh = mesh
	mi.material_override = material(color)
	mi.position = pos
	parent.add_child(mi)
	return mi


static func sphere(parent: Node3D, radius: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mi.mesh = mesh
	mi.material_override = material(color)
	mi.position = pos
	parent.add_child(mi)
	return mi


static func label3d(parent: Node3D, text: String, pos: Vector3, color: Color, font_size: int = 64) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = get_font()
	label.font_size = font_size
	label.pixel_size = 0.02
	label.position = pos
	label.modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	parent.add_child(label)
	return label


static func get_font() -> Font:
	if _font_cache == null:
		# 与 UI 使用同一份字体来源（assets/theme/ui_theme.tres），避免两处字体链漂移
		var theme = load("res://assets/theme/ui_theme.tres")
		if theme is Theme and (theme as Theme).default_font != null:
			_font_cache = (theme as Theme).default_font
		else:
			var font := SystemFont.new()
			font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "SimHei", "Noto Sans CJK SC", "PingFang SC"])
			_font_cache = font
	return _font_cache
