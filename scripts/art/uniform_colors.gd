# The three colours a uniform is built from (issue #127, docs/gdd/10 and 13):
# primary (body of the jersey), secondary (yokes, sleeves, shorts) and trim.
# The jersey shader fills the mask regions of the one shared player model with
# them. Lives in data/teams/ as .tres files; the game-designer's team resource
# should point at one of these for home and one for away.
class_name UniformColors
extends Resource

## Display name for tools and the demo, not shown to players.
@export var label: String = ""
@export var primary: Color = Color("2B2F33")
@export var secondary: Color = Color("E8590C")
@export var trim: Color = Color("A7ADB2")
## Row in the shared digit atlas.
@export_enum("Anton", "Bungee") var jersey_number_font: int = 0
## Transparent uses the kit's trim.
@export var number_color: Color = Color.TRANSPARENT


func readable_number_color() -> Color:
	var ink := trim if number_color.a == 0.0 else number_color
	var cloth_luma := luminance(primary)
	var ink_luma := luminance(ink)
	var contrast := (maxf(cloth_luma, ink_luma) + 0.05) / (minf(cloth_luma, ink_luma) + 0.05)
	if contrast >= 4.5:
		return ink
	return Color.WHITE if cloth_luma < 0.179 else Color.BLACK


## Relative luminance (0 to 1) of a colour, linear sRGB weights.
static func luminance(color: Color) -> float:
	var c := color.srgb_to_linear()
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
