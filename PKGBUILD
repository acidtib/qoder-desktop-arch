# Maintainer: acidtib <acidtib@proton.me>

pkgname=qoder-desktop
_pkgname=Qoder
pkgver=0.6.14
pkgrel=1
pkgdesc='Agent workbench for human and AI software teams (official bundled binary)'
arch=('x86_64')
url='https://qoder.com/'
license=('LicenseRef-custom')
# ELF NEEDED libraries plus extra libs from the deb Depends field.
depends=(
  'alsa-lib'
  'at-spi2-core'
  'cairo'
  'curl'
  'dbus'
  'expat'
  'glib2'
  'gtk3'
  'libcups'
  'libnotify'
  'libsecret'
  'libx11'
  'libxcb'
  'libxcomposite'
  'libxdamage'
  'libxext'
  'libxfixes'
  'libxkbcommon'
  'libxrandr'
  'libxss'
  'libxtst'
  'mesa'
  'nodejs'
  'nspr'
  'nss'
  'pango'
  'python'
  'systemd-libs'
  'util-linux-libs'
  'xdg-utils'
)
optdepends=(
  'libappindicator-gtk3: system tray icon support'
  'bash: shell integration'
  'zsh: shell integration'
)
provides=('qoder')
conflicts=(
  'qoder'
  'qoder-bin'
  'qoder-agent'
)
options=('!strip' '!debug' '!emptydirs')
source=(
  'LICENSE.qoder'
  "${pkgname}-${pkgver}-${pkgrel}-amd64.deb::https://download.qoder.com/qoder-app/releases/${pkgver}/${_pkgname}-linux-amd64.deb"
)
noextract=("${pkgname}-${pkgver}-${pkgrel}-amd64.deb")
sha256sums=(
  'd185526b26c5dd44e1e9cb9338d103ef41ecb23d69dda8fddd7b41a04200a3cd'
  '43f2a3231b2cad6d899e8a7cff5af573186977c09ee79f7b7be6c4bca8f66beb'
)
# ETag of the pinned deb, used to detect same-version rebuilds.
_deb_etag='008661158FA5829DF03972ABAB6A3621'

prepare() {
  local _extract="${srcdir}/extract"

  rm -rf "${_extract}"
  mkdir -p "${_extract}/ar" "${_extract}/control" "${_extract}/root"

  bsdtar -xf "${srcdir}/${pkgname}-${pkgver}-${pkgrel}-amd64.deb" -C "${_extract}/ar"
  bsdtar -xf "${_extract}"/ar/control.tar.* -C "${_extract}/control"
  bsdtar -xf "${_extract}"/ar/data.tar.* -C "${_extract}/root"

  # Check the deb version matches pkgver.
  local _debver
  _debver="$(sed -nE 's/^Version:[[:space:]]*([0-9]+:)?([^[:space:]-]+).*/\2/p' \
    "${_extract}/control/control" | head -n1)"
  if [[ "${_debver}" != "${pkgver}" ]]; then
    echo "ERROR: upstream .deb version '${_debver}' does not match pkgver '${pkgver}'" >&2
    return 1
  fi

  # Stop if upstream changes the layout we expect.
  local _required=(
    'opt/Qoder/qoder'
    'opt/Qoder/chrome-sandbox'
    'opt/Qoder/resources/app.asar'
    'usr/share/applications/qoder.desktop'
    'usr/share/doc/qoder/changelog.gz'
  )
  local _path
  for _path in "${_required[@]}"; do
    if [[ ! -e "${_extract}/root/${_path}" ]]; then
      echo "ERROR: missing expected file in upstream .deb: ${_path}" >&2
      return 1
    fi
  done
}

package() {
  local _root="${srcdir}/extract/root"

  # Copy the app bundle as shipped.
  install -d "${pkgdir}/opt"
  cp -a --no-preserve=ownership "${_root}/opt/Qoder" "${pkgdir}/opt/"
  # Some upstream files are world-writable.
  chmod -R go-w "${pkgdir}/opt/Qoder"
  # Debian postinst makes this setuid root.
  chmod 4755 "${pkgdir}/opt/Qoder/chrome-sandbox"

  install -Dm644 "${_root}/usr/share/applications/qoder.desktop" \
    "${pkgdir}/usr/share/applications/qoder.desktop"

  install -d "${pkgdir}/usr/share/icons"
  cp -a --no-preserve=ownership "${_root}/usr/share/icons/." "${pkgdir}/usr/share/icons/"
  chmod -R go-w "${pkgdir}/usr/share/icons"

  install -Dm644 "${_root}/usr/share/doc/qoder/changelog.gz" \
    "${pkgdir}/usr/share/doc/${pkgname}/changelog.gz"

  # Same link the Debian postinst creates.
  install -dm755 "${pkgdir}/usr/bin"
  ln -s /opt/Qoder/qoder "${pkgdir}/usr/bin/qoder"

  install -Dm644 "${srcdir}/LICENSE.qoder" \
    "${pkgdir}/usr/share/licenses/${pkgname}/LICENSE"
}
