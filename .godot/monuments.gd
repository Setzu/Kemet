extends SceneTree
func _initialize():
	var sheet = Image.load_from_file("C:/Users/David/.codex/generated_images/01a2b38c-5203-7113-aec9-dc67a467394e/exec-b58bbc85-3c01-452a-b3a3-1d08e2716202.png")
	print(sheet.get_size())
	var ids = ["grand_obelisk","solar_temple","royal_palace"]
	var step = sheet.get_width()/3
	for row in range(3):
		for col in range(2 if row==0 else 3):
			var tile = sheet.get_region(Rect2i(col*step,row*step,step,step))
			var sz = 256 if row==0 else 512
			tile.resize(sz,sz,Image.INTERPOLATE_LANCZOS)
			assert(tile.save_png("res://assets/sprites/buildings/%s_%d.png"%[ids[row],col])==OK)
	for row in [1,2]:
		var full = Image.load_from_file(["","C:/Users/David/.codex/generated_images/01a2b38c-5203-7113-aec9-dc67a467394e/exec-939465f3-574a-4bed-8f6b-8722f84fbb10.png","C:/Users/David/.codex/generated_images/01a2b38c-5203-7113-aec9-dc67a467394e/exec-141e3546-de2c-474e-8b10-aed0cd471a06.png"][row])
		assert(full.get_region(Rect2i(1024,512,512,512)).save_png("res://assets/sprites/buildings/"+ids[row]+".png")==OK)
	quit()
