#!/usr/bin/env bash
# Remove the mouse Y invert mod again. The game itself is left untouched.
set -uo pipefail

GAME_DEFAULT="$HOME/.local/share/Steam/steamapps/common/MECCHA CHAMELEON"
GAME="${MECCHA_GAME_DIR:-$GAME_DEFAULT}"
PAKS="$GAME/Chameleon/Content/Paks"
MODNAME="pakchunk99-Windows_P"

printf '\n\033[1mMECCHA CHAMELEON - remove mod\033[0m\n'

found=0
for ext in utoc ucas pak; do
    f="$PAKS/$MODNAME.$ext"
    if [ -f "$f" ]; then
        rm -f "$f" && printf '  \033[32m-\033[0m %s.%s removed\n' "$MODNAME" "$ext"
        found=1
    fi
done

if [ "$found" -eq 0 ]; then
    printf '  Nothing found - the mod is not installed.\n'
else
    printf '\nDone. Controls are back to their original state.\n'
fi
echo
read -rp "Press Enter to close..."
