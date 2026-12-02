"""Gezoomte Ausschnitt-Vergleiche einzelner Zweige: Referenz | Areole.

Eingaben (alle unter build/shots/zoom_text/):
  ref/<name>@<zoom>.png, ref/<name>.geo.txt      (Referenzprogramm per COM:
      GraphicExport.ExportZoomed + Topic.GetBoundingRect)
  areole_<tag>/<name>@<zoom>.png, …/<name>.geo.txt (test/shots/zoom_text_test.dart)

Die .geo.txt-Dateien enthalten je Zweig „Text oben links Breite Höhe“ in mm ab
der Mitte des Hauptthemas. Die Mitte des Hauptthemas wird in jedem Bild an
seiner Füllfarbe gefunden (größte zusammenhängende Fläche). Jeder Ausschnitt
zeigt denselben Zweig in beiden Bildern, ausgerichtet an seiner linken oberen
Ecke – so lassen sich Text, Ränder und Symbole Pixel für Pixel vergleichen,
auch wenn das Layout die Zweige an anderer Stelle anordnet.

  python tool/zoom_vergleich.py <name> <zoom> <out.png> [--tags vorher,nachher]
         "Zweigtext" ["Zweigtext" …]
  python tool/zoom_vergleich.py --uebersicht <out.png> <bild> [<bild> …]
"""
import os
import re
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

Image.MAX_IMAGE_PIXELS = None
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BASE = os.path.join(ROOT, 'build', 'shots', 'zoom_text')
MM_PX = 96 / 25.4

try:
    FONT = ImageFont.truetype('segoeui.ttf', 22)
    SMALL = ImageFont.truetype('segoeui.ttf', 18)
except OSError:
    FONT = SMALL = ImageFont.load_default()


def read_geo(path):
    """{text: (top, left, w, h)} in mm und Füllfarbe des Hauptthemas."""
    topics, fill = {}, None
    with open(path, encoding='utf-8-sig') as f:
        for line in f:
            if line.startswith('#rootfill'):
                fill = int(line.split()[1], 16)
                continue
            m = re.match(r'^\s*(.*?)\s+(-?\d+[.,]\d+)\s+(-?\d+[.,]\d+)\s+'
                         r'(-?\d+[.,]\d+)\s+(-?\d+[.,]\d+)\s*$', line)
            if not m:
                continue
            vals = [float(v.replace(',', '.')) for v in m.groups()[1:]]
            topics.setdefault(m.group(1).strip(), tuple(vals))
    return topics, fill


def root_center(im, argb):
    """Mitte der größten Fläche in der Füllfarbe des Hauptthemas."""
    a = np.asarray(im.convert('RGB')).astype(np.int16)
    rgb = ((argb >> 16) & 255, (argb >> 8) & 255, argb & 255)
    mask = (np.abs(a - np.array(rgb)).max(axis=2) <= 2)
    # Grob (4 px) zusammenhängende Flächen suchen, dann fein begrenzen.
    s = 4
    h, w = mask.shape
    small = mask[: h // s * s, : w // s * s].reshape(h // s, s, w // s, s)
    small = small.mean(axis=(1, 3)) > 0.5
    seen = np.zeros_like(small)
    best = None
    for y0, x0 in zip(*np.nonzero(small)):
        if seen[y0, x0]:
            continue
        stack, pts = [(y0, x0)], []
        seen[y0, x0] = True
        while stack:
            y, x = stack.pop()
            pts.append((y, x))
            for yy, xx in ((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)):
                if 0 <= yy < small.shape[0] and 0 <= xx < small.shape[1] \
                        and small[yy, xx] and not seen[yy, xx]:
                    seen[yy, xx] = True
                    stack.append((yy, xx))
        if best is None or len(pts) > len(best):
            best = pts
    ys = [p[0] for p in best]
    xs = [p[1] for p in best]
    y1, y2 = min(ys) * s - s, (max(ys) + 2) * s
    x1, x2 = min(xs) * s - s, (max(xs) + 2) * s
    sub = mask[max(0, y1):y2, max(0, x1):x2]
    yy, xx = np.nonzero(sub)
    top, bottom = yy.min() + max(0, y1), yy.max() + max(0, y1)
    left, right = xx.min() + max(0, x1), xx.max() + max(0, x1)
    return ((left + right + 1) / 2, (top + bottom + 1) / 2)


class Source:
    def __init__(self, folder, name, zoom, fill=None):
        self.label = folder
        geo = os.path.join(BASE, folder, name + '.geo.txt')
        self.topics, f = read_geo(geo)
        self.fill = fill or f or 0xfff4f4f4
        self.im = Image.open(os.path.join(BASE, folder, '%s@%d.png' % (name, zoom))).convert('RGB')
        self.zoom = zoom
        self.center = root_center(self.im, self.fill)

    def rect_px(self, text):
        top, left, w, h = self.topics[text]
        k = MM_PX * self.zoom
        return (self.center[0] + left * k, self.center[1] + top * k, w * k, h * k)


def compare(name, zoom, out, texts, tags=('vorher',)):
    areole = [Source('areole_' + t, name, zoom) for t in tags]
    ref = Source('ref', name, zoom, fill=areole[0].fill)
    srcs = [ref] + areole
    pad = int(2.5 * MM_PX * zoom)
    rows = []
    for text in texts:
        if any(text not in s.topics for s in srcs):
            print('  fehlt:', text)
            continue
        rects = [s.rect_px(text) for s in srcs]
        w = int(max(r[2] for r in rects)) + 2 * pad
        h = int(max(r[3] for r in rects)) + 2 * pad
        crops = []
        for s, (x, y, _, _) in zip(srcs, rects):
            x0, y0 = int(round(x)) - pad, int(round(y)) - pad
            crops.append(s.im.crop((x0, y0, x0 + w, y0 + h)))
        rows.append((text, crops, w, h))
    if not rows:
        return
    gap, head = 10, 30
    W = max(len(srcs) * (w + gap) for _, _, w, _ in rows) + gap
    H = head + sum(h + 28 + gap for *_, h in rows)
    sheet = Image.new('RGB', (W, H), (255, 255, 255))
    d = ImageDraw.Draw(sheet)
    labels = ['Referenz'] + ['Areole ' + t for t in tags]
    y = 4
    for i, lb in enumerate(labels):
        d.text((gap + i * (rows[0][2] + gap), y), lb, fill=(16, 24, 32), font=FONT)
    y = head
    for text, crops, w, h in rows:
        d.text((gap, y), text, fill=(90, 90, 90), font=SMALL)
        y += 26
        for i, c in enumerate(crops):
            x = gap + i * (w + gap)
            sheet.paste(c, (x, y))
            d.rectangle([x - 1, y - 1, x + w, y + h], outline=(255, 0, 255))
        y += h + gap
    sheet.save(out)
    print(out)


def overview(out, images):
    ims = [Image.open(p).convert('RGB') for p in images]
    W = max(i.width for i in ims)
    H = sum(i.height for i in ims) + 16 * (len(ims) - 1)
    sheet = Image.new('RGB', (W, H), (255, 255, 255))
    y = 0
    for i in ims:
        sheet.paste(i, (0, y))
        y += i.height + 16
    sheet.save(out)
    print(out, sheet.size)


if __name__ == '__main__':
    args = sys.argv[1:]
    if args and args[0] == '--uebersicht':
        overview(args[1], args[2:])
        sys.exit(0)
    tags = ('vorher',)
    if '--tags' in args:
        i = args.index('--tags')
        tags = tuple(args[i + 1].split(','))
        del args[i:i + 2]
    compare(args[0], int(args[1]), args[2], args[3:], tags)
