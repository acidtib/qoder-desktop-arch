#!/usr/bin/env bash
# Runs as root inside archlinux:base-devel. See scripts/run-arch-ci.sh.
set -euo pipefail

: "${HOST_UID:?HOST_UID not set}"
: "${HOST_GID:?HOST_GID not set}"

REPO_DIR=/repo
cd "$REPO_DIR"

getent group builder >/dev/null || groupadd -o -g "$HOST_GID" builder
id builder >/dev/null 2>&1 || useradd -m -o -u "$HOST_UID" -g builder -s /bin/bash builder

echo "==> Updating container packages"
pacman -Syu --noconfirm > /tmp/pacman-syu.log 2>&1 || { tail -n 50 /tmp/pacman-syu.log; exit 1; }
pacman -S --needed --noconfirm namcap desktop-file-utils > /tmp/pacman-tools.log 2>&1 || { tail -n 50 /tmp/pacman-tools.log; exit 1; }

echo "==> Building package"
su builder -s /bin/bash -c "cd '$REPO_DIR' && HOME=/home/builder bash scripts/build-package.sh"

pkgname="$(sed -nE 's/^pkgname=(.*)$/\1/p' "$REPO_DIR/PKGBUILD" | head -n1)"
pkgver="$(sed -nE 's/^pkgver=(.*)$/\1/p' "$REPO_DIR/PKGBUILD" | head -n1)"
pkgrel="$(sed -nE 's/^pkgrel=(.*)$/\1/p' "$REPO_DIR/PKGBUILD" | head -n1)"
pkgfile="$(ls -t "$REPO_DIR/${pkgname}-${pkgver}-${pkgrel}-"*.pkg.tar.zst 2>/dev/null | head -n1 || true)"
if [[ -z "$pkgfile" ]]; then
  echo "error: no built package" >&2
  exit 1
fi

echo "==> Installing built package"
pacman -U --noconfirm "$pkgfile" > /tmp/pacman-install.log 2>&1 || { tail -n 60 /tmp/pacman-install.log; exit 1; }

echo "==> Smoke test"
if ldd /opt/Qoder/qoder | grep -q 'not found'; then
  ldd /opt/Qoder/qoder | grep 'not found' >&2
  exit 1
fi
ELECTRON_RUN_AS_NODE=1 /opt/Qoder/qoder -e 'console.log(`electron ${process.versions.electron}, node ${process.versions.node}`)'
[[ -L /usr/bin/qoder ]] || { echo "error: /usr/bin/qoder is not a symlink" >&2; exit 1; }
[[ "$(readlink -f /usr/bin/qoder)" == /opt/Qoder/qoder ]] || { echo "error: /usr/bin/qoder has wrong target" >&2; exit 1; }
[[ "$(stat -c '%a %U:%G' /opt/Qoder/chrome-sandbox)" == "4755 root:root" ]] || { echo "error: chrome-sandbox mode/owner wrong" >&2; exit 1; }
desktop-file-validate /usr/share/applications/qoder.desktop
pacman -Qo /opt/Qoder/qoder >/dev/null

echo "==> namcap PKGBUILD"
pkgbuild_namcap="$(namcap PKGBUILD || true)"
if [[ -n "$pkgbuild_namcap" ]]; then
  echo "$pkgbuild_namcap" >&2
  exit 1
fi

echo "==> namcap package"
pkg_namcap="$(namcap "$pkgfile" || true)"
printf '%s\n' "$pkg_namcap"
unexpected="$(printf '%s\n' "$pkg_namcap" | grep -E ' E: ' | grep -vF "E: ELF files outside of a valid path ('opt/')." || true)"
if [[ -n "$unexpected" ]]; then
  echo "error: unexpected namcap errors" >&2
  echo "$unexpected" >&2
  exit 1
fi

echo "==> All checks passed"
