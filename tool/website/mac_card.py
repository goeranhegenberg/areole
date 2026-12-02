"""Platzhalter der macOS-Karte der Projektseite (.dmg).

Die Karte steht in tool/website/site/index.html zwischen <!-- mac-karte -->
und <!-- /mac-karte -->. Ohne .dmg (lokal unter downloads/ oder als Groesse
vom Server, tool/website/deploy_mac.sh bzw. deploy_website.ps1 -SiteOnly)
bleibt sie ausgeblendet. Die DMG baut tool/macos/package.sh auf einem Mac.
"""

from __future__ import annotations

from pathlib import Path
from typing import Callable


def values(version: str, dmg: str, downloads: Path, size: Callable[[Path], str],
           dmg_size: str = '') -> dict[str, str]:
    dmg = dmg or f'Areole-{version}-macos.dmg'
    has_dmg = bool(dmg_size) or (downloads / dmg).exists()
    return {
        'MAC_HIDDEN': '' if has_dmg else 'hidden',
        'DMG_FILE': dmg,
        'DMG_SIZE': dmg_size or size(downloads / dmg),
    }
