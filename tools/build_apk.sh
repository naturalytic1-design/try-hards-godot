#!/bin/bash
# One-command APK build + verify for Try Hards (Godot 4.7.2, prebuilt export).
# Usage: bash tools/build_apk.sh
# 1. Refreshes the editor import cache (catches script errors early).
# 2. Exports the APK (preset "Android", package com.tryhards.game).
#    DEBUG export: it signs with the debug keystore (all APKs so far are
#    debug-key signed — fine for testing; release re-sign is a Ship-stage
#    decision). A release export fails here: no release keystore is
#    configured ("Could not find release keystore, unable to export").
# 3. Verifies it (tools/verify_apk.sh): size + MD5, native libs, zipalign
#    4096 + 16384 with 0 BAD, apksigner verify, aapt package/min/target.
# Exits non-zero if any step fails. No push, no upload, no sound.
set -e
cd "$(dirname "$0")/.."
GODOT=~/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64
export ANDROID_HOME=~/workspace/tools/android-sdk
# JAVA_HOME: the prebuilt export does not run Gradle, so any JDK works for
# the tools it shells out to; the durable workspace JDK is Temurin 21
# (the /usr/lib/jvm/java-17 path in the editor setting no longer exists on
# this VM — JDK 17 must be reinstalled before any Gradle build).

echo "== editor import refresh =="
"$GODOT" --headless --editor --quit --path .
echo "== export APK (debug) =="
"$GODOT" --headless --export-debug "Android" ./out/try-hards.apk
echo "== verify APK =="
bash tools/verify_apk.sh ./out/try-hards.apk
