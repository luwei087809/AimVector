extends AudioStreamPlayer

# Short original two-tone click. Allocate its PCM buffer once.
func _ready():
	var wave := AudioStreamWAV.new()
	wave.mix_rate = 24000
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	var frames := 1440
	var pcm := PackedByteArray()
	pcm.resize(frames*2)
	for i in frames:
		var t := float(i)/wave.mix_rate
		var tone := sin(TAU*930*t)+0.55*sin(TAU*1395*t)
		var amp := minf(i/24.0,1.0)*exp(-t*78.0)*(1.0-i/float(frames))
		pcm.encode_s16(i*2,roundi(tone*amp*9200))
	wave.data = pcm
	stream = wave
	max_polyphony = 3
