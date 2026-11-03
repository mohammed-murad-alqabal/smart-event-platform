# Local Flutter Tesseract fork

This directory is based on `flutter_tesseract_ocr` 0.4.31 from pub.dev, retaining its BSD license and original Android/iOS implementations. It is a project-local fork because the published plugin forwards OCR `args` on Android but ignores them on iOS.

## Project patches

- iOS applies `tessedit_char_whitelist`, `tessedit_char_blacklist`, and `preserve_interword_spaces` through the public `SwiftyTesseract` 3.x properties.
- Android treats `reset_engine=1` as a control flag and reinitializes the TessBaseAPI once at the start of each new card. This prevents phone/email whitelists from leaking between scans while retaining one initialized engine for the three passes on that card.
- Android applies `psm` and arbitrary Tesseract variables through TessBaseAPI. The iOS SwiftyTesseract 3.x wrapper used by upstream does not expose page-segmentation mode or arbitrary variables, so those settings are not applied on iOS; iOS still applies the field character whitelist and spacing option.
- No training data or OCR source image is stored by this plugin. The app service owns temporary image creation and deletion.

The fork intentionally excludes the upstream example application and its extra language models. When updating the upstream plugin, preserve these patches and rerun Android/iOS native builds plus the app's OCR tests.
