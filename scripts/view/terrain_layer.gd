extends Node2D

const ROADS := {
	WorldGrid.ROAD_DIRT: preload("res://assets/tiles/road_dirt.png"),
	WorldGrid.ROAD_PAVED: preload("res://assets/tiles/road_paved.png"),
	WorldGrid.ROAD_ROYAL: preload("res://assets/tiles/road_royal.png"),
}
var _grid: WorldGrid
var _terrain_count := -1
var _network: RoadNetwork
var _visible_cells: Rect2i
var _surface := ShaderMaterial.new()


func _init() -> void:
	show_behind_parent = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_surface.shader = preload("res://scripts/view/terrain.gdshader")
	_surface.set_shader_parameter("sand", preload("res://assets/tiles/sand_tile.png"))
	_surface.set_shader_parameter("river", preload("res://assets/tiles/nile_water_tile.png"))
	_surface.set_shader_parameter("earth", ROADS[WorldGrid.ROAD_DIRT])
	var fertile_tex := AssetLibrary.get_tile_texture(&"fertile_silt_tile")
	if fertile_tex != null:
		_surface.set_shader_parameter("fertile", fertile_tex)
	var dune_tex := AssetLibrary.get_tile_texture(&"desert_dune_tile")
	if dune_tex != null:
		_surface.set_shader_parameter("dune", dune_tex)
	_surface.set_shader_parameter("tile_size", float(WorldGrid.TILE_SIZE))
	material = _surface


func refresh(sim: SimulationEngine, cells: Rect2i) -> void:
	if _grid != sim.grid or _terrain_count != sim.grid.terrain_tiles.size():
		_terrain_count = sim.grid.terrain_tiles.size()
		_grid = sim.grid
		# Pack water (R), fertile silt (G), shifting dunes (B), and mesa rock base (A) into one RGBA8 mask.
		var bounds := _grid.playable_bounds
		var mask := Image.create_empty(bounds.size.x, bounds.size.y, false, Image.FORMAT_RGBA8)
		for cell: Vector2i in _grid.terrain_tiles:
			if not bounds.has_point(cell):
				continue
			var t := _grid.get_terrain(cell)
			if t == WorldGrid.TERRAIN_WATER:
				mask.set_pixelv(cell - bounds.position, Color(1.0, 0.0, 0.0, 0.0))
			elif t == WorldGrid.TERRAIN_FERTILE:
				mask.set_pixelv(cell - bounds.position, Color(0.0, 1.0, 0.0, 0.0))
			elif t == WorldGrid.TERRAIN_DUNE:
				mask.set_pixelv(cell - bounds.position, Color(0.0, 0.0, 1.0, 0.0))
			elif t == WorldGrid.TERRAIN_ROCK:
				mask.set_pixelv(cell - bounds.position, Color(0.0, 0.0, 0.0, 1.0))
		_surface.set_shader_parameter("terrain_mask", ImageTexture.create_from_image(mask))
		_surface.set_shader_parameter("map_origin", _grid.get_world_pixel_rect().position)
	_network = sim.road_network
	_visible_cells = cells
	_surface.set_shader_parameter("flow_time", sim.sim_time)
	queue_redraw()


func _draw() -> void:
	if _grid == null:
		return
	draw_rect(_grid.get_world_pixel_rect().grow(768.0), Color.WHITE)
	for cell in _grid.get_roads_in_rect(_visible_cells):
		var kind: StringName = _grid.roads[cell]
		var links := _network.get_road_mask(cell) | _network.get_building_connection_mask(cell)
		var tier := 2 if kind == WorldGrid.ROAD_ROYAL else (1 if kind == WorldGrid.ROAD_PAVED else 0)
		# Pack the four NESW bits and surface type into the vertex alpha byte.
		var code := links + 16 * tier
		var rect := Rect2(_grid.cell_to_world_origin(cell), Vector2.ONE * WorldGrid.TILE_SIZE)
		draw_texture_rect(ROADS[kind], rect, false, Color8(255, 255, 255, 64 + code))
