"""1.21.6 主菜单主视觉：山海经世界全景。

640×360 水墨像素：1px 墨线、2px 棋盘抖动、限色 48、无抗锯齿、无文字。
构图（左 x<196 留空给标题与按钮列）：
  夜空与淡月 → 天裂自断口撕上天 → 不周山断柱（中右）→ 昆仑玉峰（右）
  青丘古木与幽都城（中左）→ 三层云海 → 鲲背（左下）→ 断崖上的九尾狐与提灯行者（右下）
主色水墨青绿，朱砂只点幽都灯笼、毕方火羽、九尾尖与行者提灯。
异兽与人物是手点阵（ASCII 逐格），保证 1× 下结构读得出来。

运行：python3 tools/menu_shanhai_pil.py
输出：assets/art/menu_shanhai_640.png
"""
import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

W, H = 640, 360
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "art", "menu_shanhai_640.png")
DEBUG = os.path.join(ROOT, "docs", "screenshots", "1.21.6")


def C(s):
    return (int(s[1:3], 16), int(s[3:5], 16), int(s[5:7], 16))


INK_DEEP = C("#070c10")
INK = C("#0d1518")
SKY = [C("#0a1218"), C("#0d1a22"), C("#12232b"), C("#172c33")]
GLOW = [C("#1e3a3e"), C("#284a4b")]
JADE = [C("#132226"), C("#1a3033"), C("#27484a"), C("#3a6a62"), C("#5b917f")]
JADE_HI = C("#8fbe9f")
MIST = [C("#1d3336"), C("#2b4a4c"), C("#3f6b66"), C("#6fa093")]
MIST_HI = C("#a9c9b8")
HOLY = [C("#dfe9cc"), C("#f4f8e5")]
STONE = [C("#131f23"), C("#1c2c31"), C("#26393e"), C("#354d51"), C("#4f6d6b")]
VERM = [C("#5c1c13"), C("#8f321f"), C("#bf4a29"), C("#e08347")]
GOLD = C("#a9843f")
NIGHT = C("#05090b")

PALETTE = [INK_DEEP, INK] + SKY + GLOW + JADE + [JADE_HI] + MIST + [MIST_HI] \
    + HOLY + STONE + VERM + [GOLD, NIGHT]

## 构图锚点（设计像素），menu_war_art.gd 的同名常量与此一致。
MOON_C = (500.0, 96.0)
MOON_R = 46.0
PILLAR_TOP = 96.0
PILLAR_BASE = 300.0
CLOUD_TOP = 232.0
RIFT_TOP = (430.0, 0.0)
RIFT_END = (390.0, 96.0)
FOX_FEET = (566.0, 314.0)
HERO_FEET = (508.0, 314.0)
BIFANG_C = (494.0, 100.0)
QINGNIAO_C = (252.0, 62.0)
KUN_C = (232.0, 306.0)


def ch(x, y):
    return ((x // 2) + (y // 2)) % 2 == 0


def h2(x, y, s=0):
    v = (int(x) * 374761393 + int(y) * 668265263 + int(s) * 2147483647) & 0xFFFFFFFF
    v = (v ^ (v >> 13)) * 1274126177 & 0xFFFFFFFF
    return ((v ^ (v >> 16)) & 0xFFFF) / 65535.0


def fill(img, pts, color):
    ImageDraw.Draw(img).polygon([(int(round(px)), int(round(py))) for px, py in pts],
                                fill=color)


def px(img, x, y, color):
    if 0 <= x < W and 0 <= y < H:
        img.putpixel((int(x), int(y)), color)


def stroke(img, pts, color, width=1):
    ImageDraw.Draw(img).line([(int(round(x)), int(round(y))) for x, y in pts],
                             fill=color, width=width, joint="curve")


def dith(img, x, y, color, ratio=1.0):
    if not ch(x, y):
        return
    if ratio < 1.0 and h2(x, y, 7) > ratio:
        return
    px(img, x, y, color)


def get(img, x, y):
    if 0 <= x < W and 0 <= y < H:
        return img.getpixel((int(x), int(y)))
    return SKY[0]


def outline(img, mask, color=INK_DEEP):
    mk = mask.load()
    for y in range(H):
        for x in range(W):
            if mk[x, y] and (x == 0 or y == 0 or x == W - 1 or y == H - 1
                             or not (mk[x - 1, y] and mk[x + 1, y]
                                     and mk[x, y - 1] and mk[x, y + 1])):
                img.putpixel((x, y), color)


def top_rim(img, mask, color, y0=0, y1=H, ratio=1.0):
    mk = mask.load()
    for y in range(max(1, y0), min(H - 1, y1)):
        for x in range(W):
            if mk[x, y] and not mk[x, y - 1] and h2(x, y, 5) < ratio:
                img.putpixel((x, y), color)


def stamp(img, rows, ox, oy, cmap, flip=False):
    """把逐格点阵贴上去：cmap 把字符映射到颜色，'.' 与空格跳过。"""
    for j, line in enumerate(rows):
        if not line:
            continue
        for i, c in enumerate(line):
            if c in ". " or c not in cmap:
                continue
            x = ox + (len(line) - 1 - i if flip else i)
            y = oy + j
            if 0 <= x < W and 0 <= y < H:
                img.putpixel((x, y), cmap[c])


# ═══════════════ 天空 ═══════════════
def draw_sky(img):
    for y in range(0, 250):
        if y < 66:
            base = SKY[0]
        elif y < 126:
            base = SKY[1]
        elif y < 184:
            base = SKY[2]
        else:
            base = SKY[3]
        for x in range(W):
            img.putpixel((x, y), base)
    for y0, up, low in ((54, SKY[0], SKY[1]), (114, SKY[1], SKY[2]),
                        (172, SKY[2], SKY[3]), (222, SKY[3], GLOW[0])):
        for x in range(W):
            yy = y0 + int(4.0 * math.sin(x * 0.017 + y0 * 0.5)
                          + 2.0 * math.sin(x * 0.055 + 1.3))
            for y in range(yy - 4, yy + 10):
                if not (0 <= y < H):
                    continue
                t = (y - yy) / 14.0 * 2.0 - 0.5
                if ch(x, y):
                    if t > 0.55:
                        img.putpixel((x, y), low)
                    elif t < -0.35:
                        img.putpixel((x, y), up)
    # 月晕：只做很淡的一圈局部提亮
    for y in range(150, 236):
        for x in range(W):
            d = math.hypot(x - MOON_C[0], (y - 150) * 2.0)
            if d < 110 and h2(x, y, 21) < 0.22:
                img.putpixel((x, y), GLOW[1] if y > 200 else GLOW[0])
    rng = random.Random(20260118)
    for _ in range(210):
        x = rng.randrange(0, W)
        y = rng.randrange(2, 216)
        t = 1.0 - y / 216.0
        r = rng.random()
        if r > 0.24 + t * 0.56:
            continue
        color = HOLY[0] if r < 0.04 else (MIST_HI if r < 0.17 else
                                          (MIST[3] if r < 0.5 else MIST[2]))
        if 0 <= x < W and 0 <= y < H:
            img.putpixel((x, y), color)
        if r < 0.028 and y < 150:
            px(img, x + 1, y, MIST_HI)
            px(img, x, y + 1, MIST[3])
    # 远处三只小雀：点出天地的尺度
    for bx, by, sc in ((150, 96, 1), (166, 88, 1), (181, 101, 0)):
        for dx, dy in ((-2, 0), (-1, -1), (0, 0), (1, -1), (2, 0)):
            if sc or dx % 2 == 0:
                px(img, bx + dx, by + dy, MIST[2])
    for _ in range(6):
        y = rng.randrange(24, 148)
        x0 = rng.randrange(-40, W - 40)
        for i in range(rng.randrange(70, 180)):
            x = x0 + i
            if 0 <= x < W and ch(x, y + int(2 * math.sin(i * 0.05))):
                if h2(x, y, 31) < 0.45:
                    px(img, x, y, MIST[0])


def draw_moon(img):
    """淡月：实盘 + 月牙暗面 + 三块月海 + 1px 墨边，月晕只留 3px。"""
    cx, cy = MOON_C
    r = MOON_R
    for y in range(int(cy - r - 6), int(cy + r + 6)):
        for x in range(int(cx - r - 6), int(cx + r + 6)):
            if not (0 <= x < W and 0 <= y < H):
                continue
            d = math.hypot(x - cx, y - cy)
            if d <= r:
                img.putpixel((x, y), HOLY[1])
            elif d <= r + 3:
                dith(img, x, y, GLOW[1], 0.5)
            elif d <= r + 6:
                dith(img, x, y, GLOW[0], 0.28)
    # 月牙暗面：偏心圆裁出一弯，边界是弧
    for y in range(int(cy - r), int(cy + r)):
        for x in range(int(cx - r), int(cx + r)):
            if not (0 <= x < W and 0 <= y < H) or math.hypot(x - cx, y - cy) > r:
                continue
            dd = math.hypot(x - (cx + 16), y - (cy + 18))
            if dd < r * 0.97:
                px(img, x, y, MIST_HI if (ch(x, y) or dd < r * 0.85) else HOLY[0])
            elif dd < r * 1.05:
                px(img, x, y, MIST_HI if ch(x, y) else HOLY[0])
    # 月前薄云：两道横着掠过月面，月亮才有前后层
    for cy2, hh, x0, x1 in ((118, 3, 448, 552), (132, 2, 462, 540)):
        for x in range(x0, x1):
            k = (x - x0) / max(1, x1 - x0)
            thick = int(hh * math.sin(k * math.pi) + 0.6)
            for dy in range(thick):
                y = cy2 + dy
                if ch(x, y + dy) and h2(x, y, 33) < 0.75:
                    px(img, x, y, MIST_HI if dy == 0 else MIST[3])
    # 月海
    for bx, by, rr in ((484, 76, 11), (516, 108, 7), (490, 112, 5)):
        for y in range(int(by - rr), int(by + rr)):
            for x in range(int(bx - rr), int(bx + rr)):
                if (x - bx) ** 2 + (y - by) ** 2 < rr * rr and ch(x, y):
                    c = get(img, x, y)
                    if c in (HOLY[0], HOLY[1]):
                        img.putpixel((x, y), MIST_HI)
                    elif c == MIST_HI:
                        img.putpixel((x, y), MIST[3])
    # 1px 墨边
    for a in range(0, 360, 2):
        rr = math.radians(a)
        px(img, cx + math.cos(rr) * (r - 0.6), cy + math.sin(rr) * (r - 0.6), GLOW[1])


def draw_rift(img):
    """天裂：2px 白热缝心 + 1px 墨边 + 棋盘神光，自月左上斜撕到断柱断口。"""
    jag = [(430, 0), (422, 14), (432, 27), (416, 41), (424, 55), (404, 70),
           (394, 82), (388, 94), (388, 102)]
    core = Image.new("L", (W, H), 0)
    ImageDraw.Draw(core).line(jag, fill=255, width=3, joint="curve")
    glow = core.filter(ImageFilter.MaxFilter(11))
    outer = core.filter(ImageFilter.MaxFilter(25))
    cr, gl, ot = core.load(), glow.load(), outer.load()
    for y in range(0, 116):
        for x in range(352, 456):
            if cr[x, y]:
                continue
            if ot[x, y]:
                if gl[x, y]:
                    dith(img, x, y, GLOW[1], 0.9)
                else:
                    dith(img, x, y, GLOW[0], 0.5)
    for i in range(len(jag) - 1):
        x0, y0 = jag[i]
        x1, y1 = jag[i + 1]
        steps = max(abs(x1 - x0), abs(y1 - y0))
        for s in range(steps + 1):
            x = int(x0 + (x1 - x0) * s / steps)
            y = int(y0 + (y1 - y0) * s / steps)
            if not (0 <= y < H):
                continue
            img.putpixel((x, y), HOLY[1])
            img.putpixel((x + 1, y), HOLY[1] if s % 3 else HOLY[0])
            px(img, x - 1, y, INK_DEEP)
            px(img, x + 2, y, INK_DEEP)
    for bx, by, ex, ey in ((426, 20, 448, 8), (408, 66, 388, 56), (418, 44, 398, 34)):
        for i in range(14):
            k = i / 13.0
            x = int(bx + (ex - bx) * k)
            y = int(by + (ey - by) * k)
            if 0 <= x < W and 0 <= y < H:
                img.putpixel((x, y), HOLY[1] if k < 0.4 else GLOW[1])
                if k < 0.3:
                    px(img, x, y + 1, INK_DEEP)
    for sx, sy, ln in ((424, 55, 9), (404, 70, 6)):
        for k in range(-ln, ln + 1):
            if abs(k) / ln > 0.78:
                continue
            px(img, sx + k, sy, HOLY[1] if abs(k) < ln * 0.3 else HOLY[0])
    rng = random.Random(7712)
    for _ in range(34):
        x = rng.randrange(378, 450)
        y = rng.randrange(4, 108)
        if ch(x, y):
            px(img, x, y, MIST_HI if rng.random() < 0.4 else MIST[3])


# ═══════════════ 三地剪影 ═══════════════
def draw_youdu(img):
    """幽都城：夯土城墙 + 重檐门楼 + 角楼；檐口压青边，朱砂灯笼点亮。"""
    base = 268
    fill(img, [(198, base), (198, 246), (276, 246), (276, base)], JADE[0])
    for x in range(198, 276, 7):
        fill(img, [(x, 241), (x + 4, 241), (x + 4, 246), (x, 246)], JADE[0])
    stroke(img, [(198, 246), (276, 246)], JADE[2])
    fill(img, [(226, 246), (226, 230), (252, 230), (252, 246)], JADE[0])
    fill(img, [(213, 231), (263, 231), (254, 224), (222, 224)], JADE[0])
    fill(img, [(210, 227), (219, 221), (215, 232)], JADE[0])
    fill(img, [(266, 227), (257, 221), (261, 232)], JADE[0])
    stroke(img, [(213, 230), (263, 230)], JADE[3])
    stroke(img, [(222, 224), (254, 224)], JADE[2])
    fill(img, [(230, 224), (230, 212), (248, 212), (248, 224)], JADE[0])
    fill(img, [(223, 213), (255, 213), (248, 205), (230, 205)], JADE[0])
    fill(img, [(220, 209), (228, 203), (224, 214)], JADE[0])
    fill(img, [(258, 209), (250, 203), (254, 214)], JADE[0])
    stroke(img, [(223, 212), (255, 212)], JADE[3])
    stroke(img, [(230, 205), (248, 205)], JADE[2])
    px(img, 239, 202, JADE_HI)
    for bx in (200, 262):
        fill(img, [(bx, 246), (bx, 234), (bx + 12, 234), (bx + 12, 246)], JADE[0])
        fill(img, [(bx - 3, 234), (bx + 15, 234), (bx + 11, 228), (bx + 1, 228)], JADE[0])
        stroke(img, [(bx - 3, 234), (bx + 15, 234)], JADE[3])
        stroke(img, [(bx + 1, 228), (bx + 11, 228)], JADE[2])
    fill(img, [(234, 246), (234, 237), (244, 237), (244, 246)], INK_DEEP)
    for lx, ly in ((228, 227), (250, 227), (239, 215), (204, 238), (266, 238)):
        px(img, lx, ly, VERM[2])
        px(img, lx + 1, ly, VERM[3])
        px(img, lx, ly + 1, VERM[1])
        px(img, lx + 1, ly + 1, VERM[1])
    for x in range(194, 280):
        for y in range(258, 270):
            if ch(x, y) and h2(x, y, 51) < 0.42:
                img.putpixel((x, y), MIST[1])


def tree(img, tx, ty, th, lean):
    """青丘古木：扭干 + 四团云头冠，冠顶压月光。"""
    stroke(img, [(tx, ty), (tx + lean, ty - th // 2), (tx - 1, ty - th + 6)], JADE[0], 3)
    stroke(img, [(tx + 1, ty), (tx + lean + 1, ty - th // 2)], JADE[1])
    cy = ty - th + 6
    for dx, dy, rx, ry in ((0, 0, 11, 6), (-9, 3, 8, 5), (9, 2, 9, 5), (0, -6, 8, 4)):
        ccx, ccy = tx + dx, cy + dy
        for y in range(ccy - ry, ccy + ry + 1):
            for x in range(ccx - rx, ccx + rx + 1):
                if ((x - ccx) / rx) ** 2 + ((y - ccy) / ry) ** 2 <= 1.0:
                    if 0 <= x < W and 0 <= y < H:
                        img.putpixel((x, y), JADE[0])
        for x in range(ccx - rx, ccx + rx + 1):
            k = (x - ccx) / rx
            if abs(k) > 1.0:
                continue
            yy = ccy - int(ry * math.sqrt(max(0.0, 1 - k * k)))
            px(img, x, yy, JADE[2] if h2(x, yy, 14) < 0.8 else JADE[3])
    stroke(img, [(tx - 1, cy + 8), (tx - 8, cy + 2)], JADE[0])
    stroke(img, [(tx, cy + 7), (tx + 7, cy + 1)], JADE[0])


def draw_qingqiu(img):
    crest_y = []
    for x in range(256, 364):
        crest_y.append(250 + int(4 * math.sin(x * 0.07 + 1.1) + 3 * math.sin(x * 0.02)))
    for i, x in enumerate(range(256, 364)):
        for y in range(crest_y[i], 272):
            img.putpixel((x, y), JADE[0])
        if ch(x, crest_y[i]):
            img.putpixel((x, crest_y[i]), JADE[2])
    for tx, ty, th, lean in ((268, 250, 42, -2), (300, 252, 52, 1), (336, 251, 34, 2)):
        tree(img, tx, ty, th, lean)


def draw_kunlun(img):
    """昆仑：三座宽峰叠成玉山，峰顶积雪色，山腰两级横台，崖面挂细瀑。"""
    # 远脊：低缓的一道山影
    far = [(430, 272), (446, 246), (464, 232), (486, 226), (506, 232), (526, 222),
           (548, 228), (570, 218), (592, 226), (614, 218), (632, 228), (640, 224),
           (640, 272)]
    fill(img, far, JADE[0])
    # 主峰（右）与次峰（中），都是宽底三角，坡面带台阶
    main = [(526, 278), (540, 236), (552, 226), (566, 190), (580, 172), (592, 184),
            (606, 220), (618, 236), (630, 240), (640, 268), (640, 278)]
    fill(img, main, JADE[0])
    second = [(468, 278), (482, 248), (494, 220), (504, 204), (514, 216), (528, 248),
              (538, 278)]
    fill(img, second, JADE[0])
    # 左坡受光：从峰顶沿左坡压 1px 冷光
    for pts in (main, second):
        for i in range(1, len(pts) - 3):
            stroke(img, [pts[i], pts[i + 1]], MIST[2])
    # 山腰横台：两段短石台，别做成城垛
    for x0, x1, y in ((552, 616, 232), (556, 610, 248), (486, 526, 240)):
        stroke(img, [(x0, y), (x1, y)], JADE[2])
        stroke(img, [(x0, y + 1), (x1, y + 1)], INK_DEEP)
    # 山体右侧压暗：一刀切的暗面，别用棋盘，否则整座山像砂纸
    for x0, x1, y0, y1 in ((596, 640, 178, 268), (512, 540, 206, 268)):
        for y in range(y0, y1):
            for x in range(x0, x1):
                if get(img, x, y) == JADE[0]:
                    px(img, x, y, INK_DEEP)
    # 积雪
    for x in range(572, 590):
        px(img, x, 176 + abs(x - 581) // 2, MIST_HI)
    for x in range(498, 512):
        px(img, x, 208 + abs(x - 505) // 2, JADE_HI)
    # 细瀑：主峰左肩垂到云海
    for y in range(232, 278):
        x = 552 + int(math.sin(y * 0.5) * 1.2)
        px(img, x, y, MIST[3] if y % 6 else MIST_HI)
        if ch(x + 1, y) and h2(x, y, 61) < 0.6:
            px(img, x + 1, y, MIST[2])
    # 山脚化雾
    for x in range(434, 640):
        for y in range(258, 278):
            if ch(x, y) and h2(x, y, 62) < 0.42:
                px(img, x, y, MIST[1])


# ═══════════════ 不周山断柱 ═══════════════
PILLAR_LEFT = [(376, 96), (368, 116), (360, 136), (366, 156), (352, 178),
               (342, 200), (350, 222), (336, 244), (346, 266), (338, 300)]
PILLAR_RIGHT = [(426, 100), (434, 120), (428, 142), (440, 162), (432, 184),
                (444, 206), (436, 228), (450, 250), (440, 272), (470, 300)]
PILLAR_BREAK = [(376, 96), (384, 104), (392, 95), (400, 106), (408, 97),
                (416, 108), (426, 100)]


def _interp(pts, y):
    """按 y 在折线上取 x；y 超出首尾时贴住端点（不能落到最后一笔上，否则柱顶会横出一块）。"""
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
    """不周山断柱：蒙版定形（斜劈断口 + 崩角 + 缺块），再分面、压裂、点苔。"""
    top, base = int(PILLAR_TOP), int(PILLAR_BASE)
    mask = Image.new("L", (W, H), 0)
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
    # 缺块：右上啃掉一大口，左中啃一小口，露背后夜色
    md.polygon([(414, 132), (444, 126), (452, 168), (430, 176), (410, 158)], fill=0)
    md.polygon([(330, 214), (352, 210), (356, 236), (336, 240)], fill=0)
    md.polygon([(430, 258), (458, 252), (462, 278), (440, 282)], fill=0)
    md.polygon([(444, 168), (466, 158), (470, 186), (450, 192)], fill=0)
    mk = mask.load()

    for y in range(top, base + 1):
        l, r = left[y], right[y]
        span = max(1, r - l)
        for x in range(l, r):
            if not mk[x, y]:
                continue
            k = (x - l) / span
            if k < 0.07:
                color = STONE[0]
            elif k < 0.30:
                color = STONE[1]
            elif k < 0.34:
                color = STONE[2]
            elif k < 0.52:
                color = STONE[2]
            elif k < 0.56:
                color = STONE[3]
            elif k < 0.74:
                color = STONE[3]
            elif k < 0.80:
                color = STONE[2]
            else:
                color = STONE[1] if k < 0.94 else STONE[0]
            img.putpixel((x, y), color)
    # 层理与断台
    for cy in (142, 164, 196, 228, 258, 284):
        for x in range(left.get(cy, 360) - 2, right.get(cy, 436) + 2):
            for dy in range(3):
                y = cy + dy
                if 0 <= y < H and mk[x, y]:
                    if ch(x, y) or dy == 0:
                        img.putpixel((x, y), STONE[0] if dy == 0 else STONE[3])
    for cy in (178, 246):
        for x in range(left.get(cy, 360) - 4, right.get(cy, 436) + 4):
            for dy in range(4):
                y = cy + dy
                if 0 <= y < H and mk[x, y]:
                    img.putpixel((x, y), STONE[0] if dy < 2 else STONE[3])
    # 竖槽
    for k in (0.18, 0.36, 0.54, 0.74, 0.86):
        for y in range(top + 44, base):
            l, r = left[y], right[y]
            x = int(l + (r - l) * k)
            if 0 <= x < W and mk[x, y] and y % 17 < 12:
                px(img, x, y, STONE[0])
                if k < 0.5:
                    px(img, x + 1, y, STONE[3])
    # 主裂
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
            img.putpixel((x, y), INK_DEEP)
            if mk[min(W - 1, x + 1), y]:
                px(img, x + 1, y, STONE[3])
            if s % 5 == 0:
                px(img, x - 1, y, STONE[0])
            if s % 21 == 0:
                px(img, x, y + 1, VERM[0])
            elif s % 13 == 0:
                px(img, x, y - 1, JADE[2])
    for sx, sy, ex, ey in ((400, 188, 372, 198), (396, 248, 420, 260),
                           (398, 220, 368, 230), (398, 280, 372, 292)):
        for i in range(14):
            k = i / 13.0
            x = int(sx + (ex - sx) * k)
            y = int(sy + (ey - sy) * k)
            if 0 <= x < W and 0 <= y < H and mk[x, y]:
                px(img, x, y, INK_DEEP)
    rng = random.Random(515)
    for _ in range(140):
        x = rng.randrange(340, 452)
        y = rng.randrange(132, 298)
        if 0 <= x < W and mk[x, y] and ch(x, y) and rng.random() < 0.7:
            img.putpixel((x, y), JADE[1] if rng.random() < 0.6 else JADE[2])
    outline(img, mask)
    top_rim(img, mask, STONE[4], top, 180, 0.9)
    # 左沿受月光：1px 冷边，柱体从云海里立起来
    for y in range(top + 10, base - 20):
        l = left.get(y)
        if l is not None and mk[l + 1, y]:
            px(img, l + 1, y, MIST[2] if h2(y, 1, 19) < 0.7 else JADE[3])
    # 断口被天裂照亮
    for x in range(376, 427):
        by = int(_break_y(x))
        if 0 <= by < H and mk[x, min(H - 1, by)]:
            px(img, x, by, JADE_HI)
            if x % 4 == 0 and ch(x, by):
                px(img, x, by + 1, JADE[2])

    # 悬浮断块
    cap_pts = [(370, 88), (392, 78), (408, 86), (400, 96), (378, 98)]
    cap_mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(cap_mask).polygon(cap_pts, fill=255)
    cm = cap_mask.load()
    for y in range(76, 100):
        for x in range(366, 412):
            if cm[x, y]:
                img.putpixel((x, y), STONE[1] if y > 86 else STONE[2])
    outline(img, cap_mask)
    top_rim(img, cap_mask, JADE[2], 0, H, 0.9)
    # 碎石与灰
    for _ in range(26):
        x = rng.randrange(360, 428)
        y = rng.randrange(100, 140)
        if ch(x, y):
            px(img, x, y, STONE[2] if rng.random() < 0.7 else STONE[3])


# ═══════════════ 云海 ═══════════════
def hump(img, cx, cy, rx, ry, body, crest=None, ratio=1.0):
    for y in range(int(cy - ry), int(cy + ry) + 1):
        for x in range(int(cx - rx), int(cx + rx) + 1):
            if not (0 <= x < W and 0 <= y < H):
                continue
            if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1.0:
                img.putpixel((x, y), body)
    if crest is None:
        return
    for x in range(int(cx - rx), int(cx + rx) + 1):
        k = (x - cx) / rx
        if abs(k) >= 1.0:
            continue
        yy = int(cy - ry * math.sqrt(max(0.0, 1 - k * k)))
        if h2(x, yy, 11) < ratio:
            px(img, x, yy, crest)
            if h2(x, yy, 12) < ratio * 0.4:
                px(img, x, yy - 1, crest)
        if h2(x, yy, 13) < ratio * 0.45 and k * k > 0.25:
            px(img, x, yy + 1, crest)


def sea(img, base, amps, body, crest, shade, phase, lobes, lobe_tone, ratio=0.8):
    """一层云海：一条起伏连续的云脊 + 几朵压在脊上的云球，读成海而不是一排泡泡。"""
    prof = []
    for x in range(W):
        hh = 0.0
        for k, (amp, freq) in enumerate(amps):
            hh += amp * math.sin(x * freq + phase * (k + 1))
        prof.append(int(base - hh))
    for x in range(W):
        top = prof[x]
        for y in range(top, min(H, base + 46)):
            img.putpixel((x, y), body)
    # 云脊：一线亮边 + 一线抖动，下面压 3px 影
    for x in range(W):
        top = prof[x]
        if h2(x, top, 11) < ratio:
            px(img, x, top, crest)
            if h2(x, top, 12) < ratio * 0.45:
                px(img, x, top - 1, crest)
        if h2(x, top + 1, 13) < ratio * 0.6:
            px(img, x, top + 1, lobe_tone)
        for k in range(2, 5):
            if h2(x, top + k, 15) < 0.42 - k * 0.08:
                px(img, x, top + k, shade)
    # 云球：只压在脊线上，顶面再亮一层
    rng = random.Random(int(base) * 7 + 3)
    for index in range(lobes):
        cx = rng.randrange(0, W)
        w = rng.randrange(26, 54)
        h = rng.randrange(9, 15)
        cy = prof[min(W - 1, cx)] + rng.randrange(0, 4)
        for y in range(cy - h, cy + h + 1):
            for x in range(cx - w, cx + w + 1):
                if not (0 <= x < W and 0 <= y < H):
                    continue
                if ((x - cx) / w) ** 2 + ((y - cy) / h) ** 2 <= 1.0 and y <= cy + 2:
                    img.putpixel((x, y), body)
        for x in range(cx - w, cx + w + 1):
            k = (x - cx) / w
            if abs(k) >= 1.0:
                continue
            yy = cy - int(h * math.sqrt(max(0.0, 1 - k * k)))
            if h2(x, yy, 17) < ratio:
                px(img, x, yy, crest)
                px(img, x, yy + 1, lobe_tone)


def draw_clouds(img):
    """云海：远中近三层连续云脊，月亮一侧提亮；断柱脚下与右侧另起两根云柱。"""
    sea(img, 238, ((6, 0.014), (3, 0.041)), MIST[1], MIST[3], MIST[0], 1.7, 10,
        MIST[2], 0.3)
    sea(img, 260, ((9, 0.011), (4, 0.037)), MIST[0], MIST[3], INK_DEEP, 4.2, 11,
        MIST[1], 0.3)
    sea(img, 288, ((11, 0.009), (5, 0.033)), INK, MIST[2], NIGHT, 2.5, 10,
        MIST[0], 0.24)
    # 月光照亮的一段：右上再压一层近白的云脊
    for cx, w, h in ((452, 44, 7), (510, 52, 8), (572, 40, 6), (628, 46, 7)):
        cy = 244 + int(3 * math.sin(cx * 0.05))
        for y in range(cy - h, cy + 3):
            for x in range(cx - w, cx + w + 1):
                if 0 <= x < W and 0 <= y < H:
                    if ((x - cx) / w) ** 2 + ((y - cy) / h) ** 2 <= 1.0:
                        img.putpixel((x, y), MIST[1])
        for x in range(cx - w, cx + w + 1):
            k = (x - cx) / w
            if abs(k) >= 1.0:
                continue
            yy = cy - int(h * math.sqrt(max(0.0, 1 - k * k)))
            px(img, x, yy, MIST_HI)
    # 云柱：断柱脚下与右侧各一根，往上顶
    for base, cx, hh in ((238, 348, 30), (250, 600, 24)):
        for i in range(hh):
            y = base - i
            half = int(9 * math.sqrt(max(0.0, 1 - (i / hh) ** 2)) + 4)
            for x in range(cx - half, cx + half):
                if 0 <= x < W and 0 <= y < H:
                    px(img, x, y, MIST[1])
            if h2(cx, y, 21) < 0.6:
                px(img, cx - half, y, MIST[2])
                px(img, cx + half - 1, y, MIST[2])
    # 云隙
    rng = random.Random(9021)
    for _ in range(26):
        x = rng.randrange(0, W)
        y = rng.randrange(252, 320)
        for i in range(rng.randrange(8, 24)):
            if ch(x + i, y) and h2(x + i, y, 81) < 0.4:
                px(img, x + i, y, INK_DEEP)
    for x in range(W):
        for y in range(310, 332):
            if ch(x, y) and h2(x, y, 82) < (y - 310) / 22.0:
                px(img, x, y, MIST[0])


# ═══════════════ 异兽与人物（手点阵） ═══════════════
def draw_bifang(img):
    """毕方：单足火鸟掠过月面。小躯干、直颈长喙、双翼拉长成 V、三根朱砂尾羽。"""
    cx, cy = BIFANG_C
    fill(img, [(cx - 7, cy + 1), (cx - 5, cy - 3), (cx + 2, cy - 4), (cx + 7, cy - 1),
               (cx + 6, cy + 3), (cx - 3, cy + 4)], INK_DEEP)
    # 上翼：向右上拉长，后缘两道羽缺
    fill(img, [(cx - 3, cy - 2), (cx + 4, cy - 17), (cx + 8, cy - 16),
               (cx + 5, cy - 13), (cx + 10, cy - 12), (cx + 2, cy - 2)], INK_DEEP)
    # 下翼：向右下拉长
    fill(img, [(cx - 1, cy + 2), (cx + 6, cy + 17), (cx + 10, cy + 16),
               (cx + 7, cy + 12), (cx + 12, cy + 11), (cx + 3, cy + 3)], INK_DEEP)
    # 飞羽尖点朱砂
    for x, y in ((cx + 4, cy - 17), (cx + 10, cy - 12), (cx + 6, cy + 17),
                 (cx + 12, cy + 11)):
        px(img, x, y, VERM[2])
        px(img, x + 1, y, VERM[1])
    # 颈、头、喙：朝左
    stroke(img, [(cx - 4, cy - 1), (cx - 9, cy - 6), (cx - 13, cy - 8)], INK_DEEP, 2)
    fill(img, [(cx - 17, cy - 10), (cx - 12, cy - 11), (cx - 12, cy - 7),
               (cx - 16, cy - 6)], INK_DEEP)
    stroke(img, [(cx - 23, cy - 9), (cx - 17, cy - 10)], INK_DEEP)
    px(img, cx - 14, cy - 9, VERM[3])
    # 冠羽
    stroke(img, [(cx - 14, cy - 11), (cx - 11, cy - 15)], VERM[2])
    stroke(img, [(cx - 13, cy - 11), (cx - 9, cy - 13)], VERM[1])
    # 单足：向后下垂
    stroke(img, [(cx + 2, cy + 4), (cx + 6, cy + 10)], INK_DEEP)
    stroke(img, [(cx + 4, cy + 10), (cx + 9, cy + 11)], INK_DEEP)
    # 三根尾羽（朱砂）
    for ex, ey in ((cx + 13, cy - 2), (cx + 14, cy + 2), (cx + 12, cy + 6)):
        stroke(img, [(cx + 5, cy + 1), (ex, ey)], VERM[2] if ey < cy + 2 else VERM[1])
    # 火星尾迹：向右拖
    for i in range(7):
        x = cx + 15 + i * 6
        y = cy + int(4 * math.sin(i * 1.2))
        if i % 2 == 0:
            px(img, x, y, VERM[2] if i < 3 else VERM[1])
        if i % 3 == 0:
            px(img, x + 1, y + 2, VERM[3] if i < 2 else VERM[1])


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

QINGNIAO_MAP = {"k": JADE[3]}


def draw_qingniao(img):
    cx, cy = QINGNIAO_C
    stamp(img, QINGNIAO, int(cx) - 10, int(cy) - 3, QINGNIAO_MAP)
    # 衔光与翎光（点阵外的几粒）
    px(img, cx + 14, cy - 1, HOLY[1])
    px(img, cx + 15, cy, HOLY[0])
    for x, y in ((cx - 22, cy + 1), (cx - 27, cy - 1), (cx - 32, cy + 2)):
        px(img, x, y, MIST[3])


def draw_kun(img):
    """鲲：云海里拱起的鱼背、后掠背鳍、双叶尾鳍与胸鳍，湿光勾背线。"""
    cx, cy = KUN_C
    back = [(cx - 62, cy + 22), (cx - 54, cy + 10), (cx - 40, cy + 1), (cx - 22, cy - 4),
            (cx - 2, cy - 3), (cx + 20, cy + 1), (cx + 40, cy + 8), (cx + 54, cy + 18),
            (cx + 58, cy + 26), (cx - 62, cy + 26)]
    fill(img, back, NIGHT)
    stroke(img, [(cx - 58, cy + 18), (cx - 50, cy + 8), (cx - 36, cy), (cx - 18, cy - 5),
                 (cx - 2, cy - 4), (cx + 18, cy), (cx + 38, cy + 7),
                 (cx + 52, cy + 17)], MIST[3])
    stroke(img, [(cx - 56, cy + 19), (cx - 48, cy + 10), (cx - 34, cy + 2),
                 (cx - 16, cy - 3), (cx, cy - 2), (cx + 20, cy + 2),
                 (cx + 40, cy + 9)], JADE[3])
    fill(img, [(cx - 14, cy - 4), (cx - 6, cy - 20), (cx + 8, cy - 2)], NIGHT)
    stroke(img, [(cx - 12, cy - 5), (cx - 6, cy - 19), (cx + 6, cy - 2)], JADE[3])
    fill(img, [(cx + 52, cy + 12), (cx + 70, cy - 6), (cx + 78, cy - 8),
               (cx + 70, cy + 10), (cx + 80, cy + 6), (cx + 66, cy + 26),
               (cx + 56, cy + 26)], NIGHT)
    stroke(img, [(cx + 54, cy + 20), (cx + 70, cy + 2), (cx + 76, cy - 6)], JADE[3])
    fill(img, [(cx - 10, cy + 12), (cx + 8, cy + 26), (cx - 16, cy + 26)], NIGHT)
    stroke(img, [(cx - 8, cy + 13), (cx + 6, cy + 25)], JADE[2])
    px(img, cx - 48, cy + 8, JADE[4])
    px(img, cx - 47, cy + 8, MIST_HI)
    px(img, cx - 44, cy + 7, JADE[3])
    for i in range(36):
        if i % 3 == 0:
            px(img, cx - 50 + i * 2, cy + 6 - int(i * 0.28), JADE[2])


## 九尾狐与提灯行者：先画进蒙版，再压 1px 冷色边光，剪影在暗底上也立得住。
def _mask_draw(fn):
    mask = Image.new("L", (W, H), 0)
    fn(ImageDraw.Draw(mask))
    return mask


def rim_light(img, mask, color, ratio=0.75):
    """沿蒙版上沿/左沿压 1px 冷光，像云海反光勾的边。"""
    mk = mask.load()
    box = mask.getbbox()
    if box is None:
        return
    for y in range(box[1], box[3]):
        for x in range(box[0], box[2]):
            if not mk[x, y]:
                continue
            if (not mk[x, y - 1] or not mk[x - 1, y]) and h2(x, y, 17) < ratio:
                img.putpixel((x, y), color)


## 九条尾按 -58°~+6° 均分，长 40~48：尾尖之间留 4px 缝，1× 下数得清。
FOX_TAILS = [(round(math.cos(math.radians(-58 + i * 8)) * (48 - abs(i - 3) * 3)),
              round(math.sin(math.radians(-58 + i * 8)) * (48 - abs(i - 3) * 3)))
             for i in range(9)]


def draw_fox(img):
    """九尾狐：立在前景岩台上，吻朝左（面向断柱），九尾向右上扇开。"""
    fx, fy = FOX_FEET
    root_x, root_y = fx + 11, fy - 12

    def body(d):
        # 九条尾：从尾根向右上扇开，尾间留缝
        for dx, dy in FOX_TAILS:
            ex, ey = root_x + dx, root_y + dy
            mx = root_x + dx * 0.55 + 2
            my = root_y + dy * 0.55 - 5
            d.line([(root_x, root_y), (mx, my), (ex, ey)], fill=255, width=4)
        # 躯干
        d.polygon([(fx - 13, fy - 1), (fx - 13, fy - 11), (fx - 8, fy - 15),
                   (fx + 1, fy - 16), (fx + 10, fy - 13), (fx + 13, fy - 7),
                   (fx + 13, fy - 1)], fill=255)
        # 四足
        for lx in (fx - 12, fx - 7, fx + 5, fx + 10):
            d.rectangle([lx, fy - 5, lx + 2, fy], fill=255)
        # 颈
        d.polygon([(fx - 12, fy - 14), (fx - 8, fy - 20), (fx - 2, fy - 21),
                   (fx + 1, fy - 16), (fx - 1, fy - 11), (fx - 10, fy - 10)], fill=255)
        # 头：楔形，吻尖朝左
        d.polygon([(fx - 12, fy - 20), (fx - 6, fy - 23), (fx - 1, fy - 20),
                   (fx - 2, fy - 15), (fx - 8, fy - 14), (fx - 12, fy - 16)], fill=255)
        d.polygon([(fx - 22, fy - 20), (fx - 12, fy - 23), (fx - 12, fy - 28),
                   (fx - 20, fy - 25)], fill=0)
        d.polygon([(fx - 21, fy - 19), (fx - 12, fy - 22), (fx - 12, fy - 16),
                   (fx - 19, fy - 16)], fill=255)
        # 双耳：尖而分开
        d.polygon([(fx - 11, fy - 22), (fx - 11, fy - 30), (fx - 5, fy - 23)], fill=255)
        d.polygon([(fx - 4, fy - 23), (fx - 1, fy - 29), (fx + 1, fy - 21)], fill=255)

    mask = _mask_draw(body)
    mk = mask.load()
    for y in range(int(fy) - 36, int(fy) + 2):
        for x in range(int(fx) - 24, int(fx) + 44):
            if 0 <= x < W and 0 <= y < H and mk[x, y]:
                img.putpixel((x, y), NIGHT)
    # 尾尖朱砂
    for dx, dy in FOX_TAILS:
        ex, ey = root_x + dx, root_y + dy
        px(img, ex, ey, VERM[2])
        px(img, ex - 1, ey, VERM[2])
        px(img, ex - 2, ey, VERM[2])
        px(img, ex, ey + 1, VERM[1])
        px(img, ex - 1, ey + 1, VERM[1])
        px(img, ex - 2, ey + 1, VERM[1])
        px(img, ex, ey - 1, VERM[1])
    rim_light(img, mask, JADE[2], 0.65)
    # 眼
    px(img, fx - 9, fy - 19, VERM[3])


def draw_hero(img):
    """提灯行者：斗笠 + 斗篷，肩挑一盏朱砂灯，站在崖沿。"""
    hx, hy = HERO_FEET

    def body(d):
        d.rectangle([hx - 3, hy - 7, hx - 1, hy], fill=255)
        d.rectangle([hx + 1, hy - 7, hx + 3, hy], fill=255)
        d.polygon([(hx - 3, hy - 16), (hx + 3, hy - 16), (hx + 6, hy - 9),
                   (hx + 6, hy - 5), (hx - 6, hy - 5), (hx - 5, hy - 9)], fill=255)
        d.polygon([(hx - 7, hy - 17), (hx + 7, hy - 17), (hx + 4, hy - 20),
                   (hx - 4, hy - 20)], fill=255)
        d.rectangle([hx - 2, hy - 23, hx + 2, hy - 20], fill=255)

    mask = _mask_draw(body)
    mk = mask.load()
    for y in range(int(hy) - 24, int(hy) + 1):
        for x in range(int(hx) - 8, int(hx) + 8):
            if 0 <= x < W and 0 <= y < H and mk[x, y]:
                img.putpixel((x, y), NIGHT)
    rim_light(img, mask, JADE[2], 0.8)
    # 挑杆与朱砂灯
    stroke(img, [(hx + 4, hy - 11), (hx + 9, hy - 21), (hx + 14, hy - 23)], NIGHT)
    fill(img, [(hx + 12, hy - 24), (hx + 17, hy - 24), (hx + 16, hy - 18),
               (hx + 13, hy - 18)], VERM[1])
    px(img, hx + 14, hy - 22, VERM[3])
    px(img, hx + 15, hy - 22, VERM[2])
    px(img, hx + 14, hy - 21, VERM[2])
    for dx, dy in ((13, -16), (16, -14), (11, -15)):
        if ch(hx + dx, hy + dy):
            px(img, hx + dx, hy + dy, VERM[0])


# ═══════════════ 前景 ═══════════════
def draw_foreground(img):
    cliff = [(0, 348), (64, 344), (132, 340), (200, 338), (268, 336), (324, 332),
             (376, 328), (420, 322), (456, 318), (486, 315), (528, 313), (578, 312),
             (622, 311), (640, 310), (640, 360), (0, 360)]
    fill(img, cliff, NIGHT)
    for i in range(len(cliff) - 2):
        x0, y0 = cliff[i]
        x1, y1 = cliff[i + 1]
        steps = max(abs(int(x1) - int(x0)), 1)
        for s in range(steps):
            x = int(x0 + (x1 - x0) * s / steps)
            y = int(y0 + (y1 - y0) * s / steps)
            px(img, x, y, JADE[2] if h2(x, y, 91) < 0.5 else JADE[1])
    rng = random.Random(3388)
    for _ in range(90):
        x = rng.randrange(404, 638)
        y = rng.randrange(318, 358)
        hh = rng.randrange(4, 16)
        for k in range(hh):
            if ch(x, y + k) and h2(x, y + k, 92) < 0.75:
                px(img, x, y + k, STONE[0])
        if rng.random() < 0.4:
            px(img, x, y, STONE[2])
    for _ in range(12):
        x = rng.randrange(438, 636)
        y = rng.randrange(308, 316)
        w = rng.randrange(3, 9)
        fill(img, [(x, y), (x + w, y - 2), (x + w - 1, y + 3), (x + 2, y + 3)], NIGHT)
        px(img, x + 2, y - 2, JADE[1])
    for gx in (462, 532, 598, 626):
        stroke(img, [(gx, 312), (gx - 2, 303)], JADE[1])
        stroke(img, [(gx + 1, 312), (gx + 3, 301)], JADE[1])
        stroke(img, [(gx, 312), (gx + 1, 299)], JADE[2])
    draw_fox(img)
    draw_hero(img)


def draw_mist(img):
    """薄雾只留几笔，压在云脊上方；多了会把云海糊成一片。"""
    rng = random.Random(4477)
    for _ in range(10):
        y = rng.randrange(228, 268)
        x0 = rng.randrange(-20, W)
        for i in range(rng.randrange(20, 54)):
            x = x0 + i
            if 0 <= x < W and ch(x, y) and h2(x, y, 101) < 0.28:
                px(img, x, y, MIST[2])


def draw_left_vignette(img):
    """左栏只做极轻的两档压深（纸色按钮自带描边，不需要重暗角）。"""
    for x in range(0, 176):
        k = (176 - x) / 176.0
        for y in range(0, H):
            c = img.getpixel((x, y))
            if c in (NIGHT, INK_DEEP, SKY[0], SKY[1]):
                continue
            if k > 0.55 and h2(x, y, 111) < 0.16:
                img.putpixel((x, y), SKY[1])
            elif k > 0.25 and h2(x, y, 112) < 0.08:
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
    draw_youdu(img)
    draw_qingqiu(img)
    draw_kunlun(img)
    draw_pillar(img)
    draw_clouds(img)
    draw_kun(img)
    draw_bifang(img)
    draw_qingniao(img)
    draw_foreground(img)
    draw_mist(img)
    draw_left_vignette(img)
    out = to_palette(img)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    out.save(OUT)
    os.makedirs(DEBUG, exist_ok=True)
    out.resize((W * 2, H * 2), Image.NEAREST).save(os.path.join(DEBUG, "art_2x.png"))
    out.resize((W * 3, H * 3), Image.NEAREST).save(os.path.join(DEBUG, "art_3x.png"))
    print("wrote", OUT, out.size, "色数", len(set(out.getdata())))


if __name__ == "__main__":
    build()
