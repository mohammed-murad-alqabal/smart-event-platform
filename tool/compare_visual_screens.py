#!/usr/bin/env python3
"""Render deterministic reference-vs-Flutter comparisons for screens 01-25.

Usage: python3 tool/compare_visual_screens.py

The reference assets include a phone mockup. This script crops the inner display
area using fixed source-image coordinates, resizes it to the Widget-test golden,
and reports exact pixel difference and MAE. These are comparison diagnostics,
not a perceptual score or a claim of visual equivalence.
"""

from __future__ import annotations

import json
import statistics
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
REF_DIR = ROOT / "design/ui/assets/screens"
GOLDEN_DIR = ROOT / "test/goldens"
COMPARISON_DIR = ROOT / "docs/reviews/ui-2026-11-03/comparisons"
REPORT_DIR = ROOT / "docs/reviews/ui-2026-11-03/visual-comparisons/validated"
JSON_PATH = ROOT / "docs/reviews/ui-2026-11-03/visual-comparisons/validated-results.json"
SUMMARY_PATH = ROOT / "docs/reviews/ui-2026-11-03/visual-comparisons/final-report.md"

SCREEN_IDS = [number for number in range(1, 26) if number not in {14, 17}]
# Inner display region in the 1440x2560 reference images; excludes the phone bezel.
REFERENCE_CROP = (184, 120, 1256, 2440)
PARTIAL_SCREENS = {11}
SPECIAL_NOTES = {
    1: "اسم الملف يتضمن Splash، لكن محتوى الصورة هو شاشة تسجيل الدخول؛ الاختبار يقارن LoginPage.",
    2: "اسم الملف يتضمن Login، لكن محتوى الصورة هو شاشة Splash؛ الاختبار يقارن SplashPage.",
    11: "تغطية جزئية: golden لحالة OCR قبل التقاط صورة؛ Widget renderer لا يختبر كاميرا أو أذونات جهاز أو OCR native. أفاد المستخدم باختبار الكاميرا والأذونات على محاكيه.",
}


def reference_path(screen_id: int) -> Path:
    matches = sorted(REF_DIR.glob(f"{screen_id:02d}-*.png"))
    if len(matches) != 1:
        raise RuntimeError(f"Expected one reference for screen {screen_id:02d}, got {matches}")
    return matches[0]


def audit_path(screen_id: int) -> Path | None:
    matches = sorted((ROOT / "docs/reviews/ui-2026-11-03").glob(f"{screen_id:02d}-*.md"))
    return matches[0] if matches else None


def relative(path: Path, from_dir: Path) -> str:
    return Path(__import__("os").path.relpath(path, from_dir)).as_posix()


def main() -> None:
    COMPARISON_DIR.mkdir(parents=True, exist_ok=True)
    REPORT_DIR.mkdir(parents=True, exist_ok=True)
    results: list[dict[str, object]] = []

    for screen_id in SCREEN_IDS:
        ref_path = reference_path(screen_id)
        golden_path = GOLDEN_DIR / f"visual_screen_{screen_id:02d}.png"
        test_path = ROOT / f"test/visual_comparisons/screen_{screen_id:02d}_golden_test.dart"
        if not golden_path.is_file():
            raise FileNotFoundError(f"Missing golden: {golden_path}")
        if not test_path.is_file():
            raise FileNotFoundError(f"Missing widget test: {test_path}")

        reference = Image.open(ref_path).convert("RGB")
        width, height = reference.size
        sx, sy = width / 1440.0, height / 2560.0
        left, top, right, bottom = REFERENCE_CROP
        crop_box = (
            round(left * sx),
            round(top * sy),
            round(right * sx),
            round(bottom * sy),
        )
        reference = reference.crop(crop_box)
        golden = Image.open(golden_path).convert("RGB")
        reference = reference.resize(golden.size, Image.Resampling.LANCZOS)

        ref_array = np.asarray(reference, dtype=np.int16)
        golden_array = np.asarray(golden, dtype=np.int16)
        abs_diff = np.abs(ref_array - golden_array)
        pixel_diff = np.max(abs_diff, axis=2)
        different_pixels_pct = float(np.mean(pixel_diff != 0) * 100.0)
        different_pixels_tol10_pct = float(np.mean(pixel_diff > 10) * 100.0)
        mae_rgb = float(np.mean(abs_diff))
        per_channel_mae = [float(value) for value in np.mean(abs_diff, axis=(0, 1))]
        p95_max_channel = float(np.percentile(pixel_diff, 95))

        composite = Image.new("RGB", (golden.width * 2, golden.height + 30), (245, 246, 248))
        draw = ImageDraw.Draw(composite)
        draw.text((12, 8), f"REFERENCE {screen_id:02d}", fill=(20, 50, 56))
        draw.text((golden.width + 12, 8), f"FLUTTER {screen_id:02d}", fill=(20, 50, 56))
        composite.paste(reference, (0, 30))
        composite.paste(golden, (golden.width, 30))
        comparison_path = COMPARISON_DIR / f"screen_{screen_id:02d}_reference_vs_flutter.png"
        composite.save(comparison_path, optimize=True)

        status = "partial" if screen_id in PARTIAL_SCREENS else "rendered"
        original_audit = audit_path(screen_id)
        note = SPECIAL_NOTES.get(screen_id, "التقاط ثابت من صفحة الإنتاج باستخدام fixture محلي؛ ليس اختبار جهاز Android.")
        result: dict[str, object] = {
            "screen_id": f"{screen_id:02d}",
            "status": status,
            "reference": relative(ref_path, ROOT),
            "golden": relative(golden_path, ROOT),
            "test": relative(test_path, ROOT),
            "comparison": relative(comparison_path, ROOT),
            "reference_dimensions": [width, height],
            "golden_dimensions": list(golden.size),
            "crop_box": list(crop_box),
            "different_pixels_pct_exact": different_pixels_pct,
            "different_pixels_pct_tolerance_10": different_pixels_tol10_pct,
            "mae_rgb": mae_rgb,
            "mae_by_channel_rgb": per_channel_mae,
            "p95_max_channel_difference": p95_max_channel,
            "note": note,
            "audit_report": relative(original_audit, ROOT) if original_audit else None,
        }
        results.append(result)

        audit_link = f"[{relative(original_audit, REPORT_DIR)}]({relative(original_audit, REPORT_DIR)})" if original_audit else "غير متوفر"
        comparison_link = relative(comparison_path, REPORT_DIR)
        golden_link = relative(golden_path, REPORT_DIR)
        test_link = relative(test_path, REPORT_DIR)
        screen_report = REPORT_DIR / f"screen-{screen_id:02d}.md"
        screen_report.write_text(
            "\n".join(
                [
                    f"# تقرير المقارنة المرئية — الشاشة {screen_id:02d}",
                    "",
                    f"- الحالة: **{status}** (Widget renderer؛ لا يعني التطابق).",
                    f"- النموذج: [`{ref_path.name}`]({relative(ref_path, REPORT_DIR)}).",
                    f"- لقطة Flutter: [`visual_screen_{screen_id:02d}.png`]({golden_link}).",
                    f"- المقارنة الجانبية: [فتح الصورة]({comparison_link}).",
                    f"- الاختبار: [`screen_{screen_id:02d}_golden_test.dart`]({test_link}).",
                    f"- تدقيق الفجوات الوظيفية/البصرية السابق: {audit_link}.",
                    f"- ملاحظة الحالة: {note}",
                    "",
                    "## القياس",
                    "",
                    f"- اختلاف pixels الدقيق بعد القص/التحجيم: **{different_pixels_pct:.4f}%**.",
                    f"- اختلاف pixels مع سماحية 10/255: **{different_pixels_tol10_pct:.4f}%**.",
                    f"- MAE لقنوات RGB (0–255): **{mae_rgb:.4f}** (R/G/B: {per_channel_mae[0]:.4f}/{per_channel_mae[1]:.4f}/{per_channel_mae[2]:.4f}).",
                    f"- المئين 95 لأكبر فرق قناة: **{p95_max_channel:.1f}/255**.",
                    f"- viewport: `{golden.width}×{golden.height}`, devicePixelRatio `1.0`؛ crop المرجع: `{crop_box}` ثم Lanczos resize.",
                    "",
                    "هذه مقاييس اختلاف صور وليست similarity score؛ لا تكفي وحدها لإثبات المطابقة. لم يُستخدم Android emulator أو كاميرا حقيقية.",
                    "",
                ]
            ),
            encoding="utf-8",
        )

    JSON_PATH.write_text(json.dumps(results, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    exact = [float(row["different_pixels_pct_exact"]) for row in results]
    maes = [float(row["mae_rgb"]) for row in results]
    report_rows = []
    for row in results:
        sid = str(row["screen_id"])
        screen_report = REPORT_DIR / f"screen-{sid}.md"
        comparison = relative(ROOT / str(row["comparison"]), SUMMARY_PATH.parent)
        report_rows.append(
            f"| {sid} | {row['status']} | {float(row['different_pixels_pct_exact']):.4f}% | {float(row['different_pixels_pct_tolerance_10']):.4f}% | {float(row['mae_rgb']):.4f} | [التقرير]({relative(screen_report, SUMMARY_PATH.parent)}) | [المقارنة]({comparison}) |"
        )
    summary = [
        "# التقرير النهائي للمقارنة المرئية — 23 شاشة",
        "",
        "**النتيجة التشغيلية:** جرى تشغيل اختبارات Widget الـ23 تسلسلياً باستخدام Flutter SDK المحلي، ونجحت `23/23`. الشاشة 11 جزئية لأن OCR native يتطلب جهازاً. أفاد المستخدم بأنه اختبر الكاميرا والأذونات على محاكي Android لديه؛ لم نُعد اختبارها في هذه البيئة التي لا توفر AVD/`adb`/`emulator`.",
        "",
        "## المنهج",
        "",
        "كل مرجع 1440×2560 قُصّ إلى منطقة الشاشة الداخلية (scaled box من `(184,120,1256,2440)` على أصل 1440×2560) ثم حُجّم بـLanczos إلى golden الاختبار. التقطت goldens على `390×844`, DPR `1.0`. حُسب فرق pixels الدقيق، وفرق pixels بسماحية 10/255، وMAE RGB. الصور الجانبية والتقارير الفردية ناتجة عن الأداة `tool/compare_visual_screens.py`.",
        "",
        "> هذه المقاييس أدوات تشخيص لا درجات تطابق؛ اختلافات الخط/الموضع/الحواف والتصميم أو المحتوى قد تنتج نسباً عالية. لم يُجرِ هذا التقرير تعديلات تصميمية على كل شاشة، بل يوثق النتائج الفعلية.",
        "",
        "## ملاحظة على أسماء المرجعين 01 و02",
        "",
        "محتوى `01-splash-screen.png` هو نموذج تسجيل الدخول، ومحتوى `02-login-screen.png` هو نموذج Splash. عُكست أسماء الملفات عن صورها؛ لذلك اختبارات المقارنة موجّهة إلى `LoginPage` للشاشة 01 و`SplashPage` للشاشة 02. يجب تصحيح تسمية الأصول لاحقاً في المستودع إذا اعتمد مالك التصميم ذلك.",
        "",
        "## سجل النتائج",
        "",
        "| # | حالة التغطية | pixels مختلف exact | pixels مختلف tolerance 10 | MAE RGB | التقرير الفردي | الصورة الجانبية |",
        "|---:|---|---:|---:|---:|---|---|",
        *report_rows,
        "",
        f"المتوسط الحسابي للاختلاف الدقيق: **{statistics.mean(exact):.4f}%**؛ الوسيط: **{statistics.median(exact):.4f}%**. متوسط MAE: **{statistics.mean(maes):.4f}/255**. لا يُفسر أي رقم على أنه نسبة تطابق.",
        "",
        "## حدود الاختبار",
        "",
        "- المقارنة عبر Flutter Widget renderer، لا محاكي Android أو جهاز حقيقي.",
        "- البيانات/الهوية تُثبت محلياً في fixtures ولا تشمل Firebase أو شبكة حقيقية.",
        "- QR screenshot لا يختبر فك الكاميرا أو الأذونات (اختبارها على محاكي المستخدم تأكيد مستقل). OCR لا يلتقط بطاقة فعلية ولا يثبت تشغيل Tesseract native بالعربية.",
        "- 01/02 أصلان باسمين معكوسين؛ النتائج تتبع المحتوى الفعلي لا اسم الصورة.",
        "- 14 و17 مستثنات من هذه الدفعة، ولهما goldens وتقارير منفصلة سابقة.",
        "",
    ]
    SUMMARY_PATH.parent.mkdir(parents=True, exist_ok=True)
    SUMMARY_PATH.write_text("\n".join(summary), encoding="utf-8")
    print(f"Wrote {len(results)} reports and comparisons; exact-diff mean={statistics.mean(exact):.4f}%")
    print(f"Summary: {SUMMARY_PATH}")
    print(f"JSON: {JSON_PATH}")


if __name__ == "__main__":
    main()
