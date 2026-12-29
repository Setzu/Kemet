extends RefCounted

## Presentation only. All motion uses the simulation delta, never the game's random stream.
const WEATHER := preload("res://assets/weather/nile_weather.png")
const CARAVAN_COIN := preload("res://assets/vfx/caravan_coin.png")
const WHEAT := preload("res://assets/icons/resources/wheat.png")
const SPROUT := preload("res://assets/vfx/fertile_sprout.png")
const SANDSTORM_VEIL := preload("res://assets/vfx/sandstorm_veil.png")
const FAVORABLE_WIND_VEIL := preload("res://assets/vfx/favorable_wind_veil.png")
enum Sprite { REEDS, LEAVES, SAND, BILLOW, FOAM, CHAFF }
const Env := preload("res://scripts/core/systems/environment_system.gd")
const Season := Env.Season
const Event := Env.EventKind
const LIGHT := [
	Color(0.35, 0.88, 0.91, 0.046), Color(0.17, 0.56, 0.83, 0.105),
	Color(0.70, 0.88, 0.34, 0.06), Color(1.0, 0.55, 0.15, 0.10)
]
const GOLD := Color("ffcb58")
const JADE := Color("67ffe3")
var seasons := PackedFloat32Array([0, 0, 0, 0])
var events := PackedFloat32Array([0, 0, 0, 0, 0])
var clock := 0.0
var drift := 0.0
var pulses: Array[Dictionary] = []
var glow := GradientTexture2D.new()


func _init() -> void:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.32, 0.7, 1.0])
	gradient.colors = PackedColorArray([Color.WHITE, Color(1,1,1,0.64), Color(1,1,1,0.13), Color(1,1,1,0)])
	glow.gradient = gradient
	glow.width = 128
	glow.height = 128
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.5)
	glow.fill_to = Vector2(1, 0.5)


func reset(env: Env) -> void:
	pulses.clear()
	clock = 0.0
	drift = 0.0
	seasons.fill(0.0)
	events.fill(0.0)
	seasons[env.current_season] = 1.0
	events[env.active_event] = 1.0


func advance(env: Env, dt: float) -> void:
	if dt <= 0.0: return
	clock += dt
	for i in seasons.size():
		seasons[i] = lerpf(seasons[i], float(i == env.current_season), 1.0 - exp(-dt * 0.8))
	for i in events.size():
		events[i] = lerpf(events[i], float(i == env.active_event), 1.0 - exp(-dt * 1.6))
	drift += dt * (16.0 + 145.0 * events[Event.SANDSTORM] + 58.0 * events[Event.FAVORABLE_WINDS])
	for i in range(pulses.size()-1, -1, -1):
		if clock - pulses[i].start > 2.2:
			pulses.remove_at(i)


func celebrate(pos: Vector2, color: Color, radius: float) -> void:
	if pulses.size() >= 12: pulses.pop_front()
	pulses.append({"pos": pos, "color": color, "radius": radius, "start": clock})


func _halo(canvas: CanvasItem, pos: Vector2, size: Vector2, tint: Color) -> void:
	canvas.draw_texture_rect(glow, Rect2(pos-size*0.5, size), false, tint)


func _spark(canvas: CanvasItem, p: Vector2, r: float, col: Color) -> void:
	_halo(canvas, p, Vector2.ONE*r*5.0, Color(col, col.a*0.45))
	canvas.draw_line(p-Vector2(r,0), p+Vector2(r,0), col, 1.45, true)
	canvas.draw_line(p-Vector2(0,r*1.35), p+Vector2(0,r*1.35), col, 1.55, true)
	canvas.draw_circle(p, 1.15, Color(Color.WHITE,col.a))


# Two columns, three rows. Keep a narrow transparent gutter for texture filtering.
func _weather_sprite(canvas: CanvasItem, sprite: Sprite, center: Vector2, width: float, opacity: float, angle := 0.0) -> void:
	if opacity < 0.012: return
	var cell := WEATHER.get_size() / Vector2(2,3)
	var region := Rect2(Vector2(sprite % 2, floori(sprite / 2.0)) * cell,cell).grow(-3)
	var size := region.size * (width / region.size.x)
	canvas.draw_set_transform(center,angle)
	canvas.draw_texture_rect_region(WEATHER,Rect2(-size*0.5,size),region,Color(1,1,1,opacity))
	canvas.draw_set_transform(Vector2.ZERO)


# Ripples stay anchored to visible water cells while the camera scrolls.
func river(canvas: CanvasItem, sim: SimulationEngine, bounds: Rect2i) -> void:
	var flood := seasons[Season.FLOOD] * clampf(sim.environment.flood_severity, 0.5, 1.5)
	var rise := seasons[Season.RISING]
	var wind := events[Event.FAVORABLE_WINDS]
	var strength := minf(1.0, flood + 0.52*rise + wind)
	var fertile := seasons[Season.RECEDING]
	var dry := seasons[Season.DRY]
	var tile := float(WorldGrid.TILE_SIZE)
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var c := Vector2i(x,y)
			var h := hash(c)
			if not sim.grid.is_water(c): continue
			if sim.sector_manager != null and not sim.sector_manager.is_cell_discovered(c): continue
			var center := sim.grid.cell_to_world_center(c)
			# Paint permanent fertile Nile riverbanks ("Kemet — La Terre Noire") under roads, buildings and fog.
			for dir: Vector2i in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
				var land := c + dir
				if not sim.grid.is_in_bounds(land) or sim.grid.is_water(land): continue
				var normal := Vector2(dir)
				var tangent := normal.orthogonal()
				var edge := center + normal*tile*0.5
				# Permanent moist dark silt rim + warm olive-green fertile valley transition!
				_halo(canvas, edge + normal * 5.0, Vector2.ONE * tile * 1.45, Color(0.28, 0.22, 0.12, 0.30))
				var bank_green := clampf(0.26 + 0.36 * fertile - 0.10 * dry, 0.14, 0.62)
				_halo(canvas, edge + normal * tile * 0.36, Vector2.ONE * tile * 2.35, Color(0.38, 0.56, 0.16, bank_green))
				if flood+rise > 0.02:
					_halo(canvas,edge-normal*9,Vector2.ONE*tile*2.15,Color(0.13,0.72,0.78,minf(0.42,flood*0.30+rise*0.09)))
				if dry > 0.02:
					_halo(canvas,edge+normal*10,Vector2.ONE*tile*1.85,Color(0.96,0.74,0.36,0.24*dry))
				if sim.grid.has_building(land) or sim.grid.has_road(land): continue
				# Delicate permanent riverbank grass/reeds (lusher during fertile receding season).
				var tuft_cnt := 3 if fertile > 0.25 else (1 if (h & 3) == 0 else 0)
				var tuft_a := clampf(0.55 + 0.40 * fertile - 0.25 * dry, 0.28, 0.92)
				for j in tuft_cnt:
					var root := edge+normal*(10+((h >> (j*3)) & 15))+tangent*float(((h >> (j*5)) & 31)-16)
					var sway := sin(clock*1.8+j+float(h & 31))*1.6
					for leaf in range(-1,2):
						var tip := root + Vector2(leaf*4.6+sway,-9+absf(float(leaf))*3)
						canvas.draw_line(root,tip,Color(0.24,0.46,0.11,tuft_a),2.2,true)
						canvas.draw_line(root+Vector2(1,0),tip,Color(0.72,0.84,0.28,tuft_a*0.78),1.0,true)
			# Graceful longitudinal Nile current ribbons flowing south-to-north (no ocean foam!).
			if h % 2 != 0: continue
			var flow_speed := 0.28 + 0.22 * strength
			var phase := fposmod(clock * flow_speed + float(h & 255) * 0.007, 1.0)
			var k := (0.28 + 0.46 * strength) * sin(PI * phase)
			var ox := float(((h >> 8) & 31) - 16)
			var oy := 22.0 - phase * 44.0
			var p0 := center + Vector2(ox, oy + 12.0)
			var p1 := center + Vector2(ox + sin(clock * 1.4 + float(h & 31)) * 2.8, oy)
			var p2 := center + Vector2(ox + sin(clock * 1.4 + float(h & 31) + 0.9) * 2.4, oy - 13.0)
			var col_cur := Color(0.56, 0.92, 0.84, 0.34 * k)
			canvas.draw_line(p0, p1, col_cur, 1.8, true)
			canvas.draw_line(p1, p2, Color(0.84, 0.98, 0.88, 0.24 * k), 1.3, true)


func atmosphere(canvas: CanvasItem, sim: SimulationEngine, bounds: Rect2i) -> void:
	var view := canvas.get_canvas_transform().affine_inverse() * canvas.get_viewport_rect()
	var storm := events[Event.SANDSTORM]
	var wind := events[Event.FAVORABLE_WINDS]
	var dry := seasons[Season.DRY]
	var green := seasons[Season.RECEDING]
	var harvest := events[Event.BUMPER_HARVEST]
	var caravan := events[Event.MERCHANT_CARAVAN]
	for i in seasons.size():
		if seasons[i] > 0.01:
			canvas.draw_rect(view, Color(LIGHT[i], LIGHT[i].a*seasons[i]))
	if storm > 0.01:
		_draw_sandstorm(canvas, view, storm)
	if wind > 0.01:
		_draw_favorable_winds(canvas, view, wind)
	var size := view.size + Vector2(800,400)
	# Wrap at the padded edges, well outside the viewport.
	for i in 34:
		var u := fposmod(0.618034*i+0.12,1.0)
		var v := fposmod(0.414214*i+0.23,1.0)
		var p := view.position - Vector2(400,200) + Vector2(
			fposmod(u*size.x + drift*(0.8+0.9*v) - view.position.x, size.x),
			fposmod(v*size.y - view.position.y + 15.0*sin(clock*0.65+i), size.y))
		var gust := 0.5 + 0.5*sin(clock*(0.8+u*0.4)+i*2.7)
		var angle := -0.07 + 0.12*sin(i*1.65 + clock*0.39)
		if dry > 0.01 and storm < 0.35:
			var dry_fade := clampf(1.0 - storm * 2.8, 0.0, 1.0)
			var width := 365.0 + 365.0*v
			_weather_sprite(canvas, Sprite.SAND, p, width, dry * 0.14 * gust * dry_fade, angle)
		if i >= 14 and green + harvest > 0.01:
			_weather_sprite(canvas,Sprite.CHAFF,p,115+94*u, minf(1,0.55*green+harvest)*gust,angle)
	if green + harvest + caravan > 0.02:
		_draw_bonuses(canvas,sim,bounds,green,harvest,caravan)
	for pulse in pulses:
		var pos: Vector2 = pulse.pos
		if not view.grow(180).has_point(pos): continue
		if sim.sector_manager != null and not sim.sector_manager.is_cell_discovered(sim.grid.world_to_cell(pos)): continue
		var t := clampf((clock-pulse.start)/2.2,0,1)
		var radius := float(pulse.radius)*(1.0-pow(1.0-t,3.0))
		var color: Color = pulse.color
		canvas.draw_arc(pos,radius+2.5,0,TAU,64,Color(0.37,0.18,0.03,0.43*(1-t)),2.0,true)
		_halo(canvas,pos,Vector2.ONE*radius*2.7,Color(color,0.36*(1-t)))
		canvas.draw_arc(pos,radius,0,TAU,64,Color(color,0.94*(1-t)),3.2,true)
		for j in 12:
			var ray := Vector2.RIGHT.rotated(TAU*j/12.0+0.28*t)
			_spark(canvas,pos+ray*radius-Vector2(0,25*t),5+3*sin(PI*t),Color(color.lightened(0.64),1-t))


func _draw_sandstorm(canvas: CanvasItem, view: Rect2, storm: float) -> void:
	# Soft luminous golden-amber atmospheric veil — preserves full map readability.
	canvas.draw_rect(view, Color(0.87, 0.64, 0.29, 0.11 * storm))

	# Layer 1: Distant slow sunlit sand veil, seamlessly tiled in world space.
	var tile1 := 1024.0
	var ox1 := fposmod(drift * 1.45, tile1)
	var oy1 := fposmod(drift * 0.34, tile1)
	var sx1 := floorf((view.position.x - ox1) / tile1) * tile1 + ox1
	var sy1 := floorf((view.position.y - oy1) / tile1) * tile1 + oy1
	var tint1 := Color(1.0, 0.90, 0.72, storm * (0.44 + 0.12 * sin(clock * 0.95)))
	var y1 := sy1
	while y1 < view.end.y:
		var x1 := sx1
		while x1 < view.end.x:
			canvas.draw_texture_rect(SANDSTORM_VEIL, Rect2(x1, y1, tile1, tile1), false, tint1)
			x1 += tile1
		y1 += tile1

	# Layer 2: Faster closer gusts at a different scale and phase for rich 2D parallax depth.
	var tile2 := 720.0
	var ox2 := fposmod(drift * 2.85 + 290.0, tile2)
	var oy2 := fposmod(drift * 0.68 + 140.0, tile2)
	var sx2 := floorf((view.position.x - ox2) / tile2) * tile2 + ox2
	var sy2 := floorf((view.position.y - oy2) / tile2) * tile2 + oy2
	var gust_wave := 0.5 + 0.5 * sin(clock * 1.85 + sin(clock * 0.63) * 1.4)
	var tint2 := Color(1.0, 0.85, 0.58, storm * (0.28 + 0.26 * gust_wave))
	var y2 := sy2
	while y2 < view.end.y:
		var x2 := sx2
		while x2 < view.end.x:
			canvas.draw_texture_rect(SANDSTORM_VEIL, Rect2(x2, y2, tile2, tile2), false, tint2)
			x2 += tile2
		y2 += tile2

	# Layer 3: Crisp wind-whipped sunlit sand grain streaks for high-speed kinetic feel.
	var span := view.size + Vector2(160.0, 160.0)
	var dir := Vector2(1.0, 0.24).normalized()
	for i in 36:
		var u := fposmod(0.618034 * i + 0.07, 1.0)
		var v := fposmod(0.381966 * i + 0.19, 1.0)
		var speed := 3.6 + 2.4 * v
		var px := view.position.x - 80.0 + fposmod(u * span.x + drift * speed - view.position.x, span.x)
		var py := view.position.y - 80.0 + fposmod(v * span.y + drift * speed * 0.24 - view.position.y + 8.0 * sin(clock * 2.4 + i), span.y)
		var seg_len := 16.0 + 24.0 * v
		var pulse := 0.35 + 0.65 * (0.5 + 0.5 * sin(clock * 3.1 + i * 1.7))
		var col := Color(1.0, 0.93, 0.74, storm * 0.52 * pulse)
		canvas.draw_line(Vector2(px, py), Vector2(px, py) + dir * seg_len, col, 1.3 + 0.6 * v, true)


func _draw_favorable_winds(canvas: CanvasItem, view: Rect2, wind: float) -> void:
	# Subtle fresh sunlit turquoise-pearl atmospheric breeze — preserves full map clarity.
	canvas.draw_rect(view, Color(0.76, 0.96, 0.94, 0.042 * wind))

	# Layer 1: Wide airy trade-wind veil scrolling smoothly bottom-left -> top-right.
	var tile1 := 1024.0
	var ox1 := fposmod(drift * 1.15, tile1)
	var oy1 := fposmod(-drift * 0.42, tile1)
	var sx1 := floorf((view.position.x - ox1) / tile1) * tile1 + ox1
	var sy1 := floorf((view.position.y - oy1) / tile1) * tile1 + oy1
	var tint1 := Color(0.95, 1.0, 0.98, wind * (0.42 + 0.10 * sin(clock * 0.85)))
	var y1 := sy1
	while y1 < view.end.y:
		var x1 := sx1
		while x1 < view.end.x:
			canvas.draw_texture_rect(FAVORABLE_WIND_VEIL, Rect2(x1, y1, tile1, tile1), false, tint1)
			x1 += tile1
		y1 += tile1

	# Layer 2: Closer, faster parallax ribbons at a distinct scale and gentle breathing pulse.
	var tile2 := 760.0
	var ox2 := fposmod(drift * 2.05 + 310.0, tile2)
	var oy2 := fposmod(-drift * 0.76 + 180.0, tile2)
	var sx2 := floorf((view.position.x - ox2) / tile2) * tile2 + ox2
	var sy2 := floorf((view.position.y - oy2) / tile2) * tile2 + oy2
	var breeze_wave := 0.5 + 0.5 * sin(clock * 1.35 + sin(clock * 0.48) * 1.1)
	var tint2 := Color(1.0, 0.98, 0.88, wind * (0.24 + 0.20 * breeze_wave))
	var y2 := sy2
	while y2 < view.end.y:
		var x2 := sx2
		while x2 < view.end.x:
			canvas.draw_texture_rect(FAVORABLE_WIND_VEIL, Rect2(x2, y2, tile2, tile2), false, tint2)
			x2 += tile2
		y2 += tile2

	# Layer 3: 22 fine shimmering pearl-gold breeze filaments gliding diagonally.
	var span := view.size + Vector2(180.0, 180.0)
	var dir := Vector2(1.0, -0.36).normalized()
	for i in 22:
		var u := fposmod(0.618034 * i + 0.11, 1.0)
		var v := fposmod(0.381966 * i + 0.27, 1.0)
		var speed := 2.4 + 1.8 * v
		var px := view.position.x - 90.0 + fposmod(u * span.x + drift * speed - view.position.x, span.x)
		var py := view.position.y - 90.0 + fposmod(v * span.y - drift * speed * 0.36 - view.position.y + 10.0 * sin(clock * 1.6 + i), span.y)
		var seg_len := 22.0 + 28.0 * v
		var pulse := 0.30 + 0.70 * (0.5 + 0.5 * sin(clock * 2.2 + i * 1.9))
		var col := Color(0.98, 0.99, 0.86, wind * 0.46 * pulse)
		canvas.draw_line(Vector2(px, py), Vector2(px, py) + dir * seg_len, col, 1.1 + 0.5 * v, true)


func _draw_bonuses(canvas: CanvasItem, sim: SimulationEngine, bounds: Rect2i, green: float, harvest: float, caravan: float) -> void:
	var count := 0
	for b: BuildingInstance in sim.buildings.values():
		if b.is_paused or b.is_under_construction or not bounds.has_point(b.origin): continue
		var crop := b.data.id in Env.AGRI_BUILDING_IDS
		var trade := b.data.id in [&"warehouse",&"royal_depot",&"trading_post"]
		var alpha := minf(1,green*0.48+harvest) if crop else (caravan if trade else 0.0)
		if alpha < 0.02: continue
		if sim.sector_manager != null and not sim.sector_manager.is_cell_discovered(b.origin): continue
		var pos := b.get_world_center()
		var col := GOLD if trade or harvest > 0.5 else Color("beff72")
		_halo(canvas,pos,Vector2(168,108),Color(col,alpha*0.26))
		var particles := 3
		for j in particles:
			var t := fposmod(clock*0.42+float(j)/particles+b.id*0.17,1)
			var p := pos+Vector2(38*sin(j*4.1+t*2),14-78*t)
			var fade := alpha*sin(PI*t)
			if trade:
				canvas.draw_texture_rect(CARAVAN_COIN, Rect2(p - Vector2(7, 7), Vector2(14, 14)), false, Color(1, 1, 1, fade))
			else:
				# A bumper harvest takes precedence over seasonal fertility.
				var icon_rect := Rect2(p - Vector2(9, 9), Vector2(18, 18))
				var pulse := sin(PI*t)
				if green > 0.01 and harvest < 1.0:
					canvas.draw_texture_rect(SPROUT, icon_rect, false, Color(1, 1, 1, green * 0.72 * (1.0 - harvest) * pulse))
				if harvest > 0.01:
					canvas.draw_texture_rect(WHEAT, icon_rect, false, Color(1, 1, 1, harvest * pulse))
		count += 1
		if count >= 24: break
