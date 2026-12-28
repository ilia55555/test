class_name Data
## Numbers shared by the whole game. They match the web version, so both fly the same.

const LEVELS := [ # dmg: harm to the player, sk: added enemy skill, gap: time between missiles, turn: enemy missile agility, cm: extra decoy effect
	{t = "آسان", dmg = .45, sk = -.3, gap = 1.7, turn = .8, cm = .4}, {t = "معمولی", dmg = .75, sk = -.1, gap = 1.2, turn = .92, cm = .25},
	{t = "سخت", dmg = 1.05, sk = .05, gap = .95, turn = 1.0, cm = .1}, {t = "آس", dmg = 1.4, sk = .2, gap = .7, turn = 1.1, cm = 0.0}]

# turn: best turn rate (rad/s), lag: autopilot delay, fov: seeker gimbal limit, cone: launch cone, cm: chance that one decoy release works
const WEAPONS := {
	aim9x = {n = "AIM-9X", ir = true, sarh = false, range = 3000.0, cone = .55, lock = .7, turn = 1.5, lag = .22, fov = 1.35, vmax = 800.0, burn = 1.8, life = 6.0, dmg = 80.0, cm = .3, kg = 85.0, gap = .8, fox = "FOX 2"},
	aim120 = {n = "AIM-120", ir = false, sarh = false, range = 6800.0, cone = .5, lock = 1.5, turn = 1.0, lag = .35, fov = 1.0, vmax = 950.0, burn = 3.4, life = 11.0, dmg = 100.0, cm = 0.0, kg = 160.0, gap = 1.0, fox = "FOX 3"},
	r73 = {n = "R-73", ir = true, sarh = false, range = 2700.0, cone = .75, lock = .7, turn = 1.2, lag = .3, fov = 1.05, vmax = 760.0, burn = 1.8, life = 6.0, dmg = 80.0, cm = .45, kg = 105.0, gap = .8, fox = "FOX 2"},
	r27 = {n = "R-27R", ir = false, sarh = true, range = 5400.0, cone = .45, lock = 1.6, turn = .8, lag = .4, fov = .9, vmax = 880.0, burn = 3.0, life = 9.0, dmg = 100.0, cm = 0.0, kg = 255.0, gap = 1.5, fox = "FOX 1"},
}

# model: replace the file to use a better mesh. length: real length in metres, the mesh is scaled to it. turn: degrees to rotate a mesh whose nose is not toward -Z
# loads: [weapon, count, carried outside]
const JETS := {
	f22 = {t = "F-22 Raptor", model = "res://models/f22.glb", length = 19.45, mid = .025, turn = 0.0, gun = 480, cm = 14, nozzles = [Vector3(.8, 0, 8.8), Vector3(-.8, 0, 8.8)], flat = true, tips = [Vector3(6.7, .12, 4.6), Vector3(-6.7, .12, 4.6)], pylons = [3.4, 4.6], pylon_y = -.55, eye = Vector3(0, 1.05, -5.2),
		d = "پنهان‌کار با رانش برداری. در سرعت کم هم خوب می‌پیچد و انرژی را نگه می‌دارد. سلاح‌ها داخل بدنه‌اند.",
		loads = [{t = "برتری هوایی", s = [["aim120", 6, false], ["aim9x", 2, false]]}, {t = "بار بیرونی", s = [["aim120", 6, false], ["aim120", 4, true], ["aim9x", 2, false]]}]},
	mig = {t = "MiG-29", model = "res://models/mig29.glb", length = 18.05, mid = -.275, turn = 0.0, gun = 150, cm = 12, nozzles = [Vector3(1.16, -.2, 8.5), Vector3(-1.16, -.2, 8.5)], flat = false, tips = [Vector3(5.7, .1, 3.8), Vector3(-5.7, .1, 3.8)], pylons = [2.15, 3.2, 4.7], pylon_y = -.42, eye = Vector3(0, 1.15, -4.9),
		d = "چابک با نشانه‌روی کلاه خلبان، ولی در پیچ زود سرعت از دست می‌دهد. موشک‌های زیر بال آن را سنگین و آشکار می‌کند.",
		loads = [{t = "رهگیری", s = [["r27", 2, true], ["r73", 4, true]]}, {t = "نبرد نزدیک", s = [["r73", 6, true]]}]},
}

# g: structural limit, corner: speed of the best turn, tvc: extra pitch from thrust vectoring, bleed: speed lost in turns, sig: radar signature
const PERF := {
	f22 = {roll = 3.1, yaw = .42, v_min = 120.0, v_max = 340.0, v_ab = 460.0, g = 9.0, g_fast = 9.0, corner = 205.0, tvc = .4, bleed = .75, acc = .3, acc_ab = .52, stall = 98.0, sig = .6},
	mig = {roll = 2.5, yaw = .3, v_min = 130.0, v_max = 320.0, v_ab = 410.0, g = 9.0, g_fast = 7.5, corner = 238.0, tvc = 0.0, bleed = 1.2, acc = .27, acc_ab = .46, stall = 114.0, sig = 1.1},
}

# tol: load the pilot can hold, loc: seconds unconscious, hand: control response, aim: gun, lock: seeker work, cm: decoy timing
const PILOTS := [
	{t = "سپهر", c = "ORBIT", d = "متعادل و قابل اعتماد. نقطه‌ی ضعف مشخصی ندارد.", tol = 7.4, loc = 3.4, hand = 1.0, aim = 1.0, lock = 1.0, cm = 0.0},
	{t = "آرش", c = "TALON", d = "بهترین در نبرد نزدیک: دست سریع و تیربار دقیق. ولی زیر فشار زود بیهوش می‌شود و دیر به هوش می‌آید.", tol = 6.6, loc = 4.6, hand = 1.22, aim = 1.5, lock = 1.0, cm = 0.0},
	{t = "کاوه", c = "ANVIL", d = "فشار بالا را بیشتر از همه تحمل می‌کند و زود به هوش می‌آید. دستش روی فرمان کندتر است.", tol = 8.1, loc = 2.4, hand = .86, aim = .9, lock = .95, cm = 0.0},
	{t = "نیلوفر", c = "LYNX", d = "استاد رادار و موشک: خیلی سریع قفل می‌کند. در نبرد نزدیک معمولی است.", tol = 7.1, loc = 3.6, hand = .94, aim = .85, lock = 1.6, cm = .04},
	{t = "سیمرغ", c = "GHOST", d = "متخصص فرار: فلر و چف را درست سر وقت رها می‌کند. در حمله کندتر است.", tol = 7.6, loc = 3.2, hand = 1.06, aim = .8, lock = .8, cm = .22},
]

const GK := 9.81 / .3 ## the world is compressed, so one displayed g stands for more turn than in reality

static func damp(k: float, dt: float) -> float: return 1.0 - exp(-k * dt)
static func enduro(p: Dictionary) -> float: return 1.0 / ((9.0 - p.tol + .8) * .11) ## seconds at 9 g before blacking out

# ---- saved choices ----
static var level := 1
static var sens := 1.0
static var vol := 1.0
static var gfx := 2 ## 0 low, 1 medium, 2 high
static var invert := false
static var jet := "f22"
static var pilot := 0
static var load_of := {f22 = 0, mig = 0}
static var best := 0

static func restore() -> void:
	gfx = 0 if OS.has_feature("mobile") else 2
	var c := ConfigFile.new()
	if c.load("user://ace.cfg") != OK: return
	level = clampi(int(c.get_value("o", "level", 1)), 0, 3); sens = clampf(float(c.get_value("o", "sens", 1.0)), .5, 1.6); vol = clampf(float(c.get_value("o", "vol", 1.0)), 0, 1)
	gfx = clampi(int(c.get_value("o", "gfx", gfx)), 0, 2); invert = bool(c.get_value("o", "invert", false)); pilot = clampi(int(c.get_value("o", "pilot", 0)), 0, PILOTS.size() - 1); best = int(c.get_value("o", "best", 0))
	var j := str(c.get_value("o", "jet", "f22")); if JETS.has(j): jet = j
	for k in load_of: load_of[k] = clampi(int(c.get_value("o", "load_" + k, 0)), 0, JETS[k].loads.size() - 1)

static func save() -> void:
	var c := ConfigFile.new()
	for k in [["level", level], ["sens", sens], ["vol", vol], ["gfx", gfx], ["invert", invert], ["jet", jet], ["pilot", pilot], ["best", best], ["load_f22", load_of.f22], ["load_mig", load_of.mig]]: c.set_value("o", k[0], k[1])
	c.save("user://ace.cfg")
