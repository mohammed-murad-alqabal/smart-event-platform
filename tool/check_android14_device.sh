#!/usr/bin/env bash
set -euo pipefail

if ! command -v adb >/dev/null 2>&1; then
  echo "adb غير مثبت؛ ثبّت Android SDK Platform-Tools ثم أعد المحاولة." >&2
  exit 2
fi

mapfile -t devices < <(adb devices | awk 'NR > 1 && $2 == "device" {print $1}')
if [[ ${#devices[@]} -eq 0 ]]; then
  echo "لا يوجد جهاز Android متصل ومصرح به عبر ADB."
  exit 3
fi

for serial in "${devices[@]}"; do
  sdk=$(adb -s "$serial" shell getprop ro.build.version.sdk | tr -d '\r')
  release=$(adb -s "$serial" shell getprop ro.build.version.release | tr -d '\r')
  model=$(adb -s "$serial" shell getprop ro.product.model | tr -d '\r')
  echo "serial=$serial model=$model android=$release sdk=$sdk"
  if [[ "$sdk" != "34" ]]; then
    echo "ERROR: الجهاز ليس Android 14 (SDK 34): $serial" >&2
    exit 4
  fi
done

echo "Android 14 device check: PASS"
