#!/bin/bash
# Copy the exhibit's D: files (app, playlist, slides, sounds) onto the mounted
# Audrey card, without reflashing. The boot region and the AUTOEXEC hook are
# not touched, so this works whether the Audrey boots from the card or from
# its internal flash. Only files that differ are copied; each is verified.
#
# Usage: bash scripts/update-audrey-card.sh
# Build the screens first: python3 src/audrey-app/make_screens.py (and
# make_sounds.py only if you want sound). This script assembles AUDREY.COM
# itself. BMP and WAV files on the card that are no longer in the exhibit
# folder are removed.
set -euo pipefail

project_dir="$(cd "$(dirname "$0")/.." && pwd)"
src="$project_dir/src/audrey-app/exhibit"
card="${AUDREY_CARD:-/Volumes/AUDREYLOG}"

if [[ ! -f "$card/LOGDISK.TXT" ]]; then
  echo "No Audrey card mounted at $card (its D: drive has LOGDISK.TXT)." >&2
  exit 1
fi

stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
nasm -f bin -o "$stage/AUDREY.COM" "$src/AUDREY.ASM"
for f in "$src"/*; do
  name=$(basename "$f")
  case "${name##*.}" in
    ASM) ;;
    BAT|TXT) sed $'s/\r$//; s/$/\r/' "$f" > "$stage/$(echo "$name" | tr a-z A-Z)" ;;
    *) cp "$f" "$stage/$(echo "$name" | tr a-z A-Z)" ;;
  esac
done

changed=0
for f in "$stage"/*; do
  name=$(basename "$f")
  if ! cmp -s "$f" "$card/$name"; then
    cp -X "$f" "$card/$name"           # -X: no macOS metadata files
    changed=$((changed + 1))
    echo "updated $name"
  fi
done
rm -f "$card"/._*                     # AppleDouble files the Audrey would see
for f in "$card"/*.WAV "$card"/*.BMP; do  # screens and sounds taken out of the exhibit
  [[ -e "$f" && ! -e "$stage/$(basename "$f")" ]] || continue
  rm "$f"
  echo "removed $(basename "$f")"
done
sync
for f in "$stage"/*; do
  cmp -s "$f" "$card/$(basename "$f")" || { echo "VERIFY FAILED: $(basename "$f")" >&2; exit 1; }
done
echo "Card D: matches src/audrey-app/exhibit ($changed file(s) changed). Eject with: diskutil eject /dev/disk6"
