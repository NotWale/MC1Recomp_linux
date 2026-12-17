# MC1Recomp

Midnight Club: Street Racing (PS2, 2000) as a native Windows program, built with
[ps2-native-recomp](https://github.com/exoteric33/ps2-native-recomp) from your own disc, with a launcher and a set of
optional improvements: widescreen, 60 FPS, higher resolutions, upscaling, and more. A sister project of
[MC2Recomp](https://github.com/jcoker85/MC2Recomp), whose launcher and toolkit changes it reuses.

| Game | Disc | Serial |
|---|---|---|
| Midnight Club: Street Racing | USA | SLUS-20063 (program CRC DFD26C76) |

This is an unofficial fan project. It is not affiliated with or endorsed by Rockstar Games, Take-Two Interactive or Sony
Interactive Entertainment.

## Play

You need your own disc image of Midnight Club: Street Racing (USA) as an `.iso`. The game is on a CD, so a `.chd` is
unpacked with MAME's chdman:
`chdman extractcd -i "Midnight Club.chd" -o "Midnight Club.cue" -ob "Midnight Club.iso"`. If the `.cue` it writes says
`MODE1/2048`, the `.iso` is ready. If it says `MODE1/2352` or `MODE2/2352` (a raw dump), convert it with the toolkit:
`python ps2-native-recomp/scripts/disc.py iso "Midnight Club.cue" "Midnight Club.iso"`.

Windows 10 or 11 (64-bit), a CPU with AVX2 and a Direct3D 12 graphics card.

1. Run `MC1Recomp.exe` (build it first, below).
2. Press **Play**. The first time, it asks for your disc image; the launcher remembers it
   (**Settings > Disc Image** changes it).
3. **Settings** has three tabs: **Graphics**, with the options below, **P1 Controls** and **P2 Controls**. Every option
   starts off, so a fresh install plays the game as it is on a PS2.

### Options

- **Fullscreen**, **Resolution** (1x to 4x the PS2's), **Vsync**, **Frame Pacing Fix** (frames on an even 59.94 Hz clock)
- **Picture Mode**: how the picture is enlarged to the window: Crisp, Soft or Sharp, each with optional edge smoothing,
  or **FSR** (AMD FidelityFX Super Resolution 1)
- **Texture Filtering**: the game's own (Bilinear PS2), Nearest, or Bilinear (Forced)
- **60 FPS** (the PCSX2 community patch by asasega): the game's frame interval kept at one vsync
- **Widescreen** 16:9 (the PCSX2 community patch by PeterDelta, with its own aspect on the car select screen), **Fixed
  Widescreen HUD** (the driving HUD keeps its 4:3 shapes at the screen's edges: map, timer, position, speedometer,
  damage), **Menu/Movie Aspect Ratio** (menus, loading screens and videos in 4:3 while driving is 16:9)
- **Color Settings**: the PS2's 16-bit picture, or the game's full 32-bit picture; **Dithering** (the PS2's dither on the
  16-bit picture)
- **Smooth Distant Textures** (less shimmer on far buildings; not something a PS2 does)
- **Skip Intro**: straight to the title screen, with the game's own developer switch (`-novideo`); it also leaves out the
  attract video on the title screen. The skipped movie player would have left a 64-byte block on the game's heap, so a
  camera object the widescreen patch writes to sits 0x40 bytes higher; with Skip Intro on, the launcher moves the patch's
  two lines for that object (`0x426180`, `0x4261C0`) along with it (without that the driving HUD came out of shape)

The game's split-screen 2-player cruises and races work: set **Players** to **Two** on the race setup screen (connect two
controllers, or play player 1 on the keyboard and player 2 on a controller). Widescreen, the fixed HUD and 60 FPS work in
both halves. Career saves go to the memory card file in `ps2-native-recomp/games/mc1` (the game offers to format it the
first time).

**P1 Controls** and **P2 Controls** work as in MC2Recomp: choose Controller or Keyboard (with the mouse) for player 1 and
rebind every PS2 button and stick direction; the bindings are kept in `ps2-native-recomp/games/mc1/keys.ini`.

## Build

On Windows, with Git for Windows (Git Bash), CMake, Ninja, Python 3 and llvm-mingw (UCRT). The toolkit's
`scripts\bootstrap.ps1` installs them with winget; no Visual Studio is needed.

```bash
git clone --recursive https://github.com/jcoker85/MC1Recomp.git
cd MC1Recomp
bash tools/build.sh "/c/Games/Midnight Club - Street Racing (USA).iso"
```

`tools/build.sh`:

1. fetches ps2-native-recomp v0.0.4 (the submodule) and applies `patches/ps2-native-recomp.patch`;
2. sets up the toolkit's build tools;
3. translates the game's code from your disc into C++ and builds the game program (`ps2run.exe`);
4. builds the launcher, `MC1Recomp.exe`. It has no icon built in: on its first start it downloads its icon (credited
   below) into `covers/icon.ico`, beside the box art, and its window and the game window show it from there (a square
   PNG put at `covers/icon.png` is used instead). It also writes the icon into its own `MC1Recomp.exe` (it renames
   itself to `MC1Recomp.exe.old` and puts a copy with the icon in its place), so Explorer and shortcuts show it from the
   next start; the release zip's launcher has none.

The first build takes a while. Code the first build did not see is translated while you play and kept for next time.

## Linux

The game also builds and runs on Linux (made for Arch; other distributions need the same packages under their own names). It
draws with Vulkan instead of Direct3D 12. The launcher is `MC1Recomp.sh` (`hub/mc1recomp.sh`), which starts the game exactly
as `MC1Recomp.exe` does, with the same options and the same `settings.ini`.

You need these Arch packages: `git cmake ninja clang python sdl2-compat unzip curl`, `vulkan-icd-loader` and your graphics
card's Vulkan driver (`vulkan-radeon`, `vulkan-intel` or `nvidia-utils`). `zenity` or `kdialog` is optional; it gives the
launcher its file picker and settings dialog.

```bash
git clone --recursive https://github.com/NotWale/MC1Recomp_linux
cd MC1Recomp
bash tools/build-linux.sh --install-deps ~/Games/"Midnight Club - Street Racing (USA).iso"
./MC1Recomp.sh                 # play; asks for the disc image the first time
./MC1Recomp.sh --settings      # Graphics options (dialog), or: ./MC1Recomp.sh --set widescreen=1 --set 60fps=1
```

`--install-deps` installs whatever is missing with `pacman` (it asks for sudo). Leave it out if you'd rather install the
packages yourself. `tools/build-linux.sh` does the same steps as `tools/build.sh`. It then puts `MC1Recomp.sh`, `games.txt` and
`MC1Recomp.desktop` (for `~/.local/share/applications`) in the repository folder. To change the controls, press F1 in the game.
`bash tools/package_release_linux.sh` packs a release as `dist/MC1Recomp-<version>-linux-x86_64.tar.gz`. Players need SDL2 and
Vulkan. They also need AVX2 when the build machine had it; build with `PS2_AVX2=0` for a release that runs on any x86-64 CPU.
The launcher's box art, icon and on-screen controls page are only in the Windows launcher.

## What is and is not in this repository

The repository holds the launcher, patches, build files and documentation. It does **not** contain disc images, the game's
program, game assets, cover art or recompiled game code. The recompiled C++ and the game program are generated on your
machine from your own disc and stay in `ps2-native-recomp/generated` and `ps2-native-recomp/games`, which git ignores. When
the game runs, it reads its data from your disc image.

- `hub/`: the launcher (`hub.c`, MC2Recomp's launcher with Midnight Club's options) and its build files.
- `mc1-options/`:
  - `widescreen.txt` and `60fps.txt`: the PCSX2 community patches (Widescreen 16:9 by PeterDelta, 60 FPS by asasega) as
    `ps2run --patches` lines. The launcher copies the lines of the options that are on into `boot.txt` at each start.
  - `menus43.txt` / `widescreen43.txt`: Menu/Movie Aspect Ratio. The game's flag at `0x2C3C78` (1 only while driving) picks
    the picture's shape each frame, and the widescreen patch writes the game's own values back while it is 4:3.
  - `hud43.py` / `hud43.pnach`: the code behind Fixed Widescreen HUD (the same method as MC2Recomp's): hooks on the draw
    calls of the game's HUD (`0x125C78`) mark each part in the game's VIF1 packets, and the runtime squeezes what a marked
    part draws toward its edge. It is built into the game program and switched by a word the launcher writes.
- `patches/ps2-native-recomp.patch`: this project's changes to the toolkit: MC2Recomp's (the fixes Midnight Club II
  needed to run, which the engine shares, dithering, texture filtering, smooth distant textures, FSR, keyboard and
  controller bindings, two players), plus two for Midnight Club:
  - conditional patch lines (`3 ADDRESS N VALUE`: the next N lines apply only while the 16-bit value at ADDRESS is VALUE,
    PCSX2's `E0` code), which the widescreen patch uses;
  - idle sound-chip voices report that they have ended (ENDX), as on the real chip, where a voice keeps running through
    sound memory after key-off. The game's sound driver only gives a sound a voice that has ended, so without this the
    title screen and menus had no music or sound effects;
  - speed: the vector unit interpreter goes on in compiled code after a jump (two of the game's busiest VU1 programs start
    with a branch in a branch's delay slot, which only the interpreter runs: 17 % of the game's thread), and Smooth
    Distant Textures reads 4x fewer texels (single-texel taps, only past 1.5 texels a sample);
  - graphics speed at higher resolutions: the game streams its textures through one place in video memory (in London some
    270 a frame), and each upload over a texture still in use ended the drawing run, so the graphics card drew a frame in
    ~270 small runs, each waiting for the one before (10 to 14 ms a frame at 4x on an RTX 4090, too close to 60 FPS's
    16.7 ms). Now the run's textures are copied aside, already decoded, and the run goes on (about 11 runs a frame), and a
    texture upload writes the 16 samples of each pixel at 4x in parallel. The same London frame takes about 4.6 ms; the
    pictures are bit-for-bit the same (`PS2_RENAME=0` turns the first part off, for comparison);
  - the HUD squeeze's frame width (`PS2_HUD_WIDTH`, 640 here; MC2's frame is 512);
  - the picture height of interlaced frame mode (SMODE2 INT=1, FFMD=1) counts both fields, as PCSX2 reads it: the intro
    movies (a 640x448 window of 720x480 frames) showed 480 lines, 32 of them empty memory under the picture;
  - at higher resolutions, a triangle with a texture the game drew itself (the cars' reflection map) reads the sample under the
    texture position instead of the screen pixel's own: the screen position made a 4-pixel screen-door grid over the cars at
    4x. Sprites keep the screen sample, so a picture drawn elsewhere and pasted in keeps its finer samples;
  - scripted presses for the second controller (`--press 100:p2cross`, used to test the 2-player races);
  - fair interrupt turns: pending DMAC channels are served in rotation, alternating with the INTC. A stream of instant VIF1
    transfers kept channel 1 pending, so the SIF0 interrupt (the IOP's replies) waited for frames, and the game, blocked in
    its rumble and sound calls, fell to about 10 frames a second while scraping a wall;
  - those three VU1 programs that start with a branch in a branch's delay slot (`0x12C0`, `0x1438`, `0x15B0`: `IBNE` with
    `BAL 0x1610` in its delay slot and the same NOP at both places it can go on) are compiled (`recomp/vurecomp_gen.cpp`,
    from SR2Recomp, whose smoke particle program starts the same way). Taken or not, that branch changes nothing, so it is
    compiled as a NOP; the program keeps its key, so the runtime finds it. Over a recorded 8,700-frame session the
    interpreter is no longer used at all (3.2 million runs before), the replay stays the same at all 580 checkpoints, and
    it runs about 2.5 % faster (0.3 ms a frame).
- `ps2-native-recomp/`: the toolkit, as a git submodule.
- `hub/mc1recomp.sh`: the Linux launcher (installed as `MC1Recomp.sh` by `tools/build-linux.sh`).
- `tools/`: the build scripts (`build.sh` for Windows, `build-linux.sh` for Linux), the release packaging scripts and `mips.py` (a small R5900 disassembler and
  address-reference finder used to trace the game's code).

## Credits

- [ps2-native-recomp](https://github.com/exoteric33/ps2-native-recomp) by Samir Nuri and exoteric33 (MIT): the
  recompiler and runtime this project is built on.
- The PCSX2 community patches (from [PCSX2/pcsx2_patches](https://github.com/PCSX2/pcsx2_patches)): Widescreen 16:9 by
  PeterDelta, 60 FPS by asasega.
- AMD FidelityFX Super Resolution 1.0 (MIT, Copyright (c) 2021 Advanced Micro Devices, Inc.): the FSR picture mode is
  written after AMD's published shaders.
- Box art in the launcher: [libretro-thumbnails](https://github.com/libretro-thumbnails/libretro-thumbnails).
- The launcher and game window icon: [Midnight Club: Street Racing icon by r_dsgnd](https://www.steamgriddb.com/icon/119111)
  on SteamGridDB, downloaded by the launcher on its first start.

## License

MIT; see `LICENSE`. ps2-native-recomp is MIT as well.

Midnight Club is a trademark of Take-Two Interactive Software, Inc., and the game is copyright its owners. This repository
contains none of its code, data or artwork, nor the icon and box art the launcher downloads.

## AI disclosure

This project was built with Claude (Anthropic) working as a coding assistant under the direction of the author.

- **Claude did:** ported MC2Recomp's launcher, build and packaging scripts to this game, added the conditional patch lines
  to the toolkit, turned the PCSX2 patches into launch-time options, traced the game's code for the addresses involved, and
  drafted this README.
- **Claude did not:** write ps2-native-recomp, which is another project used here as a submodule, the PCSX2 community
  patches, or the game itself, whose code the recompiler translates from your own disc.
