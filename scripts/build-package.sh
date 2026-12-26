#!/usr/bin/env bash
# Build the package with makepkg and check the result. Run as non-root.
set -euo pipefail
cd "$(dirname "$0")/.."

pkgname="$(sed -nE 's/^pkgname=(.*)$/\1/p' PKGBUILD | head -n1)"
pkgver="$(sed -nE 's/^pkgver=(.*)$/\1/p' PKGBUILD | head -n1)"
pkgrel="$(sed -nE 's/^pkgrel=(.*)$/\1/p' PKGBUILD | head -n1)"
deb="${pkgname}-${pkgver}-${pkgrel}-amd64.deb"

if [[ ! -f "$deb" ]]; then
  echo "error: ${deb} missing, run scripts/fetch-source.sh first" >&2
  exit 1
fi

echo "==> Regenerating .SRCINFO"
makepkg --printsrcinfo > .SRCINFO.tmp
mv .SRCINFO.tmp .SRCINFO

echo "==> Building package"
makepkg --nodeps --noconfirm --force --cleanbuild

pkgfile="$(ls -t "${pkgname}-${pkgver}-${pkgrel}-"*.pkg.tar.zst 2>/dev/null | head -n1 || true)"
if [[ -z "$pkgfile" ]]; then
  echo "error: built package not found" >&2
  exit 1
fi
echo "Built ${pkgfile}"

echo "==> Checking package"
bsdtar -xOf "$pkgfile" .PKGINFO | grep -qx "pkgver = ${pkgver}-${pkgrel}"

desktop_file="$(find pkg -type f -path '*/usr/share/applications/qoder.desktop' -print -quit)"
if [[ -z "$desktop_file" ]]; then
  echo "error: desktop file not found in pkgdir" >&2
  exit 1
fi
desktop-file-validate "$desktop_file"

list="$(mktemp)"
trap 'rm -f "$list"' EXIT
bsdtar -tvf "$pkgfile" > "$list"

if awk '$1 ~ /^[-d]/ && (substr($1,6,1)=="w" || substr($1,9,1)=="w") {print > "/dev/stderr"; found=1} END {exit !found}' "$list"; then
  echo "error: package has group/other-writable files" >&2
  exit 1
fi

if ! awk '$1=="-rwsr-xr-x" && $NF=="opt/Qoder/chrome-sandbox" {found=1} END {exit !found}' "$list"; then
  echo "error: chrome-sandbox is not setuid 4755" >&2
  exit 1
fi

if ! grep -qF 'usr/bin/qoder -> /opt/Qoder/qoder' "$list"; then
  echo "error: missing /usr/bin/qoder symlink" >&2
  exit 1
fi

rm -rf src pkg
