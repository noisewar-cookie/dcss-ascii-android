#!/bin/bash
#
# setup.sh — Prepare the dcss-ascii-android build tree.
#
# Run from the android-console-patches/ directory.
# Prerequisites: git, perl, python (with PyYAML), g++ (for tilegen)
#
# This script:
#   1. Creates the jni/ junction/symlink
#   2. Copies custom files (Android.mk, Application.mk, libandroid.cc) into the submodule
#   3. Applies patches to upstream files (initfile.cc, main.cc, syscalls.cc)
#   4. Generates all required headers (version, species, jobs, monsters, forms, art, tiles, etc.)

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
SOURCE_DIR="$PROJECT_DIR/android-crawl-console/crawl-ref/source"
PATCHES_DIR="$SCRIPT_DIR"

echo "=== dcss-ascii-android setup ==="
echo "Project: $PROJECT_DIR"
echo "Source:  $SOURCE_DIR"
echo ""

# ── Step 1: Create jni symlink ──
echo "Creating jni → android-crawl-console/crawl-ref/source link..."
cd "$PROJECT_DIR"
if [ ! -e jni ]; then
    if [[ "$OSTYPE" == "msys"* || "$OSTYPE" == "cygwin"* ]]; then
        cmd //c "mklink /J jni android-crawl-console\crawl-ref\source"
    else
        ln -sv android-crawl-console/crawl-ref/source jni
    fi
else
    echo "  jni already exists, skipping."
fi
echo ""

# ── Step 2: Copy custom files into submodule ──
echo "Copying custom files into submodule source..."
cp -v "$PATCHES_DIR/Android.mk" "$SOURCE_DIR/Android.mk"
cp -v "$PATCHES_DIR/Application.mk" "$SOURCE_DIR/Application.mk"
cp -v "$PATCHES_DIR/libandroid.cc" "$SOURCE_DIR/libandroid.cc"
cp -v "$PATCHES_DIR/android-recorder.cc" "$SOURCE_DIR/android-recorder.cc"
cp -v "$PATCHES_DIR/android-recorder.h" "$SOURCE_DIR/android-recorder.h"
echo ""

# ── Step 3: Apply patches to upstream files ──
echo "Applying patches to upstream files..."
cd "$PROJECT_DIR/android-crawl-console"
for patch in "$PATCHES_DIR"/*.patch; do
    if [ -f "$patch" ]; then
        echo "  Applying $(basename "$patch")..."
        if git apply --check "$patch" 2>/dev/null; then
            git apply "$patch"
        elif git apply --check --reverse "$patch" 2>/dev/null; then
            echo "  (already applied — skipping)"
        else
            # Usually an upstream bump moved the patched code. Port it by hand
            # (see the dcss_version_update skill), then regenerate the .patch.
            echo "ERROR: $(basename "$patch") conflicts with upstream." >&2
            exit 1
        fi
    fi
done
echo ""

# ── Step 3b2: Sync upstream LICENSE into assets ──
# GPL-2.0+ compliance: ship the license text alongside the binary in the APK.
# Sourced from the submodule so upstream bumps refresh it automatically.
echo "Syncing LICENSE into assets..."
cp -v "$PROJECT_DIR/android-crawl-console/LICENSE" "$PROJECT_DIR/assets/LICENSE.txt"

# DCSS credits go inline in help.html (its WebView can't open a linked .txt).
echo "Syncing CREDITS.txt into assets/help.html..."
HELP_HTML="$PROJECT_DIR/assets/help.html"
CREDITS_SRC="$PROJECT_DIR/android-crawl-console/crawl-ref/CREDITS.txt"
if ! grep -q "CREDITS:BEGIN" "$HELP_HTML" || ! grep -q "CREDITS:END" "$HELP_HTML"; then
    echo "ERROR: CREDITS:BEGIN/END markers missing from assets/help.html" >&2
    exit 1
fi
CREDITS_ESC=$(mktemp)
sed -e '1s/^\xEF\xBB\xBF//' -e 's/\r$//' -e 's/&/\&amp;/g' -e 's/</\&lt;/g' \
    -e 's/>/\&gt;/g' "$CREDITS_SRC" > "$CREDITS_ESC"
awk -v src="$CREDITS_ESC" '
    /CREDITS:BEGIN/ { print; print "<pre class=\"credits\">";
                      while ((getline l < src) > 0) print l;
                      print "</pre>"; skip = 1; next }
    /CREDITS:END/   { skip = 0 }
    !skip' "$HELP_HTML" > "$HELP_HTML.tmp" && mv "$HELP_HTML.tmp" "$HELP_HTML"
rm -f "$CREDITS_ESC"
echo ""

# ── Step 3b2b: Compile release changelogs into assets/docs ──
# Concatenates every metadata/en-US/changelogs/<N>.txt (our fork's Play Store
# release notes), newest version first, into one HTML page shown by
# ChangelogActivity. The folder is globbed, so a new release's notes are picked
# up automatically on the next build — no manual step. assets/docs/ is not part
# of the dat-hash, and the page is read straight from the APK via
# file:///android_asset/docs/changelogs.html, so this never gates re-extraction.
echo "Compiling release changelogs into assets/docs/changelogs.html..."
CL_SRC="$PROJECT_DIR/metadata/en-US/changelogs"
CL_DST="$PROJECT_DIR/assets/docs/changelogs.html"
mkdir -p "$(dirname "$CL_DST")"
{
    cat <<'HTML_HEAD'
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>
body { background:#000; color:#cfcfcf; font-family:sans-serif;
       margin:0; padding:14px 14px 28px; }
h1 { color:#e0b64c; font-size:20px; margin:6px 0 18px; }
.entry { border-bottom:1px solid #2a2a2a; padding:0 0 14px; margin:0 0 14px; }
.entry:last-child { border-bottom:none; }
.txt { word-wrap:break-word; font-family:monospace;
       font-size:14px; line-height:1.45; }
.txt div { white-space:pre-wrap; }
.b { padding-left:2ch; text-indent:-2ch; }
</style>
</head>
<body>
<h1>Changelog</h1>
HTML_HEAD
    for n in $(ls "$CL_SRC" | sed -n 's/\.txt$//p' | sort -rn); do
        f="$CL_SRC/$n.txt"
        [ -f "$f" ] || continue
        # 1-4 are duplicates of 5 (the first release's notes).
        [ "$n" -ge 5 ] || continue
        # One div per line so "• " bullets get a hanging indent on wrap.
        echo '<div class="entry txt">'
        sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' \
            -e 's/^• .*/<div class="b">&<\/div>/' -e t \
            -e 's/^$/<br>/' -e t \
            -e 's/.*/<div>&<\/div>/' "$f"
        echo '</div>'
    done
    cat <<'HTML_TAIL'
</body>
</html>
HTML_TAIL
} > "$CL_DST"
echo "  $(ls "$CL_SRC"/*.txt | wc -l) changelog entries compiled."

# Also drop the changelog of Preferences.RELEASE_NOTES_MODAL_VERSION verbatim
# into assets/docs/latest_release.txt for GameActivity's one-time "what's new"
# modal, so a hotfix that doesn't bump it keeps showing the bumped notes.
CL_LATEST_N=$(sed -n 's/.*int RELEASE_NOTES_MODAL_VERSION = \([0-9]*\);.*/\1/p' \
    "$PROJECT_DIR/src/com/crawlmb/Preferences.java")
if [ ! -f "$CL_SRC/$CL_LATEST_N.txt" ]; then
    echo "ERROR: no changelog for RELEASE_NOTES_MODAL_VERSION ($CL_LATEST_N)" >&2
    exit 1
fi
cp "$CL_SRC/$CL_LATEST_N.txt" "$PROJECT_DIR/assets/docs/latest_release.txt"
echo "  latest_release.txt = changelog $CL_LATEST_N."
echo ""

# ── Step 3b3: Sync title_*.png splash images into res/drawable ──
# SplashActivity randomly picks one of these as the startup background. Upstream
# adds new ones each release (see TITLEIMGS in source/Makefile). Filenames are
# lowercased on copy because Android resource IDs require [a-z0-9_.] only.
echo "Syncing title_*.png splash images into res/drawable..."
TILES_SRC="$PROJECT_DIR/android-crawl-console/crawl-ref/source/dat/tiles"
DRAWABLE_DST="$PROJECT_DIR/res/drawable"
for src in "$TILES_SRC"/title_*.png; do
    name="$(basename "$src" .png)"
    lower="$(echo "$name" | tr '[:upper:]' '[:lower:]')"
    cp "$src" "$DRAWABLE_DST/$lower.png"
done
echo "  $(ls "$DRAWABLE_DST"/title_*.png | wc -l) title images in res/drawable/"
echo ""

# ── Step 4: Generate headers ──
echo "Generating headers..."
cd "$SOURCE_DIR"

echo "  Version and config headers..."
perl util/gen_ver.pl build.h
perl util/gen-cflg.pl compflag.h "" "" ""

echo "  YAML-based generators (species, jobs, monsters, forms)..."
python util/species-gen.py dat/species/ util/species-gen/ species-data.h aptitudes.h species-groups.h species-type.h
python util/job-gen.py dat/jobs/ util/job-gen/ job-data.h job-groups.h job-type.h
python util/mon-gen.py dat/mons/ util/mon-gen/ mon-data.h
python util/form-gen.py dat/forms/ util/form-gen/ transformation.h form-data.h

echo "  Perl generators (art, monsters, commands, lua, mi-enum)..."
perl util/art-data.pl
perl util/gen-mst.pl
perl util/cmd-name.pl
perl util/gen-luatags.pl
perl util/gen-mi-enum

echo ""
echo "  Building tilegen..."
# Rebuild when upstream changed the tool sources (e.g. a version bump).
if [ ! -f tilegen.exe ] && [ ! -f tilegen ] \
   || [ -n "$(find rltiles/tool -newer tilegen.exe 2>/dev/null | head -1)" ]; then
    cd rltiles/tool
    g++ -O0 -o ../../tilegen.exe tile.cc tile_colour.cc tile_list_processor.cc tile_page.cc main.cc -I../../contrib/lua/src
    cd ../..
    echo "  tilegen built."
else
    echo "  tilegen already exists, skipping build."
fi

echo "  Generating tile headers..."
cd rltiles
for tile in main dngn floor wall feat player gui icons; do
    ../tilegen.exe -c "dc-${tile}.txt"
done
cd ..

# ── Step 5: Generate help docs and sync into assets/docs ──
# command.cc:_get_help_section() opens every entry in help_files[] and asserts
# on failure. Missing any of these crashes the app when '?' is pressed in-game.
# The first three are untracked upstream (Makefile GENERATED_DOCS); regenerate
# them with the Makefile's recipes, after Step 4's species headers exist.
echo ""
echo "Generating help docs and syncing into assets/docs..."
DOCS_SRC="$PROJECT_DIR/android-crawl-console/crawl-ref/docs"
DOCS_DST="$PROJECT_DIR/assets/docs"
perl util/gen-apt.pl "$DOCS_SRC/aptitudes.txt" "$DOCS_SRC/template/apt-tmpl.txt" \
    species-data.h aptitudes.h util/gen-apt.pl
cp "$DOCS_SRC/quickstart.md" "$DOCS_SRC/quickstart.txt"
perl util/unrest.pl < "$DOCS_SRC/crawl_manual.rst" > "$DOCS_SRC/crawl_manual.txt"
mkdir -p "$DOCS_DST"
for f in crawl_manual.txt aptitudes.txt quickstart.txt macros_guide.txt options_guide.txt; do
    cp -v "$DOCS_SRC/$f" "$DOCS_DST/$f"
done

# ── Step 6: Mirror upstream dat/ into assets/dat ──
# Runs after Step 4: gen-luatags.pl writes dat/dlua/tags.lua.
echo "Mirroring dat/ into assets/dat..."
rm -rf "$PROJECT_DIR/assets/dat"
cp -r "$SOURCE_DIR/dat" "$PROJECT_DIR/assets/dat"
echo ""

# ── Step 6b: Sync upstream settings/ into assets/settings ──
# init.txt and macro.txt are ours; everything else is stock upstream.
echo "Syncing settings/ into assets/settings..."
for f in "$PROJECT_DIR/android-crawl-console/crawl-ref/settings"/*; do
    [ "$(basename "$f")" = init.txt ] && continue
    cp -r "$f" "$PROJECT_DIR/assets/settings/"
done
echo ""

# ── Step 7: Compute content hash of assets/dat/ ──
# SplashActivity reads this and compares to the installed copy in filesDir.
# If they match, dat/ is not re-extracted on launch — preserving file mtimes
# so DCSS's TextDB freshness check (database.cc:_needs_update) keeps the
# already-built SQLite caches valid. Hashes content + relative path only;
# mtimes/sizes/perms are ignored so identical content always produces the
# same hash regardless of when the tree was checked out.
echo "Computing assets/dat/ content hash..."
DAT_DIR="$PROJECT_DIR/assets/dat"
HASH_FILE="$PROJECT_DIR/assets/dat-hash.txt"
(
    cd "$DAT_DIR"
    find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum
) | sha256sum | awk '{print $1}' > "$HASH_FILE"
echo "  dat-hash.txt: $(cat "$HASH_FILE")"
echo ""

echo ""
echo "=== Setup complete ==="
echo "You can now build the APK with: ./gradlew assembleDebug"
