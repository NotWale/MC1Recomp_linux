#!/usr/bin/env bash
# MC1Recomp launcher for Linux: the Linux side of hub/hub.c. It starts the game program (ps2run) the same way MC1Recomp.exe
# does: the same settings.ini keys, the same boot.txt (the widescreen / 60 FPS / HUD patch lines of the options that are on,
# with Skip Intro's two moved addresses), the same PS2_* variables and the same ps2run command line.
#
#   ./MC1Recomp.sh                      play (asks for the disc image the first time)
#   ./MC1Recomp.sh --settings           change the settings in a dialog (zenity or kdialog), or list them without one
#   ./MC1Recomp.sh --set widescreen=1 --set 60fps=1 --set scale=2     change settings from the command line
#   ./MC1Recomp.sh --disc ~/Games/mc1.iso                             choose the disc image (checked, then remembered)
#   ./MC1Recomp.sh --check              print what Play would start, start nothing
#
# Settings (settings.ini beside this script, section [mc1]; every one starts off, as on Windows):
#   fullscreen 0/1 | scale 1-4 | vsync 0/1 | framepacing 0/1 | look 0-6 (crisp, crisp_edges, soft, soft_edges, sharp,
#   sharp_edges, fsr) | texfilter 0-2 (ps2, nearest, bilinear) | 60fps 0/1 | widescreen 0/1 | hud43 0/1 | menus43 0/1 |
#   truecolor 0/1 | dither 0/1 (default 1) | smoothtextures 0/1 | skipintro 0/1 | disc <path>
# The controls are changed in the game itself (F1 shows the key card); they are kept in <toolkit>/games/mc1/keys.ini.
set -euo pipefail

here=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)
ini="$here/settings.ini"
games="$here/games.txt"
[ -f "$games" ] || games="$here/hub/games.txt"
[ -f "$games" ] || { echo "games.txt is missing beside $0" >&2; exit 1; }

# --- games.txt: Title|Subtitle|path/to/ps2run.exe|Cover name|id|ELF name|ELF CRC-32 (the first game line) -------------------
IFS='|' read -r g_title _ g_exe _ g_id g_elf g_crc < <(grep -v -e '^#' -e '^[[:space:]]*$' "$games" | head -1 | tr -d '\r')
g_exe=${g_exe%.exe}                       # the Linux game program has no .exe
case "$g_exe" in */build/*) ;; *) echo "games.txt: the game program path has no /build/ in it" >&2; exit 1 ;; esac
tool="$here/${g_exe%%/build/*}"           # the toolkit folder: everything before /build/ (the game's working folder)
exe_rel="build/${g_exe#*/build/}"
opts="$(cd "$tool/.." && pwd)/$g_id-options"
gd="games/$g_id"

# --- settings.ini --------------------------------------------------------------------------------------------------------
ini_get() {  # key default
  local v
  v=$(awk -v sec="[$g_id]" -v key="$1" '
    { sub(/\r$/, "") }
    /^\[/ { insec = ($0 == sec); next }
    insec { i = index($0, "="); if (i && substr($0, 1, i - 1) == key) { print substr($0, i + 1); exit } }' "$ini" 2> /dev/null || true)
  printf '%s' "${v:-$2}"
}
ini_set() {  # key value
  local tmp="$ini.$$"
  touch "$ini"
  awk -v sec="[$g_id]" -v key="$1" -v val="$2" '
    { sub(/\r$/, "") }
    /^\[/ { if (insec && !done) { print key "=" val; done = 1 } insec = ($0 == sec); seen = seen || insec; print; next }
    insec { i = index($0, "="); if (i && substr($0, 1, i - 1) == key) { if (!done) print key "=" val; done = 1; next } }
    { print }
    END { if (!seen) print sec; if (!done) print key "=" val }' "$ini" > "$tmp" && mv -f "$tmp" "$ini"
}
int_in() {  # value min max default: hub.c clamps scale and resets look/texfilter out of range
  local v=$1
  [[ "$v" =~ ^-?[0-9]+$ ]] || v=$4
  if [ "$5" = clamp ]; then ((v < $2)) && v=$2; ((v > $3)) && v=$3
  else { ((v < $2)) || ((v > $3)); } && v=$4; fi
  echo "$v"
}
bool() { [[ "$1" =~ ^-?[0-9]+$ ]] && [ "$1" != 0 ] && echo 1 || echo 0; }

load_options() {
  o_wide=$(bool "$(ini_get widescreen 0)");   o_hud43=$(bool "$(ini_get hud43 0)")
  o_menus43=$(bool "$(ini_get menus43 0)");   o_sixty=$(bool "$(ini_get 60fps 0)")
  o_scale=$(int_in "$(ini_get scale 1)" 1 4 1 clamp)
  o_truecolor=$(bool "$(ini_get truecolor 0)"); o_dither=$(bool "$(ini_get dither 1)")
  o_look=$(int_in "$(ini_get look 0)" 0 6 0 reset)
  o_smooth=$(bool "$(ini_get smoothtextures 0)")
  o_texfilter=$(int_in "$(ini_get texfilter 0)" 0 2 0 reset)
  o_pacing=$(bool "$(ini_get framepacing 0)"); o_vsync=$(bool "$(ini_get vsync 0)")
  o_fullscreen=$(bool "$(ini_get fullscreen 0)"); o_skipintro=$(bool "$(ini_get skipintro 0)")
  g_disc=$(ini_get disc "")
}
look_words=(crisp crisp_edges soft soft_edges sharp sharp_edges fsr)
filter_words=(ps2 nearest bilinear)
settings_keys="fullscreen scale vsync framepacing look texfilter 60fps widescreen hud43 menus43 truecolor dither smoothtextures skipintro"

# --- dialogs (zenity or kdialog when there is a desktop, else the terminal) ------------------------------------------------
dialog=
if [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; then
  if command -v zenity > /dev/null; then dialog=zenity; elif command -v kdialog > /dev/null; then dialog=kdialog; fi
fi
say_error() {
  echo "$1" >&2
  # started from a desktop entry nobody sees the terminal
  if [ ! -t 2 ]; then
    case "$dialog" in
      zenity) zenity --error --title="$g_title" --no-wrap --text="$1" 2> /dev/null || true ;;
      kdialog) kdialog --title "$g_title" --error "$1" 2> /dev/null || true ;;
    esac
  fi
}
ask_disc() {
  local f=
  case "$dialog" in
    zenity) f=$(zenity --file-selection --title="Choose your $g_title (USA) disc image" \
                  --file-filter="Disc images (.iso) | *.iso *.ISO" --file-filter="All files | *" 2> /dev/null) || return 1 ;;
    kdialog) f=$(kdialog --title "Choose your $g_title (USA) disc image" --getopenfilename "$HOME" "*.iso *.ISO|Disc images (.iso)" 2> /dev/null) || return 1 ;;
    *) [ -t 0 ] || return 1
       read -r -e -p "Path to your $g_title (USA) disc image (.iso): " f || return 1
       f=${f/#\~/$HOME} ;;
  esac
  [ -n "$f" ] || return 1
  printf '%s' "$f"
}

# --- the player's disc image (hub.c check_disc) ------------------------------------------------------------------------------
# ps2run reads plain ISO images (2048-byte sectors) and runs the program file the recompiled code was made from, byte for byte:
# any other disc starts to a black screen for good. So: an ISO 9660 volume at sector 16, the game's program file in the root
# folder and, when games.txt gives one, its CRC-32. Needs Python 3; without it the image is taken as it is.
check_disc() {  # path; prints the reason it is refused
  local py
  py=$(command -v python3 || command -v python || true)
  [ -n "$py" ] || return 0
  "$py" -I - "$1" "$g_elf" "${g_crc:-}" "$g_title" << 'EOF'
import os, struct, sys, zlib
path, elf, crc, title = sys.argv[1:5]
name = os.path.basename(path)
not_iso = (f"{name} is not a plain disc image (.iso with 2048-byte sectors).\n\n"
           "A .chd is unpacked with MAME's chdman:\n  chdman extractcd -i game.chd -o game.cue -ob game.iso\n"
           "and a raw .bin/.cue (MODE1/2352 or MODE2/2352) is converted with:\n"
           "  python ps2-native-recomp/scripts/disc.py iso game.cue game.iso")
try:
    f = open(path, 'rb')
except OSError as e:
    print(f"{name} could not be opened ({e.strerror})."); sys.exit(1)
with f:
    f.seek(16 * 2048); pvd = f.read(2048)
    if len(pvd) < 2048 or pvd[0] != 1 or pvd[1:6] != b'CD001':
        print(not_iso); sys.exit(1)
    root = pvd[156:190]
    lba, size = struct.unpack_from('<I', root, 2)[0], struct.unpack_from('<I', root, 10)[0]
    f.seek(lba * 2048); data = f.read(size)
    found, names, at = None, [], 0
    while at < len(data):
        n = data[at]
        if n == 0:
            at = (at // 2048 + 1) * 2048; continue
        rec = data[at:at + n]
        ident = rec[33:33 + rec[32]].decode('latin-1').split(';')[0]
        names.append(ident)
        if ident.upper() == elf.upper():
            found = (struct.unpack_from('<I', rec, 2)[0], struct.unpack_from('<I', rec, 10)[0])
        at += n
    if not found:
        other = [x for x in names if x[:4] in ('SLUS', 'SLES', 'SCUS', 'SCES', 'SLPS', 'SLPM', 'SCPS', 'SLKA')]
        what = f"it holds another game ({other[0]})" if other else "there is no PS2 game on it"
        print(f"{name} is not {title} (USA): {what}.\n\nThe game here is made from the USA disc's {elf} and runs only with that disc.")
        sys.exit(1)
    if crc:
        f.seek(found[0] * 2048); left, c = found[1], 0
        while left:
            chunk = f.read(min(left, 1 << 20))
            if not chunk: break
            c = zlib.crc32(chunk, c); left -= len(chunk)
        if left or c != int(crc, 16):
            print(f"{name} has {elf} on it, but not the version the game here is made from, so it would stop at a black "
                  "screen (another release, or a damaged copy).")
            sys.exit(1)
EOF
}
set_disc() {  # path
  local p msg
  p=$(readlink -f -- "$1" 2> /dev/null || true)
  [ -n "$p" ] && [ -f "$p" ] || { say_error "$1: no such file"; return 1; }
  if ! msg=$(check_disc "$p"); then say_error "$msg"; return 1; fi
  ini_set disc "$p"
  g_disc=$p
  echo "disc image: $p"
}

# --- starting the game (hub.c prepare) ---------------------------------------------------------------------------------------
cmd=(); boot=; name=; title=
prepare() {
  local wide=0 sixty=0 hud43=0 menus43=0 dither=0 menus_file=0
  [ -f "$opts/menus43.txt" ] && menus_file=1
  local toggles=0
  [ -d "$opts" ] && toggles=1
  ((toggles && o_wide)) && wide=1
  ((toggles && o_sixty)) && sixty=1
  ((wide && o_hud43)) && hud43=1                     # the 4:3 HUD only does something with widescreen
  ((wide && menus_file && o_menus43)) && menus43=1
  ((o_dither && !o_truecolor)) && dither=1           # true colour shows the 32-bit picture, which has no dither

  if [ -z "$g_disc" ] || [ ! -e "$g_disc" ]; then say_error "No disc image chosen (or it has moved)."; return 1; fi
  [ -f "$tool/$gd/patches.txt" ] || { say_error "$gd/patches.txt is missing: rebuild the game with tools/build-linux.sh."; return 1; }

  name=
  ((wide)) && name+=" widescreen"; ((hud43)) && name+=" hud43"; ((menus43)) && name+=" menus43"; ((sixty)) && name+=" 60fps"
  ((o_scale != 1)) && name+=" ${o_scale}x"
  ((o_look)) && name+=" ${look_words[o_look]}"
  ((o_texfilter)) && name+=" ${filter_words[o_texfilter]}"
  ((o_smooth)) && name+=" smoothtextures"; ((o_truecolor)) && name+=" truecolor"
  ((!o_truecolor && !o_dither)) && name+=" nodither"
  ((o_pacing)) && name+=" framepacing"; ((o_vsync)) && name+=" vsync"; ((o_skipintro)) && name+=" skipintro"
  [ -n "$name" ] || name=" original"
  title="$g_title (${name# })"

  # The patch lines of the options that are on, copied into boot.txt: only lines that start with a digit. With 4:3 Menus the
  # widescreen patch follows the picture (widescreen43.txt); the Fixed Widescreen HUD's code is switched by the word at 000FFF04.
  boot=
  if ((toggles)); then
    boot="$opts/boot.txt"
    local text files=() f line addr
    text="2 000FFF04 2 $hud43"$'\r\n'   # (not $(printf ...): command substitution would drop the line break)
    ((wide)) && { ((menus43)) && files+=(widescreen43.txt) || files+=(widescreen.txt); }
    ((sixty)) && files+=(60fps.txt)
    for f in "${files[@]}"; do
      [ -f "$opts/$f" ] || { say_error "$opts/$f is missing."; return 1; }
      while IFS= read -r line || [ -n "$line" ]; do
        line=${line%$'\r'}
        [[ "$line" == [0-9]* ]] || continue
        # Skip Intro moves two of the widescreen patch's addresses: the movie player -novideo skips leaves a 64-byte block on
        # the heap, so the camera object at 0x426180 / 0x4261C0 sits 0x40 higher (hub.c prepare has the whole story).
        if ((o_skipintro)) && [ ${#line} -gt 10 ] && [[ "$line" == "1 "* ]]; then
          addr=$((16#${line:2:8}))
          if ((addr == 0x426180 || addr == 0x4261C0)); then
            line="${line:0:2}$(printf '%08X' $((addr + 0x40)))${line:10}"
          fi
        fi
        text+="$line"$'\r\n'
      done < "$opts/$f"
    done
    printf '%s' "$text" > "$boot" || { say_error "Could not write $boot."; return 1; }
  fi

  export PS2_SCALE="$o_scale"
  if ((o_truecolor)); then export PS2_TRUE_COLOR=1; else unset PS2_TRUE_COLOR; fi
  if ((dither)); then export PS2_DITHER=1; else unset PS2_DITHER; fi
  export PS2_LOOK="${look_words[$((o_look == 6 ? 0 : o_look))]}"
  if ((o_look == 6)); then export PS2_FSR=1; else unset PS2_FSR; fi
  if ((o_texfilter)); then export PS2_TEX_FILTER="${filter_words[o_texfilter]}"; else unset PS2_TEX_FILTER; fi
  if ((o_smooth)); then export PS2_TEX_SS=1; else unset PS2_TEX_SS; fi
  if ((o_pacing)); then export PS2_PACE=clock; else unset PS2_PACE; fi
  if ((o_vsync)); then export PS2_PRESENT_MODE=fifo; else unset PS2_PRESENT_MODE; fi
  export PS2_WINDOW_TITLE="$title"
  export PS2_KEYS="$tool/$gd/keys.ini"
  unset PS2_WINDOW_ICON PS2_WIDE_ONLY_IF PS2_WIDE_WORD PS2_WIDE_FLOAT PS2_SKIP_TEXTURE PS2_SKIP_SUBTRACT
  export PS2_HUD_WIDTH=640                           # Midnight Club draws a 640-pixel frame (the HUD squeeze's edges)
  if ((menus43)); then                               # menus43.txt: the runtime's NAME=VALUE lines that tell a race from a menu
    local k v
    while IFS= read -r line || [ -n "$line" ]; do
      line=${line%$'\r'}; line=${line%% }
      [ -n "$line" ] && [[ "$line" != \#* ]] && [[ "$line" == *=* ]] || continue
      k=${line%%=*}; v=${line#*=}
      [[ "$k" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] && export "$k=$v"
    done < "$opts/menus43.txt"
  fi

  cmd=("$exe_rel" --disc "$g_disc" "$( ((o_fullscreen)) && echo --fullscreen || echo --window)"
       --game-dir "$gd" --memcard "$gd/$g_id.ps2" --patches "$gd/patches.txt")
  ((toggles)) && cmd+=(--patches "$boot")
  ((wide)) && cmd+=(--widescreen)
  ((o_skipintro)) && cmd+=(--arg -novideo=1)      # the game's own developer switch: straight to the title screen
  return 0
}

# --- settings dialog -----------------------------------------------------------------------------------------------------------
show_settings() {
  local k
  for k in $settings_keys; do
    case $k in
      scale) echo "scale=$o_scale" ;; look) echo "look=$o_look (${look_words[o_look]})" ;;
      texfilter) echo "texfilter=$o_texfilter (${filter_words[o_texfilter]})" ;;
      *) echo "$k=$(bool "$(ini_get "$k" "$([ "$k" = dither ] && echo 1 || echo 0)")")" ;;
    esac
  done
  echo "disc=${g_disc:-(not chosen)}"
}
settings_dialog() {
  local -A label=([fullscreen]="Fullscreen" [vsync]="Vsync" [framepacing]="Frame Pacing Fix" [60fps]="60 FPS"
    [widescreen]="Widescreen 16:9" [hud43]="Fixed Widescreen HUD" [menus43]="Menu/Movie 4:3 (with widescreen)"
    [truecolor]="32-bit color" [dither]="Dithering (16-bit color)" [smoothtextures]="Smooth Distant Textures" [skipintro]="Skip Intro")
  local bools="fullscreen vsync framepacing 60fps widescreen hud43 menus43 truecolor dither smoothtextures skipintro"
  local looks=("Crisp" "Crisp + edges" "Soft" "Soft + edges" "Sharp" "Sharp + edges" "FSR")
  local filters=("Bilinear (PS2)" "Nearest" "Bilinear (Forced)")
  local k on picked i choice
  case "$dialog" in
    zenity)
      local rows=()
      for k in $bools; do
        eval "on=\$o_$( case $k in 60fps) echo sixty;; widescreen) echo wide;; framepacing) echo pacing;; smoothtextures) echo smooth;; *) echo "$k";; esac)"
        rows+=("$( ((on)) && echo TRUE || echo FALSE)" "$k" "${label[$k]}")
      done
      picked=$(zenity --list --checklist --title="$g_title: Settings" --text="Graphics (every option starts off)" \
        --column=On --column=key --column=Option --hide-column=2 --print-column=2 --separator=' ' \
        --width=420 --height=520 "${rows[@]}" 2> /dev/null) || return 0
      for k in $bools; do [[ " $picked " == *" $k "* ]] && ini_set "$k" 1 || ini_set "$k" 0; done
      choice=$(zenity --list --title="$g_title: Resolution" --text="Resolution (times the PS2's)" --column=Scale --column=Name \
        --hide-column=1 --print-column=1 --height=280 1 "1x (PS2)" 2 2x 3 3x 4 4x 2> /dev/null) && [ -n "$choice" ] && ini_set scale "$choice"
      local args=()
      for i in "${!looks[@]}"; do args+=("$i" "${looks[i]}"); done
      choice=$(zenity --list --title="$g_title: Picture Mode" --text="How the picture is enlarged to the window" --column=n --column=Mode \
        --hide-column=1 --print-column=1 --height=360 "${args[@]}" 2> /dev/null) && [ -n "$choice" ] && ini_set look "$choice"
      args=()
      for i in "${!filters[@]}"; do args+=("$i" "${filters[i]}"); done
      choice=$(zenity --list --title="$g_title: Texture Filtering" --text="Texture Filtering" --column=n --column=Filter \
        --hide-column=1 --print-column=1 --height=260 "${args[@]}" 2> /dev/null) && [ -n "$choice" ] && ini_set texfilter "$choice"
      ;;
    kdialog)
      local rows=()
      for k in $bools; do
        eval "on=\$o_$( case $k in 60fps) echo sixty;; widescreen) echo wide;; framepacing) echo pacing;; smoothtextures) echo smooth;; *) echo "$k";; esac)"
        rows+=("$k" "${label[$k]}" "$( ((on)) && echo on || echo off)")
      done
      picked=$(kdialog --title "$g_title: Settings" --checklist "Graphics (every option starts off)" "${rows[@]}" 2> /dev/null) || return 0
      picked=${picked//\"/}
      for k in $bools; do [[ " $picked " == *" $k "* ]] && ini_set "$k" 1 || ini_set "$k" 0; done
      choice=$(kdialog --title "$g_title" --radiolist "Resolution" 1 "1x (PS2)" "$( ((o_scale==1)) && echo on || echo off)" \
        2 2x "$( ((o_scale==2)) && echo on || echo off)" 3 3x "$( ((o_scale==3)) && echo on || echo off)" \
        4 4x "$( ((o_scale==4)) && echo on || echo off)" 2> /dev/null) && ini_set scale "$choice"
      local args=()
      for i in "${!looks[@]}"; do args+=("$i" "${looks[i]}" "$( ((o_look==i)) && echo on || echo off)"); done
      choice=$(kdialog --title "$g_title" --radiolist "Picture Mode" "${args[@]}" 2> /dev/null) && ini_set look "$choice"
      args=()
      for i in "${!filters[@]}"; do args+=("$i" "${filters[i]}" "$( ((o_texfilter==i)) && echo on || echo off)"); done
      choice=$(kdialog --title "$g_title" --radiolist "Texture Filtering" "${args[@]}" 2> /dev/null) && ini_set texfilter "$choice"
      ;;
    *)
      show_settings
      echo
      echo "No dialog program (zenity or kdialog) and desktop found: change a setting with  $0 --set KEY=VALUE"
      return 0 ;;
  esac
  load_options
  show_settings
}

# --- command line --------------------------------------------------------------------------------------------------------------
usage() { sed -n '2,/^set -euo/{/^set -euo/d;s/^# \{0,1\}//;p}' "${BASH_SOURCE[0]}"; }
mode=play; sets=(); new_disc=
while [ $# -gt 0 ]; do
  case "$1" in
    --check) mode=check ;;
    --settings) mode=settings ;;
    --list) mode=list ;;
    --set) [ $# -ge 2 ] || { echo "--set needs KEY=VALUE" >&2; exit 2; }; sets+=("$2"); shift ;;
    --disc) [ $# -ge 2 ] || { echo "--disc needs a path" >&2; exit 2; }; new_disc=$2; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown argument $1 (see $0 --help)" >&2; exit 2 ;;
  esac
  shift
done

load_options
for kv in "${sets[@]}"; do
  k=${kv%%=*}; v=${kv#*=}
  [[ " $settings_keys " == *" $k "* ]] && [[ "$kv" == *=* ]] || { echo "unknown setting $kv (one of: $settings_keys)" >&2; exit 2; }
  case $k in
    look) for i in "${!look_words[@]}"; do [ "$v" = "${look_words[i]}" ] && v=$i; done ;;
    texfilter) for i in "${!filter_words[@]}"; do [ "$v" = "${filter_words[i]}" ] && v=$i; done ;;
  esac
  [[ "$v" =~ ^[0-9]+$ ]] || { echo "$kv: expected a number" >&2; exit 2; }
  ini_set "$k" "$v"
done
[ ${#sets[@]} -eq 0 ] || { load_options; [ "$mode" != play ] || [ -n "$new_disc" ] || mode=list; }
if [ -n "$new_disc" ]; then set_disc "$new_disc" || exit 1; [ "$mode" != play ] || [ ${#sets[@]} -gt 0 ] || exit 0; fi

case $mode in
  list) show_settings; exit 0 ;;
  settings) settings_dialog; exit 0 ;;
esac

[ -x "$tool/$exe_rel" ] || { say_error "$tool/$exe_rel is not built yet: run tools/build-linux.sh with your disc image first."; exit 1; }

if [ "$mode" = play ]; then
  # a disc image that is missing or one the game cannot run is asked again
  msg=
  if [ -n "$g_disc" ] && [ -e "$g_disc" ] && ! msg=$(check_disc "$g_disc"); then say_error "$msg"; g_disc=; fi
  while [ -z "$g_disc" ] || [ ! -e "$g_disc" ]; do
    f=$(ask_disc) || { echo "No disc image chosen: start again with  $0 --disc /path/to/game.iso" >&2; exit 1; }
    set_disc "$f" || true
  done
fi

prepare || exit 1

if [ "$mode" = check ]; then
  printf 'cd %q\n' "$tool"
  printf '%q ' "${cmd[@]}"; echo
  for v in PS2_SCALE PS2_TRUE_COLOR PS2_PACE PS2_PRESENT_MODE PS2_WINDOW_TITLE PS2_WIDE_ONLY_IF PS2_WIDE_WORD PS2_WIDE_FLOAT \
           PS2_DITHER PS2_LOOK PS2_TEX_SS PS2_SKIP_TEXTURE PS2_SKIP_SUBTRACT PS2_TEX_FILTER PS2_FSR PS2_KEYS PS2_HUD_WIDTH; do
    [ -z "${!v+x}" ] || echo "$v=${!v}"
  done
  [ -z "$boot" ] || { echo "boot.txt=$boot"; tr -d '\r' < "$boot" | sed 's/^/  /'; }
  exit 0
fi

cd "$tool"
exec "${cmd[@]}"
