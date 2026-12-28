# Ace Combat (Godot)

نسخه‌ی ویندوز و اندروید بازی، با Godot 4.8. نسخه‌ی وب در شاخه‌ی `ace-combat` است.

- **اجرا:** پوشه را در Godot 4.8 باز کن و F5 بزن.
- **خروجی:** `godot --headless --export-release Windows` و `godot --headless --export-release Android`. فایل‌ها در `build/` ساخته می‌شوند.
- **مدل‌ها:** راهنما در `models/README.md` است.
- **تست:** `godot --headless --fixed-fps 60 -s tests/bot.gd -- 3 1 f22 0` سه نبرد را با خلبان خودکار بازی می‌کند.
