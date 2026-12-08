# Doctorate Macros v0.12 beta (Electron client)

A dark, frameless desktop client. It starts a hidden AutoHotkey v2 engine (`engine/DoctorateEngine.ahk`, your v0.11 macro logic without the old window) and talks to it through files in `%APPDATA%\doctorate-macros\engine-data`.

## Make an installer (for sharing)
1. Install Node.js once (https://nodejs.org).
2. Double-click `build.bat`. It runs `npm install`, puts AutoHotkey into `vendor/` (`npm run ahk`), then builds with `npm run dist`.
3. Share `dist/Doctorate-Macros-Setup-<version>.exe`. Users double-click it: no admin prompt, no Node, no AutoHotkey install, desktop shortcut included.
The installer is unsigned, so Windows SmartScreen shows "Windows protected your PC" (More info > Run anyway) until you buy a code-signing certificate.

## Run from source
1. Install Node.js and AutoHotkey v2 (64-bit).
2. In this folder: `npm install`, then `npm start`.
3. Roblox must be windowed. Turn Auto Queue on by hand, then press Start macro (or the hotkey, default F6).

If AutoHotkey is not found in the usual places, the client shows a banner with a Browse button.

## Layout
- `renderer/` the interface. `schema.js` describes every setting. Add an option there and its row appears.
- `main.js` window, settings, engine process, status and log polling. `preload.js` is the only bridge to the page.
- `engine/DoctorateEngine.ahk` detection and key presses. Settings come from `MacroClient.ini`; commands arrive as `cmd.*.txt` files.
- To preview the interface in any browser: open `renderer/index.html?demo=running` (also `idle`, `paused`, `offline`, `missing`).

## Not yet tested on Windows
The interface was checked in a browser. The Electron wrapper and the engine could not be run where this was built, so expect small first-run fixes.


## Adding a game
1. In `renderer/schema.js`, add one entry to `games` (id, name, platform, tagline, tags, two colors, art, checks). The home screen sorts it A to Z, groups the letters and makes it searchable by name, platform, tagline and tags.
2. Add its macro to `macros` with `game: '<same id>'`, its sections, and `moves` if it has any (the Moves page only appears for macros that define `moves`).
3. Add the macro to the engine (`MACROS` list in `engine/DoctorateEngine.ahk`) with the same id, then run `node tools/make-manifest.js <new version>`.
