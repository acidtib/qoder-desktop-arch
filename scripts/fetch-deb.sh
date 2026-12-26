#!/usr/bin/env bash
# Download a Qoder Desktop deb if missing and print its sha256.
# Usage: scripts/fetch-deb.sh <version> <dest-file>
set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "usage: $0 <version> <dest-file>" >&2
  exit 64
fi

version="$1"
dest="$2"
url="https://download.qoder.com/qoder-app/releases/${version}/Qoder-linux-amd64.deb"

if [[ ! -s "$dest" ]]; then
  echo "Downloading ${url}" >&2
  tmp="${dest}.part.$$"
  trap 'rm -f "$tmp"' EXIT
  curl -fL --retry 3 --retry-delay 2 --connect-timeout 30 -o "$tmp" "$url" >&2
  mv "$tmp" "$dest"
  trap - EXIT
else
  echo "Using existing $(basename "$dest")" >&2
fi

sha256sum "$dest" | awk '{print $1}'
