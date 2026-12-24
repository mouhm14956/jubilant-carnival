# Soul Chat Android

تطبيق Android لواجهة Soul Chat الحالية، مع محادثة صوتية جماعية داخل الغرف عبر
WebRTC. يستخدم التطبيق Supabase للهوية والدردشة والإشارات، ويحتاج اتصالًا بالإنترنت.

## إعداد قاعدة البيانات والصوت

اربط مشروع Supabase ثم ادفع Migration الإشارات الصوتية:

```sh
supabase link --project-ref spkefagxskolqcmisnir
supabase db push
```

بعد إنشاء حسابك، عيّن حساب المالك مشرفًا من **Supabase → SQL Editor**. استبدل
`YOUR_EMAIL` بالبريد المسجّل للحساب الذي تريد منحه صلاحيات الإدارة:

```sql
update profiles
set is_admin = true
where id = (select id from auth.users where email = 'YOUR_EMAIL')
returning num, name;
```

جهّز خادم TURN يدعم مصادقة TURN REST باستخدام مفتاح مشترك، ثم خزّن عنوانه والمفتاح
في أسرار Supabase وانشر الدالة التي تصدر بيانات اعتماد مؤقتة. لا تضع المفتاح في
ملفات التطبيق أو المستودع:

```sh
supabase secrets set TURN_URLS="turn:your-turn-host:3478" TURN_SHARED_SECRET="your-shared-secret"
supabase functions deploy turn-credentials
```

تظل المحادثات الصوتية معطلة برسالة واضحة إلى أن تُضبط بيانات TURN وتُنشر الدالة.
سر TURN المشترك يبقى داخل Edge Function، وتُصدر الدالة بيانات اعتماد مؤقتة للمستخدم
الموثّق فقط.

## بناء Android

المتطلبات: JDK 17 وAndroid SDK platform 35 وGradle 8.9. افتح المشروع في Android
Studio أو شغّل:

```sh
gradle --no-daemon :app:assembleDebug
```

ينتج APK التثبيت المحلي في `app/build/outputs/apk/debug/app-debug.apk`. يبني
GitHub Actions نسخة Debug عند الدفع أو طلب الدمج.

## إصدار Release موقّع

لإنشاء إصدار توزيع، أنشئ مفتاح توقيع Android واحتفظ بنسخة احتياطية آمنة منه. أضف
القيم التالية إلى **Repository → Settings → Secrets and variables → Actions**؛ لا
ترسلها في المحادثة ولا تضعها في Git:

- `ANDROID_KEYSTORE_BASE64`: محتوى ملف keystore بعد ترميزه بـ Base64.
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEY_ALIAS`
- `ANDROID_KEY_PASSWORD`

بعدها انشر GitHub Release لتشغيل بناء APK موقّع؛ سيظهر كعنصر
`soul-chat-release-apk`.
