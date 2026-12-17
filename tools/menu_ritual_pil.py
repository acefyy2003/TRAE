"""1.17 主菜单主视觉：少祭祀半身像 + 水火相生相克 + 不周山裂开。

640×360 水墨像素：1px 墨线、2px 棋盘抖动、限色 48、无抗锯齿、无渐变。
主角取自游戏内白袍道士（黑发发髻、米金发带、白袍、藏蓝交领、蓝腰封、
朱砂结、黄符），放大成半身像（头到腰），占画面右侧大部分空间。
水、火两条飘带反向缠绕成环，中心白热蒸汽；背景是不周山断柱、裂缝、
碎石与天上一条透光的天缝。

运行：python3 tools/menu_ritual_pil.py
输出：assets/art/menu_ritual_640.png
"""
import math
import os
import random

from PIL import Image, ImageChops, ImageDraw, ImageFilter

W, H = 640, 360
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "art", "menu_ritual_640.png")
DEBUG = os.path.join(ROOT, "docs", "screenshots", "1.19.2")

BAYER4 = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


def C(s):
    return (int(s[1:3], 16), int(s[3:5], 16), int(s[5:7], 16))


INK = C("#221c18")
INK_DEEP = C("#120f0d")
SKY = [C("#0b0c11"), C("#111320"), C("#191c28"), C("#232633")]
CLOUD = [C("#2b2e3c"), C("#3a3f50"), C("#4d5468")]
STONE = [C("#1a1c24"), C("#25272f"), C("#31333d"), C("#454a56"), C("#5b606c")]
STONE_HI = C("#8b919e")
WATER = [C("#0a2230"), C("#174f63"), C("#257086"), C("#4296a9"), C("#78c0cd")]
FIRE = [C("#8a240d"), C("#b64017"), C("#d96828"), C("#f09a40"), C("#f7c66d")]
STEAM = [C("#8fa2ab"), C("#e6f1f0")]
HOLY = [C("#d6e2b4"), C("#f4f9e2")]
G_HAIR = [C("#16120f"), C("#241f1b"), C("#3a3229")]
G_SKIN = [C("#b08663"), C("#c9a680"), C("#eed3b2"), C("#fdf4e4")]
G_ROBE = [C("#a89a7f"), C("#c9bb9f"), C("#f6efe0")]
G_NAVY = [C("#2f4c5a"), C("#46697a"), C("#5c8496")]
G_SASH = G_NAVY
G_RED = [C("#8a3222"), C("#d9603c")]
G_GOLD = [C("#a87f3e"), C("#e0c07a")]
PAPER = [C("#c9a862"), C("#f2dfa8")]

## 固定 48 色母版：整图最后映射到这张表，背景与人物共用，杜绝越界溢色。
PALETTE = [INK_DEEP, INK] + SKY + CLOUD + STONE + [STONE_HI] + WATER + FIRE \
    + STEAM + HOLY + G_HAIR + G_SKIN + G_ROBE + G_NAVY + G_RED + G_GOLD + PAPER

HERO_HEAD_C = (498, 112)


BX, BY = 352, 50
SPRITE_CROP = (130, 14, 273, 190)
BUST_POS = (352, 8)
BW, BH = 212, 310
HEAD_C = (BX + 106, BY + 52)


def dither(x, y):
    return BAYER4[y % 4][x % 4] / 16.0


def poly(draw, pts, color):
    draw.polygon([(int(px), int(py)) for px, py in pts], fill=color)


class Pen:
    """局部坐标画笔，统一加偏移。"""

    def __init__(self, img, ox, oy):
        self.img = img
        self.d = ImageDraw.Draw(img)
        self.ox, self.oy = ox, oy

    def pts(self, pts):
        return [(int(x + self.ox), int(y + self.oy)) for x, y in pts]

    def poly(self, pts, color):
        self.d.polygon(self.pts(pts), fill=color)

    def line(self, pts, color, width=1):
        self.d.line(self.pts(pts), fill=color, width=width)

    def dot(self, x, y, color):
        px, py = int(x + self.ox), int(y + self.oy)
        if 0 <= px < W and 0 <= py < H:
            self.img.putpixel((px, py), color)

    def ell(self, cx, cy, rx, ry, color):
        self.poly([(cx + math.cos(a / 36 * math.tau) * rx,
                    cy + math.sin(a / 36 * math.tau) * ry) for a in range(36)], color)


def ellipse_pts(cx, cy, rx, ry, steps=36):
    return [(cx + math.cos(a / steps * math.tau) * rx,
             cy + math.sin(a / steps * math.tau) * ry) for a in range(steps)]


# ═══════════════ 背景 ═══════════════
def draw_sky(img, rng):
    d = ImageDraw.Draw(img)
    bands = [(0, 84), (84, 150), (150, 208), (208, 300)]
    for i, (y0, y1) in enumerate(bands):
        d.rectangle([0, y0, W, y1], fill=SKY[i])
    for y in (84, 150, 208):
        for yy in range(y - 2, y + 2):
            for x in range(W):
                if (x // 2 + yy // 2) % 2 == 0:
                    img.putpixel((x, yy), SKY[2] if yy < y else SKY[1])
    for _ in range(64):
        x, y = rng.randrange(2, W - 2), rng.randrange(2, 186)
        img.putpixel((x, y), STEAM[0] if rng.random() < 0.7 else HOLY[0])
    # 远山
    for i in range(4):
        cx = 24 + i * 156
        half = rng.randrange(64, 104)
        top = rng.randrange(236, 270)
        for col in range(-half, half + 1):
            k = col / max(1, half)
            y = top + int(abs(k) * 40)
            for yy in range(y, 302):
                x = cx + col
                if 0 <= x < W:
                    img.putpixel((x, yy), STONE[0])
    # 云带
    for i in range(5):
        cy = 90 + i * 24
        cx = rng.randrange(-80, 480)
        wd = rng.randrange(150, 250)
        for x in range(cx, cx + wd):
            if not 0 <= x < W:
                continue
            u = (x - cx) / wd
            sag = int(5 * (2 * u - 1) ** 2)
            for k in range(2):
                y = cy + sag + k
                if (x + k * 3) % 4 == 0 or (x // 7 + k) % 3 == 0:
                    img.putpixel((x, y), CLOUD[1] if k else CLOUD[2])
    # 云海：天与地之间的一道亮带，把三层拉开
    crest = [258 + int(6 * math.sin(x * 0.028) + 4 * math.sin(x * 0.09 + 2.0))
             for x in range(W)]
    for x in range(W):
        top = crest[x]
        for y in range(top, 298):
            t = (y - top) / max(1, 298 - top)
            c = CLOUD[2] if t < 0.34 else (CLOUD[1] if t < 0.72 else CLOUD[0])
            img.putpixel((x, y), c)
        img.putpixel((x, top), CLOUD[2])
        if dither(x, top) < 0.40:
            img.putpixel((x, top - 1), CLOUD[2])
    for _ in range(120):
        x = rng.randrange(0, W)
        y = rng.randrange(crest[x] + 2, 292)
        img.putpixel((x, y), CLOUD[2] if rng.random() < 0.45 else CLOUD[0])
    # 断柱脚下的逆光：让山体从云海里立起来
    for x in range(140, 356):
        for y in range(250, 268):
            if dither(x, y) < 0.26:
                img.putpixel((x, y), STEAM[0])



def draw_pillar(img, rng):
    """不周山断柱：三段受光 + 竖槽 + 参差断口 + 主裂缝。"""
    d = ImageDraw.Draw(img)
    left_edge, right_edge = {}, {}
    for y in range(44, H):
        t = (y - 44) / (H - 44)
        lean = int(7 * math.sin(t * 1.5))
        taper = 10 * (1 - t) + 7 * math.sin(t * 3.0)
        left = 198 + lean - int(taper)
        right = 300 + lean + int(taper * 0.6)
        left_edge[y], right_edge[y] = left, right
        span = max(1, right - left)
        for x in range(left, right):
            k = (x - left) / span
            if k < 0.12:
                c = STONE[0]
            elif k < 0.30:
                c = STONE[1]
            elif k < 0.58:
                c = STONE[3]
            elif k < 0.80:
                c = STONE[2]
            else:
                c = STONE[1]
            img.putpixel((x, y), c)
        img.putpixel((left, y), INK_DEEP)
        img.putpixel((left + 1, y), STONE[4] if y % 7 else STONE_HI)
        img.putpixel((right - 1, y), INK_DEEP)
        if y > 150 and (y % 3 == 0):
            img.putpixel((right - 2, y), FIRE[0])
    # 层理：横向凿痕，打断竖直条纹
    for cy in (86, 128, 176, 222, 268, 310, 338):
        for x in range(left_edge[cy] + 2, right_edge[cy] - 2):
            if dither(x, cy) < 0.55:
                img.putpixel((x, cy), STONE[0])
                if dither(x, cy + 1) < 0.3:
                    img.putpixel((x, cy + 1), STONE[4])
    # 竖槽
    for k in (0.24, 0.44, 0.66, 0.86):
        for y in range(50, H):
            left, right = left_edge[y], right_edge[y]
            x = int(left + (right - left) * k)
            if y % 9 < 7:
                img.putpixel((x, y), STONE[0])
                if k < 0.6:
                    img.putpixel((x + 1, y), STONE[4])
    # 断口
    for x in range(left_edge[44] - 8, right_edge[44] + 10):
        t = (x - left_edge[44]) / max(1, right_edge[44] - left_edge[44])
        cut = 44 + int(15 * math.sin(t * 6.0 + 0.6) + 10 * math.sin(t * 17.0) + 12 * t)
        d.rectangle([x, 0, x, cut - 1], fill=SKY[0])
        img.putpixel((x, cut), STONE_HI if (x % 5) else STONE[4])
        img.putpixel((x, cut + 1), INK_DEEP)
        if (x // 2) % 3 == 0:
            img.putpixel((x, cut + 2), STONE[2])
    # 主裂缝
    crack = [(252, 54), (246, 88), (236, 118), (244, 148), (232, 180), (240, 212),
             (228, 246), (236, 280), (226, 314), (232, 352)]
    for i in range(len(crack) - 1):
        x0, y0 = crack[i]
        x1, y1 = crack[i + 1]
        steps = max(abs(x1 - x0), abs(y1 - y0))
        for s in range(steps + 1):
            x = int(x0 + (x1 - x0) * s / steps)
            y = int(y0 + (y1 - y0) * s / steps)
            img.putpixel((x, y), INK_DEEP)
            img.putpixel((x + 1, y), STONE[0])
            if s % 4 == 0:
                img.putpixel((x - 1, y), STONE[4])
                img.putpixel((x + 2, y), STONE[1])
            if s % 11 == 0:
                img.putpixel((x, y + 1), HOLY[0])
            elif s % 7 == 0:
                img.putpixel((x, y + 1), FIRE[3] if i % 2 == 0 else WATER[4])
    for (sx, sy, ex, ey) in ((240, 148, 210, 166), (236, 212, 266, 224), (230, 266, 204, 282),
                             (236, 300, 260, 314)):
        for s in range(18):
            x = int(sx + (ex - sx) * s / 17)
            y = int(sy + (ey - sy) * s / 17)
            img.putpixel((x, y), INK_DEEP)
    # 崩落的缺角：沿边缘啃掉一块，露背后夜色
    for cy, hh, side in ((92, 16, -1), (176, 12, 1), (262, 18, -1), (318, 10, 1)):
        left, right = left_edge[cy], right_edge[cy]
        for k in range(hh):
            y = cy + k
            if y not in left_edge:
                continue
            l, r = left_edge[y], right_edge[y]
            depth = int(math.sin(k / hh * math.pi) * 9) + 2
            if side < 0:
                for x in range(l, l + depth):
                    img.putpixel((x, y), SKY[2])
                img.putpixel((l + depth, y), INK_DEEP)
                img.putpixel((l + depth - 1, y), STONE[4])
            else:
                for x in range(r - depth, r):
                    img.putpixel((x, y), SKY[2])
                img.putpixel((r - depth, y), INK_DEEP)
                img.putpixel((r - depth + 1, y), STONE[4])


def draw_rift(img):
    """天缝：横向、略向右上倾斜的闪电状裂口，画在不周山之后（山体在前景遮住它）。

    6px 厚锯齿折线：1px 墨边 + 2px 白热缝心 + 两侧抖动的神光晕；
    只有山体缺口处才露出来，缝光不会盖住山。
    """
    pts = [(36, 124), (64, 108), (88, 118), (116, 100), (140, 110), (168, 92),
           (196, 102), (224, 86), (252, 96), (282, 80), (312, 90), (344, 74),
           (382, 82), (420, 66)]
    bolt = Image.new("L", (W, H), 0)
    ImageDraw.Draw(bolt).line(pts, fill=255, width=6, joint="curve")
    core = Image.new("L", (W, H), 0)
    ImageDraw.Draw(core).line(pts, fill=255, width=3, joint="curve")
    edge = ImageChops.subtract(bolt, bolt.filter(ImageFilter.MinFilter(3)))
    halo = bolt.filter(ImageFilter.MaxFilter(17))
    glow = bolt.filter(ImageFilter.MaxFilter(9))
    px = img.load()
    mk, ed, cr = bolt.load(), edge.load(), core.load()
    gl, hl = glow.load(), halo.load()
    for y in range(20, 140):
        for x in range(16, 452):
            if hl[x, y] and not mk[x, y]:
                if gl[x, y]:
                    if dither(x, y) < 0.55:
                        px[x, y] = HOLY[0]
                elif dither(x, y) < 0.30:
                    px[x, y] = STEAM[0]
                continue
            if not mk[x, y]:
                continue
            if ed[x, y]:
                px[x, y] = INK_DEEP
            elif cr[x, y]:
                px[x, y] = HOLY[1]
            else:
                px[x, y] = HOLY[0]
    # 分叉的碎缝：从主缝斜着撕出去，末端收细
    for bx, by, ex, ey in ((116, 80, 96, 62), (252, 76, 272, 58),
                           (344, 54, 330, 34)):
        for i in range(14):
            k = i / 13.0
            x = int(bx + (ex - bx) * k)
            y = int(by + (ey - by) * k)
            if 0 <= x < W and 0 <= y < H:
                px[x, y] = HOLY[1] if k < 0.5 else HOLY[0]
                if k < 0.45:
                    px[x + 1, y] = INK_DEEP
    # 缝口星芒
    for cx, cy, ln in ((252, 76, 13), (116, 80, 9)):
        for k in range(-ln, ln + 1):
            if abs(k) / ln > 0.78:
                continue
            col = HOLY[1] if abs(k) < ln * 0.25 else HOLY[0]
            if 0 <= cx + k < W:
                px[cx + k, cy] = col



# ═══════════════ 水火缠绕 ═══════════════
RING_C = (474.0, 190.0)
RING_RX, RING_RY = 140.0, 158.0
RING_TILT = math.radians(20.0)


def ellipse_path(cx, cy, rx, ry, rot, steps=150):
    ca, sa = math.cos(rot), math.sin(rot)
    out = []
    for i in range(steps):
        t = i / steps * math.tau
        x, y = rx * math.cos(t), ry * math.sin(t)
        out.append((cx + x * ca - y * sa, cy + x * sa + y * ca))
    return out


def ring_band(img, pts, width, ramp, i0=0, i1=None):
    """沿闭合环画一条有厚度的飘带：1px 墨边 + 由暗到亮的五条纵向色带。"""
    n = len(pts)
    if i1 is None:
        i1 = n
    left, right = [], []
    for i in range(n):
        x0, y0 = pts[(i - 1) % n]
        x1, y1 = pts[(i + 1) % n]
        tx, ty = x1 - x0, y1 - y0
        ln = math.hypot(tx, ty) or 1.0
        nx, ny = -ty / ln, tx / ln
        w = width * (0.5 + 0.09 * math.sin(i / n * math.tau * 3.0 + 1.7)) * 0.5
        left.append((pts[i][0] + nx * w, pts[i][1] + ny * w))
        right.append((pts[i][0] - nx * w, pts[i][1] - ny * w))
    d = ImageDraw.Draw(img)

    def band(scale, color):
        lo = [(pts[i][0] + (left[i][0] - pts[i][0]) * scale,
               pts[i][1] + (left[i][1] - pts[i][1]) * scale) for i in range(i0, i1)]
        ro = [(pts[i][0] + (right[i][0] - pts[i][0]) * scale,
               pts[i][1] + (right[i][1] - pts[i][1]) * scale) for i in range(i0, i1)]
        if len(lo) > 1:
            poly(d, lo + ro[::-1], color)

    band(1.06, INK_DEEP)
    band(1.0, ramp[0])
    band(0.78, ramp[1])
    band(0.52, ramp[2])
    band(0.28, ramp[3])
    band(0.10, ramp[4])


def ring_specks(img, pts, width, warm, seed, i_from, i_to, rate=4):
    """沿飘带边缘点冷暖反光：水带溅火星、火带凝水珠。"""
    n = len(pts)
    for i in range(i_from, i_to):
        if (i * 7 + seed) % rate:
            continue
        x0, y0 = pts[(i - 1) % n]
        x1, y1 = pts[(i + 1) % n]
        tx, ty = x1 - x0, y1 - y0
        ln = math.hypot(tx, ty) or 1.0
        nx, ny = -ty / ln, tx / ln
        f = 0.50 + 0.30 * ((i * 13 + seed) % 7) / 7.0
        x = int(pts[i][0] + nx * width * 0.5 * f)
        y = int(pts[i][1] + ny * width * 0.5 * f)
        if 0 <= x < W and 0 <= y < H:
            img.putpixel((x, y), warm if (i + seed) % 3 else STEAM[0])


def ring_flow(img, pts, width, color, i_from, i_to, step=7):
    """沿飘带中心线补短流光，水像水流、火像火舌。"""
    n = len(pts)
    for i in range(i_from, i_to, step):
        x0, y0 = pts[(i - 1) % n]
        x1, y1 = pts[(i + 1) % n]
        tx, ty = x1 - x0, y1 - y0
        ln = math.hypot(tx, ty) or 1.0
        nx, ny = -ty / ln, tx / ln
        off = ((i * 5) % 9 - 4) / 9.0 * width * 0.42
        for k in range(3):
            x = int(pts[i][0] + nx * off + tx / ln * k)
            y = int(pts[i][1] + ny * off + ty / ln * k)
            if 0 <= x < W and 0 <= y < H:
                img.putpixel((x, y), color)


def steam_burst(img, rng, cx, cy, rad):
    """交汇处的白热蒸汽：中心实心近白 #e6f1f0，外圈散成汽，不糊住飘带。"""
    core = [(0, -2), (1, -2), (2, -1), (1, 0), (0, 1), (-1, 1), (-2, 0), (-1, -1),
            (0, 0), (1, 1), (-1, 0), (0, -1)]
    for dx, dy in core:
        x, y = int(cx) + dx, int(cy) + dy
        if 0 <= x < W and 0 <= y < H:
            img.putpixel((x, y), STEAM[1])
    for r, col in ((4, STEAM[1]), (6, STEAM[0]), (rad, STEAM[0])):
        for k in range(22):
            a = k / 22 * math.tau + rng.random() * 0.2
            x = int(cx + math.cos(a) * r)
            y = int(cy + math.sin(a) * r * 0.7)
            if 0 <= x < W and 0 <= y < H and dither(x, y) < 0.8:
                img.putpixel((x, y), col)
    for _ in range(60):
        a = rng.random() * math.tau
        r = rad * (0.5 + rng.random() ** 0.7 * 0.9)
        x = int(cx + math.cos(a) * r)
        y = int(cy + math.sin(a) * r * 0.7)
        if 0 <= x < W and 0 <= y < H and rng.random() < 0.6:
            img.putpixel((x, y), STEAM[0])
    for dx, dy, ln in ((-5, -4, 8), (5, -3, 7), (0, -7, 10)):
        for k in range(ln):
            x = int(cx + dx + math.sin(k * 0.9 + dx) * 2)
            y = int(cy + dy - k)
            if 0 <= x < W and 0 <= y < H and k % 2 == 0:
                img.putpixel((x, y), STEAM[1] if k < 4 else STEAM[0])


def draw_element_ring(img, rng):
    water = ellipse_path(RING_C[0], RING_C[1], RING_RX, RING_RY, -RING_TILT)
    fire = ellipse_path(RING_C[0], RING_C[1], RING_RX, RING_RY, RING_TILT)
    n = len(fire)
    # 先火后水：右半水在前；左侧再把火带一小段压回水带之上，形成真正的穿插。
    ring_band(img, fire, 27, FIRE)
    ring_band(img, water, 27, WATER)
    k = n // 2
    ring_band(img, fire, 27, FIRE, k - 8, k + 8)
    # 互带色：水带边缘带火色暖光，火带边缘带水色冷光。
    ring_specks(img, water, 27, FIRE[3], 0, k - 26, k + 26, 3)
    ring_specks(img, fire, 27, WATER[3], 1, k - 26, k + 26, 3)
    ring_specks(img, water, 27, FIRE[2], 2, 0, n, 9)
    ring_specks(img, fire, 27, WATER[2], 3, 0, n, 9)
    ring_flow(img, water, 27, WATER[4], 4, n - 4, 6)
    ring_flow(img, fire, 27, FIRE[4], 5, n - 5, 6)
    steam_burst(img, rng, RING_C[0] - RING_RX - 1.6, RING_C[1], 13)
    steam_burst(img, rng, RING_C[0] + RING_RX + 1.6, RING_C[1], 8)



# ═══════════════ 主角半身像（1× 手绘，基准 pixel/player 40×64） ═══════════════
class Fig:
    """人物图层：填充、抖动明暗、内部细节线，最后统一压 1px 墨线轮廓。"""

    def __init__(self):
        self.img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)

    def pts(self, pts):
        return [(int(round(x)), int(round(y))) for x, y in pts]

    def fill(self, pts, color, width=0):
        self.d.polygon(self.pts(pts), fill=color)
        if width:
            self.d.line(self.pts(pts) + [self.pts(pts)[0]], fill=color, width=width)

    def line(self, pts, color, w=1):
        self.d.line(self.pts(pts), fill=color, width=w, joint="curve")

    def dot(self, x, y, color):
        x, y = int(round(x)), int(round(y))
        if 0 <= x < W and 0 <= y < H:
            self.img.putpixel((x, y), color)

    def shade(self, pts, color, ratio=0.5, invert=False):
        """在给定多边形内按 2×2 棋盘抖动铺一层色，自动裁在已画好的轮廓里。"""
        mask = Image.new("L", (W, H), 0)
        ImageDraw.Draw(mask).polygon(self.pts(pts), fill=255)
        alpha = self.img.split()[3].point(lambda v: 255 if v > 40 else 0)
        mask = ImageChops.multiply(mask, alpha)
        box = mask.getbbox()
        if box is None:
            return
        px, mk = self.img.load(), mask.load()
        for y in range(box[1], box[3]):
            for x in range(box[0], box[2]):
                if mk[x, y] and (dither(x, y) < ratio) != invert:
                    px[x, y] = color

    def ink(self, color=INK_DEEP):
        alpha = self.img.split()[3].point(lambda v: 255 if v > 96 else 0)
        edge = ImageChops.subtract(alpha, alpha.filter(ImageFilter.MinFilter(3)))
        self.img.paste(Image.new("RGBA", (W, H), color + (255,)), (0, 0), edge)


def _fig_neck(F):
    """脖子：下宽上窄，两侧留胸锁乳突肌的暗面，别做成方柱。"""
    F.fill([(482, 150), (514, 150), (519, 196), (477, 196)], G_SKIN[2])
    # 下颌投影只压一道窄的，别糊成围脖
    F.fill([(484, 157), (512, 159), (511, 165), (485, 164)], G_SKIN[1])
    F.line([(486, 166), (482, 178)], G_SKIN[1])
    F.line([(510, 166), (514, 178)], G_SKIN[1])
    F.line([(499, 166), (499, 178)], G_SKIN[3])


def _fig_robe(F):
    """白袍半身：交领压襟、腰封朱砂结、广袖、左手托黄符、右手垂在袖口。"""
    torso = [(472, 178), (452, 184), (436, 194), (426, 212), (424, 248), (426, 282),
             (430, 308), (436, 330), (442, 358),
             (554, 358), (560, 330), (566, 308), (570, 282), (572, 248), (570, 212),
             (562, 194), (548, 184), (528, 178), (514, 198), (486, 198)]
    F.fill(torso, G_ROBE[2])
    # 左半压暗、右半留亮：对应左侧水光 / 右侧火光
    F.shade([(428, 200), (456, 188), (470, 220), (466, 270), (454, 308), (436, 306)],
            G_ROBE[1], 0.45)
    F.fill([(432, 214), (456, 196), (466, 228), (462, 268), (452, 298), (438, 300)],
           G_ROBE[1])
    F.shade([(556, 192), (570, 212), (571, 252), (565, 292), (552, 308), (548, 262)],
            G_ROBE[1], 0.3)
    F.line([(568, 200), (571, 240), (568, 282), (560, 306)], G_ROBE[2])
    # 衣褶：胸口三组深浅褶
    for x0, x1, x2, col in ((444, 449, 452, G_ROBE[1]), (462, 458, 456, G_ROBE[1]),
                            (534, 539, 542, G_ROBE[1]), (556, 550, 546, G_ROBE[1])):
        F.line([(x0, 224), (x1, 268), (x2, 306)], col)
    F.line([(452, 238), (449, 278), (448, 304)], G_ROBE[0])
    F.line([(540, 234), (544, 278), (547, 304)], G_ROBE[1])
    F.line([(574, 216), (577, 258), (574, 296)], G_ROBE[2])
    # 交领：藏蓝衬领贴颈，白襟右压左，压襟处留 1px 墨线
    # 贴颈的藏蓝衬领
    F.fill([(474, 180), (486, 176), (510, 176), (522, 180), (522, 190), (512, 188),
            (498, 192), (484, 188), (474, 190)], G_NAVY[0])
    # 左襟（下襟），右襟压在上面
    F.fill([(450, 186), (468, 178), (502, 234), (490, 246)], G_ROBE[2])
    F.line([(450, 186), (468, 178)], G_ROBE[1])
    F.fill([(468, 178), (476, 176), (506, 230), (502, 236)], G_NAVY[1])
    F.fill([(546, 186), (528, 178), (496, 238), (508, 250)], G_ROBE[2])
    F.fill([(528, 178), (520, 176), (492, 234), (496, 240)], G_NAVY[1])
    F.line([(528, 178), (496, 238), (508, 250)], INK)
    F.line([(520, 176), (492, 234)], INK)
    F.line([(508, 250), (512, 248)], G_ROBE[1])
    F.line([(496, 240), (508, 250)], G_ROBE[1])
    # 绶带：从心口垂到腰封
    F.fill([(492, 238), (506, 238), (508, 314), (490, 314)], G_NAVY[0])
    F.line([(492, 242), (492, 312)], G_NAVY[1])
    F.line([(499, 246), (500, 312)], G_NAVY[2])
    F.line([(505, 242), (507, 312)], G_NAVY[1])
    # 腰封：藏蓝织带、金扣、朱砂结与垂穗
    F.fill([(432, 318), (566, 318), (564, 346), (434, 346)], G_NAVY[0])
    F.line([(434, 322), (564, 322)], G_NAVY[2])
    F.line([(434, 324), (564, 324)], G_NAVY[1])
    F.line([(436, 341), (562, 341)], G_NAVY[1])
    F.line([(436, 345), (562, 345)], INK)
    for bx in (444, 466, 528, 552):
        F.line([(bx, 326), (bx + 3, 338)], G_NAVY[1])
    F.fill([(492, 326), (510, 326), (515, 336), (506, 345), (494, 345), (487, 336)],
           G_RED[1])
    F.line([(492, 330), (508, 330)], G_RED[0])
    F.fill([(495, 330), (504, 330), (506, 338), (497, 338)], G_GOLD[1])
    F.line([(496, 337), (505, 337)], G_GOLD[0])
    F.fill([(493, 344), (499, 344), (494, 358), (486, 358)], G_NAVY[0])
    F.fill([(505, 344), (511, 344), (517, 358), (509, 358)], G_NAVY[1])
    # 云纹：下摆、右袖、胸口各一朵
    for cx, cy, s in ((452, 352, 7), (544, 352, 7)):
        F.line([(cx - s, cy), (cx - 3, cy - 3), (cx, cy + 1), (cx + 3, cy - 3),
                (cx + s, cy)], G_ROBE[1])
        F.line([(cx - 3, cy + 3), (cx, cy + 1), (cx + 3, cy + 3)], G_ROBE[1])
    # 右广袖：垂到腰下，袖口收边
    rsleeve = [(560, 188), (576, 194), (586, 208), (592, 232), (592, 264), (588, 292),
               (582, 312), (570, 324), (556, 316), (548, 298), (544, 270), (543, 242),
               (545, 214), (551, 196)]
    F.fill(rsleeve, G_ROBE[2])
    F.shade([(584, 208), (592, 238), (590, 282), (580, 310), (570, 286), (574, 236)],
            G_ROBE[1], 0.45)
    F.fill([(586, 224), (591, 250), (589, 282), (582, 300), (578, 278), (580, 246)],
           G_ROBE[1])
    F.line([(578, 200), (586, 234), (586, 272), (580, 302)], G_ROBE[1])
    F.line([(566, 214), (563, 260), (566, 300)], G_ROBE[1])
    F.line([(552, 202), (549, 244), (551, 288)], G_ROBE[1])
    F.line([(545, 214), (543, 242), (544, 270), (548, 298), (556, 316)], G_ROBE[0])
    F.fill([(550, 302), (588, 302), (585, 318), (556, 318)], G_ROBE[1])
    F.line([(552, 304), (586, 304)], G_ROBE[0])
    F.line([(554, 316), (583, 316)], G_ROBE[0])
    # 右手：五指垂在袖口外
    F.fill([(558, 318), (582, 316), (586, 334), (580, 348), (566, 350), (558, 342)],
           G_SKIN[2])
    F.shade([(558, 324), (568, 318), (570, 346), (560, 344)], G_SKIN[1], 0.5)
    for fx in (564, 570, 576):
        F.line([(fx, 332), (fx, 348)], G_SKIN[1])
    F.line([(558, 334), (566, 348)], G_SKIN[1])
    F.fill([(580, 318), (586, 320), (588, 332), (582, 336)], G_SKIN[1])
    # 左广袖：屈肘抬起托符
    lsleeve = [(430, 190), (414, 200), (402, 224), (396, 252), (394, 274), (402, 292),
               (416, 298), (430, 292), (438, 284), (444, 274), (436, 266), (420, 266),
               (422, 244), (428, 216), (434, 198)]
    F.fill(lsleeve, G_ROBE[2])
    F.shade([(398, 216), (414, 196), (426, 208), (430, 240), (420, 272), (402, 286),
             (396, 264)], G_ROBE[1], 0.3)
    F.fill([(400, 238), (412, 212), (421, 222), (422, 246), (413, 266), (403, 270),
            (400, 252)], G_ROBE[1])
    F.line([(408, 204), (400, 234), (400, 262), (408, 284)], G_ROBE[1])
    F.line([(420, 196), (412, 232), (412, 260), (420, 276)], G_ROBE[1])
    F.line([(430, 200), (422, 232), (424, 254)], G_ROBE[0])
    F.line([(430, 190), (414, 200), (402, 224), (396, 252), (394, 274)], G_ROBE[0])
    F.fill([(432, 258), (446, 254), (449, 264), (435, 268)], G_ROBE[1])
    F.line([(434, 259), (445, 256)], G_ROBE[0])
    # 黄符：竖条符纸，1px 墨边，朱砂符文
    F.fill([(440, 200), (464, 200), (466, 252), (442, 254)], PAPER[1])
    F.shade([(440, 200), (449, 200), (450, 254), (442, 254)], PAPER[0], 0.65)
    F.line([(440, 200), (464, 200), (466, 252), (442, 254), (440, 200)], INK_DEEP)
    F.line([(444, 214), (460, 214)], G_RED[1])
    F.line([(453, 206), (453, 246)], G_RED[1])
    F.line([(446, 226), (459, 226)], G_RED[0])
    F.line([(446, 234), (459, 234)], G_RED[0])
    F.line([(447, 240), (453, 246), (459, 240)], G_RED[1])
    F.dot(445, 204, PAPER[0])
    F.dot(461, 248, G_RED[0])
    # 左手：四指扣住符纸下缘，拇指在左
    F.fill([(441, 256), (465, 254), (469, 266), (463, 278), (447, 279), (439, 269)],
           G_SKIN[2])
    F.shade([(439, 263), (449, 255), (451, 275), (441, 274)], G_SKIN[1], 0.5)
    for fx in (444, 451, 458, 465):
        F.fill([(fx, 244), (fx + 4, 244), (fx + 4, 257), (fx, 257)], G_SKIN[2])
        F.line([(fx + 2, 244), (fx + 2, 256)], G_SKIN[1])
        F.dot(fx + 1, 244, G_SKIN[1])
    F.fill([(436, 258), (443, 254), (445, 266), (438, 271)], G_SKIN[1])
    F.line([(440, 262), (444, 268)], G_SKIN[0])
    F.line([(446, 262), (464, 260)], G_SKIN[1])
    F.line([(448, 270), (462, 268)], G_SKIN[1])


def _fig_head(F):
    """脸、五官、黑发、藏蓝发冠与金簪：剑眉、锐眼、嘴角有神，少纹理。"""
    # 耳
    F.fill([(442, 103), (447, 101), (448, 118), (443, 119)], G_SKIN[1])
    F.fill([(549, 101), (554, 103), (553, 119), (548, 118)], G_SKIN[1])
    # 脸：宽额、下颌有转折
    face = [(498, 72), (470, 76), (458, 85), (451, 99), (453, 115), (459, 131),
            (469, 145), (480, 155), (492, 161), (504, 161), (516, 155), (527, 145),
            (537, 131), (543, 115), (545, 99), (538, 85), (526, 76)]
    F.fill(face, G_SKIN[2])
    # 明暗只保留三笔，不铺纹理
    F.line([(452, 104), (458, 128), (470, 147)], G_SKIN[1])
    F.line([(486, 152), (510, 151)], G_SKIN[1])
    # 下颌角：暗面贴着轮廓走，脸不再是一颗蛋
    F.line([(534, 124), (527, 141), (517, 153)], G_SKIN[1])
    F.dot(536, 112, G_SKIN[3])
    # 剑眉：内低外高、眉峰厚
    F.fill([(464, 91), (475, 85), (491, 94), (491, 99), (475, 91), (465, 96)],
           G_HAIR[1])
    F.fill([(532, 91), (521, 85), (505, 94), (505, 99), (521, 91), (531, 96)],
           G_HAIR[1])
    F.line([(465, 95), (476, 89)], G_HAIR[0])
    F.line([(531, 95), (520, 89)], G_HAIR[0])
    # 眼：眼白 + 深瞳 + 一点高光，外眦上挑
    for s, cx in ((1, 479), (-1, 517)):
        F.fill([(cx - 10 * s, 107), (cx - 5 * s, 102), (cx + 3 * s, 102),
                (cx + 10 * s, 106), (cx + 5 * s, 111), (cx - 3 * s, 111),
                (cx - 8 * s, 109)], G_SKIN[3])
        F.fill([(cx - 5 * s, 101), (cx + 5 * s, 102), (cx + 6 * s, 111),
                (cx - 5 * s, 111)], G_HAIR[1])
        F.fill([(cx - 2 * s, 104), (cx + 2 * s, 104), (cx + 2 * s, 110),
                (cx - 2 * s, 110)], G_HAIR[0])
        F.dot(cx - 2 * s, 103, G_SKIN[3])
        F.line([(cx - 10 * s, 108), (cx - 5 * s, 101), (cx + 3 * s, 101),
                (cx + 10 * s, 106)], INK_DEEP)
        F.line([(cx - 10 * s, 109), (cx - 5 * s, 102), (cx + 3 * s, 102),
                (cx + 10 * s, 107)], INK_DEEP)
        F.line([(cx - 5 * s, 112), (cx + 5 * s, 112)], G_SKIN[1])
        F.line([(cx - 9 * s, 114), (cx + 2 * s, 113)], G_SKIN[1])
    # 鼻梁、鼻头、鼻翼
    F.line([(492, 102), (491, 124)], G_SKIN[1])
    F.fill([(493, 124), (501, 124), (502, 128), (492, 128)], G_SKIN[3])
    F.line([(491, 127), (492, 129)], G_SKIN[1])
    F.line([(501, 127), (502, 129)], G_SKIN[1])
    F.dot(492, 129, INK_DEEP)
    F.dot(500, 129, G_SKIN[1])
    # 嘴：一条唇线，嘴角上挑
    F.line([(489, 142), (507, 139)], INK_DEEP)
    F.line([(491, 143), (506, 140)], INK_DEEP)
    F.dot(508, 138, INK_DEEP)
    F.dot(509, 137, G_SKIN[1])
    F.dot(487, 141, G_SKIN[1])
    F.line([(492, 145), (504, 143)], G_SKIN[1])
    F.line([(495, 147), (502, 146)], G_SKIN[1])
    # 黑发：美人尖、鬓角
    hair = [(444, 104), (442, 82), (448, 58), (460, 42), (476, 34), (498, 32),
            (520, 34), (536, 42), (548, 58), (553, 82), (552, 104),
            (544, 100), (542, 84), (536, 76), (522, 71), (506, 75), (498, 82),
            (490, 75), (474, 71), (460, 76), (454, 84), (452, 100)]
    F.fill(hair, G_HAIR[1])
    F.shade([(442, 80), (452, 56), (468, 40), (498, 34), (496, 52), (470, 62),
             (452, 80)], G_HAIR[0], 0.45)
    F.shade([(508, 36), (534, 48), (550, 76), (548, 96), (532, 72), (512, 56)],
            G_HAIR[2], 0.26)
    F.line([(452, 82), (464, 60), (484, 44)], G_HAIR[2])
    F.line([(466, 80), (476, 60), (495, 48)], G_HAIR[2])
    F.line([(542, 84), (534, 58), (516, 46)], G_HAIR[2])
    # 鬓角
    F.fill([(444, 98), (451, 96), (451, 114), (445, 114)], G_HAIR[1])
    F.fill([(545, 96), (552, 98), (551, 114), (545, 114)], G_HAIR[1])
    # 发冠
    F.fill([(482, 30), (516, 30), (519, 40), (517, 47), (481, 47), (479, 40)],
           G_NAVY[1])
    F.fill([(480, 44), (518, 44), (516, 51), (482, 51)], G_NAVY[0])
    F.line([(484, 32), (514, 32)], G_NAVY[2])
    F.line([(482, 43), (516, 43)], G_NAVY[0])
    F.line([(498, 34), (498, 43)], G_NAVY[2])
    # 金簪
    F.fill([(496, 16), (500, 16), (500, 30), (496, 30)], G_GOLD[1])
    F.line([(499, 18), (499, 28)], G_GOLD[0])
    F.fill([(493, 12), (503, 12), (503, 17), (493, 17)], G_GOLD[1])
    F.line([(494, 13), (502, 13)], G_GOLD[0])
    # 额头朱砂记
    F.dot(498, 84, G_RED[1])
    F.dot(497, 85, G_RED[1])
    F.dot(498, 85, G_RED[1])
    F.dot(499, 85, G_RED[1])
    F.dot(498, 86, G_RED[1])


def bust_layer() -> Image.Image:
    """1× 精修半身像：以游戏内 pixel/player 40×64 白袍道士帧为基准。

    头宽 96、肩宽 188（1:1.96）、头顶到腰封约 2.9 个头宽，与游戏帧一致，
    不再比帧壮一圈；脖子下宽上窄并压下颌投影，下颌留转折；墨线 1px。
    """
    F = Fig()
    _fig_neck(F)
    _fig_robe(F)
    _fig_head(F)
    # 冷暖轮廓光：右袖沾火光、左袖映水光
    F.shade([(586, 200), (596, 222), (597, 256), (592, 292), (582, 314), (576, 292),
             (584, 264), (588, 232)], FIRE[2], 0.18)
    F.shade([(400, 212), (414, 198), (422, 208), (416, 246), (408, 268), (400, 250)],
            WATER[3], 0.12)
    # 底部压暗，接住地面
    F.shade([(352, 340), (640, 340), (640, 352), (352, 352)], G_ROBE[1], 0.5)
    F.fill([(352, 350), (640, 350), (640, 360), (352, 360)], G_ROBE[0])
    for fx in (446, 462, 480, 528, 546, 562):
        F.line([(fx, 350), (fx, 359)], G_ROBE[1] if fx % 3 else G_ROBE[0])
    F.ink()
    return F.img

def draw_ground(img, rng):
    """地面：贴着地平墨线压一道暗部，往里是受光碎石，右侧沾火光暖色。"""
    edge = [292 + int(3 * math.sin(x * 0.045) + 2 * math.sin(x * 0.13 + 0.7))
            for x in range(W)]
    for x in range(W):
        top = edge[x]
        for y in range(top, H):
            t = (y - top) / max(1, H - top)
            if t < 0.10:
                c = STONE[2]
            elif t < 0.30:
                c = STONE[1]
            elif t < 0.62:
                c = STONE[0]
            else:
                c = STONE[0] if dither(x, y) < 0.5 else STONE[1]
            img.putpixel((x, y), c)
        img.putpixel((x, top), INK_DEEP)
        img.putpixel((x, top - 1), STONE[2])
    for _ in range(460):
        x = rng.randrange(0, W)
        y = rng.randrange(edge[x] + 1, H)
        r = rng.random()
        img.putpixel((x, y), STONE[1] if r < 0.40 else
                     (STONE[2] if r < 0.62 else STONE[0]))
    # 右侧火光把地面染暖，左侧留冷
    for _ in range(300):
        x = rng.randrange(400, W)
        y = rng.randrange(edge[x] + 1, H)
        if rng.random() < 0.16:
            img.putpixel((x, y), FIRE[0])
    for _ in range(160):
        x = rng.randrange(0, 320)
        y = rng.randrange(edge[x] + 1, H)
        if rng.random() < 0.14:
            img.putpixel((x, y), WATER[1])


def draw_rubble(img, rng, count, ymin, ymax, smin, smax, front=False):
    d = ImageDraw.Draw(img)
    stones = []
    for _ in range(count):
        cx = rng.randrange(4, W - 4)
        cy = rng.randrange(ymin, ymax)
        w = rng.randrange(smin, smax)
        h = max(4, int(w * rng.uniform(0.6, 1.0)))
        stones.append((cx, cy, w, h))
    stones.sort(key=lambda s: s[3])
    for cx, cy, w, h in stones:
        pts = [(cx - w // 2, cy + h // 2), (cx - w // 2 + 2, cy - h // 3),
               (cx - w // 4, cy - h // 2), (cx + w // 4, cy - h // 2 + 1),
               (cx + w // 2, cy + h // 4), (cx + w // 2 - 1, cy + h // 2)]
        base = STONE[1] if front else STONE[2]
        poly(d, pts, base)
        poly(d, [(cx - w // 2 + 2, cy - h // 3), (cx - w // 4, cy - h // 2),
                 (cx + w // 4, cy - h // 2 + 1), (cx + w // 8, cy - h // 6)],
             STONE_HI if front else STONE[4])
        poly(d, [(cx - w // 2 + 2, cy - h // 3), (cx - w // 6, cy + h // 4),
                 (cx - w // 2 + 1, cy + h // 2)], STONE[0])
        d.line([(cx - w // 2, cy + h // 2), (cx + w // 2, cy + h // 2)], fill=INK_DEEP)
        # 晶面高光
        for k in range(max(1, w // 3)):
            img.putpixel((cx - w // 3 + k, cy - h // 3), STONE_HI if front else STONE[4])
        # 靠火光的一侧带暖反光
        if cx > 470 and w > 14:
            img.putpixel((cx + w // 2 - 2, cy), FIRE[0])
            img.putpixel((cx + w // 2 - 3, cy + 1), FIRE[0])


def draw_dust(img, rng):
    for _ in range(240):
        x = rng.randrange(0, W)
        y = rng.randrange(296, H)
        img.putpixel((x, y), STONE[2] if rng.random() < 0.5 else STONE[1])


def to_palette(img, palette):
    """把整图映射到固定 48 色母版：相邻色合并，色数绝不越界。"""
    pal = [(c[0], c[1], c[2]) for c in palette]
    cache = {}
    px = img.load()
    for y in range(H):
        for x in range(W):
            c = px[x, y]
            v = cache.get(c)
            if v is None:
                v = min(pal, key=lambda p: (p[0] - c[0]) ** 2 + (p[1] - c[1]) ** 2
                        + (p[2] - c[2]) ** 2)
                cache[c] = v
            if v != c:
                px[x, y] = v
    return img


def build():
    rng = random.Random(20260117)
    img = Image.new("RGB", (W, H), SKY[1])
    draw_sky(img, rng)
    draw_rift(img)          # 天缝在断柱之前：山体压住裂缝
    draw_pillar(img, rng)
    draw_element_ring(img, rng)
    draw_ground(img, rng)
    body = bust_layer()
    draw_rubble(img, rng, 24, 300, 330, 9, 22)
    draw_rubble(img, rng, 10, 326, 354, 24, 54, front=True)
    draw_dust(img, rng)
    # 人物单独贴回，避免背景量化把脸压平
    mask = body.split()[3].point(lambda v: 255 if v > 96 else 0)
    img.paste(body.convert("RGB"), (0, 0), mask)
    out = to_palette(img, PALETTE)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    out.save(OUT)
    os.makedirs(DEBUG, exist_ok=True)
    out.resize((W * 2, H * 2), Image.NEAREST).save(os.path.join(DEBUG, "art_2x.png"))
    print("wrote", OUT, out.size, "色数", len(set(out.getdata())))



if __name__ == "__main__":
    build()
