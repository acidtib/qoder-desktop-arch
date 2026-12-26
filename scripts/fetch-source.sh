#!/usr/bin/env bash
# Fetch the deb for the current PKGBUILD pkgver and verify its sha256.
set -euo pipefail
cd "$(dirname "$0")/.."

pkgname="$(sed -nE 's/^pkgname=(.*)$/\1/p' PKGBUILD | head -n1)"
pkgver="$(sed -nE 's/^pkgver=(.*)$/\1/p' PKGBUILD | head -n1)"
pkgrel="$(sed -nE 's/^pkgrel=(.*)$/\1/p' PKGBUILD | head -n1)"
if [[ -z "$pkgname" || -z "$pkgver" || -z "$pkgrel" ]]; then
  echo "error: could not read pkgname/pkgver/pkgrel from PKGBUILD" >&2
  exit 1
fi

deb="${pkgname}-${pkgver}-${pkgrel}-amd64.deb"

expected="$(python3 - <<'PY'
import re
import sys

text = open("PKGBUILD", encoding="utf-8").read()
src_m = re.search(r"(?ms)^source=\(\n(.*?)^\)", text)
sum_m = re.search(r"(?ms)^sha256sums=\(\n(.*?)^\)", text)
if not src_m or not sum_m:
    sys.exit("error: could not parse PKGBUILD sources")

entry_re = re.compile(r"^\s*(?:'[^']*'|\"[^\"]*\")", re.M)
sources = [m.group(0) for m in entry_re.finditer(src_m.group(1))]
sums = [m.group(0).strip().strip("'\"") for m in entry_re.finditer(sum_m.group(1))]
if len(sources) != len(sums):
    sys.exit("error: source and sha256sums counts differ")

for src, digest in zip(sources, sums):
    if ".deb" in src:
        print(digest)
        break
else:
    sys.exit("error: no deb source in PKGBUILD")
PY
)"

actual="$(scripts/fetch-deb.sh "$pkgver" "$deb")"
if [[ "$actual" != "$expected" ]]; then
  echo "error: checksum mismatch for ${deb}" >&2
  echo "expected: ${expected}" >&2
  echo "actual:   ${actual}" >&2
  exit 1
fi

echo "Source ok: ${deb} (${actual})"
