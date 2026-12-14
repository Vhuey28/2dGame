class_name CampaignSimulationScheduler
extends RefCounted
## Converts clock advancement into deterministic movement/hourly/daily/weekly
## events. Systems subscribe to the event bus; the scheduler never knows them.

var clock: CampaignClock
var events: CampaignEvents

var _last_hour: int = 0
var _last_day: int = 0
var _last_week: int = 0
var _last_season: int = 0
var _last_year: int = 0


func _init(p_clock: CampaignClock, p_events: CampaignEvents) -> void:
	clock = p_clock
	events = p_events
	reset()


func reset() -> void:
	_last_hour = clock.hour_index()
	_last_day = clock.day_index()
	_last_week = clock.week_index()
	_last_season = clock.season_index()
	_last_year = clock.year_index()


func advance_real(seconds: float) -> float:
	var hours := clock.advance_real(seconds)
	if hours > 0.0:
		events.movement_tick.emit(hours)
		_emit_until(clock.total_hours)
	return hours


func advance_hours(hours: float) -> void:
	clock.advance_hours(hours)
	if hours > 0.0:
		events.movement_tick.emit(hours)
		_emit_until(clock.total_hours)


func _emit_until(target_hours: float) -> void:
	var target_hour := int(floor(target_hours))
	while _last_hour < target_hour:
		_last_hour += 1
		events.hourly_tick.emit(_last_hour)
		_emit_calendar_changes()


func _emit_calendar_changes() -> void:
	var day := int(floor(float(_last_hour) / float(CampaignClock.HOURS_PER_DAY)))
	if day > _last_day:
		_last_day = day
		events.daily_tick.emit(day)
		var week := int(floor(float(day) / float(CampaignClock.DAYS_PER_WEEK)))
		if week > _last_week:
			_last_week = week
			events.weekly_tick.emit(week)
		var season := int(floor(float(day) / float(CampaignClock.DAYS_PER_SEASON)))
		if season > _last_season:
			_last_season = season
			var year := int(floor(float(day) / float(CampaignClock.DAYS_PER_YEAR)))
			var season_in_year := (day % CampaignClock.DAYS_PER_YEAR) / CampaignClock.DAYS_PER_SEASON
			events.season_changed.emit(season_in_year, year)
		var year_index := int(floor(float(day) / float(CampaignClock.DAYS_PER_YEAR)))
		if year_index > _last_year:
			_last_year = year_index
			events.year_changed.emit(year_index)
