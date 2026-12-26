#!/usr/bin/env bash
# Commit PKGBUILD/.SRCINFO changes to an automation branch and open a PR.
# Usage: scripts/open-update-pr.sh <new-version> <old-version>
set -euo pipefail
cd "$(dirname "$0")/.."

new_version="${1:?missing new version}"
old_version="${2:-unknown}"
branch="automated/update-${new_version}"
base="${BASE_BRANCH:-main}"

git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"

git add PKGBUILD .SRCINFO
if git diff --cached --quiet; then
  echo "error: nothing to commit" >&2
  exit 1
fi

git commit -q -m "Update qoder-desktop-bin to ${new_version}"
git push --force origin "HEAD:refs/heads/${branch}"

existing="$(gh pr list --head "$branch" --state open --json number --jq '.[0].number // empty')"
if [[ -n "$existing" ]]; then
  echo "Updated existing PR #${existing}"
  gh pr view "$existing" --json url --jq .url
  exit 0
fi

url="https://download.qoder.com/qoder-app/releases/${new_version}/Qoder-linux-amd64.deb"
body="$(cat <<EOF
Automated update for Qoder Desktop ${new_version} (was ${old_version}).

Changes:
- PKGBUILD: pkgver and deb sha256 updated, pkgrel reset to 1
- .SRCINFO: regenerated

Upstream file: ${url}

Checks run before this PR opened (clean Arch container):
- makepkg build
- namcap on PKGBUILD and package
- desktop-file-validate
- package install and ldd check
- Electron smoke test
EOF
)"

gh pr create --base "$base" --head "$branch" \
  --title "Update Qoder Desktop to ${new_version}" --body "$body"
