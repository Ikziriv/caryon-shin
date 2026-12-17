extends Node
## AudioManager (Autoload)
##
## WebGL 2.0 / single-threaded safe audio controller.
## Synthesizes lightweight cozy PCM AudioStreamWAV chimes at startup so the game
## has immediate tactile feedback (UI clicks, snack chimes, clue discovery,
## level-up fanfare, dialogue voice blips, jump/dash) with zero external asset
## dependencies, while also supporting .ogg music loops from res://assets/audio/.

const SAMPLE_RATE := 22050
const SFX_POOL_SIZE := 6

var sfx_enabled: bool = true
var music_enabled: bool = true
var sfx_volume_db: float = -6.0
var music_volume_db: float = -12.0

var _sfx_cache: Dictionary = {}
var _sfx_pool: Array[AudioStreamPlayer] = []
var _pool_idx: int = 0
var _music_player: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.volume_db = sfx_volume_db
		add_child(p)
		_sfx_pool.append(p)

	_music_player = AudioStreamPlayer.new()
	_music_player.volume_db = music_volume_db
	add_child(_music_player)

	_build_procedural_sfx()
	_build_procedural_bgm()


func start_neighborhood_music() -> void:
	if not music_enabled:
		return
	if ResourceLoader.exists("res://assets/audio/neighborhood_theme.ogg"):
		play_music("res://assets/audio/neighborhood_theme.ogg")
		return
	if _sfx_cache.has(&"cozy_bgm"):
		var bgm: AudioStreamWAV = _sfx_cache[&"cozy_bgm"]
		if _music_player.stream == bgm and _music_player.playing:
			return
		_music_player.stream = bgm
		_music_player.volume_db = music_volume_db - 4.0
		_music_player.play()


# ==========================================================================
# Public SFX API
# ==========================================================================

func play_ui_click() -> void:
	_play_sfx(&"ui_click", randf_range(0.96, 1.04))


func play_snack_pickup() -> void:
	_play_sfx(&"snack", randf_range(0.98, 1.06))


func play_clue_found() -> void:
	_play_sfx(&"clue", 1.0)


func play_level_up() -> void:
	_play_sfx(&"level_up", 1.0)


func play_voice_blip(pitch_scale: float = 1.0) -> void:
	_play_sfx(&"blip", pitch_scale * randf_range(0.94, 1.06), -12.0)


func play_jump() -> void:
	_play_sfx(&"jump", randf_range(0.95, 1.05), -10.0)


func play_dash() -> void:
	_play_sfx(&"dash", randf_range(0.95, 1.05), -10.0)


func play_music(stream_path: String) -> void:
	if not music_enabled or not ResourceLoader.exists(stream_path):
		return
	var stream := load(stream_path) as AudioStream
	if stream == null:
		return
	if _music_player.stream == stream and _music_player.playing:
		return
	_music_player.stream = stream
	_music_player.volume_db = music_volume_db
	_music_player.play()


func stop_music() -> void:
	if _music_player:
		_music_player.stop()


# ==========================================================================
# Internals & Lightweight PCM Synthesis
# ==========================================================================

func _play_sfx(key: StringName, pitch: float = 1.0, vol_override_db: float = 999.0) -> void:
	if not sfx_enabled or not _sfx_cache.has(key) or _sfx_pool.is_empty():
		return
	var p := _sfx_pool[_pool_idx]
	_pool_idx = (_pool_idx + 1) % _sfx_pool.size()
	p.stream = _sfx_cache[key]
	p.pitch_scale = pitch
	p.volume_db = sfx_volume_db if vol_override_db > 100.0 else vol_override_db
	p.play()


func _build_procedural_sfx() -> void:
	_sfx_cache[&"ui_click"] = _synth_notes([520.0], 0.055, 0.35)
	_sfx_cache[&"blip"] = _synth_notes([440.0], 0.045, 0.25)
	_sfx_cache[&"snack"] = _synth_notes([659.25, 880.0], 0.075, 0.40)
	_sfx_cache[&"clue"] = _synth_notes([523.25, 659.25, 783.99], 0.095, 0.42)
	_sfx_cache[&"level_up"] = _synth_notes([523.25, 659.25, 783.99, 1046.5], 0.11, 0.48)
	_sfx_cache[&"jump"] = _synth_sweep(260.0, 540.0, 0.11, 0.30)
	_sfx_cache[&"dash"] = _synth_sweep(420.0, 190.0, 0.13, 0.28)
	_sfx_cache[&"boing"] = _synth_sweep(210.0, 740.0, 0.19, 0.38)


func play_boing() -> void:
	_play_sfx(&"boing", randf_range(0.95, 1.06), -8.0)


func _build_procedural_bgm() -> void:
	# Gentle 16-beat C-major pentatonic afternoon marimba loop (~6.4s, loops seamlessly).
	var melody := [
		523.25, 659.25, 783.99, 659.25,
		880.00, 783.99, 659.25, 587.33,
		523.25, 587.33, 659.25, 783.99,
		659.25, 587.33, 523.25, 0.0,
	]
	var bass := [
		261.63, 261.63, 261.63, 261.63,
		220.00, 220.00, 220.00, 220.00,
		174.61, 174.61, 196.00, 196.00,
		261.63, 196.00, 261.63, 261.63,
	]
	var beat_dur := 0.38
	var beat_samples := int(SAMPLE_RATE * beat_dur)
	var total := beat_samples * melody.size()
	var data := PackedByteArray()
	data.resize(total * 2)
	var idx := 0
	for b_i in range(melody.size()):
		var mf := float(melody[b_i])
		var bf := float(bass[b_i])
		for i in range(beat_samples):
			var t := float(i) / float(SAMPLE_RATE)
			var env := minf(float(i) / 220.0, 1.0) * pow(1.0 - float(i) / float(beat_samples), 1.4)
			var m_sig := sin(TAU * mf * t) * 0.14 * env if mf > 0.0 else 0.0
			var b_sig := sin(TAU * bf * t) * 0.08 * (0.5 + 0.5 * env)
			var s16 := clampi(int((m_sig + b_sig) * 32767.0), -32768, 32767)
			data[idx] = s16 & 0xFF
			data[idx + 1] = (s16 >> 8) & 0xFF
			idx += 2
	var wav := _pack_wav(data)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = total
	_sfx_cache[&"cozy_bgm"] = wav


func _synth_notes(freqs: Array, note_dur: float, amp: float) -> AudioStreamWAV:
	var note_samples := int(SAMPLE_RATE * note_dur)
	var total := note_samples * freqs.size()
	var data := PackedByteArray()
	data.resize(total * 2)
	var idx := 0
	for f in freqs:
		var freq := float(f)
		for i in range(note_samples):
			var t := float(i) / float(SAMPLE_RATE)
			var env := minf(float(i) / 160.0, 1.0) * pow(1.0 - float(i) / float(note_samples), 1.6)
			# Soft marimba-like tone (fundamental + gentle 2nd harmonic)
			var sample := (sin(TAU * freq * t) * 0.8 + sin(TAU * freq * 2.0 * t) * 0.2) * env * amp
			var s16 := clampi(int(sample * 32767.0), -32768, 32767)
			data[idx] = s16 & 0xFF
			data[idx + 1] = (s16 >> 8) & 0xFF
			idx += 2
	return _pack_wav(data)


func _synth_sweep(f0: float, f1: float, dur: float, amp: float) -> AudioStreamWAV:
	var total := int(SAMPLE_RATE * dur)
	var data := PackedByteArray()
	data.resize(total * 2)
	var phase := 0.0
	for i in range(total):
		var progress := float(i) / float(total)
		var freq := lerpf(f0, f1, progress)
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := minf(float(i) / 140.0, 1.0) * (1.0 - progress)
		var s16 := clampi(int(sin(phase) * env * amp * 32767.0), -32768, 32767)
		data[i * 2] = s16 & 0xFF
		data[i * 2 + 1] = (s16 >> 8) & 0xFF
	return _pack_wav(data)


func _pack_wav(pcm16: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = pcm16
	return wav
