# FPS Hands (Godot 4.6)

دست‌های اول‌شخص واقع‌گرایانه با لباس و دستکش سیاه. پروژه را با Godot 4.6 باز کنید و F5 بزنید.

| کلید | کار |
|---|---|
| `1` تا `9` | گرفتن کلت، M4، چراغ‌قوه، توپ، قوطی، چوب، جعبه، کارت، خودکار |
| `0` / `F` | دست خالی / چرخاندن دست خالی |
| `T` | بستن / بازکردن صداخفه‌کن M4 (بار اول خودکار بسته می‌شود) |
| کلیک چپ | ماشه و لگد / مشت کردن |
| کلیک راست + ماوس | نگاه کردن |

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

مدل M4 از فایل کیت با `python tools/build_m4.py kit.glb` ساخته می‌شود.

## لایسنس
مدل M4: «Free - M4 Modular Kit Gun» اثر [Karnaval](https://sketchfab.com/amadions)، لایسنس CC-BY-4.0. **نام سازنده باید در بازی بیاید** (`assets/m4/LICENSE.md`).

مش پایهٔ دست از `@webxr-input-profiles/assets` با لایسنس MIT است (`tools/source/`). دستکش، آستین، تکسچرها و ریگ در همین مخزن ساخته شده‌اند.
