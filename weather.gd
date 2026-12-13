extends RefCounted
## Times of day share the same world geometry. Values are in sRGB for Godot Color.
## The two low suns face opposite banks so the cliffs reverse their silhouettes.
const PRESETS := [
	{
		"name":"День", "key":"day", "bloom":0.202, "ray":Vector3(-0.35,0.415,-0.88),
		"sun":Color("#ffe3a9"), "sun_power":1.51,
		"ambient":Color("#c1ddfc"), "ambient_power":0.835,
		"fog":Color("#629dc9"), "fog_power":0.77,
		"density":0.000212, "fog_height":21.0, "height_density":0.0013,
		"storm":0.0, "night":0.0, "dusk":0.0,
		"horizon":Color("#69ccdc"), "zenith":Color("#0c3979"),
		"cloud_dark":Color("#204b82"), "cloud_lit":Color("#fff2bf"),
		"glow":Color("#ffae65"), "cover":0.452,
	},
	{
		"name":"Рассвет", "key":"dawn", "bloom":0.3, "ray":Vector3(0.82,0.21,-0.58),
		"sun":Color("#ffe2b6"), "sun_power":1.27,
		"ambient":Color("#b7c8e3"), "ambient_power":0.54,
		"fog":Color("#c4c9dc"), "fog_power":0.84,
		"density":0.000327, "fog_height":52.0, "height_density":0.0058,
		"storm":0.0, "night":0.0, "dusk":0.7,
		"horizon":Color("#ffb67f"), "zenith":Color("#195fa0"),
		"cloud_dark":Color("#36558e"), "cloud_lit":Color("#fff0b5"),
		"glow":Color("#ffceb0"), "cover":0.529,
	},
	{
		"name":"Закат", "key":"sunset", "bloom":0.33, "ray":Vector3(-0.72,0.16,-0.68),
		"sun":Color("#ffbd7d"), "sun_power":1.71,
		"ambient":Color("#aea4c9"), "ambient_power":0.50,
		"fog":Color("#edaa83"), "fog_power":0.68,
		"density":0.00028, "fog_height":38.0, "height_density":0.003,
		"storm":0.0, "night":0.0, "dusk":1.0,
		"horizon":Color("#ff7442"), "zenith":Color("#123675"),
		"cloud_dark":Color("#323874"), "cloud_lit":Color("#ffd588"),
		"glow":Color("#ffad6e"), "cover":0.43,
	},
	{
		"name":"Гроза", "key":"storm", "bloom":0.35, "ray":Vector3(-0.81,0.23,-0.51),
		"sun":Color("#ffe8bb"), "sun_power":0.65,
		"ambient":Color("#758ab8"), "ambient_power":0.47,
		"fog":Color("#344f78"), "fog_power":0.74,
		"density":0.00054, "fog_height":69.0, "height_density":0.006,
		"storm":1.0, "night":0.0, "dusk":0.0,
		"horizon":Color("#214887"), "zenith":Color("#071332"),
		"cloud_dark":Color("#07142f"), "cloud_lit":Color("#5987bd"),
		"glow":Color("#ffd68c"), "cover":0.338,
	},
	{
		"name":"Лунная ночь", "key":"night", "bloom":0.41, "ray":Vector3(0.38,0.44,-0.81),
		"sun":Color("#92c6ff"), "sun_power":0.495,
		"ambient":Color("#7184bd"), "ambient_power":0.367,
		"fog":Color("#364f83"), "fog_power":0.62,
		"density":0.00034, "fog_height":42.0, "height_density":0.004,
		"storm":0.0, "night":1.0, "dusk":0.0,
		"horizon":Color("#345586"), "zenith":Color("#060f2d"),
		"cloud_dark":Color("#172241"), "cloud_lit":Color("#47638e"),
		"glow":Color("#acdfff"), "cover":0.55,
	}
]

static func blend(a: Dictionary, b: Dictionary, weight: float) -> Dictionary:
	var result := {}
	for key in b:
		match typeof(b[key]):
			TYPE_COLOR:
				var color: Color = a[key]
				result[key] = color.lerp(b[key], weight)
			TYPE_VECTOR3:
				var vector: Vector3 = a[key]
				result[key] = vector.normalized().slerp(b[key].normalized(), weight)
			TYPE_FLOAT:
				result[key] = lerpf(a[key], b[key], weight)
			_:
				result[key] = b[key]
	return result
