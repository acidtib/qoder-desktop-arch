#!/usr/bin/env bash
# Update PKGBUILD to a new upstream version and fetch the matching deb.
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
if [[ -z "$pkgname" ]]; then
  echo "error: could not read pkgname from PKGBUILD" >&2
  exit 1
fi

deb="${pkgname}-${version}-amd64.deb"
sha="$(scripts/fetch-deb.sh "$version" "$deb")"

python3 - "$version" "$sha" <<'PY'
import re
import sys

version, sha = sys.argv[1], sys.argv[2]
path = "PKGBUILD"
text = open(path, encoding="utf-8").read()

text, n = re.subn(r"^pkgver=.*$", f"pkgver={version}", text, count=1, flags=re.M)
if n != 1:
    sys.exit("error: pkgver line not found")
text, n = re.subn(r"^pkgrel=.*$", "pkgrel=1", text, count=1, flags=re.M)
if n != 1:
    sys.exit("error: pkgrel line not found")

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

old_sum = sums[index].group(0)
indent = re.match(r"^\s*", old_sum).group(0)
quote = "'" if "'" in old_sum else '"'
new_sum = f"{indent}{quote}{sha}{quote}"

block = sum_m.group(1)
block = block[:sums[index].start()] + new_sum + block[sums[index].end():]
text = text[:sum_m.start(1)] + block + text[sum_m.end(1):]

open(path, "w", encoding="utf-8").write(text)
PY

echo "PKGBUILD updated to ${version} (deb sha256 ${sha})"
