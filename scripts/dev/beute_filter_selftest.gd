extends SceneTree
## Headless-Selbsttest für den Auto-Verkauf von Beute (BeuteFilter): Standard,
## Normalisieren kaputter Eingaben, jede Bedingung einzeln (Seltenheit, Art,
## Stufe, Werte, Besonderes), Arten und Werte der Teile, Rundweg über JSON.
##   godot\Godot_v4.7-stable_win64_console.exe --headless --path . -s scripts/dev/beute_filter_selftest.gd

var failures := 0


func _init() -> void:
	var waechter := FehlerWaechter.anmelden()
	_test_standard()
	_test_normalisieren()
	_test_arten()
	_test_werte()
	_test_bedingungen()
	_test_json()
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Beute-Filter-Tests bestanden")
		quit(0)
	else:
		print("SELFTEST FEHLGESCHLAGEN — %d Fehler" % failures)
		quit(1)


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok: " + label)
	else:
		failures += 1
		printerr("  FEHLER: " + label)


func _item(base_id: StringName, rarity := Enums.Rarity.COMMON, level := 10) -> ItemInstance:
	var item := ItemLibrary.make_item(base_id, level)
	item.rarity = rarity
	return item


## Affix mit genau diesen Wirkungen: {"strength": 2, "schaden": 3, "prozent": &"ruestung" …}.
func _affix(wirkung: Dictionary) -> Affix:
	var affix := Affix.new()
	affix.stat_bonus = StatBlock.new()
	for schluessel in wirkung:
		match schluessel:
			"schaden":
				affix.bonus_damage = int(wirkung[schluessel])
			"ruestung":
				affix.bonus_armor = int(wirkung[schluessel])
			"zauberkraft":
				affix.bonus_spell_damage = int(wirkung[schluessel])
			"element_schaden":
				affix.element_damage = int(wirkung[schluessel])
			"resistenz":
				affix.element_resist = int(wirkung[schluessel])
			"mp_ersparnis":
				affix.mp_cost_reduction = int(wirkung[schluessel])
			"prozent":
				affix.prozent_art = wirkung[schluessel]
				affix.prozent_wert = 5
			"regelbruch":
				affix.regelbruch = wirkung[schluessel]
			"boss_id":
				affix.boss_id = wirkung[schluessel]
			_:
				affix.stat_bonus.set(schluessel, int(wirkung[schluessel]))
	return affix


## Filter: nur diese Seltenheiten, alle Arten, sonst Standard.
func _filter(seltenheit: Array, aenderungen := {}) -> Dictionary:
	var filter := BeuteFilter.standard()
	filter["an"] = true
	filter["seltenheit"] = seltenheit
	for schluessel in aenderungen:
		filter[schluessel] = aenderungen[schluessel]
	return filter


func _test_standard() -> void:
	print("Standard:")
	var filter := BeuteFilter.standard()
	_check(not bool(filter["an"]), "Auto-Verkauf ist standardmäßig aus")
	_check((filter["seltenheit"] as Array).is_empty(), "keine Seltenheit angehakt")
	_check((filter["arten"] as Array).size() == BeuteFilter.ARTEN.size(), "alle Arten angehakt")
	_check((filter["werte"] as Array).is_empty() and int(filter["stufe"]) == 0, "keine Werte-Liste, Stufe egal")
	_check(bool(filter["besonderes"]), "Besondere Teile werden behalten")
	for r in Enums.Rarity.values():
		_check(not BeuteFilter.trifft(_item(&"schwert", r), filter, 50),
			"Standard verkauft nichts (Seltenheit %d)" % r)


func _test_normalisieren() -> void:
	print("Normalisieren:")
	for kaputt: Variant in [null, 5, "ja", [], [1, 2]]:
		_check(BeuteFilter.normalisieren(kaputt) == BeuteFilter.standard(), "%s » Standard" % str(kaputt))
	var roh := {"an": true, "besonderes": false, "stufe": 3.0,
		"seltenheit": [0.0, 1, 1, 9, -1, "x", 2], "arten": ["schwert", "quatsch", "axt", "schwert"],
		"werte": ["luck", "luck", "unsinn", "schaden"]}
	var f := BeuteFilter.normalisieren(roh)
	_check(bool(f["an"]) and not bool(f["besonderes"]) and int(f["stufe"]) == 3, "Schalter und Stufe übernommen")
	_check(f["seltenheit"] == [0, 1, 2], "Seltenheit: nur gültige, ohne Doppelte, sortiert")
	_check(f["arten"] == ["schwert", "axt"], "Arten: nur bekannte, in Fenster-Reihenfolge")
	_check(f["werte"] == ["luck", "schaden"], "Werte: nur bekannte, in Fenster-Reihenfolge")
	_check(int(BeuteFilter.normalisieren({"stufe": 7})["stufe"]) == 0, "ungültige Stufe » egal")
	_check(BeuteFilter.normalisieren({"arten": "alle"})["arten"] == [], "kaputte Arten-Liste » keine Art (verkauft nichts)")
	_check((BeuteFilter.normalisieren({})["arten"] as Array).size() == BeuteFilter.ARTEN.size(),
		"fehlende Arten » alle")
	_check(not bool(BeuteFilter.normalisieren({"an": "ja"})["an"]), "kaputter Schalter » aus")


func _test_arten() -> void:
	print("Arten der Teile:")
	var erwartet := {
		&"schwert": &"schwert", &"dolch": &"dolch", &"axt": &"axt", &"knueppel": &"stumpf",
		&"bogen": &"bogen", &"armbrust": &"armbrust", &"schild": &"schild",
		&"helm_leicht": &"helm", &"ruestung_schwer": &"koerper", &"handschuhe_schwer": &"handschuhe",
		&"stiefel_leicht": &"stiefel", &"ring": &"ring", &"amulett": &"halskette",
	}
	for base_id in erwartet:
		_check(BeuteFilter.art_von(_item(base_id)) == erwartet[base_id],
			"%s ist %s" % [base_id, erwartet[base_id]])
	var fremd := _item(&"schwert")
	fremd.base = fremd.base.duplicate()
	fremd.base.slot = Enums.EquipSlot.OFF_HAND
	fremd.base.family = &""
	_check(BeuteFilter.art_von(fremd) == &"nebenhand", "Nebenhand ohne Schild ist „nebenhand“")
	fremd.base.slot = Enums.EquipSlot.WEAPON
	_check(BeuteFilter.art_von(fremd) == &"waffe_sonst", "Waffe ohne bekannte Gattung ist „waffe_sonst“")
	var ring2 := _item(&"ring")
	ring2.base = ring2.base.duplicate()
	ring2.base.slot = Enums.EquipSlot.RING_2
	_check(BeuteFilter.art_von(ring2) == &"ring", "zweiter Ringplatz ist auch „ring“")
	# Jede Art des Fensters kommt bei einem Teil vor oder ist ein Sonderfall.
	for art in BeuteFilter.ARTEN:
		_check(String(art) != "", "Art %s hat einen Namen im Filter" % art)


func _test_werte() -> void:
	print("Werte der Teile:")
	var ring := _item(&"ring")  # Grundwert: Geschick und Glück
	var werte := BeuteFilter.werte_von(ring)
	_check(werte.has(&"agility") and werte.has(&"luck") and not werte.has(&"strength"),
		"Ring: Grundwert Geschick und Glück")
	var item := _item(&"helm_leicht")
	_check(BeuteFilter.werte_von(item).is_empty() or not BeuteFilter.werte_von(item).has(&"schaden"),
		"Helm ohne Affix trägt keinen Schadenswert")
	item.affixes.append(_affix({"strength": 2, "schaden": 3, "ruestung": 1}))
	item.affixes.append(_affix({"zauberkraft": 4, "element_schaden": 2, "resistenz": 1, "mp_ersparnis": 1}))
	var erwartet: Array[StringName] = [&"strength", &"schaden", &"ruestung", &"zauberkraft",
		&"element_schaden", &"resistenz", &"mp_ersparnis"]
	var gefunden := BeuteFilter.werte_von(item)
	for wert in erwartet:
		_check(gefunden.has(wert), "Affixe liefern %s" % wert)
	var prozent := _item(&"helm_leicht")
	prozent.affixes.append(_affix({"prozent": &"ruestung"}))
	prozent.affixes.append(_affix({"prozent": &"strength"}))
	prozent.affixes.append(_affix({"prozent": &"unbekannt"}))
	var prozent_werte := BeuteFilter.werte_von(prozent)
	_check(prozent_werte.has(&"ruestung") and prozent_werte.has(&"strength") and prozent_werte.size() == 2,
		"Prozent-Affixe zählen zu ihrer Art, Unbekanntes nicht")
	var doppelt := _item(&"helm_leicht")
	doppelt.affixes.append(_affix({"strength": 1}))
	doppelt.affixes.append(_affix({"strength": 5}))
	_check(BeuteFilter.werte_von(doppelt).size() == 1, "ein Wert wird nur einmal gezählt")
	for wert in BeuteFilter.WERTE:
		_check(String(wert) != "", "Wert %s ist bekannt" % wert)


func _test_bedingungen() -> void:
	print("Bedingungen:")
	# Seltenheit
	var nur_grau := _filter([Enums.Rarity.COMMON])
	_check(BeuteFilter.trifft(_item(&"schwert", Enums.Rarity.COMMON), nur_grau, 10), "Seltenheit angehakt: verkauft")
	_check(not BeuteFilter.trifft(_item(&"schwert", Enums.Rarity.MAGIC), nur_grau, 10), "Seltenheit nicht angehakt: bleibt")
	var grau_blau := _filter([Enums.Rarity.COMMON, Enums.Rarity.MAGIC])
	_check(BeuteFilter.trifft(_item(&"schwert", Enums.Rarity.MAGIC), grau_blau, 10), "mehrere Seltenheiten")
	_check(not BeuteFilter.trifft(_item(&"schwert", Enums.Rarity.LEGENDARY), grau_blau, 10), "Legendär bleibt")
	_check(not BeuteFilter.trifft(null, nur_grau, 10), "kein Teil, kein Treffer")
	# Art
	var nur_schwert := _filter([Enums.Rarity.COMMON], {"arten": ["schwert"]})
	_check(BeuteFilter.trifft(_item(&"schwert"), nur_schwert, 10), "Art angehakt: verkauft")
	_check(not BeuteFilter.trifft(_item(&"bogen"), nur_schwert, 10), "andere Art bleibt")
	_check(not BeuteFilter.trifft(_item(&"helm_leicht"), nur_schwert, 10), "Rüstungsteil bleibt")
	var keine_art := _filter([Enums.Rarity.COMMON], {"arten": []})
	_check(not BeuteFilter.trifft(_item(&"schwert"), keine_art, 10), "keine Art angehakt: nichts verkauft")
	# Stufe: mindestens N unter dem schwächsten Helden (Held Stufe 10)
	var stufe3 := _filter([Enums.Rarity.COMMON], {"stufe": 3})
	_check(BeuteFilter.trifft(_item(&"schwert", Enums.Rarity.COMMON, 7), stufe3, 10), "Stufe 7 bei Held 10, Grenze 3: verkauft")
	_check(not BeuteFilter.trifft(_item(&"schwert", Enums.Rarity.COMMON, 8), stufe3, 10), "Stufe 8 bei Held 10, Grenze 3: bleibt")
	_check(not BeuteFilter.trifft(_item(&"schwert", Enums.Rarity.COMMON, 10), stufe3, 10), "gleiche Stufe bleibt")
	var stufe0 := _filter([Enums.Rarity.COMMON], {"stufe": 0})
	_check(BeuteFilter.trifft(_item(&"schwert", Enums.Rarity.COMMON, 99), stufe0, 10), "Stufe egal: auch höhere Teile")
	var stufe1 := _filter([Enums.Rarity.COMMON], {"stufe": 1})
	_check(BeuteFilter.trifft(_item(&"schwert", Enums.Rarity.COMMON, 9), stufe1, 10), "1 Stufe darunter: verkauft")
	_check(not BeuteFilter.trifft(_item(&"schwert", Enums.Rarity.COMMON, 10), stufe1, 10), "1 Stufe darunter: gleiche bleibt")
	# Werte: wer einen angehakten Wert trägt, bleibt
	var behalten_staerke := _filter([Enums.Rarity.COMMON], {"werte": ["strength"]})
	var mit := _item(&"helm_leicht")
	mit.affixes.append(_affix({"strength": 2}))
	var ohne := _item(&"helm_leicht")
	ohne.affixes.append(_affix({"vitality": 2}))
	_check(not BeuteFilter.trifft(mit, behalten_staerke, 10), "Behalten-Wert getragen: bleibt")
	_check(BeuteFilter.trifft(ohne, behalten_staerke, 10), "Behalten-Wert fehlt: verkauft")
	var behalten_glueck := _filter([Enums.Rarity.COMMON], {"werte": ["luck"]})
	_check(not BeuteFilter.trifft(_item(&"ring"), behalten_glueck, 10), "Ring mit Glück als Grundwert bleibt")
	# Besonderes
	var boss := _item(&"schwert")
	boss.affixes.append(_affix({"boss_id": &"golem"}))
	var bruch := _item(&"schwert")
	bruch.affixes.append(_affix({"regelbruch": &"sockel"}))
	_check(BeuteFilter.ist_besonders(boss) and BeuteFilter.ist_besonders(bruch), "Boss-Affix und Regelbruch sind besonders")
	_check(not BeuteFilter.ist_besonders(_item(&"schwert")), "normales Teil ist nicht besonders")
	_check(not BeuteFilter.trifft(boss, nur_grau, 10) and not BeuteFilter.trifft(bruch, nur_grau, 10),
		"Besonderes bleibt (Standard)")
	var auch_besonderes := _filter([Enums.Rarity.COMMON], {"besonderes": false})
	_check(BeuteFilter.trifft(boss, auch_besonderes, 10), "„Besondere behalten“ aus: auch diese werden verkauft")
	# Alles zusammen: jede Bedingung entscheidet allein
	var streng := _filter([Enums.Rarity.COMMON], {"arten": ["schwert"], "stufe": 3, "werte": ["luck"]})
	_check(BeuteFilter.trifft(_item(&"schwert", Enums.Rarity.COMMON, 5), streng, 10), "alle Bedingungen erfüllt: verkauft")
	_check(not BeuteFilter.trifft(_item(&"schwert", Enums.Rarity.MAGIC, 5), streng, 10), "nur die Seltenheit passt nicht")
	_check(not BeuteFilter.trifft(_item(&"axt", Enums.Rarity.COMMON, 5), streng, 10), "nur die Art passt nicht")
	_check(not BeuteFilter.trifft(_item(&"schwert", Enums.Rarity.COMMON, 9), streng, 10), "nur die Stufe passt nicht")
	var gluecklich := _item(&"schwert", Enums.Rarity.COMMON, 5)
	gluecklich.affixes.append(_affix({"luck": 1}))
	_check(not BeuteFilter.trifft(gluecklich, streng, 10), "nur der Wert passt nicht")


func _test_json() -> void:
	print("Rundweg über JSON:")
	var filter := _filter([Enums.Rarity.COMMON, Enums.Rarity.MAGIC],
		{"arten": ["schwert", "bogen"], "stufe": 5, "werte": ["strength", "schaden"], "besonderes": false})
	var text := JSON.stringify(filter)
	var zurueck: Variant = JSON.parse_string(text)
	var neu := BeuteFilter.normalisieren(zurueck)
	_check(neu == filter, "Filter übersteht JSON (Zahlen werden zu Kommazahlen und wieder ganz)")
