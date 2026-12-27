extends SceneTree
func _initialize():
	var reg = DataRegistry.load_default()
	var n = 0
	var stages = 0
	for bid in reg.get_all_building_ids():
		var b = reg.get_building(bid)
		if b.visual_style != bid or AssetLibrary.get_building_sprite(b.visual_style)==null:
			print("Problem: ",bid," ",b.visual_style)
		n += 1
		if b.category == BuildingData.Category.MONUMENT:
			for i in range(b.tier_requirements.size()):
				if AssetLibrary.get_building_sprite("%s_%d"%[bid,i])==null: print("No stage ",bid,i)
				stages += 1
	print(n," buildings ", stages, " stages")
	quit()
