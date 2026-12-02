"""Gezoomte Ausschnitt-Vergleiche Referenz | Areole (Linien, Umrandungen,
Verbindungen zwischen den Zweigen).

Eingaben (beide gleicher Zoom, z. B. 4 = 400 %):
  build/ref_zoom/<zoom>/<name>.png         Render-Skript der Referenz in tool/
                                           (-Zoom <zoom>)
  build/shots/zoom_linien/areole_<tag>_<zoom>/<name>.png
                                           test/shots/zoom_linien_test.dart
Ausgabe: build/shots/zoom_linien/<prefix>_<name>_<n>.png – je Ausschnitt
Referenz links, Areole rechts (bzw. mehrere Areole-Stände nebeneinander).

Ausschnitte in Map-Einheiten (px bei 100 %) ab der Mitte des Hauptthemas:
  python tool/zoom_vergleich.py --zoom 4 --tags vorher[,nachher] \
      --prefix vorher <name> x,y,w,h [x,y,w,h ...]
Mit --align sucht das Werkzeug je Ausschnitt den besten Versatz (±12 px bei
100 %) und schreibt ihn in die Beschriftung – so lassen sich Linienformen
vergleichen, auch wenn das Layout um ein paar Pixel abweicht.
--montage <datei> <bild> [<bild> ...] stapelt fertige Vergleiche senkrecht.
"""

import os
import sys

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFont

Image.MAX_IMAGE_PIXELS = None
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'build', 'shots', 'zoom_linien')


def _font(size):
    try:
        return ImageFont.truetype('segoeui.ttf', size)
    except OSError:
        return ImageFont.load_default()


def content(im):
    rgb = im.convert('RGB')
    bg = Image.new('RGB', rgb.size, (255, 255, 255))
    diff = ImageChops.difference(rgb, bg).convert('L').point(
        lambda v: 255 if v > 24 else 0)
    box = diff.getbbox()
    return rgb.crop(box) if box else rgb


def anchor(im):
    """Mitte des Hauptthemas: höchste zusammenhängende Fläche in #F4F4F4
    (freie Anmerkungen haben dieselbe Füllung, sind aber niedriger)."""
    a = np.asarray(im.convert('RGB')).astype(int)
    m = (np.abs(a - 244) <= 2).all(axis=2)
    s = 4
    small = m[::s, ::s]
    seen = np.zeros_like(small, dtype=bool)
    best = None
    H, W = small.shape
    for y0, x0 in zip(*np.nonzero(small)):
        if seen[y0, x0]:
            continue
        stack, pts = [(y0, x0)], []
        seen[y0, x0] = True
        while stack:
            y, x = stack.pop()
            pts.append((y, x))
            for ny, nx in ((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)):
                if 0 <= ny < H and 0 <= nx < W and small[ny, nx] and \
                        not seen[ny, nx]:
                    seen[ny, nx] = True
                    stack.append((ny, nx))
        ys = [p[0] for p in pts]
        xs = [p[1] for p in pts]
        key = (max(ys) - min(ys), len(pts))
        if best is None or key > best[0]:
            best = (key, ((min(xs) + max(xs)) * s // 2,
                          (min(ys) + max(ys)) * s // 2))
    if best is None:
        return (im.width // 2, im.height // 2)
    return best[1]


def _dark(im):
    return 255.0 - np.asarray(im.convert('L')).astype(float)


def compare(name, zoom, tags, prefix, regions, align):
    ref = content(Image.open(os.path.join(ROOT, 'build', 'ref_zoom',
                                          str(zoom), name + '.png')))
    ars = [content(Image.open(os.path.join(
        OUT, 'areole_%s_%d' % (t, zoom), name + '.png'))) for t in tags]
    am = anchor(ref)
    font = _font(14 + 2 * zoom)
    outs = []
    for i, (x, y, w, h) in enumerate(regions):
        box = (am[0] + x * zoom, am[1] + y * zoom,
               am[0] + (x + w) * zoom, am[1] + (y + h) * zoom)
        tiles = [('Referenz', ref.crop(box))]
        for t, ar in zip(tags, ars):
            aa = anchor(ar)
            b = (box[0] - am[0] + aa[0], box[1] - am[1] + aa[1],
                 box[2] - am[0] + aa[0], box[3] - am[1] + aa[1])
            label = 'Areole %s' % t
            if align:
                dx, dy = _aligned(ref, ar, box, b, zoom)
                b = (b[0] + dx, b[1] + dy, b[2] + dx, b[3] + dy)
                label += ' (Versatz %+.1f/%+.1f px bei 100 %%)' % (
                    dx / zoom, dy / zoom)
            tiles.append((label, ar.crop(b)))
        W = w * zoom
        H = h * zoom
        head = 30 + 2 * zoom
        img = Image.new('RGB', (len(tiles) * (W + 10) - 10, H + head),
                        (255, 0, 255))
        d = ImageDraw.Draw(img)
        for k, (lab, tile) in enumerate(tiles):
            ox = k * (W + 10)
            d.rectangle([ox, 0, ox + W, head], fill=(255, 255, 255))
            d.text((ox + 6, 4), lab, fill=(16, 24, 32), font=font)
            img.paste(tile, (ox, head))
        os.makedirs(OUT, exist_ok=True)
        p = os.path.join(OUT, '%s_%s_%d.png' % (prefix, name.replace(' ', '_'),
                                                i + 1))
        img.save(p)
        outs.append(p)
        print(p)
    return outs


def _aligned(ref_im, ar, mbox, abox, zoom):
    """Bester Versatz von abox gegenüber mbox (Suche ±12 px bei 100 %)."""
    ref = _dark(ref_im.crop(mbox))
    search = 12 * zoom
    best, arg = None, (0, 0)
    step = max(1, zoom * 2)
    def score(dx, dy):
        cur = _dark(ar.crop((abox[0] + dx, abox[1] + dy, abox[2] + dx,
                             abox[3] + dy)))
        return float((ref * cur).sum()) / (np.sqrt((ref * ref).sum() *
                                                   (cur * cur).sum()) + 1e-9)
    for dx in range(-search, search + 1, step):
        for dy in range(-search, search + 1, step):
            s = score(dx, dy)
            if best is None or s > best:
                best, arg = s, (dx, dy)
    cx, cy = arg
    for dx in range(cx - step, cx + step + 1):
        for dy in range(cy - step, cy + step + 1):
            s = score(dx, dy)
            if s > best:
                best, arg = s, (dx, dy)
    return arg


def montage(path, images, title=None):
    ims = [Image.open(p).convert('RGB') for p in images]
    W = max(i.width for i in ims)
    head = 48 if title else 0
    H = sum(i.height for i in ims) + 16 * (len(ims) - 1) + head
    out = Image.new('RGB', (W, H), (255, 255, 255))
    if title:
        ImageDraw.Draw(out).text((8, 8), title, fill=(16, 24, 32),
                                 font=_font(28))
    y = head
    for i in ims:
        out.paste(i, (0, y))
        y += i.height + 16
    out.save(path)
    print(path, out.size)


if __name__ == '__main__':
    if len(sys.argv) > 2 and sys.argv[1] == '--montage':
        montage(sys.argv[2], sys.argv[3:],
                'Referenz | Areole vorher | Areole nachher')
        sys.exit(0)
    # Eigene Auswertung: Ausschnitte dürfen mit „-" beginnen (links/oben).
    opts = {'zoom': '4', 'tags': 'vorher', 'prefix': 'vorher'}
    align, rest, args = False, [], sys.argv[1:]
    while args:
        a = args.pop(0)
        if a == '--align':
            align = True
        elif a.startswith('--') and a[2:] in opts:
            opts[a[2:]] = args.pop(0)
        else:
            rest.append(a)
    compare(rest[0], int(opts['zoom']), opts['tags'].split(','),
            opts['prefix'],
            [tuple(int(v) for v in r.split(',')) for r in rest[1:]], align)
