class_name NotificationManager
extends RefCounted

## Phase 12 — Intelligent Prioritized & Grouped Notification Center.
## - Ranks alerts by Severity (CRITICAL > WARNING > INFO).
## - Groups repetitive alerts by group_key (increments count instead of spamming).
## - Supports direct camera focus via world_pos and automatic clearing on resolution.

enum Severity {
	INFO = 0,
	WARNING = 1,
	CRITICAL = 2,
}

const MAX_ACTIVE_NOTIFICATIONS: int = 12

var active: Array[Dictionary] = [] # Ordered by severity desc, timestamp desc
var _next_id: int = 1


func reset() -> void:
	active.clear()
	_next_id = 1


func push(group_key: StringName, message_fr: String, severity: int = Severity.INFO, world_pos: Vector2 = Vector2.ZERO, sim_time: float = 0.0) -> int:
	# Group identical active keys instead of spamming duplicates
	for i in range(active.size()):
		var n: Dictionary = active[i]
		if n["group_key"] == group_key:
			n["count"] = int(n["count"]) + 1
			n["message_fr"] = message_fr
			n["severity"] = maxi(int(n["severity"]), severity)
			n["world_pos"] = world_pos
			n["timestamp"] = sim_time
			_sort_active()
			return int(n["id"])

	var nid := _next_id
	_next_id += 1
	active.append({
		"id": nid,
		"group_key": group_key,
		"message_fr": message_fr,
		"severity": clampi(severity, Severity.INFO, Severity.CRITICAL),
		"world_pos": world_pos,
		"count": 1,
		"timestamp": sim_time,
	})
	_sort_active()
	while active.size() > MAX_ACTIVE_NOTIFICATIONS:
		active.pop_back()
	return nid


func resolve_group(group_key: StringName) -> void:
	for i in range(active.size() - 1, -1, -1):
		if active[i]["group_key"] == group_key:
			active.remove_at(i)


func dismiss(notification_id: int) -> void:
	for i in range(active.size() - 1, -1, -1):
		if int(active[i]["id"]) == notification_id:
			active.remove_at(i)
			return


func _sort_active() -> void:
	active.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa := int(a["severity"])
		var sb := int(b["severity"])
		if sa != sb:
			return sa > sb
		return float(a["timestamp"]) > float(b["timestamp"])
	)
