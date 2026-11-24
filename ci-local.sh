#!/usr/bin/env bash
# Runs the repository's CI checks locally. This script never deploys to Firebase.
set -uo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT_DIR" || exit 2

# Honour an explicit Flutter binary, then common local installations. The
# explicit path is useful when Flutter is installed but not exported in PATH.
if [[ -n "${FLUTTER_BIN:-}" ]]; then
  if [[ ! -x "$FLUTTER_BIN" ]]; then
    printf 'خطأ: FLUTTER_BIN ليس ملفاً تنفيذياً: %s\n' "$FLUTTER_BIN" >&2
    exit 2
  fi
  export PATH="$(dirname -- "$FLUTTER_BIN"):$PATH"
elif ! command -v flutter >/dev/null 2>&1; then
  for flutter_dir in "$HOME/flutter/bin" "/home/ubuntu/flutter/bin"; do
    if [[ -x "$flutter_dir/flutter" ]]; then
      export PATH="$flutter_dir:$PATH"
      break
    fi
  done
fi

RUN_FLUTTER=1
RUN_FIREBASE=1
RUN_DOCS=1
RUN_ANDROID=1
RUN_IOS=1
RUN_DEVICE_BENCHMARKS=0
ONLY_WAS_SET=0
REQUIRE_MOBILE_BUILDS=0
NO_PUB_GET=0
NO_NPM_CI=0
DEVICE_ID=""
DEVICE_MODEL=""
CONFIRM_PHYSICAL_DEVICE=0

PASSED=()
FAILED=()
SKIPPED=()
FLUTTER_READY=0
FIREBASE_READY=0

usage() {
  cat <<'EOF'
الاستخدام: ./ci-local.sh [خيارات]

بلا خيارات، ينفذ ما يمكن تشغيله على هذا الحاسوب من فحوص CI:
Flutter analyze/tests، Firebase Emulator tests، فحص الوثائق، وبناءات Android/iOS
إذا كانت أدوات المنصة متاحة. لا ينشر إلى Firebase ولا يرفع APK أو بيانات.

الخيارات:
  --only GROUP             تشغيل مجموعة محددة؛ يمكن تكرارها. GROUP أحد:
                           flutter, firebase, docs, android, ios, devices, all
  --skip-flutter           تخطي analyze واختبارات Flutter
  --skip-firebase          تخطي اختبارات Firebase Emulator
  --skip-docs              تخطي فحص الملفات وروابط Markdown المحلية
  --skip-android            تخطي بناء Android Debug وRelease
  --skip-ios                تخطي بناء iOS دون توقيع
  --require-mobile-builds  اعتبر غياب Android SDK أو Xcode فشلاً بدلاً من تخطي البناء
  --no-pub-get             استخدم حزم Flutter الموجودة؛ يتطلب .dart_tool/package_config.json
  --no-npm-ci              لا تشغّل npm ci؛ استخدم dependencies الموجودة محلياً
  --device-benchmarks      شغّل harnessَي NFR-02 وNFR-05 على هاتف فعلي متصل
  --device-id ID           معرّف الجهاز كما يظهر في flutter devices
  --device-model TEXT      وصف يدوي للموديل/النظام/الذاكرة في تقرير القياس
  --confirm-physical-device تأكيد يدوي بأن الهدف هاتف فعلي لا محاكي
  -h, --help               عرض هذه المساعدة

يمكن تحديد Flutter خارج PATH عبر FLUTTER_BIN=/path/to/flutter.

مثال لتشغيل harnessَي الأداء بعد توصيل هاتف Android 14+:
  ./ci-local.sh --device-benchmarks --device-id <id> \
    --device-model "Pixel 8 (Android 14, 8 GiB)" --confirm-physical-device

حالة Android 14+/ذاكرة 6 GiB وiOS 17+ لا يمكن التحقق منها آلياً بالكامل؛
أدخل الوصف الحقيقي ولا تؤكد الهاتف الفعلي إلا بعد التحقق اليدوي. البناء بلا
توقيع لا يثبت تثبيت التطبيق أو عمل الكاميرا أو جدولة الخلفية على جهاز.
EOF
}

usage_error() {
  printf 'خطأ: %s\n\n' "$1" >&2
  usage >&2
  exit 2
}

select_only() {
  local group="$1"
  if (( ONLY_WAS_SET == 0 )); then
    RUN_FLUTTER=0
    RUN_FIREBASE=0
    RUN_DOCS=0
    RUN_ANDROID=0
    RUN_IOS=0
    RUN_DEVICE_BENCHMARKS=0
    ONLY_WAS_SET=1
  fi
  case "$group" in
    flutter)  RUN_FLUTTER=1 ;;
    firebase) RUN_FIREBASE=1 ;;
    docs)     RUN_DOCS=1 ;;
    android)  RUN_ANDROID=1 ;;
    ios)      RUN_IOS=1 ;;
    devices)  RUN_DEVICE_BENCHMARKS=1 ;;
    all)
      RUN_FLUTTER=1
      RUN_FIREBASE=1
      RUN_DOCS=1
      RUN_ANDROID=1
      RUN_IOS=1
      ;;
    *) usage_error "مجموعة غير معروفة: $group" ;;
  esac
}

while (($#)); do
  case "$1" in
    --only)
      (($# >= 2)) || usage_error "يتطلب --only اسماً للمجموعة"
      select_only "$2"
      shift 2
      ;;
    --skip-flutter) RUN_FLUTTER=0; shift ;;
    --skip-firebase) RUN_FIREBASE=0; shift ;;
    --skip-docs) RUN_DOCS=0; shift ;;
    --skip-android) RUN_ANDROID=0; shift ;;
    --skip-ios) RUN_IOS=0; shift ;;
    --require-mobile-builds) REQUIRE_MOBILE_BUILDS=1; shift ;;
    --no-pub-get) NO_PUB_GET=1; shift ;;
    --no-npm-ci) NO_NPM_CI=1; shift ;;
    --device-benchmarks) RUN_DEVICE_BENCHMARKS=1; shift ;;
    --device-id)
      (($# >= 2)) || usage_error "يتطلب --device-id قيمة"
      DEVICE_ID="$2"
      shift 2
      ;;
    --device-model)
      (($# >= 2)) || usage_error "يتطلب --device-model قيمة"
      DEVICE_MODEL="$2"
      shift 2
      ;;
    --confirm-physical-device) CONFIRM_PHYSICAL_DEVICE=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage_error "خيار غير معروف: $1" ;;
  esac
done

if (( RUN_DEVICE_BENCHMARKS )); then
  [[ -n "$DEVICE_ID" ]] || usage_error "يتطلب --device-benchmarks الخيار --device-id"
  [[ -n "$DEVICE_MODEL" ]] || usage_error "يتطلب --device-benchmarks الخيار --device-model"
  (( CONFIRM_PHYSICAL_DEVICE == 1 )) || usage_error "يتطلب --device-benchmarks الخيار --confirm-physical-device"
fi

if (( REQUIRE_MOBILE_BUILDS )) && (( RUN_ANDROID == 0 && RUN_IOS == 0 )); then
  usage_error "--require-mobile-builds لا يتوافق مع تخطي بناءَي Android وiOS كليهما"
fi

record_pass() { PASSED+=("$1"); }
record_fail() { FAILED+=("$1"); }
record_skip() { SKIPPED+=("$1 — $2"); }

run_phase() {
  local label="$1"
  shift
  printf '\n==> %s\n' "$label"
  if "$@"; then
    printf 'PASS: %s\n' "$label"
    record_pass "$label"
    return 0
  else
    local status=$?
    printf 'FAIL: %s (exit %s)\n' "$label" "$status" >&2
    record_fail "$label"
    return 1
  fi
}

skip_phase() {
  local label="$1"
  local reason="$2"
  if (( REQUIRE_MOBILE_BUILDS )) && [[ "$label" == *"بناء Android"* || "$label" == *"بناء iOS"* ]]; then
    printf 'FAIL: %s — %s\n' "$label" "$reason" >&2
    record_fail "$label — $reason"
  else
    printf 'SKIP: %s — %s\n' "$label" "$reason"
    record_skip "$label" "$reason"
  fi
}

flutter_packages_needed=0
if (( RUN_FLUTTER || RUN_ANDROID || RUN_IOS || RUN_DEVICE_BENCHMARKS )); then
  flutter_packages_needed=1
fi

if (( flutter_packages_needed )); then
  if ! command -v flutter >/dev/null 2>&1; then
    printf 'FAIL: Flutter SDK غير موجود؛ أضف flutter إلى PATH أو عيّن FLUTTER_BIN.\n' >&2
    record_fail "Flutter SDK"
  else
    printf 'Flutter: %s\n' "$(command -v flutter)"
    flutter --version | head -n 1 || true
    if (( NO_PUB_GET )); then
      if [[ -s .dart_tool/package_config.json ]]; then
        printf 'SKIP: flutter pub get — --no-pub-get مستخدم وملف الحزم المحلي موجود.\n'
        record_skip "flutter pub get" "--no-pub-get؛ استخدام .dart_tool الموجود"
        FLUTTER_READY=1
      else
        printf 'FAIL: --no-pub-get مستخدم لكن .dart_tool/package_config.json غير موجود.\n' >&2
        record_fail "Flutter dependencies"
      fi
    elif run_phase "حل تبعيات Flutter (flutter pub get)" flutter pub get; then
      FLUTTER_READY=1
    fi
  fi
fi

if (( RUN_FLUTTER )); then
  if (( FLUTTER_READY )); then
    run_phase "تحليل Dart/Flutter (flutter analyze)" flutter analyze || true
    # Run serially without coverage collection: Flutter tester/coverage subprocesses
    # can crash or hang around golden tests on some local Linux environments.
    run_phase "مجموعة Flutter الكاملة (كل test/ بما فيها UI/golden)" \
      flutter test --dart-define=use_arabic=true --concurrency=1 || true
  else
    skip_phase "Flutter analyze والاختبارات" "تعذر تجهيز Flutter dependencies"
  fi
fi

validate_docs() {
  test -s README.md || return 1
  test -s LICENSE || return 1
  test -s docs/README.md || return 1
  test -s docs/05-software-requirements-specification.md || return 1
  test -s docs/14-test-strategy-and-requirements-traceability.md || return 1
  python3 - <<'PY'
from pathlib import Path
import re
import subprocess

required = [
    Path('README.md'),
    Path('LICENSE'),
    Path('docs/README.md'),
    Path('docs/05-software-requirements-specification.md'),
    Path('docs/14-test-strategy-and-requirements-traceability.md'),
]
for path in required:
    if not path.is_file() or path.stat().st_size == 0:
        raise SystemExit(f'ملف أساسي مفقود أو فارغ: {path}')

raw = subprocess.run(
    ['git', 'ls-files', '-z', '--cached', '--others', '--exclude-standard'],
    check=True,
    stdout=subprocess.PIPE,
).stdout
markdown_files = [Path(item.decode('utf-8')) for item in raw.split(b'\0') if item and item.endswith(b'.md')]
missing = []
link_pattern = re.compile(r'\]\(([^)#]+)(?:#[^)]+)?\)')
for markdown in markdown_files:
    if not markdown.is_file():
        continue
    text = markdown.read_text(encoding='utf-8')
    for reference in link_pattern.findall(text):
        if reference.startswith(('http://', 'https://', 'mailto:')):
            continue
        target = (markdown.parent / reference).resolve()
        if not target.exists():
            missing.append(f'{markdown}: {reference}')

if missing:
    raise SystemExit('روابط محلية مفقودة:\n' + '\n'.join(missing))
print(f'تم التحقق من الملفات الأساسية والروابط المحلية في {len(markdown_files)} ملف Markdown.')
PY
}

if (( RUN_DOCS )); then
  if command -v python3 >/dev/null 2>&1 && command -v git >/dev/null 2>&1; then
    run_phase "فحص الملفات الأساسية وروابط Markdown المحلية" validate_docs || true
  else
    printf 'FAIL: فحص الوثائق يتطلب python3 وgit.\n' >&2
    record_fail "فحص الوثائق — python3/git غير متاح"
  fi
fi

if (( RUN_FIREBASE )); then
  firebase_prerequisites_ok=1
  if ! command -v node >/dev/null 2>&1; then
    printf 'FAIL: Node.js غير موجود في PATH.\n' >&2
    record_fail "Firebase prerequisites — Node.js"
    firebase_prerequisites_ok=0
  else
    printf 'Node: %s\n' "$(node --version)"
  fi
  if ! command -v npm >/dev/null 2>&1; then
    printf 'FAIL: npm غير موجود في PATH.\n' >&2
    record_fail "Firebase prerequisites — npm"
    firebase_prerequisites_ok=0
  fi
  if ! command -v java >/dev/null 2>&1; then
    printf 'FAIL: Java غير موجود في PATH؛ Firebase Emulator يحتاج Java.\n' >&2
    record_fail "Firebase prerequisites — Java"
    firebase_prerequisites_ok=0
  else
    java_output="$(java -version 2>&1 | head -n 1)"
    java_major="$(printf '%s\n' "$java_output" | sed -E 's/.*version "([0-9]+).*/\1/; t; s/.* ([0-9]+)\..*/\1/')"
    printf 'Java: %s\n' "$java_output"
    if [[ ! "$java_major" =~ ^[0-9]+$ ]] || (( java_major < 17 )); then
      printf 'FAIL: يتطلب Firebase Emulator Java 17+ (CI يستخدم Java 21).\n' >&2
      record_fail "Firebase prerequisites — Java 17+"
      firebase_prerequisites_ok=0
    fi
  fi

  if (( firebase_prerequisites_ok )); then
    if (( NO_NPM_CI )); then
      printf 'SKIP: npm ci — --no-npm-ci مستخدم؛ سيُختبر وجود الحزم عند استدعاء أوامر npm.\n'
      record_skip "npm ci" "--no-npm-ci"
      FIREBASE_READY=1
    else
      firestore_install_ok=0
      functions_install_ok=0
      if run_phase "تثبيت تبعيات اختبارات Firebase" npm ci --prefix test/firestore; then firestore_install_ok=1; fi
      if run_phase "تثبيت تبعيات Cloud Functions" npm ci --prefix functions; then functions_install_ok=1; fi
      if (( firestore_install_ok && functions_install_ok )); then FIREBASE_READY=1; fi
    fi
  fi

  if (( FIREBASE_READY )); then
    run_phase "اختبارات Firestore Rules على Emulator التجريبي" npm run test:rules --prefix test/firestore || true
    run_phase "اختبارات Firestore وStorage Rules على Emulator" npm run test:storage-rules --prefix test/firestore || true
    run_phase "اختبارات Cloud Functions على Emulator" npm run test:functions --prefix test/firestore || true
    run_phase "اختبار الاحتفاظ/تنظيف المرفقات" npm test --prefix functions || true
  else
    skip_phase "Firebase Emulator tests" "تعذر تثبيت dependencies أو تهيئة المتطلبات"
  fi
fi

android_sdk=""
find_android_sdk() {
  local candidate local_properties_sdk
  for candidate in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}" "$HOME/Android/Sdk" "$HOME/Library/Android/sdk"; do
    if [[ -n "$candidate" && -d "$candidate" ]]; then
      printf '%s' "$candidate"
      return 0
    fi
  done
  if [[ -f android/local.properties ]]; then
    local_properties_sdk="$(sed -n 's/^sdk\.dir=//p' android/local.properties | tail -n 1)"
    local_properties_sdk="${local_properties_sdk//\\:/:}"
    local_properties_sdk="${local_properties_sdk//\\ / }"
    if [[ -n "$local_properties_sdk" && -d "$local_properties_sdk" ]]; then
      printf '%s' "$local_properties_sdk"
      return 0
    fi
  fi
  return 1
}

if (( RUN_ANDROID )); then
  if android_sdk="$(find_android_sdk)"; then
    export ANDROID_HOME="${ANDROID_HOME:-$android_sdk}"
    export ANDROID_SDK_ROOT="${ANDROID_SDK_ROOT:-$android_sdk}"
    if (( FLUTTER_READY )); then
      run_phase "بناء Android Debug APK" flutter build apk --debug --dart-define=use_arabic=true || true
      run_phase "بناء Android Release APK" flutter build apk --release --dart-define=use_arabic=true || true
    else
      skip_phase "بناء Android Debug APK" "تعذر تجهيز Flutter dependencies"
      skip_phase "بناء Android Release APK" "تعذر تجهيز Flutter dependencies"
    fi
  else
    skip_phase "بناء Android Debug APK" "Android SDK غير موجود؛ عيّن ANDROID_HOME/ANDROID_SDK_ROOT أو sdk.dir"
    skip_phase "بناء Android Release APK" "Android SDK غير موجود؛ عيّن ANDROID_HOME/ANDROID_SDK_ROOT أو sdk.dir"
  fi
fi

if (( RUN_IOS )); then
  if [[ "$(uname -s)" != "Darwin" ]]; then
    skip_phase "بناء iOS Debug دون توقيع" "يتطلب macOS وXcode؛ البناء لا يعمل على Linux/Windows"
  elif ! command -v xcodebuild >/dev/null 2>&1; then
    skip_phase "بناء iOS Debug دون توقيع" "Xcode command-line tools غير متاحة"
  elif (( FLUTTER_READY )); then
    printf '\n--- Xcode ---\n'
    xcodebuild -version || true
    swift --version 2>/dev/null | head -n 1 || true
    run_phase "بناء iOS Debug دون توقيع" \
      flutter build ios --debug --no-codesign --dart-define=use_arabic=true || true
  else
    skip_phase "بناء iOS Debug دون توقيع" "تعذر تجهيز Flutter dependencies"
  fi
fi

if (( RUN_DEVICE_BENCHMARKS )); then
  if (( FLUTTER_READY )); then
    if flutter devices --machine 2>/dev/null | python3 -c 'import json,sys; target=sys.argv[1]; devices=json.load(sys.stdin); sys.exit(0 if any(str(d.get("id", "")) == target for d in devices) else 1)' "$DEVICE_ID"; then
      git_sha="$(git rev-parse HEAD 2>/dev/null || printf 'unknown')"
      if [[ -z "$(git status --porcelain --untracked-files=all 2>/dev/null)" ]]; then
        git_tree_state="clean"
      else
        git_tree_state="dirty"
      fi
      run_phase "NFR-02 QR والتوصيات على الجهاز الفعلي" \
        flutter drive --profile \
          --dart-define=use_arabic=true \
          --dart-define="benchmark_device_model=$DEVICE_MODEL" \
          --dart-define=benchmark_physical_device_confirmed=true \
          --dart-define="benchmark_git_sha=$git_sha" \
          --dart-define="benchmark_git_tree_state=$git_tree_state" \
          --driver=test_driver/integration_test.dart \
          --target=integration_test/nfr02_device_performance_benchmark_test.dart \
          -d "$DEVICE_ID" || true
      run_phase "NFR-05 SQLite على الجهاز الفعلي" \
        flutter drive --profile \
          --dart-define=use_arabic=true \
          --dart-define="benchmark_device_model=$DEVICE_MODEL" \
          --dart-define=benchmark_physical_device_confirmed=true \
          --dart-define="benchmark_git_sha=$git_sha" \
          --driver=test_driver/integration_test.dart \
          --target=integration_test/organizer_scale_benchmark_test.dart \
          -d "$DEVICE_ID" || true
    else
      printf 'FAIL: الجهاز %s غير ظاهر في flutter devices --machine.\n' "$DEVICE_ID" >&2
      record_fail "NFR-02/NFR-05 device benchmarks — الجهاز غير متصل"
    fi
  else
    skip_phase "NFR-02/NFR-05 device benchmarks" "تعذر تجهيز Flutter dependencies"
  fi
else
  record_skip "NFR-02/NFR-05 device benchmarks" "لم تُطلب؛ تتطلب هاتفاً فعلياً موصولاً وتأكيداً يدوياً"
fi

if command -v git >/dev/null 2>&1; then
  run_phase "فحص مسافات Git (unstaged/staged)" bash -c 'git diff --check && git diff --cached --check' || true
fi

printf '\n================ ملخص ci-local.sh ================\n'
printf 'نجح: %d | فشل: %d | تخطّى: %d\n' "${#PASSED[@]}" "${#FAILED[@]}" "${#SKIPPED[@]}"
if ((${#PASSED[@]})); then
  printf '\nناجح:\n'
  printf '  - %s\n' "${PASSED[@]}"
fi
if ((${#SKIPPED[@]})); then
  printf '\nمتخطّى:\n'
  printf '  - %s\n' "${SKIPPED[@]}"
fi
if ((${#FAILED[@]})); then
  printf '\nفاشل:\n' >&2
  printf '  - %s\n' "${FAILED[@]}" >&2
  printf '\nالنتيجة: فشل واحد أو أكثر؛ راجع أول خطأ أعلاه.\n' >&2
  exit 1
fi
if ((${#SKIPPED[@]})); then
  printf '\nالنتيجة: نجحت الفحوص المنفذة؛ توجد فحوص متخطّاة كما هو موضح أعلاه.\n'
else
  printf '\nالنتيجة: نجحت جميع الفحوص المحددة والمتاحة.\n'
fi
