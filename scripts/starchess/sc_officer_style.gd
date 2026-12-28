extends RefCounted

static func new_officer_dna(merchant: bool) -> Dictionary:
	var preset := "civiremaleclothing" if merchant else "custom_aura_female"
	var dna := EvePdCatalog.load_preset("res://assets/paperdoll/presets/%s.json" % preset).duplicate(true)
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
