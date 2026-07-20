#!/usr/bin/env bash
# Invert the mouse Y axis in MECCHA CHAMELEON (Linux / Proton).
# Rebuilds the mod from your own game files, so it also works after updates.
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GAME_DEFAULT="$HOME/.local/share/Steam/steamapps/common/MECCHA CHAMELEON"
GAME="${MECCHA_GAME_DIR:-$GAME_DEFAULT}"
PAKS="$GAME/Chameleon/Content/Paks"
MODNAME="pakchunk99-Windows_P"
TOOLS="${XDG_DATA_HOME:-$HOME/.local/share}/meccha-invert-y/tools"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

RETOC_URL="https://github.com/trumank/retoc/releases/download/v0.1.5/retoc_cli-x86_64-unknown-linux-gnu.tar.xz"

say()  { printf '\n\033[1m%s\033[0m\n' "$*"; }
ok()   { printf '  \033[32m+\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*"; }
die()  { printf '\n\033[31mAborted:\033[0m %s\n\n' "$*"; read -rp "Press Enter to close..."; exit 1; }

say "MECCHA CHAMELEON - invert mouse Y axis"

for cmd in curl tar python3 sha256sum; do
    command -v "$cmd" >/dev/null || die "'$cmd' is required but not installed."
done

[ -d "$PAKS" ] || die "Game folder not found: $PAKS
If the game lives somewhere else, start the script like this:
  MECCHA_GAME_DIR=\"/path/to/game\" \"$0\""
ok "game found"

# --- provide the tool --------------------------------------------------------
RETOC="$TOOLS/retoc"
if [ ! -x "$RETOC" ]; then
    say "Downloading retoc (one time only)"
    mkdir -p "$TOOLS"
    ( cd "$TOOLS" \
      && curl -sSL -O "$RETOC_URL" \
      && curl -sSL -O "$RETOC_URL.sha256" \
      && sha256sum -c "$(basename "$RETOC_URL").sha256" >/dev/null ) \
        || die "download failed (no internet?)"
    tar xf "$TOOLS/$(basename "$RETOC_URL")" -C "$TOOLS"
    ln -sf "$TOOLS/retoc_cli-x86_64-unknown-linux-gnu/retoc" "$RETOC"
    ok "retoc ready (checksum verified)"
else
    ok "retoc already present"
fi

# --- extract the asset -------------------------------------------------------
# Remove any previous build first: retoc reads the whole folder, otherwise it
# would pick up the already patched mod instead of the pristine original and
# carry a stale version forward after a game update.
for ext in utoc ucas pak; do
    if [ -f "$PAKS/$MODNAME.$ext" ]; then
        rm -f "$PAKS/$MODNAME.$ext"
        warn "removed previous build $MODNAME.$ext"
    fi
done

# Note: pass the whole Paks folder, not the single .utoc - the script objects
# live in global.utoc and retoc needs them to resolve imports.
say "Extracting asset from the game"
mkdir -p "$WORK/extract"
( cd "$WORK" && "$RETOC" to-legacy -f IMC_Default_FirstPerson --no-shaders \
    --version UE5_6 "$PAKS" "$WORK/extract" ) >/dev/null 2>&1 \
    || die "extraction failed"
ASSET="$WORK/extract/Chameleon/Content/FirstPerson/Input/IMC_Default_FirstPerson"
[ -f "$ASSET.uexp" ] || die "asset not found in the game - different version?"
ok "IMC_Default_FirstPerson extracted"

# --- patch -------------------------------------------------------------------
say "Flipping the Y axis"
python3 "$HERE/patch_imc.py" "$ASSET" || die "patch failed"

# --- repack ------------------------------------------------------------------
say "Building mod container"
mkdir -p "$WORK/out"
( cd "$WORK" && "$RETOC" to-zen --version UE5_6 \
    "$WORK/extract" "$WORK/out/$MODNAME.utoc" ) >/dev/null 2>&1 \
    || die "repacking failed"
[ -f "$WORK/out/$MODNAME.utoc" ] || die "container was not created"
ok "container built"

# --- install -----------------------------------------------------------------
say "Installing"
for ext in utoc ucas pak; do
    [ -f "$WORK/out/$MODNAME.$ext" ] && cp "$WORK/out/$MODNAME.$ext" "$PAKS/"
done
ok "copied to $PAKS"

say "Done."
echo "  To remove: run uninstall.sh"
echo "  After every game update: run this script again."
echo
read -rp "Press Enter to close..."
