extends RefCounted
## The game's colour palette ("Emberhold": a warm storybook look; see CLAUDE.md "Colour palette").
## Use these names instead of new colour literals. Load it with
##   const Pal := preload("res://scripts/palette.gd")
## Nature colours (the 13 elements) stay in game_data.json; they mark gameplay, not the look.

# ---------- interface: dark walnut panels, bronze edges, parchment text, gold accents ----------
const SHADE := Color("#140e0a")  # dims the screen behind a card; fades
const PANEL := Color("#2b2019")  # cards, the HUD box, the dialogue box, the battle panel
const EDGE := Color("#7a5a36")  # panel borders (bronze)
const BUTTON := Color("#47352a")  # buttons (wood)
const BUTTON_EDGE := Color("#8c6a42")
const WOOD_LIGHT := Color("#5c4330")  # bigger choice buttons (class picker, hero skills)
const GOLD := Color("#e8b64c")  # titles, names, the focus ring, the action button's ring
const EMBER := Color("#b45a26")  # the round action button
const TEXT := Color("#f4e9d0")  # parchment
const TEXT_SOFT := Color("#cdbb98")  # second lines, counters
const TEXT_DIM := Color("#9a8a6e")  # hints, empty lists, locked things
const TEXT_WARM := Color("#f6dca0")  # battle notes
const BAR_BACK := Color("#1a130e")  # behind the HP / MP / XP bars

# ---------- status ----------
const GOOD := Color("#7cc35a")  # HP, matching gear, prizes
const WARN := Color("#e8b64c")  # HP below half
const BAD := Color("#d24c3c")  # HP below a fifth
const MANA := Color("#5f9fd6")  # MP, beast XP
const MANA_SOFT := Color("#9cc8e8")  # MP and XP numbers, move lists
const XP := Color("#a78bd6")  # the hero's XP

# ---------- the world ----------
const GRASS := Color("#6a9a46")
const GRASS_DARK := Color("#45733a")  # under the tall grass
const DIRT := Color("#b38b5d")  # roads, shrine floors
const SAND := Color("#dcc690")
const PAVING := Color("#a69c8e")  # town streets (warm stone)
const STONE := Color("#9aa0a6")  # steps
const ROCK := Color("#8d7b66")  # cliffs
const WATER_DEEP := Color("#3f86b0")
const WATER_LIGHT := Color("#7cc0d8")
const CRIMSON := Color("#a83a32")  # banners
# roofs (houses_build.py recolours the kit's tiles to these)
const ROOF_TERRACOTTA := Color("#b4553a")
const ROOF_BLUE := Color("#536e95")
const ROOF_MOSS := Color("#6b8a4c")
const ROOF_PLUM := Color("#7d5470")
const ROOF_UMBER := Color("#7a5638")
const ROOF_SLATE := Color("#6f7682")

# ---------- battles ----------
const SKY_TOP := Color("#7fb2dc")
const SKY_HAZE := Color("#e8dfc4")  # the warm haze at the horizon
const FIELD := Color("#6a9a46")
const FIELD_NEAR := Color("#3f6b35")

# ambient life (ambient.gd)
const SMOKE := Color("#d9d4cb")  # chimney smoke and campfire wisps
const BLOSSOM := Color("#e39ab4")  # a pink butterfly
const LEAF := Color("#7fa64a")  # a leaf blowing off an oak

# Day and night (daynight.gd): the light over the map through the day, the shadows, lamplight.
const NIGHT := Color("#5d66a0")  # moonlight: the whole map at night
const DAWN := Color("#d9b3bf")  # the first pink light
const MORNING_SUN := Color("#ffe2c4")  # low warm sun after sunrise
const GOLDEN := Color("#ffd2a0")  # the golden hour before sunset
const SUNSET := Color("#e0957e")  # the sun going down
const DUSK := Color("#7a6f9e")  # just after sunset
const SHADOW := Color("#241c33")  # shadows cast by the sun and the moon
const LAMPLIGHT := Color("#ffbe6a")  # lamps, doors and windows at night
const FIRELIGHT := Color("#ff8a3a")  # campfires, the forge, the fallen star
