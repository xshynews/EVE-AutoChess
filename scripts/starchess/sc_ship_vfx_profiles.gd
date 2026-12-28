extends RefCounted

## The preview catalog already records empire, hull class and the Chinese
## skill name for each of the 52 ships. Keep its merlin/condor alias here.
const CATALOG: Script = preload("res://scripts/data/eve_skill_preview_catalog.gd")
const LEVEL: Script = preload("res://scripts/ui/eve_level_badge.gd")

# Numeric values match the empire uniform in sc_trigger_optics.
enum Empire { NEUTRAL, AMARR, CALDARI, GALLENTE, MINMATAR }

const PALETTES: Dictionary[String, Dictionary] = {
	"艾玛": {"empire": "amarr", "empire_id": Empire.AMARR, "ink": Color(.96, .76, .36), "trim": Color(1, .96, .86)},
	"加达里": {"empire": "caldari", "empire_id": Empire.CALDARI, "ink": Color(.30, .80, 1), "trim": Color(.90, .98, 1)},
	"盖伦特": {"empire": "gallente", "empire_id": Empire.GALLENTE, "ink": Color(.24, .88, .76), "trim": Color(.86, 1, .96)},
	"米玛塔尔": {"empire": "minmatar", "empire_id": Empire.MINMATAR, "ink": Color(.96, .56, .26), "trim": Color(1, .90, .78)},
}
const NEUTRAL: Dictionary = {"empire": "", "empire_id": Empire.NEUTRAL, "ink": Color("7cc6e2"), "trim": Color("dce8f2")}

# Applied on top of the measured hull radius. Unknown visuals use cruiser scale.
const HULL_SCALE: Dictionary[int, float] = {1: .88, 2: .94, 3: 1., 4: 1.06, 5: 1.12}

# Rank zero is reserved for equipment. Tilt angles are signed per orbit.
const STAGES: Dictionary[int, Dictionary] = {
	0: {
		"duration": .42, "wave_scale": 1.30, "sparks": 16,
		"shell": false, "tilts": [], "lances": 0, "flare": false,
		"moffat": false, "star_blade": false, "lens": false,
	},
	10: {
		"duration": .72, "wave_scale": 1.45, "sparks": 32,
		"shell": true, "tilts": [], "lances": 0, "flare": false,
		"moffat": false, "star_blade": false, "lens": false,
	},
	40: {
		"duration": .92, "wave_scale": 2.1, "sparks": 72,
		"shell": false, "tilts": [22., -22.], "lances": 1, "flare": true,
		"flare_span": 3.6, "flare_aspect": .38,
		"moffat": false, "star_blade": false, "lens": false,
	},
	100: {
		"duration": 1.24, "wave_scale": 2.8, "sparks": 120,
		"shell": false, "tilts": [22., -22.], "lances": 0, "flare": false,
		"flare_span": 4.75, "flare_aspect": .38,
		"moffat": true, "star_blade": true, "lens": true,
	},
}

# The flagship retains its Moffat pillar and lens in every fleet.
const CASTS_40: Dictionary[int, Dictionary] = {
	Empire.AMARR: {"tilts": [0., 0.], "lances": 4, "sparks": 36},
	Empire.CALDARI: {"lances": 2, "collars": 2, "flare_span": 4.4, "flare_aspect": .18},
	Empire.GALLENTE: {"tilts": [36., -36., 0.], "lances": 0},
	Empire.MINMATAR: {"tilts": [28., -16.], "lances": 0, "sparks": 144},
}

# Match placeholders even with punctuation, spaces or level decorations.
static var _decorations: RegEx = RegEx.create_from_string(r"[^a-z\p{Han}]+")


static func ship_ids() -> Array[String]:
	var ids: Array[String] = []
	for key: String in CATALOG.SHIPS:
		ids.append(CATALOG.game_id(key))
	return ids


static func catalog_skill(ship_key: String) -> String:
	return str(CATALOG.ship_data(ship_key).get("skill_name", ""))


static func banner_name(ship_key: String, raw_skill: String = "") -> String:
	var title: String = raw_skill.strip_edges()
	var token: String = _decorations.sub(title.to_lower(), "", true)
	if token in ["", "lv", "lvl", "level", "null", "none", "等级"]:
		return ""
	if "普攻" in token or "普通攻击" in token or "attack" in token:
		return ""
	var canonical: String = catalog_skill(ship_key)
	return title if canonical.is_empty() else canonical


static func cast(ship_key: String, level: int, raw_skill: String = "") -> Dictionary:
	var rank: int = LEVEL.tier(level)
	if rank == 0:
		return {}
	return _profile(ship_key, rank, banner_name(ship_key, raw_skill))


static func equip_proc(ship_key: String) -> Dictionary:
	return _profile(ship_key, 0, "")


static func _profile(ship_key: String, rank: int, title: String) -> Dictionary:
	var id: String = CATALOG.game_id(ship_key)
	var row: Dictionary = CATALOG.ship_data(id)
	var palette: Dictionary = PALETTES.get(str(row.get("faction", "")), NEUTRAL)
	var hull_class: int = int(row.get("cost", 3))
	var profile: Dictionary = STAGES[rank].duplicate()
	profile.merge(palette)
	profile.collars = 0
	if rank == 40:
		profile.merge(CASTS_40.get(profile.empire_id, {}), true)
	profile.discs = profile.tilts.size()
	profile.ship_key = id
	profile.hull_class = hull_class
	profile.hull_scale = HULL_SCALE[hull_class]
	profile.catalog_skill = str(row.get("skill_name", ""))
	profile.skill_name = title
	profile.rank = rank
	return profile
