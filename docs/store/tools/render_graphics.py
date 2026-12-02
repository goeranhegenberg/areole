"""Store-Grafiken für Google Play aus den Quellen im Repo.

    python docs/store/tools/render_graphics.py

Schreibt nach docs/store/graphics/:
  play_icon_512.png              App-Symbol 512 × 512, 32 Bit, volle Fläche
                                 (Play rundet selbst ab, daher ohne eigene Ecken)
  feature_graphic_de_1024x500.png  Feature-Grafik 1024 × 500, 24 Bit ohne Alpha
  feature_graphic_en_1024x500.png

Motiv wie tool/icon/make_icon.py (Polster mit Stacheln auf Tinte), Schrift Inter
aus assets/fonts, Map-Ausschnitt aus docs/store/screenshots/phone/06_map_quer.png
(Emulator-Aufnahme der erfundenen Beispiel-Map „Sommerfest 2027“).
"""
import importlib.util
import os

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), '..', '..', '..'))
OUT = os.path.join(ROOT, 'docs', 'store', 'graphics')
FONTS = os.path.join(ROOT, 'assets', 'fonts')

_spec = importlib.util.spec_from_file_location('make_icon', os.path.join(ROOT, 'tool', 'icon', 'make_icon.py'))
icon = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(icon)

INK = (0x10, 0x18, 0x20)
INK2 = (0x18, 0x22, 0x2C)
INK3 = (0x26, 0x32, 0x3D)
SIGNAL = (0x00, 0x9F, 0xE3)
ON_INK = (0xF1, 0xF4, 0xF6)
MUTED = (0xA9, 0xB2, 0xB9)

TAGLINES = {
    'de': ('Mindmaps & Checklisten', 'offline · ohne Konto · .mmap'),
    'en': ('Mind maps & checklists', 'offline · no account · .mmap'),
}


def motif(size, ss=8):
    """Motiv wie icon.foreground(), aber so eingepasst, dass auch die Knoten an
    den langen Stacheln ganz im Bild liegen (Knoten-Radius = 0,105 × Fläche)."""
    S = size * ss
    img = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    icon._motif(ImageDraw.Draw(img), S / 2, S / 2 / 1.12, False,
                icon.SIGNAL, icon.WHITE, icon.SIGNAL, icon.INK, True)
    return img.resize((size, size), Image.LANCZOS)


def play_icon():
    """512 × 512, Tinte vollflächig, Motiv wie das Launcher-Icon."""
    size = 512
    img = Image.new('RGBA', (size, size), INK + (255,))
    fg = motif(int(size * 0.72))
    img.alpha_composite(fg, ((size - fg.width) // 2, (size - fg.height) // 2))
    return img


def _font(name, px):
    return ImageFont.truetype(os.path.join(FONTS, name), px)


def feature_graphic(lang):
    W, H = 1024, 500
    img = Image.new('RGB', (W, H), INK)
    d = ImageDraw.Draw(img)
    # Punktraster wie die Map-Fläche der App.
    for y in range(14, H, 28):
        for x in range(14, W, 28):
            d.ellipse([x - 1.2, y - 1.2, x + 1.2, y + 1.2], fill=INK3)

    # Map-Ausschnitt rechts (Landschafts-Aufnahme, Map-Bereich ohne Leisten).
    shot = Image.open(os.path.join(ROOT, 'docs', 'store', 'screenshots', 'phone', '06_map_quer.png')).convert('RGB')
    crop = shot.crop((420, 330, 1760, 840))  # Map-Inhalt ohne Kopf/Leisten
    cw = 560
    crop = crop.resize((cw, round(crop.height * cw / crop.width)), Image.LANCZOS)
    x0, y0 = W - cw - 36, (H - crop.height) // 2
    # Schatten + abgerundete Karte.
    shadow = Image.new('L', (W, H), 0)
    ImageDraw.Draw(shadow).rounded_rectangle([x0 + 6, y0 + 14, x0 + cw + 6, y0 + crop.height + 14], 22, fill=150)
    shadow = shadow.filter(ImageFilter.GaussianBlur(18))
    img.paste((4, 8, 12), (0, 0), shadow)
    mask = Image.new('L', crop.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, crop.width - 1, crop.height - 1], 18, fill=255)
    img.paste(crop, (x0, y0), mask)
    ImageDraw.Draw(img).rounded_rectangle([x0, y0, x0 + cw - 1, y0 + crop.height - 1], 18, outline=INK3, width=2)

    # Bildmarke + Wortmarke + Zeilen links.
    mark = motif(140)
    img.paste(mark, (52, 92), mark)
    d = ImageDraw.Draw(img)
    d.text((54, 236), 'Areole', font=_font('Inter-Bold.ttf', 76), fill=(255, 255, 255))
    l1, l2 = TAGLINES[lang]
    d.text((56, 334), l1, font=_font('Inter-SemiBold.ttf', 30), fill=ON_INK)
    d.text((56, 378), l2, font=_font('Inter-Regular.ttf', 24), fill=MUTED)
    d.rectangle([56, 424, 56 + 64, 428], fill=SIGNAL)
    return img


def main():
    os.makedirs(OUT, exist_ok=True)
    play_icon().save(os.path.join(OUT, 'play_icon_512.png'))
    for lang in TAGLINES:
        feature_graphic(lang).save(os.path.join(OUT, f'feature_graphic_{lang}_1024x500.png'))
    print('Grafiken geschrieben:', OUT)


if __name__ == '__main__':
    main()
