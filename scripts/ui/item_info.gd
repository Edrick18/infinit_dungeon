class_name ItemInfo
extends RefCounted
## Gemeinsame Item-Anzeige für Inventar, Schmiede und Händler: Werte als
## Zeilen, eine Info-Karte (Hover-Popup) und der Vergleich mit dem
## ausgerüsteten Gegenstand — besser grün, schlechter rot.

## Farben direkt aus Stil3D.PAL (dieselben Rollen wie UiTheme GUT, SCHLECHT,
## INFO, TEXT, HOLZ_TIEF, BLASS): ItemInfo läuft auch in Headless-Selbsttests
## (-s, data_selftest), dort kompiliert UiTheme nicht (MenueKulisse braucht
## den Autoload GameState) — eine Abhängigkeit auf UiTheme riss ItemInfo mit.
const BESSER: Color = Stil3D.PAL["ui_gut"]
const SCHLECHTER: Color = Stil3D.PAL["ui_schlecht"]
const NEBEN := Color(Stil3D.PAL["ui_text"], 0.6)  ## Nebentext (Deckkraft wie BLASS)

const SLOT_DE := {
	Enums.EquipSlot.WEAPON: "Waffe", Enums.EquipSlot.OFF_HAND: "Nebenhand",
	Enums.EquipSlot.HELMET: "Helm", Enums.EquipSlot.ARMOR: "Rüstung",
	Enums.EquipSlot.GLOVES: "Handschuhe", Enums.EquipSlot.BOOTS: "Stiefel",
	Enums.EquipSlot.RING_1: "Ring", Enums.EquipSlot.RING_2: "Ring",
	Enums.EquipSlot.AMULET: "Amulett",
}
const SLOT_EN := {
	Enums.EquipSlot.WEAPON: "Weapon", Enums.EquipSlot.OFF_HAND: "Off-hand",
	Enums.EquipSlot.HELMET: "Helmet", Enums.EquipSlot.ARMOR: "Armor",
	Enums.EquipSlot.GLOVES: "Gloves", Enums.EquipSlot.BOOTS: "Boots",
	Enums.EquipSlot.RING_1: "Ring", Enums.EquipSlot.RING_2: "Ring",
	Enums.EquipSlot.AMULET: "Amulet",
}
const STAT_KURZ := {&"strength": "STR", &"intelligence": "INT", &"vitality": "VIT",
	&"spirit": "SPI", &"agility": "AGI", &"luck": "LCK"}


static func slot_name(slot: Enums.EquipSlot) -> String:
	return Loc.pick(SLOT_DE.get(slot, "?"), SLOT_EN.get(slot, "?"))


static func raritaet_name(r: Enums.Rarity) -> String:
	return LootGenerator.rarity_name(r)


## Vergleichbare Zahlenwerte: [[schluessel, anzeigename, wert], …].
static func werte(item: ItemInstance) -> Array:
	var result := []
	if item == null:
		return result
	result.append([&"schaden", Loc.pick("Schaden", "Damage"), item.get_total_damage()])
	result.append([&"zauber", Loc.pick("Zauberkraft", "Spell power"), item.get_total_spell_damage()])
	result.append([&"ruestung", Loc.pick("Rüstung", "Armor"), item.get_total_armor()])
	result.append([&"magieschutz", Loc.pick("Magieschutz", "Magic ward"), Combatant.magieschutz_von(item)])
	var bonus := item.get_total_stat_bonus()
	for stat in StatBlock.STAT_NAMES:
		result.append([stat, STAT_KURZ.get(stat, String(stat)), int(bonus.get(stat))])
	result.append([&"mp", Loc.pick("% MP-Ersparnis", "% MP saving"), item.get_mp_cost_reduction()])
	# Prozent-Affixe (Summe je Art auf diesem Item).
	for art in PROZENT_NAMEN:
		result.append([StringName("p_" + String(art)), "%% %s" % prozent_name(art), item.get_prozent(art)])
	return result


## Anzeigenamen der Prozent-Arten (Affix.prozent_art).
const PROZENT_NAMEN := {
	&"ruestung": ["Rüstung", "armor"], &"schaden": ["Waffenschaden", "weapon damage"],
	&"zauberkraft": ["Zauberkraft", "spell power"],
	&"strength": ["STR", "STR"], &"intelligence": ["INT", "INT"],
	&"vitality": ["VIT", "VIT"], &"spirit": ["SPI", "SPI"],
}


static func prozent_name(art: StringName) -> String:
	var paar: Array = PROZENT_NAMEN.get(art, [String(art), String(art)])
	return Loc.pick(paar[0], paar[1])


## Zusätzliche Text-Eigenschaften (Zweihändig, Element-Schaden, Resistenzen,
## Regelbrecher, Boss-Beute, Skill-Affixe) — für Listen und Kurzzeilen.
static func eigenschaften(item: ItemInstance) -> Array[String]:
	var parts := basis_eigenschaften(item)
	var riders := item.get_element_riders()
	for element in riders:
		var block := BlockLibrary.element_block(element)
		if block != null:
			parts.append(Loc.pick("+%d %s-Schaden", "+%d %s damage") % [riders[element], block.display_name])
	for i in item.affixes.size():
		var affix: Affix = item.affixes[i]
		if affix.ist_wandel():
			parts.append(Wandel.kurz(affix.klotz_wirkung, item.affix_wert(i), affix.preis_wert))
		elif affix.regelbruch != &"" or affix.ist_skill_affix():
			parts.append(affix_text(item, i))
		if affix.boss_id != &"":
			parts.append(BossBeute.eigenschaft_text(item, i))
		if affix.element_resist > 0:
			parts.append(_resist_text(item, i))
	return parts


## Eigenschaften der Basis (Fernkampf, Zweihändig, Schadensarten, Rüstungsklasse …).
static func basis_eigenschaften(item: ItemInstance) -> Array[String]:
	var parts: Array[String] = []
	if item.base.ranged:
		parts.append(Loc.pick("Fernkampf", "Ranged"))
	elif item.base.two_handed:
		parts.append(Loc.pick("Zweihändig", "Two-handed"))
	if item.base.light:
		parts.append(Loc.pick("Leicht (auch Nebenhand)", "Light (off-hand too)"))
	if item.base.quiver:
		parts.append(Loc.pick("Köcher (nur mit Bogen/Armbrust)", "Quiver (bow/crossbow only)"))
	var arten: Array[String] = []
	for subtype in item.base.weapon_subtypes:
		arten.append(Enums.physical_subtype_name(subtype))
	if item.get_total_damage() > 0 and not arten.is_empty():
		parts.append("/".join(arten))
	var klasse := Enums.armor_class_name(item.base.armor_class)
	if item.get_total_armor() > 0 and not klasse.is_empty():
		parts.append(klasse)
	if item.base.hit_count > 1:
		parts.append(Loc.pick("%d Treffer pro Angriff", "%d hits per attack") % item.base.hit_count)
	var durchschlag := ItemLibrary.durchschlag_prozent(item.base)
	if durchschlag > 0:
		parts.append(Loc.pick("ignoriert %d%% Rüstung", "ignores %d%% armor") % durchschlag)
	return parts


## Resistenz-Text eines Affixes („+8% Feuer-Resistenz“).
static func _resist_text(item: ItemInstance, i: int) -> String:
	var affix: Affix = item.affixes[i]
	var resist := item.affix_value(i, affix.element_resist)
	if affix.element == Enums.Element.NONE:
		return Loc.pick("+%d%% Resistenz (alle Elemente)", "+%d%% resistance (all elements)") % resist
	var block := BlockLibrary.element_block(affix.element)
	return Loc.pick("+%d%% %s-Resistenz", "+%d%% %s resistance") \
		% [resist, block.display_name if block != null else "?"]


## Wirkungen der Skill-Affixe (Affix.klotz_wirkung) » [DE, EN], %d = Wert, %s = Bezug.
const SKILL_WIRKUNG := {
	&"schaden": ["+%d %% Schaden für %s", "+%d%% damage for %s"],
	&"mp": ["−%d %% MP-Kosten für %s", "−%d%% MP cost for %s"],
	&"dauer": ["+%d Runde Effektdauer für %s", "+%d round effect duration for %s"],
	&"stacks": ["+%d %% Stacks (Brand, Gift, Blutung) für %s", "+%d%% stacks (burn, poison, bleed) for %s"],
	&"treffer": ["+%d %% Chance auf einen Zusatztreffer für %s", "+%d%% chance of an extra hit for %s"],
	&"krit": ["+%d %% Krit-Chance für %s", "+%d%% crit chance for %s"],
}


## Bezug eines Skill-Affixes lesbar: „Skills mit Zusatztreffer“, „Schwert-Techniken“,
## „Feuer-Skills“, „Skills mit Form „Aura““.
static func bezug_name(bezug: StringName) -> String:
	var teile := String(bezug).split(":")
	if teile.size() != 2:
		return String(bezug)
	var wert := teile[1]
	match teile[0]:
		"klotz":
			var block := BlockLibrary.get_block(StringName(wert))
			return Loc.pick("Skills mit %s", "skills with %s") % (block.display_name if block != null else wert)
		"gruppe":
			var paar: Array = BlockLibrary.GRUPPEN.get(StringName(wert), [wert, wert])
			return Loc.pick("Skills mit %s-Klotz", "skills with a %s block") % Loc.pick(paar[0], paar[1])
		"gattung":
			return Loc.pick("%s-Techniken", "%s techniques") % BlockLibrary.family_label(StringName(wert))
		"element":
			var element: Enums.Element = Skill.BEZUG_ELEMENT.get(wert, Enums.Element.NONE)
			var block := BlockLibrary.element_block(element)
			return Loc.pick("%s-Skills", "%s skills") % (block.display_name if block != null else wert)
		"form":
			var name := wert
			for block in BlockLibrary.all_blocks():
				if block is FormBlock and int(block.form) == int(Skill.BEZUG_FORM.get(wert, -1)):
					name = block.display_name
			return Loc.pick("Skills mit Form „%s“", "skills with form “%s”") % name
		"wandel":
			match wert:
				"alle":
					return Loc.pick("alle Skills", "all skills")
				"einzel":
					return Loc.pick("Skills auf ein Ziel", "single-target skills")
				"heilung":
					return Loc.pick("Heilzauber", "healing spells")
				"bedacht":
					return Loc.pick("Verteidigen", "defending")
	return String(bezug)


## Wirkung eines Affixes als Text OHNE Spanne: „+52 Rüstung“, „+14 % Rüstung“,
## „+18 % Schaden für Skills mit Zusatztreffer“, „Regelbruch: …“.
static func affix_text(item: ItemInstance, i: int) -> String:
	var affix: Affix = item.affixes[i]
	match affix.regelbruch:
		&"sockel":
			return Loc.pick("Regelbruch: +1 Sockel für alle Skills", "Rule break: +1 socket for all skills")
		&"doppelkern":
			return Loc.pick("Regelbruch: zwei Kern-Klötze pro Skill", "Rule break: two core blocks per skill")
		&"waffenfrei":
			return Loc.pick("Regelbruch: Waffen-Techniken mit jeder Waffe",
				"Rule break: weapon techniques with any weapon")
	if affix.ist_wandel():
		return Wandel.text(item, i)  # Wirkung und fester Preis
	if affix.ist_skill_affix():
		var t: Array = SKILL_WIRKUNG.get(affix.klotz_wirkung, ["%d %s", "%d %s"])
		return Loc.pick(t[0], t[1]) % [item.affix_wert(i), bezug_name(affix.klotz_bezug)]
	if affix.boss_id != &"" and affix.boss_effekt != &"":
		return BossBeute.eigenschaft_text(item, i)
	var parts: Array[String] = []
	if affix.prozent_art != &"":
		parts.append(Loc.pick("+%d %% %s", "+%d%% %s") % [item.affix_wert(i), prozent_name(affix.prozent_art)])
	var skaliert := item.affix_wert(i) if affix.skaliert_mit_level() else 0
	if affix.bonus_damage != 0:
		parts.append(Loc.pick("+%d Schaden", "+%d damage") % skaliert)
	if affix.bonus_armor != 0:
		parts.append(Loc.pick("+%d Rüstung", "+%d armor") % skaliert)
	if affix.bonus_spell_damage != 0:
		parts.append(Loc.pick("+%d Zauberkraft", "+%d spell power") % skaliert)
	if affix.element_damage > 0 and affix.element != Enums.Element.NONE:
		var block := BlockLibrary.element_block(affix.element)
		parts.append(Loc.pick("+%d %s-Schaden", "+%d %s damage")
			% [skaliert, block.display_name if block != null else "?"])
	if affix.element_resist > 0:
		parts.append(_resist_text(item, i))
	if affix.mp_cost_reduction > 0:
		parts.append(Loc.pick("−%d %% MP-Kosten", "−%d%% MP cost") % item.affix_value(i, affix.mp_cost_reduction))
	if affix.stat_bonus != null:
		for stat in StatBlock.STAT_NAMES:
			var wert := item.affix_value(i, int(affix.stat_bonus.get(stat)))
			if wert != 0:
				parts.append("%+d %s" % [wert, STAT_KURZ.get(stat, String(stat))])
	var text := ", ".join(parts)
	if affix.boss_id != &"":
		text = BossBeute.eigenschaft_text(item, i) + (": " + text if not text.is_empty() else "")
	return text


## Ist der Affix-Wert ein Prozentwert? (Spanne „[10–16 %]“ statt „[40–64]“.)
static func _affix_in_prozent(affix: Affix) -> bool:
	if affix.ist_skill_affix():
		return affix.klotz_wirkung != &"dauer"
	return affix.prozent_art != &"" or affix.element_resist > 0 or affix.mp_cost_reduction > 0 \
		or affix.boss_effekt != &""


## Affix-Zeile der Item-Karte: Wirkung, Spanne und Güte des Wurfs —
## „+52 Rüstung [40–64] · 50 %“, „+14 % Rüstung [10–16 %] · 67 %“.
## Ohne Qualitäts-Roll (Regelbrecher, „+1 Runde“) nur die Wirkung.
static func affix_zeile(item: ItemInstance, i: int) -> String:
	var rolle := affix_rolle(item, i)
	return affix_text(item, i) if rolle.is_empty() else "%s %s" % [affix_text(item, i), rolle]


## Spanne und Güte eines Affixes, „[40–64] · 50 %“ — leer ohne Qualitäts-Roll.
static func affix_rolle(item: ItemInstance, i: int) -> String:
	var affix: Affix = item.affixes[i]
	if not affix.rollt() or affix.grundwert() == 0:
		return ""
	var spanne := item.affix_spanne(i)
	# Spanne und Güte bleiben beim Zeilenumbruch zusammen (geschützte
	# Leerzeichen, Wortverbinder um den Strich).
	var einheit := Loc.pick(NBSP + "%", "%") if _affix_in_prozent(affix) else ""
	return "[%d%s–%s%d%s]%s·%s%s" % [int(spanne.x), WJ, WJ, int(spanne.y), einheit, NBSP, NBSP,
		Loc.pick("%d" + NBSP + "%%", "%d%%") % roundi(item.affix_guete(i) * 100.0)]


const NBSP := "\u00a0"  ## geschütztes Leerzeichen
const WJ := "\u2060"    ## Wortverbinder (kein Umbruch am Strich)


## Kurzform der Skill-Affix-Wirkungen (ohne Bezug) für die Werkstatt (SkillWorkshop).
const BONUS_KURZ := {
	&"schaden": ["+%d %% Schaden", "+%d%% damage"], &"mp": ["−%d %% MP-Kosten", "−%d%% MP cost"],
	&"dauer": ["+%d Runde Effektdauer", "+%d round effect duration"],
	&"stacks": ["+%d %% Stacks", "+%d%% stacks"],
	&"treffer": ["+%d %% Zusatztreffer-Chance", "+%d%% extra hit chance"],
	&"krit": ["+%d %% Krit-Chance", "+%d%% crit chance"],
}


## Welche Skill-Affixe der Ausrüstung gerade auf diesen Skill wirken
## (Combatant.skill_boni — dieselben Zahlen wie im Kampf), leer = keine.
## „Item-Boni: +10 % Schaden (Schwert des Fechters) · −8 % MP-Kosten (Ring der Weite)“
static func skill_boni_text(held: Combatant, skill: Skill) -> String:
	if held == null:
		return ""
	var teile: Array[String] = []
	for eintrag in held.skill_boni(skill):
		var item: ItemInstance = eintrag["item"]
		var affix: Affix = eintrag["affix"]
		if affix.ist_wandel():
			teile.append("%s (%s)" % [Wandel.kurz(affix.klotz_wirkung, roundi(eintrag["wert"]),
				affix.preis_wert), item.get_display_name()])
			continue
		var t: Array = BONUS_KURZ.get(eintrag["wirkung"], ["%d", "%d"])
		teile.append("%s (%s)" % [Loc.pick(t[0], t[1]) % roundi(eintrag["wert"]), item.get_display_name()])
	if teile.is_empty():
		return ""
	return Loc.pick("Item-Boni: ", "Item bonuses: ") + "  ·  ".join(teile)


## Einzeilige Zusammenfassung (Listen, Meldungen).
static func kurz(item: ItemInstance) -> String:
	var teile: Array[String] = [slot_name(item.base.slot)]
	for w in werte(item):
		if int(w[2]) != 0:
			teile.append("%+d %s" % [w[2], w[1]])
	teile.append_array(eigenschaften(item))
	return "  ·  ".join(teile)


## Info-Tafel: Bronzerahmen mit Schmuck (TafelZier) und einem Innenrand in der
## Seltenheitsfarbe, oben ein Kopfband (Item-Icon groß und mittig mit `studio`,
## Name in der Seltenheitsfarbe, darunter Seltenheit, Stufe und Platz), darunter
## Werte und Affixe mittig, getrennt durch Linien in der Seltenheitsfarbe.
## Spanne und Güte eines Affixes stehen klein und blass daneben. Mit `vergleich`
## und einem `ausgeruestet`-Item wird jede Zeile mit der Differenz versehen und
## grün/rot eingefärbt. `flach` (schmale Höhe, z. B. Schmiede) stellt das Icon
## neben den Namen.
const KOPF_ICON := 72
const KOPF_ICON_FLACH := 52
const KARTE_BREITE := 320
const RAHMEN_RAND := 11
const SCHRIFT_NAME := 20
const SCHRIFT_WERT := 16
const SCHRIFT_AFFIX := 14
const SCHRIFT_KLEIN := 12


## Dünne Trennlinie in der Seltenheitsfarbe.
static func _trenner(farbe: Color) -> Control:
	var linie := ColorRect.new()
	linie.color = Color(farbe, 0.45)
	linie.custom_minimum_size = Vector2(0, 1)
	linie.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return linie


static func karte(item: ItemInstance, ausgeruestet: ItemInstance = null, vergleich := false,
		studio: PortraitStudio = null, flach := false, traeger := "") -> PanelContainer:
	var farbe: Color = LootGenerator.RARITY_COLORS[item.rarity]
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiHolz.box_mit_rand("tafel", RAHMEN_RAND))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_meta(&"item_karte", true)  # Kennzeichen für Tests und Werkzeuge
	# Innenrand in der Seltenheitsfarbe: auf einen Blick, wie selten das Stück ist.
	var rand_innen := StyleBoxFlat.new()
	rand_innen.bg_color = Color(Stil3D.PAL["ui_holz_tief"], 0.96)
	rand_innen.border_color = Color(farbe, 0.8)
	rand_innen.set_border_width_all(1)
	rand_innen.set_content_margin_all(0)
	var innen := PanelContainer.new()
	innen.add_theme_stylebox_override("panel", rand_innen)
	innen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(innen)
	panel.add_child(TafelZier.new(farbe, int(item.rarity)))
	var rumpf := VBoxContainer.new()
	rumpf.add_theme_constant_override("separation", 0)
	rumpf.custom_minimum_size = Vector2(KARTE_BREITE, 0)
	rumpf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	innen.add_child(rumpf)

	# Kopfband: Seltenheitsfarbe, abgedunkelt, mit heller Unterkante.
	var band_stil := StyleBoxFlat.new()
	band_stil.bg_color = Color(farbe.darkened(0.72), 0.97)
	band_stil.border_color = Color(farbe, 0.9)
	band_stil.border_width_bottom = 2
	band_stil.content_margin_left = 10
	band_stil.content_margin_right = 10
	band_stil.content_margin_top = 8
	band_stil.content_margin_bottom = 6
	var band := PanelContainer.new()
	band.add_theme_stylebox_override("panel", band_stil)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rumpf.add_child(band)
	var kopf := VBoxContainer.new()
	kopf.add_theme_constant_override("separation", 2)
	kopf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.add_child(kopf)
	if studio != null and is_instance_valid(studio):
		var bild := UiHolz.icon(GegenstandIcons.textur_item(studio, item), KOPF_ICON_FLACH if flach else KOPF_ICON)
		bild.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		if flach:
			var zeile_kopf := HBoxContainer.new()
			zeile_kopf.add_theme_constant_override("separation", 8)
			zeile_kopf.mouse_filter = Control.MOUSE_FILTER_IGNORE
			band.remove_child(kopf)
			band.add_child(zeile_kopf)
			zeile_kopf.add_child(bild)
			zeile_kopf.add_child(kopf)
			kopf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			kopf.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		else:
			kopf.add_child(bild)
	var name_label := _label(item.get_display_name(), SCHRIFT_NAME, farbe.lightened(0.12))
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	kopf.add_child(_mittig(name_label))
	kopf.add_child(_mittig(_label("%s  ·  %s  ·  %s" % [raritaet_name(item.rarity),
		Loc.pick("Stufe %d", "Level %d") % item.item_level, slot_name(item.base.slot)], SCHRIFT_KLEIN,
		NEBEN)))

	# Werte und Affixe, mittig auf ruhigem Grund.
	var inhalt_rand := MarginContainer.new()
	for seite in ["left", "right"]:
		inhalt_rand.add_theme_constant_override("margin_" + seite, 10)
	inhalt_rand.add_theme_constant_override("margin_top", 8)
	inhalt_rand.add_theme_constant_override("margin_bottom", 8)
	inhalt_rand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rumpf.add_child(inhalt_rand)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inhalt_rand.add_child(box)

	var alt := {}
	if vergleich and ausgeruestet != null and ausgeruestet != item:
		for w in werte(ausgeruestet):
			alt[w[0]] = int(w[2])
	var zeigt_vergleich := not alt.is_empty()
	for w in werte(item):
		var wert := int(w[2])
		var alter_wert := int(alt.get(w[0], 0))
		if wert == 0 and (not zeigt_vergleich or alter_wert == 0):
			continue
		var text := "%+d %s" % [wert, w[1]]
		var wert_farbe: Color = Stil3D.PAL["ui_text"]
		if zeigt_vergleich:
			var diff := wert - alter_wert
			if diff != 0:
				text += "   (%+d)" % diff
				wert_farbe = BESSER if diff > 0 else SCHLECHTER
		box.add_child(_mittig(_label(text, SCHRIFT_WERT, wert_farbe)))
	for eigenschaft in basis_eigenschaften(item):
		var zeile := _label(eigenschaft, SCHRIFT_AFFIX, NEBEN)
		zeile.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(_mittig(zeile))
	# Je Affix die Wirkung, Spanne und Güte des Wurfs klein daneben.
	if not item.affixes.is_empty():
		box.add_child(_trenner(farbe))
		for i in item.affixes.size():
			box.add_child(_affix_anzeige(item, i))
	if vergleich:
		box.add_child(_trenner(farbe))
		var hinweis := Loc.pick("Vergleich mit: %s", "Compared to: %s") % ausgeruestet.get_display_name() \
			if zeigt_vergleich else Loc.pick("Nichts ausgerüstet zum Vergleichen", "Nothing equipped to compare")
		if not traeger.is_empty():
			hinweis += "  (%s)" % traeger
		var hinweis_label := _label(hinweis, SCHRIFT_KLEIN, NEBEN)
		hinweis_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(_mittig(hinweis_label))
	return panel


## Ein Affix: Wirkung in Blau, Spanne und Güte klein und blass daneben —
## passt beides nicht nebeneinander, steht der Zusatz darunter.
static func _affix_anzeige(item: ItemInstance, i: int) -> Control:
	var wirkung := affix_text(item, i)
	var rolle := affix_rolle(item, i)
	var haupt := _label(wirkung, SCHRIFT_AFFIX, Stil3D.PAL["ui_info"])
	if rolle.is_empty():
		haupt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return _mittig(haupt)
	var zusatz := _label(rolle, SCHRIFT_KLEIN, Color(Stil3D.PAL["ui_text"], 0.45))
	# Das Spiel nutzt die Standardschrift (UiTheme setzt keine eigene).
	var schrift := ThemeDB.fallback_font
	var breite := schrift.get_string_size(wirkung, HORIZONTAL_ALIGNMENT_LEFT, -1, SCHRIFT_AFFIX).x \
		+ schrift.get_string_size(rolle, HORIZONTAL_ALIGNMENT_LEFT, -1, SCHRIFT_KLEIN).x + 8.0
	var platz: BoxContainer
	if breite <= KARTE_BREITE - 30:
		platz = HBoxContainer.new()
		platz.alignment = BoxContainer.ALIGNMENT_CENTER
		platz.add_theme_constant_override("separation", 8)
		zusatz.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		platz.add_child(haupt)
		platz.add_child(zusatz)
	else:
		platz = VBoxContainer.new()
		platz.add_theme_constant_override("separation", -2)
		haupt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		platz.add_child(_mittig(haupt))
		platz.add_child(_mittig(zusatz))
	platz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return platz


## Zeile mittig setzen (Label bleibt Kind; mehrzeilige Texte zentrieren ihre Zeilen).
static func _mittig(label: Label) -> Label:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


static func _label(text: String, groesse: int, farbe: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", groesse)
	label.add_theme_color_override("font_color", farbe)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
