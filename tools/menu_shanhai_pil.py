"""1.21.10 主菜单主视觉：山海经世界全景（对齐 P06 序章插画的完成度）。

640×360 水墨像素：48 色、1px 墨线、2px 棋盘抖动、无抗锯齿、无文字。
技法：所有面先按 2×2 块求「受光值」，再在块与块之间做棋盘抖动——
      块内不出现随机粟点，画面才是平涂 + 有序抖动的像素画，而不是噪点图。

构图（左 x<196 是安全带，留给标题与按钮列）：
  夜空星野 → 淡月与掠月的毕方 → 天裂自断柱断口撕上天顶
  → 昆仑玉峰（右，雪线压顶）→ 幽都城与青丘古木（中左）
  → 不周山断柱（中右，蒙版定形 + 皴纹 + 崩块）→ 两层云海（体积云）
  → 鲲背破水（左下）→ 前景断崖（右下，九尾狐与提灯行者）→ 高空青鸟衔光。
光影：主光在淡月（右上），次光在天裂（冷青）；前景压到近黑只留轮廓光；
      空气透视按远淡近浓排：远脊 HAZE（脚部化亮雾）→ 中景 MID → 近景 NEAR → 前景 INK。
材质：云（鼓包场法线的体积云）、雾（横向抖动带）、水面（水平色带 + 碎金倒影）、
      神光（锥形稀疏抖动，压在断柱之后）各自区分；朱砂只点灯笼、火羽、尾尖、提灯。

运行：python3 tools/menu_shanhai_pil.py
输出：assets/art/menu_shanhai_640.png（并导 docs/screenshots/1.21.10/art_2x|3x.png 供自检）
"""
import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

W, H = 640, 360
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "art", "menu_shanhai_640.png")
DEBUG = os.path.join(ROOT, "docs", "screenshots", "1.21.10")

## 主光：淡月圆心（与 menu_war_art.gd 的 MOON_CENTER 一致）。
LIGHT = (500.0, 96.0)


def C(s):
    return (int(s[1:3], 16), int(s[3:5], 16), int(s[5:7], 16))


# ═══════════════ 48 色调色板 ═══════════════
## 按明度递增排的色阶，shade() 把 0~1 的受光值映射到色阶上。
SKY = [C("#071524"), C("#0b2032"), C("#0f2b3c"), C("#143644"), C("#1a4149"),
       C("#234e4d")]
MOON = [C("#5b7c70"), C("#86a996"), C("#b4cdb2"), C("#dce8cb"), C("#f8f9ea")]
HAZE = [C("#36635c"), C("#457d70"), C("#558f7f"), C("#68a68f")]
MID = [C("#0c1e20"), C("#132c2c"), C("#1b3a36"), C("#244c42"), C("#2f6150"),
       C("#3d7a5f"), C("#4f9573")]
NEAR = [C("#04090b"), C("#081214"), C("#0d1a1c"), C("#122527"), C("#193133"),
        C("#223f3e"), C("#2d534d")]
CLOUD = [C("#0a191d"), C("#10272c"), C("#173336"), C("#204443"), C("#2b5a52"),
         C("#3a7560"), C("#52997e"), C("#8dc2a7")]
VERM = [C("#3d110d"), C("#631c13"), C("#8f2e1b"), C("#ba4426"), C("#df7545")]
MIST = [C("#2b5550"), C("#4d7f70")]
GOLD = [C("#7c5c2e"), C("#c39a52")]
ACCENT = C("#e9c07a")
INK = C("#03070a")

PALETTE = SKY + MOON + HAZE + MID + NEAR + CLOUD + VERM + MIST + GOLD \
    + [ACCENT, INK]

## 构图锚点（设计像素），menu_war_art.gd 的同名常量与此一致。
MOON_C = (500.0, 96.0)
MOON_R = 46.0
PILLAR_TOP = 96.0
PILLAR_BASE = 300.0
CLOUD_TOP = 232.0
RIFT_TOP = (430.0, 0.0)
RIFT_END = (388.0, 96.0)
FOX_FEET = (566.0, 314.0)
HERO_FEET = (508.0, 314.0)
BIFANG_C = (494.0, 100.0)
QINGNIAO_C = (252.0, 62.0)
KUN_C = (232.0, 310.0)
WATER_TOP = 316.0


# ═══════════════ 基础工具 ═══════════════
def ch(x, y):
    """2px 棋盘抖动的位置判定。"""
    return ((int(x) // 2) + (int(y) // 2)) % 2 == 0


def h2(x, y, s=0):
    v = (int(x) * 374761393 + int(y) * 668265263 + int(s) * 2147483647) & 0xFFFFFFFF
    v = (v ^ (v >> 13)) * 1274126177 & 0xFFFFFFFF
    return ((v ^ (v >> 16)) & 0xFFFF) / 65535.0


def n2(x, y):
    """低频相干噪声：让石面/云面有起伏而不是满屏粟点。"""
    return (math.sin(x * 0.085 + y * 0.051) + math.sin(x * 0.037 - y * 0.079 + 2.1)
            + math.sin(x * 0.019 + y * 0.013 + 4.2)) / 3.0


def px(img, x, y, color):
    if 0 <= x < W and 0 <= y < H:
        img.putpixel((int(x), int(y)), color)


def dith(img, x, y, color, ratio=0.5):
    """棋盘抖动：只在棋盘点落色，ratio 再稀疏一次。"""
    x, y = int(x), int(y)
    if not (0 <= x < W and 0 <= y < H) or not ch(x, y):
        return
    if ratio < 1.0 and h2(x, y, 7) > ratio:
        return
    img.putpixel((x, y), color)


def stroke(img, pts, color, width=1):
    ImageDraw.Draw(img).line([(int(round(a)), int(round(b))) for a, b in pts],
                             fill=color, width=width, joint="curve")


def fill(img, pts, color):
    ImageDraw.Draw(img).polygon([(int(round(a)), int(round(b))) for a, b in pts],
                                fill=color)


def get(img, x, y):
    if 0 <= x < W and 0 <= y < H:
        return img.getpixel((int(x), int(y)))
    return SKY[0]


def value_to_pixels(ramp, value, inside, img):
    """把一个 2×2 块的受光值落到色阶上：整块同色，或块内做棋盘两色抖动。"""
    k = max(0.0, min(1.0, value)) * (len(ramp) - 1)
    lo = int(k)
    if lo >= len(ramp) - 1:
        for p in inside:
            img.putpixel(p, ramp[-1])
        return
    f = k - lo
    base, up = ramp[lo], ramp[lo + 1]
    if f < 0.34:
        for p in inside:
            img.putpixel(p, base)
    elif f < 0.66:
        for p in inside:
            img.putpixel(p, up if ch(*p) else base)
    else:
        for p in inside:
            img.putpixel(p, up)


def paint_blocks(img, value_fn, ramp, box=None, mask=None):
    """按 2×2 块铺色：块内取一个受光值，抖动只发生在相邻块之间。"""
    mk = mask.load() if mask is not None else None
    x0, y0, x1, y1 = box if box is not None else (0, 0, W, H)
    for by in range(max(0, y0 // 2), min(H, (y1 + 1) // 2 + 1)):
        for bx in range(max(0, x0 // 2), min(W, (x1 + 1) // 2 + 1)):
            inside = []
            for dx in (0, 1):
                for dy in (0, 1):
                    x, y = bx * 2 + dx, by * 2 + dy
                    if x < W and y < H and (mk is None or mk[x, y]):
                        inside.append((x, y))
            if not inside:
                continue
            value_to_pixels(ramp, value_fn(bx * 2 + 0.5, by * 2 + 0.5), inside, img)


# ═══════════════ 蒙版与光照 ═══════════════
def new_mask():
    return Image.new("L", (W, H), 0)


def mask_poly(pts):
    m = new_mask()
    ImageDraw.Draw(m).polygon([(int(round(a)), int(round(b))) for a, b in pts], fill=255)
    return m


def mask_draw(fn):
    m = new_mask()
    fn(ImageDraw.Draw(m))
    return m


def outline_mask(img, mask, color=INK):
    mk = mask.load()
    for y in range(H):
        for x in range(W):
            if mk[x, y] and (x == 0 or y == 0 or x == W - 1 or y == H - 1
                             or not (mk[x - 1, y] and mk[x + 1, y]
                                     and mk[x, y - 1] and mk[x, y + 1])):
                img.putpixel((x, y), color)


def _tops(mask, x0, x1, y0, y1):
    """每列蒙版顶端：用来算法线（轮廓斜率）与皴纹。"""
    mk = mask.load()
    tops = {}
    for x in range(x0, x1):
        tops[x] = None
        for y in range(y0, y1):
            if mk[x, y]:
                tops[x] = y
                break
    last = None
    for x in range(x0, x1):
        if tops[x] is None:
            tops[x] = last
        else:
            last = tops[x]
    for x in range(x1 - 1, x0 - 1, -1):
        if tops[x] is None:
            tops[x] = last
        else:
            last = tops[x]
    return tops


def shade(img, mask, ramp, amb=0.14, lit=1.0, depth_k=0.45, tex=0.035, seed=1,
          light=LIGHT, near_k=0.32):
    """按「轮廓斜率法线 · 主光方向」给蒙版上色：亮面/暗面/体积一次出。

    法线由每列轮廓的斜率估出，再叠距主光的衰减与入蒙版深度的压暗；
    depth_k 取负值时底部反而提亮（远山脚化进亮雾，就是空气透视）。
    """
    box = mask.getbbox()
    if box is None:
        return
    x0, y0, x1, y1 = box
    tops = _tops(mask, x0, x1, y0, y1)
    span = max(1, y1 - y0)

    def value(x, y):
        xi, yi = int(x), int(y)
        t = tops.get(xi, yi) or yi
        slope = ((tops.get(xi + 3, t) or t) - (tops.get(xi - 3, t) or t)) / 6.0
        nx, ny = -slope, -1.0
        nl = math.hypot(nx, ny) or 1.0
        nx, ny = nx / nl, ny / nl
        lx, ly = light[0] - x, light[1] - y
        ll = math.hypot(lx, ly) or 1.0
        lam = (nx * lx + ny * ly) / ll
        depth = (y - t) / span
        falloff = min(1.0, math.hypot(light[0] - x, light[1] - y) / 470.0)
        return amb + lit * max(0.0, lam) * (1.0 - near_k * falloff) \
            - depth_k * depth + tex * n2(x, y)

    paint_blocks(img, value, ramp, (x0, y0, x1, y1), mask)


def striations(img, mask, spacing=6, color=None, ratio=0.5, seed=21, wave=1.2,
               depth_fade=True, start=5):
    """皴纹：沿脊线每隔几像素压一条 1px 暗线（跟着轮廓走），越深越稀。"""
    box = mask.getbbox()
    if box is None:
        return
    x0, y0, x1, y1 = box
    tops = _tops(mask, x0, x1, y0, y1)
    mk = mask.load()
    color = color or INK
    span = max(1, y1 - y0)
    for x in range(x0, x1):
        t = tops[x]
        if t is None:
            continue
        k = spacing + int(wave * math.sin(x * 0.09))
        y = t + k + start
        dash = (x // 5 + seed) % 3 != 0
        while y < y1:
            if dash and mk[x, y]:
                r = ratio
                if depth_fade:
                    r *= max(0.1, 1.0 - (y - t) / span * 0.8)
                if h2(x, y, seed) < r:
                    img.putpixel((x, y), color)
            y += spacing


def rim_light(img, mask, color, ratio=0.7, sides=("top", "right"), seed=17):
    """轮廓光：只在朝主光的上沿/右沿压 1px 亮边。"""
    mk = mask.load()
    box = mask.getbbox()
    if box is None:
        return
    x0, y0, x1, y1 = box
    for y in range(max(1, y0), min(H - 1, y1)):
        for x in range(max(1, x0), min(W - 1, x1)):
            if not mk[x, y]:
                continue
            edge = False
            if "top" in sides and not mk[x, y - 1]:
                edge = True
            if "right" in sides and not mk[x + 1, y]:
                edge = True
            if "left" in sides and not mk[x - 1, y]:
                edge = True
            if edge and h2(x, y, seed) < ratio:
                img.putpixel((x, y), color)


# ═══════════════ 天空 ═══════════════
def draw_sky(img):
    """夜空：大面平涂 + 地平线一条冷光带，只在天色交界处做 2px 棋盘过渡。

    平涂是像素画的地基——整片渐变加抖动会变成斜纹噪声；
    天空只在贴着地平线和月晕的地方才让颜色过渡。
    """
    for y in range(0, 264):
        if y < 168:
            base = SKY[1]
        elif y < 196:
            base = SKY[2]
        elif y < 232:
            base = SKY[3]
        else:
            base = SKY[4]
        for x in range(W):
            img.putpixel((x, y), base)
    # 交界处抖动过渡
    for edge, upper, lower in ((168, SKY[1], SKY[2]), (196, SKY[2], SKY[3]),
                               (232, SKY[3], SKY[4])):
        for dy in range(-4, 5):
            y = edge + dy
            if not (0 <= y < H):
                continue
            r = 0.5 + dy / 9.0
            for x in range(W):
                if ch(x, y) and h2(x, y, 3) < r:
                    img.putpixel((x, y), lower if dy > 0 else upper)
    # 地平线冷光
    for y in range(238, 262):
        for x in range(W):
            if ch(x, y) and h2(x, y, 5) < (y - 238) / 30.0:
                img.putpixel((x, y), SKY[5])
    # 月晕：只落稀疏棋盘点，近处密、远处稀
    for y in range(0, 250):
        for x in range(W):
            d = math.hypot((x - LIGHT[0]) * 0.9, (y - LIGHT[1]) * 1.2)
            if d > 180.0 or d < MOON_R:
                continue
            k = (1.0 - (d - MOON_R) / (180.0 - MOON_R)) ** 2.0
            if ch(x, y) and h2(x, y, 9) < k * 0.55:
                img.putpixel((x, y), SKY[3] if k < 0.45 else
                             (SKY[5] if k > 0.72 else SKY[4]))
    # 星野
    rng = random.Random(20260118)
    for _ in range(120):
        x = rng.randrange(0, W)
        y = rng.randrange(2, 190)
        t = 1.0 - y / 190.0
        if rng.random() > 0.15 + t * 0.5:
            continue
        r = rng.random()
        color = MOON[3] if r < 0.03 else (MOON[2] if r < 0.14 else HAZE[3])
        px(img, x, y, color)
        if r < 0.025 and y < 140:
            dith(img, x - 1, y, HAZE[3], 0.9)
            dith(img, x + 1, y, HAZE[3], 0.9)
    # 三只远雀
    for bx, by in ((146, 98), (163, 89), (178, 103)):
        for dx, dy in ((-2, 0), (-1, -1), (0, 0), (1, -1), (2, 0)):
            px(img, bx + dx, by + dy, HAZE[2])


def draw_moon(img):
    """淡月：整盘受光（近白），偏右上一点更亮，左下压三块月海，边缘一圈提亮。"""
    cx, cy = MOON_C
    r = MOON_R
    for y in range(int(cy - r - 2), int(cy + r + 2)):
        for x in range(int(cx - r - 2), int(cx + r + 2)):
            if not (0 <= x < W and 0 <= y < H):
                continue
            d = math.hypot(x - cx, y - cy)
            if d > r:
                if d <= r + 1.5:
                    dith(img, x, y, MOON[2], 0.35)
                continue
            core = math.hypot(x - (cx + 11), y - (cy - 10))
            if core < r * 0.55:
                img.putpixel((x, y), MOON[4])
            elif core < r * 0.9:
                img.putpixel((x, y), MOON[4] if ch(x, y) else MOON[3])
            else:
                img.putpixel((x, y), MOON[3])
            if d > r - 1.6:
                img.putpixel((x, y), MOON[4])
    # 月海：三块，边界走弧线
    for bx, by, rr, tone in ((482, 84, 8, MOON[2]), (514, 108, 6, MOON[2]),
                             (489, 114, 5, MOON[3])):
        for y in range(int(by - rr - 1), int(by + rr) + 2):
            for x in range(int(bx - rr - 1), int(bx + rr) + 2):
                d = math.hypot(x - bx, y - by)
                c = get(img, x, y)
                if d <= rr - 1 and c in MOON[3:5]:
                    img.putpixel((x, y), tone)
                elif d <= rr + 0.4 and c in MOON[4:5] and ch(x, y):
                    img.putpixel((x, y), tone)
    # 月前一缕薄云
    for x in range(468, 556):
        k = (x - 468) / 88.0
        y = 134 + int(3.0 * math.sin(k * 3.4)) - int(k * 5)
        if h2(x, y, 33) < 0.85 and get(img, x, y) in MOON[3:5]:
            px(img, x, y, CLOUD[3])


def draw_rift(img):
    """天裂：撕纸状 2px 白热缝心 + 1px 墨边 + 冷青神光，自天顶撕到断柱断口。"""
    jag = [(430, 0), (421, 12), (433, 25), (414, 39), (426, 53), (404, 68),
           (392, 82), (388, 94), (391, 104)]
    core = Image.new("L", (W, H), 0)
    ImageDraw.Draw(core).line(jag, fill=255, width=3, joint="curve")
    glow = core.filter(ImageFilter.MaxFilter(7))
    outer = core.filter(ImageFilter.MaxFilter(17))
    cr, gl, ot = core.load(), glow.load(), outer.load()
    for by in range(0, 62):
        for bx in range(174, 230):
            x, y = bx * 2, by * 2
            if not (0 <= x < W and 0 <= y < H) or cr[x, y] or cr[min(W - 1, x + 1), y]:
                continue
            if ot[x, y]:
                if gl[x, y]:
                    dith(img, x, y, MOON[1], 0.26)
                else:
                    dith(img, x, y, MOON[0], 0.09)
    for i in range(len(jag) - 1):
        x0, y0 = jag[i]
        x1, y1 = jag[i + 1]
        steps = max(abs(x1 - x0), abs(y1 - y0))
        for s in range(steps + 1):
            x = int(x0 + (x1 - x0) * s / steps)
            y = int(y0 + (y1 - y0) * s / steps)
            if not (0 <= y < H):
                continue
            img.putpixel((x, y), MOON[4])
            if s % 3:
                img.putpixel((x + 1, y), MOON[3])
            px(img, x - 1, y, INK)
            px(img, x + 2, y, INK)
    # 崩开的碎屑
    for bx, by, ex, ey in ((426, 18, 450, 5), (408, 64, 384, 53), (418, 42, 394, 30),
                           (399, 78, 374, 70)):
        for i in range(13):
            k = i / 12.0
            x = int(bx + (ex - bx) * k)
            y = int(by + (ey - by) * k)
            if 0 <= x < W and 0 <= y < H:
                img.putpixel((x, y), MOON[3] if k < 0.35 else MOON[1])
                if k < 0.28:
                    px(img, x, y + 1, INK)
    rng = random.Random(404)
    for _ in range(30):
        x = rng.randrange(384, 438)
        y = rng.randrange(4, 92)
        if abs(x - (430 - y * 0.42)) < 13:
            px(img, x, y, MOON[3] if rng.random() < 0.45 else MOON[2])


def draw_light_shaft(img):
    """神光：自断口斜落到云海的一道锥形冷光，只用稀疏棋盘点，压在断柱之后。"""
    for i in range(0, 88):
        y = 100 + i
        half = 12 + i * 0.26
        cx = 402.0 - i * 0.20
        for x in range(int(cx - half), int(cx + half)):
            if not (0 <= x < W and 0 <= y < H):
                continue
            t = 1.0 - abs(x - cx) / max(1.0, half)
            dith(img, x, y, MOON[1], 0.04 + 0.10 * t * t)


# ═══════════════ 远山（空气透视最淡的一层）═══════════════
def draw_far_ranges(img):
    """远山三层：每层只三五座宽峰，肩要缓、峰要圆，脚部化进亮雾。"""
    far = [(0, 208), (14, 198), (34, 190), (56, 180), (74, 174), (92, 180),
           (112, 190), (136, 198), (162, 204), (186, 208), (206, 202), (224, 190),
           (242, 182), (258, 180), (276, 188), (296, 200), (320, 208), (344, 212),
           (366, 206), (386, 196), (404, 188), (420, 186), (438, 194), (458, 204),
           (480, 212), (504, 216), (526, 210), (546, 198), (562, 190), (578, 188),
           (596, 196), (616, 206), (636, 212), (640, 214),
           (640, 258), (0, 258)]
    m = mask_poly(far)
    shade(img, m, HAZE, amb=0.16, lit=0.92, depth_k=-0.52, tex=0.02, seed=11,
          near_k=0.35)
    outline_mask(img, m, HAZE[0])
    rim_light(img, m, HAZE[3], 0.42, ("top", "right"), 12)
    striations(img, m, spacing=12, color=HAZE[0], ratio=0.07, seed=13, start=7)

    mid = [(0, 236), (18, 226), (40, 218), (62, 210), (80, 208), (98, 216),
           (120, 226), (146, 232), (172, 236), (198, 232), (220, 222), (240, 214),
           (258, 212), (276, 220), (298, 230), (324, 236), (350, 240), (376, 236),
           (398, 226), (418, 218), (436, 216), (454, 224), (476, 232), (502, 238),
           (528, 236), (550, 226), (570, 218), (588, 216), (606, 224), (626, 232),
           (640, 236), (640, 266), (0, 266)]
    m2 = mask_poly(mid)
    shade(img, m2, [HAZE[0], HAZE[1], HAZE[2]], amb=0.1, lit=0.95, depth_k=-0.3,
          tex=0.02, seed=15, near_k=0.35)
    outline_mask(img, m2, HAZE[0])
    rim_light(img, m2, HAZE[2], 0.38, ("top",), 16)
    striations(img, m2, spacing=10, color=HAZE[0], ratio=0.09, seed=17, start=6)

    # 谷底：一层压到水线的低丘，让城、林、柱脚都有落处
    valley = [(0, 276), (26, 268), (56, 264), (90, 268), (124, 274), (156, 278),
              (186, 274), (216, 266), (246, 262), (276, 268), (306, 276), (338, 280),
              (370, 276), (400, 268), (430, 264), (460, 270), (492, 278), (524, 282),
              (554, 276), (582, 268), (608, 266), (632, 272), (640, 274),
              (640, 322), (0, 322)]
    m3 = mask_poly(valley)
    shade(img, m3, [MID[0], MID[1], MID[2], MID[3]], amb=0.05, lit=1.1,
          depth_k=0.5, tex=0.03, seed=19, near_k=0.3)
    striations(img, m3, spacing=8, color=INK, ratio=0.1, seed=21, start=5)
    outline_mask(img, m3, INK)
    rim_light(img, m3, MID[4], 0.35, ("top",), 23)
    # 谷底草坡：沿脊线压短竖笔，再点几丛灌木，别让谷底空成一块板
    rng = random.Random(20260121)
    for _ in range(150):
        x = rng.randrange(2, W - 2)
        y = rng.randrange(266, 300)
        if get(img, x, y) not in MID and get(img, x, y) not in NEAR:
            continue
        for i in range(rng.randrange(2, 5)):
            if h2(x, y + i, 25) < 0.7:
                px(img, x, y + i, MID[3] if i == 0 else INK)
    for _ in range(26):
        x = rng.randrange(4, W - 4)
        y = rng.randrange(270, 300)
        if get(img, x, y) not in MID and get(img, x, y) not in NEAR:
            continue
        for dx, dy in ((0, 0), (-1, 0), (1, 0), (0, -1), (-1, -1), (1, -1)):
            if h2(x + dx, y + dy, 27) < 0.85:
                px(img, x + dx, y + dy, MID[1])


# ═══════════════ 昆仑玉峰 ═══════════════
def draw_kunlun(img):
    """昆仑：三峰叠玉，右坡受月光、左坡入影，雪线压顶，崖面挂细瀑。"""
    far = [(448, 250), (466, 226), (482, 214), (500, 222), (516, 208), (534, 218),
           (550, 202), (570, 212), (590, 200), (612, 210), (640, 202), (640, 262),
           (448, 262)]
    m_far = mask_poly(far)
    shade(img, m_far, [HAZE[1], HAZE[2], HAZE[3]], amb=0.3, lit=0.55, depth_k=-0.12,
          tex=0.03, seed=31, near_k=0.42)
    outline_mask(img, m_far, HAZE[0])

    main = [(518, 292), (532, 242), (546, 224), (558, 194), (570, 170), (581, 166),
            (592, 180), (604, 212), (616, 230), (630, 236), (640, 248), (640, 292)]
    second = [(460, 292), (474, 252), (488, 226), (499, 202), (509, 198), (517, 210),
              (529, 240), (541, 264), (541, 292)]
    for pts, seed in ((main, 37), (second, 41)):
        m = mask_poly(pts)
        shade(img, m, MID, amb=0.08, lit=1.12, depth_k=0.5, tex=0.04, seed=seed,
              near_k=0.28)
        striations(img, m, spacing=7, color=MID[0], ratio=0.4, seed=seed + 2, start=5)
        outline_mask(img, m, INK)
        rim_light(img, m, MID[6], 0.55, ("right",), seed + 7)
        # 雪线
        top_x = min(p[0] for p in pts)
        bot_x = max(p[0] for p in pts)
        for x in range(top_x, bot_x + 1):
            ys = [p[1] for p in pts if abs(p[0] - x) <= 1]
            if not ys:
                continue
            ty = min(ys)
            if ty > 212:
                continue
            depth = 4 + int(h2(x, 1, seed) * 11)
            for y in range(ty, ty + depth):
                c = get(img, x, y)
                if c not in MID and c not in INK:
                    continue
                if y < ty + 2:
                    px(img, x, y, MOON[3])
                elif h2(x, y, seed + 4) < 0.7:
                    px(img, x, y, MOON[2])
                elif h2(x, y, seed + 6) < 0.35:
                    px(img, x, y, MOON[1])
    # 山腰横台
    for x0, x1, y in ((556, 600, 236), (566, 604, 252)):
        stroke(img, [(x0, y), (x1, y)], MID[0])
        stroke(img, [(x0, y + 1), (x1, y + 1)], MID[5])
    # 细瀑
    for y in range(238, 288):
        x = 552 + int(math.sin(y * 0.45) * 1.2)
        px(img, x, y, CLOUD[6] if y % 7 else MOON[3])
        if ch(x + 1, y) and h2(x, y, 61) < 0.55:
            px(img, x + 1, y, CLOUD[4])
    # 山脚化雾
    for x in range(448, 640):
        for y in range(254, 292):
            if ch(x, y) and h2(x, y, 62) < 0.42 * (y - 254) / 38.0:
                px(img, x, y, HAZE[2])


# ═══════════════ 幽都城 ═══════════════
def draw_youdu(img):
    """幽都城：夯土城墙 + 两重檐门楼 + 角楼，右檐受月光、左檐入影，灯笼点朱砂。"""
    body = [(196, 274), (196, 242), (278, 242), (278, 274)]
    for x in range(196, 278, 6):
        fill(img, [(x, 238), (x + 4, 238), (x + 4, 244), (x, 244)], MID[1])
    m = mask_poly(body)
    shade(img, m, MID, amb=0.06, lit=1.0, depth_k=0.45, tex=0.04, seed=51)
    striations(img, m, spacing=5, color=INK, ratio=0.3, seed=53, start=5)
    outline_mask(img, m, INK)
    stroke(img, [(196, 242), (278, 242)], MID[5])
    towers = [((226, 242), (226, 226), (252, 226), (252, 242)),
              ((230, 226), (230, 212), (248, 212), (248, 226))]
    for i, (a, b, c, d) in enumerate(towers):
        tm = mask_poly([a, b, c, d])
        shade(img, tm, MID, amb=0.05, lit=1.15, depth_k=0.3, tex=0.03, seed=55 + i)
        outline_mask(img, tm, INK)
    for y, x0, x1, peak in ((226, 210, 264, 237), (212, 214, 260, 237)):
        eave = mask_poly([(x0, y), (x1, y), (x1 - 4, y - 6), (x0 + 4, y - 6)])
        shade(img, eave, MID, amb=0.09, lit=1.15, depth_k=0.2, tex=0.02, seed=60 + y)
        outline_mask(img, eave, INK)
        stroke(img, [(x0 + 2, y - 6), (x1 - 2, y - 6)], MID[6])
        px(img, x0 - 1, y - 7, MID[2])
        px(img, x0 - 2, y - 8, MID[3])
        px(img, x1 + 1, y - 7, MID[4])
        px(img, x1 + 2, y - 8, MID[5])
        px(img, peak, y - 9, MOON[2])
        px(img, peak, y - 10, MOON[1])
    for bx in (198, 262):
        t = mask_poly([(bx, 244), (bx, 230), (bx + 12, 230), (bx + 12, 244)])
        shade(img, t, MID, amb=0.07, lit=1.1, depth_k=0.35, tex=0.03, seed=71 + bx)
        outline_mask(img, t, INK)
        roof = mask_poly([(bx - 3, 230), (bx + 15, 230), (bx + 11, 224), (bx + 1, 224)])
        shade(img, roof, MID, amb=0.09, lit=1.15, depth_k=0.2, tex=0.02, seed=73 + bx)
        outline_mask(img, roof, INK)
        stroke(img, [(bx + 2, 224), (bx + 10, 224)], MID[6])
    fill(img, [(232, 244), (232, 234), (242, 234), (242, 244)], INK)
    for lx, ly in ((206, 238), (270, 238), (222, 214), (254, 214), (239, 202)):
        px(img, lx, ly, VERM[3])
        px(img, lx + 1, ly, ACCENT)
        px(img, lx, ly + 1, VERM[2])
        px(img, lx + 1, ly + 1, VERM[3])
        px(img, lx + 1, ly + 2, VERM[0])
        px(img, lx, ly + 2, VERM[0])
        dith(img, lx - 1, ly, VERM[1], 0.7)
        dith(img, lx + 2, ly, VERM[1], 0.7)
        dith(img, lx, ly - 2, VERM[1], 0.4)
        px(img, lx + 1, ly + 1, GOLD[1])
    # 城下灯火洇出的暖雾
    for x in range(192, 284):
        for y in range(248, 276):
            if ch(x, y) and h2(x, y, 57) < 0.10 * (1.0 - (y - 248) / 28.0):
                px(img, x, y, VERM[1])


# ═══════════════ 青丘古木 ═══════════════
def tree(img, tx, ty, th, lean, seed):
    """青丘古木：扭干 + 三团云头冠，冠顶压月光，冠下留影。"""
    trunk = mask_draw(lambda d: d.line(
        [(tx, ty), (tx + lean, ty - th // 2), (tx - 1 + lean, ty - th + 11)],
        fill=255, width=3))
    shade(img, trunk, NEAR, amb=0.08, lit=1.1, depth_k=0.2, tex=0.05, seed=seed)
    outline_mask(img, trunk, INK)
    cy = ty - th + 11
    for i, (dx, dy, rx, ry) in enumerate(((0, 0, 12, 6), (-10, 3, 9, 5), (10, 2, 9, 5),
                                          (1, -6, 9, 4))):
        ccx, ccy = tx + dx, cy + dy
        m = mask_draw(lambda d, a=ccx, b=ccy, r1=rx, r2=ry:
                      d.ellipse([a - r1, b - r2, a + r1, b + r2], fill=255))
        shade(img, m, NEAR + [CLOUD[4]], amb=0.06, lit=1.15, depth_k=0.35, tex=0.06,
              seed=seed + i * 3)
        outline_mask(img, m, INK)
        rim_light(img, m, CLOUD[5], 0.75, ("top", "right"), seed + i)
    for dx, dy in ((-8, 4), (7, 3)):
        stroke(img, [(tx - 1, cy + 8), (tx - 1 + dx, cy + 2)], NEAR[1])
        stroke(img, [(tx, cy + 9), (tx + dx, cy + 3)], INK)


def draw_qingqiu(img):
    crest = [(248, 284), (256, 260), (272, 250), (292, 254), (310, 244), (330, 252),
             (348, 244), (362, 256), (368, 284)]
    m = mask_poly(crest)
    shade(img, m, MID, amb=0.08, lit=0.95, depth_k=0.45, tex=0.04, seed=81)
    striations(img, m, spacing=6, color=INK, ratio=0.28, seed=83, start=5)
    outline_mask(img, m, INK)
    rim_light(img, m, MID[6], 0.45, ("top",), 85)
    for tx, ty, th, lean, seed in ((268, 254, 40, -2, 91), (300, 250, 52, 1, 95),
                                   (338, 254, 33, 2, 99)):
        tree(img, tx, ty, th, lean, seed)


# ═══════════════ 不周山断柱 ═══════════════
PILLAR_LEFT = [(376, 96), (368, 116), (360, 136), (366, 156), (352, 178),
               (342, 200), (350, 222), (336, 244), (346, 266), (338, 300)]
PILLAR_RIGHT = [(426, 100), (434, 120), (428, 142), (440, 162), (432, 184),
                (444, 206), (436, 228), (450, 250), (440, 272), (470, 300)]
PILLAR_BREAK = [(376, 96), (384, 106), (392, 95), (400, 108), (408, 97),
                (416, 110), (426, 100)]


def _interp(pts, y):
    if y <= pts[0][1]:
        return pts[0][0]
    if y >= pts[-1][1]:
        return pts[-1][0]
    for i in range(len(pts) - 1):
        (x0, y0), (x1, y1) = pts[i], pts[i + 1]
        if y0 <= y <= y1:
            k = (y - y0) / max(1, y1 - y0)
            return x0 + (x1 - x0) * k
    return pts[-1][0]


def _break_y(x):
    for i in range(len(PILLAR_BREAK) - 1):
        (x0, y0), (x1, y1) = PILLAR_BREAK[i], PILLAR_BREAK[i + 1]
        if x0 <= x <= x1:
            k = (x - x0) / max(1, x1 - x0)
            return y0 + (y1 - y0) * k
    return PILLAR_BREAK[0][1]


def draw_pillar(img):
    """不周山断柱：蒙版定形（斜劈断口 + 崩角 + 缺块），再三面石、层理、压裂、点苔。"""
    top, base = int(PILLAR_TOP), int(PILLAR_BASE)
    mask = new_mask()
    md = ImageDraw.Draw(mask)
    left, right = {}, {}
    for y in range(top, base + 1):
        jl = (h2(y, 1, 71) - 0.5) * 5.0 + (2.0 if y % 23 == 0 else 0.0)
        jr = (h2(y, 2, 72) - 0.5) * 5.0 - (2.0 if y % 29 == 0 else 0.0)
        left[y] = int(_interp(PILLAR_LEFT, y) + jl)
        right[y] = int(_interp(PILLAR_RIGHT, y) + jr)
        for x in range(left[y], right[y]):
            if y >= _break_y(x):
                mask.putpixel((x, y), 255)
    for pts in ([(414, 132), (444, 126), (452, 168), (430, 176), (410, 158)],
                [(330, 214), (352, 210), (356, 236), (336, 240)],
                [(430, 258), (458, 252), (462, 278), (440, 282)],
                [(444, 168), (466, 158), (470, 186), (450, 192)]):
        md.polygon(pts, fill=0)
    mk = mask.load()

    def value(x, y):
        l, r = left.get(int(y), 336), right.get(int(y), 470)
        span = max(1, r - l)
        k = max(0.0, min(1.0, (x - l) / span))
        v = 0.14 + 0.60 * k ** 1.35 + 0.04 * n2(x, y)
        v -= 0.12 * max(0.0, (y - top) / float(base - top) - 0.5)
        return v

    paint_blocks(img, value, NEAR, (330, top, 472, base), mask)
    # 层理：横缝 + 缝下 1px 亮边（只在左半，右半吃光看得见石面）
    for cy in (146, 214):
        for x in range(left.get(cy, 360) - 2, 404):
            wob = int(1.5 * math.sin(x * 0.21 + cy))
            y = cy + wob
            if 0 <= y < H and mk[x, y]:
                px(img, x, y, INK)
                if h2(x, y, 61) < 0.5 and mk[x, y + 1]:
                    px(img, x, y + 1, NEAR[4])
    # 竖槽：只留柱右半的三道风蚀槽
    for k in (0.62, 0.78, 0.9):
        for y in range(top + 40, base):
            l, r = left[y], right[y]
            x = int(l + (r - l) * k)
            if 0 <= x < W and mk[x, y] and y % 29 < 18:
                px(img, x, y, NEAR[0])
                if mk[min(W - 1, x + 1), y]:
                    px(img, x + 1, y, NEAR[5])
    # 主裂 + 分叉
    crack = [(404, 138), (396, 160), (408, 182), (392, 206), (402, 230), (386, 254),
             (396, 276), (384, 300)]
    for i in range(len(crack) - 1):
        x0, y0 = crack[i]
        x1, y1 = crack[i + 1]
        steps = max(abs(x1 - x0), abs(y1 - y0))
        for s in range(steps + 1):
            x = int(x0 + (x1 - x0) * s / steps)
            y = int(y0 + (y1 - y0) * s / steps)
            if not (0 <= x < W and 0 <= y < H) or not mk[x, y]:
                continue
            img.putpixel((x, y), INK)
            if mk[min(W - 1, x + 1), y]:
                px(img, x + 1, y, NEAR[5])
            if s % 5 == 0:
                px(img, x - 1, y, NEAR[0])
            if s % 31 == 0:
                px(img, x, y + 1, MOON[1])
    for sx, sy, ex, ey in ((400, 188, 372, 198), (396, 248, 420, 260),
                           (398, 220, 368, 230), (398, 280, 372, 292),
                           (410, 150, 436, 158)):
        for i in range(14):
            k = i / 13.0
            x = int(sx + (ex - sx) * k)
            y = int(sy + (ey - sy) * k)
            if 0 <= x < W and 0 <= y < H and mk[x, y]:
                px(img, x, y, INK)
    # 苔
    rng = random.Random(515)
    for _ in range(36):
        x = rng.randrange(340, 452)
        y = rng.randrange(134, 298)
        if 0 <= x < W and mk[x, y] and ch(x, y) and rng.random() < 0.55:
            img.putpixel((x, y), MID[2] if rng.random() < 0.6 else MID[3])
    outline_mask(img, mask, INK)
    # 受光：右棱整条吃光，左棱只留一线冷边
    for y in range(top + 8, base - 14):
        r = right.get(y)
        if r is not None and 3 <= r < W - 1:
            if mk[r - 1, y]:
                px(img, r - 1, y, NEAR[6])
            if mk[r - 2, y] and y % 5 < 3:
                px(img, r - 2, y, NEAR[5])
            if mk[r - 3, y] and y % 9 < 4:
                px(img, r - 3, y, NEAR[4])
        l = left.get(y)
        if l is not None and 2 <= l < W - 2 and mk[l + 1, y] and h2(y, 3, 23) < 0.45:
            px(img, l + 1, y, NEAR[3])
    # 断口被天裂照亮：一条受光顶面
    for x in range(374, 428):
        by = int(_break_y(x))
        if 0 <= by < H and mk[x, min(H - 1, by)]:
            px(img, x, by, MOON[2])
            if x % 3 == 0 and mk[x, min(H - 1, by + 1)]:
                px(img, x, by + 1, MID[5])

    # 悬浮断块
    cap = mask_poly([(374, 92), (394, 82), (410, 90), (402, 100), (380, 102)])
    cm = cap.load()
    for y in range(80, 104):
        for x in range(370, 414):
            if cm[x, y]:
                img.putpixel((x, y), NEAR[3] if y > 86 else NEAR[4])
    outline_mask(img, cap, INK)
    rim_light(img, cap, MID[5], 0.9, ("top", "right"), 23)
    for _ in range(22):
        x = rng.randrange(360, 428)
        y = rng.randrange(100, 140)
        if ch(x, y):
            px(img, x, y, NEAR[3] if rng.random() < 0.7 else NEAR[4])


# ═══════════════ 云海（体积云）═══════════════
def _blob_field(lobes, thresh):
    f = {}
    for cx, cy, rx, ry in lobes:
        for y in range(int(cy - ry), int(cy + ry) + 1):
            if not (0 <= y < H):
                continue
            for x in range(int(cx - rx), int(cx + rx) + 1):
                if not (0 <= x < W):
                    continue
                k = 1.0 - ((x - cx) / rx) ** 2 - ((y - cy) / ry) ** 2
                if k > 0.0 and k > f.get((x, y), 0.0):
                    f[(x, y)] = k
    out = {}
    for (x, y), v in f.items():
        s = 0.0
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                s += f.get((x + dx, y + dy), 0.0)
        out[(x, y)] = s / 9.0
    return {p: v for p, v in out.items() if v > thresh * 0.5}


def cloud_bank(img, lobes, thresh, ramp, amb=0.16, lit=1.15, seed=7, edge=CLOUD[0],
               highlight=CLOUD[7], details=60, cap=3):
    """一层云：鼓包场求法线塑体积，顶沿再压一条受光宽带，云脚沉下去。

    顶沿的亮带是按「离云顶的行数」算的，所以每条云脊都有一条连续银边，
    不会变成一排点。
    """
    f = _blob_field(lobes, thresh)
    pts = [p for p, v in f.items() if v > thresh]
    mask = new_mask()
    for (x, y) in pts:
        mask.putpixel((x, y), 255)

    def value(x, y):
        xi, yi = int(x), int(y)
        gx = f.get((xi + 1, yi), 0.0) - f.get((xi - 1, yi), 0.0)
        gy = f.get((xi, yi + 1), 0.0) - f.get((xi, yi - 1), 0.0)
        nx, ny = -gx, -gy
        nl = math.hypot(nx, ny) or 1.0
        nx, ny = nx / nl, ny / nl
        lx, ly = LIGHT[0] - x, LIGHT[1] - y
        ll = math.hypot(lx, ly) or 1.0
        lam = (nx * lx + ny * ly) / ll
        v = f.get((xi, yi), thresh)
        val = amb + lit * max(0.0, lam) ** 0.8 * (0.4 + 0.6 * v) + 0.18 * v
        val -= 0.26 * max(0.0, -lam)
        return val + 0.03 * n2(x, y)

    box = mask.getbbox()
    if box is None:
        return
    paint_blocks(img, value, ramp, box, mask)
    # 每列云顶：亮带与云脚都按到顶的距离算
    tops = {}
    for (x, y) in pts:
        if y < tops.get(x, H):
            tops[x] = y
    rng = random.Random(seed + 31)
    for (x, y) in pts:
        t = tops.get(x, y)
        d = y - t
        near = 1.0 - min(1.0, math.hypot(x - LIGHT[0], (y - LIGHT[1]) * 1.5) / 430.0)
        if d < cap:
            # 顶沿：连续的受光带，朝月一侧几乎纯白
            if d == 0:
                img.putpixel((x, y), MOON[2] if near > 0.45 else highlight)
            elif near > 0.3:
                img.putpixel((x, y), highlight if d == 1 else ramp[-2])
        elif (x, y + 1) not in f or f[(x, y + 1)] <= thresh:
            if h2(x, y, seed) < 0.55:
                img.putpixel((x, y), ramp[0])
    # 云内笔触：水平短线，读成云絮
    for _ in range(details):
        x = rng.randrange(0, W)
        y = rng.randrange(int(CLOUD_TOP), 330)
        if (x, y) not in f or f[(x, y)] <= thresh:
            continue
        ln = rng.randrange(3, 8)
        tone = ramp[max(0, len(ramp) // 2 - 1)] if rng.random() < 0.5 else ramp[-2]
        for i in range(ln):
            if (x + i, y) in f and f[(x + i, y)] > thresh:
                px(img, x + i, y, tone)


def draw_clouds(img):
    """云海：两层银白云脊横在谷底之上，脊顶受月光、云脚化进水面。

    脊线由三组正弦叠加出鼓包，脊下压几行影，脚部用抖动散掉——
    这样它是「浮着的一片云」，不是「长在地上的一排山」。
    """
    for base, thick, tones, ph, seed, amp in (
            (270, 22, (CLOUD[4], CLOUD[6], CLOUD[2]), 1.4, 301, (5.0, 2.4, 1.2)),
            (286, 22, (CLOUD[5], CLOUD[7], CLOUD[0]), 4.1, 303, (6.5, 3.0, 1.5))):
        body, crest, shade = tones
        rng = random.Random(seed)
        bumps = [(rng.uniform(0, W), rng.uniform(30, 60), rng.uniform(2.5, 7.0))
                 for _ in range(7)]
        for x in range(W):
            h = amp[0] * math.sin(x * 0.0098 + ph) + amp[1] * math.sin(x * 0.0243 + ph * 2.2) \
                + amp[2] * math.sin(x * 0.0571 + ph * 3.1)
            for cx, wid, rise in bumps:
                h += rise * math.exp(-((x - cx) / wid) ** 2)
            top = int(round(base - h))
            near = 1.0 - min(1.0, math.hypot(x - LIGHT[0], (top - LIGHT[1]) * 1.5) / 380.0)
            for y in range(top, min(H, top + thick)):
                k = (y - top) / float(thick)
                if k > 0.62:
                    if h2(x, y, seed + 1) > (1.0 - k) / 0.38 * 0.95:
                        continue
                    px(img, x, y, shade)
                elif k > 0.34:
                    px(img, x, y, body if h2(x, y, seed + 2) < 0.35 else shade)
                elif y == top:
                    px(img, x, y, CLOUD[7] if near > 0.35 else crest)
                else:
                    px(img, x, y, crest if near > 0.45 else body)
            # 脊上一线月光
            if near > 0.4 and h2(x, top, seed + 3) < 0.6:
                px(img, x, top - 1, CLOUD[7])
    # 断柱脚与崖根的云：柱子从云里立起来
    for cx, cy, rx, ry in ((352, 296, 38, 9), (300, 298, 24, 6),
                           (604, 300, 32, 8), (634, 296, 22, 6)):
        for y in range(int(cy - ry), int(cy + ry) + 1):
            for x in range(int(cx - rx), int(cx + rx) + 1):
                if not (0 <= x < W and 0 <= y < H):
                    continue
                if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 > 1.0:
                    continue
                if y < cy - ry * 0.35:
                    px(img, x, y, CLOUD[7] if h2(x, y, 307) < 0.8 else CLOUD[6])
                elif y < cy + ry * 0.2:
                    px(img, x, y, CLOUD[4])
                elif h2(x, y, 309) < 0.5:
                    px(img, x, y, CLOUD[1])


# ═══════════════ 水面 ═══════════════
def draw_water(img):
    """静止水面：一条条水平的明暗带 + 纵向碎金倒影，和云、雾的质地完全不同。"""
    top = int(WATER_TOP)

    def value(x, y):
        d = (y - top) / float(H - top)
        return 0.58 - d * 0.56 + 0.05 * math.sin(y * 0.9)

    paint_blocks(img, value, [CLOUD[2], CLOUD[1], NEAR[1], NEAR[0]], (0, top, 448, H))
    # 水天线：一条比云更硬、更直的亮线
    for x in range(0, 448):
        if h2(x, top, 141) < 0.9:
            px(img, x, top - 1, CLOUD[4])
        if ch(x, top):
            px(img, x, top, CLOUD[3])
    # 横向水纹：每隔 4~6px 一条，长度成组、不乱撒点
    rng = random.Random(20260119)
    y = top + 3
    while y < H:
        x = rng.randrange(-20, 400)
        while x < 448:
            ln = rng.randrange(6, 26)
            tone = CLOUD[5] if rng.random() < 0.5 else CLOUD[4]
            if y > top + 20:
                tone = CLOUD[4] if rng.random() < 0.5 else CLOUD[3]
            for i in range(ln):
                if 0 <= x + i < 448:
                    px(img, x + i, y, tone)
            x += ln + rng.randrange(6, 20)
        y += rng.randrange(4, 7)
    # 倒影：淡月的碎金与幽都的灯影各拖一道
    for cx, width, tone in ((344, 34, MOON[2]), (382, 20, MOON[3]), (206, 10, VERM[2])):
        yy = top + 2
        while yy < min(H, top + 34):
            k = (yy - top) / 34.0
            if rng.random() < 0.7 - k * 0.4:
                w = int(width * (0.4 + k * 0.8))
                x0 = cx - w // 2 + rng.randrange(-2, 3)
                for i in range(w):
                    if 0 <= x0 + i < 448:
                        px(img, x0 + i, yy, tone if rng.random() < 0.6 else CLOUD[4])
            yy += rng.randrange(2, 5)
    # 水面与云脚之间的水汽
    for x in range(0, 448):
        for y2 in range(top - 3, top + 1):
            if ch(x, y2) and h2(x, y2, 149) < 0.3:
                px(img, x, y2, MIST[0])


# ═══════════════ 鲲 ═══════════════
def draw_kun(img):
    """鲲：从水面拱起的长背，湿光勾脊、背鳍立起、尾鳍压在水里，周围起涟漪。"""
    cx, cy = KUN_C
    apex_y = cy - 4
    back = [(cx - 78, 338), (cx - 66, 318), (cx - 50, 306), (cx - 30, apex_y - 2),
            (cx - 4, apex_y), (cx + 22, apex_y + 2), (cx + 44, 310),
            (cx + 58, 320), (cx + 64, 338)]
    m = mask_poly(back)
    shade(img, m, [INK, NEAR[0], NEAR[1], NEAR[2], NEAR[3]], amb=0.05, lit=1.05,
          depth_k=0.45, tex=0.04, seed=161)
    outline_mask(img, m, INK)
    for i in range(-52, 52):
        x = cx + i
        k = 1.0 - abs(i) / 56.0
        y = apex_y + int((1 - k) * 12) + int(1.2 * math.sin(i * 0.4))
        px(img, x, y, CLOUD[6] if h2(x, y, 165) < 0.4 else CLOUD[5])
        if h2(x, y, 167) < 0.45:
            px(img, x, y + 1, CLOUD[4])
    fin = mask_poly([(cx + 2, apex_y + 1), (cx + 16, apex_y - 18), (cx + 20, apex_y - 16),
                     (cx + 12, apex_y + 1)])
    shade(img, fin, [INK, NEAR[1], NEAR[3]], amb=0.08, lit=1.05, depth_k=0.2,
          tex=0.03, seed=169)
    outline_mask(img, fin, INK)
    rim_light(img, fin, CLOUD[6], 0.9, ("top", "right"), 171)
    tail = mask_poly([(cx + 60, 318), (cx + 84, 300), (cx + 92, 302), (cx + 84, 318),
                      (cx + 94, 316), (cx + 76, 332), (cx + 66, 338)])
    shade(img, tail, [INK, NEAR[0], NEAR[2]], amb=0.08, lit=1.0, depth_k=0.3,
          tex=0.03, seed=173)
    outline_mask(img, tail, INK)
    rim_light(img, tail, CLOUD[5], 0.8, ("top", "right"), 175)
    pec = mask_poly([(cx - 40, 316), (cx - 18, 330), (cx - 44, 336)])
    shade(img, pec, [INK, NEAR[1], NEAR[2]], amb=0.06, lit=0.95, depth_k=0.2,
          tex=0.03, seed=177)
    outline_mask(img, pec, INK)
    for ring, (rx, ry) in enumerate(((86, 6), (70, 5), (54, 4))):
        for a in range(0, 360, 3):
            rr = math.radians(a)
            x = int(cx + math.cos(rr) * rx)
            y = int(318 + math.sin(rr) * ry)
            if 0 <= x < W and 0 <= y < H and h2(x, y, 181 + ring) < 0.4:
                px(img, x, y, CLOUD[5] if ring == 0 else CLOUD[3])


# ═══════════════ 毕方 / 青鸟 ═══════════════
def draw_bifang(img):
    """毕方：单足火鸟掠过月面，暗剪影 + 朱砂飞羽 + 火星尾迹，贴月盘勾一圈冷光。"""
    cx, cy = BIFANG_C
    body = mask_poly([(cx - 7, cy + 1), (cx - 5, cy - 3), (cx + 2, cy - 4),
                      (cx + 7, cy - 1), (cx + 6, cy + 3), (cx - 3, cy + 4)])
    upper = mask_poly([(cx - 3, cy - 2), (cx + 4, cy - 17), (cx + 8, cy - 16),
                       (cx + 5, cy - 13), (cx + 10, cy - 12), (cx + 2, cy - 2)])
    lower = mask_poly([(cx - 1, cy + 2), (cx + 6, cy + 17), (cx + 10, cy + 16),
                       (cx + 7, cy + 12), (cx + 12, cy + 11), (cx + 3, cy + 3)])
    for m in (body, upper, lower):
        mk = m.load()
        box = m.getbbox()
        for y in range(box[1], box[3]):
            for x in range(box[0], box[2]):
                if mk[x, y]:
                    img.putpixel((x, y), INK)
        rim_light(img, m, MOON[2], 0.8, ("top", "right"), 191)
    for x, y in ((cx + 4, cy - 17), (cx + 10, cy - 12), (cx + 6, cy + 17),
                 (cx + 12, cy + 11)):
        px(img, x, y, VERM[3])
        px(img, x + 1, y, VERM[2])
        px(img, x, y - 1, VERM[4])
    stroke(img, [(cx - 4, cy - 1), (cx - 9, cy - 6), (cx - 13, cy - 8)], INK, 2)
    fill(img, [(cx - 17, cy - 10), (cx - 12, cy - 11), (cx - 12, cy - 7),
               (cx - 16, cy - 6)], INK)
    stroke(img, [(cx - 23, cy - 9), (cx - 17, cy - 10)], INK)
    px(img, cx - 14, cy - 9, VERM[4])
    px(img, cx - 15, cy - 10, VERM[3])
    stroke(img, [(cx - 14, cy - 11), (cx - 11, cy - 15)], VERM[3])
    stroke(img, [(cx - 13, cy - 11), (cx - 9, cy - 13)], VERM[2])
    stroke(img, [(cx + 2, cy + 4), (cx + 6, cy + 10)], INK)
    stroke(img, [(cx + 4, cy + 10), (cx + 9, cy + 11)], INK)
    for ex, ey in ((cx + 13, cy - 2), (cx + 14, cy + 2), (cx + 12, cy + 6)):
        stroke(img, [(cx + 5, cy + 1), (ex, ey)], VERM[3] if ey < cy + 2 else VERM[2])
    for i in range(7):
        x = cx + 15 + i * 6
        y = cy + int(4 * math.sin(i * 1.2))
        if i % 2 == 0:
            px(img, x, y, VERM[3] if i < 3 else VERM[2])
        if i % 3 == 0:
            px(img, x + 1, y + 2, VERM[4] if i < 2 else VERM[1])


## 青鸟：衔光横穿，青绿剪影，上下双翼，三根尾翎。
QINGNIAO = [
    "..........kkkk......",
    ".....k...kkkkk......",
    "....kkkkkkkkkkk.....",
    "...kkkkkkkkkkkkkkk..",
    "..kkkkkkkkkkkkkkkkk.",
    "...kk.kkkkkkk.......",
    "..kk...kkkk.........",
    ".kk.................",
]


def draw_qingniao(img):
    cx, cy = QINGNIAO_C
    ox, oy = int(cx) - 10, int(cy) - 3
    for j, line in enumerate(QINGNIAO):
        for i, c in enumerate(line):
            if c != "k":
                continue
            x, y = ox + i, oy + j
            if not (0 <= x < W and 0 <= y < H):
                continue
            img.putpixel((x, y), NEAR[3] if j > 1 else NEAR[4])
            if j <= 1 and h2(x, y, 201) < 0.5:
                img.putpixel((x, y), CLOUD[5])
    for x, y, tone in ((ox + 18, oy + 3, MOON[4]), (ox + 19, oy + 4, MOON[4]),
                       (ox + 20, oy + 4, MOON[3]), (ox + 21, oy + 3, MOON[3])):
        px(img, x, y, tone)
    dith(img, ox + 18, oy + 2, MOON[2], 0.7)
    dith(img, ox + 19, oy + 5, MOON[2], 0.6)
    for x, y in ((ox - 2, oy + 2), (ox - 5, oy + 1), (ox - 9, oy + 3)):
        dith(img, x, y, CLOUD[5], 0.9)


# ═══════════════ 前景断崖 ═══════════════
CLIFF = [(388, 338), (402, 326), (420, 320), (444, 317), (470, 316), (500, 315),
         (540, 314), (580, 313), (618, 312), (640, 311), (640, 360), (388, 360)]


def draw_rim_mist(img):
    """崖前一层薄雾：给九尾狐与行者一块亮的底，剪影才从暗崖上分得出来。"""
    for x in range(350, W):
        for y in range(294, 322):
            k = math.sin((x - 350) / 290.0 * math.pi) * (1.0 - abs(y - 308) / 15.0)
            if k > 0 and h2(x, y, 251) < k * 0.8:
                px(img, x, y, MIST[1] if h2(x, y, 253) < 0.45 else MIST[0])
    for x in range(0, 250):
        for y in range(306, 326):
            k = math.sin((x + 40) / 290.0 * math.pi) * (1.0 - abs(y - 316) / 10.0)
            if k > 0 and h2(x, y, 255) < k * 0.45:
                px(img, x, y, MIST[0])


def draw_foreground(img):
    m = mask_poly(CLIFF)
    shade(img, m, [INK, NEAR[0], NEAR[1], NEAR[2]], amb=0.0, lit=1.15, depth_k=0.5,
          tex=0.04, seed=211)
    rng = random.Random(3388)
    for _ in range(14):
        x = rng.randrange(392, 636)
        y = rng.randrange(318, 348)
        ln = rng.randrange(4, 13)
        dx = rng.choice((-1, 0, 0, 1))
        for i in range(ln):
            xx, yy = x + dx * i, y + i
            if 0 <= xx < W and 0 <= yy < H and get(img, xx, yy) != INK:
                px(img, xx, yy, INK)
            if h2(xx, yy, 213) < 0.25:
                px(img, xx + 1, yy, NEAR[2])
    for _ in range(24):
        x = rng.randrange(420, 638)
        y = rng.randrange(326, 356)
        for k in range(rng.randrange(3, 8)):
            if ch(x, y + k) and h2(x, y + k, 215) < 0.45:
                px(img, x, y + k, MID[1] if rng.random() < 0.55 else NEAR[2])
    for gx in (430, 462, 532, 598, 626):
        stroke(img, [(gx, 313), (gx - 3, 303)], MID[2])
        stroke(img, [(gx + 1, 313), (gx + 3, 300)], MID[3])
        stroke(img, [(gx + 2, 313), (gx + 6, 302)], MID[1])
    outline_mask(img, m, INK)
    # 崖顶受光：一条断续亮边
    for x in range(392, 640):
        for y in range(306, 342):
            if get(img, x, y) == INK and get(img, x, y + 1) not in (INK, NEAR[0]):
                if h2(x, y, 217) < 0.66:
                    px(img, x, y, NEAR[3] if h2(x, y, 219) < 0.5 else NEAR[4])
                break
    draw_fox(img)
    draw_hero(img)


def draw_fox(img):
    """九尾狐：立在前景崖沿，吻朝左，九尾向右上扇开，尾尖点朱砂，背脊一道轮廓光。"""
    fx, fy = FOX_FEET
    root_x, root_y = fx + 11, fy - 12
    tails = [(round(math.cos(math.radians(-58 + i * 8)) * (48 - abs(i - 3) * 3)),
              round(math.sin(math.radians(-58 + i * 8)) * (48 - abs(i - 3) * 3)))
             for i in range(9)]

    def body(d):
        # 九条尾：整扇先并根，再在尾与尾之间开 1px 缝，1× 下数得清
        for i, (dx, dy) in enumerate(tails):
            ex, ey = root_x + dx, root_y + dy
            mx = root_x + dx * 0.55 + 2
            my = root_y + dy * 0.55 - 5
            d.line([(root_x, root_y), (mx, my), (ex, ey)], fill=255, width=4)
        for i in range(len(tails) - 1):
            ax, ay = tails[i]
            bx, by = tails[i + 1]
            for k in range(39, 50):
                t = k / 48.0
                x = root_x + (ax + bx) * 0.5 * t
                y = root_y + (ay + by) * 0.5 * t - 3 * t
                d.point([(x, y)], fill=0)

        d.polygon([(fx - 13, fy - 1), (fx - 13, fy - 11), (fx - 8, fy - 15),
                   (fx + 1, fy - 16), (fx + 10, fy - 13), (fx + 13, fy - 7),
                   (fx + 13, fy - 1)], fill=255)
        for lx in (fx - 12, fx - 7, fx + 5, fx + 10):
            d.rectangle([lx, fy - 5, lx + 2, fy], fill=255)
        d.polygon([(fx - 12, fy - 14), (fx - 8, fy - 20), (fx - 2, fy - 21),
                   (fx + 1, fy - 16), (fx - 1, fy - 11), (fx - 10, fy - 10)], fill=255)
        d.polygon([(fx - 12, fy - 20), (fx - 6, fy - 23), (fx - 1, fy - 20),
                   (fx - 2, fy - 15), (fx - 8, fy - 14), (fx - 12, fy - 16)], fill=255)
        d.polygon([(fx - 22, fy - 20), (fx - 12, fy - 23), (fx - 12, fy - 28),
                   (fx - 20, fy - 25)], fill=0)
        d.polygon([(fx - 21, fy - 19), (fx - 12, fy - 22), (fx - 12, fy - 16),
                   (fx - 19, fy - 16)], fill=255)
        d.polygon([(fx - 11, fy - 22), (fx - 11, fy - 30), (fx - 5, fy - 23)], fill=255)
        d.polygon([(fx - 4, fy - 23), (fx - 1, fy - 29), (fx + 1, fy - 21)], fill=255)

    mask = mask_draw(body)
    mk = mask.load()
    for y in range(int(fy) - 36, int(fy) + 2):
        for x in range(int(fx) - 24, int(fx) + 44):
            if 0 <= x < W and 0 <= y < H and mk[x, y]:
                img.putpixel((x, y), INK)
    for y in range(int(fy) - 14, int(fy) - 2):
        for x in range(int(fx) - 11, int(fx) + 10):
            if 0 <= x < W and mk[x, y] and h2(x, y, 221) < 0.4:
                img.putpixel((x, y), NEAR[2])
    for y in range(int(root_y) - 40, int(root_y) + 2):
        for x in range(int(root_x), int(root_x) + 46):
            if 0 <= x < W and 0 <= y < H and mk[x, y] and h2(x, y, 222) < 0.26:
                img.putpixel((x, y), NEAR[1])
    for dx, dy in tails:
        ex, ey = root_x + dx, root_y + dy
        px(img, ex, ey, VERM[3])
        px(img, ex - 1, ey, VERM[3])
        px(img, ex - 2, ey, VERM[2])
        px(img, ex, ey + 1, VERM[2])
        px(img, ex - 1, ey + 1, VERM[2])
        px(img, ex, ey - 1, VERM[4])
    rim_light(img, mask, CLOUD[5], 0.85, ("top", "right"), 223)
    rim_light(img, mask, MID[5], 0.4, ("left",), 225)
    px(img, fx - 9, fy - 19, VERM[4])
    px(img, fx - 10, fy - 19, VERM[3])
    px(img, fx - 22, fy - 20, NEAR[4])


def draw_hero(img):
    """提灯行者：斗笠 + 斗篷，肩挑一盏朱砂灯，灯下在崖面照出一小片暖光。"""
    hx, hy = HERO_FEET

    def body(d):
        d.rectangle([hx - 3, hy - 7, hx - 1, hy], fill=255)
        d.rectangle([hx + 1, hy - 7, hx + 3, hy], fill=255)
        d.polygon([(hx - 3, hy - 16), (hx + 3, hy - 16), (hx + 6, hy - 9),
                   (hx + 6, hy - 5), (hx - 6, hy - 5), (hx - 5, hy - 9)], fill=255)
        d.polygon([(hx - 7, hy - 17), (hx + 7, hy - 17), (hx + 4, hy - 20),
                   (hx - 4, hy - 20)], fill=255)
        d.rectangle([hx - 2, hy - 23, hx + 2, hy - 20], fill=255)

    mask = mask_draw(body)
    mk = mask.load()
    for y in range(int(hy) - 24, int(hy) + 1):
        for x in range(int(hx) - 8, int(hx) + 8):
            if 0 <= x < W and 0 <= y < H and mk[x, y]:
                img.putpixel((x, y), INK)
    for dx in (-3, 0, 3):
        for y in range(int(hy) - 13, int(hy) - 5):
            if mk[int(hx) + dx, y]:
                px(img, hx + dx, y, NEAR[2] if y % 3 else NEAR[1])
    rim_light(img, mask, CLOUD[5], 0.9, ("top", "right"), 231)
    rim_light(img, mask, MID[5], 0.5, ("left",), 233)
    stroke(img, [(hx + 4, hy - 11), (hx + 9, hy - 21), (hx + 14, hy - 23)], INK)
    fill(img, [(hx + 12, hy - 24), (hx + 17, hy - 24), (hx + 16, hy - 18),
               (hx + 13, hy - 18)], VERM[2])
    for y in range(int(hy) - 23, int(hy) - 17):
        for x in range(int(hx) + 13, int(hx) + 17):
            if h2(x, y, 235) < 0.5:
                px(img, x, y, VERM[3])
    px(img, hx + 15, hy - 22, ACCENT)
    px(img, hx + 14, hy - 21, GOLD[1])
    px(img, hx + 15, hy - 21, VERM[0])
    outline_mask(img, mask_poly([(hx + 12, hy - 24), (hx + 17, hy - 24),
                                 (hx + 16, hy - 18), (hx + 13, hy - 18)]), INK)
    for dy in range(-2, 7):
        for dx in range(-8, 8):
            x, y = hx + 14 + dx, hy + dy
            if 0 <= x < W and 0 <= y < H and ch(x, y):
                t = 1.0 - math.hypot(dx, dy * 1.5) / 9.0
                if t > 0 and h2(x, y, 237) < t * 0.4:
                    px(img, x, y, VERM[1] if t > 0.45 else GOLD[0])


# ═══════════════ 雾与压暗 ═══════════════
def draw_mist(img):
    """雾：横向抖动带，比云更薄更直；压在云脊与水面之间做层次。"""
    for base_y, height, ratio, tone in ((234, 2, 0.22, MIST[0]),
                                        (258, 3, 0.18, MIST[1]),
                                        (306, 2, 0.24, MIST[0]),
                                        (322, 2, 0.16, MIST[1])):
        for x in range(0, W):
            y0 = base_y + int(2.0 * math.sin(x * 0.021 + base_y))
            for dy in range(height):
                y = y0 + dy
                if 0 <= y < H and h2(x, y, 241 + dy) < ratio * (1.0 - dy / height):
                    img.putpixel((x, y), tone)


def draw_left_vignette(img):
    """左栏只做极轻的两档压深，保证标题与纸色按钮读得出来；不做整块死黑。"""
    for x in range(0, 188):
        k = (188 - x) / 188.0
        for y in range(0, H):
            c = img.getpixel((x, y))
            if c in (INK, NEAR[0], SKY[0], SKY[1]):
                continue
            if k > 0.5 and h2(x, y, 111) < 0.18:
                img.putpixel((x, y), SKY[1])
            elif k > 0.22 and h2(x, y, 112) < 0.09:
                img.putpixel((x, y), SKY[2])


def to_palette(img):
    pal = list(dict.fromkeys(PALETTE))
    cache = {}
    src = img.load()
    for y in range(H):
        for x in range(W):
            c = src[x, y]
            v = cache.get(c)
            if v is None:
                v = min(pal, key=lambda p: (p[0] - c[0]) ** 2 + (p[1] - c[1]) ** 2
                        + (p[2] - c[2]) ** 2)
                cache[c] = v
            if v != c:
                src[x, y] = v
    return img


def build():
    img = Image.new("RGB", (W, H), SKY[0])
    draw_sky(img)
    draw_moon(img)
    draw_rift(img)
    draw_light_shaft(img)
    draw_far_ranges(img)
    draw_kunlun(img)
    draw_youdu(img)
    draw_qingqiu(img)
    draw_pillar(img)
    draw_clouds(img)
    draw_water(img)
    draw_kun(img)
    draw_bifang(img)
    draw_qingniao(img)
    draw_rim_mist(img)
    draw_foreground(img)
    draw_mist(img)
    draw_left_vignette(img)
    out = to_palette(img)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    out.save(OUT)
    os.makedirs(DEBUG, exist_ok=True)
    out.resize((W * 2, H * 2), Image.NEAREST).save(os.path.join(DEBUG, "art_2x.png"))
    out.resize((W * 3, H * 3), Image.NEAREST).save(os.path.join(DEBUG, "art_3x.png"))
    used = out.convert("RGB").getcolors(maxcolors=100000)
    print("wrote", OUT, out.size, "色数", len(used), "/ 调色板", len(set(PALETTE)))
    unused = [c for c in set(PALETTE) if c not in {u[1] for u in used}]
    if unused:
        print("未用到：", ["#%02x%02x%02x" % c for c in unused])


if __name__ == "__main__":
    build()
