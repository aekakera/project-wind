extends RefCounted
## One mip chain for the landscape, ruins, wood, flags and leaves.
const DABS:=preload("res://assets/terrain/gouache.res")
static var _texture:ImageTexture
static var _schist:ImageTexture
static func mineral(material:ShaderMaterial) -> void:
	if _schist==null:
		_schist=ImageTexture.create_from_image(preload("res://assets/terrain/schist.res"))
	material.set_shader_parameter("schist",_schist)

static func bind(material:ShaderMaterial) -> void:
	if _texture==null:
		_texture=ImageTexture.create_from_image(DABS)
	material.set_shader_parameter("bristles",_texture)
