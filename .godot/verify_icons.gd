extends SceneTree
func _initialize():
	var ids = DataRegistry.load_default().get_all_item_ids()
	var bad = []
	for id in ids:
		var texture = AssetLibrary.get_resource_icon(id)
		var src = Image.load_from_file(ProjectSettings.globalize_path("res://assets/icons/resources/"+id+".png"))
		var loaded = texture.get_image()
		if loaded.get_size()!=Vector2i(64,64): bad.append(id)
		for y in range(64):
			for x in range(64):
				var c = src.get_pixel(x,y)
				if c.a>0.5 and c!=loaded.get_pixel(x,y):
					if not bad.has(id): bad.append(id)
	print("Checked ",ids.size()," mismatches: ",bad)
	quit()
