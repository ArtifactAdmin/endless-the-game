extends Node
## Autoload "Sfx": every sound in the game is synthesised here at startup
## (no audio files), and routed through a cavernous reverb bus.

const RATE := 22050

var streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 7
	var _t0 := Time.get_ticks_msec()
	_setup_buses()
	streams.drone = _drone()
	streams.wind = _wind()
	streams.crackle = _crackle()
	streams.shade_hum = _shade_hum()
	for k in 4:
		streams["step%d" % k] = _step()
	for k in 3:
		streams["drip%d" % k] = _drip()
	for k in 3:
		streams["whisper%d" % k] = _whisper()
	streams.heartbeat = _heartbeat()
	streams.stinger = _stinger()
	streams.rumble = _rumble()
	streams.ignite = _ignite()
	streams.douse = _douse()
	streams.pickup = _pickup()
	streams.chain = _chain()
	streams.breath = _breath()
	streams.swing = _swing()
	streams.hit = _hit()
	streams.goblin_chatter = _goblin_voice(1.1, 9.0, 0.5)
	streams.goblin_screech = _goblin_voice(0.9, 4.0, 1.0)
	streams.goblin_hurt = _goblin_voice(0.35, 3.0, 0.9)
	streams.goblin_death = _goblin_voice(1.3, 2.0, 1.0, true)
	# the Hollow King
	streams.lich_laugh = _goblin_voice(2.4, 3.2, 0.45, false, 62.0, 95.0, 350.0, 850.0)
	streams.lich_hurt = _goblin_voice(0.6, 3.0, 0.9, false, 80.0, 140.0, 450.0, 1000.0)
	streams.lich_death = _goblin_voice(3.4, 0.8, 0.7, true, 70.0, 240.0, 300.0, 1300.0)
	streams.lich_cast = _sweep(0.8, 200.0, 1400.0, 0.6)
	streams.lich_chatter = _goblin_voice(1.5, 2.0, 0.3, false, 60.0, 90.0, 300.0, 600.0)
	streams.lich_screech = streams.lich_laugh
	streams.nova_charge = _sweep(1.0, 60.0, 900.0, 0.9)
	streams.nova_blast = _boom(1.6)
	streams.blink = _sweep(0.45, 1600.0, 150.0, 0.5)
	streams.bolt_hit = _boom(0.5)
	streams.spell_cast = _sweep(0.6, 400.0, 2600.0, 0.4)
	streams.grimoire = _chord(3.5)
	streams.boss_drone = _boss_drone()
	# mushrooms: small, breathy squeaks and soft spore puffs
	streams.mushroom_chatter = _goblin_voice(0.7, 7.0, 0.2, false, 600.0, 900.0, 1400.0, 2600.0)
	streams.mushroom_screech = _goblin_voice(0.6, 3.0, 0.7, false, 700.0, 1100.0, 1800.0, 2800.0)
	streams.mushroom_hurt = _puff(0.5, 0.6)
	streams.mushroom_death = _puff(1.4, 1.0)
	# snails: wet squelches and a low gurgling moan
	streams.snail_chatter = _squelch(0.9, 3)
	streams.snail_screech = _goblin_voice(1.4, 2.5, 0.6, false, 70.0, 120.0, 300.0, 700.0)
	streams.snail_hurt = _squelch(0.5, 6)
	streams.snail_death = _goblin_voice(2.0, 1.5, 0.8, true, 60.0, 110.0, 250.0, 500.0)
	print("[sfx] synthesised in %d ms" % (Time.get_ticks_msec() - _t0))
	for k in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)


func _setup_buses() -> void:
	if AudioServer.get_bus_index("World") != -1:
		return
	AudioServer.add_bus(1)
	AudioServer.set_bus_name(1, "World")
	AudioServer.set_bus_send(1, "Master")
	var rev := AudioEffectReverb.new()
	rev.room_size = 0.85
	rev.damping = 0.45
	rev.spread = 0.8
	rev.hipass = 0.08
	rev.dry = 0.85
	rev.wet = 0.38
	rev.predelay_msec = 40.0
	AudioServer.add_bus_effect(1, rev)
	AudioServer.add_bus(2)
	AudioServer.set_bus_name(2, "Ambience")
	AudioServer.set_bus_send(2, "Master")
	var lim := AudioEffectLimiter.new()
	lim.ceiling_db = -0.5
	AudioServer.add_bus_effect(0, lim)


# ---------------------------------------------------------------- playback

func _resolve(name: String) -> AudioStream:
	if streams.has(name):
		return streams[name]
	var variants := []
	for k in 6:
		if streams.has("%s%d" % [name, k]):
			variants.append(streams["%s%d" % [name, k]])
	if variants.is_empty():
		return null
	return variants[randi() % variants.size()]


func play_2d(name: String, vol_db := 0.0, pitch := 1.0, bus := "World") -> void:
	var s := _resolve(name)
	if s == null:
		return
	for p in _pool:
		if not p.playing:
			p.stream = s
			p.volume_db = vol_db
			p.pitch_scale = pitch
			p.bus = bus
			p.play()
			return


func play_at(name: String, pos: Vector3, vol_db := 0.0, pitch := 1.0) -> void:
	var s := _resolve(name)
	if s == null:
		return
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.volume_db = vol_db
	p.pitch_scale = pitch
	p.bus = "World"
	p.unit_size = 3.0
	p.max_distance = 40.0
	p.attenuation_filter_cutoff_hz = 2500.0
	tree.current_scene.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()


func loop_player(name: String, vol_db: float, bus := "Ambience") -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = streams[name]
	p.volume_db = vol_db
	p.bus = bus
	add_child(p)
	p.play()
	return p


# ---------------------------------------------------------------- synthesis helpers

func _wav(data: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = data.size()
	return w


func _buf(seconds: float) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(int(seconds * RATE))
	return a


## Make a buffer loop seamlessly by crossfading its tail into its head.
func _seamless(a: PackedFloat32Array, fade_s: float) -> PackedFloat32Array:
	var f := int(fade_s * RATE)
	var n := a.size() - f
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = a[i]
	for i in f:
		var t := float(i) / f
		out[i] = a[i] * t + a[n + i] * (1.0 - t)
	return out


func _normalize(a: PackedFloat32Array, peak := 0.9) -> PackedFloat32Array:
	var m := 0.0001
	for v in a:
		m = maxf(m, absf(v))
	var k := peak / m
	for i in a.size():
		a[i] *= k
	return a


func _noise() -> float:
	return _rng.randf() * 2.0 - 1.0


# ---------------------------------------------------------------- sounds

func _drone() -> AudioStreamWAV:
	var a := _buf(14.0)
	var brown := 0.0
	var lp := 0.0
	for i in a.size():
		var t := float(i) / RATE
		var s := sin(TAU * 41.0 * t) * 0.5 + sin(TAU * 41.3 * t) * 0.4
		s += sin(TAU * 61.7 * t) * 0.22 * (0.6 + 0.4 * sin(TAU * t / 7.0))
		s += sin(TAU * 82.2 * t + sin(TAU * 0.11 * t) * 2.0) * 0.12
		s += sin(TAU * 123.0 * t) * 0.05 * (0.5 + 0.5 * sin(TAU * t / 3.5))
		brown = clampf(brown + _noise() * 0.02, -1.0, 1.0) * 0.998
		lp += (brown - lp) * 0.05
		a[i] = s * 0.5 + lp * 1.4
	return _wav(_normalize(_seamless(a, 2.0), 0.7), true)


func _svf_band(x: float, state: Array, fc: float, q: float) -> float:
	var f := 2.0 * sin(PI * fc / RATE)
	state[0] += f * state[1]
	var high: float = x - state[0] - q * state[1]
	state[1] += f * high
	return state[1]


func _wind() -> AudioStreamWAV:
	var a := _buf(18.0)
	var st := [0.0, 0.0]
	var st2 := [0.0, 0.0]
	for i in a.size():
		var t := float(i) / RATE
		var fc := 260.0 + 160.0 * sin(TAU * t / 9.0) + 90.0 * sin(TAU * t / 4.0 + 1.0)
		var x := _noise()
		var b := _svf_band(x, st, fc, 0.08)
		var b2 := _svf_band(x, st2, fc * 2.7, 0.15)
		var amp := 0.55 + 0.45 * sin(TAU * t / 6.0 + 0.3)
		a[i] = (b * 0.8 + b2 * 0.25) * amp
	return _wav(_normalize(_seamless(a, 3.0), 0.6), true)


func _crackle() -> AudioStreamWAV:
	var a := _buf(5.0)
	var lp := 0.0
	var pop := 0.0
	var pop_lp := 0.0
	for i in a.size():
		lp += (_noise() - lp) * 0.15
		if _rng.randf() < 0.0012:
			pop = _rng.randf_range(0.4, 1.0)
		pop *= 0.985
		var p := _noise() * pop
		pop_lp += (p - pop_lp) * 0.5
		a[i] = lp * 0.12 + (p - pop_lp) * 0.9
	return _wav(_normalize(_seamless(a, 0.3), 0.8), true)


func _shade_hum() -> AudioStreamWAV:
	var a := _buf(8.0)
	var st := [0.0, 0.0]
	for i in a.size():
		var t := float(i) / RATE
		var s := sin(TAU * 55.0 * t) * 0.4 + sin(TAU * 58.25 * t) * 0.35 + sin(TAU * 110.5 * t) * 0.12
		var breath := _svf_band(_noise(), st, 700.0 + 300.0 * sin(TAU * t / 2.0), 0.3)
		var env := 0.5 + 0.5 * sin(TAU * t / 4.0)
		a[i] = s * 0.6 + breath * env * 0.5
	return _wav(_normalize(_seamless(a, 1.0), 0.8), true)


func _step() -> AudioStreamWAV:
	var a := _buf(0.32)
	var lp := 0.0
	var lp2 := 0.0
	var cut := _rng.randf_range(0.12, 0.22)
	for i in a.size():
		var t := float(i) / RATE
		var thud := sin(TAU * (75.0 - t * 90.0) * t) * exp(-t * 38.0)
		lp += (_noise() - lp) * cut
		lp2 += (lp - lp2) * 0.5
		var grit := lp2 * exp(-t * 22.0) * 0.9
		var scrape := _noise() * exp(-maxf(t - 0.05, 0.0) * 40.0) * 0.08 * float(t > 0.04)
		a[i] = thud * 0.9 + grit + scrape
	return _wav(_normalize(a, 0.85))


func _drip() -> AudioStreamWAV:
	var a := _buf(0.5)
	var f0 := _rng.randf_range(700.0, 1100.0)
	var ph := 0.0
	for i in a.size():
		var t := float(i) / RATE
		var f := f0 + 2200.0 * (1.0 - exp(-t * 60.0))
		ph += TAU * f / RATE
		a[i] = sin(ph) * exp(-t * 28.0) * 0.8 + sin(ph * 0.5) * exp(-t * 60.0) * 0.2
	return _wav(_normalize(a, 0.8))


func _whisper() -> AudioStreamWAV:
	var a := _buf(2.6)
	var s1 := [0.0, 0.0]
	var s2 := [0.0, 0.0]
	var s3 := [0.0, 0.0]
	var f1 := 700.0
	var f2 := 1700.0
	var tf1 := 700.0
	var tf2 := 1700.0
	var syl_rate := _rng.randf_range(4.0, 6.5)
	var hp := 0.0
	for i in a.size():
		var t := float(i) / RATE
		if i % 1500 == 0:
			tf1 = _rng.randf_range(350.0, 900.0)
			tf2 = _rng.randf_range(1100.0, 2600.0)
		f1 += (tf1 - f1) * 0.002
		f2 += (tf2 - f2) * 0.002
		var x := _noise()
		hp = x - hp * 0.2
		var v := _svf_band(x, s1, f1, 0.12) * 0.8 + _svf_band(x, s2, f2, 0.1) * 0.6 + _svf_band(hp, s3, 3200.0, 0.4) * 0.25
		var syl := pow(absf(sin(PI * syl_rate * t + sin(t * 3.0))), 1.6)
		var env := sin(PI * t / 2.6)
		a[i] = v * syl * env
	return _wav(_normalize(a, 0.7))


func _heartbeat() -> AudioStreamWAV:
	var a := _buf(0.7)
	for i in a.size():
		var t := float(i) / RATE
		var lub := sin(TAU * 52.0 * t) * exp(-t * 18.0) * float(t < 0.25)
		var t2 := t - 0.24
		var dub := 0.0
		if t2 > 0.0:
			dub = sin(TAU * 46.0 * t2) * exp(-t2 * 22.0) * 0.7
		a[i] = lub + dub
	return _wav(_normalize(a, 0.95))


func _stinger() -> AudioStreamWAV:
	var a := _buf(3.6)
	var st := [0.0, 0.0]
	for i in a.size():
		var t := float(i) / RATE
		var env := pow(minf(t / 0.4, 1.0), 2.0) * exp(-maxf(t - 0.4, 0.0) * 1.1)
		var s := sin(TAU * 49.0 * t) + sin(TAU * 51.9 * t) * 0.8 + sin(TAU * 73.4 * t) * 0.6 + sin(TAU * 103.8 * t) * 0.35
		var scream := _svf_band(_noise(), st, 1800.0 - t * 300.0, 0.05) * 0.5
		a[i] = (s * 0.25 + scream) * env
	return _wav(_normalize(a, 0.9))


func _rumble() -> AudioStreamWAV:
	var a := _buf(5.0)
	var lp := 0.0
	var lp2 := 0.0
	for i in a.size():
		var t := float(i) / RATE
		lp += (_noise() - lp) * 0.02
		lp2 += (lp - lp2) * 0.03
		var env := sin(PI * t / 5.0) * (0.7 + 0.3 * sin(TAU * t * 1.3))
		var crumble := 0.0
		if _rng.randf() < 0.002 * env:
			crumble = _noise()
		a[i] = lp2 * env * 6.0 + crumble * 0.3
	return _wav(_normalize(a, 0.9))


func _ignite() -> AudioStreamWAV:
	var a := _buf(0.7)
	var lp := 0.0
	for i in a.size():
		var t := float(i) / RATE
		var cut := 0.02 + 0.3 * minf(t / 0.25, 1.0)
		lp += (_noise() - lp) * cut
		a[i] = lp * exp(-maxf(t - 0.2, 0.0) * 6.0) * minf(t / 0.05, 1.0)
	return _wav(_normalize(a, 0.6))


func _douse() -> AudioStreamWAV:
	var a := _buf(0.5)
	var lp := 0.0
	for i in a.size():
		var t := float(i) / RATE
		lp += (_noise() - lp) * (0.4 - t * 0.7)
		a[i] = lp * exp(-t * 9.0)
	return _wav(_normalize(a, 0.5))


func _pickup() -> AudioStreamWAV:
	var a := _buf(1.4)
	for i in a.size():
		var t := float(i) / RATE
		var s := sin(TAU * 660.0 * t) * exp(-t * 4.0) + sin(TAU * 990.0 * t) * exp(-t * 5.0) * 0.6
		s += sin(TAU * 1482.0 * t) * exp(-t * 7.0) * 0.3
		var slosh := _noise() * exp(-t * 10.0) * 0.1
		a[i] = s * 0.5 + slosh
	return _wav(_normalize(a, 0.55))


func _chain() -> AudioStreamWAV:
	var a := _buf(0.9)
	var hits := [0.0, 0.11, 0.19, 0.34]
	for i in a.size():
		var t := float(i) / RATE
		var s := 0.0
		for h in hits:
			var tt: float = t - h
			if tt > 0.0:
				s += (sin(TAU * 2310.0 * tt) + sin(TAU * 3170.0 * tt) * 0.7 + sin(TAU * 4420.0 * tt) * 0.4) * exp(-tt * 30.0)
		a[i] = s
	return _wav(_normalize(a, 0.5))


func _breath() -> AudioStreamWAV:
	var a := _buf(2.2)
	var st := [0.0, 0.0]
	for i in a.size():
		var t := float(i) / RATE
		var env := pow(sin(PI * minf(t / 0.9, 1.0)), 2.0) * 0.8 + pow(sin(PI * clampf((t - 1.0) / 1.1, 0.0, 1.0)), 2.0)
		a[i] = _svf_band(_noise(), st, 900.0 + 400.0 * float(t > 1.0), 0.6) * env
	return _wav(_normalize(a, 0.5))


func _swing() -> AudioStreamWAV:
	var a := _buf(0.45)
	var st := [0.0, 0.0]
	for i in a.size():
		var t := float(i) / RATE
		var env := sin(PI * clampf(t / 0.38, 0.0, 1.0))
		env *= env
		a[i] = _svf_band(_noise(), st, 500.0 + 2400.0 * env, 0.5) * env
	return _wav(_normalize(a, 0.7))


func _hit() -> AudioStreamWAV:
	var a := _buf(0.4)
	var lp := 0.0
	for i in a.size():
		var t := float(i) / RATE
		var thud := sin(TAU * (110.0 - t * 160.0) * t) * exp(-t * 20.0)
		lp += (_noise() - lp) * 0.35
		var crunch := lp * exp(-t * 30.0) * 0.8
		a[i] = thud + crunch
	return _wav(_normalize(a, 0.9))


## A nasal, chattering creature voice: a buzzy pulse train through two
## formants, with the pitch jumping around between syllables.
func _goblin_voice(seconds: float, syll_rate: float, harsh: float, dying := false, f_lo := 260.0, f_hi := 520.0, form_lo := 700.0, form_hi := 1600.0) -> AudioStreamWAV:
	var a := _buf(seconds)
	var s1 := [0.0, 0.0]
	var s2 := [0.0, 0.0]
	var ph := 0.0
	var f0 := f_lo
	var tf0 := f_lo
	var form := 900.0
	var tform := 900.0
	for i in a.size():
		var t := float(i) / RATE
		if i % int(RATE / syll_rate) == 0:
			tf0 = _rng.randf_range(f_lo, f_hi) * (1.0 + harsh * 0.3)
			tform = _rng.randf_range(form_lo, form_hi)
		if dying:
			tf0 = lerpf(f_hi, f_lo * 0.4, t / seconds)
		f0 += (tf0 - f0) * 0.004
		form += (tform - form) * 0.003
		ph += f0 / RATE
		var pulse := (fmod(ph, 1.0) * 2.0 - 1.0) + _noise() * 0.35 * harsh
		var v := _svf_band(pulse, s1, form, 0.15) + _svf_band(pulse, s2, form * 2.3, 0.2) * 0.6
		var syl := pow(absf(sin(PI * syll_rate * t)), 0.7)
		var env := minf(t / 0.02, 1.0) * minf((seconds - t) / 0.08, 1.0)
		a[i] = v * lerpf(syl, 1.0, harsh * 0.6) * env
	return _wav(_normalize(a, 0.8))


## A soft, deflating puff of air (mushroom spores).
func _puff(seconds: float, size: float) -> AudioStreamWAV:
	var a := _buf(seconds)
	var lp := 0.0
	for i in a.size():
		var t := float(i) / RATE
		var cut := lerpf(0.35, 0.03, t / seconds)
		lp += (_noise() - lp) * cut
		var env := minf(t / 0.015, 1.0) * exp(-t * 4.0 / size)
		a[i] = lp * env + sin(TAU * 90.0 * t) * exp(-t * 25.0) * 0.3
	return _wav(_normalize(a, 0.7))


## Wet, sticky squelching: bursts of low-passed noise with popping bubbles.
func _squelch(seconds: float, bursts: int) -> AudioStreamWAV:
	var a := _buf(seconds)
	var lp := 0.0
	var starts := []
	for b in bursts:
		starts.append(_rng.randf_range(0.0, seconds * 0.7))
	var bub_ph := 0.0
	var bub_f := 0.0
	var bub_env := 0.0
	for i in a.size():
		var t := float(i) / RATE
		var env := 0.0
		for s in starts:
			var tt: float = t - s
			if tt > 0.0:
				env += minf(tt / 0.01, 1.0) * exp(-tt * 14.0)
		lp += (_noise() - lp) * 0.08
		if _rng.randf() < 0.0006:
			bub_f = _rng.randf_range(180.0, 420.0)
			bub_env = 1.0
		bub_env *= 0.9993
		bub_f *= 1.00004
		bub_ph += TAU * bub_f / RATE
		a[i] = lp * env * 2.0 + sin(bub_ph) * bub_env * 0.25
	return _wav(_normalize(a, 0.75))


## A swelling, resonant whoosh that glides from f0 to f1.
func _sweep(seconds: float, f0: float, f1: float, noise_amt: float) -> AudioStreamWAV:
	var a := _buf(seconds)
	var st := [0.0, 0.0]
	var ph := 0.0
	for i in a.size():
		var t := float(i) / RATE
		var u := t / seconds
		var f := lerpf(f0, f1, u * u)
		ph += TAU * f / RATE
		var env := sin(PI * u)
		var tone := sin(ph) * 0.5 + sin(ph * 1.5) * 0.25 + sin(ph * 2.01) * 0.15
		var air := _svf_band(_noise(), st, clampf(f * 1.5, 100.0, 3200.0), 0.3)
		a[i] = (tone * (1.0 - noise_amt) + air * noise_amt * 2.0) * env
	return _wav(_normalize(a, 0.8))


## A low concussive boom with crackling debris.
func _boom(seconds: float) -> AudioStreamWAV:
	var a := _buf(seconds)
	var lp := 0.0
	for i in a.size():
		var t := float(i) / RATE
		var body := sin(TAU * (70.0 - t * 30.0) * t) * exp(-t * 5.0)
		lp += (_noise() - lp) * lerpf(0.5, 0.05, minf(t * 4.0, 1.0))
		var crackle := 0.0
		if _rng.randf() < 0.004 * exp(-t * 3.0):
			crackle = _noise()
		a[i] = body + lp * exp(-t * 6.0) * 0.9 + crackle * 0.4
	return _wav(_normalize(a, 0.95))


## A cold, shimmering minor chord (picking up the grimoire).
func _chord(seconds: float) -> AudioStreamWAV:
	var a := _buf(seconds)
	var freqs := [220.0, 261.6, 329.6, 440.0, 523.3, 659.3]
	for i in a.size():
		var t := float(i) / RATE
		var env := minf(t / 0.6, 1.0) * exp(-maxf(t - 0.8, 0.0) * 1.4)
		var s := 0.0
		for k in freqs.size():
			var f: float = freqs[k] * (1.0 + 0.003 * sin(TAU * (0.3 + k * 0.1) * t))
			s += sin(TAU * f * t) / (1.0 + k * 0.4)
		a[i] = s * env * (0.8 + 0.2 * sin(TAU * 5.0 * t))
	return _wav(_normalize(a, 0.6))


## Boss music: a dissonant low choir with a slow, heavy pulse.
func _boss_drone() -> AudioStreamWAV:
	var a := _buf(8.5)
	var st := [0.0, 0.0]
	var st2 := [0.0, 0.0]
	for i in a.size():
		var t := float(i) / RATE
		var beat := fmod(t, 1.0)
		var pulse := exp(-beat * 6.0)
		var drum := sin(TAU * (55.0 - beat * 20.0) * beat) * pulse
		var choir := 0.0
		for f in [55.0, 82.5, 116.5, 110.0, 164.8]:
			choir += sin(TAU * f * t + sin(TAU * 0.25 * t) * 0.6)
		var breath := _svf_band(_noise(), st, 520.0, 0.2) + _svf_band(_noise(), st2, 880.0, 0.25) * 0.6
		var swell := 0.6 + 0.4 * sin(TAU * t / 8.0)
		a[i] = drum * 0.9 + choir * 0.12 * swell + breath * 0.35 * swell
	return _wav(_normalize(_seamless(a, 0.5), 0.75), true)
