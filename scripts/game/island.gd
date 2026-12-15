class_name Island
extends Node3D
## 一座随机岛屿的根节点：持有地形/基地/林场/矿场/研究所/资源节点。
## 所有子网格使用本岛专属渲染层，使其他玩家的相机看不到本岛。

var index := 0
var radius := 24.0
var layer_mask := 2
## 九阶段：不规则轮廓种子（所有纸层共用同一组，保证岛缘/沙滩/浪花/纸岩形状一致）
var contour_seed_a := 0.0
var contour_seed_b := 0.0
var resource_nodes: Array = []
var base_node: Node3D = null
var lumber_camp: Node3D = null
var mine_camp: Node3D = null
var lab_node: Node3D = null
var drone_pad_node: Node3D = null
var sky_guard_node: Node3D = null
var power_plant_node: Node3D = null
var power_plant_level := 0
## 八阶段：建筑占位（本岛坐标）{name,pos,radius}，用于避免林场/矿场/树木与建筑重叠。
var building_sites: Array = []
var nav_region: NavigationRegion3D = null
var owner_state: PlayerState = null


func darken() -> void:
	_darken_recursive(self)


func _darken_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.material_override is StandardMaterial3D:
			var mat := (mi.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
			mat.albedo_color = mat.albedo_color.darkened(0.45)
			mi.material_override = mat
	for child in node.get_children():
		_darken_recursive(child)
