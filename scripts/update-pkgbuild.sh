#!/usr/bin/env bash
# Update PKGBUILD to a new upstream version, or bump pkgrel for a same-version rebuild.
# Usage: scripts/update-pkgbuild.sh <version>
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ $# -ne 1 ]]; then
  echo "usage: $0 <upstream-version>" >&2
  exit 64
fi

version="$1"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+([.+-][0-9A-Za-z.-]+)?$ ]]; then
  echo "error: bad version: ${version}" >&2
  exit 64
fi

pkgname="$(sed -nE 's/^pkgname=(.*)$/\1/p' PKGBUILD | head -n1)"
current="$(sed -nE 's/^pkgver=(.*)$/\1/p' PKGBUILD | head -n1)"
if [[ -z "$pkgname" || -z "$current" ]]; then
  echo "error: could not read pkgname/pkgver from PKGBUILD" >&2
  exit 1
fi

RELEASES_URL="${QODER_RELEASES_URL:-https://download.qoder.com/qoder-app/releases}"
if [[ "$version" == "$current" ]]; then
  url="${QODER_LATEST_URL:-${RELEASES_URL}/latest/Qoder-linux-amd64.deb}"
else
  url="${RELEASES_URL}/${version}/Qoder-linux-amd64.deb"
fi

deb="${pkgname}-${version}-amd64.deb"
rm -f "$deb"
sha="$(scripts/fetch-deb.sh "$version" "$deb" "$url")"

etag="$(curl -fsSIL --retry 3 --retry-delay 2 --connect-timeout 30 "$url" 2>/dev/null \
  | awk 'tolower($1)=="etag:" {gsub(/["\r]/, "", $2); etag=$2} END {print etag}' || true)"
if [[ -z "$etag" ]]; then
  echo "warning: no ETag from ${url}" >&2
fi

python3 - "$version" "$sha" "$etag" <<'PY'
import re
import sys

version, sha, etag = sys.argv[1], sys.argv[2], sys.argv[3]
path = "PKGBUILD"
text = open(path, encoding="utf-8").read()

def get(pattern, label):
    m = re.search(pattern, text, re.M)
    if not m:
        sys.exit(f"error: {label} not found in PKGBUILD")
    return m.group(1)

pkgver = get(r"^pkgver=(.*)$", "pkgver")
pkgrel = get(r"^pkgrel=(.*)$", "pkgrel")

src_m = re.search(r"(?ms)^source=\(\n(.*?)^\)", text)
sum_m = re.search(r"(?ms)^sha256sums=\(\n(.*?)^\)", text)
if not src_m or not sum_m:
    sys.exit("error: could not parse PKGBUILD arrays")

entry_re = re.compile(r"^\s*(?:'[^']*'|\"[^\"]*\")", re.M)
sources = list(entry_re.finditer(src_m.group(1)))
sums = list(entry_re.finditer(sum_m.group(1)))
if len(sources) != len(sums):
    sys.exit("error: source and sha256sums counts differ")

deb_indexes = [i for i, m in enumerate(sources) if ".deb" in m.group(0)]
if len(deb_indexes) != 1:
    sys.exit("error: expected one deb source in PKGBUILD")
index = deb_indexes[0]
old_sum = sums[index].group(0).strip().strip("'\"")

if version == pkgver:
    if sha == old_sum:
        print(f"No change: already at {pkgver}-{pkgrel} with the same checksum")
        sys.exit(0)
    new_pkgrel = str(int(pkgrel) + 1) if pkgrel.isdigit() else "1"
    text, n = re.subn(r"^pkgrel=.*$", f"pkgrel={new_pkgrel}", text, count=1, flags=re.M)
    if n != 1:
        sys.exit("error: pkgrel line not found")
    message = f"Same upstream version {pkgver}, bumping pkgrel {pkgrel} -> {new_pkgrel}"
else:
    text, n = re.subn(r"^pkgver=.*$", f"pkgver={version}", text, count=1, flags=re.M)
    if n != 1:
        sys.exit("error: pkgver line not found")
    text, n = re.subn(r"^pkgrel=.*$", "pkgrel=1", text, count=1, flags=re.M)
    if n != 1:
        sys.exit("error: pkgrel line not found")
    message = f"Version {pkgver}-{pkgrel} -> {version}-1"

sum_m = re.search(r"(?ms)^sha256sums=\(\n(.*?)^\)", text)
sums = list(entry_re.finditer(sum_m.group(1)))
old_entry = sums[index].group(0)
indent = re.match(r"^\s*", old_entry).group(0)
quote = "'" if "'" in old_entry else '"'
new_entry = f"{indent}{quote}{sha}{quote}"
block = sum_m.group(1)
block = block[:sums[index].start()] + new_entry + block[sums[index].end():]
text = text[:sum_m.start(1)] + block + text[sum_m.end(1):]

if etag:
    text, n = re.subn(r"^_deb_etag=.*$", f"_deb_etag='{etag}'", text, count=1, flags=re.M)
    if n != 1:
        sys.exit("error: _deb_etag line not found in PKGBUILD")

open(path, "w", encoding="utf-8").write(text)
print(message)
PY
