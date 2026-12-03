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
"$GODOT" --headless --editor --quit --path .
echo "== export APK (debug) =="
"$GODOT" --headless --export-debug "Android" ./out/try-hards.apk
echo "== verify APK =="
bash tools/verify_apk.sh ./out/try-hards.apk
