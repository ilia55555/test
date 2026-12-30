class_name Snd
extends Node
## Sound groups with their own volume, interface sounds, menu music and looped noises.

const GROUPS := {"Effects": "سلاح و محیط", "Voice": "بی‌سیم", "Music": "موزیک منو", "Interface": "منو"}
static var _me: Snd
var _music := AudioStreamPlayer.new()
var _loops := {}
var _once := {}

func _ready() -> void:
	_me = self; process_mode = Node.PROCESS_MODE_ALWAYS
	for g: String in GROUPS:
		if AudioServer.get_bus_index(g) < 0: AudioServer.add_bus(); AudioServer.set_bus_name(AudioServer.bus_count - 1, g)
	var m: AudioStreamOggVorbis = load("res://assets/audio/menu.ogg"); m.loop = true
	_music.stream = m; _music.bus = "Music"; _music.volume_db = -60.0; add_child(_music)

static func levels() -> void:
	var v := Data.values
	AudioServer.set_bus_volume_db(0, linear_to_db(clampf(v.volume, 0.0001, 1.0))); AudioServer.set_bus_mute(0, v.volume <= 0.001)
	for g: String in GROUPS: var i := AudioServer.get_bus_index(g); AudioServer.set_bus_volume_db(i, linear_to_db(clampf(v[g], 0.0001, 1.0))); AudioServer.set_bus_mute(i, v[g] <= 0.001)

static func music(on: bool) -> void:
	if _me == null: return
	if on and not _me._music.playing: _me._music.play()
	var t := _me.create_tween(); t.tween_property(_me._music, "volume_db", -6.0 if on else -60.0, 1.2)
	if not on: t.tween_callback(_me._music.stop)

static func once(n: String, bus := "Interface", db := 0.0) -> void:
	if _me == null: return
	if not _me._once.has(n): var p := AudioStreamPlayer.new(); p.stream = load("res://assets/audio/%s.wav" % n); _me.add_child(p); _me._once[n] = p
	var q: AudioStreamPlayer = _me._once[n]; q.bus = bus; q.volume_db = db; q.play()

## A looped noise at the given loudness 0..1; 0 stops it.
static func loop(n: String, loud: float, bus := "Effects") -> void:
	if _me == null: return
	if not _me._loops.has(n):
		if loud <= 0.0: return
		var s: AudioStreamWAV = load("res://assets/audio/%s.wav" % n).duplicate(); s.loop_mode = AudioStreamWAV.LOOP_FORWARD; s.loop_end = int(s.get_length() * s.mix_rate)
		var p := AudioStreamPlayer.new(); p.stream = s; p.bus = bus; _me.add_child(p); _me._loops[n] = p
	var q: AudioStreamPlayer = _me._loops[n]
	if loud <= 0.01: q.stop()
	else:
		q.volume_db = linear_to_db(loud)
		if not q.playing: q.play()

static func hush() -> void:
	if _me: for n: String in _me._loops: (_me._loops[n] as AudioStreamPlayer).stop()
