class_name InkPalette
extends RefCounted
## 1.0 水墨像素风统一色板与取色工具：宣纸底、墨线、朱砂/石青/赭石点色。
## 所有表现层（世界、战斗、异境、演出、UI）都从这里取色，避免各画各的。

## 宣纸与墨。
const PAPER := Color("ece2cb")
const PAPER_DEEP := Color("e2d5b8")
const PAPER_SHADE := Color("d6c7a6")
const INK := Color("2a2823")
const INK_SOFT := Color("4a463d")
const INK_FAINT := Color("6d675a")

## 点色：朱砂、石青、赭石、石绿、藤黄。
const VERMILION := Color("b23a2b")
const AZURITE := Color("35657f")
const OCHRE := Color("a5643c")
const MALACHITE := Color("5c7a58")
const GAMBOGE := Color("c39a2e")

## 五行取色。
const ELEMENT_COLORS := {
	"fire": VERMILION,
	"water": AZURITE,
	"wood": MALACHITE,
	"metal": GAMBOGE,
	"earth": OCHRE,
}

## 区域底色与点缀：地面淡彩 + 山影 + 点色。
const REGION_COLORS := {
	"qingqiu": {"ground": Color("d9d6b4"), "hill": Color("8a9578"), "accent": MALACHITE},
	"youdu": {"ground": Color("cfc6b4"), "hill": Color("6f6a62"), "accent": Color("7b4b63")},
	"guixu": {"ground": Color("ccd6d2"), "hill": Color("6f8792"), "accent": AZURITE},
	"kunlun": {"ground": Color("e3e3d8"), "hill": Color("97a4ad"), "accent": Color("5a7d9a")},
	"danxue": {"ground": Color("e0cdb4"), "hill": Color("a3745a"), "accent": VERMILION},
	"shanhai": {"ground": Color("ddd6b8"), "hill": Color("899478"), "accent": OCHRE},
	"rogue": {"ground": Color("d3cbb8"), "hill": Color("5f5a52"), "accent": Color("7b4b63")},
}


## 生物属性 -> 点色，多属性取第一个。
static func element_color(elements: Array) -> Color:
	for element: Variant in elements:
		var key: String = str(element)
		if ELEMENT_COLORS.has(key):
			return ELEMENT_COLORS[key]
	return OCHRE


## 区域配色，未知区域回落到山海大荒。
static func region_colors(region_id: String) -> Dictionary:
	var key: String = region_id.strip_edges()
	if key.begins_with("zone."):
		key = key.substr(5)
	return REGION_COLORS.get(key, REGION_COLORS["shanhai"])


## 带透明度的墨色，便于画淡墨与阴影。
static func ink_alpha(alpha: float) -> Color:
	return Color(INK.r, INK.g, INK.b, clampf(alpha, 0.0, 1.0))


## 纸色与点色按比例混合，用于淡彩渲染。
static func wash(base: Color, accent: Color, ratio: float) -> Color:
	return base.lerp(accent, clampf(ratio, 0.0, 1.0))
