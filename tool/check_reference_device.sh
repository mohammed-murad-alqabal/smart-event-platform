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
  mem_kb=$(adb -s "$serial" shell cat /proc/meminfo | awk '/MemTotal:/ {print $2}' | tr -d '\r')
  echo "serial=$serial model=$model android=$release sdk=$sdk MemTotal_kB=${mem_kb:-unknown}"
  if [[ "$model" == "SM-N975U" && "$sdk" == "31" ]]; then
    echo "Approved Android reference device check: PASS"
    exit 0
  fi
done

echo "ERROR: الجهاز ليس المرجع المعتمد SM-N975U Android 12 API 31" >&2
exit 4
