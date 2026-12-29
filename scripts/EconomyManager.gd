class_name EconomyManager
extends Node

## Manages Park Cash, Hourly Profit/Loss, Park Rating (0.0 - 5.0 stars),
## Guest Count, and 3 Milestone Objectives with unlockable budget bonuses.

signal cash_changed(cash: float, hourly_profit: float)
signal milestone_completed(title: String, reward: float)

var park_cash: float = 45000.0
var hourly_revenue: float = 0.0
var hourly_expenses: float = 180.0
var park_rating: float = 3.85

var milestones: Array[Dictionary] = [
	{
		"id": "kinetic_threshold",
		"title": "Kinetic Threshold",
		"desc": "Operate a coaster > 90 km/h with Safe G-Forces",
		"reward": 15000.0,
		"completed": false,
		"progress": 0.0,
	},
	{
		"id": "solstice_prestige",
		"title": "Solstice Prestige",
		"desc": "Reach a 4.2★ Park Rating",
		"reward": 20000.0,
		"completed": false,
		"progress": 0.0,
	},
	{
		"id": "nocturnal_flow",
		"title": "Nocturnal Flow",
		"desc": "Achieve 80% Guest Flow at Twilight or Night",
		"reward": 25000.0,
		"completed": false,
		"progress": 0.0,
	},
]

var _recent_income: Array[float] = []
var _income_bucket: float = 0.0
var _bucket_timer: float = 0.0
var _upkeep_timer: float = 0.0


func add_revenue(amount: float) -> void:
	park_cash += amount
	_income_bucket += amount
	cash_changed.emit(park_cash, get_hourly_profit())


func spend_cash(amount: float) -> bool:
	if park_cash < amount:
		return false
	park_cash -= amount
	cash_changed.emit(park_cash, get_hourly_profit())
	return true


func get_hourly_profit() -> float:
	return hourly_revenue - hourly_expenses


func tick_economy(
	dt: float,
	sim_speed: float,
	coasters: CoasterSystem,
	builder: ParkBuilder,
	guests: GuestManager,
	night_factor: float
) -> void:
	var eff_dt: float = dt * sim_speed
	if eff_dt <= 0.0:
		return

	# Rolling 30-second revenue window extrapolated to hourly rate
	_bucket_timer += eff_dt
	if _bucket_timer >= 3.0:
		_bucket_timer = 0.0
		_recent_income.append(_income_bucket)
		_income_bucket = 0.0
		if _recent_income.size() > 10:
			_recent_income.remove_at(0)
		var total_30s: float = 0.0
		for v in _recent_income:
			total_30s += v
		var span: float = maxf(float(_recent_income.size()) * 3.0, 3.0)
		hourly_revenue = (total_30s / span) * 120.0
		cash_changed.emit(park_cash, get_hourly_profit())

	# Periodic operating upkeep
	hourly_expenses = 140.0 + float(coasters.coasters.size()) * 95.0 + float(builder.attractions.size()) * 45.0
	_upkeep_timer += eff_dt
	if _upkeep_timer >= 6.0:
		_upkeep_timer = 0.0
		park_cash = maxf(0.0, park_cash - (hourly_expenses / 20.0))

	# Compute Park Rating (0.0 - 5.0 stars)
	var coaster_bonus: float = 0.0
	var has_fast_safe_coaster: bool = false
	var best_speed: float = 0.0
	for c in coasters.coasters:
		if bool(c["is_closed"]) and int(c["state"]) == CoasterSystem.STATE_OPEN:
			var st: Dictionary = c["stats"]
			var spd: float = float(st["top_speed_kmh"])
			best_speed = maxf(best_speed, spd)
			if not bool(st["unsafe"]):
				coaster_bonus += 0.65
				if spd >= 90.0:
					has_fast_safe_coaster = true
			else:
				coaster_bonus += 0.15

	var flat_bonus: float = minf(float(builder.attractions.size()) * 0.35, 1.1)
	var pav_bonus: float = minf(float(builder.pavilions.size()) * 0.25, 0.7)
	var scenic_bonus: float = minf(builder.scenic_score * 0.012, 0.85)
	var guest_bio_score: float = ((guests.avg_flow + guests.avg_comfort + guests.avg_adrenaline) / 300.0) * 1.95
	park_rating = clampf(1.25 + coaster_bonus + flat_bonus + pav_bonus + scenic_bonus + guest_bio_score * 0.65, 1.0, 5.0)

	# Update 3 Milestone Objectives
	for m in milestones:
		if bool(m["completed"]):
			continue
		var mid: String = str(m["id"])
		if mid == "kinetic_threshold":
			m["progress"] = 1.0 if has_fast_safe_coaster else clampf(best_speed / 90.0, 0.0, 0.95)
			if has_fast_safe_coaster:
				_complete_milestone(m)
		elif mid == "solstice_prestige":
			m["progress"] = clampf(park_rating / 4.2, 0.0, 1.0)
			if park_rating >= 4.2:
				_complete_milestone(m)
		elif mid == "nocturnal_flow":
			var is_night: bool = night_factor >= 0.45
			m["progress"] = clampf(guests.avg_flow / 80.0, 0.0, 1.0) if is_night else 0.0
			if is_night and guests.avg_flow >= 80.0:
				_complete_milestone(m)


func _complete_milestone(m: Dictionary) -> void:
	m["completed"] = true
	m["progress"] = 1.0
	var reward: float = float(m["reward"])
	park_cash += reward
	cash_changed.emit(park_cash, get_hourly_profit())
	milestone_completed.emit(str(m["title"]), reward)
