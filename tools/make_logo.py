"""Dungeon Book Forever logo in the Forever addon family style (NavigatorForever / PortalForever / DocksForever):
DUNGEON BOOK above, the glowing blue-gold medallion with a thick crimson tome in the center (a barred dungeon
gate, lit by fire, on its cover), FOREVER below.

    python tools/make_logo.py

Outputs:
    media/DungeonBookForever_logo.png       800x800 full logo
    media/DungeonBookForever_logo-400.png   400x400 logo
    DungeonBookForever/Media/Logo.tga       128x128 in-game icon (uncompressed 32-bit BGRA TGA)
    media/icon_preview.png                  256x256 icon preview
"""
import math
import os

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MEDIA = os.path.join(ROOT, "media")
S = 4
W = 400 * S
FONTS = os.path.join(os.environ.get("WINDIR", r"C:\Windows"), "Fonts")
CX, CY, R = 200, 206, 104


def P(v):
    return v * S


def font(name, size):
    path = os.path.join(FONTS, name)
    if not os.path.exists(path):
        path = os.path.join(FONTS, "georgiab.ttf")
    return ImageFont.truetype(path, round(P(size)))


def solid(color):
    return Image.new("RGB", (W, W), color)


def vgrad(stops, top, bottom):
    img = Image.new("RGB", (1, W))
    for y in range(W):
        t = 0.0 if y <= top else 1.0 if y >= bottom else (y - top) / (bottom - top)
        for i in range(len(stops) - 1):
            p0, c0 = stops[i]
            p1, c1 = stops[i + 1]
            if p0 <= t <= p1:
                k = (t - p0) / (p1 - p0) if p1 > p0 else 0
                img.putpixel((0, y), tuple(round(a + (b - a) * k) for a, b in zip(c0, c1)))
                break
    return img.resize((W, W), Image.NEAREST)


def radial(center, radius, inner, outer, power=1.0):
    small = 256
    img = Image.new("RGB", (small, small))
    px = img.load()
    cx, cy, rr = center[0] / 400 * small, center[1] / 400 * small, radius / 400 * small
    for y in range(small):
        for x in range(small):
            t = min(1.0, math.hypot(x - cx, y - cy) / rr) ** power
            px[x, y] = tuple(round(a + (b - a) * t) for a, b in zip(inner, outer))
    return img.resize((W, W), Image.BICUBIC)


def circle(r, cx=CX, cy=CY):
    m = Image.new("L", (W, W), 0)
    ImageDraw.Draw(m).ellipse((P(cx - r), P(cy - r), P(cx + r), P(cy + r)), fill=255)
    return m


def ring(r_out, r_in, cx=CX, cy=CY):
    return ImageChops.subtract(circle(r_out, cx, cy), circle(r_in, cx, cy))


def grow(mask, px):
    return (
        mask.filter(ImageFilter.GaussianBlur(P(px) / 2))
        .point(lambda v: 255 if v > 24 else 0)
        .filter(ImageFilter.GaussianBlur(S / 2))
    )


def blur(mask, px):
    return mask.filter(ImageFilter.GaussianBlur(P(px)))


def put(base, mask, fill, opacity=255):
    if opacity < 255:
        mask = mask.point(lambda v: v * opacity // 255)
    base.paste(fill if isinstance(fill, Image.Image) else solid(fill), (0, 0), mask)


def glow(base, mask, color, strength=1.0):
    layer = Image.new("RGB", (W, W), (0, 0, 0))
    layer.paste(solid(color), (0, 0), mask.point(lambda v: min(255, int(v * strength))))
    return ImageChops.screen(base, layer)


def drop_shadow(base, mask, dy=4, size=5, opacity=190):
    sh = ImageChops.offset(blur(mask, size), 0, round(P(dy)))
    put(base, sh, (0, 0, 0), opacity)


# ---------------- Background & Forever medallion ----------------
img = radial((200, 190), 300, (44, 34, 48), (6, 6, 9), power=1.2)
img = glow(img, blur(circle(R + 30), 26), (34, 96, 170), 0.55)

drop_shadow(img, circle(R + 2), dy=6, size=8, opacity=200)
img = glow(img, blur(ring(R + 6, R - 8), 7), (90, 185, 255), 1.0)
put(img, circle(R + 1), (12, 18, 36))
put(img, ring(R + 1, R - 2), vgrad([(0, (255, 238, 176)), (1, (140, 92, 26))], P(CY - R), P(CY + R)))
put(
    img,
    ring(R - 2, R - 15),
    vgrad([(0, (206, 236, 255)), (0.4, (96, 158, 236)), (1, (24, 52, 118))], P(CY - R), P(CY + R)),
)
img = glow(img, blur(ring(R - 4, R - 13), 2), (96, 190, 255), 0.6)

# Golden studs around the medallion ring
dots = Image.new("L", (W, W), 0)
dd = ImageDraw.Draw(dots)
for i in range(16):
    a = math.radians(i * 22.5)
    x, y = CX + (R - 8.5) * math.cos(a), CY + (R - 8.5) * math.sin(a)
    big = 3.8 if i % 4 == 0 else 2.2
    dd.polygon(
        [
            (P(x + big * math.cos(a)), P(y + big * math.sin(a))),
            (P(x - big * 0.6 * math.sin(a)), P(y + big * 0.6 * math.cos(a))),
            (P(x - big * math.cos(a)), P(y - big * math.sin(a))),
            (P(x + big * 0.6 * math.sin(a)), P(y - big * 0.6 * math.cos(a))),
        ],
        fill=255,
    )
put(img, grow(dots, 1), (40, 24, 6))
put(img, dots, vgrad([(0, (255, 240, 180)), (1, (196, 140, 50))], P(CY - R), P(CY + R)))
put(img, ring(R - 15, R - 19), vgrad([(0, (255, 236, 170)), (1, (150, 100, 30))], P(CY - R), P(CY + R)))

# Deep sapphire-violet dungeon vault interior disc
put(img, circle(R - 19), radial((CX, CY - 18), R - 10, (54, 108, 178), (12, 22, 52), power=0.95))
img = glow(img, blur(ring(R - 19, R - 27), 3), (110, 200, 255), 0.72)

# Warm light behind the book, so the crimson stands out from the blue disc
img = glow(img, blur(circle(70, CX, CY), 16), (120, 190, 255), 0.55)


# ---------------- The dungeon tome: a thick crimson book, a barred dungeon gate on its cover ----------------
def poly_mask(pts):
    m = Image.new("L", (W, W), 0)
    ImageDraw.Draw(m).polygon([(P(x), P(y)) for (x, y) in pts], fill=255)
    return m


def box_mask(x0, y0, x1, y1, r=0):
    m = Image.new("L", (W, W), 0)
    ImageDraw.Draw(m).rounded_rectangle((P(x0), P(y0), P(x1), P(y1)), radius=P(r), fill=255)
    return m


def arch_mask(half_w, top, bottom):
    """A round-topped doorway around CX: top is the crown of the arch."""
    return ImageChops.lighter(circle(half_w, GX, top + half_w), box_mask(GX - half_w, top + half_w, GX + half_w, bottom))


GOLD = [(0, (255, 246, 196)), (0.45, (240, 190, 84)), (1, (150, 92, 24))]
L, T, RT, B = CX - 66, CY - 82, CX + 54, CY + 66  # the front cover
DX, DY = 12, 13  # how thick the book is
GX = (L + 17 + RT) / 2  # the middle of the cover, right of the spine

back = box_mask(L + DX, T + DY, RT + DX, B + DY, 7)
front = box_mask(L, T, RT, B, 7)
joint = poly_mask([(L + 3, B - 4), (L + DX + 3, B + DY - 1), (RT + DX - 1, T + DY + 3), (RT - 4, T + 3)])
body = ImageChops.lighter(ImageChops.lighter(back, front), joint)
drop_shadow(img, body, dy=7, size=7, opacity=230)
put(img, grow(body, 3.2), (30, 8, 6))
put(img, back, vgrad([(0, (120, 24, 24)), (1, (62, 10, 12))], P(T), P(B + DY)))

# The pages, seen on the right and along the bottom
pages = ImageChops.lighter(
    poly_mask([(RT - 3, T + 4), (RT + DX - 4, T + DY + 4), (RT + DX - 4, B + DY - 4), (RT - 3, B - 3)]),
    poly_mask([(L + 5, B - 3), (L + DX + 4, B + DY - 4), (RT + DX - 4, B + DY - 4), (RT - 3, B - 3)]),
)
put(img, pages, vgrad([(0, (255, 244, 212)), (1, (206, 172, 116))], P(T), P(B + DY)))
leaf = Image.new("L", (W, W), 0)
ld = ImageDraw.Draw(leaf)
for k in (0.33, 0.66):
    x, y = DX * k, DY * k
    ld.line([(P(L + 5 + x), P(B - 3 + y * 0.8)), (P(RT - 3 + x * 0.8), P(B - 3 + y * 0.8)), (P(RT - 3 + x * 0.8), P(T + 4 + y))],
            fill=255, width=round(P(1.1)))
put(img, ImageChops.multiply(leaf, pages), (128, 90, 46), 190)

# A blue ribbon between the pages, the medallion's colour
ribbon = poly_mask([(CX + 20, B + 6), (CX + 33, B + 6), (CX + 34, B + 33), (CX + 27, B + 26), (CX + 20, B + 33)])
drop_shadow(img, ribbon, dy=2, size=3, opacity=170)
put(img, grow(ribbon, 1.6), (8, 20, 48))
put(img, ribbon, vgrad([(0, (54, 122, 204)), (1, (128, 214, 255))], P(B + 6), P(B + 33)))

# The cover, its spine and the light on its upper edge
put(img, grow(front, 1.6), (44, 8, 8))
put(img, front, vgrad([(0, (222, 58, 46)), (0.45, (170, 30, 30)), (1, (104, 14, 20))], P(T), P(B)))
put(img, ImageChops.subtract(front, ImageChops.offset(front, 0, round(P(1.8)))), (255, 170, 140), 150)
spine = ImageChops.multiply(front, box_mask(L, T, L + 15, B))
put(img, spine, vgrad([(0, (160, 32, 30)), (1, (72, 8, 14))], P(T), P(B)))
put(img, box_mask(L + 15, T, L + 17, B), (58, 6, 10), 220)
for y in (T + 22, CY - 8, B - 22):
    band = box_mask(L - 1.5, y - 5, L + 16, y + 5, 2)
    put(img, grow(band, 1.2), (44, 20, 4))
    put(img, band, vgrad(GOLD, P(y - 5), P(y + 5)))

# Gold corners
for (x, y, sx, sy) in [(RT + 1, T - 1, -1, 1), (RT + 1, B + 1, -1, -1), (L + 18, T - 1, 1, 1), (L + 18, B + 1, 1, -1)]:
    n = 24 if sx < 0 else 17
    corner = poly_mask([(x, y), (x + sx * n, y), (x + sx * n * 0.62, y + sy * n * 0.62 * 0.62), (x + sx * n * 0.38, y + sy * n * 0.62), (x, y + sy * n)])
    put(img, grow(corner, 1.4), (48, 20, 4))
    put(img, corner, vgrad(GOLD, P(min(y, y + sy * n)), P(max(y, y + sy * n))))

# The gate: a golden stone arch, fire light behind, an iron portcullis half way up
GT, GB, GW = T + 25, B - 17, 35
arch = arch_mask(GW, GT, GB)
hole = arch_mask(GW - 9, GT + 9, GB)
put(img, grow(arch, 2.6), (44, 14, 4))
put(img, arch, vgrad(GOLD, P(GT), P(GB)))
seams = Image.new("L", (W, W), 0)
sd = ImageDraw.Draw(seams)
ax, ay = GX, GT + GW
for i in range(7):
    a = math.radians(180 + i * 30)
    sd.line([(P(ax + (GW - 10) * math.cos(a)), P(ay + (GW - 10) * math.sin(a))), (P(ax + GW * math.cos(a)), P(ay + GW * math.sin(a)))],
            fill=255, width=round(P(1.5)))
for y in (ay + 19, ay + 38):
    for sx in (-1, 1):
        sd.line([(P(ax + sx * (GW - 10)), P(y)), (P(ax + sx * GW), P(y))], fill=255, width=round(P(1.5)))
put(img, ImageChops.multiply(seams, arch), (106, 58, 14), 230)
put(img, grow(hole, 1.6), (40, 12, 4))
put(img, hole, radial((GX, GB - 14), 64, (255, 208, 84), (168, 34, 8), power=0.8))
fire = ImageChops.multiply(blur(circle(20, GX, GB - 16), 7), hole)
img = glow(img, fire, (255, 170, 50), 0.45)

bars = Image.new("L", (W, W), 0)
bd = ImageDraw.Draw(bars)
end = GB - 25
for x in (-16.5, -5.5, 5.5, 16.5):
    bd.rectangle((P(GX + x - 2.1), P(GT), P(GX + x + 2.1), P(end)), fill=255)
    bd.polygon([(P(GX + x - 4), P(end - 1)), (P(GX + x + 4), P(end - 1)), (P(GX + x), P(end + 9))], fill=255)
for y in (GT + 26, GT + 43):
    bd.rectangle((P(GX - GW), P(y - 1.9), P(GX + GW), P(y + 1.9)), fill=255)
bars = ImageChops.multiply(bars, hole)
put(img, bars, vgrad([(0, (74, 62, 70)), (1, (30, 20, 26))], P(GT), P(end + 9)))

# The threshold, and the family's blue gem as the keystone
step = box_mask(GX - GW - 4, GB - 4, GX + GW + 4, GB + 4, 1.5)
put(img, grow(step, 1.6), (44, 14, 4))
put(img, step, vgrad(GOLD, P(GB - 4), P(GB + 4)))
KY = GT + 3
for size, fill in ((12, (48, 20, 4)), (10, vgrad(GOLD, P(KY - 10), P(KY + 10))), (6.6, vgrad([(0, (238, 255, 255)), (1, (40, 150, 232))], P(KY - 7), P(KY + 7)))):
    put(img, poly_mask([(GX, KY - size), (GX + size, KY), (GX, KY + size), (GX - size, KY)]), fill)
img = glow(img, blur(circle(5, GX, KY), 4), (120, 220, 255), 0.7)

# Sparks on the disc, as in the family's other logos
spark = Image.new("L", (W, W), 0)
sd = ImageDraw.Draw(spark)
for (x, y, r) in [(124, 176, 1.7), (277, 168, 1.6), (120, 232, 1.4), (281, 236, 1.7)]:
    sd.ellipse((P(x - r), P(y - r), P(x + r), P(y + r)), fill=255)
img = glow(img, blur(spark, 1.8), (200, 240, 255), 1.5)
img = glow(img, spark, (255, 255, 255), 1.0)

emblem = img.copy()

# ---------------- Titles (DUNGEON BOOK / FOREVER) ----------------
TITLE_FONT = "FELIXTI.TTF"
WEIGHT = 1.2
SPACING = 2.5


def title(base, word, baseline, big, small, max_width=376):
    stroke = round(P(WEIGHT))
    while True:
        fb, fs = font(TITLE_FONT, big), font(TITLE_FONT, small)
        width = 0.0
        for i, ch in enumerate(word):
            prev_sp = (i == 0 or word[i - 1] == " ")
            f = fb if prev_sp and ch != " " else fs
            width += f.getlength(ch) + (P(SPACING) if i < len(word) - 1 else 0)
        width += 2 * stroke
        if width <= P(max_width):
            break
        big, small = big * 0.97, small * 0.97
    m = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(m)
    x = (W - width) / 2 + stroke
    for i, ch in enumerate(word):
        prev_sp = (i == 0 or word[i - 1] == " ")
        f = fb if prev_sp and ch != " " else fs
        if ch != " ":
            d.text((x, P(baseline)), ch, font=f, fill=255, anchor="ls", stroke_width=stroke, stroke_fill=255)
        x += f.getlength(ch) + P(SPACING)
    cap_top = P(baseline) + fb.getbbox(word[0], anchor="ls")[1]
    outer = grow(m, 5)
    drop_shadow(base, outer, dy=4, size=4, opacity=230)
    put(base, outer, (26, 14, 4))
    put(base, grow(m, 2.2), vgrad([(0, (255, 226, 140)), (1, (120, 74, 18))], cap_top, P(baseline)))
    fill = vgrad(
        [(0, (255, 252, 226)), (0.42, (250, 214, 110)), (0.55, (214, 156, 52)), (1, (150, 90, 22))],
        cap_top,
        P(baseline),
    )
    put(base, m, fill)
    shine = ImageChops.subtract(m, ImageChops.offset(m, 0, round(P(1.6))))
    put(base, shine, (255, 255, 240), 150)


title(img, "DUNGEON BOOK", 112, 54, 46)
title(img, "FOREVER", 362, 62, 54)

os.makedirs(MEDIA, exist_ok=True)
img.resize((800, 800), Image.LANCZOS).save(os.path.join(MEDIA, "DungeonBookForever_logo.png"), optimize=True)
img.resize((400, 400), Image.LANCZOS).save(os.path.join(MEDIA, "DungeonBookForever_logo-400.png"), optimize=True)


def write_tga(path, image):
    rgba = image.convert("RGBA")
    w, h = rgba.size
    header = bytearray(18)
    header[2] = 2
    header[12:14] = w.to_bytes(2, "little")
    header[14:16] = h.to_bytes(2, "little")
    header[16] = 32
    header[17] = 0x28
    r, g, b, a = rgba.split()
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(bytes(header) + Image.merge("RGBA", (b, g, r, a)).tobytes())


half = R + 16
box = tuple(round(P(v)) for v in (CX - half, CY - half - 4, CX + half, CY + half - 4))
icon = emblem.crop(box).resize((128, 128), Image.LANCZOS)
write_tga(os.path.join(ROOT, "DungeonBookForever", "Media", "Logo.tga"), icon)
icon.resize((256, 256), Image.NEAREST).save(os.path.join(MEDIA, "icon_preview.png"))
print("ok: generated DungeonBookForever logo and Media/Logo.tga")
