class_name WorldScale
extends RefCounted
## 1.6：世界坐标整体放大 2 倍。
## 基准分辨率从 320×180 提到 640×360，主角从 18px 长到约 52px（40×64 帧），
## 地图、碰撞、交互距离、镜头视野全部按同一系数放大，手感与世界比例保持不变。
## 数据表（data/maps、data/npcs）仍按 1× 的“设计坐标”书写，读取时乘这个系数。

const FACTOR := 2.0


## 长度 / 距离 / 半径。
static func n(value: float) -> float:
	return value * FACTOR


## 二维点或尺寸。
static func v(value: Vector2) -> Vector2:
	return value * FACTOR


## 矩形（位置与尺寸一起放大）。
static func r(rect: Rect2) -> Rect2:
	return Rect2(rect.position * FACTOR, rect.size * FACTOR)
