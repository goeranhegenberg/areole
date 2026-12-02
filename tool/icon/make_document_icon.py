"""Dateisymbol für .areole-Dateien: weißes Blatt mit Eselsohr, darauf die
Areole (Polster mit Stacheln) und ein Signalblau-Streifen unten.

    python tool/icon/make_document_icon.py        # windows/runner/resources/areole_document.ico
    python tool/icon/make_document_icon.py png    # zusätzlich build/icon/areole_document_*.png
    python tool/icon/make_document_icon.py linux <ziel>  # nur hicolor/*/mimetypes (Linux-Pakete)

Benötigt Pillow. Das Motiv kommt aus make_icon.py (gleiche Areole wie das
App-Symbol). Im Programm steht es als zweites Symbol (Index 1, IDI_DOCUMENT_ICON
in windows/runner/Runner.rc); die Datei-Zuordnung zeigt darauf
(`areole.exe,1`).
"""
import os
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(__file__))
from make_icon import INK, LINE, ROOT, SIGNAL, WHITE, _motif  # noqa: E402

PAPER_EDGE = (0xB8, 0xC0, 0xC6, 255)
FOLD = (0xE3, 0xE7, 0xEA, 255)


def draw_document(size, ss=16):
    S = size * ss
    img = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    small = size <= 24
    # Blatt im Hochformat, rechts oben das Eselsohr.
    left, right = S * (0.16 if not small else 0.12), S * (0.84 if not small else 0.88)
    top, bottom = S * 0.04, S * 0.96
    fold = (right - left) * 0.30
    line = max(ss, int(S * (0.03 if small else 0.018)))
    page = [(left, top), (right - fold, top), (right, top + fold), (right, bottom), (left, bottom)]
    d.polygon(page, fill=WHITE, outline=PAPER_EDGE)
    d.line(page + [page[0]], fill=PAPER_EDGE, width=line, joint='curve')
    corner = [(right - fold, top), (right - fold, top + fold), (right, top + fold)]
    d.polygon(corner, fill=FOLD, outline=PAPER_EDGE)
    d.line(corner, fill=PAPER_EDGE, width=line)
    # Signalblau-Streifen unten (Kennzeichen „Areole-Datei").
    band = S * (0.16 if small else 0.12)
    d.rectangle([left + line, bottom - band, right - line, bottom - line], fill=SIGNAL)
    # Areole in der Mitte des Blatts.
    cx = (left + right) / 2
    cy = top + (bottom - band - top) * 0.52
    area = (right - left) * (0.42 if small else 0.36)
    layer = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    _motif(ImageDraw.Draw(layer), S / 2, area, small, SIGNAL, INK, SIGNAL, WHITE, True)
    img.alpha_composite(layer, (int(cx - S / 2), int(cy - S / 2)))
    return img.resize((size, size), Image.LANCZOS)


def write_ico():
    sizes = [16, 24, 32, 48, 64, 128, 256]
    imgs = {s: draw_document(s) for s in sizes}
    ico = os.path.join(ROOT, 'windows', 'runner', 'resources', 'areole_document.ico')
    imgs[256].save(ico, format='ICO', sizes=[(s, s) for s in sizes],
                   append_images=[imgs[s] for s in sizes if s != 256])
    return imgs


# Linux: Dateityp-Symbol im Icon-Thema hicolor (Kontext mimetypes), Name wie
# `<icon name=…>` in tool/linux/com.intsode.areole.mime.xml.in.
LINUX_SIZES = (16, 24, 32, 48, 64, 128, 256, 512)
LINUX_NAME = 'application-vnd.intsode.areole+zip'


def write_linux(dest, name=LINUX_NAME):
    for s in LINUX_SIZES:
        d = os.path.join(dest, 'hicolor', f'{s}x{s}', 'mimetypes')
        os.makedirs(d, exist_ok=True)
        draw_document(s, ss=8 if s > 256 else 16).save(os.path.join(d, f'{name}.png'))
    print('Linux-Dateisymbol geschrieben:', dest)


if __name__ == '__main__':
    if len(sys.argv) > 2 and sys.argv[1] == 'linux':
        # python tool/icon/make_document_icon.py linux <ziel>   (ohne .ico)
        write_linux(sys.argv[2])
        sys.exit(0)
    images = write_ico()
    if len(sys.argv) > 1 and sys.argv[1] == 'png':
        out = os.path.join(ROOT, 'build', 'icon')
        os.makedirs(out, exist_ok=True)
        for s, im in images.items():
            im.save(os.path.join(out, f'areole_document_{s}.png'))
        sheet = Image.new('RGBA', (8 + sum(s + 8 for s in images), 264), LINE)
        x = 8
        for s, im in images.items():
            sheet.alpha_composite(im, (x, 8))
            x += s + 8
        sheet.save(os.path.join(out, 'areole_document_alle.png'))
        print(out)
    print('Dateisymbol geschrieben: windows/runner/resources/areole_document.ico')
