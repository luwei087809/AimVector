extends Node3D
# One positional player per (skill, event). Streams are built once, before a round.
const R = preload("res://training/flash_rules.gd")
const EVENTS := ["cast","fly","bounce","charge","burst","sustain","destroy","hit"]
# KITE is authored as mono foley, then placed by the existing 3D mix. Sources
# are imported at build time; the fly WAV has a seamless forward loop.
const KITE_EVENTS := ["cast","fly","charge","burst","recovery"]
const KITE_STREAMS := {
	"cast": preload("res://assets/audio/kite/cast.wav"),
	"fly": preload("res://assets/audio/kite/fly.wav"),
	"charge": preload("res://assets/audio/kite/charge.wav"),
	"burst": preload("res://assets/audio/kite/burst.wav"),
	"recovery": preload("res://assets/audio/kite/recovery.wav"),
}
const LOOPS := ["fly","sustain"]
const RATE := 22050
# base frequency, sweep, noise share, wobble rate: distinct original placeholders
const VOICE := [[],[260,-0.3,0.55,23],[1250,0.2,0.18,37],[420,-0.6,0.30,7],
	[150,1.6,0.12,5],[960,-0.2,0.04,29],[610,0.5,0.10,4],[500,-0.1,0.05,3],[95,0.4,0.35,2]]
const SHAPE := {"cast":[0.28,1.0,1.0],"fly":[0.50,0.75,0.35],"bounce":[0.09,2.1,0.8],"charge":[0.30,1.5,0.7],
	"burst":[0.42,0.55,1.0],"sustain":[0.60,0.6,0.35],"destroy":[0.25,1.9,0.8],"hit":[0.35,0.4,0.9]}
static var synth := {}
var players := {}
var log: Array = []   # [event, skill, position] for tests and the lab
var enabled := true
var kite_rate := 1.0

func _ready():
	for bus in [["Skill","Master"],["SkillWall","Skill"]]:
		if AudioServer.get_bus_index(bus[0])<0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count-1
			AudioServer.set_bus_name(i,bus[0])
			AudioServer.set_bus_send(i,bus[1])
			if bus[0]=="SkillWall":
				var low := AudioEffectLowPassFilter.new()
				low.cutoff_hz = 1400
				AudioServer.add_bus_effect(i,low)

static func make(k: int, event: String) -> AudioStreamWAV:
	if k==R.KITE:
		return KITE_STREAMS.get(event) # No generated placeholder for this skill.
	var key := str(k)+event
	if synth.has(key):
		return synth[key]
	var voice: Array = VOICE[k]
	var shape: Array = SHAPE[event]
	var frames := int(shape[0]*RATE)
	var pcm := PackedByteArray()
	pcm.resize(frames*2)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var phase := 0.0
	var smooth := 0.0
	var looped := event in LOOPS
	var noise: float = voice[2]+(0.4 if event=="burst" else 0.0)
	for i in frames:
		var t := float(i)/frames
		var f: float = voice[0]*shape[1]*(1.0+(0.0 if looped else voice[1]*t))
		phase += TAU*f/RATE
		smooth = lerpf(smooth,rng.randf_range(-1,1),0.35)
		var sample: float = lerpf(sin(phase)+0.3*sin(phase*2.01),smooth*2.0,minf(noise,0.9))
		if looped:
			sample *= 0.62+0.38*sin(TAU*maxf(1,roundf(voice[3]*shape[0]))*t)
			sample *= minf(1.0,minf(t,1.0-t)*40.0)
		else:
			var rise := 1.0-t if event!="charge" else t
			sample *= minf(1.0,t*frames/90.0)*minf(1.0,(1.0-t)*frames/220.0)*(rise*rise*0.75+0.25)
		pcm.encode_s16(i*2,clampi(roundi(sample*shape[2]*9000),-32767,32767))
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = RATE
	wave.data = pcm
	if looped:
		wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wave.loop_end = frames
	synth[key] = wave
	return wave

# Call at round start: resolves every stream so nothing loads during play.
func preload_streams(packs, kinds: Array):
	for k in kinds:
		for event in (KITE_EVENTS if k==R.KITE else EVENTS):
			var player: AudioStreamPlayer3D = players.get(str(k)+event)
			if not player:
				player = AudioStreamPlayer3D.new()
				player.max_polyphony = 1 if k==R.KITE else 3
				player.attenuation_filter_cutoff_hz = 20500
				add_child(player)
				players[str(k)+event] = player
			var custom: AudioStream = packs.sound(k,event) if packs else null
			player.stream = custom if custom else make(k,event)

func play(k: int, event: String, at: Vector3, tuning, pitch := 1.0):
	if not enabled:
		return
	var player: AudioStreamPlayer3D = players.get(str(k)+event)
	if not player:
		return
	log.append([event,k,at])
	if log.size()>64:
		log.pop_front()
	place(player,k,at,tuning)
	player.pitch_scale = pitch*kite_rate if k==R.KITE else pitch
	if DisplayServer.get_name()!="headless":
		player.play()

# Lab time scale only; never changes other skills or persisted volume/offset.
func set_kite_rate(rate: float):
	kite_rate = clampf(rate,0.05,4.0)
	for event in KITE_EVENTS:
		var player: AudioStreamPlayer3D = players.get(str(R.KITE)+event)
		if player:
			player.pitch_scale = kite_rate

func place(player: AudioStreamPlayer3D, k: int, at: Vector3, tuning):
	var walled: bool = tuning.global.occlusion>0.5 and R.blocked(at)
	player.position = at
	player.max_distance = tuning.value(k,"range")
	player.unit_size = player.max_distance*0.4
	player.volume_db = tuning.value(k,"volume")-(8.0 if walled else 0.0)
	player.bus = "SkillWall" if walled else "Skill"

func follow(k: int, event: String, at: Vector3, tuning):
	var player: AudioStreamPlayer3D = players.get(str(k)+event)
	if player:
		place(player,k,at,tuning)

func stop(k: int, event: String):
	var player: AudioStreamPlayer3D = players.get(str(k)+event)
	if player:
		player.stop()

func stop_all():
	for player in players.values():
		player.stop()

func pause(value: bool):
	for player in players.values():
		player.stream_paused = value

func muffle(db: float):
	var i := AudioServer.get_bus_index("Skill")
	if i>=0:
		AudioServer.set_bus_volume_db(i,db)

func describe_latency() -> String:
	return "输出延迟 %.1f ms  /  混音 %d Hz"%[AudioServer.get_output_latency()*1000,roundi(AudioServer.get_mix_rate())]
