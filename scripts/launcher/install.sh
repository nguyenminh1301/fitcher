#!/bin/sh
# Installs the `fitcher` command for Linux and macOS:
#   curl -fsSL https://raw.githubusercontent.com/nguyenminh1301/fitcher/main/scripts/launcher/install.sh | sh
# It downloads one shell script into ~/.local/bin and changes nothing else.
# FITCHER_REF picks the branch or tag to download from; FITCHER_INSTALL_DIR picks the folder.
set -eu

REF=${FITCHER_REF:-main}
DIR=${FITCHER_INSTALL_DIR:-$HOME/.local/bin}
SOURCE="https://raw.githubusercontent.com/nguyenminh1301/fitcher/${REF}/scripts/launcher/fitcher.sh"

fetch() {
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL "$1" -o "$2"
    elif command -v wget >/dev/null 2>&1; then
        wget -qO "$2" "$1"
    else
        echo "fitcher: install curl or wget first." >&2
        exit 1
    fi
}

mkdir -p "$DIR"
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
fetch "$SOURCE" "$tmp"
head -n 1 "$tmp" | grep -q '^#!/bin/sh' || { echo "fitcher: the download is not the launcher script." >&2; exit 1; }
install -m 0755 "$tmp" "$DIR/fitcher"

echo "Installed $DIR/fitcher"
case ":$PATH:" in
    *":$DIR:"*) ;;
    *) echo "Add $DIR to your PATH, for example: export PATH=\"$DIR:\$PATH\"" ;;
esac
echo "Next: fitcher start"
