#!/usr/bin/env bash
# Proves that a Connect install keeps its data when the new build is installed over it.
#
# Installs the published v9, makes the app write its own data (the language choice) and puts a
# marker file inside the app's private data directory, then installs the v10 target over it with
# `adb install -r` - the same PackageManager update the system installer sheet performs, with the
# same package name, the same signing certificate and a higher versionCode. Then it reads
# everything back off the device.
#
# No credentials are typed anywhere in this script.
set -uo pipefail
mkdir -p shots

PKG=com.nemokids.connect
ACT=$PKG/.feature.splash.SplashActivity
MARKER=files/parent-data-marker.txt
MARKER_TEXT="parent-data-marker-2026-12-19-keep-me"

echo "== device"
adb shell getprop ro.product.model | tr -d '\r'
adb shell getprop ro.build.version.release | tr -d '\r'
adb shell wm size | tr -d '\r'

sleep 10

echo "== install the published v9"
adb install -r -g app-v9.apk 2>&1 | tee shots/01-install-v9.txt
adb shell dumpsys package $PKG | grep -E "versionCode|firstInstallTime|lastUpdateTime|dataDir" | tr -d '\r' | tee shots/02-package-before.txt

echo "== launch v9 and let the app write its own preference"
adb shell am start -W -n "$ACT" 2>&1 | tail -4
sleep 14
adb exec-out screencap -p > shots/03-v9-welcome.png
# Welcome -> Start, then Choose your language -> English. These are the pixel_6 coordinates
# read from the UI hierarchy in the earlier runs.
adb shell input tap 540 2184
sleep 6
adb exec-out screencap -p > shots/04-v9-language.png
adb shell input tap 178 893
sleep 6
adb exec-out screencap -p > shots/05-v9-after-language.png

echo "== what the app stored, before the update"
adb shell run-as $PKG ls -l files | tr -d '\r' | tee shots/06-files-before.txt
adb shell run-as $PKG ls -l files/datastore | tr -d '\r' | tee shots/07-datastore-before.txt
DS=$(adb shell run-as $PKG ls files/datastore 2>/dev/null | tr -d '\r' | head -1)
echo "datastore file: ${DS:-none}"
if [ -n "${DS:-}" ]; then
  adb exec-out run-as $PKG cat "files/datastore/$DS" > shots/08-datastore-before.pb 2>/dev/null
  sha256sum shots/08-datastore-before.pb | tee shots/09-datastore-before.sha256
fi

echo "== a marker inside the app's private data directory"
adb shell "run-as $PKG sh -c 'echo $MARKER_TEXT > $MARKER'"
adb shell run-as $PKG cat $MARKER | tr -d '\r' | tee shots/10-marker-before.txt

echo "== install the v10 target OVER it (in-place update, not an uninstall)"
adb install -r app-target.apk 2>&1 | tee shots/11-install-target.txt
adb shell dumpsys package $PKG | grep -E "versionCode|firstInstallTime|lastUpdateTime|dataDir" | tr -d '\r' | tee shots/12-package-after.txt

echo "== what the app still has, after the update"
adb shell run-as $PKG ls -l files | tr -d '\r' | tee shots/13-files-after.txt
adb shell run-as $PKG ls -l files/datastore | tr -d '\r' | tee shots/14-datastore-after.txt
if [ -n "${DS:-}" ]; then
  adb exec-out run-as $PKG cat "files/datastore/$DS" > shots/15-datastore-after.pb 2>/dev/null
  sha256sum shots/15-datastore-after.pb | tee shots/16-datastore-after.sha256
fi
adb shell run-as $PKG cat $MARKER | tr -d '\r' | tee shots/17-marker-after.txt

echo "== launch the upgraded app: it should remember the language and go straight past it"
adb shell am start -W -n "$ACT" 2>&1 | tail -4
sleep 14
adb exec-out screencap -p > shots/18-v10-after-upgrade.png
timeout 20 adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
adb shell cat /sdcard/ui.xml > shots/19-v10-after-upgrade.xml 2>/dev/null

echo "== verdict"
if [ "$(adb shell run-as $PKG cat $MARKER 2>/dev/null | tr -d '\r')" = "$MARKER_TEXT" ]; then
  echo "MARKER: present after the update"
else
  echo "MARKER: GONE after the update"
fi
if [ -f shots/08-datastore-before.pb ] && [ -f shots/15-datastore-after.pb ]; then
  if cmp -s shots/08-datastore-before.pb shots/15-datastore-after.pb; then
    echo "DATASTORE: byte-identical before and after"
  else
    echo "DATASTORE: CHANGED before vs after"
  fi
fi
echo "--- package before ---"; cat shots/02-package-before.txt
echo "--- package after ---";  cat shots/12-package-after.txt

adb logcat -d -v time > shots/logcat.txt || true
if grep -q "FATAL EXCEPTION" shots/logcat.txt; then echo "CRASH in logcat"; else echo "no fatal exception"; fi
ls -l shots
