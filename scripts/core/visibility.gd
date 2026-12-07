class_name Visibility
extends RefCounted
## 每玩家可见性归属规则（单一所有者）：
## - 公共层 1：天空/海面/太阳等所有玩家都可见的固定元素；
## - 岛屿 i 独占层 1 << (i + 1)（位 1..4，对应层 2..5）；
## - 任何属于某个玩家的视觉对象（岛、基地、NPC、无人机、弹道、爆炸）都必须
##   通过本模块声明其渲染层，禁止各创建点自行写 layer 数字。

const PUBLIC_LAYER := 1


static func island_layer(player_index: int) -> int:
	return 1 << (player_index + 1)


static func camera_mask(island_layer_mask: int) -> int:
	return PUBLIC_LAYER | island_layer_mask


## 给一组玩家可见：返回公共层 | 各位玩家岛层。空列表 = 只有公共层。
static func layers_for_players(player_indices: Array) -> int:
	var mask := PUBLIC_LAYER
	for idx in player_indices:
		mask |= island_layer(player_index_of(idx))
	return mask


## 兼容：索引可能以 int 传入（Variant），统一转 int。
static func player_index_of(value) -> int:
	return int(value)


## 递归把 layers 写入节点下所有 VisualInstance3D。
static func apply_layers(node: Node, layers: int) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = layers
	for child in node.get_children():
		apply_layers(child, layers)


## 仅给单个玩家的岛层（公共层可选），用于该玩家专属的反馈对象。
static func owner_layers(player_index: int) -> int:
	return PUBLIC_LAYER | island_layer(player_index)
