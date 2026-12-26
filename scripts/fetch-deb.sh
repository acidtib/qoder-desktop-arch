#!/usr/bin/env bash
# Download a Qoder Desktop deb if missing and print its sha256.
# Usage: scripts/fetch-deb.sh <version> <dest-file> [url] [headers-file]
set -euo pipefail

if [[ $# -lt 2 || $# -gt 4 ]]; then
  echo "usage: $0 <version> <dest-file> [url] [headers-file]" >&2
  exit 64
fi

version="$1"
dest="$2"
RELEASES_URL="${QODER_RELEASES_URL:-https://download.qoder.com/qoder-app/releases}"
url="${3:-${RELEASES_URL}/${version}/Qoder-linux-amd64.deb}"
headers_file="${4:-}"

if [[ ! -s "$dest" ]]; then
  echo "Downloading ${url}" >&2
  tmp="${dest}.part.$$"
  trap 'rm -f "$tmp"' EXIT
  curl_args=(-fL --retry 3 --retry-delay 2 --connect-timeout 30)
  if [[ -n "$headers_file" ]]; then
    curl_args+=(-D "$headers_file")
  fi
  curl "${curl_args[@]}" -o "$tmp" "$url" >&2
  mv "$tmp" "$dest"
  trap - EXIT
else
  echo "Using existing $(basename "$dest")" >&2
fi

sha256sum "$dest" | awk '{print $1}'
