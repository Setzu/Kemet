extends SceneTree
func _initialize():
	var sets = [["copper_tools","bronze_tools","metal_parts","carpentry_parts","copper_ingot","bronze_ingot","gold_bar","charcoal","copper_ore","tin_ore","gold_ore","granite","clay","limestone","cut_stone","polished_stone"],["barley","wheat","flax","papyrus_reed","bread","ration","fish","dates","flour","water","oil","baskets","plant_fiber","linen_cloth","rope","sails"],["admin_doc","papyrus_scroll","tech_treatise","imperial_archive","ink","precious_goods","wheels","ship_parts","raw_wood","planks","beams","sand","brick","fired_brick","mortar","plaster"]]
	var paths = ["C:/Users/David/.codex/generated_images/01a2b38c-5203-7113-aec9-dc67a467394e/exec-cfcdeb43-09f5-4834-8ee3-01f4eb7e3cbb.png","C:/Users/David/.codex/generated_images/01a2b38c-5203-7113-aec9-dc67a467394e/exec-49479d82-4cc0-4511-b262-3d9f50bbe5f3.png","C:/Users/David/.codex/generated_images/01a2b38c-5203-7113-aec9-dc67a467394e/exec-e17af02e-e1fa-4030-a75e-f20a2e1d581a.png"]
	var tiles = {}
	for n in range(3):
		var sheet = Image.load_from_file(paths[n])
		print(sheet.get_size())
		var cuts_y = [[0,336,633,931,1254],[0,318,628,942,1254],[0,310,632,930,1254]][n]
		var cuts_x = [0,318,618,933,1254]
		assert(sheet.get_width()==1254)
		for i in range(16):
			var id = sets[n][i]
			var x = i%4
			var y = i/4
			var rect = Rect2i(cuts_x[x],cuts_y[y],cuts_x[x+1]-cuts_x[x],cuts_y[y+1]-cuts_y[y])
			var tile = sheet.get_region(rect)
			var box = Rect2i()
			for j in range(rect.size.y):
				for k in range(rect.size.x):
					if tile.get_pixel(k,j).a>0.45:
						if not box.has_area(): box = Rect2i(k,j,1,1)
						box=box.expand(Vector2i(k,j))
			if box.position.x < 2 or box.position.y < 2 or box.end.x >= rect.size.x-2 or box.end.y >= rect.size.y-2:
				print("edge ",id,box,rect.size)
			tile=tile.get_region(box.grow(2))
			tile.convert(Image.FORMAT_RGBA8)
			var scale = 56.0/maxi(tile.get_width(),tile.get_height())
			tile.resize(roundi(tile.get_width()*scale),roundi(tile.get_height()*scale),Image.INTERPOLATE_LANCZOS)
			var icon = Image.create(64,64,false,Image.FORMAT_RGBA8)
			icon.blit_rect(tile,Rect2i(Vector2i.ZERO,tile.get_size()),(Vector2i(64,64)-tile.get_size())/2)
			tiles[id] = icon
	for id in tiles:
		var path = "res://assets/icons/resources/"+id+".png"
		assert(FileAccess.file_exists(path))
		assert(tiles[id].save_png(path)==OK)
	print("Replaced ",tiles.size())
	quit()
