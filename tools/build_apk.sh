#!/bin/bash
# One-command APK build + verify for Try Hards (Godot 4.7.2, PREBUILT export).
# Usage: bash tools/build_apk.sh
# 1. Refreshes the editor import cache (catches script errors early).
# 2. Exports the APK (preset "Android", package com.tryhards.game).
#    PREBUILT export (use_gradle_build=false in export_presets.cfg): it
#    uses the prebuilt Android template, so minSdk stays 24 (the template
#    default) — a Gradle build is needed for minSdk 26, but the Gradle
#    build is BLOCKED in this sandbox (Stage 7: the Gradle daemon dies
#    on start — "Could not receive a message from the daemon" — and the
#    distribution download fails through the proxy; see decisions.tsv).
#    DEBUG export: it signs with the debug keystore (all APKs so far are
#    debug-key signed — fine for testing; release re-sign is a Ship-stage
#    decision). A release export fails here: no release keystore is
#    configured ("Could not find release keystore, unable to export").
#    NOTE: /tmp is a 512 MB tmpfs — apksigner writes its temp copy there,
#    so keep /tmp clear (a full /tmp fails the signing with "No space
#    left on device").
# 3. Verifies it (tools/verify_apk.sh): size + MD5, native libs, zipalign
#    4096 + 16384 with 0 BAD, apksigner verify, aapt package/min/target.
# Exits non-zero if any step fails. No push, no upload, no sound.
set -e
cd "$(dirname "$0")/.."
GODOT=~/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64
export ANDROID_HOME=~/workspace/tools/android-sdk
export JAVA_HOME=~/workspace/tools/jdk17/jdk-17.0.21.1+2
export PATH="$JAVA_HOME/bin:$PATH"

echo "== editor import refresh =="
# 2026-12-14 void-map bug (APK 92040a8): in a CLEAN worktree this
# step imported NOTHING and the export shipped 45 zero-byte imported
# assets (map/guns/HUD icons/font/audio all empty — Patrick spawned
# into sky + ladder). Two causes: (1) `--editor --quit` exits before
# the import queue runs; `--import` waits for it. (2) Tracked .blend
# files abort headless import ("Blender path is invalid... Cannot
# configure blender path in headless mode") and the whole queue dies
# with them. So: move .blend files aside for import+export, restore
# on exit, then assert the neon map actually imported before export.
BLEND_ASIDE=$(mktemp -d)
restore_blends() {
  if [ -f "$BLEND_ASIDE/list" ]; then
    while IFS= read -r f; do
      mkdir -p "$(dirname "$f")"
      mv "$BLEND_ASIDE/files/$f" "$f" 2>/dev/null || true
    done < "$BLEND_ASIDE/list"
  fi
  rm -rf "$BLEND_ASIDE"
}
trap restore_blends EXIT
mkdir -p "$BLEND_ASIDE/files"
find . -name '*.blend' -not -path './.godot/*' | sed 's|^\./||' > "$BLEND_ASIDE/list"
while IFS= read -r f; do
  mkdir -p "$BLEND_ASIDE/files/$(dirname "$f")"
  mv "$f" "$BLEND_ASIDE/files/$f"
done < "$BLEND_ASIDE/list"
echo "  moved $(wc -l < "$BLEND_ASIDE/list") .blend files aside for headless import"
# Full --import in a tree that already has a working cache bloats
# the APK (163 MB vs 62 MB): it creates .import files for every
# unused asset (excluded guns' textures etc.) and all_resources
# export then ships them. Only full-import when the cache is
# missing the essentials (clean worktree = the void-map case).
CACHE_OK=1
for pat in 'fps_map_pvp_pve_game_neon.glb-*.scn' 'JetBrainsMono-Bold.ttf-*.fontdata' 'car15-fpv.glb-*.scn' 'joystick_base_outline.png-*.ctex'; do
  f=$(ls .godot/imported/$pat 2>/dev/null | head -1)
  if [ -z "$f" ] || [ ! -s "$f" ]; then CACHE_OK=0; fi
done
if [ "$CACHE_OK" = "1" ]; then
  echo "  import cache present (map/font/gun/joystick) — skipping full import to keep APK lean"
else
  echo "  import cache missing essentials — running full headless import"
  "$GODOT" --headless --import --path . < /dev/null
fi
MAP_SCN=$(ls .godot/imported/fps_map_pvp_pve_game_neon.glb-*.scn 2>/dev/null | head -1)
if [ -z "$MAP_SCN" ] || [ ! -s "$MAP_SCN" ]; then
  echo "FAIL: neon map did not import ($MAP_SCN) — refusing to export a void APK"
  exit 1
fi
echo "  neon map imported: $MAP_SCN ($(stat -c%s "$MAP_SCN") bytes)"
echo "== export APK (debug) =="
"$GODOT" --headless --export-debug "Android" ./out/try-hards.apk
echo "== verify APK =="
bash tools/verify_apk.sh ./out/try-hards.apk
