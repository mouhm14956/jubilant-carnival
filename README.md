# Soul Chat Android

يحتوي مجلد `app/` على ملفات التطبيق كما وردت في `soulchat-project.zip513.zip`.
يتضمن الملف `soulchat.sql256.sql` مخطط قاعدة بيانات Supabase الكامل.

## إعداد قاعدة البيانات

أنشئ مشروع Supabase جديد، ثم الصق محتوى `soulchat.sql256.sql` كاملاً في SQL Editor واضغط Run.

## تأكيد البريد الإلكتروني

في Supabase افتح **Authentication > URL Configuration** وأضف الرابط التالي إلى **Redirect URLs**:

```text
com.soulchat.app://auth/callback
```

فعّل تأكيد الإيميل من إعدادات Email في Authentication، ثم أعد تثبيت التطبيق بعد بناءه بهذا الإصدار.

## بناء APK

المتطلبات: JDK 17 وAndroid SDK platform 34 وGradle 8.9.

```sh
gradle --no-daemon :app:assembleDebug
```

ينتج ملف APK في `app/build/outputs/apk/debug/app-debug.apk`. يبني GitHub Actions
نسخة Debug عند الدفع أو طلب الدمج، ويرفعها باسم `soul-chat-debug-apk`.
