#!/bin/sh
# vectorize-cli installer — deteksi OS/distro, skip jika sudah ada.
# Usage: ./install.sh
set -eu

have() { command -v "$1" >/dev/null 2>&1; }
OS="$(uname -s)"
echo "Detected: $OS"

cd "$(dirname "$0")"   # jalankan dari folder repo supaya `cp vectorize` selalu ketemu

SUDO=sudo
[ "$(id -u)" = 0 ] && SUDO=""

pick_uv() {
  have uv && return 0
  echo "-> uv belum ada, install uv..."
  case "$OS" in
    Darwin)
      have brew && brew install uv
      ;;
    Linux)
      if have dnf; then
        $SUDO dnf install -y uv
      elif have pacman; then
        $SUDO pacman -S --noconfirm --needed uv
      fi
      ;;
    MINGW*|MSYS*|CYGWIN*)
      winget install --id=astral-sh.uv -e || powershell -ExecutionPolicy ByPass -c "irm https://astral.sh/uv/install.ps1 | iex"
      ;;
  esac
  # fallback universal: installer resmi Astral, pasang ke ~/.local/bin
  if ! have uv && have curl; then
    curl -LsSf https://astral.sh/uv/install.sh | sh
  fi
  export PATH="$HOME/.local/bin:$PATH"
  have uv
}

warm_vtracer_uv() {
  # vtracer di PyPI cuma library (tanpa CLI), jadi `uv tool install` tidak bisa.
  # `vectorize -c` memanggilnya lewat `uv run --with vtracer`; di sini kita
  # pre-download supaya run pertama tidak lambat.
  uv run --quiet --no-project --with 'vtracer>=1' python -c 'import vtracer' && {
    echo "-> vtracer siap via uv (dipakai otomatis oleh vectorize -c)"
    return 0
  }
  echo "-> uv gagal menyiapkan vtracer; coba manual: uv run --no-project --with vtracer python -c 'import vtracer'" >&2
  return 1
}

install_binaries() {
  have magick || have convert || need_magick=1
  have potrace || need_potrace=1
  [ -z "${need_magick:-}${need_potrace:-}" ] && { echo "-> ImageMagick + potrace sudah ada (skip)"; return 0; }
  case "$OS" in
    Darwin)
      if ! have brew; then
        echo "Homebrew tidak ada; install manual lalu jalankan ulang installer ini:" >&2
        echo "  https://brew.sh  ->  brew install imagemagick potrace" >&2
        return 0
      fi
      brew install imagemagick potrace || echo "-> brew gagal; install manual: brew install imagemagick potrace" >&2
      ;;
    Linux)
      if have apt; then
        $SUDO apt update && $SUDO apt install -y imagemagick potrace || echo "-> apt gagal; manual: $SUDO apt install imagemagick potrace" >&2
      elif have dnf; then
        $SUDO dnf install -y ImageMagick potrace || echo "-> dnf gagal; manual: $SUDO dnf install ImageMagick potrace" >&2
      elif have pacman; then
        $SUDO pacman -S --noconfirm --needed imagemagick potrace || echo "-> pacman gagal; manual: sudo pacman -S imagemagick potrace" >&2
      else
        echo "distro tak dikenal, install ImageMagick + potrace manual. tool tetap dipasang ke ~/.local/bin" >&2
      fi
      ;;
    MINGW*|MSYS*|CYGWIN*)
      echo "Windows: jalankan windows\\install-vectorize.bat --deps (winget + uv otomatis)" >&2
      return 0
      ;;
  esac
}

try_vtracer_uv() {
  if pick_uv; then
    warm_vtracer_uv && return 0
  else
    echo "-> uv tidak ketemu" >&2
  fi
  # fallback: CLI Rust asli, kalau toolchain cargo sudah ada
  if have cargo; then
    echo "-> coba cargo install vtracer..."
    cargo install vtracer && return 0
  fi
  echo "-> vtracer tidak tersedia; mode -c butuh dia. manual: install uv (https://astral.sh/uv) atau cargo install vtracer" >&2
}

install_vtracer() {
  have vtracer && { echo "-> vtracer sudah ada (skip)"; return 0; }
  if [ "$OS" = Linux ]; then
    for aur in paru yay; do
      have "$aur" || continue
      "$aur" -S --noconfirm vtracer-bin && return 0
      "$aur" -S --noconfirm vtracer && return 0
      break
    done
  fi
  try_vtracer_uv
}

install_binaries
install_vtracer

BIN="$HOME/.local/bin"
mkdir -p "$BIN"
cp vectorize "$BIN/vectorize"
chmod +x "$BIN/vectorize"
echo "-> vectorize terpasang di $BIN/vectorize"

# bash-parity: pastikan `vectorize` bisa dipanggil satu baris dari shell baru.
case ":$PATH:" in
  *":$BIN:"*) ;;
  *)
    SHELL_RC="rc"
    case "${SHELL:-}" in
      */zsh) SHELL_RC="zshrc" ;;
      */bash) SHELL_RC="bashrc" ;;
    esac
    echo "CATATAN: $BIN belum ada di PATH. tambahkan, mis:"
    echo "  echo 'export PATH=\"\$HOME/.local/bin:\$PATH\"' >> ~/$SHELL_RC"
    ;;
esac

echo "Done."
