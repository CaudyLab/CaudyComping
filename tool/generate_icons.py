"""Génère les icônes de l'app (iOS + Android) dans le style de la référence.

Illustration plate : scène de camping (tente, sapins, feu, lac) avec une
palette sauge / teal / brun chaud. Le rendu est fait en supersampling x4 puis
réduit, pour des bords propres à toutes les tailles.

Usage : python tool/generate_icons.py
"""

from __future__ import annotations

import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
S = 4  # supersampling
SIZE = 1024
W = SIZE * S

CREAM = (243, 234, 216, 255)
CREAM_LIGHT = (250, 245, 234, 255)
CHARCOAL = (58, 69, 75, 255)
SAGE_LIGHT = (199, 214, 158, 255)
SAGE_MID = (163, 201, 156, 255)
SAGE_DEEP = (126, 158, 106, 255)
SAGE_DARK = (94, 124, 82, 255)
TEAL = (130, 157, 157, 255)
TEAL_LIGHT = (160, 205, 220, 255)
TEAL_DEEP = (110, 158, 172, 255)
SAND = (192, 153, 119, 255)
SAND_LIGHT = (211, 177, 137, 255)
BROWN = (138, 106, 78, 255)
BROWN_DARK = (104, 78, 57, 255)
ORANGE = (225, 130, 57, 255)
ORANGE_LIGHT = (242, 166, 79, 255)
AMBER = (249, 212, 138, 255)
FLAME_CORE = (255, 243, 214, 255)


def sc(value: float) -> int:
    return int(round(value * S))


def band(draw: ImageDraw.ImageDraw, top: float, amp: float, freq: float,
         phase: float, color, bottom: float = 1100) -> None:
    """Bande horizontale à bord supérieur ondulé (collines, lac, sable)."""
    points = [(sc(-10), sc(bottom))]
    for x in range(-10, SIZE + 18, 6):
        y = top + amp * math.sin(freq * 2 * math.pi * x / SIZE + phase)
        points.append((sc(x), sc(y)))
    points.append((sc(SIZE + 10), sc(bottom)))
    draw.polygon(points, fill=color)


def half_ellipse(draw: ImageDraw.ImageDraw, cx: float, base: float,
                 rx: float, ry: float, fill, outline=None,
                 outline_width: float = 0) -> None:
    points = []
    steps = 160
    for i in range(steps + 1):
        t = math.pi - math.pi * i / steps
        points.append((sc(cx + rx * math.cos(t)),
                       sc(base - ry * math.sin(t))))
    draw.polygon(points, fill=fill)
    if outline and outline_width > 0:
        draw.line(points + [points[0]], fill=outline,
                  width=sc(outline_width), joint="curve")


def pine(draw: ImageDraw.ImageDraw, cx: float, base: float, width: float,
         height: float, light: bool = True) -> None:
    """Sapin stylisé en nuages empilés, dans l'esprit de la référence."""
    trunk_w = width * 0.16
    trunk_h = height * 0.2
    draw.rounded_rectangle(
        [sc(cx - trunk_w / 2), sc(base - trunk_h),
         sc(cx + trunk_w / 2), sc(base + 6)],
        radius=sc(trunk_w / 2), fill=BROWN,
    )

    body = SAGE_LIGHT if light else SAGE_MID
    edge = SAGE_MID if light else SAGE_DEEP
    foliage_h = height - trunk_h
    foliage_top = base - trunk_h - foliage_h
    tiers = [
        (0.00, 0.50, 0.46),
        (0.22, 0.74, 0.68),
        (0.44, 1.00, 0.90),
    ]
    for top_ratio, bottom_ratio, width_ratio in tiers:
        top = foliage_top + foliage_h * top_ratio
        bottom = foliage_top + foliage_h * bottom_ratio
        half_w = width * width_ratio / 2
        draw.ellipse([sc(cx - half_w), sc(top),
                      sc(cx + half_w), sc(bottom)], fill=body)
        draw.arc([sc(cx - half_w), sc(top),
                  sc(cx + half_w), sc(bottom)],
                 200, 340, fill=edge, width=sc(3))

    # Reflet doux sur la partie gauche du feuillage.
    draw.ellipse([sc(cx - width * 0.26), sc(base - height * 0.66),
                  sc(cx - width * 0.02), sc(base - height * 0.38)],
                 fill=(255, 255, 255, 26))


def tree_shadow(draw: ImageDraw.ImageDraw, cx: float, base: float,
                width: float) -> None:
    draw.ellipse([sc(cx - width * 0.52), sc(base - 18),
                  sc(cx + width * 0.52), sc(base + 26)],
                 fill=(58, 69, 75, 32))


def build_scene(opaque: bool = True) -> Image.Image:
    img = Image.new("RGBA", (W, W), CREAM if opaque else (0, 0, 0, 0))
    draw = ImageDraw.Draw(img, "RGBA")

    if opaque:
        # Dégradé crème très doux.
        for y in range(W):
            t = y / (W - 1)
            r = int(248 - 14 * t)
            g = int(242 - 12 * t)
            b = int(228 - 10 * t)
            draw.line([(0, y), (W, y)], fill=(r, g, b, 255))

    # Soleil doux et collines lointaines.
    draw.ellipse([sc(676), sc(78), sc(904), sc(306)],
                 fill=(242, 201, 127, 70))
    draw.ellipse([sc(716), sc(118), sc(864), sc(266)],
                 fill=(240, 197, 121, 235))

    # Oiseaux au loin.
    for bx, by, bs in ((214, 158, 22), (292, 124, 15), (348, 178, 12)):
        draw.line(
            [(sc(bx - bs), sc(by)),
             (sc(bx - bs / 2), sc(by - bs * 0.7)),
             (sc(bx), sc(by)),
             (sc(bx + bs / 2), sc(by - bs * 0.7)),
             (sc(bx + bs), sc(by))],
            fill=(58, 69, 75, 150), width=sc(2.4), joint="curve",
        )

    band(draw, 286, 24, 1.5, 0.9, (222, 233, 197, 255), bottom=420)

    # Collines / canopée.
    band(draw, 336, 26, 1.4, 0.4, SAGE_LIGHT)
    band(draw, 430, 30, 1.1, 2.1, SAGE_MID)
    band(draw, 520, 18, 1.8, 4.2, SAGE_DEEP, bottom=720)

    # Lac turquoise derrière la scène.
    band(draw, 590, 14, 1.6, 1.1, TEAL_LIGHT, bottom=800)
    band(draw, 618, 10, 2.2, 3.4, TEAL_DEEP, bottom=792)

    # Sol sableux.
    band(draw, 700, 16, 1.3, 0.7, SAND)
    band(draw, 772, 10, 1.9, 2.6, SAND_LIGHT, bottom=1010)

    # Petits cailloux et touffes d'herbe sur le sable.
    random.seed(7)
    for _ in range(26):
        x = random.uniform(40, 985)
        y = random.uniform(840, 985)
        radius = random.uniform(2.5, 5.0)
        draw.ellipse([sc(x - radius), sc(y - radius * 0.6),
                      sc(x + radius), sc(y + radius * 0.6)],
                     fill=(150, 116, 84, 120))
    for _ in range(12):
        x = random.uniform(30, 990)
        y = random.uniform(760, 800)
        draw.arc([sc(x - 14), sc(y - 10), sc(x + 14), sc(y + 10)],
                 200, 340, fill=SAGE_DEEP, width=sc(3))

    # Sapins.
    tree_shadow(draw, 168, 790, 270)
    pine(draw, 168, 790, 270, 360)
    tree_shadow(draw, 850, 780, 240)
    pine(draw, 850, 780, 240, 310, light=False)
    tree_shadow(draw, 696, 716, 145)
    pine(draw, 696, 716, 145, 185)

    # Ombre portée de la tente.
    draw.ellipse([sc(310), sc(772), sc(714), sc(852)],
                 fill=(58, 69, 75, 45))

    # Tente : demi-ellipse crème, porte orange.
    tent_cx, tent_base, tent_rx, tent_ry = 512, 800, 185, 330
    half_ellipse(draw, tent_cx, tent_base, tent_rx, tent_ry, CREAM_LIGHT)
    # Légère ombre sur le flanc droit.
    right = []
    steps = 80
    for i in range(steps + 1):
        t = math.pi / 2 - (math.pi / 2) * i / steps
        right.append((sc(tent_cx + tent_rx * math.cos(t)),
                      sc(tent_base - tent_ry * math.sin(t))))
    right.append((sc(tent_cx + tent_rx), sc(tent_base)))
    right.append((sc(tent_cx + 20), sc(tent_base)))
    draw.polygon(right, fill=(226, 214, 193, 255))

    # Porte.
    door = []
    for i in range(61):
        t = math.pi - math.pi * i / 60
        door.append((sc(tent_cx + 66 * math.cos(t)),
                     sc(tent_base - 160 * math.sin(t))))
    draw.polygon(door, fill=ORANGE)
    inner = []
    for i in range(41):
        t = math.pi - math.pi * i / 40
        inner.append((sc(tent_cx + 37 * math.cos(t)),
                      sc(tent_base - 92 * math.sin(t))))
    draw.polygon(inner, fill=(201, 106, 43, 255))

    # Mât et fanion.
    draw.line([(sc(tent_cx), sc(tent_base - tent_ry)),
               (sc(tent_cx), sc(tent_base - tent_ry - 68))],
              fill=CHARCOAL, width=sc(6))
    draw.polygon([(sc(tent_cx + 4), sc(tent_base - tent_ry - 68)),
                  (sc(tent_cx + 78), sc(tent_base - tent_ry - 46)),
                  (sc(tent_cx + 4), sc(tent_base - tent_ry - 24))],
                 fill=ORANGE)

    # Contour de la tente et couture (arrêtée au-dessus de la porte).
    outline = []
    steps = 160
    for i in range(steps + 1):
        t = math.pi - math.pi * i / steps
        outline.append((sc(tent_cx + tent_rx * math.cos(t)),
                        sc(tent_base - tent_ry * math.sin(t))))
    draw.line(outline, fill=CHARCOAL, width=sc(9), joint="curve")
    draw.line([(sc(tent_cx), sc(tent_base - tent_ry + 6)),
               (sc(tent_cx), sc(tent_base - 168))],
              fill=(198, 184, 158, 255), width=sc(4))

    # Haubans et piquets.
    for sx, sy, px in (
        (tent_cx - tent_rx * 0.72, tent_base - tent_ry * 0.72, 276),
        (tent_cx + tent_rx * 0.72, tent_base - tent_ry * 0.72, 748),
    ):
        draw.line([(sc(sx), sc(sy)), (sc(px), sc(846))],
                  fill=(120, 100, 76, 220), width=sc(3))
        draw.line([(sc(px - 8), sc(837)), (sc(px), sc(850)),
                   (sc(px + 8), sc(837))],
                  fill=CHARCOAL, width=sc(4))

    # Feu de camp.
    fx, fy = 226, 856
    draw.ellipse([sc(fx - 108), sc(fy - 96), sc(fx + 108), sc(fy + 24)],
                 fill=(249, 170, 92, 46))
    # Pierres.
    for angle in range(0, 360, 45):
        rad = math.radians(angle)
        px = fx + 84 * math.cos(rad)
        py = fy + 18 + 26 * math.sin(rad)
        draw.ellipse([sc(px - 14), sc(py - 9), sc(px + 14), sc(py + 9)],
                     fill=TEAL)
        draw.ellipse([sc(px - 10), sc(py - 6), sc(px + 10), sc(py + 5)],
                     fill=(160, 190, 196, 255))
    # Bûches.
    draw.line([(sc(fx - 52), sc(fy + 26)), (sc(fx + 54), sc(fy + 2))],
              fill=BROWN_DARK, width=sc(24))
    draw.line([(sc(fx - 46), sc(fy + 2)), (sc(fx + 50), sc(fy + 30))],
              fill=BROWN, width=sc(22))
    # Flammes.
    def flame(half_w: float, height: float, fill) -> None:
        pts = []
        for i in range(41):
            t = math.pi - math.pi * i / 40
            pts.append((sc(fx + half_w * math.cos(t) * (1 - 0.15 * math.sin(t))),
                        sc(fy + 12 - height * math.sin(t) * (0.55 + 0.45 * math.sin(t)))))
        draw.polygon(pts, fill=fill)
    flame(46, 128, ORANGE)
    flame(31, 92, ORANGE_LIGHT)
    flame(17, 58, AMBER)
    flame(8, 32, FLAME_CORE)

    # Petits buissons aux coins.
    for bx, by, bw in ((64, 940, 92), (958, 930, 78), (920, 690, 54)):
        draw.ellipse([sc(bx - bw / 2), sc(by - bw * 0.28),
                      sc(bx + bw / 2), sc(by + bw * 0.34)],
                     fill=SAGE_MID)
        draw.ellipse([sc(bx - bw * 0.30), sc(by - bw * 0.34),
                      sc(bx + bw * 0.18), sc(by + bw * 0.02)],
                     fill=SAGE_LIGHT)

    return img


def finish(img: Image.Image, opaque: bool = True) -> Image.Image:
    small = img.resize((SIZE, SIZE), Image.LANCZOS)

    # Grain très léger pour l'aspect illustré.
    rng = random.Random(11)
    pixels = small.load()
    for _ in range(26000):
        x = rng.randrange(SIZE)
        y = rng.randrange(SIZE)
        r, g, b, a = pixels[x, y]
        delta = rng.randint(-6, 6)
        pixels[x, y] = (
            max(0, min(255, r + delta)),
            max(0, min(255, g + delta)),
            max(0, min(255, b + delta)),
            a,
        )

    if not opaque:
        return small

    # Vignette douce sur les bords.
    mask = Image.new("L", (SIZE, SIZE), 0)
    md = ImageDraw.Draw(mask)
    md.ellipse([-SIZE * 0.25, -SIZE * 0.2, SIZE * 1.25, SIZE * 1.15],
               fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(90))
    vignette = Image.new("RGBA", (SIZE, SIZE), (40, 50, 40, 255))
    vignette.putalpha(Image.eval(mask, lambda v: int((255 - v) * 0.18)))
    small = Image.alpha_composite(small, vignette)
    return small


def save_resized(master: Image.Image, size: int, path: str) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    icon = master.resize((size, size), Image.LANCZOS).convert("RGB")
    icon.save(path, optimize=True)


IOS = {
    "Icon-App-20x20@1x.png": 20,
    "Icon-App-20x20@2x.png": 40,
    "Icon-App-20x20@3x.png": 60,
    "Icon-App-29x29@1x.png": 29,
    "Icon-App-29x29@2x.png": 58,
    "Icon-App-29x29@3x.png": 87,
    "Icon-App-40x40@1x.png": 40,
    "Icon-App-40x40@2x.png": 80,
    "Icon-App-40x40@3x.png": 120,
    "Icon-App-60x60@2x.png": 120,
    "Icon-App-60x60@3x.png": 180,
    "Icon-App-76x76@1x.png": 76,
    "Icon-App-76x76@2x.png": 152,
    "Icon-App-83.5x83.5@2x.png": 167,
    "Icon-App-1024x1024@1x.png": 1024,
}

ANDROID = {
    "mipmap-mdpi/ic_launcher.png": 48,
    "mipmap-hdpi/ic_launcher.png": 72,
    "mipmap-xhdpi/ic_launcher.png": 96,
    "mipmap-xxhdpi/ic_launcher.png": 144,
    "mipmap-xxxhdpi/ic_launcher.png": 192,
}


def main() -> None:
    master = finish(build_scene(opaque=True), opaque=True)
    master_path = os.path.join(ROOT, "assets", "icon", "app_icon.png")
    os.makedirs(os.path.dirname(master_path), exist_ok=True)
    master.convert("RGB").save(master_path, optimize=True)

    ios_dir = os.path.join(
        ROOT, "ios", "Runner", "Assets.xcassets", "AppIcon.appiconset"
    )
    for name, size in IOS.items():
        save_resized(master, size, os.path.join(ios_dir, name))

    android_dir = os.path.join(ROOT, "android", "app", "src", "main", "res")
    for rel, size in ANDROID.items():
        save_resized(master, size, os.path.join(android_dir, rel))

    print("Icônes générées :", master_path)


if __name__ == "__main__":
    main()
