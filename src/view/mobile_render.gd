extends RefCounted
## Adapt the 3D buffer alone. Never infer GPU pressure from a slow display,
## a coach pause or one expensive frame. No GPU timestamps means native scale.
var settings: Dictionary = GameData.read("view_tuning.json").mobile_render
var level := 0
var _hold := 0.0
var _elapsed := 0.0
var _samples := 0
var _slow := 0
var _busy := 0
var _clear := 0
var _reduce := 0
var _recover := 0


func _reset_window() -> void:
	_elapsed = 0.0
	_samples = 0
	_slow = 0
	_busy = 0
	_clear = 0


func scale() -> float:
	return float(settings.scales[level])


func sample(delta: float, gpu_ms: float) -> bool:
	if delta <= 0.0 or delta > 0.15 or not is_finite(gpu_ms) or gpu_ms <= 0.0:
		_reset_window()
		_reduce = 0
		_recover = 0
		return false
	if _hold > 0.0:
		_hold -= delta
		return false
	_elapsed += delta
	_samples += 1
	_slow += int(delta * 1000.0 > float(settings.slow_frame_ms))
	_busy += int(gpu_ms > float(settings.busy_gpu_ms))
	_clear += int(gpu_ms < float(settings.recover_gpu_ms))
	if _elapsed < float(settings.window_seconds):
		return false
	var limit := float(settings.slow_fraction) * _samples
	_reduce = _reduce + 1 if _slow >= limit and _busy >= limit else 0
	_recover = _recover + 1 if _slow < limit and _clear >= 0.9 * _samples else 0
	_reset_window()
	var previous := level
	if _reduce >= int(settings.reduce_windows):
		level = mini(level + 1, settings.scales.size() - 1)
	elif _recover >= int(settings.recover_windows):
		level = maxi(level - 1, 0)
	if previous == level:
		return false
	_hold = float(settings.settle_seconds)
	_reduce = 0
	_recover = 0
	return true
