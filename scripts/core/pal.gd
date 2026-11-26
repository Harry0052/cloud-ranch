class_name Pal
extends RefCounted
## Cloud Ranch palette. The four blueprint tokens are SKY, CREAM, LAVENDER and
## MINT; everything else is derived to sit with them (a deep ink for text, and
## one colour per weather so the weathers can be told apart at a glance - they
## also always carry their own symbol).

const SKY := Color("B8E7FE")
const CREAM := Color("FFF8EE")
const LAVENDER := Color("CBB2E8")
const MINT := Color("7ECFAB")

const INK := Color("3B3260")          # text and outlines
const INK_SOFT := Color("7A70A0")     # secondary text
const SKY_DEEP := Color("8FD0F5")
const SKY_HIGH := Color("E3F5FF")
const LAVENDER_DEEP := Color("9B7BD0")
const LAVENDER_PALE := Color("EDE3FA")
const MINT_DEEP := Color("4FAE86")
const MINT_PALE := Color("D6F2E4")
const PEACH := Color("FFC9A8")
const BLUSH := Color("FFB3C7")
const WHITE := Color("FFFFFF")
const SHADOW := Color("5A4E86")

const RAIN := Color("5AA8E8")
const SUN := Color("FFC247")
const SNOW := Color("6FC0E6")
const BERRY := Color("B07BE0")
const DANGER := Color("E0607E")
const GOLD := Color("F5B93B")

const WEATHER := {"rain": RAIN, "sun": SUN, "snow": SNOW, "berry": BERRY, "star": GOLD}


static func weather(id: String) -> Color:
	return WEATHER.get(id, INK)


static func ui() -> Dictionary:
	return {
		"bg": SKY,
		"surface": CREAM,
		"surface_alt": LAVENDER_PALE,
		"primary": MINT,
		"on_primary": INK,
		"accent": LAVENDER,
		"on_accent": INK,
		"text": INK,
		"text_dim": INK_SOFT,
		"danger": DANGER,
		"success": MINT_DEEP,
		"outline": Color(INK.r, INK.g, INK.b, 0.18),
	}
