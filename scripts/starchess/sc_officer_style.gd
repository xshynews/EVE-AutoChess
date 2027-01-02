extends RefCounted

const KITS := preload("res://scripts/starchess/sc_commander_kits.gd")

static func _preset(preset: String) -> Dictionary:
	var source: Variant = EvePdCatalog.load_preset("res://assets/paperdoll/presets/%s.json" % preset)
	if not source is Dictionary or not source.get("modifiers") is Array:
		return {}
	var dna: Dictionary = source.duplicate(true)
	dna.modifiers = dna.modifiers.filter(func(part): return part is Dictionary and part.has("path"))
	return dna


static func new_officer_dna(merchant: bool) -> Dictionary:
	var dna := _preset("civiremaleclothing" if merchant else "custom_aura_female")
	if dna.is_empty(): return {}
	if not merchant: dna.skin_tone = "c8"
	for part: Dictionary in dna.modifiers:
		match part.path:
			"hair/hair_mohawkcut_01":
				part.colors = [[.055,.055,.062,1.], [.095,.095,.105,1.], [.16,.16,.175,1.]]
			"outer/jacketcm01":
				part.colors = [[.075,.095,.125,1.], [.34,.28,.18,1.], [.13,.16,.20,1.]]
			"topmiddle/shirtcm01":
				part.colors = [[.08,.10,.13,1.], [.06,.08,.10,1.], [.15,.18,.22,1.]]
			"bottomouter/pantscm01":
				part.colors = [[.07,.09,.12,1.], [.11,.14,.18,1.], [.05,.07,.09,1.]]
			"feet/bootscm01":
				part.colors = [[.05,.06,.08,1.], [.10,.12,.15,1.], [.04,.05,.06,1.]]
			"topouter/bodysuitau":
				part.colors = [[.11,.065,.055,1.], [.32,.17,.10,1.], [.08,.10,.12,1.]]
			"hair/hair_bob_02":
				part.path = "hair/hair_braidedbun_01"
				part.colors = [[.08,.05,.04,1.], [.18,.09,.06,1.], [.28,.15,.09,1.]]
			_: continue
		part.erase("color_variation")
	return dna


static func commander_dna(cid: String) -> Dictionary:
	match cid:
		KITS.MERCHANT, KITS.MIMIC:
			return new_officer_dna(cid == KITS.MERCHANT)
		KITS.WARP, KITS.MOTHERHIVE:
			return _civire_dna(cid == KITS.MOTHERHIVE)
		KITS.TENDER:
			return _tender_dna()
		KITS.GATE, KITS.EMPRESS:
			return _robe_dna(cid == KITS.EMPRESS)
		_:
			return _command_dna()


static func _civire_dna(motherhive: bool) -> Dictionary:
	var dna := _preset("civiremaleclothing")
	if dna.is_empty(): return {}
	if motherhive:
		dna.modifiers = dna.modifiers.filter(func(part): return part.path != "hair/hair_mohawkcut_01")
	for part: Dictionary in dna.modifiers:
		match part.path:
			"hair/hair_mohawkcut_01":
				part.colors = [[.075, .07, .08, 1.], [.12, .11, .12, 1.], [.24, .23, .24, 1.]]
			"outer/jacketcm01":
				if motherhive:
					part.colors = [[.045, .18, .155, 1.], [.33, .45, .38, 1.], [.075, .115, .12, 1.]]
				else:
					part.colors = [[0.10, 0.16, 0.24, 1.0], [0.28, 0.39, 0.50, 1.0], [0.16, 0.22, 0.29, 1.0]]
			"topmiddle/shirtcm01":
				part.colors = [[0.16, 0.22, 0.30, 1.0], [0.11, 0.15, 0.21, 1.0], [0.25, 0.35, 0.45, 1.0]]
			"bottomouter/pantscm01":
				part.colors = [[0.10, 0.14, 0.19, 1.0], [0.15, 0.20, 0.26, 1.0], [0.08, 0.11, 0.15, 1.0]]
			"feet/bootscm01":
				part.colors = [[0.07, 0.09, 0.12, 1.0], [0.13, 0.17, 0.21, 1.0], [0.05, 0.06, 0.08, 1.0]]
			"beard/fiveoc/v1", "makeup/eyebrows/eyebrows_01":
				if not motherhive: continue
				part.colors = [[.52, .53, .5, 1.], [.4, .44, .42, 1.], [.62, .67, .65, 1.]]
			_: continue
		part.erase("color_variation")
	return dna


static func _tender_dna() -> Dictionary:
	var dna := _preset("custom_aura_female")
	if dna.is_empty(): return {}
	for part: Dictionary in dna.modifiers:
		match part.path:
			"hair/hair_bob_02":
				part.colors = [[.13, .08, .075, 1.], [.22, .12, .095, 1.], [.31, .17, .12, 1.]]
			"topouter/bodysuitau":
				part.erase("color_variation")
				part.colors = [
					[0.08, 0.12, 0.15, 1.0],
					[0.16, 0.44, 0.38, 1.0],
					[0.14, 0.19, 0.23, 1.0],
				]
				part.specular_colors = [
					[0.18, 0.25, 0.27, 0.85],
					[0.19, 0.36, 0.32, 0.70],
					[0.17, 0.21, 0.24, 0.80],
				]
	return dna


static func _robe_dna(empress: bool) -> Dictionary:
	var dna := _preset("custom_amarr_robe")
	if dna.is_empty(): return {}
	for part: Dictionary in dna.modifiers:
		match part.path:
			"outer/robef01":
				if empress:
					part.colors = [[.118, .115, .128, 1.], [.52, .38, .18, 1.], [.21, .11, .10, 1.]]
				elif part.get("colors") is Array and part.colors.size() > 1:
					part.colors[1] = [.49, .36, .17, 1.]
				part.specular_colors = [[.07, .07, .08, .24], [.44, .31, .16, .46], [.14, .09, .08, .36]]
				part.cloth = {"normal_blend": .22, "damping": 4.6, "wind_scale": .78, "max_distance": .10}
			"hair/hair_long_01":
				if empress:
					part.path = "hair/hair_braidedbun_01"
					part.colors = [[.09, .07, .065, 1.], [.16, .12, .095, 1.], [.26, .19, .14, 1.]]
				else:
					part.colors = [[.11, .065, .055, 1.], [.16, .085, .06, 1.], [.25, .145, .09, 1.]]
	return dna


static func _command_dna() -> Dictionary:
	var dna := _preset("amarrfemaleclothing")
	if dna.is_empty(): return {}
	dna.skin_tone = "c8"
	for part: Dictionary in dna.modifiers:
		match part.path:
			"outer/jacketaf01":
				part.colors = [[0.15, 0.12, 0.11, 1.0], [0.09, 0.10, 0.12, 1.0], [0.33, 0.18, 0.12, 1.0]]
				part.specular_colors = [[0.14, 0.14, 0.15, 0.85], [0.18, 0.16, 0.15, 0.80], [0.28, 0.20, 0.16, 0.85]]
			"bottomouter/pantsaf01":
				part.colors = [[0.09, 0.10, 0.12, 1.0], [0.14, 0.14, 0.16, 1.0], [0.06, 0.07, 0.08, 1.0]]
				part.specular_colors = [[0.13, 0.14, 0.16, 0.80], [0.18, 0.16, 0.15, 0.75], [0.10, 0.11, 0.12, 0.80]]
			"topmiddle/shirtaf01":
				part.colors = [[0.10, 0.11, 0.13, 1.0], [0.22, 0.13, 0.10, 1.0], [0.08, 0.09, 0.10, 1.0]]
				part.specular_colors = [[0.12, 0.13, 0.14, 0.80], [0.20, 0.15, 0.13, 0.80], [0.12, 0.12, 0.13, 0.80]]
			"feet/bootsaf01":
				part.colors = [[0.07, 0.07, 0.08, 1.0], [0.22, 0.13, 0.10, 1.0], [0.13, 0.14, 0.16, 1.0]]
				part.specular_colors = [[0.18, 0.18, 0.20, 0.85], [0.24, 0.18, 0.14, 0.85], [0.16, 0.17, 0.19, 0.85]]
			"hair/hair_braidedbun_01":
				part.colors = [[0.12, 0.10, 0.09, 1.0], [0.16, 0.12, 0.10, 1.0], [0.20, 0.14, 0.11, 1.0]]
			_: continue
		part.erase("color_variation")
	return dna
