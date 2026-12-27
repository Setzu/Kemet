extends SceneTree
func _initialize():
	var sets = [["armory","guard_post","watchtower","barracks","fortified_wall","royal_depot"],["tablet_workshop","scriptorium","instrument_workshop","grand_house_of_life","grand_obelisk","solar_temple"],["flood_dike","irrigation_canal","river_port","shipyard","trading_post","royal_palace"]]
	var paths = ["C:/Users/David/.codex/generated_images/01a2b38c-5203-7113-aec9-dc67a467394e/exec-91184d24-b61a-4761-969b-6dba0a9d60fa.png","C:/Users/David/.codex/generated_images/01a2b38c-5203-7113-aec9-dc67a467394e/exec-939465f3-574a-4bed-8f6b-8722f84fbb10.png","C:/Users/David/.codex/generated_images/01a2b38c-5203-7113-aec9-dc67a467394e/exec-141e3546-de2c-474e-8b10-aed0cd471a06.png"]
	for n in range(3):
		var sheet = Image.load_from_file(paths[n])
		assert(sheet.get_size() == Vector2i(1536,1024))
		for i in range(6):
			var tile = sheet.get_region(Rect2i(i%3*512,i/3*512,512,512))
			tile.resize(256,256,Image.INTERPOLATE_LANCZOS)
			print(sets[n][i], " ", tile.get_pixel(0,0).a," ",tile.get_pixel(128,128).a)
			var path = "res://assets/sprites/buildings/"+sets[n][i]+".png"
			assert(not FileAccess.file_exists(path))
			assert(tile.save_png(path)==OK)
	quit()

