extends SceneTree
func _initialize():
	var reg = DataRegistry.load_default()
	for id in reg.get_all_item_ids():
		if not FileAccess.file_exists("res://assets/icons/resources/"+id+".png"): print("Missing ",id)
	print("Items ",reg.get_all_item_ids().size())
	var icons = Image.load_from_file("C:/Users/David/.codex/generated_images/01a2b38c-5203-7113-aec9-dc67a467394e/exec-97d70e89-de76-4eb2-aa83-4bed4eb97e84.png")
	var ids = ["science_tablet","science_manuscript","science_instrument","wood_shield","copper_weapon","bronze_weapon","bow_arrows"]
	for i in range(7):
		var tile = icons.get_region(Rect2i(i%4*443,i/4*443,443,443))
		tile.resize(64,64,Image.INTERPOLATE_LANCZOS)
		var path = "res://assets/icons/resources/"+ids[i]+".png"
		assert(not FileAccess.file_exists(path))
		assert(tile.save_png(path)==OK)
	var boats = Image.load_from_file("C:/Users/David/.codex/generated_images/01a2b38c-5203-7113-aec9-dc67a467394e/exec-3cd4ef3c-5a65-4ad5-9e76-b191554ac5ca.png")
	DirAccess.make_dir_recursive_absolute("res://assets/sprites/boats")
	var kinds = ["skiff","cargo_boat","barge"]
	var boxes = [Rect2i(126,120,256,832),Rect2i(519,80,400,880),Rect2i(1002,22,480,960)]
	for i in range(3):
		var tile = boats.get_region(boxes[i])
		tile.resize(roundi(256.0*tile.get_width()/tile.get_height()),256,Image.INTERPOLATE_LANCZOS)
		var path = "res://assets/sprites/boats/nile_"+kinds[i]+".png"
		assert(not FileAccess.file_exists(path))
		assert(tile.save_png(path)==OK)
	quit()
