# Build-Umgebung fuer Areole unter Linux (Ubuntu 24.04 = Basis von core24).
#
# Enthaelt Flutter (gleiche Version wie lokal), die Linux-Desktop-Toolchain
# (clang, cmake, ninja, GTK 3), Paketwerkzeuge fuer .deb/.tar.gz und Xvfb fuer
# Starttests mit Screenshot. Gebaut und benutzt nur auf dem Build-Server:
#   docker build -t areole-linux-build:3.47.2 tool/linux
# Siehe tool/linux/build_linux.ps1 und CLAUDE.md Abschnitt "Linux".
FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8 LC_ALL=C.UTF-8
RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl git unzip xz-utils zip file jq \
      clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libstdc++-12-dev \
      python3 python3-pil dpkg-dev fakeroot lintian desktop-file-utils shared-mime-info \
      appstream xvfb xauth x11-utils xdotool imagemagick dbus dbus-x11 at-spi2-core \
      fonts-dejavu-core \
    && rm -rf /var/lib/apt/lists/*

ARG FLUTTER_VERSION=3.47.2
RUN curl -fsSL "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz" \
      | tar -xJ -C /opt \
    && git config --system --add safe.directory '*'
ENV PATH=/opt/flutter/bin:/opt/flutter/bin/cache/dart-sdk/bin:$PATH
RUN flutter config --no-analytics --enable-linux-desktop >/dev/null \
    && dart --disable-analytics >/dev/null \
    && flutter precache --linux --no-android --no-ios --no-web \
    && flutter --version
