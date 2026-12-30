# دليل نشر وحماية تطبيق مسار (Masar v2.12.0)

هذا الملف يوضح خطوات رفع **مسار** على أي سيرفر والعمل بنسخة واقعية محمية.

---

## 1. تشغيل السيرفر (Backend)
يتطلب السيرفر **Node.js 22 أو أحدث** (بدون أي حزم خارجية إضافية):

```bash
cd backend
cp .env.example .env
# عدّل JWT_SECRET بمفتاح عشوائي قوي:
node -e "console.log(require('crypto').randomBytes(48).toString('hex'))"
# (اختياري) ضع قيمة سرية في APP_CLIENT_KEY لقبول الطلبات من تطبيقك الرسمي فقط

npm start
```

### التشغيل عبر Docker
```bash
cd backend
docker build -t masar-api .
docker run -d --name masar-api -p 4000:4000 \
  -e JWT_SECRET="ضع-مفتاحك-السري-الطويل" \
  -e APP_CLIENT_KEY="ضع-مفتاح-التطبيق-الاختياري" \
  -v masar-data:/app/data \
  masar-api
```

### النشر على Render (مجاني)
1. تأكد أن مستودع GitHub **خاص (`Private`)**.
2. من لوحة Render: `New +` ← `Blueprint` ← اختر المستودع `masar`.
3. أضف متغيرات البيئة `JWT_SECRET` و`APP_CLIENT_KEY`.

---

## 2. بناء نسخة Android محمية للإنتاج (APK)
```bash
cd mobile
flutter build apk --release \
  --obfuscate \
  --split-debug-info=build/app/outputs/symbols \
  --dart-define=ALLOW_DEMO=false \
  --dart-define=API_URL=https://your-server.example.com \
  --dart-define=APP_KEY=ضع-نفس-قيمة-APP_CLIENT_KEY
```

### إجراءات الأمان المفعّلة في `v2.12.0`
- **تشويش وتصغير الكود:** `--obfuscate` + `R8 / ProGuard` (`isMinifyEnabled = true`).
- **إغلاق وضع التجربة:** `--dart-define=ALLOW_DEMO=false` يخفي زر التجربة والحسابات التجريبية من شاشة الدخول.
- **مفتاح التطبيق (`X-Masar-App-Key`):** يرفض السيرفر أي طلب لا يحمل المفتاح الصحيح.
- **إيقاف فوري للحساب:** تغيير حالة أي موظف أو عميل إلى `inactive` يطرده فوراً حتى لو كان يملك جلسة نشطة.
- **الموافقة المسبقة:** لا يدخل أي موظف أو عميل جديد إلا بعد موافقة مدير النظام.

---

## 3. تنبيه أمني مهم
- **لا ترسل ملف الـ `ZIP` الخاص بالكود المصدري أو مفتاح التوقيع (`*.jks`, `key.properties`) لأي شخص.**
- للمستخدمين والعملاء أرسل **ملف الـ `APK` الموقّع والمشوّش فقط**.
