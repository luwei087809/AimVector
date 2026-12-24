extends RefCounted

const CAPACITY := 600
var samples := PackedFloat64Array()
var cursor := 0
var last := 0
var since := 0
var events := 0
var hz := 0.0
var average := 0.0
var low := 0.0
var frame_ms := 0.0
var curve := PackedVector2Array()

func reset():
	samples.clear()
	curve.clear()
	cursor = 0
	last = 0
	since = Time.get_ticks_usec()
	events = 0
	hz = 0
	average = 0
	low = 0
	frame_ms = 0

func frame(collect: bool, now: int):
	if collect and last!=0 and now>last:
		frame_ms = (now-last)*0.001
		if samples.size()<CAPACITY:
			samples.append(frame_ms)
		else:
			samples[cursor] = frame_ms
		cursor = (cursor+1)%CAPACITY
	last = now
	if now-since < 500000:
		return
	hz = events*1000000.0/(now-since)
	since = now
	events = 0
	if collect and samples.size()>1:
		summarize()

func summarize():
	var sorted := samples.duplicate()
	sorted.sort()
	var worst := ceili(sorted.size()*0.01)
	var slow := 0.0
	var total := 0.0
	for i in sorted.size():
		total += sorted[i]
		if i>=sorted.size()-worst:
			slow += sorted[i]
	average = 1000.0*sorted.size()/total
	low = 1000.0*worst/slow
	curve.clear()
	var n := mini(100,samples.size())
	for i in n:
		var ms := samples[posmod(cursor-n+i,samples.size())]
		curve.append(Vector2(14+368.0*i/(n-1),141-minf(50.0,ms)*1.06))
