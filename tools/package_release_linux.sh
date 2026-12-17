#!/usr/bin/env bash
# Stage a ready-to-run Linux release from a finished build (tools/build-linux.sh) and pack it as a .tar.gz (which keeps the
# programs executable, unlike a zip).
#
# The same rules as tools/package_release.sh: the launcher, the game program and the files it reads beside itself; no disc
# images, saves, settings or controls from this machine, cover art, sources or generated C++. The first Play asks for the
# player's own disc image.
#
# Usage (from the repository root, after tools/build-linux.sh):
#   bash tools/package_release_linux.sh [--version 0.2]
# Output: dist/MC1Recomp-<version>-linux-x86_64/ and the same name + .tar.gz
#
# The player needs SDL2 (Arch: sdl2-compat), a Vulkan driver, and a CPU with AVX2 if the build machine had it (the build
# uses -mavx2 then; build with PS2_AVX2=0 for a release that runs on any x86-64 CPU). wgpu-native is linked in.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
VERSION=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --version) VERSION="${2:?}"; shift 2 ;;
    *) echo "error: unknown argument $1" >&2; exit 1 ;;
  esac
done
[[ -n "$VERSION" ]] || VERSION="$(git describe --tags --always 2>/dev/null || echo dev)"
VERSION="${VERSION#v}"
ARCH="$(uname -m)"
NAME="MC1Recomp-$VERSION-linux-$ARCH"
STAGE="dist/$NAME"
TK=ps2-native-recomp
BUILD="$TK/build/native-mc1"
GAME="$TK/games/mc1"

for need in hub/mc1recomp.sh "$BUILD/ps2run" "$GAME/patches.txt" \
            mc1-options/widescreen.txt mc1-options/widescreen43.txt mc1-options/menus43.txt mc1-options/60fps.txt; do
  [[ -f "$need" ]] || { echo "error: $need is missing; run tools/build-linux.sh first" >&2; exit 1; }
done
grep -q 'host/window\.cpp' "$BUILD/build.ninja" 2> /dev/null || { echo "error: $BUILD/ps2run has no window (built without SDL2)" >&2; exit 1; }
avx2=no
grep -q -- '-mavx2' "$BUILD/.port-config" 2> /dev/null && avx2=yes

rm -rf "$STAGE" "dist/$NAME.tar.gz"
mkdir -p "$STAGE/game/build/native-mc1" "$STAGE/game/games/mc1" "$STAGE/mc1-options" "$STAGE/licenses"
install -m 755 hub/mc1recomp.sh "$STAGE/MC1Recomp.sh"
# games.txt with the game program at game/build/native-mc1 (the toolkit folder is "game" in the release)
sed 's#|ps2-native-recomp/build/native-mc1/ps2run.exe|#|game/build/native-mc1/ps2run|#' hub/games.txt > "$STAGE/games.txt"
grep -q '|game/build/native-mc1/ps2run|' "$STAGE/games.txt" || { echo "error: games.txt was not rewritten" >&2; exit 1; }
install -m 755 "$BUILD/ps2run" "$STAGE/game/build/native-mc1/"
strip --strip-unneeded "$STAGE/game/build/native-mc1/ps2run" 2> /dev/null || true
cp "$GAME/patches.txt" "$STAGE/game/games/mc1/"
cp mc1-options/widescreen.txt mc1-options/widescreen43.txt mc1-options/menus43.txt mc1-options/60fps.txt "$STAGE/mc1-options/"

# a desktop entry that finds the folder it is in when it is started from there; install.sh writes one with the real path
cat > "$STAGE/install-desktop-entry.sh" << 'EOF'
#!/bin/sh
# Adds Midnight Club: Street Racing to your applications menu (for this folder; run it again if you move the folder).
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$HOME/.local/share/applications"
cat > "$HOME/.local/share/applications/mc1recomp.desktop" << DESKTOP
[Desktop Entry]
Type=Application
Name=Midnight Club: Street Racing
Comment=MC1Recomp: Midnight Club (PS2) as a native Linux program
Exec="$here/MC1Recomp.sh"
Path=$here
Icon=applications-games
Terminal=false
Categories=Game;
Actions=Settings;

[Desktop Action Settings]
Name=Settings
Exec="$here/MC1Recomp.sh" --settings
DESKTOP
echo "added to your applications menu: $HOME/.local/share/applications/mc1recomp.desktop"
EOF
chmod 755 "$STAGE/install-desktop-entry.sh"

cp LICENSE "$STAGE/licenses/MC1Recomp-LICENSE.txt"
cp "$TK/LICENSE" "$STAGE/licenses/ps2-native-recomp-LICENSE.txt"
cat > "$STAGE/licenses/OTHER-NOTICES.txt" <<'EOF'
SDL2 (not included: the system's libSDL2, https://libsdl.org): zlib license, Copyright (C) 1997-2024 Sam Lantinga.
wgpu-native (built into ps2run, https://github.com/gfx-rs/wgpu-native): MIT or Apache-2.0, Copyright the wgpu developers.
AMD FidelityFX Super Resolution 1.0: MIT, Copyright (c) 2021 Advanced Micro Devices, Inc. (the FSR picture mode is
  written after AMD's published shaders).
Widescreen 16:9 (PeterDelta) and 60 FPS (asasega) come from the PCSX2 community patches,
  https://github.com/PCSX2/pcsx2_patches.
EOF

cat > "$STAGE/START_HERE.txt" <<EOF
MC1Recomp $VERSION for Linux ($ARCH)

Midnight Club: Street Racing (PS2, 2000) as a native Linux program. Unofficial fan project; not affiliated with or endorsed by
Rockstar Games, Take-Two Interactive or Sony Interactive Entertainment.

You need your own disc image of Midnight Club: Street Racing (USA, SLUS-20063) as an .iso. Nothing from the game's disc is included
here. The game is on a CD: a .chd can be unpacked with MAME's chdman,
  chdman extractcd -i "Midnight Club.chd" -o "Midnight Club.cue" -ob "Midnight Club.iso"
which writes the data track as 2048-byte sectors (MODE1/2048), an .iso the launcher takes.

Needs 64-bit Linux, SDL2 and a Vulkan driver$([ "$avx2" = yes ] && echo ', and a CPU with AVX2'). On Arch:
  sudo pacman -S --needed sdl2-compat vulkan-icd-loader zenity python
plus your graphics card's Vulkan driver (vulkan-radeon, vulkan-intel or nvidia-utils). zenity (or kdialog) gives the launcher
its dialogs and python lets it check your disc image; both are optional.

1. Run ./MC1Recomp.sh. The first time, it asks for your disc image and remembers it (./MC1Recomp.sh --disc <file> changes it).
2. ./MC1Recomp.sh --settings changes the options: widescreen, 60 FPS, resolution, FSR and more. Every option starts off, so a
   fresh install plays the game as it is on a PS2. From a terminal: ./MC1Recomp.sh --set widescreen=1 --set 60fps=1
   (./MC1Recomp.sh --help lists them all).
3. ./install-desktop-entry.sh adds the game to your applications menu.

Controls: F1 in the game shows the key card, and keys can be changed there. Two players: the game's split-screen races (Players: 2
on the race setup screen), with two controllers, or the keyboard for player 1 and a controller for player 2.

Saves and controls are kept in game/games/mc1. The game program contains a machine-translated build of the game's own code.
Licenses are in the licenses folder.
EOF

# Nothing personal or taken from the disc may ride along.
bad="$(find "$STAGE" -type f \( -iname '*.iso' -o -iname '*.chd' -o -iname '*.cue' -o -iname '*.bin' -o -iname '*.elf' \
      -o -iname 'SLUS_*' -o -iname '*.ps2' -o -iname 'keys.ini' -o -iname 'settings.ini' -o -iname 'boot.txt' \
      -o -iname '*.png' -o -iname '*.cpp' -o -iname '*.a' -o -iname '*.state' \) 2>/dev/null || true)"
[[ -z "$bad" ]] || { echo "error: the package would include files it must not:" >&2; echo "$bad" >&2; exit 1; }

tar -C dist -czf "dist/$NAME.tar.gz" --owner=0 --group=0 "$NAME"
echo "dist/$NAME.tar.gz: $(du -m "dist/$NAME.tar.gz" | cut -f1) MB"
echo "ps2run needs: $(ldd "$STAGE/game/build/native-mc1/ps2run" 2> /dev/null | awk '/=>/ {print $1}' | grep -v -E '^(linux-vdso|libc\.|libm\.|libdl|libpthread|librt|ld-linux|libgcc_s|libstdc)' | tr '\n' ' ')"
