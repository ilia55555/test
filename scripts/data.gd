class_name Data
## Stages, difficulty, settings and progress. Everything is kept in user://game.cfg.

const FILE := "user://game.cfg"
const LEVELS := [{t = "آسان", hurt = 0.55, miss = 1.7, react = 1.6}, {t = "معمولی", hurt = 1.0, miss = 1.0, react = 1.0}, {t = "سخت", hurt = 1.6, miss = 0.65, react = 0.6}]
const STAGES := [
	{t = "میدان تیر", d = "آموزش: شلیک، هدف‌گیری، تعویض خشاب و صداخفه‌کن. در پایان پنج هدف ناگهانی بالا می‌آید.", map = "res://scripts/stage_range.gd", par = 90},
	{t = "خانهٔ تمرین", d = "اتاق به اتاق پیش بروید و هدف‌های مسلح را بزنید. به غیرنظامی‌ها شلیک نکنید. زمان گرفته می‌شود.", map = "res://scripts/stage_house.gd", par = 75},
	{t = "محوطه", d = "پایگاه دشمن را پاک کنید، مدارک را از ساختمان اصلی بردارید و به دروازه برگردید.", map = "res://scripts/stage_yard.gd", par = 300},
	{t = "دفاع از پاسگاه", d = "دشمن از سه طرف در چهار موج حمله می‌کند. پاسگاه را نگه دارید و بین موج‌ها مهمات بردارید.", map = "res://scripts/stage_hold.gd", par = 420},
	{t = "شب بی‌صدا", d = "شبانه وارد انبار شوید، اطلاعات سرور را بردارید و خارج شوید. صداخفه‌کن را ببندید؛ اگر آژیر روشن شود نیروی کمکی می‌آید.", map = "res://scripts/stage_night.gd", par = 360},
]
const DEFAULTS := {"fullscreen": true, "vsync": true, "fps": 0, "scale": 1.0, "msaa": 2, "shadows": 2, "ssao": true, "fov": 60.0,
	"sens": 1.0, "pad_sens": 1.0, "invert": false, "aim_toggle": false, "crouch_toggle": false, "cross": true, "hints": true, "subs": true, "blood": true, "vibe": true, "pad_style": 0,
	"volume": 0.8, "Effects": 1.0, "Voice": 1.0, "Music": 0.6, "Interface": 0.8}

static var values := DEFAULTS.duplicate()
static var level := 1
static var stage := 0                            ## chosen stage, -1 = free range
static var done := 0                             ## stages finished in a row
static var best := {}                            ## stage -> score
static var primary := "m4"
static var secondary := "glock"
static var quiet := false                        ## start with the suppressor on

static func restore() -> void:
	var f := ConfigFile.new(); f.load(FILE); Keys.restore(f)
	for k: String in DEFAULTS:
		var v: Variant = f.get_value("settings", k, DEFAULTS[k])
		if typeof(v) == typeof(DEFAULTS[k]): values[k] = v
	level = clampi(int(f.get_value("game", "level", 1)), 0, 2); done = clampi(int(f.get_value("game", "done", 0)), 0, STAGES.size())
	primary = str(f.get_value("game", "primary", "m4")); secondary = str(f.get_value("game", "secondary", "glock")); quiet = f.get_value("game", "quiet", false) == true
	var b: Variant = f.get_value("game", "best", {}); best = b if b is Dictionary else {}
	stage = clampi(done, 0, STAGES.size() - 1)

static func save() -> void:
	var f := ConfigFile.new()
	for k: String in values: f.set_value("settings", k, values[k])
	for a: Array in Keys.LIST: f.set_value("keys", a[0], Keys.map[a[0]])
	for q: Array in [["level", level], ["done", done], ["best", best], ["primary", primary], ["secondary", secondary], ["quiet", quiet]]: f.set_value("game", q[0], q[1])
	f.save(FILE)

## Finished stage with this score; true for a new record.
static func finished(i: int, score: int) -> bool:
	done = maxi(done, i + 1); var record: bool = score > int(best.get(i, 0))
	if record: best[i] = score
	save(); return record

static func rules() -> Dictionary: return LEVELS[level]

## Guns whose model is in assets; the plain pistol always works.
static func guns(first: bool) -> Array:
	return ["m4"] if first and Models.has("m4") else ([] if first else ["glock", "pistol"].filter(func(k: String) -> bool: return k == "pistol" or Models.has(k)))

static func gun_name(k: String) -> String: return {"m4": "M4", "glock": "Pistol 43", "pistol": "Pistol 9mm"}.get(k, "ندارد")
