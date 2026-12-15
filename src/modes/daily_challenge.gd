class_name DailyChallenge
extends RefCounted
## The challenge of the day: the same situations all day long (seeded by the
## local date, no network), done once a day. The profile keeps "daily":
## {last, streak, best_streak, done, days: {date: stars}}.


## Today's local date, "2026-12-15".
static func today() -> String:
	return Time.get_date_string_from_system()


## The series seed of a day: 2026-12-15 -> 20261215.
static func seed_for(date: String) -> int:
	return int(date.replace("-", ""))


## The day before `date`.
static func yesterday(date: String) -> String:
	var unix := Time.get_unix_time_from_datetime_string(date + "T12:00:00")
	return Time.get_date_string_from_unix_time(unix - 86400)


## {done_today, stars_today, streak, best_streak, done (days counted)}.
static func status(profile: Dictionary, date: String) -> Dictionary:
	var d: Dictionary = profile.get("daily", {})
	var days: Dictionary = d.get("days", {})
	var last := String(d.get("last", ""))
	var streak := int(d.get("streak", 0))
	# A missed day breaks the series.
	if last != date and last != yesterday(date):
		streak = 0
	return {"done_today": days.has(date), "stars_today": int(days.get(date, 0)), "streak": streak,
		"best_streak": int(d.get("best_streak", 0)), "done": int(d.get("done", 0))}


## Keeps today's result. Counts for rewards and the series when the stars
## reach `stars_to_count`. Returns the new status.
static func finish(profile: Dictionary, date: String, stars: int, stars_to_count: int) -> Dictionary:
	var d: Dictionary = profile.get("daily", {}).duplicate(true)
	var days: Dictionary = d.get("days", {})
	var before := int(days.get(date, -1))
	days[date] = maxi(stars, before)
	d["days"] = days
	if stars >= stars_to_count and before < stars_to_count:
		var last := String(d.get("last", ""))
		var streak := int(d.get("streak", 0)) + 1 if last == yesterday(date) else 1
		d["streak"] = streak
		d["best_streak"] = maxi(streak, int(d.get("best_streak", 0)))
		d["last"] = date
		d["done"] = int(d.get("done", 0)) + 1
	profile["daily"] = d
	return status(profile, date)
