extends Node
## Repeatable headless timing baseline for the CampaignWorld used by CampaignScreen.
## Run with: godot --headless --path godot res://tests/campaign_world_perf.tscn

const SEED := 20261214
const FRAME_COUNT := 1800
const SPEEDS := [1, 4, 8]


func _ready() -> void:
	print("== CampaignWorld performance baseline ==")
	for speed in SPEEDS:
		_profile_speed(speed)
	_profile_tick("hourly", CampaignWorld.MINUTES_PER_HOUR - 1)
	_profile_tick("daily", CampaignWorld.MINUTES_PER_DAY - 1)
	get_tree().quit(0)


func _profile_speed(speed: int) -> void:
	var world := CampaignWorld.new(SEED)
	var samples: Array[float] = []
	var total_ms := 0.0
	for frame in range(FRAME_COUNT):
		var started_us := Time.get_ticks_usec()
		world.update(1.0 / 60.0, speed)
		var elapsed_ms := float(Time.get_ticks_usec() - started_us) / 1000.0
		samples.append(elapsed_ms)
		total_ms += elapsed_ms
	samples.sort()
	var average_ms := total_ms / float(samples.size())
	var p95_index := mini(samples.size() - 1, int(ceil(float(samples.size()) * 0.95)) - 1)
	var p95_ms := samples[maxi(0, p95_index)]
	var max_ms := samples[samples.size() - 1]
	print("speed %dx | %d frames | minute %d | avg %.4f ms | p95 %.4f ms | max %.4f ms" % [
		speed, FRAME_COUNT, world.minute, average_ms, p95_ms, max_ms])


func _profile_tick(label: String, minute_before_tick: int) -> void:
	var world := CampaignWorld.new(SEED)
	world.minute = minute_before_tick
	world._last_hour = int(minute_before_tick / CampaignWorld.MINUTES_PER_HOUR)
	world._last_day = int(minute_before_tick / CampaignWorld.MINUTES_PER_DAY)
	world._last_month = int(minute_before_tick / CampaignWorld.MINUTES_PER_MONTH)
	world._accumulator = 0.0
	var started_us := Time.get_ticks_usec()
	world.update(1.0, 1)
	var elapsed_ms := float(Time.get_ticks_usec() - started_us) / 1000.0
	print("%s tick | %.4f ms" % [label, elapsed_ms])
