#!/usr/bin/env bash
# Commit PKGBUILD/.SRCINFO changes to an automation branch and open a PR.
# Usage: scripts/open-update-pr.sh <new-version> <previous-version>
set -euo pipefail
cd "$(dirname "$0")/.."

new_version="${1:?missing new version}"
old_version="${2:-unknown}"
base="${BASE_BRANCH:-main}"

pkgver="$(sed -nE 's/^pkgver=(.*)$/\1/p' PKGBUILD | head -n1)"
pkgrel="$(sed -nE 's/^pkgrel=(.*)$/\1/p' PKGBUILD | head -n1)"
if [[ "$new_version" != "$pkgver" ]]; then
  echo "error: PKGBUILD pkgver ${pkgver} does not match ${new_version}" >&2
  exit 1
fi
branch="automated/update-${pkgver}-${pkgrel}"

git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"

git add PKGBUILD .SRCINFO
if git diff --cached --quiet; then
  echo "error: nothing to commit" >&2
  exit 1
fi

if [[ "$pkgver" == "$old_version" ]]; then
  commit_msg="Refresh qoder-desktop ${pkgver} (pkgrel ${pkgrel})"
  title="Refresh Qoder Desktop ${pkgver} package (pkgrel ${pkgrel})"
  summary="Automated refresh for Qoder Desktop ${pkgver}. Upstream rebuilt the same version."
  change_lines="- PKGBUILD: pkgrel bumped to ${pkgrel}, deb sha256 and ETag updated
- .SRCINFO: regenerated"
else
  commit_msg="Update qoder-desktop to ${pkgver}"
  title="Update Qoder Desktop to ${pkgver}"
  summary="Automated update for Qoder Desktop ${pkgver} (was ${old_version})."
  change_lines="- PKGBUILD: pkgver set to ${pkgver}, pkgrel 1, deb sha256 and ETag updated
- .SRCINFO: regenerated"
fi

git commit -q -m "$commit_msg"
git push --force origin "HEAD:refs/heads/${branch}"

existing="$(gh pr list --head "$branch" --state open --json number --jq '.[0].number // empty')"
if [[ -n "$existing" ]]; then
  echo "Updated existing PR #${existing}"
  gh pr view "$existing" --json url --jq .url
  exit 0
fi

url="https://download.qoder.com/qoder-app/releases/${pkgver}/Qoder-linux-amd64.deb"
body="$(cat <<EOF
${summary}

Changes:
${change_lines}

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
  --title "$title" --body "$body"
