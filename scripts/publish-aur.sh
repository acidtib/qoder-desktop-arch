#!/usr/bin/env bash
# Sync PKGBUILD, .SRCINFO, and LICENSE.qoder to the AUR repository.
# Usage: scripts/publish-aur.sh [--dry-run]
set -euo pipefail
cd "$(dirname "$0")/.."

dry_run=false
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run)
      dry_run=true
      shift
      ;;
    *)
      echo "usage: $0 [--dry-run]" >&2
      exit 64
      ;;
  esac
done

pkgname="$(sed -nE 's/^pkgname=(.*)$/\1/p' PKGBUILD | head -n1)"
pkgver="$(sed -nE 's/^pkgver=(.*)$/\1/p' PKGBUILD | head -n1)"
pkgrel="$(sed -nE 's/^pkgrel=(.*)$/\1/p' PKGBUILD | head -n1)"
if [[ -z "$pkgname" || -z "$pkgver" || -z "$pkgrel" ]]; then
  echo "error: could not read pkgname/pkgver/pkgrel from PKGBUILD" >&2
  exit 1
fi

aur_files=(PKGBUILD .SRCINFO LICENSE.qoder)
for f in "${aur_files[@]}"; do
  if [[ ! -f "$f" ]]; then
    echo "error: missing required AUR file: ${f}" >&2
    exit 1
  fi
done

if ! grep -Fqx "pkgbase = ${pkgname}" .SRCINFO \
  || ! grep -Fqx $'\t'"pkgver = ${pkgver}" .SRCINFO \
  || ! grep -Fqx $'\t'"pkgrel = ${pkgrel}" .SRCINFO; then
  echo "error: .SRCINFO metadata does not match PKGBUILD (${pkgname} ${pkgver}-${pkgrel})" >&2
  exit 1
fi

if command -v makepkg >/dev/null 2>&1; then
  if ! makepkg --printsrcinfo | diff -u .SRCINFO -; then
    echo "error: .SRCINFO is out of sync with PKGBUILD" >&2
    exit 1
  fi
fi

aur_repo="${AUR_REPO_URL:-ssh://aur@aur.archlinux.org/${pkgname}.git}"
workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT

echo "==> Cloning ${aur_repo}"
git clone "$aur_repo" "$workdir/aur"

git -C "$workdir/aur" checkout -B master

# Remove any tracked files that should not be in the AUR repository.
while IFS= read -r -d '' tracked; do
  keep=false
  for f in "${aur_files[@]}"; do
    if [[ "$tracked" == "$f" ]]; then
      keep=true
      break
    fi
  done
  if [[ "$keep" == false ]]; then
    git -C "$workdir/aur" rm -q -- "$tracked"
  fi
done < <(git -C "$workdir/aur" ls-files -z)

for f in "${aur_files[@]}"; do
  cp "$f" "$workdir/aur/$f"
done

git -C "$workdir/aur" add "${aur_files[@]}"

if git -C "$workdir/aur" diff --cached --quiet; then
  echo "AUR package ${pkgname} is already up to date (${pkgver}-${pkgrel})."
  exit 0
fi

git_name="${AUR_GIT_NAME:-$(git config user.name || true)}"
git_email="${AUR_GIT_EMAIL:-$(git config user.email || true)}"
git -C "$workdir/aur" config user.name "${git_name:-acidtib}"
git -C "$workdir/aur" config user.email "${git_email:-acidtib@proton.me}"

if git -C "$workdir/aur" rev-parse --verify HEAD >/dev/null 2>&1; then
  commit_msg="Update ${pkgname} to ${pkgver}-${pkgrel}"
else
  commit_msg="Initial upload: ${pkgname} ${pkgver}-${pkgrel}"
fi

git -C "$workdir/aur" commit -m "$commit_msg"

if [[ "$dry_run" == true ]]; then
  echo "==> Dry run; not pushing to ${aur_repo}"
  git -C "$workdir/aur" show --stat
  exit 0
fi

echo "==> Pushing ${pkgname} ${pkgver}-${pkgrel} to AUR"
git -C "$workdir/aur" push origin master
