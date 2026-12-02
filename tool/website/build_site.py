"""Baut die Projektseite areole.intsode.com nach build/website/.

Eingaben:
  tool/website/site/index.html   Vorlage mit Platzhaltern ({{VERSION}} ...)
  build/shots/website/*.png       Screenshots aus test/shots/website_shots_test.dart
  assets/fonts/Inter-*.ttf        gebündelte Schrift (OFL), selbst gehostet
  build/website/downloads/        fertige Downloads (vom Deploy-Skript gelegt)

  tool/website/site/{datenschutz,privacy}.html, legal.css   Datenschutz DE/EN
  tool/website/site/format.html + docs/format/areole_format.md, areole.schema.json
                                  Spezifikation .areole unter /format/

Ausgabe: build/website/{index.html, datenschutz/, privacy/, format/, robots.txt, assets/...}

  python tool/website/build_site.py --version 1.0.0 --win Areole-Setup-1.0.0.exe \
      --zip Areole-1.0.0-windows-x64.zip --apk areole-1.0.0.apk [--dmg Areole-1.0.0-macos.dmg]

Prüft am Ende, dass keine Herstellernamen fremder Mindmap-Programme in den
Texten der Seite stehen (sonst Abbruch).
"""

from __future__ import annotations

import argparse
import math
import re
import shutil
import sys
from pathlib import Path

from PIL import Image

import linux_card
import mac_card

REPO = Path(__file__).resolve().parents[2]
SITE = REPO / 'tool' / 'website' / 'site'
SHOTS = REPO / 'build' / 'shots' / 'website'
OUT = REPO / 'build' / 'website'

# Bild -> Breiten der WebP-Fassungen (Desktop 16:10, Handy hochkant).
IMAGES = {
    'map_desktop_hell': (960, 1600),
    'map_desktop_dunkel': (960, 1600),
    'gantt_desktop_hell': (960, 1600),
    'kanban_desktop_hell': (960, 1600),
    'export_desktop_hell': (960, 1600),
    'packen_handy_hell': (720,),
    'packen_handy_dunkel': (720,),
    'map_handy_hell': (720,),
}
FONTS = ('Inter-Regular.ttf', 'Inter-SemiBold.ttf', 'Inter-Bold.ttf')
# Rechtstexte: Vorlage -> Ziel (eigener Ordner, damit /datenschutz/ funktioniert).
LEGAL = {'datenschutz.html': 'datenschutz/index.html', 'privacy.html': 'privacy/index.html'}
# Spezifikation .areole -> /format/ (HTML aus dem Markdown + Schema zum Herunterladen;
# das Schema auch unter dem Namen seiner $id).
SPEC_MD = REPO / 'docs' / 'format' / 'areole_format.md'
SPEC_SCHEMA = REPO / 'docs' / 'format' / 'areole.schema.json'
SCHEMA_NAMES = ('areole.schema.json', 'areole-1.schema.json')
# Herstellernamen zusammengesetzt, damit sie hier nicht wörtlich stehen.
VENDOR = re.compile('mind ?man' + 'ager|mind' + 'jet', re.IGNORECASE)


def brand_mark() -> str:
    """Bildmarke wie lib/design/brand_mark.dart (Polster mit 7 Stacheln)."""
    c, area = 16.0, 16 * 0.97
    cr, tr, sw = area * 0.32, area * 0.105, area * 0.085
    spines = [(-90, 1.0), (-38, .86), (8, .96), (55, .8), (125, .9), (172, .84), (-140, .92)]

    def f(v: float) -> str:
        return f'{v:.2f}'.rstrip('0').rstrip('.')

    paths, tips = [], []
    for deg, length in spines:
        a = math.radians(deg)
        d = (math.cos(a), math.sin(a))
        n = (-d[1], d[0])
        p0 = (c + d[0] * cr * .6, c + d[1] * cr * .6)
        r1 = area * length - tr * .9
        p1 = (c + d[0] * r1, c + d[1] * r1)
        w0, w1 = sw * .75, sw * .42
        pts = [(p0[0] + n[0] * w0, p0[1] + n[1] * w0), (p1[0] + n[0] * w1, p1[1] + n[1] * w1),
               (p1[0] - n[0] * w1, p1[1] - n[1] * w1), (p0[0] - n[0] * w0, p0[1] - n[1] * w0)]
        paths.append('M' + ' '.join(f'{f(x)} {f(y)}' for x, y in pts) + 'Z')
        paths.append(f'M{f(p1[0] + w1)} {f(p1[1])}a{f(w1)} {f(w1)} 0 1 0 {f(-2 * w1)} 0'
                     f'a{f(w1)} {f(w1)} 0 1 0 {f(2 * w1)} 0')
        tips.append(f'<circle cx="{f(c + d[0] * area * length)}" cy="{f(c + d[1] * area * length)}" r="{f(tr)}"/>')
    hi = c - cr * .3
    return (f'<path class="sp" d="{"".join(paths)}"/><g class="tp">{"".join(tips)}'
            f'<circle cx="16" cy="16" r="{f(cr)}"/></g>'
            f'<circle cx="{f(hi)}" cy="{f(hi)}" r="{f(cr * .28)}" fill="#fff" opacity=".55"/>')


def favicon_svg(mark: str) -> str:
    """Favicon: Marke auf Tinte (wie das App-Icon)."""
    inner = mark.replace('class="sp"', 'fill="#F1F4F6"').replace('class="tp"', 'fill="#009FE3"')
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="-4 -4 40 40">'
            '<rect x="-4" y="-4" width="40" height="40" rx="9" fill="#101820"/>'
            f'{inner}</svg>\n')


# Windows-Karte je Dateityp: heute ZIP, später ein Installer (Areole-Setup-<v>.exe).
WIN_TEXT = {
    '.zip': ('ZIP herunterladen', """<p>Für Windows 10 und 11 (64 Bit), ohne Administratorrechte.</p>
          <ol>
            <li>ZIP herunterladen und entpacken</li>
            <li><code>Areole installieren.cmd</code> doppelklicken</li>
            <li>Areole steht im Startmenü, .areole-Dateien öffnen per Doppelklick, .mmap und die anderen Formate über „Öffnen mit → Areole“</li>
          </ol>
          <p>Ohne Installation geht es auch: <code>areole.exe</code> im entpackten Ordner starten. Meldet Windows „Der Computer wurde geschützt“, auf „Weitere Informationen → Trotzdem ausführen“ klicken.</p>"""),
    '.exe': ('Installer herunterladen', """<p>Für Windows 10 und 11 (64 Bit), ohne Administratorrechte.</p>
          <ol>
            <li>Installer herunterladen und starten</li>
            <li>Den Schritten folgen – Areole landet im Startmenü</li>
            <li>.areole-Dateien öffnen per Doppelklick, .mmap und die anderen Formate über „Öffnen mit → Areole“</li>
          </ol>
          <p>Zum Aktualisieren einfach den neuen Installer starten, Einstellungen und Sicherungen bleiben. Meldet Windows „Der Computer wurde geschützt“, auf „Weitere Informationen → Trotzdem ausführen“ klicken.</p>"""),
}


def _inline(text: str) -> str:
    """Inline-Markdown der Spezifikation: `code`, **fett**, [Text](Ziel)."""
    parts = re.split(r'(`[^`]+`)', text)
    out = []
    for part in parts:
        if part.startswith('`') and part.endswith('`') and len(part) > 1:
            out.append(f'<code>{html_escape(part[1:-1])}</code>')
            continue
        s = html_escape(part)
        s = re.sub(r'\*\*(.+?)\*\*', r'<strong>\1</strong>', s)
        s = re.sub(r'\[([^\]]+)\]\(([^)\s]+)\)', r'<a href="\2">\1</a>', s)
        out.append(s)
    # Links mit Code im Text: [`x`](y) – Code ist schon umgewandelt.
    joined = ''.join(out)
    return re.sub(r'\[(<code>[^<]*</code>)\]\(([^)\s]+)\)', r'<a href="\2">\1</a>', joined)


def html_escape(s: str) -> str:
    return s.replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;').replace('"', '&quot;')


def _slug(text: str) -> str:
    s = re.sub(r'<[^>]+>', '', text).lower()
    s = s.translate(str.maketrans({'ä': 'ae', 'ö': 'oe', 'ü': 'ue', 'ß': 'ss'}))
    return re.sub(r'[^a-z0-9]+', '-', s).strip('-')


def markdown_to_html(md: str) -> str:
    """Kleiner Umwandler für docs/format/areole_format.md (keine Fremdpakete):
    Überschriften, Absätze, Listen (-, 1.) mit Folgezeilen, Tabellen, Code-Blöcke."""
    lines = md.replace('\r\n', '\n').split('\n')
    html: list[str] = []
    i = 0

    def is_block_start(line: str) -> bool:
        return bool(re.match(r'(#{1,6} |```|\||- |\d+\. )', line))

    while i < len(lines):
        line = lines[i]
        if not line.strip():
            i += 1
            continue
        if line.startswith('```'):
            lang = line[3:].strip()
            body = []
            i += 1
            while i < len(lines) and not lines[i].startswith('```'):
                body.append(lines[i])
                i += 1
            i += 1
            cls = f' class="language-{lang}"' if lang else ''
            html.append(f'<pre><code{cls}>{html_escape(chr(10).join(body))}</code></pre>')
            continue
        m = re.match(r'(#{1,6}) (.*)', line)
        if m:
            level = len(m.group(1))
            text = _inline(m.group(2))
            html.append(f'<h{level} id="{_slug(text)}">{text}</h{level}>')
            i += 1
            continue
        if line.startswith('|'):
            rows = []
            while i < len(lines) and lines[i].startswith('|'):
                rows.append([c.strip() for c in lines[i].strip().strip('|').split('|')])
                i += 1
            head, body = rows[0], [r for r in rows[1:] if not all(re.fullmatch(r':?-+:?', c) for c in r)]
            t = ['<div class="tbl"><table>']
            if any(head):
                t.append('<thead><tr>' + ''.join(f'<th>{_inline(c)}</th>' for c in head) + '</tr></thead>')
            t.append('<tbody>' + ''.join(
                '<tr>' + ''.join(f'<td>{_inline(c)}</td>' for c in r) + '</tr>' for r in body) + '</tbody>')
            t.append('</table></div>')
            html.append(''.join(t))
            continue
        m = re.match(r'(- |\d+\. )', line)
        if m:
            tag = 'ul' if line.startswith('- ') else 'ol'
            items: list[str] = []
            while i < len(lines):
                cur = lines[i]
                mm = re.match(r'(- |\d+\. )(.*)', cur)
                if mm:
                    items.append(mm.group(2))
                elif cur.startswith('  ') and cur.strip() and items:
                    items[-1] += ' ' + cur.strip()
                else:
                    break
                i += 1
            html.append(f'<{tag}>' + ''.join(f'<li>{_inline(it)}</li>' for it in items) + f'</{tag}>')
            continue
        para = [line.strip()]
        i += 1
        while i < len(lines) and lines[i].strip() and not is_block_start(lines[i]):
            para.append(lines[i].strip())
            i += 1
        html.append(f'<p>{_inline(" ".join(para))}</p>')
    return '\n'.join('    ' + h for h in html)


def build_format_page(out: Path, mark: str) -> list[Path]:
    """/format/: Spezifikation von .areole als HTML + Schema-Dateien."""
    md = SPEC_MD.read_text(encoding='utf-8')
    version = re.search(r'Version (\d+\.\d+)', md)
    schema = SPEC_SCHEMA.read_text(encoding='utf-8')
    page = (SITE / 'format.html').read_text(encoding='utf-8')
    for key, value in {
        'MARK': mark,
        'FORMAT_VERSION': version.group(1) if version else '1.0',
        'SPEC': markdown_to_html(md),
        'SCHEMA': html_escape(schema.rstrip('\n')),
    }.items():
        page = page.replace('{{' + key + '}}', value)
    left = re.findall(r'\{\{\w+\}\}', page)
    if left:
        sys.exit(f'Platzhalter ohne Wert in format.html: {left}')
    dest = out / 'format'
    if dest.exists():
        shutil.rmtree(dest)
    dest.mkdir(parents=True)
    (dest / 'index.html').write_text(page, encoding='utf-8', newline='\n')
    written = [dest / 'index.html']
    for name in SCHEMA_NAMES:
        (dest / name).write_text(schema, encoding='utf-8', newline='\n')
        written.append(dest / name)
    return written


def human_size(path: Path) -> str:
    if not path.exists():
        return '–'
    mb = path.stat().st_size / (1024 * 1024)
    return f'{mb:.0f} MB'.replace('.', ',') if mb >= 10 else f'{mb:.1f} MB'.replace('.', ',')


def build_images(dest: Path) -> None:
    dest.mkdir(parents=True, exist_ok=True)
    for name, widths in IMAGES.items():
        src = SHOTS / f'{name}.png'
        if not src.exists():
            sys.exit(f'Screenshot fehlt: {src}\n'
                     'Erst: flutter test test/shots/website_shots_test.dart --dart-define=SHOTS=true')
        im = Image.open(src).convert('RGB')
        for w in widths:
            h = round(im.height * w / im.width)
            im.resize((w, h), Image.LANCZOS).save(dest / f'{name}-{w}.webp', 'WEBP', quality=84, method=6)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--version', required=True)
    ap.add_argument('--win', required=True, help='Windows-Haupt-Download unter downloads/ (Installer oder ZIP)')
    ap.add_argument('--zip', default='', help='zusätzliches ZIP „portabel“ unter downloads/ (leer = kein zweiter Link)')
    ap.add_argument('--apk', required=True, help='Dateiname der APK unter downloads/')
    ap.add_argument('--play', default='', help='Google-Play-Link (leer = Abzeichen ausgeblendet)')
    ap.add_argument('--out', default=str(OUT))
    # Größen der Downloads, wenn sie nicht lokal liegen (Deploy nur der Seite).
    ap.add_argument('--win-size', default='')
    ap.add_argument('--apk-size', default='')
    ap.add_argument('--zip-size', default='')
    # Linux-Karte (linux_card.py): ohne .deb (Datei oder Größe) ausgeblendet.
    ap.add_argument('--deb', default='', help='.deb unter downloads/ (leer = areole_<v>_amd64.deb)')
    ap.add_argument('--tgz', default='', help='tar.gz unter downloads/ (leer = areole-<v>-linux-x64.tar.gz)')
    ap.add_argument('--deb-size', default='')
    ap.add_argument('--tgz-size', default='')
    ap.add_argument('--snap', default='', help='Snap-Store-Link (leer = Abzeichen ausgeblendet)')
    # macOS-Karte (mac_card.py): ohne .dmg (Datei oder Größe) ausgeblendet.
    ap.add_argument('--dmg', default='', help='.dmg unter downloads/ (leer = Areole-<v>-macos.dmg)')
    ap.add_argument('--dmg-size', default='')
    args = ap.parse_args()

    out = Path(args.out)
    assets = out / 'assets'
    if assets.exists():
        shutil.rmtree(assets)
    (assets / 'fonts').mkdir(parents=True)
    for font in FONTS:
        shutil.copy2(REPO / 'assets' / 'fonts' / font, assets / 'fonts' / font)
    shutil.copy2(REPO / 'assets' / 'fonts' / 'OFL-Inter.txt', assets / 'fonts' / 'OFL-Inter.txt')
    build_images(assets / 'img')

    mark = brand_mark()
    (assets / 'favicon.svg').write_text(favicon_svg(mark), encoding='utf-8')
    icon = Image.open(REPO / 'assets' / 'icon' / 'areole_icon_256.png')
    icon.resize((64, 64), Image.LANCZOS).save(assets / 'favicon.png')
    icon.save(out / 'favicon.ico', sizes=[(16, 16), (32, 32), (48, 48)])

    downloads = out / 'downloads'
    win_ext = Path(args.win).suffix.lower()
    if win_ext not in WIN_TEXT:
        sys.exit(f'Windows-Download {args.win}: nur .zip oder .exe vorgesehen (WIN_TEXT ergänzen).')
    win_button, win_steps = WIN_TEXT[win_ext]
    html = (SITE / 'index.html').read_text(encoding='utf-8')
    values = {
        'MARK': mark,
        'VERSION': args.version,
        'WIN_FILE': args.win,
        'WIN_SIZE': args.win_size or human_size(downloads / args.win),
        'WIN_BUTTON': win_button,
        'WIN_STEPS': win_steps,
        'ZIP_FILE': args.zip or args.win,
        'ZIP_SIZE': (args.zip_size or human_size(downloads / args.zip)) if args.zip else '–',
        'ZIP_HIDDEN': '' if args.zip else 'hidden',
        'PLAY_URL': args.play or '#',
        'PLAY_HIDDEN': '' if args.play else 'hidden',
        'APK_FILE': args.apk,
        'APK_SIZE': args.apk_size or human_size(downloads / args.apk),
        **linux_card.values(args.version, args.deb, args.tgz, args.snap, downloads, human_size,
                            args.deb_size, args.tgz_size),
        **mac_card.values(args.version, args.dmg, downloads, human_size, args.dmg_size),
    }
    # Download-Raster: 3 Spalten, bei genau 4 sichtbaren Karten 2 (sonst bliebe eine allein).
    visible = 3 + (values['LINUX_HIDDEN'] == '') + (values['MAC_HIDDEN'] == '')
    values['DL_CLASS'] = 'dl dl--two' if visible == 4 else 'dl'
    for key, value in values.items():
        html = html.replace('{{' + key + '}}', value)
    left = re.findall(r'\{\{\w+\}\}', html)
    if left:
        sys.exit(f'Platzhalter ohne Wert: {left}')
    (out / 'index.html').write_text(html, encoding='utf-8', newline='\n')
    shutil.copy2(SITE / 'legal.css', assets / 'legal.css')
    pages = [out / 'index.html', assets / 'legal.css']
    for src, dest in LEGAL.items():
        page = (SITE / src).read_text(encoding='utf-8').replace('{{MARK}}', mark)
        target = out / dest
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(page, encoding='utf-8', newline='\n')
        pages.append(target)
    pages.extend(build_format_page(out, mark))
    # Vorerst ganz aus Suchmaschinen heraushalten (zusätzlich zu noindex).
    (out / 'robots.txt').write_text('User-agent: *\nDisallow: /\n', encoding='utf-8', newline='\n')

    # Wächter: keine Herstellernamen in den Texten der Seite.
    for f in [*pages, out / 'robots.txt', assets / 'favicon.svg']:
        if VENDOR.search(f.read_text(encoding='utf-8')):
            sys.exit(f'Herstellername in {f} – bitte neutral formulieren („verbreitetes .mmap-Format").')
    print(f'Seite gebaut: {out}')


if __name__ == '__main__':
    main()
