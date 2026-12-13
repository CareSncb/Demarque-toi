class_name ParentReport
extends RefCounted
## Reads the saved matches (MatchHistory entries, oldest first) for the parent /
## coach area: averages of the tactical score, situations where the child is
## well or badly placed, reactions after the ball is won or lost, the zones of
## the pitch where the mistakes happen, the most frequent mistakes, the weeks,
## and an automatic summary written from all of it.
## Nothing is invented: a part without enough observed data is left out.
## Positions are turned so the child's team always attacks to the right
## (the left side of the pitch is then at the top, y < 0).

## Values from data/parent.json.
var tuning: Dictionary
## Values from data/stats_tuning.json (situation families, reaction time).
var stats_tuning: Dictionary


func _init(data: Dictionary = {}, stats_data: Dictionary = {}) -> void:
	tuning = data if not data.is_empty() else GameData.read("parent.json")
	stats_tuning = stats_data if not stats_data.is_empty() else GameData.read("stats_tuning.json")


## Average of each tactical axis over the matches that measured it
## ({axis: int, -1 when never measured}).
func axes(matches: Array) -> Dictionary:
	var sums := {}
	var counts := {}
	for entry: Dictionary in matches:
		var scores: Dictionary = entry.get("tactical", {})
		for axis: String in scores:
			var value := int(scores[axis])
			sums[axis] = int(sums.get(axis, 0))
			counts[axis] = int(counts.get(axis, 0))
			if value >= 0:
				sums[axis] += value
				counts[axis] += 1
	var out := {}
	for axis: String in sums:
		out[axis] = roundi(float(sums[axis]) / counts[axis]) if int(counts[axis]) > 0 else -1
	return out


## Axes at or above strength_min, best first.
func strengths(averages: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for axis: String in averages:
		if int(averages[axis]) >= int(tuning["strength_min"]):
			out.append(axis)
	out.sort_custom(func(a: String, b: String) -> bool: return int(averages[a]) > int(averages[b]))
	return out


## Axes measured and at or below weakness_max, worst first.
func weaknesses(averages: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for axis: String in averages:
		var value := int(averages[axis])
		if value >= 0 and value <= int(tuning["weakness_max"]):
			out.append(axis)
	out.sort_custom(func(a: String, b: String) -> bool: return int(averages[a]) < int(averages[b]))
	return out


## Time well placed in each situation, all matches together:
## [{id, seconds, share}] for situations seen at least situation_min_seconds,
## worst first.
func situations(matches: Array) -> Array:
	var judged := {}
	var good := {}
	for entry: Dictionary in matches:
		var by: Dictionary = entry.get("coach", {}).get("by_situation", {})
		for id: String in by:
			var pair: Array = by[id]
			judged[id] = float(judged.get(id, 0.0)) + float(pair[0])
			good[id] = float(good.get(id, 0.0)) + float(pair[1])
	var out: Array = []
	for id: String in judged:
		if float(judged[id]) >= float(tuning["situation_min_seconds"]):
			out.append({"id": id, "seconds": float(judged[id]), "share": float(good[id]) / float(judged[id])})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["share"]) < float(b["share"]))
	return out


## Reactions when the ball changes team: {attack: [count, on_time],
## defence: [count, on_time], average: seconds (-1 when none)}.
func reactions(matches: Array) -> Dictionary:
	var out := {"attack": [0, 0], "defence": [0, 0], "average": -1.0}
	var total := 0.0
	var reacted := 0
	for entry: Dictionary in matches:
		var tr: Dictionary = entry.get("transitions", {})
		for kind: String in ["attack", "defence"]:
			var pair: Array = tr.get(kind, [0, 0])
			out[kind][0] += int(pair[0])
			out[kind][1] += int(pair[1])
		total += float(tr.get("reaction_total", 0.0))
		reacted += int(tr.get("reactions", 0))
	if reacted > 0:
		out["average"] = total / reacted
	return out


## The weeks that have matches, oldest first, at most weeks_shown:
## [{start: "YYYY-MM-DD" (Monday), matches, overall (average, -1 when none)}].
func weeks(matches: Array) -> Array:
	var by_start := {}
	var order: Array[String] = []
	for entry: Dictionary in matches:
		var start := week_start(String(entry.get("date", "")))
		if start.is_empty():
			continue
		if not by_start.has(start):
			by_start[start] = {"start": start, "matches": 0, "sum": 0, "scored": 0}
			order.append(start)
		var week: Dictionary = by_start[start]
		week["matches"] += 1
		var overall := int(entry.get("overall", -1))
		if overall >= 0:
			week["sum"] += overall
			week["scored"] += 1
	order.sort()
	var out: Array = []
	for start in order.slice(maxi(0, order.size() - int(tuning["weeks_shown"]))):
		var week: Dictionary = by_start[start]
		out.append({"start": start, "matches": int(week["matches"]),
			"overall": roundi(float(week["sum"]) / week["scored"]) if int(week["scored"]) > 0 else -1})
	return out


## The Monday of the week of `date` ("YYYY-MM-DD"), "" when it cannot be read.
static func week_start(date: String) -> String:
	if date.length() != 10:
		return ""
	var unix := Time.get_unix_time_from_datetime_string(date + "T12:00:00")
	var weekday := int(Time.get_datetime_dict_from_unix_time(unix)["weekday"])
	return Time.get_date_string_from_unix_time(unix - ((weekday + 6) % 7) * 86400)


## Every heat map added together: {cells: Array[int], cols, rows, total}.
func heat(matches: Array) -> Dictionary:
	var cols := int(stats_tuning["heat_cols"])
	var rows := int(stats_tuning["heat_rows"])
	var cells: Array[int] = []
	cells.resize(cols * rows)
	cells.fill(0)
	var total := 0
	for entry: Dictionary in matches:
		var grid: Array = entry.get("heat", [])
		if int(entry.get("heat_cols", 0)) != cols or int(entry.get("heat_rows", 0)) != rows or grid.size() != cells.size():
			continue
		for i in grid.size():
			cells[i] += int(grid[i])
			total += int(grid[i])
	return {"cells": cells, "cols": cols, "rows": rows, "total": total}


## Every mistake of every match, newest first, the child's team attacking
## to the right: [{x, y, level, kind, code, situation, t, match, index}]
## (match = index in `matches`, index = index in that match's errors).
func error_points(matches: Array) -> Array:
	var out: Array = []
	for m in range(matches.size() - 1, -1, -1):
		var errors: Array = matches[m].get("errors", [])
		for i in range(errors.size() - 1, -1, -1):
			var e: Dictionary = errors[i]
			var sign := float(e.get("sign", 1.0))
			out.append({"x": float(e.get("x", 0.0)) * sign, "y": float(e.get("y", 0.0)) * sign,
				"level": int(e.get("level", 1)), "kind": String(e.get("kind", "")),
				"code": String(e.get("code", "")), "situation": String(e.get("situation", "")),
				"t": float(e.get("t", 0.0)), "match": m, "index": i})
	return out


## Which third of the pitch (col: 0 near our goal .. zone_cols-1 near theirs;
## row: 0 left side .. zone_rows-1 right side) a turned point is in.
func zone_of(x: float, y: float, length: float, width: float) -> Vector2i:
	var cols := int(tuning["zone_cols"])
	var rows := int(tuning["zone_rows"])
	return Vector2i(clampi(int((x / length + 0.5) * cols), 0, cols - 1),
		clampi(int((y / width + 0.5) * rows), 0, rows - 1))


## Mistakes per zone, most first: [{col, row, errors, share}], only the zones
## with mistakes.
func zones(points: Array, length: float, width: float) -> Array:
	var counts := {}
	for p: Dictionary in points:
		var z := zone_of(float(p["x"]), float(p["y"]), length, width)
		counts[z] = int(counts.get(z, 0)) + 1
	var out: Array = []
	for z: Vector2i in counts:
		out.append({"col": z.x, "row": z.y, "errors": int(counts[z]),
			"share": float(counts[z]) / maxf(1.0, float(points.size()))})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["errors"]) > int(b["errors"]) or (int(a["errors"]) == int(b["errors"]) and int(a["col"]) < int(b["col"])))
	return out


## The zones where mistakes gather: at least zone_min_errors and
## zone_error_share of all mistakes.
func bad_zones(zone_list: Array) -> Array:
	var out: Array = []
	for z: Dictionary in zone_list:
		if int(z["errors"]) >= int(tuning["zone_min_errors"]) and float(z["share"]) >= float(tuning["zone_error_share"]):
			out.append(z)
	return out


## Mistakes counted by code, most first: {position: [[code, n]], decision: [[code, n]]}.
func error_codes(points: Array) -> Dictionary:
	var by_kind := {"position": {}, "decision": {}}
	for p: Dictionary in points:
		var kind := String(p["kind"])
		if not by_kind.has(kind):
			continue
		var counts: Dictionary = by_kind[kind]
		counts[p["code"]] = int(counts.get(p["code"], 0)) + 1
	var out := {}
	for kind: String in by_kind:
		var list: Array = []
		var counts: Dictionary = by_kind[kind]
		for code: String in counts:
			list.append([code, int(counts[code])])
		list.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]) or (int(a[1]) == int(b[1]) and String(a[0]) < String(b[0])))
		out[kind] = list
	return out


## The situation families ("attack", "defence") whose situations seen (at
## least two) are all good (above) or all weak (not above, below `weak_limit`).
func _group(situation_list: Array, above: bool, weak_limit := -1.0) -> Array[String]:
	if weak_limit < 0.0:
		weak_limit = float(tuning["situation_weak"])
	var out: Array[String] = []
	for family: String in ["attack", "defence"]:
		var names: Array = stats_tuning["%s_situations" % family]
		var seen := 0
		var all_ok := true
		for s: Dictionary in situation_list:
			if String(s["id"]) not in names:
				continue
			seen += 1
			var share := float(s["share"])
			if above and share < float(tuning["situation_good"]):
				all_ok = false
			if not above and share >= weak_limit:
				all_ok = false
		if seen >= 2 and all_ok:
			out.append(family)
	return out


## Phrases for the summary: what the child does well and what is still to work
## on, situations first (more precise), then the tactical axes.
func _phrases(situation_list: Array, averages: Dictionary) -> Dictionary:
	var good: Array[String] = []
	var weak: Array[String] = []
	var good_groups := _group(situation_list, true)
	var weak_groups := _group(situation_list, false)
	for family in good_groups:
		good.append(GameData.text("parent.phrases.groups.%s.good" % family))
	for family in weak_groups:
		weak.append(GameData.text("parent.phrases.groups.%s.weak" % family))
	var known: Dictionary = GameData.read("strings_fr.json")["parent"]["phrases"]["situations"]
	var attack: Array = stats_tuning["attack_situations"]
	var defence: Array = stats_tuning["defence_situations"]
	# Best situations first for the good side, worst first for the weak side.
	var best := situation_list.duplicate()
	best.reverse()
	for s: Dictionary in best:
		var id := String(s["id"])
		var family := "attack" if id in attack else ("defence" if id in defence else "")
		if known.has(id) and float(s["share"]) >= float(tuning["situation_good"]) and family not in good_groups:
			good.append(String(known[id]["good"]))
	for s: Dictionary in situation_list:
		var id := String(s["id"])
		var family := "attack" if id in attack else ("defence" if id in defence else "")
		if known.has(id) and float(s["share"]) < float(tuning["situation_weak"]) and family not in weak_groups:
			weak.append(String(known[id]["weak"]))
	if good.is_empty():
		for axis in strengths(averages):
			good.append(GameData.text("parent.phrases.axes.%s.good" % axis))
	if weak.is_empty():
		for axis in weaknesses(averages):
			weak.append(GameData.text("parent.phrases.axes.%s.weak" % axis))
	# Nothing really weak: still name what is behind (not yet good), as long as
	# it is not already named as a strength.
	if weak.is_empty():
		var behind := _group(situation_list, false, float(tuning["situation_good"]))
		for family in behind:
			if family not in good_groups:
				weak.append(GameData.text("parent.phrases.groups.%s.weak" % family))
		if weak.is_empty() and not situation_list.is_empty():
			var worst: Dictionary = situation_list[0]
			var id := String(worst["id"])
			var phrase: Dictionary = known.get(id, {})
			if float(worst["share"]) < float(tuning["situation_good"]) and not phrase.is_empty() \
					and String(phrase["good"]) not in good:
				weak.append(String(phrase["weak"]))
	return {"good": good.slice(0, 2), "weak": weak.slice(0, 2)}


static func _join(items: Array) -> String:
	if items.size() <= 1:
		return "" if items.is_empty() else String(items[0])
	return GameData.text("parent.report.and") % [String(items[0]), String(items[1])]


## Everything the parent area shows, from the saved matches:
## {lines (the automatic summary), axes, strengths, weaknesses, situations,
## reactions, weeks, heat, points, zones, bad_zones, codes, enough}.
func build(matches: Array, length: float, width: float) -> Dictionary:
	var averages := axes(matches)
	var situation_list := situations(matches)
	var react := reactions(matches)
	var week_list := weeks(matches)
	var points := error_points(matches)
	var zone_list := zones(points, length, width)
	var worst := bad_zones(zone_list)
	var codes := error_codes(points)
	var enough := matches.size() >= int(tuning["min_matches"])
	var lines: Array[String] = []
	if not enough:
		lines.append(GameData.text("parent.report.not_enough") % int(tuning["min_matches"]))
	else:
		var phrases := _phrases(situation_list, averages)
		var good: Array = phrases["good"]
		var weak: Array = phrases["weak"]
		if not good.is_empty() and not weak.is_empty():
			lines.append(GameData.text("parent.report.good_and_weak") % [_join(good), _join(weak)])
		elif not good.is_empty():
			lines.append(GameData.text("parent.report.good_only") % _join(good))
		elif not weak.is_empty():
			lines.append(GameData.text("parent.report.weak_only") % _join(weak))
		else:
			lines.append(GameData.text("parent.report.neither"))
		for kind: String in ["defence", "attack"]:
			var pair: Array = react[kind]
			if int(pair[0]) >= int(tuning["reaction_min_transitions"]):
				var on_time := float(pair[1]) / float(pair[0]) >= float(tuning["reaction_on_time_share"])
				lines.append(GameData.text("parent.report.reaction_%s_%s" % [kind, "ok" if on_time else "late"]) % [int(pair[1]), int(pair[0])])
		if not worst.is_empty():
			lines.append(GameData.text("parent.report.zone") % zone_name(int(worst[0]["col"]), int(worst[0]["row"])))
		for kind: String in ["position", "decision"]:
			var list: Array = codes[kind]
			if not list.is_empty() and int(list[0][1]) >= 2:
				lines.append(GameData.text("parent.report.code_%s" % kind) % [
					GameData.text("coach.issues.%s.short" % list[0][0]), int(list[0][1])])
		var scored: Array = week_list.filter(func(w: Dictionary) -> bool: return int(w["overall"]) >= 0)
		if scored.size() >= int(tuning["trend_min_points"]):
			var first := int(scored[0]["overall"])
			var last := int(scored[-1]["overall"])
			var change := int(tuning["trend_change"])
			if last - first >= change:
				lines.append(GameData.text("parent.report.trend_up") % [first, last, scored.size()])
			elif first - last >= change:
				lines.append(GameData.text("parent.report.trend_down") % [first, last, scored.size()])
			else:
				lines.append(GameData.text("parent.report.trend_flat") % last)
		var replays := 0
		var fixed := 0
		for entry: Dictionary in matches:
			replays += int(entry.get("coach", {}).get("replays", 0))
			fixed += int(entry.get("coach", {}).get("replays_fixed", 0))
		if replays > 0:
			lines.append(GameData.text("parent.report.replays") % [replays, fixed])
	return {"lines": lines, "axes": averages, "strengths": strengths(averages),
		"weaknesses": weaknesses(averages), "situations": situation_list, "reactions": react,
		"weeks": week_list, "heat": heat(matches), "points": points, "zones": zone_list,
		"bad_zones": worst, "codes": codes, "enough": enough}


## "au milieu du terrain, côté gauche".
func zone_name(col: int, row: int) -> String:
	var cols: Array = GameData.texts("parent.zones.cols")
	var rows: Array = GameData.texts("parent.zones.rows")
	var c := clampi(int(round(float(col) * (cols.size() - 1) / maxf(1.0, float(tuning["zone_cols"]) - 1.0))), 0, cols.size() - 1)
	var r := clampi(int(round(float(row) * (rows.size() - 1) / maxf(1.0, float(tuning["zone_rows"]) - 1.0))), 0, rows.size() - 1)
	return GameData.text("parent.zones.name") % [String(cols[c]), String(rows[r])]
