# Maintainer: Dany
#
# Builds the package from this source folder (no download):
#   makepkg -si

pkgname=nhlscores
pkgver=0.2.0
pkgrel=1
pkgdesc="NHL scores in a bar on the edge of the screen (KDE Plasma, COSMIC, Wayland)"
arch=('any')
url="https://github.com/polpodan/nhlscrores"
license=('GPL-3.0-or-later')
depends=(
  'python'
  'pyside6'
  'qt6-base'
  'qt6-declarative'
  'qt6-wayland'
  'qt6-svg'
  'layer-shell-qt'
)
optdepends=(
  'qt6-multimedia: goal sounds'
  'libnotify: desktop notifications for goals'
)
makedepends=(
  'python-build'
  'python-installer'
  'python-setuptools'
  'python-wheel'
)
source=()
sha256sums=()

prepare() {
  # Work on a copy, so the build leaves the source folder untouched.
  rm -rf "$srcdir/$pkgname"
  mkdir -p "$srcdir/$pkgname"
  cp -r "$startdir/nhlscores" "$startdir/packaging" "$startdir/pyproject.toml" \
        "$startdir/README.md" "$startdir/LICENSE" "$srcdir/$pkgname/"
  find "$srcdir/$pkgname" -name '__pycache__' -type d -prune -exec rm -rf {} +
}

build() {
  cd "$srcdir/$pkgname"
  python -m build --wheel --no-isolation
}

package() {
  cd "$srcdir/$pkgname"
  python -m installer --destdir="$pkgdir" dist/*.whl
  install -Dm644 packaging/org.dany.nhlscores.desktop \
    "$pkgdir/usr/share/applications/org.dany.nhlscores.desktop"
  install -Dm644 README.md "$pkgdir/usr/share/doc/$pkgname/README.md"
}
