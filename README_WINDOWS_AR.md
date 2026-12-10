# نسخة الويندوز (ألمعي) — بدون إشعارات

1. أنشئ repo جديد على GitHub (Public) وارفع كل ملفات هذا المجلد، ومنها `.github/workflows/build-windows.yml`.
2. (للأونلاين) في Settings > Secrets and variables > Actions > Variables أنشئ متغير `CLOUD_URL` بنفس رابط Firebase المستخدم في نسخة الموبايل.
3. في Settings > Actions > General > Workflow permissions اختر Read and write.
4. Actions > Build Windows > Run workflow.
5. من Releases نزّل `Almaei-Windows.zip`، فك الضغط، وشغّل `studyspark.exe` (لا تنقله بعيدًا عن بقية الملفات في نفس المجلد).

ملاحظات: الحسابات والبيانات منفصلة عن الموبايل (قاعدة بيانات محلية لكل جهاز)، لكن الأصدقاء والرسائل والمنشورات تعمل عبر Firebase. لا توجد إشعارات في هذه النسخة.
