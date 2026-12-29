extends Node

const PATH := "res://assets/audio/sfx/world/%s.mp3"
const GAINS := preload("res://scripts/view/world_audio_gains.gd").DB
const ALERTS := {
	BuildingInstance.StatusFlag.NO_ROAD: "alert_blocked",
	BuildingInstance.StatusFlag.NO_ROUTE_TARGET: "alert_blocked",
	BuildingInstance.StatusFlag.MISSING_INPUTS: "alert_stock",
	BuildingInstance.StatusFlag.AWAITING_MATERIALS: "alert_stock",
	BuildingInstance.StatusFlag.OUTPUT_FULL: "alert_full",
}

var sim: SimulationEngine
var actor: PlayerController
var camera: Camera2D
var clips := {}
var cooldown := {}
var loops := {}
var targets := {}
var previous_position: Vector2
var distance := 0.0
var refresh := 0.0
var pocket: int
var routes: int
var workers := {}
var surveys := {}
var pending_alert := ""
var last_alert := ""
var stable_time := 0.0
var milestone := 0
var voices := 0
var paused := false

func bind(engine: SimulationEngine, player: PlayerController, cam: Camera2D) -> void:
	sim = engine
	actor = player
	camera = cam
	previous_position = actor.global_position
	pocket = actor.get_total_count()
	routes = sim.logistics_routes.size()
	actor.gathered.connect(_gather)
	actor.gathering_cancelled.connect(func(): play("gather_cancel"))
	actor.pocket_inventory_changed.connect(_inventory)
	sim.building_placed.connect(func(_b): play("build_place"))
	sim.building_constructed.connect(func(_b): play("build_done"))
	sim.building_upgraded.connect(func(_b): play("build_upgrade"))
	sim.building_removed.connect(func(_id, _pos): play("remove_building", -9, 140))
	sim.road_changed.connect(func(cell, placed):
		play("road_" + str(sim.grid.get_road_type(cell)) if placed else "remove_road", -10, 140, "road"))
	sim.decor_cleared.connect(func(_cell, kind, _pos):
		play("clear_" + ("rock" if kind == &"dune_boulder" else str(kind)), -9, 180, "decor"))
	sim.resource_delivered.connect(_delivery)
	sim.tech_unlocked.connect(func(_id, _label): play("tech_unlocked", -5))
	sim.research_started.connect(func(_id): play("research_start", -7, 300))
	sim.research_pause_changed.connect(func(is_paused): play("research_pause" if is_paused else "research_start", -9, 300))
	sim.sector_discovered.connect(func(_cell, _label, deposits):
		play("sector_found" if deposits.is_empty() else "deposit_found", -8, 2000, "discovery"))
	sim.poi_discovered.connect(func(_pid, _pos): play("poi_discovered", -6, 1500, "poi_disc"))
	sim.poi_excavated.connect(func(_pid, _pos): play("poi_excavated", -5, 250, "poi_exc"))
	sim.nile_crossed.connect(func(_pos, _bank): play("nile_crossing", -6, 400, "nile_cross"))
	sim.boat_launched.connect(func(_pos): play("boat_launch", -6, 300))
	sim.bandit_raid_alert.connect(func(_title, _pos): play("bandit_horn", -5, 2500, "threat"))
	sim.achievement_unlocked.connect(func(_id, _t, _d): play("achievement_unlock", -4, 500))
	sim.deposit_tile_depleted.connect(func(_cell, _item, _pos): play("deposit_empty", -12, 4000))
	sim.monument_tier_reached.connect(func(_tier, _label, _pos): _priority(1))
	sim.monument_upgraded.connect(func(_b): _priority(2))
	sim.victory_achieved.connect(func(_summary): _priority(3))

func _priority(rank: int) -> void:
	if milestone == 0:
		_flush.call_deferred()
	milestone = maxi(rank, milestone)

func _flush() -> void:
	play(["", "monument_tier", "monument_upgrade", "victory"][milestone], -4)
	milestone = 0

func _voice(cue: String, repeat: bool) -> AudioStreamPlayer:
	if not clips.has(cue):
		if not GAINS.has(cue) or not ResourceLoader.exists(PATH % cue):
			return null
		var clip := load(PATH % cue) as AudioStreamMP3
		clip.loop = repeat
		clips[cue] = clip
	var voice := AudioStreamPlayer.new()
	voice.stream = clips[cue]
	voice.bus = &"SFX"
	add_child(voice)
	return voice

func play(cue: String, db := -9.0, delay := 300, group := "") -> void:
	var now := Time.get_ticks_msec()
	var key := cue if group.is_empty() else group
	if now < cooldown.get(key, 0) or (voices >= 7 and db < -5):
		return
	var voice := _voice(cue, false)
	if voice == null:
		return
	cooldown[key] = now + delay
	voices += 1
	voice.volume_db = db + GAINS[cue]
	if cue.begins_with("step_") or group == "road":
		voice.pitch_scale = randf_range(0.96, 1.04)
	voice.finished.connect(func():
		voices -= 1
		voice.queue_free())
	voice.play()

func _inventory(_items: Dictionary, _capacity: int) -> void:
	var count := actor.get_total_count()
	if count != pocket:
		play("pocket_in" if count > pocket else "pocket_out", -16)
	pocket = count

func _gather(item: StringName) -> void:
	var material: String = {"water":"water", "clay":"clay", "papyrus_reed":"reed", "limestone":"stone"}.get(str(item), "ore")
	play("gather_" + material)

func _near(pos: Vector2) -> float:
	var offset := (pos - camera.get_screen_center_position()) * camera.zoom
	var edge := offset.abs() / (get_viewport().get_visible_rect().size * 0.5)
	return clampf(1.0 - maxf(edge.x, edge.y), 0.0, 1.0)

func _delivery(item: StringName, pos: Vector2, category: int) -> void:
	var level := _near(pos)
	if level <= 0 or paused:
		return
	var cue := "cargo_drop"
	match str(item):
		"water", "jar", "pottery": cue = "cargo_jars"
		"limestone", "cut_stone", "brick", "polished_stone": cue = "cargo_blocks"
		"copper_ingot", "bronze_ingot", "gold_bar", "copper_tools", "bronze_tools": cue = "cargo_metal"
		"wheat", "barley", "flour": cue = "cargo_grain"
		"raw_wood", "beams", "carpentry_parts", "planks": cue = "cargo_wood"
		"papyrus_scroll", "linen_cloth", "science_manuscript", "tech_treatise": cue = "cargo_scrolls"
	if category == BuildingData.Category.MONUMENT:
		cue = "monument_delivery"
	play(cue, -13 + linear_to_db(level), 700, "delivery")

func update_world(delta: float, stopped: bool) -> void:
	paused = stopped
	var moved := previous_position.distance_to(actor.global_position)
	previous_position = actor.global_position
	if not paused and moved > 0 and moved < 100 and _near(previous_position) > 0:
		distance += moved
		if distance >= 68:
			distance = fmod(distance, 68)
			var road := sim.grid.get_road_type(sim.grid.world_to_cell(previous_position))
			play("step_" + ("sand" if road == &"" else str(road)), -13, 150)
			play("player_cloth", -24, 2800)
	refresh -= delta
	if paused:
		targets.clear()
		refresh = 0
	elif refresh <= 0:
		_scan()
		refresh = 0.25
	for cue in loops.keys():
		var voice: AudioStreamPlayer = loops[cue]
		var gain := move_toward(voice.get_meta("level", 0.0), targets.get(cue, 0.0), delta / 0.4)
		if gain <= 0:
			voice.queue_free()
			loops.erase(cue)
		else:
			voice.set_meta("level", gain)
			voice.volume_db = linear_to_db(gain) - 18 + GAINS[cue]

func _scan() -> void:
	var nearby := {}
	var alert := ""
	var active_surveys := {}
	for b: BuildingInstance in sim.buildings.values():
		if b.is_paused:
			continue
		if alert.is_empty():
			alert = ALERTS.get(b.status_flag, "")
		if b.data.category == BuildingData.Category.EXPLORATION:
			if not b.is_under_construction and not b.survey_completed and b.survey_target_sector != Vector2i(-1, -1):
				active_surveys[b.id] = true
				if not surveys.has(b.id) and _near(b.get_world_center()) > 0:
					play("survey_obelisk")
			continue
		var level := _near(b.get_world_center())
		if level <= 0:
			continue
		var cue := str(b.data.id)
		if b.is_under_construction or b.is_upgrading:
			continue
		match b.data.category:
			BuildingData.Category.HOUSING:
				if not b.road_connected: continue
			BuildingData.Category.MONUMENT:
				if b.is_monument_complete() or b.delivered_items.is_empty(): continue
			BuildingData.Category.STORAGE:
				if b.throughput_events.is_empty() or sim.sim_time - b.throughput_events.back() > 5: continue
			_:
				if not b.is_working: continue
		nearby[cue] = maxf(nearby.get(cue, 0.0), level)
	surveys = active_surveys
	if sim.get_total_worker_demand() > sim.get_total_population() or (sim.citizen_needs != null and sim.citizen_needs.productivity_penalty > 0.001):
		alert = "alert_people"
	_alert(alert)
	var count := sim.logistics_routes.size()
	if count != routes:
		play("route_link" if count > routes else "route_unlink")
	routes = count
	var current := {}
	for w: WorkerAgent in sim.workers.values():
		current[w.id] = w.state
		var level := _near(w.world_pos)
		if level <= 0: continue
		if w.state == WorkerAgent.State.BUILDING:
			play("build_work", -18, 1800)
		if w.state == WorkerAgent.State.LOADING and not workers.has(w.id):
			play("cargo_load", -19, 1100)
		if w.transport_type == WorkerAgent.TransportType.CART:
			if w.state in [WorkerAgent.State.TO_TARGET, WorkerAgent.State.RETURNING]:
				nearby["cart_roll"] = maxf(nearby.get("cart_roll", 0.0), level)
			elif workers.get(w.id) == WorkerAgent.State.TO_TARGET:
				play("cart_stop", -17, 1000)
	workers = current
	targets.clear()
	var zoom_gain := clampf((camera.zoom.x - 0.45) / 0.55, 0.0, 1.0)
	if zoom_gain <= 0: return
	var cues := nearby.keys()
	cues.sort_custom(func(a, b): return nearby[a] > nearby[b])
	for cue in cues:
		if targets.size() >= 3: break
		if not loops.has(cue):
			var voice := _voice(cue, true)
			if voice == null: continue
			loops[cue] = voice
			voice.volume_db = -80
			voice.play()
		targets[cue] = nearby[cue] * zoom_gain

func _alert(cue: String) -> void:
	if cue != pending_alert:
		pending_alert = cue
		stable_time = 0
		return
	stable_time += 0.25
	if stable_time < 3 or last_alert == cue:
		return
	last_alert = cue
	var settings := get_node_or_null("/root/SettingsManager")
	if settings != null and settings.audio_alerts:
		play("alert_clear" if cue.is_empty() else cue, -12, 7000, "alerts")

