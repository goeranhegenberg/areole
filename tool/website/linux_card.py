"""Platzhalter der Linux-Karte der Projektseite (.deb, tar.gz, spaeter Snap Store).

Die Karte steht in tool/website/site/index.html zwischen <!-- linux-karte -->
und <!-- /linux-karte -->. Ohne .deb (lokal unter downloads/ oder als Groesse
vom Server, deploy_website.ps1 -SiteOnly/-LinuxOnly) bleibt sie ausgeblendet.
"""

from __future__ import annotations

from pathlib import Path
from typing import Callable


def values(version: str, deb: str, tgz: str, snap_url: str, downloads: Path,
           size: Callable[[Path], str], deb_size: str = '', tgz_size: str = '') -> dict[str, str]:
    deb = deb or f'areole_{version}_amd64.deb'
    tgz = tgz or f'areole-{version}-linux-x64.tar.gz'
    has_deb = bool(deb_size) or (downloads / deb).exists()
    has_tgz = bool(tgz_size) or (downloads / tgz).exists()
    return {
        'LINUX_HIDDEN': '' if has_deb else 'hidden',
        'DEB_FILE': deb,
        'DEB_SIZE': deb_size or size(downloads / deb),
        'TGZ_FILE': tgz,
        'TGZ_SIZE': tgz_size or size(downloads / tgz),
        'TGZ_HIDDEN': '' if has_tgz else 'hidden',
        'SNAP_URL': snap_url or '#',
        'SNAP_HIDDEN': '' if snap_url else 'hidden',
    }
