# نماذج Tesseract المضمّنة

يستخدم التطبيق نماذج `tessdata_fast` الرسمية المتوافقة مع Tesseract LSTM 4/5. ثُبّت المصدر على revision `87416418657359cb625c412a48b6e1d6d41c29bd` بدلاً من الاعتماد على فرع متحرك.

- `ara.traineddata`: العربية، SHA-256 `e3206d3dc87fd50c24a0fb9f01838615911d25168f4e64415244b67d2bb3e729`
- `eng.traineddata`: الإنجليزية، SHA-256 `7d4322bd2a7749724879683fc3912cb542f19906c83bcc1a52132556427170b2`

المصدر: https://github.com/tesseract-ocr/tessdata_fast/tree/87416418657359cb625c412a48b6e1d6d41c29bd
الترخيص: Apache License 2.0، وانظر `LICENSE-APACHE-2.0.txt` المرفق.

أضيف النموذجان معاً لأن بطاقات العمل غالباً تمزج الأسماء العربية ببيانات إنجليزية. الحجم الإجمالي للملفين نحو 5.3 MiB قبل ضغط حزمة التطبيق. يحدّد `assets/tessdata_config.json` أسماء الملفات التي يحمّلها Plugin إلى مساحة التطبيق الخاصة.
