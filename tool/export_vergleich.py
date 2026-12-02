"""Montage Export-Vergleich: Referenz 17 | Areole PNG-Export | Areole PDF.

Eingaben: build/shots/export/<name>.{png,pdf} (test/shots/export_shots_test.dart)
und build/ref_export/<name>.png (tool/ref_render.ps1 -Zoom 2 auf
KOPIEN derselben Maps). PDF-Seiten rastert pdftoppm (Poppler/TeX Live).
Ausgabe: build/shots/export_vergleich/<name>.png.

  python tool/export_vergleich.py
"""
import glob
import os
import subprocess
import tempfile

from PIL import Image, ImageChops, ImageDraw, ImageFont

Image.MAX_IMAGE_PIXELS = None
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
EX = os.path.join(ROOT, 'build', 'shots', 'export')
REF = os.path.join(ROOT, 'build', 'ref_export')
OUT = os.path.join(ROOT, 'build', 'shots', 'export_vergleich')
TMP = os.path.join(tempfile.gettempdir(), 'areole_export_vergleich')


def content(im):
    """Auf den gezeichneten Inhalt zuschneiden (weißer Rand weg)."""
    rgb = im.convert('RGB')
    bg = Image.new('RGB', rgb.size, (255, 255, 255))
    diff = ImageChops.difference(rgb, bg).convert('L').point(
        lambda v: 255 if v > 24 else 0)
    box = diff.getbbox()
    return rgb.crop(box) if box else rgb


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(TMP, exist_ok=True)
    try:
        font = ImageFont.truetype('segoeui.ttf', 28)
    except OSError:
        font = ImageFont.load_default()
    for png in sorted(glob.glob(os.path.join(EX, '*.png'))):
        name = os.path.splitext(os.path.basename(png))[0]
        base = os.path.join(TMP, name.replace(' ', '_'))
        subprocess.run(['pdftoppm', '-r', '200', '-png', '-singlefile',
                        os.path.join(EX, name + '.pdf'), base], check=True)
        panels = [('Areole PNG-Export', content(Image.open(png))),
                  ('Areole PDF (pdftoppm)', content(Image.open(base + '.png')))]
        ref = os.path.join(REF, name + '.png')
        if os.path.exists(ref):
            panels.insert(0, ('Referenz 17', content(Image.open(ref))))
        h = max(p.height for _, p in panels)
        panels = [(t, p.resize((max(1, int(p.width * h / p.height)), h)))
                  for t, p in panels]
        w = sum(p.width for _, p in panels) + 24 * (len(panels) + 1)
        out = Image.new('RGB', (w, h + 70), (255, 255, 255))
        d = ImageDraw.Draw(out)
        x = 24
        for t, p in panels:
            out.paste(p, (x, 60))
            d.text((x, 12), t, fill=(200, 0, 0), font=font)
            d.line([(x - 12, 0), (x - 12, h + 70)], fill=(255, 0, 255), width=3)
            x += p.width + 24
        target = os.path.join(OUT, name.replace(' ', '_') + '.png')
        out.save(target)
        print(target)


if __name__ == '__main__':
    main()
