extends RefCounted

## Presentation only. All motion uses the simulation delta, never the game's random stream.
const WEATHER := preload("res://assets/weather/nile_weather.png")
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
			# Paint the shore under roads, buildings and fog. Never change walkable tiles.
			for dir: Vector2i in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
				var land := c + dir
				if not sim.grid.is_in_bounds(land) or sim.grid.is_water(land): continue
				var normal := Vector2(dir)
				var tangent := normal.orthogonal()
				var edge := center + normal*tile*0.5
				if flood+rise > 0.02:
					_halo(canvas,edge-normal*9,Vector2.ONE*tile*2.15,Color(0.13,0.77,0.87,minf(0.48,flood*0.35+rise*0.10)))
				if dry > 0.02:
					_halo(canvas,edge+normal*10,Vector2.ONE*tile*1.9,Color(1.0,0.76,0.37,0.35*dry))
				if fertile < 0.02: continue
				_halo(canvas,edge+normal*tile*0.42,Vector2.ONE*tile*2.5,Color(0.43,0.65,0.13,0.54*fertile))
				if sim.grid.has_building(land) or sim.grid.has_road(land): continue
				for j in 3:
					var root := edge+normal*(10+((h >> (j*3)) & 15))+tangent*float(((h >> (j*5)) & 31)-16)
					var sway := sin(clock*1.8+j+float(h & 31))*1.6
					for leaf in range(-1,2):
						var tip := root + Vector2(leaf*4.6+sway,-9+absf(float(leaf))*3)
						canvas.draw_line(root,tip,Color(0.24,0.46,0.11,0.9*fertile),2.3,true)
						canvas.draw_line(root+Vector2(1,0),tip,Color(0.77,0.89,0.28,0.72*fertile),1.0,true)
			if h % 3 != 0 or strength < 0.015: continue
			var phase := fposmod(clock*0.46 + float(h & 255)*0.007, 1.0)
			var k := strength * sin(PI*phase)
			var p := center + Vector2(((h >> 8) & 15)-7.5, 10.0 - phase*20.0 + ((h >> 13) & 15)-7.5)
			_halo(canvas,p,Vector2(96,62),Color(0.18,0.92,1.0,0.23*k))
			_weather_sprite(canvas,Sprite.FOAM,p, tile*(0.66 + (h & 7)*0.046),k*0.79,0.12*sin(float(h & 31)))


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
		canvas.draw_rect(view, Color(0.73,0.38,0.11,0.23*storm))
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
		if storm + dry > 0.01:
			var billow := i % 3 == 0 and storm > 0.01
			var width := 365.0 + 365.0*v
			var alpha := storm*(0.25+0.30*gust) if billow else storm*(0.34+0.32*gust)+dry*0.18*gust
			_weather_sprite(canvas,Sprite.BILLOW if billow else Sprite.SAND,p,width,alpha,angle)
		if i < 14 and wind > 0.01:
			var leaf := Sprite.REEDS if i % 2 == 0 else Sprite.LEAVES
			var span := view.size + Vector2(350,180)
			var breeze := view.position - Vector2(175,90) + Vector2(
				fposmod(u*span.x + drift*(0.95+0.25*v) - view.position.x,span.x),
				fposmod((i+0.5)*span.y/14.0 - view.position.y + 21*sin(clock+i),span.y))
			_weather_sprite(canvas,leaf,breeze,188+112*u,wind*(0.52+0.42*gust),angle)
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
		for j in 6:
			var t := fposmod(clock*0.42+j*0.167+b.id*0.17,1)
			var p := pos+Vector2(38*sin(j*4.1+t*2),14-78*t)
			var fade := alpha*sin(PI*t)
			if trade:
				canvas.draw_circle(p,4.6,Color(0.56,0.28,0.05,fade))
				canvas.draw_circle(p,3.5,Color(GOLD,fade))
				canvas.draw_line(p+Vector2(0,-2),p+Vector2(0,2),Color(1,1,0.79,fade),1.5)
			else:
				_spark(canvas,p,3.8,Color(col,fade))
		count += 1
		if count >= 24: break
