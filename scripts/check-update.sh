#!/usr/bin/env bash
# Compare upstream latest Qoder Desktop with PKGBUILD pkgver.
# Also checks the upstream ETag to catch a same-version rebuild.
# Usage: scripts/check-update.sh [local.deb]
set -euo pipefail
cd "$(dirname "$0")/.."

RELEASES_URL="${QODER_RELEASES_URL:-https://download.qoder.com/qoder-app/releases}"
LATEST_URL="${QODER_LATEST_URL:-${RELEASES_URL}/latest/Qoder-linux-amd64.deb}"

current="$(sed -nE 's/^pkgver=(.*)$/\1/p' PKGBUILD | head -n1)"
current_pkgrel="$(sed -nE 's/^pkgrel=(.*)$/\1/p' PKGBUILD | head -n1)"
pinned_etag="$(sed -nE "s/^_deb_etag='(.*)'\$/\1/p" PKGBUILD | head -n1)"
if [[ -z "$current" || -z "$current_pkgrel" ]]; then
  echo "error: no pkgver/pkgrel in PKGBUILD" >&2
  exit 1
fi

local_deb=""
if [[ $# -gt 0 ]]; then
  [[ -f "$1" ]] || { echo "error: no such file: $1" >&2; exit 1; }
  local_deb="$1"
fi

tmp="$(mktemp)"
headers="$(mktemp)"
trap 'rm -f "$tmp" "$headers"' EXIT

latest_etag=""
if [[ -n "$local_deb" ]]; then
  head -c 131072 "$local_deb" > "$tmp"
else
  curl -fsSL --retry 3 --retry-delay 2 --connect-timeout 30 \
    --range 0-131071 -D "$headers" -o "$tmp" "$LATEST_URL"
  latest_etag="$(awk 'tolower($1)=="etag:" {gsub(/["\r]/, "", $2); etag=$2} END {print etag}' "$headers")"
fi

latest="$(python3 - "$tmp" <<'PY'
import gzip
import io
import lzma
import re
import sys
import tarfile

data = open(sys.argv[1], "rb").read()
if not data.startswith(b"!<arch>\n"):
    sys.exit("error: not a Debian package")

off = 8
while off + 60 <= len(data):
    header = data[off:off + 60]
    name = header[:16].decode("ascii", "replace").strip().rstrip("/")
    size_field = header[48:58].decode("ascii", "replace").strip()
    if not size_field.isdigit():
        sys.exit("error: bad ar header")
    size = int(size_field)
    start = off + 60
    end = start + size
    if name.startswith("control.tar"):
        if end > len(data):
            sys.exit("error: control archive truncated")
        member = data[start:end]
        if name.endswith(".xz"):
            raw = lzma.decompress(member)
        elif name.endswith(".gz"):
            raw = gzip.decompress(member)
        else:
            sys.exit("error: unsupported control compression: " + name)
        with tarfile.open(fileobj=io.BytesIO(raw)) as tf:
            control = None
            for candidate in ("./control", "control"):
                try:
                    f = tf.extractfile(candidate)
                except KeyError:
                    f = None
                if f is not None:
                    control = f.read().decode("utf-8", "replace")
                    break
        if control is None:
            sys.exit("error: no control file")
        m = re.search(r"^Version:\s*(?:[0-9]+:)?([^\s-]+)", control, re.M)
        if not m:
            sys.exit("error: no Version in control")
        version = m.group(1)
        print(version)
        sys.exit(0)
    off = end + (size % 2)

sys.exit("error: no control archive in package")
PY
)"

if [[ ! "$latest" =~ ^[0-9]+\.[0-9]+\.[0-9]+([.+][0-9A-Za-z.+]+)?$ ]]; then
  echo "error: unexpected upstream version: ${latest}" >&2
  exit 1
fi

cmp="$(python3 - "$latest" "$current" <<'PY'
import re
import sys

def parse(v):
    parts = []
    for seg in re.split(r"[.+]", v):
        for tok in re.findall(r"\d+|[A-Za-z]+", seg):
            if tok.isdigit():
                parts.append((1, int(tok)))
            else:
                parts.append((0, tok))
    return parts

a, b = parse(sys.argv[1]), parse(sys.argv[2])
print(1 if a > b else (-1 if a < b else 0))
PY
)"

change_type="none"
update_available="false"
versioned_etag=""

if [[ "$cmp" -eq 1 ]]; then
  change_type="version"
  update_available="true"
elif [[ "$cmp" -eq -1 ]]; then
  echo "warning: upstream version ${latest} is older than PKGBUILD ${current}; ignoring downgrade" >&2
elif [[ -z "$local_deb" ]]; then
  versioned_etag="$(curl -fsSIL --retry 3 --retry-delay 2 --connect-timeout 30 \
    "${RELEASES_URL}/${current}/Qoder-linux-amd64.deb" 2>/dev/null \
    | awk 'tolower($1)=="etag:" {gsub(/["\r]/, "", $2); etag=$2} END {print etag}' || true)"
  if [[ -n "$latest_etag" && -n "$versioned_etag" && "$latest_etag" != "$versioned_etag" ]]; then
    echo "note: /latest/ ETag (${latest_etag}) differs from /${current}/ ETag (${versioned_etag})" >&2
  fi
  if [[ -z "$pinned_etag" || -z "$versioned_etag" ]]; then
    echo "warning: ETag missing, cannot check for same-version rebuild" >&2
  elif [[ "$versioned_etag" != "$pinned_etag" ]]; then
    change_type="repackage"
    update_available="true"
  fi
fi

echo "PKGBUILD version: ${current}-${current_pkgrel}"
echo "Upstream version: ${latest}"
if [[ "$cmp" -eq 0 && -z "$local_deb" ]]; then
  echo "Pinned ETag: ${pinned_etag:-unknown}"
  echo "Versioned ETag: ${versioned_etag:-unknown}"
fi

if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  {
    echo "current=${current}"
    echo "current_pkgrel=${current_pkgrel}"
    echo "latest=${latest}"
    echo "update_available=${update_available}"
    echo "change_type=${change_type}"
  } >> "$GITHUB_OUTPUT"
fi

case "$change_type" in
  version)
    echo "Update available: ${current} -> ${latest}"
    ;;
  repackage)
    echo "Upstream rebuilt ${latest} (ETag changed); pkgrel bump needed."
    ;;
  *)
    echo "Up to date."
    ;;
esac
