#!/usr/bin/env bash
# Compare upstream latest Qoder Desktop with PKGBUILD pkgver.
# Usage: scripts/check-update.sh [local.deb]
set -euo pipefail
cd "$(dirname "$0")/.."

LATEST_URL="${QODER_LATEST_URL:-https://download.qoder.com/qoder-app/releases/latest/Qoder-linux-amd64.deb}"

current="$(sed -nE 's/^pkgver=(.*)$/\1/p' PKGBUILD | head -n1)"
if [[ -z "$current" ]]; then
  echo "error: no pkgver in PKGBUILD" >&2
  exit 1
fi

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

if [[ $# -gt 0 ]]; then
  [[ -f "$1" ]] || { echo "error: no such file: $1" >&2; exit 1; }
  head -c 131072 "$1" > "$tmp"
else
  curl -fsSL --retry 3 --retry-delay 2 --connect-timeout 30 \
    --range 0-131071 -o "$tmp" "$LATEST_URL"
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
        m = re.search(r"^Version:\s*(\S+)", control, re.M)
        if not m:
            sys.exit("error: no Version in control")
        version = re.sub(r"^[0-9]+:", "", m.group(1))
        if "-" in version:
            version = version.rsplit("-", 1)[0]
        print(version)
        sys.exit(0)
    off = end + (size % 2)

sys.exit("error: no control archive in package")
PY
)"

echo "PKGBUILD version: ${current}"
echo "Upstream version: ${latest}"

if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  {
    echo "current=${current}"
    echo "latest=${latest}"
    if [[ "${latest}" != "${current}" ]]; then
      echo "update_available=true"
    else
      echo "update_available=false"
    fi
  } >> "$GITHUB_OUTPUT"
fi

if [[ "${latest}" != "${current}" ]]; then
  echo "Update available: ${current} -> ${latest}"
else
  echo "Up to date."
fi
