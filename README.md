# مجموعة تعليمات و سكربتات النسخ الاحتياطي لِـ Docker

> هذا الكِت يحتوي على سكربتات وتعليمات **جاهزة** لتصدير جميع الحاويات والصور من Docker إلى ملفات أرشيف،
> مع خيارات الضغط والتشفير، ثم رفعها إلى GitHub عبر **Git + LFS** أو **GitHub Releases**.

## المحتويات
- `scripts/docker-export-all.sh` — سكربت لتصدير **كل الحاويات** و**كل الصور** وترتيبها ضمن مجلد مؤرَّخ (+ خيار الضغط).
- `scripts/push-docker-backups.sh` — سكربت لرفع النسخ إلى GitHub **إما** عبر Git + LFS **أو** عبر GitHub Releases.
- `extras/ENCRYPTION.md` — توضيح مبسّط لخيارات التشفير (GPG/zip) وكيفية الاستعادة.
- `extras/.gitattributes` — تتبّع تلقائي لامتدادات الملفات الكبيرة بواسطة Git LFS.
- `extras/.gitignore` — تجاهُل ملفات مؤقّتة/أرشيفات شائعة.
- `LICENSE` — رخصة MIT لاستخدام السكربتات بحرّية.

---

## المتطلبات
- **Docker** مثبت ويعمل: `docker info`
- **Git** مثبت: `git --version`
- (موصى به) **Git LFS** للملفات الكبيرة: `git lfs install`
- (اختياري) **gh CLI**: لتسهيل إنشاء/رفع الإصدارات: https://cli.github.com

> **نصيحة أمان:** إذا كانت النسخ تتضمن أسرارًا/مفاتيحًا، استعمل التشفير في قسم **التشفير** قبل الرفع للسحابة.

---

## 1) تصدير جميع الحاويات والصور
1. امنح السكربت صلاحية التنفيذ:
   ```bash
   chmod +x scripts/docker-export-all.sh
   ```
2. شغّل السكربت (بدون ضغط):
   ```bash
   ./scripts/docker-export-all.sh
   ```
   أو مع الضغط gzip:
   ```bash
   ./scripts/docker-export-all.sh -z
   ```
3. ستجد النتائج داخل مجلد باسم مثل: `backup_docker_YYYYmmdd_HHMMSS/` ويحتوي:
   - `containers/` — ملفات `.tar` (أو `.tar.gz`) لكل **Container**.
   - `images/` — ملفات `.tar` (أو `.tar.gz`) لكل **Image**.
   - `meta/` — معلومات تعريفية (قوائم، نسخة Docker…).

> **ملاحظة:** `docker export` ينتج نظام الملفات للحاوية فقط، بينما `docker save` يحفظ طبقات الصورة (layers) والـmanifest لإعادة التحميل كما هي.

---

## 2) (اختياري) التشفير قبل الرفع
انظر ملف `extras/ENCRYPTION.md` لخيارات:
- **GPG (AES256)** — أقوى، مناسب للأرشفة والنقل.
- **zip بكلمة مرور** — أبسط ولكن أقل صلابة.

> لا تفقد كلمة المرور/المفتاح! احتفظ بها في مدير كلمات المرور.

---

## 3) الرفع إلى GitHub

### الخيار A — Git + LFS (موصى به)
1. أنشئ مستودع **خاص** على GitHub (يدويًا أو عبر gh):
   ```bash
   gh repo create docker-backups --private -y
   ```
2. استنسخ المستودع وأضف تتبّع LFS:
   ```bash
   git clone https://github.com/<YOUR-USER>/docker-backups.git
   cd docker-backups

   git lfs install
   # يمكن أيضًا استعمال الملف الجاهز داخل extras/.gitattributes
   cp ../extras/.gitattributes .
   git add .gitattributes
   git commit -m "Configure Git LFS"
   git push origin main || git push -u origin main
   ```
3. انسخ مجلد النسخ الناتج وأضفه:
   ```bash
   rsync -av /path/to/backup_docker_YYYYmmdd_HHMMSS/ ./
   git add .
   git commit -m "Add Docker backups - YYYY-mm-dd"
   git push origin main
   ```

> إن واجهت رفض ملفات أكبر من 100MB، فتأكّد أن الامتدادات مُدارة بواسطة LFS **قبل** `git add`.

### الخيار B — GitHub Releases (ملفات كبيرة/إصدارات دورية)
1. جهّز أرشيفًا واحدًا للنسخة:
   ```bash
   tar -czf backup_YYYY-mm-dd.tgz -C /path/to backup_docker_YYYYmmdd_HHMMSS
   # أو لو مشفّر:
   # gpg -c --cipher-algo AES256 backup_YYYY-mm-dd.tgz
   ```
2. أنشئ إصدارًا وارفع الأصل (asset) عبر gh:
   ```bash
   gh release create vYYYY.MM.DD ./backup_YYYY-mm-dd.tgz      --title "Backup YYYY-mm-dd" --notes "Docker containers & images backup"
   ```

---

## 4) استعادة النسخ
- **تحميل صورة Docker**:
  ```bash
  docker load -i images/your_image.tar   # أو .tar.gz
  ```
- **استيراد نظام ملفات حاوية كصورة جديدة**:
  ```bash
  docker import containers/your_container.tar new_image_name:tag
  ```
- **فكّ التشفير (GPG)**:
  ```bash
  gpg -d file.tar.gpg > file.tar
  ```

---

## 5) السكربت المساعد للرفع
لدينا سكربت `scripts/push-docker-backups.sh` لتسهيل الرفع إمّا عبر LFS أو Releases:
```bash
chmod +x scripts/push-docker-backups.sh

# رفع مجلد النسخ عبر LFS:
./scripts/push-docker-backups.sh -r https://github.com/<USER>/docker-backups.git -s /path/to/backup_docker_YYYYmmdd_HHMMSS

# إنشاء Release ورفع أرشيف واحد:
./scripts/push-docker-backups.sh -r <USER>/docker-backups -s ./backup_YYYY-mm-dd.tgz --release --tag vYYYY.MM.DD --title "Backup YYYY-mm-dd"
```

---

## مشاكل شائعة
- **لا يمكن الوصول إلى Docker daemon**: شغّل Docker أو استخدم `sudo`.  
- **حجم ملف يتجاوز 100MB** مع Git: فعّل **Git LFS** وتتبّع الامتدادات قبل الإضافة.  
- **عطل في gh CLI**: تأكد من `gh auth login` وربط الحساب.  
- **تم نسيان كلمة مرور التشفير**: لا يمكن الاستعادة دونها.

> بالتوفيق! يمكنك تعديل السكربتات لتناسب بيئتك (مجلدات، استثناءات، تشفير تلقائي…).
