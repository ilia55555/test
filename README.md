# Black Glove (Godot 4.6)

بازی اول‌شخص با منو، چند مرحله و میدان آزاد. پروژه را با Godot 4.6 باز کنید و F5 بزنید.

## فایل‌هایی که خودتان باید بگذارید
این مدل‌ها داخل مخزن نیستند. آن‌ها را با همین نام در پوشهٔ `assets` بگذارید و یک بار پروژه را در ادیتور باز کنید تا وارد شوند:

| فایل | کاربرد |
|---|---|
| `hero.glb` | شخصیت بازیکن: دست‌ها، بدن، سایه و آدم منو |
| `pistol_43_tactical__fps_animations.glb` | کلید `1`: کلت با دست و انیمیشن‌های خودش |
| `free_-_m4_modular_kit_gun.glb` | کلید `2`: M4 |
| `sig_sauer_romeo7_red_dot_11_parts__4k_texture.glb` | رِد دات روی M4 |
| `pistol_9mm.glb` | کلید `3`: کلت ۹ میلی‌متری |
| `silencecrs_and_muzzle_accessories_and_more_v2.0.glb` | صداخفه‌کن هر سه سلاح |

بافت‌های Poly Haven در پوشهٔ `assets/textures` قرار می‌گیرند.

اگر فایلی نباشد، بازی اجرا می‌شود و نامش را گوشهٔ صفحه می‌نویسد.

## کلیدها
| کلید | کار |
|---|---|
| `W A S D` | حرکت |
| `Shift` / `Space` / `C` | دویدن / پرش / نشستن |
| کلیک چپ / راست | شلیک / هدف‌گیری |
| `R` | تعویض خشاب |
| `T` | بستن و باز کردن صداخفه‌کن |
| `V` | وارسی سلاح |
| `1` تا `9` یا چرخ ماوس | کلت، M4، کلت ۹ میلی‌متری، چراغ‌قوه، توپ، قوطی، چوب، جعبه، کارت (خودکار فقط با چرخ) |
| `0` / `F` | دست خالی / چرخاندن دست خالی |
| `N` | صفر کردن امتیاز و پاک کردن جای گلوله‌ها |
| `F11` / `Esc` | تمام‌صفحه / منو و تنظیمات |

سیبل ۱۲ متر جلوتر است: مرکز ۱۰ امتیاز، هر حلقه یک امتیاز کمتر. بافت سیبل و صداها با `python tools/build_range.py` ساخته می‌شوند.

برای سلاح جدید در `Grippable` بخش Shooting را پر کنید: `shoots`، `rpm`، `muzzle`، `ejection` و `sight` (جای روزنهٔ عقب).

حرکت دست (تعویض خشاب، راه رفتن، دویدن، لگد کلت و وارسی) موقع اجرا از انیمیشن «Pistol 43» خوانده و روی دست‌های سیاه پیاده می‌شود (`scripts/hand_moves.gd`). بدون آن فایل، حرکت‌های ساده‌تر قبلی اجرا می‌شوند.

## گرفتن شیء جدید
1. یک `Node3D` با اسکریپت `grippable.gd` بسازید و مدل و `CollisionShape3D`هایش را زیرش بگذارید.
2. یک `Marker3D` روی محل کف دست بگذارید: `-Z` جهت انگشت‌ها و `+Y` سمت شست. آن را به `right_grip` یا `left_grip` بدهید.
3. `arms.hold(item)` را صدا بزنید. کف دست به سطح می‌چسبد و هر بند انگشت تا لحظهٔ تماس بسته می‌شود.

برای شکل برخورد از Box، Sphere، Capsule و Cylinder استفاده کنید؛ Trimesh و Convex هم کار می‌کنند ولی محاسبه‌شان کندتر است.

## ساخت دوبارهٔ مدل (اختیاری)
در محیط پایتون با `pip install bpy scikit-image scipy pillow`:

```bash
mkdir -p /tmp/hands && python tools/build_glove.py /tmp/hands && python tools/build_sleeve.py /tmp/hands && python tools/build_rig.py /tmp/hands
```

سایهٔ بدن کامل با `python tools/build_body.py` ساخته می‌شود. وقتی `hero.glb` هست، خود شخصیت جای آن را می‌گیرد.

`hero.glb` با `python tools/build_hero.py model.glb assets/pistol_43_tactical__fps_animations.glb` از مدل ریگ‌شده ساخته می‌شود. Godot فشرده‌سازی meshopt را نمی‌خواند؛ اول مدل را باز کنید.

## لایسنس
مدل‌هایی که خودتان می‌گذارید (نام سازنده باید در بازی منتشرشده بیاید):
- «Free - M4 Modular Kit Gun» اثر [Karnaval](https://sketchfab.com/amadions)، CC-BY-4.0
- «Pistol 43 Tactical + FPS Animations» اثر Vlasov Daniil، CC-BY-4.0
- «Pistol 9mm» اثر DJMaesen، CC-BY-4.0
- «Silencers and Muzzle Accessories and More V2.0» اثر LQC، CC-BY-4.0
- «Sig Sauer Romeo7 Red Dot» اثر xylvnking، لایسنس استاندارد Sketchfab: خود فایل را در مخزن عمومی نگذارید.

فونت Vazirmatn با لایسنس OFL است (`assets/fonts/OFL.txt`).

مش پایهٔ دست از `@webxr-input-profiles/assets` با لایسنس MIT است (`tools/source/`). دستکش، آستین، تکسچرها و ریگ در همین مخزن ساخته شده‌اند.
