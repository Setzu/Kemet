extends SceneTree
func _initialize():
	for folder in ["resources","techs","tools"]:
		var files = DirAccess.get_files_at("res://assets/icons/"+folder)
		var imgs = []
		for file in files:
			if file.ends_with(".png"): imgs.append(file)
		if imgs.is_empty(): continue
		var grid = Image.create(640,80*ceili(imgs.size()/8.0),false,Image.FORMAT_RGBA8)
		grid.fill(Color("24354a"))
		for i in range(imgs.size()):
			var pic = Image.load_from_file("res://assets/icons/"+folder+"/"+imgs[i])
			pic.convert(Image.FORMAT_RGBA8)
			pic.resize(64,64,Image.INTERPOLATE_LANCZOS)
			grid.blend_rect(pic,Rect2i(0,0,64,64),Vector2i(i%8*80+8,i/8*80+8))
		grid.save_png("res://.godot/"+folder+"_review.png")
		print(folder,imgs.size())
	quit()
