# qoder-desktop-arch

Arch Linux packaging for Qoder Desktop, the agent app from qoder.com. It
repackages the official `.deb` as `qoder-desktop`.

Qoder Desktop is a different product from Qoder IDE. The AUR `qoder` package is
the old, unmaintained IDE package. Installing the Desktop `.deb` with debtap
also created a package named `qoder`, so AUR helpers replaced it with the IDE.
This package uses a separate name and declares the conflicts itself.

## Package

- Name: `qoder-desktop`
- Source: official `Qoder-linux-amd64.deb`, pinned to a versioned URL
- Installed to `/opt/Qoder` with the bundled Electron runtime
- Conflicts: `qoder`, `qoder-bin`, `qoder-agent`
- Can be installed next to `qoder-ide`
- License: proprietary (`LicenseRef-custom`), packaging files are MIT

Version and checksums are in `PKGBUILD`.

## Install

```bash
sudo pacman -S --needed base-devel
git clone https://github.com/acidtib/qoder-desktop-arch.git
cd qoder-desktop-arch
makepkg -si
```

Remove an old debtap package first if it is still installed:

```bash
sudo pacman -Rns qoder
```

Uninstall:

```bash
sudo pacman -Rns qoder-desktop
```

User settings in `~/.config/com.qoder.app.stable` and `~/.qoder` are left alone.

## What the PKGBUILD does

- Downloads the pinned upstream deb and checks its sha256.
- Checks the deb control version matches `pkgver`.
- Copies the `/opt/Qoder` bundle as shipped, including Electron.
- Makes `chrome-sandbox` setuid 4755, same as the Debian postinst.
- Removes group/other write bits that upstream sets on some files.
- Creates the `/usr/bin/qoder` symlink.
- Installs the desktop file, icons, changelog, and Qoder terms.

Dependencies come from the deb control file plus the ELF NEEDED libraries.
`nodejs` and `python` are included for helper scripts shipped in the app.
Optional packages are `libappindicator-gtk3`, `bash`, and `zsh`.

## Automation

Workflows use Sengi runners (Basic).

- `update.yml` checks upstream every 4 hours and on manual dispatch. If there is
  a new version it updates `PKGBUILD`, builds and validates the package in an
  `archlinux:base-devel` container, then opens a pull request. A rebuilt deb
  with the same version is detected by ETag and bumps `pkgrel` instead.
- `ci.yml` builds and validates on push and pull request.
- `publish-aur.yml` pushes `PKGBUILD`, `.SRCINFO`, and `LICENSE.qoder` to the
  `qoder-desktop` AUR repository on pushes to `main` when the
  `AUR_PUBLISH_ENABLED` repository variable is set to `true` (requires the
  `AUR_SSH_PRIVATE_KEY` secret; also runnable via `workflow_dispatch`).

Scripts:

- `scripts/check-update.sh` compares the latest upstream version and ETag with PKGBUILD
- `scripts/fetch-source.sh` downloads the deb for the current `pkgver` and checks its sha256
- `scripts/update-pkgbuild.sh <version>` downloads that version and updates PKGBUILD
  (same version with new bytes bumps `pkgrel`)
- `scripts/run-arch-ci.sh` builds and validates in a clean Arch container
- `scripts/publish-aur.sh [--dry-run]` syncs the packaging files to the AUR repository

Local update:

```bash
./scripts/update-pkgbuild.sh 0.6.13
./scripts/run-arch-ci.sh
git add PKGBUILD .SRCINFO
git commit -m "Update qoder-desktop to 0.6.13"
```

`run-arch-ci.sh` needs Docker or Podman.

## Notes

Qoder sometimes writes its own `~/.local/share/applications/qoder.desktop`.
That file also points to `/opt/Qoder/qoder` and works with this package.

## License

Packaging files are MIT licensed, see `LICENSE`. Qoder Desktop is proprietary
software under the Qoder Terms of Service in `LICENSE.qoder`, from
https://qoder.com/product-service.
