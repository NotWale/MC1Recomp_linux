#!/usr/bin/env bash
# Builds MC1Recomp for Linux (made for Arch; other distributions work with the same packages under their own names) from your
# own Midnight Club: Street Racing (USA) disc image:
#
#   bash tools/build-linux.sh ~/Games/"Midnight Club - Street Racing (USA).iso"
#
# (a .cue/.bin CD dump works too: the toolkit cuts it down to an .iso in ps2-native-recomp/games/mc1/disc.iso)
#
# The same steps as tools/build.sh on Windows:
# 1. fetches ps2-native-recomp (the submodule) and applies this project's changes to it (patches/);
# 2. sets up the toolkit's build tools (its scripts/setup.sh; on Linux it fetches wgpu-native and uses the system's SDL2);
# 3. translates the game's code from your disc into C++ and builds the game program, ps2run (the toolkit's scripts/port.sh),
#    with the Fixed Widescreen HUD's hooks (mc1-options/hud43.pnach; off until the launcher turns it on);
# 4. puts the launcher, MC1Recomp.sh (hub/mc1recomp.sh, the Linux side of hub/hub.c), and games.txt in this folder, and writes
#    MC1Recomp.desktop for your applications menu.
# The game draws with Vulkan (wgpu-native) and needs a CPU with AVX2 for the build's default flags (PS2_AVX2=0 turns them off).
#
# Arch packages it needs: git cmake ninja clang python sdl2-compat (or sdl2) unzip curl, a Vulkan driver (vulkan-radeon,
# vulkan-intel or nvidia-utils) and vulkan-icd-loader; zenity or kdialog for the launcher's dialogs. Pass --install-deps to
# install the missing ones with pacman (asks for sudo), or install them yourself.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
install_deps=0
iso=
for a in "$@"; do
  case "$a" in
    --install-deps) install_deps=1 ;;
    -h|--help) sed -n '2,/^set -euo/{/^set -euo/d;s/^# \{0,1\}//;p}' "$0"; exit 0 ;;
    *) iso=$a ;;
  esac
done
if [ -z "$iso" ] || [ ! -f "$iso" ]; then
  echo "usage: bash tools/build-linux.sh [--install-deps] <your Midnight Club: Street Racing (USA) disc image: .iso, or .cue/.bin>" >&2
  exit 2
fi
iso=$(cd "$(dirname "$iso")" && pwd)/$(basename "$iso")

# A folder path with ( ) or other shell characters in it ("~/Games/Midnight Club (USA)/MC1Recomp") breaks the toolkit's build:
# CMake's Ninja generator escapes the spaces in the commands it writes but not the parentheses, and /bin/sh then stops at "(".
# So the build goes through a link without them in the cache folder, which CMake takes as it is. (Only the build: the game
# starts its compiler without a shell while you play, so the real folder works there.)
if [[ "$here" =~ [^A-Za-z0-9._/+\ -] ]] && [ -z "${MC1_BUILD_VIA_LINK:-}" ]; then
  link_dir="${XDG_CACHE_HOME:-$HOME/.cache}/mc1recomp"
  link="$link_dir/src-$(printf '%s' "$here" | cksum | cut -d' ' -f1)"
  mkdir -p "$link_dir"
  ln -sfn "$here" "$link"
  echo "== $here has characters the build cannot take, so it builds through $link (a link to it)"
  args=()
  [ "$install_deps" = 0 ] || args+=(--install-deps)
  MC1_BUILD_VIA_LINK=1 exec bash "$link/tools/build-linux.sh" "${args[@]}" "$iso"
fi
# A build folder made from another path (before the link above, or after the folder moved) cannot be reused: CMake refuses it,
# and one made from a path with ( ) in it keeps the commands that fail. Such folders are made again.
for cache in "$here"/ps2-native-recomp/build/*/CMakeCache.txt; do
  [ -f "$cache" ] || continue
  made_from=$(sed -n 's/^CMAKE_HOME_DIRECTORY:INTERNAL=//p' "$cache")
  if [ -n "$made_from" ] && [ "$made_from" != "$here/ps2-native-recomp" ]; then
    echo "== $(dirname "${cache#$here/}") was made from another path ($made_from): making it again"
    rm -rf "$(dirname "$cache")"
  fi
done

# --- 0. what the build needs ----------------------------------------------------------------------------------------------
missing_cmds=()
for c in git cmake ninja clang++ unzip curl; do command -v "$c" > /dev/null || missing_cmds+=("$c"); done
command -v python3 > /dev/null || missing_cmds+=(python3)
have_sdl2=0
if command -v pkg-config > /dev/null && pkg-config --exists sdl2; then have_sdl2=1
elif compgen -G "/usr/lib*/cmake/SDL2/SDL2Config.cmake" > /dev/null || compgen -G "/usr/lib/*/cmake/SDL2/SDL2Config.cmake" > /dev/null \
     || compgen -G "/usr/lib*/cmake/SDL2/sdl2-config.cmake" > /dev/null || compgen -G "/usr/lib/*/cmake/SDL2/sdl2-config.cmake" > /dev/null; then
  have_sdl2=1
fi
if [ ${#missing_cmds[@]} -gt 0 ] || [ "$have_sdl2" = 0 ]; then
  if command -v pacman > /dev/null; then
    pkgs=()
    for c in "${missing_cmds[@]}"; do
      case "$c" in clang++) pkgs+=(clang) ;; python3) pkgs+=(python) ;; *) pkgs+=("$c") ;; esac
    done
    # Arch replaced SDL2 with sdl2-compat (SDL2's interface on top of SDL3) in 2025; either one works
    [ "$have_sdl2" = 1 ] || pacman -Qq sdl2 > /dev/null 2>&1 || pkgs+=(sdl2-compat)
    [ "$have_sdl2" = 1 ] || command -v pkg-config > /dev/null || pkgs+=(pkgconf)
    if [ "$install_deps" = 1 ]; then
      echo "== installing ${pkgs[*]}"
      sudo pacman -S --needed "${pkgs[@]}"
    else
      echo "missing: ${missing_cmds[*]}$([ "$have_sdl2" = 1 ] || echo ' SDL2')" >&2
      echo "install them with:  sudo pacman -S --needed ${pkgs[*]}" >&2
      echo "(or run this script again with --install-deps)" >&2
      exit 1
    fi
  else
    echo "missing: ${missing_cmds[*]}$([ "$have_sdl2" = 1 ] || echo ' SDL2 (development files)')" >&2
    echo "install them with your package manager and run this script again" >&2
    exit 1
  fi
fi
# (the listing goes into a variable: "ldconfig -p | grep -q" lets grep end the pipe at its first match, and under pipefail the
# writer's SIGPIPE then makes the test fail although the library is there)
libs=$( { ldconfig -p 2> /dev/null || /sbin/ldconfig -p 2> /dev/null || true; } )
if [[ "$libs" != *libvulkan.so.1* ]] && ! compgen -G "/usr/lib*/libvulkan.so.1" > /dev/null && ! compgen -G "/usr/lib/*/libvulkan.so.1" > /dev/null; then
  echo "note: no Vulkan loader found (libvulkan.so.1): the game needs one to draw. On Arch:" >&2
  echo "  sudo pacman -S --needed vulkan-icd-loader vulkan-radeon   (AMD; vulkan-intel for Intel, nvidia-utils for NVIDIA)" >&2
fi
if ! grep -qw avx2 /proc/cpuinfo 2> /dev/null; then
  echo "note: this CPU has no AVX2, so the game is built without it (slower vector units)" >&2
fi

# --- 1. toolkit and this project's changes to it ---------------------------------------------------------------------------
cd "$here"
if [ ! -f hub/hub.c ] || [ ! -f patches/ps2-native-recomp.patch ] || [ ! -f mc1-options/hud43.pnach ]; then
  echo "this script has to be in the tools folder of your MC1Recomp copy (it found no hub/hub.c, patches/ or mc1-options/ in $here)." >&2
  echo "Get the repository with  git clone --recursive https://github.com/jcoker85/MC1Recomp.git  and copy tools/build-linux.sh," >&2
  echo "tools/package_release_linux.sh and hub/mc1recomp.sh into it, then run  bash tools/build-linux.sh <disc image>  from there." >&2
  exit 1
fi
# The toolkit at the commit this project is made for (the submodule's pin). A git clone gets it with git submodule; a copy without
# git history (GitHub's "Download ZIP" leaves the submodule folder empty) gets that commit cloned into it.
toolkit_url=https://github.com/exoteric33/ps2-native-recomp.git
toolkit_commit=830c7c33f8fc82d23825c019716563602fe5afd9
if git -C "$here" rev-parse --is-inside-work-tree > /dev/null 2>&1 && [ -f .gitmodules ]; then
  git submodule update --init ps2-native-recomp
  toolkit_commit=$(git ls-tree HEAD ps2-native-recomp | awk '{print $3}')
elif [ ! -f ps2-native-recomp/scripts/port.sh ]; then
  echo "== no git checkout here: fetching ps2-native-recomp $toolkit_commit"
  rmdir ps2-native-recomp 2> /dev/null || true
  [ ! -e ps2-native-recomp ] || { echo "ps2-native-recomp is there but incomplete: delete it and run again" >&2; exit 1; }
  git init -q ps2-native-recomp
  git -C ps2-native-recomp remote add origin "$toolkit_url"
  git -C ps2-native-recomp fetch -q --depth 1 origin "$toolkit_commit"
  git -C ps2-native-recomp checkout -q FETCH_HEAD
fi
cd ps2-native-recomp
patch=../patches/ps2-native-recomp.patch
if git apply --check "$patch" 2> /dev/null; then
  git apply "$patch"
  echo "applied $patch"
elif git apply --reverse --check "$patch" 2> /dev/null; then
  echo "$patch is already applied"
else
  echo "ps2-native-recomp has changes that are not $patch: set it back (git -C ps2-native-recomp checkout .) and run again" >&2
  exit 1
fi

# --- 2. and 3. build tools, then the game ------------------------------------------------------------------------------------
bash scripts/setup.sh --native-only
bash scripts/port.sh mc1 "$iso" --native-only \
  --pnach ../mc1-options/hud43.pnach --pnach-section "HUD 4:3"

# Without SDL2 the toolkit quietly builds a ps2run with no window (it only runs headless): stop here rather than hand that over.
game=build/native-mc1/ps2run
[ -x "$game" ] || { echo "$game was not built" >&2; exit 1; }
if ! grep -q 'host/window\.cpp' build/native-mc1/build.ninja 2> /dev/null; then
  echo "$game was built without a window: CMake did not find SDL2. Install sdl2-compat (or sdl2), then delete" >&2
  echo "ps2-native-recomp/build/native-mc1 and run this script again." >&2
  exit 1
fi

# --- 4. the launcher -----------------------------------------------------------------------------------------------------------
cd "$here"
install -m 755 hub/mc1recomp.sh MC1Recomp.sh
cp hub/games.txt games.txt
cat > MC1Recomp.desktop << EOF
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
EOF
chmod 755 MC1Recomp.desktop
echo
echo "Done: run ./MC1Recomp.sh (it asks for your disc image the first time; ./MC1Recomp.sh --settings for the options)."
echo "For your applications menu:  cp MC1Recomp.desktop ~/.local/share/applications/"
