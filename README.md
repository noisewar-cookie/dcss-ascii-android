# Dungeon Crawl Stone Soup ASCII

An unofficial ASCII port of [Dungeon Crawl Stone Soup](https://crawl.develz.org/) for Android.

This is a fork of [michaelbarlow7/dungeon-crawl-android](https://github.com/michaelbarlow7/dungeon-crawl-android), updated from DCSS 0.29.1 to **0.35.0**. Full credit to Michael Barlow for the original Android console port and JNI adapter architecture.

Full disclosure, LLM AI code was used extensively for this project. The context engineering md files were not included in order to keep the repo clean, and because local project setups, tooling, and MCP used can differ dramatically. The goal of this project is to create the closest ASCII console experience of DCSS on mobile, and will make every effort to constrain AI code changes to just the wrapper, and avoid changing the core game source included in the submodule.

* Please see CHANGELOG.md for latest release notes.


## Future Planned Features

- Include a default autofight+autoexplore script, possibly as UI button.
- Find more in-game menus to adapt to full portrait height.
- Add better support for other typefaces.
- Investigate support for legacy Crawl versions.
- Complete UI refactor for max dynamic sizing.


## Architecture

This is an **ASCII/console** port — no tiles, no SDL2, no OpenGL. The game renders via Android's built-in terminal text rendering.

- `android-crawl-console/` — Git submodule pointing to [crawl/crawl](https://github.com/crawl/crawl) at tag 0.35.0 (unmodified upstream)
- `android-console-patches/` — Custom files and patches applied on top of the submodule at build time:
  - `libandroid.cc` — JNI console adapter implementing `libconsole.h`
  - `Android.mk` / `Application.mk` — NDK build files
  - `*.patch` — Minimal diffs to upstream files (currently `initfile.cc`, `main.cc`, `message.cc`, `options.h`, `output.cc`, `startup.cc`, `syscalls.cc`)
  - `setup.sh` — Copies custom files, applies patches, generates headers
- `src/com/crawlmb/` — Java/Android UI layer (keyboard, preferences, game activity)
- `assets/` — Bundled crawl data files (dat/, docs/, settings/)


### Prerequisites

- Android SDK with NDK 30.x
- Java 21 (Android Studio JBR recommended)
- Perl (Strawberry Perl on Windows)
- Python 3 with PyYAML
- g++ (for building tilegen — Strawberry Perl MinGW on Windows)

### Setup

```bash
# Initialize the crawl submodule
git submodule update --init

# Run setup (from android-console-patches/)
cd android-console-patches
bash setup.sh

# Build debug APK (from project root)
cd ..
./gradlew assembleDebug
```

The debug APK will be at `build/outputs/apk/debug/dcss-ascii-android-debug.apk`.

### Rebuilding after upstream or patch changes

Re-run `setup.sh` whenever you:

- Bump the `android-crawl-console/` submodule pointer (e.g., DCSS upstream version bump)
- Modify anything under `android-console-patches/` (`Android.mk`, `Application.mk`, `libandroid.cc`, or any `*.patch`)

`setup.sh` re-applies custom files and patches into the submodule, regenerates auto-generated headers from submodule sources, and recomputes `assets/dat-hash.txt` — a content hash that `SplashActivity` uses to decide whether to re-extract game data on install. Skipping it can ship an APK whose stored hash doesn't match its bundled `dat/` content, leaving existing users running new code against their old extracted files.

```bash
cd android-console-patches
bash setup.sh
cd ..
./gradlew assembleDebug
```

> **On a submodule version bump, re-audit the truncated talisman labels.**
> The talisman description table is too wide for the narrow Android display, so
> its column labels are shortened — but **only when word wrap is on**
> (`android_prose_wrap_cols > 0`); the stock wide layout keeps the full upstream
> labels. All of this lives in `describe.cc.patch` via two helpers,
> `_ww_label(full, short)` and `_ww_special_dice_name()`:
>
> - Column labels: `UC Dmg`, `Body AC`, `Breath Size`, `Bees`, `Spell Skill`,
>   `Tendrils`, `Petrify %`, `Ensnare %`, `Airstrike`, `Bat Recharge`, `RegenMP`,
>   `Bite`, `Devour Reg`, `Takedown`, `Stab %`, `Cloud Dur`.
> - `special_damage_name` (kept at upstream length in `dat/forms/*.yaml`, mapped
>   at display time): `Watery Grave Dmg`→`Grave Dmg`, `Frigid Wall Dmg`→`Frigid
>   Dmg`, `Blinkbolt Dmg`→`Blinkbolt`.
>
> Both helpers match upstream by **exact string** (the `full` arg / the map
> keys). If upstream renames a label or a special-damage name, the shortening
> silently stops applying (the `full` string just passes through unchanged — no
> build error). After a bump, re-scan the label list in `describe.cc`
> (`_describe_form`) and the `special_damage_name` fields in `dat/forms/*.yaml`
> for any new string longer than ~9 chars, and confirm the `_ww_*` `full` args
> still match the current upstream strings.

## License

This project is licensed under the [GNU General Public License v2.0](LICENSE) (or later), the same license as Dungeon Crawl Stone Soup.

## Credits

- [Dungeon Crawl Stone Soup](https://github.com/crawl/crawl) — Linley Henzell, the dev team, and contributors
- [dungeon-crawl-android](https://github.com/michaelbarlow7/dungeon-crawl-android) — Michael Barlow (original Android console port)
