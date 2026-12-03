"""Genera le varianti del logo W4U e le icone dell'app a partire da
assets/images/Logo W4U.png.

Uso (dalla radice del progetto):  python tools/branding/genera_icone.py

Produce:
  assets/images/logo_w4u.png       logo completo ritagliato (fondo bianco)
  assets/images/logo_w4u_icon.png  solo l'emblema, angoli trasparenti
  icone launcher Android / iOS / macOS / Windows / web
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "assets/images/Logo W4U.png"

# Geometria dell'emblema dentro il file sorgente (2172x724).
LOGO_BOX = (435, 163, 1731, 555)      # logo completo (emblema + scritta)
EMBLEM_BOX = (435, 163, 855, 555)     # solo emblema (420x392)
EMBLEM_RADIUS = 45
BLUE = (0, 74, 149)                   # blu pieno dell'emblema
SS = 4                                # supersampling delle maschere


def rounded_mask(size, radius, inset=0):
    w, h = size
    m = Image.new("L", (w * SS, h * SS), 0)
    ImageDraw.Draw(m).rounded_rectangle(
        (inset * SS, inset * SS, (w - inset) * SS - 1, (h - inset) * SS - 1),
        radius=radius * SS, fill=255)
    return m.resize((w, h), Image.LANCZOS)


def emblem_flat(src):
    """Emblema senza angoli bianchi: fuori dal rettangolo arrotondato → blu."""
    e = src.crop(EMBLEM_BOX)
    base = Image.new("RGB", e.size, BLUE)
    # Maschera rientrata e sfumata: il bordo dell'emblema (leggermente più
    # scuro del blu pieno) non lascia un riquadro visibile sullo sfondo.
    mask = rounded_mask(e.size, EMBLEM_RADIUS, inset=16)
    base.paste(e, (0, 0), mask.filter(ImageFilter.GaussianBlur(6)))
    return base


def square_icon(flat, size, scale, rounded=False, margin=0.0):
    """Icona quadrata blu con l'emblema centrato (`scale` = larghezza relativa).

    rounded=True → angoli trasparenti (+ margine), per Android legacy / macOS.
    """
    big = 1024
    canvas = Image.new("RGB", (big, big), BLUE)
    w = round(big * scale)
    h = round(w * flat.height / flat.width)
    canvas.paste(flat.resize((w, h), Image.LANCZOS),
                 ((big - w) // 2, (big - h) // 2))
    if not rounded:
        return canvas.resize((size, size), Image.LANCZOS)
    out = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    inset = round(big * margin)
    out.paste(canvas, (0, 0),
              rounded_mask((big, big), round((big - 2 * inset) * 0.22), inset))
    return out.resize((size, size), Image.LANCZOS)


def save(img, rel):
    p = ROOT / rel
    p.parent.mkdir(parents=True, exist_ok=True)
    img.save(p)
    print("scritto", rel)


def main():
    src = Image.open(SRC).convert("RGB")

    # ── Asset usati nell'app ────────────────────────────────────────────────
    logo = src.crop(LOGO_BOX)
    # Fondo quasi-bianco → bianco puro (si fonde con la card bianca).
    logo = logo.point(lambda v: 255 if v > 244 else v)
    save(logo, "assets/images/logo_w4u.png")

    e = src.crop(EMBLEM_BOX).convert("RGBA")
    e.putalpha(rounded_mask(e.size, EMBLEM_RADIUS, inset=2))
    save(e, "assets/images/logo_w4u_icon.png")

    flat = emblem_flat(src)

    # ── Android ─────────────────────────────────────────────────────────────
    res = "android/app/src/main/res"
    for dens, px in (("mdpi", 48), ("hdpi", 72), ("xhdpi", 96),
                     ("xxhdpi", 144), ("xxxhdpi", 192)):
        save(square_icon(flat, px, 0.86, rounded=True, margin=0.04),
             f"{res}/mipmap-{dens}/ic_launcher.png")
        # Primo piano dell'icona adattiva (108dp, zona sicura 66dp).
        save(square_icon(flat, px * 108 // 48, 0.62),
             f"{res}/mipmap-{dens}/ic_launcher_foreground.png")

    # ── iOS (niente trasparenza) ────────────────────────────────────────────
    ios = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    for f in sorted(ios.glob("Icon-App-*.png")):
        px = Image.open(f).size[0]
        save(square_icon(flat, px, 0.86), f.relative_to(ROOT).as_posix())

    # ── macOS ───────────────────────────────────────────────────────────────
    mac = ROOT / "macos/Runner/Assets.xcassets/AppIcon.appiconset"
    for f in sorted(mac.glob("app_icon_*.png")):
        px = Image.open(f).size[0]
        save(square_icon(flat, px, 0.86, rounded=True, margin=0.08),
             f.relative_to(ROOT).as_posix())

    # ── Windows ─────────────────────────────────────────────────────────────
    ico = square_icon(flat, 256, 0.86, rounded=True, margin=0.02)
    p = ROOT / "windows/runner/resources/app_icon.ico"
    ico.save(p, sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64),
                       (128, 128), (256, 256)])
    print("scritto", p.relative_to(ROOT).as_posix())

    # ── Web ─────────────────────────────────────────────────────────────────
    save(square_icon(flat, 32, 0.9, rounded=True), "web/favicon.png")
    for px in (192, 512):
        save(square_icon(flat, px, 0.86, rounded=True),
             f"web/icons/Icon-{px}.png")
        save(square_icon(flat, px, 0.66), f"web/icons/Icon-maskable-{px}.png")


if __name__ == "__main__":
    main()
