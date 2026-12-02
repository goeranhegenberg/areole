"""Areole-App-Icon: Kaktus-Areole (Polster) mit strahlenförmigen Stacheln,
deren Spitzen kleine Knoten tragen - ein Mindmap-Knoten mit Ästen.

    python tool/icon/make_icon.py variants   # Varianten-Übersicht nach build/icon/
    python tool/icon/make_icon.py <variante> # alle Icon-Dateien erzeugen (z. B. ink)
    python tool/icon/make_icon.py monochrome # nur Android-Monochrom-Ebene (Designsymbole)
    python tool/icon/make_icon.py linux <ziel> [name]  # hicolor-Baum für Linux-Pakete
    python tool/icon/make_icon.py macos      # AppIcon.appiconset (Apple-Raster 824/1024)

Benötigt Pillow (pip install pillow). Zeichnet überabgetastet; jede
Icon-Größe wird einzeln gezeichnet (kleine Größen vereinfacht).
"""
import math
import os
import sys

from PIL import Image, ImageDraw

SIGNAL = (0x00, 0x9F, 0xE3, 255)
INK = (0x10, 0x18, 0x20, 255)
WHITE = (255, 255, 255, 255)
LINE = (0xE3, 0xE7, 0xEA, 255)
ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), '..', '..'))

# Stacheln: Winkel (Grad, 0 = rechts, im Uhrzeigersinn) und relative Länge.
SPINES_7 = [(-90, 1.0), (-38, 0.86), (8, 0.96), (55, 0.8), (125, 0.9),
            (172, 0.84), (-140, 0.92)]
SPINES_5 = [(-90, 1.0), (-18, 0.9), (54, 0.86), (126, 0.94), (198, 0.88)]

VARIANTS = {
    # Hintergrund, Polster, Stachel, Knoten, Glanzpunkt
    'ink': (INK, SIGNAL, WHITE, SIGNAL, True),
    'signal': (SIGNAL, INK, WHITE, WHITE, False),
    'light': (WHITE, SIGNAL, INK, SIGNAL, True),
    'free': (None, SIGNAL, INK, SIGNAL, True),
}


def _motif(d, c, area, small, cushion, spine, tip, ring, highlight):
    spines = SPINES_5 if small else SPINES_7
    cushion_r = area * (0.40 if small else 0.32)
    spine_w = area * (0.15 if small else 0.085)
    tip_r = 0.0 if small else area * 0.105
    for ang, length in spines:
        a = math.radians(ang)
        dx, dy = math.cos(a), math.sin(a)
        x0, y0 = c + dx * cushion_r * 0.6, c + dy * cushion_r * 0.6
        end = area * length - tip_r * 0.9
        x1, y1 = c + dx * end, c + dy * end
        if small:
            d.line([x0, y0, x1, y1], fill=spine, width=int(spine_w))
            r = spine_w / 2
            d.ellipse([x1 - r, y1 - r, x1 + r, y1 + r], fill=spine)
        else:
            nx, ny = -dy, dx
            w0, w1 = spine_w * 0.75, spine_w * 0.42
            d.polygon([(x0 + nx * w0, y0 + ny * w0), (x1 + nx * w1, y1 + ny * w1),
                       (x1 - nx * w1, y1 - ny * w1), (x0 - nx * w0, y0 - ny * w0)],
                      fill=spine)
            d.ellipse([x1 - w1, y1 - w1, x1 + w1, y1 + w1], fill=spine)
            tx, ty = c + dx * area * length, c + dy * area * length
            d.ellipse([tx - tip_r, ty - tip_r, tx + tip_r, ty + tip_r], fill=tip)
    if ring is not None:
        rr = cushion_r * 1.12
        d.ellipse([c - rr, c - rr, c + rr, c + rr], fill=ring)
    d.ellipse([c - cushion_r, c - cushion_r, c + cushion_r, c + cushion_r], fill=cushion)
    if highlight and not small:
        hr = cushion_r * 0.28
        hx, hy = c - cushion_r * 0.3, c - cushion_r * 0.3
        # Deckend gemischt - Pillow überschreibt Pixel statt zu überblenden.
        glow = tuple(round(a + (255 - a) * 0.55) for a in cushion[:3]) + (255,)
        d.ellipse([hx - hr, hy - hr, hx + hr, hy + hr], fill=glow)


def draw_icon(size, variant, ss=16, small=None):
    """Icon in [size] px. [small]: vereinfachte Form (5 dicke Stacheln) für ≤ 24 px."""
    if small is None:
        small = size <= 24
    S = size * ss
    img = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    c = S / 2
    bg, cushion, spine, tip, highlight = VARIANTS[variant]
    if bg is not None:
        inset = S * (0.02 if small else 0.04)
        radius = S * 0.22
        d.rounded_rectangle([inset, inset, S - inset, S - inset], radius=radius, fill=bg)
        if variant == 'light':
            d.rounded_rectangle([inset, inset, S - inset, S - inset], radius=radius,
                                outline=LINE, width=max(ss, int(S * 0.012)))
        area = (S - 2 * inset) / 2 * (0.86 if small else 0.80)
    else:
        area = S / 2 * 0.97
    _motif(d, c, area, small, cushion, spine, tip, bg, highlight)
    return img.resize((size, size), Image.LANCZOS)


def foreground(size, ss=8):
    """Nur das Motiv (weiße Stacheln, blaue Knoten) für Ink-Hintergründe."""
    S = size * ss
    img = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    _motif(ImageDraw.Draw(img), S / 2, S / 2 * 0.97, False, SIGNAL, WHITE, SIGNAL, INK, True)
    return img.resize((size, size), Image.LANCZOS)


def monochrome(size, ss=8):
    """Einfarbige Ebene für Android-13-Designsymbole: Android färbt sie ein.
    Polster, Stacheln und Knoten deckend, der Ring um das Polster ist frei
    (sonst verschmelzen Polster und Stachelansätze zu einem Fleck)."""
    # Gleicher Maßstab wie foreground(), aber Fläche 14 % größer, damit die
    # Knoten an den langen Stacheln nicht am Bildrand abgeschnitten werden.
    out = round(size * 1.14)
    S = out * ss
    img = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    clear = (0, 0, 0, 0)  # Pillow überschreibt Pixel -> echte Aussparung
    _motif(ImageDraw.Draw(img), S / 2, size * ss / 2 * 0.97, False, WHITE, WHITE, WHITE, clear, False)
    return img.resize((out, out), Image.LANCZOS)


ADAPTIVE_XML = ('<?xml version="1.0" encoding="utf-8"?>\n'
                '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
                '    <background android:drawable="@color/ic_launcher_background"/>\n'
                '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
                '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>\n'
                '</adaptive-icon>\n')
DENSITIES = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}


def write_monochrome():
    """Nur die Monochrom-Ebene (+ ic_launcher.xml) schreiben, übrige Icons bleiben."""
    res = os.path.join(ROOT, 'android', 'app', 'src', 'main', 'res')
    for k, f in DENSITIES.items():
        layer_size = int(108 * f)
        layer = Image.new('RGBA', (layer_size, layer_size), (0, 0, 0, 0))
        fg = monochrome(int(62 * f))  # gleiche Lage wie der Vordergrund
        layer.alpha_composite(fg, ((layer_size - fg.width) // 2, (layer_size - fg.height) // 2))
        layer.save(os.path.join(res, f'mipmap-{k}', 'ic_launcher_monochrome.png'))
    v26 = os.path.join(res, 'mipmap-anydpi-v26')
    os.makedirs(v26, exist_ok=True)
    with open(os.path.join(v26, 'ic_launcher.xml'), 'w', encoding='utf-8', newline='\n') as fh:
        fh.write(ADAPTIVE_XML)


def contact_sheet(out):
    variants = list(VARIANTS)
    sizes = [256, 64, 48, 32, 24, 16]
    pad = 24
    W = sum(sizes) + pad * (len(sizes) + 1)
    rows = [(v, bgc) for bgc in [(255, 255, 255, 255), (0x20, 0x20, 0x20, 255)] for v in variants]
    H = len(rows) * (256 + pad) + pad
    sheet = Image.new('RGBA', (W, H), (240, 240, 240, 255))
    y = pad
    for v, bgc in rows:
        x = pad
        ImageDraw.Draw(sheet).rectangle([0, y - pad // 2, W, y + 256 + pad // 2], fill=bgc)
        for s in sizes:
            sheet.alpha_composite(draw_icon(s, v), (x, y + (256 - s) // 2))
            x += s + pad
        y += 256 + pad
    sheet.save(out)
    zoom = Image.new('RGBA', (len(variants) * 144 + 16, 304), (200, 200, 200, 255))
    for i, v in enumerate(variants):
        zoom.alpha_composite(draw_icon(16, v).resize((128, 128), Image.NEAREST), (16 + i * 144, 16))
        zoom.alpha_composite(draw_icon(32, v).resize((128, 128), Image.NEAREST), (16 + i * 144, 160))
    zoom.save(out.replace('.png', '_zoom.png'))


def write_all(variant):
    icon_dir = os.path.join(ROOT, 'assets', 'icon')
    os.makedirs(icon_dir, exist_ok=True)
    draw_icon(1024, variant, ss=4).save(os.path.join(icon_dir, 'areole_icon_1024.png'))
    draw_icon(256, variant).save(os.path.join(icon_dir, 'areole_icon_256.png'))
    # Windows: .ico mit allen Größen, jede einzeln gezeichnet.
    ico_sizes = [16, 24, 32, 48, 64, 128, 256]
    imgs = {s: draw_icon(s, variant) for s in ico_sizes}
    ico = os.path.join(ROOT, 'windows', 'runner', 'resources', 'app_icon.ico')
    imgs[256].save(ico, format='ICO', sizes=[(s, s) for s in ico_sizes],
                   append_images=[imgs[s] for s in ico_sizes if s != 256])
    # Web
    draw_icon(32, variant).save(os.path.join(ROOT, 'web', 'favicon.png'))
    for s in (192, 512):
        draw_icon(s, variant, ss=8).save(os.path.join(ROOT, 'web', 'icons', f'Icon-{s}.png'))
        m = Image.new('RGBA', (s, s), INK)
        fg = foreground(int(s * 0.62))  # maskierbar: sichere Zone 80 %, Motiv kleiner
        m.alpha_composite(fg, ((s - fg.width) // 2, (s - fg.height) // 2))
        m.save(os.path.join(ROOT, 'web', 'icons', f'Icon-maskable-{s}.png'))
    # Android: klassische Launcher-Icons + adaptive Vordergrund-Ebene.
    res = os.path.join(ROOT, 'android', 'app', 'src', 'main', 'res')
    for k, f in {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}.items():
        dd = os.path.join(res, f'mipmap-{k}')
        os.makedirs(dd, exist_ok=True)
        draw_icon(int(48 * f), variant, ss=8, small=False).save(os.path.join(dd, 'ic_launcher.png'))
        layer_size = int(108 * f)
        layer = Image.new('RGBA', (layer_size, layer_size), (0, 0, 0, 0))
        fg = foreground(int(62 * f))  # innerhalb der sicheren Zone (66 dp)
        layer.alpha_composite(fg, ((layer_size - fg.width) // 2, (layer_size - fg.height) // 2))
        layer.save(os.path.join(dd, 'ic_launcher_foreground.png'))
    write_monochrome()
    with open(os.path.join(res, 'values', 'ic_launcher_background.xml'), 'w',
              encoding='utf-8', newline='\n') as fh:
        fh.write('<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
                 '    <color name="ic_launcher_background">#101820</color>\n</resources>\n')
    print('Icons geschrieben:', variant)


# Linux: Icon-Thema hicolor (.deb, tar.gz, Snap); jede Größe einzeln gezeichnet.
LINUX_SIZES = (16, 24, 32, 48, 64, 128, 256, 512)


def write_linux(dest, name='com.intsode.areole', variant='ink'):
    for s in LINUX_SIZES:
        d = os.path.join(dest, 'hicolor', f'{s}x{s}', 'apps')
        os.makedirs(d, exist_ok=True)
        draw_icon(s, variant, ss=8 if s > 256 else 16).save(os.path.join(d, f'{name}.png'))
    print('Linux-Icons geschrieben:', dest)


# macOS: Icon-Raster von Apple (Fläche 824 von 1024 px, Rest transparent mit
# leichtem Schatten), sonst wirkt das Icon im Dock größer als alle anderen.
MACOS_SIZES = (16, 32, 64, 128, 256, 512, 1024)


def write_macos(variant='ink'):
    from PIL import ImageFilter
    dest = os.path.join(ROOT, 'macos', 'Runner', 'Assets.xcassets', 'AppIcon.appiconset')
    for s in MACOS_SIZES:
        # draw_icon lässt selbst 4 % Rand: Zeichengröße so wählen, dass die
        # Fläche 824/1024 der Kachel füllt.
        inner = round(s * (824 / 1024) / 0.92)
        body = draw_icon(inner, variant, ss=4 if s > 256 else 16, small=s <= 16)
        tile = Image.new('RGBA', (s, s), (0, 0, 0, 0))
        off = ((s - inner) // 2, (s - inner) // 2)
        if s >= 64:
            shadow = Image.new('RGBA', (s, s), (0, 0, 0, 0))
            shadow.paste((0, 0, 0, 90), (off[0], off[1] + max(1, s // 100)), body.getchannel('A'))
            tile.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(s / 90)))
        tile.alpha_composite(body, off)
        tile.save(os.path.join(dest, f'app_icon_{s}.png'))
    print('macOS-Icons geschrieben:', dest)


if __name__ == '__main__':
    arg = sys.argv[1] if len(sys.argv) > 1 else 'variants'
    if arg == 'linux':
        write_linux(sys.argv[2], *sys.argv[3:4])
    elif arg == 'macos':
        write_macos()
    elif arg == 'variants':
        out = os.path.join(ROOT, 'build', 'icon')
        os.makedirs(out, exist_ok=True)
        contact_sheet(os.path.join(out, 'varianten.png'))
        print(out)
    elif arg == 'monochrome':
        write_monochrome()
        print('Monochrom-Ebene geschrieben')
    else:
        write_all(arg)
