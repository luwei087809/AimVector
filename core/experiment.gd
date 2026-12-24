extends RefCounted

var active := false
var settings := {}
var order: Array[int] = []
var seeds: Array[int] = []
var results := [[],[]]
var index := 0

func begin(p: Dictionary):
	settings = p.duplicate()
	# One fixed grid target means even a different hit order cannot branch the sequence.
	settings.mode = 3
	settings.grid_count = 1.0
	settings.auto = false
	settings.debug = false
	settings.perf = false
	settings.countdown = true
	if settings.duration==0:
		settings.duration = 30
	results = [[],[]]
	index = 0
	order.clear()
	seeds.clear()
	for pair in int(p.rounds):
		var first := randi_range(0,1) if p.shuffle else 0
		order.append(first)
		order.append(1-first)
		seeds.append(randi())
	active = true

func paired_seed() -> int:
	return seeds[index>>1]

func config() -> Dictionary:
	var copy := settings.duplicate()
	copy.sensitivity = settings.ab_a if order[index]==0 else settings.ab_b
	return copy

func submit(row: Dictionary):
	results[order[index]].append(row)
	index += 1
	active = index<order.size()

func report(group: int) -> Dictionary:
	var rows: Array = results[group]
	var count := maxi(1,rows.size())
	var shots := 0
	var hits := 0
	var time := 0.0
	var over := 0
	var mean := 0.0
	var variance := 0.0
	for row in rows:
		shots += row.shots
		hits += row.hits
		time += row.acquisition*row.hits
		mean += row.rate/count
		over += row.overshoots
	for row in rows:
		variance += pow(row.rate-mean,2)/count
	return {"accuracy":100.0*hits/maxi(shots,1),"ms":time*1000/maxi(1,hits),"rate":mean,
		"overshoots":over,"sd":sqrt(variance),"hits":hits}
