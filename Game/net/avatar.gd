extends RefCounted
const Styles=preload("res://assets/Characters/male/hairstyles/styles.gd")
const OPTIONS=[
	["Original","Amber","Crimson","Teal"],
	["Original","Espresso","Auburn"],
	["Original","Fair","Warm","Tan","Deep"],
]
const OUTFIT=[Color.WHITE,Color("ffd082"),Color("e88e99"),Color("7fd9cf")]
const HAIR=[Color.WHITE,Color("6e5446"),Color("b8734d")]
const SKIN=[Color.WHITE,Color(1.18,1.14,1.12),Color(1.06,0.92,0.82),Color(0.86,0.72,0.62),Color(0.62,0.48,0.40)]

static func options(character:int,field:int):
	return Styles.NAMES if character==0 and field==1 else OPTIONS[field]

static func hair_column(character:int)->int:
	var offset=0
	for id in character:offset+=options(id,1).size()
	return offset

static func apply(model,choice:Vector3i):
	if model.hair:Styles.select(model.hair,choice.y)
	for item in model.base_materials:
		var mesh=item[0]
		var surf=item[1]
		var src=item[2]
		var base_col=item[3]
		var nm=src.resource_name.to_lower()
		var tint=Color.WHITE
		if "outfit" in nm or "top" in nm or "bottom" in nm or "footwear" in nm or "shoe" in nm or "glove" in nm:
			tint=OUTFIT[choice.x]
		elif model.character!=0 and ("hair" in nm or "hat" in nm):
			tint=HAIR[choice.y]
		elif "skin" in nm or "body" in nm or "head" in nm:
			# Keep eyes/teeth un-tinted when possible (Emily Bodymat_1 is body skin+suit; tint lightly).
			if not ("eye" in nm or "teeth" in nm or nm=="bodymat" or nm=="bodymat_0"):
				tint=SKIN[choice.z]
		if tint==Color.WHITE:
			mesh.set_surface_override_material(surf,null)
		else:
			var dup=src.duplicate()
			dup.albedo_color=Color(base_col.r*tint.r,base_col.g*tint.g,base_col.b*tint.b,base_col.a)
			mesh.set_surface_override_material(surf,dup)

static func tag(parent,nick,local=false):
	var label=Label3D.new()
	label.text=nick
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size=.0039
	label.font_size=36
	label.outline_size=10
	label.outline_modulate=Color("101625")
	label.modulate=Color("ffcb64") if local else Color("8fffea")
	label.visibility_range_end=38
	label.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(label)
	return label
