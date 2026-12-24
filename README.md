# Soul Chat Android

يحتوي مجلد `app/` على ملفات التطبيق كما وردت في `soulchat-project.zip513.zip`.
لا يتضمن هذا التغيير أي ملفات SQL أو ترحيلات لقاعدة البيانات.

## بناء APK

المتطلبات: JDK 17 وAndroid SDK platform 34 وGradle 8.9.

```sh
gradle --no-daemon :app:assembleDebug
```

ينتج ملف APK في `app/build/outputs/apk/debug/app-debug.apk`. يبني GitHub Actions
نسخة Debug عند الدفع أو طلب الدمج، ويرفعها باسم `soul-chat-debug-apk`.
