"""Montage: Referenz-Export neben Areole-Render (gleicher Maßstab, 200 %).

Eingaben: build/ref_render/<name>.png (tool/ref_render.ps1 -Zoom 2) und
build/shots/areole_ref/<name>.png (test/shots/optik_vergleich_test.dart).
Ausgabe: build/shots/optik_vergleich_<name>.png mit drei Feldern:
Referenz | Areole | Überlagerung (Referenz rot, Areole blau – wo beide
gleich zeichnen, wird es dunkel/grau).

  python tool/optik_vergleich.py [name ...]
"""
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFont, ImageOps

Image.MAX_IMAGE_PIXELS = None
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REF = os.path.join(ROOT, 'build', 'ref_render')
AR = os.path.join(ROOT, 'build', 'shots', 'areole_ref')
OUT = os.path.join(ROOT, 'build', 'shots')


def content(im):
    """Auf den gezeichneten Inhalt zuschneiden (weißer Rand weg)."""
    rgb = im.convert('RGB')
    bg = Image.new('RGB', rgb.size, (255, 255, 255))
    diff = ImageChops.difference(rgb, bg).convert('L').point(lambda v: 255 if v > 24 else 0)
    box = diff.getbbox()
    return rgb.crop(box) if box else rgb


def anchor(im):
    """Mitte des Hauptthemas (Fläche in dessen Füllfarbe #F4F4F4)."""
    rgb = im.convert('RGB')
    small = rgb.resize((rgb.width // 4, rgb.height // 4), Image.NEAREST)
    px = small.load()
    xs, ys = [], []
    for y in range(small.height):
        for x in range(small.width):
            r, g, b = px[x, y]
            if abs(r - 244) <= 2 and abs(g - 244) <= 2 and abs(b - 244) <= 2:
                xs.append(x)
                ys.append(y)
    if not xs:
        return (im.width // 2, im.height // 2)
    xs.sort()
    ys.sort()
    return (xs[len(xs) // 2] * 4, ys[len(ys) // 2] * 4)


def overlay(a, b):
    """Überlagert, ausgerichtet an der Mitte des Hauptthemas."""
    (ax, ay), (bx, by) = anchor(a), anchor(b)
    ox, oy = max(ax, bx), max(ay, by)
    w = ox + max(a.width - ax, b.width - bx)
    h = oy + max(a.height - ay, b.height - by)
    ca = Image.new('L', (w, h), 255)
    ca.paste(ImageOps.grayscale(a), (ox - ax, oy - ay))
    cb = Image.new('L', (w, h), 255)
    cb.paste(ImageOps.grayscale(b), (ox - bx, oy - by))
    # Referenz → rot, Areole → blau/türkis.
    return Image.merge('RGB', (cb, ca, ca))


def crops(name, regions):
    """Ausschnitte (x, y, w, h relativ zur Hauptthema-Mitte) nebeneinander."""
    ref = content(Image.open(os.path.join(REF, name + '.png')))
    ar = content(Image.open(os.path.join(AR, name + '.png')))
    (ax, ay), (bx, by) = anchor(ref), anchor(ar)
    rows = []
    for (x, y, w, h) in regions:
        a = ref.crop((ax + x, ay + y, ax + x + w, ay + y + h))
        b = ar.crop((bx + x, by + y, bx + x + w, by + y + h))
        row = Image.new('RGB', (w * 2 + 12, h), (255, 0, 255))
        row.paste(a, (0, 0))
        row.paste(b, (w + 12, 0))
        rows.append(row)
    H = sum(r.height for r in rows) + 12 * (len(rows) - 1)
    W = max(r.width for r in rows)
    out = Image.new('RGB', (W, H), (255, 0, 255))
    y = 0
    for r in rows:
        out.paste(r, (0, y))
        y += r.height + 12
    path = os.path.join(OUT, 'optik_detail_%s.png' % name.replace(' ', '_'))
    out.save(path)
    print(path)


def montage(name):
    ref = content(Image.open(os.path.join(REF, name + '.png')))
    ar = content(Image.open(os.path.join(AR, name + '.png')))
    ov = overlay(ref, ar)
    pad, head = 24, 44
    w = ref.width + ar.width + ov.width + pad * 4
    h = max(ref.height, ar.height, ov.height) + head + pad
    canvas = Image.new('RGB', (w, h), (255, 255, 255))
    d = ImageDraw.Draw(canvas)
    try:
        font = ImageFont.truetype('segoeui.ttf', 26)
    except OSError:
        font = ImageFont.load_default()
    x = pad
    for label, im in (('Referenz 17', ref), ('Areole', ar),
                      ('Überlagerung: Referenz rot, Areole blau', ov)):
        d.text((x, 8), label, fill=(16, 24, 32), font=font)
        canvas.paste(im, (x, head))
        d.rectangle([x - 1, head - 1, x + im.width, head + im.height],
                    outline=(200, 200, 200))
        x += im.width + pad
    out = os.path.join(OUT, 'optik_vergleich_%s.png' % name.replace(' ', '_'))
    canvas.save(out)
    print(out, ref.size, ar.size)


if __name__ == '__main__':
    if len(sys.argv) > 2 and sys.argv[1] == '--crop':
        # --crop <name> x,y,w,h [x,y,w,h ...]
        crops(sys.argv[2], [tuple(int(v) for v in r.split(','))
                            for r in sys.argv[3:]])
        sys.exit(0)
    names = sys.argv[1:] or sorted(
        f[:-4] for f in os.listdir(AR) if f.endswith('.png')
        and os.path.exists(os.path.join(REF, f)))
    for n in names:
        montage(n)
