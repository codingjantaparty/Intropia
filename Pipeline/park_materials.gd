extends SceneTree
# Offline import of only the GLB base-colour maps. Keep leaf transparency,
# omit the high resolution PBR maps, and pack the three banyan sprays together.
const OUT="res://island/trees/"

func _initialize():
	for path in DirAccess.get_files_at("res://assets/Trees"):
		if not path.ends_with(".glb"):continue
		var tree={"big":"banyan","low":"ember","realistic":"jungle","stylized":"palm"}[path.get_slice("_",0)]
		var f=FileAccess.open("res://assets/Trees/"+path,FileAccess.READ)
		f.seek(12)
		var length=f.get_32()
		f.get_32()
		var doc=JSON.parse_string(f.get_buffer(length).get_string_from_utf8())
		var offset=f.get_position()+8
		var leaves=Image.create(1024,1024,false,Image.FORMAT_RGBA8)
		var n=0
		for mat in doc.materials:
			var tex=doc.textures[int(mat.pbrMetallicRoughness.baseColorTexture.index)]
			var source=doc.images[int(tex.source)]
			var view=doc.bufferViews[int(source.bufferView)]
			f.seek(offset+int(view.get("byteOffset",0)))
			var bytes=f.get_buffer(int(view.byteLength))
			var img=Image.new()
			if mat.get("alphaMode","")=="MASK":
				var size=512 if tree=="banyan" else 1024
				var err=img.load_png_from_buffer(bytes)
				assert(err==OK)
				img.convert(Image.FORMAT_RGBA8)
				img.resize(size,size,Image.INTERPOLATE_LANCZOS)
				img.fix_alpha_edges()
				leaves.blit_rect(img,Rect2i(0,0,size,size),Vector2i(n%2,n/2)*size)
				n+=1
			else:
				var err=img.load_jpg_from_buffer(bytes)
				assert(err==OK)
				img.resize(1024,1024,Image.INTERPOLATE_LANCZOS)
				img.save_jpg(OUT+tree+"_bark.jpg",.94)
		leaves.save_png(OUT+tree+"_leaves.png")
		print("Extracted materials ",tree)
	quit()

