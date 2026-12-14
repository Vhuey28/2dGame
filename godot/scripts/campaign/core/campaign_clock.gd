class_name CampaignClock
extends RefCounted
## Discrete campaign time. The canonical unit is a game hour.
##
## The sandbox calendar is 84 days: four 21-day seasons. The tactical game may
## keep its own calendar; campaign time is the source of truth here.

const HOURS_PER_DAY := 24
const DAYS_PER_WEEK := 7
const DAYS_PER_SEASON := 21
const SEASONS_PER_YEAR := 4
const DAYS_PER_YEAR := DAYS_PER_SEASON * SEASONS_PER_YEAR
const HOURS_PER_WEEK := HOURS_PER_DAY * DAYS_PER_WEEK
const HOURS_PER_SEASON := HOURS_PER_DAY * DAYS_PER_SEASON
const HOURS_PER_YEAR := HOURS_PER_DAY * DAYS_PER_YEAR

const SPEED_LABELS := ["Paused", "1x", "2x", "4x", "8x"]
const SEASON_NAMES := ["Spring", "Summer", "Autumn", "Winter"]

var total_hours: float = 0.0
var speed_index: int = 0
## Real seconds per one game hour. Index 0 is pause.
var seconds_per_game_hour: Array = [0.0, 0.5, 0.25, 0.125, 0.01]


func advance_real(seconds: float) -> float:
	var index := clampi(speed_index, 0, seconds_per_game_hour.size() - 1)
	var seconds_per_hour := float(seconds_per_game_hour[index])
	if seconds_per_hour <= 0.0 or seconds <= 0.0:
		return 0.0
	var hours: float = seconds / seconds_per_hour
	total_hours += hours
	return hours


func advance_hours(hours: float) -> void:
	if hours > 0.0:
		total_hours += hours


func set_speed(index: int) -> void:
	speed_index = clampi(index, 0, SPEED_LABELS.size() - 1)


func toggle_pause() -> void:
	if speed_index == 0:
		speed_index = 1
	else:
		speed_index = 0


func hour_index() -> int:
	return int(floor(total_hours))


func day_index() -> int:
	return int(floor(total_hours / float(HOURS_PER_DAY)))


func week_index() -> int:
	return int(floor(total_hours / float(HOURS_PER_WEEK)))


func year_index() -> int:
	return int(floor(total_hours / float(HOURS_PER_YEAR)))


func day_of_year() -> int:
	return day_index() % DAYS_PER_YEAR


func season_index() -> int:
	return day_of_year() / DAYS_PER_SEASON


func hour_of_day() -> int:
	return hour_index() % HOURS_PER_DAY


func day_of_season() -> int:
	return (day_of_year() % DAYS_PER_SEASON) + 1


func date_label() -> String:
	var season: String = String(SEASON_NAMES[clampi(season_index(), 0, SEASON_NAMES.size() - 1)])
	return "Year %d, %s %d" % [year_index() + 1, season, day_of_season()]


func time_label() -> String:
	var h := hour_of_day()
	var minute := int(floor((total_hours - floor(total_hours)) * 60.0))
	return "%02d:%02d" % [h, clampi(minute, 0, 59)]


func speed_label() -> String:
	return SPEED_LABELS[clampi(speed_index, 0, SPEED_LABELS.size() - 1)]


func to_dict() -> Dictionary:
	return {
		"total_hours": total_hours,
		"speed_index": speed_index,
		"seconds_per_game_hour": seconds_per_game_hour.duplicate(),
	}


func from_dict(data: Dictionary) -> void:
	total_hours = float(data.get("total_hours", 0.0))
	speed_index = clampi(int(data.get("speed_index", 0)), 0, SPEED_LABELS.size() - 1)
	var raw_speeds: Variant = data.get("seconds_per_game_hour", [])
	if raw_speeds is Array and (raw_speeds as Array).size() == SPEED_LABELS.size():
		seconds_per_game_hour = (raw_speeds as Array).duplicate()
