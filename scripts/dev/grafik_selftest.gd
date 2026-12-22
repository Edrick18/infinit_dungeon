extends SceneTree
## Headless-Selbsttest der Dungeon-Grafik (STIL-3D.md 5b/7b):
##   godot\Godot_v4.7-stable_win64_console.exe --headless --path . -s scripts/dev/grafik_selftest.gd
## Prüft Datensätze und reine Funktionen — Biom-Stil, Wandhöhe, Licht-Pool,
## Lauf-Hopser, Fasen-Box, Fackel ohne Eigenlicht, Wand- und Kontur-Shader;
## Paket 2: Bausatz (gebackene Grundkörper), Biom-Kulisse (Kronen, Deko,
## Hallen-Säule), Kronen-Auswahl, Boss-Arena aus dem Grundriss, Ziel-Modelle;
## Paket 3: Kampfhalle (Stellen, Licht-Budget, Boss-Stimmung, Kulisse),
## Projektil-Schweif (Band-Geometrie), echtes Gold;
## Paket 4 (Gerüst): Gliederpuppe (Pivots, Budget, Mesh-Cache, Ruhepose,
## Gold), Maßstab im Mesh (Kontur gleich dick), Rang- und Boss-Schmuck;
## Paket 4 (Zweibeiner): alle Zweibeiner-Gegner und Helden (Rollen, Farbwahl,
## Sonderfarben) als Gliederpuppen — Glieder, Budget, Gold, Ruhepose;
## Paket 4 (Vierbeiner): Vierbeiner und Schleime als Gliederpuppen — Glieder,
## Zeichenaufrufe, Budget, Boss-Varianten, Hub (Sprung/Platsch), Wellenformen;
## Reste Paket 4: Varianten-/Element-Akzente, Sonderposen der Fähigkeiten,
## Geist-Schweif und Fledermaus-Flügel, Figuren vorwärmen, Formen-Cache;
## Figur-Lagen (Waffen und Kleidung sitzen, ZweibeinerBau.messpunkte):
## Zweihandgriff in beiden Händen, Waffen neben dem Gesicht, Armbrust/Buch
## richtig herum, Kreuz lotrecht, Schilde vor der Kleidung, Zughand, Stab an
## der Schulterplatte vorbei, Köcher, Sense/Flammenschwert, Gegenstände in
## Sonderposen aufrecht — in Ruhe und allen Animationsposen.
## Große Bosse: Baupläne aller Gestalten (Budget, Glieder, Anker, Ruhepose,
## Leitfarbe), Arena-Stile, Mittelstücke, gewöhnliche Bosse unverändert.

var failures := 0


func _init() -> void:
	# Ein Laufzeitfehler bricht nur die laufende Testfunktion ab; ohne den
	# Wächter bliebe der Test danach trotzdem grün.
	var waechter := FehlerWaechter.anmelden()
	_test_biom_stil()
	_test_daemmerung()
	_test_figuren_cache_grenze()
	_test_karten_varianten()
	_test_wand_hoehe()
	_test_licht_pool()
	_test_hopser()
	_test_fasen_box()
	_test_fackel()
	_test_shader_code()
	_test_bausatz()
	_test_kulisse()
	_test_kronen_wahl()
	_test_boss_raum()
	_test_ziel_modelle()
	_test_kampfhalle()
	_test_schweif()
	_test_gold()
	_test_gliederpuppe()
	_test_massstab()
	_test_schmuck()
	_test_zweibeiner()
	_test_helden()
	_test_vierbeiner()
	_test_kreaturen()
	_test_alle_gegner()
	_test_hoehlen_figuren()
	_test_varianten_akzente()
	_test_sonderposen()
	_test_feinschliff()
	_test_vorwaermen_und_formen()
	_test_figur_lagen()
	_test_grosse_bosse()
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Grafik-Tests bestanden")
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


## Prüfung 2026-11-09: der Helden-Figuren-Cache wächst nicht unbegrenzt.
func _test_figuren_cache_grenze() -> void:
	print("Figuren-Cache mit Obergrenze:")
	var vorher: Dictionary = Gliederpuppe._cache.duplicate()
	for i in Gliederpuppe.CACHE_HELDEN_MAX + 20:
		Gliederpuppe._cache["held:test%d" % i] = {}
	Gliederpuppe._cache_begrenzen()
	var helden := Gliederpuppe._cache.keys().filter(func(k: Variant) -> bool: return String(k).begins_with("held:"))
	_check(helden.size() == Gliederpuppe.CACHE_HELDEN_MAX, "höchstens %d Helden-Figuren (%d)" % [Gliederpuppe.CACHE_HELDEN_MAX, helden.size()])
	_check(not Gliederpuppe._cache.has("held:test0") and Gliederpuppe._cache.has("held:test%d" % (Gliederpuppe.CACHE_HELDEN_MAX + 19)),
		"die ältesten weichen, die neuesten bleiben")
	Gliederpuppe._cache = vorher


func _test_biom_stil() -> void:
	print("BiomStil:")
	var pflicht := ["floor_tint", "wall_tint", "deco", "boden", "wand", "deckel", "moos", "muster",
		"stein", "moos_wand", "moos_deckel", "fuge", "ambient", "ambient_energie", "licht",
		"licht_energie", "laterne", "tief", "nebel", "partikel", "funke"]
	for biom in Enums.Biome.values():
		_check(BiomStil.DATEN.has(biom), "Datensatz für Biom %d vorhanden" % biom)
		var roh: Dictionary = BiomStil.DATEN.get(biom, {})
		var fehlt := pflicht.filter(func(k: String) -> bool: return not roh.has(k))
		_check(fehlt.is_empty(), "Biom %d hat alle Schlüssel (fehlt: %s)" % [biom, fehlt])
		for k in BiomStil.PAL_SCHLUESSEL:
			_check(Stil3D.PAL.has(roh.get(k, "")), "Biom %d: %s ist eine PAL-Farbe" % [biom, k])
		_check(roh.get("partikel", "") in BiomStil.PARTIKEL_ARTEN, "Biom %d: Partikel-Art bekannt" % biom)
		var stil := BiomStil.fuer(biom)
		_check(stil["boden"] is Color and int(stil["biom"]) == biom, "Biom %d: fuer() löst Farben auf" % biom)
		# Der Deckel ist nie die hellste Fläche: dunkler als der Boden.
		var deckel: Color = stil["deckel"]
		var boden: Color = stil["boden"]
		_check(deckel.get_luminance() < boden.get_luminance(), "Biom %d: Deckel dunkler als Boden" % biom)
	_check(int(BiomStil.fuer(99)["biom"]) == Enums.Biome.FOREST, "Unbekanntes Biom fällt auf Wald zurück")
	var kampf := BiomStil.fuer(Enums.Biome.CAVE)
	_check(kampf["floor_tint"] is Color and kampf["deco"] is Array, "Datensatz liefert weiter Tönung + Deko (Kampfbühne)")


## Dämmerung (Dungeon und Stadt): die Dungeon-Welt arbeitet mit einer
## dunkleren Kopie des Biom-Stils; der Stil selbst (Kampfraum) bleibt, die
## Helligkeits-Einstellung skaliert die Belichtung.
func _test_daemmerung() -> void:
	print("Dämmerung:")
	for biom in Enums.Biome.values():
		var stil := BiomStil.fuer(biom)
		var boden_vorher: Color = stil["boden"]
		var d := Daemmerung.dungeon(stil, 1.0)
		var boden: Color = d["boden"]
		_check((stil["boden"] as Color) == boden_vorher and float(stil["licht_energie"]) == float(BiomStil.fuer(biom)["licht_energie"]),
			"Biom %d: der Biom-Stil bleibt unverändert (Kampfraum)" % biom)
		_check(boden.get_luminance() < boden_vorher.get_luminance(), "Biom %d: Boden dunkler" % biom)
		_check((d["wand"] as Color).get_luminance() < (stil["wand"] as Color).get_luminance(), "Biom %d: Wand dunkler" % biom)
		_check(float(d["ambient_energie"]) < float(stil["ambient_energie"]), "Biom %d: weniger Grundlicht" % biom)
		_check(float(d["licht_energie"]) < float(stil["licht_energie"]), "Biom %d: schwächere Sonne" % biom)
		_check(float(d["laterne_energie"]) > float(stil["laterne_energie"]), "Biom %d: Laterne kräftiger" % biom)
		_check(float(d["vignette_plus"]) > float(stil["vignette_plus"]), "Biom %d: stärkerer Bildrand" % biom)
		if biom == Enums.Biome.INFERNAL:
			_check(is_equal_approx(boden.s, boden_vorher.s), "Hölle: Farbe bleibt")
		else:
			_check(boden.s < boden_vorher.s, "Biom %d: Farbe gedämpft" % biom)
		_check((d["fuge"] as Color) == (stil["fuge"] as Color), "Biom %d: Fugen leuchten wie zuvor" % biom)
	var normal := Daemmerung.dungeon(BiomStil.fuer(Enums.Biome.CAVE), 1.0)
	# Settings ist im -s-Lauf kein Bezeichner: die Faktoren aus dem Skript lesen.
	var faktoren: Array = (load("res://autoload/settings.gd") as GDScript).get_script_constant_map()["HELLIGKEITEN"]
	var dunkler := Daemmerung.dungeon(BiomStil.fuer(Enums.Biome.CAVE), float(faktoren[0]))
	var heller := Daemmerung.dungeon(BiomStil.fuer(Enums.Biome.CAVE), float(faktoren[2]))
	_check(float(dunkler["belichtung"]) < float(normal["belichtung"]) and float(normal["belichtung"]) < float(heller["belichtung"]),
		"Helligkeit: Dunkler < Normal < Heller")
	# Karten mit eigener Verdunkelung („der Finsternis“) rutschen nicht ins Schwarz.
	var finster := BiomStil.variante(Enums.Biome.CRYPT, [4, 0, 7], 1)
	var finster_d := Daemmerung.dungeon(finster, 1.0)
	_check(float(finster_d["belichtung"]) >= minf(float(finster["belichtung"]), Daemmerung.MIN_BELICHTUNG) - 0.0001,
		"Finsternis: Belichtung nicht unter die Untergrenze")
	_check(float(finster_d["ambient_energie"]) >= minf(float(finster["ambient_energie"]), Daemmerung.MIN_AMBIENT) - 0.0001,
		"Finsternis: Grundlicht nicht unter die Untergrenze")
	_check(float(Daemmerung.STADT["belichtung"]) < 1.0 and float(Daemmerung.STADT["licht"]) > 1.0,
		"Stadt: dunkler, Feuer und Laternen kräftiger")
	var env := Environment.new()
	Stil3D.umgebung(env, Color.WHITE, 0.4)
	var expo := env.tonemap_exposure
	Daemmerung.stadt_umgebung(env, 1.0)
	_check(env.tonemap_exposure < expo, "Stadt: Belichtung gesenkt")
	var env3 := Environment.new()
	Stil3D.umgebung(env3, Color.WHITE, 0.4)
	var expo3 := env3.tonemap_exposure
	Daemmerung.menue_umgebung(env3, 1.0)
	_check(env3.tonemap_exposure < expo3 and float(Daemmerung.MENUE["licht"]) > 1.0
		and float(Daemmerung.MENUE["aufheller"]) > 0.0, "Menü-Kulisse: dunkler, Feuer kräftiger, Party bleibt aufgehellt")
	var env4 := Environment.new()
	Stil3D.umgebung(env4, Color.WHITE, 0.4)
	Daemmerung.menue_umgebung(env4, (load("res://autoload/settings.gd") as GDScript).get_script_constant_map()["HELLIGKEITEN"][2])
	_check(env4.tonemap_exposure > env3.tonemap_exposure, "Menü-Kulisse: Heller wirkt")
	var env2 := Environment.new()
	Stil3D.umgebung(env2, Color.WHITE, 0.4)
	Daemmerung.dungeon_umgebung(env2, BiomStil.fuer(Enums.Biome.CAVE))
	_check(env2.fog_enabled and env2.adjustment_saturation < 1.08, "Dungeon: Dunst an, Farben gedämpft")


## Karten-Varianten (BiomStil.fuer_karte): gleiche Karte = gleiche
## Abwandlung, verschiedene Präfixe/Suffixe messbar verschieden, nur PAL-
## Namen in den Tabellen, Streu-Deko und Partikel bekannt.
func _test_karten_varianten() -> void:
	print("Karten-Varianten:")
	_check(BiomStil.PRAEFIX_STIMMUNG.size() == CardFactory.NAME_PREFIXES.size(),
		"je Präfix eine Stimmung (%d)" % BiomStil.PRAEFIX_STIMMUNG.size())
	_check(BiomStil.SUFFIX_STIMMUNG.size() == CardFactory.NAME_SUFFIXES.size(),
		"je Suffix eine Stimmung (%d)" % BiomStil.SUFFIX_STIMMUNG.size())
	var pal_ok := true
	var deko_ok := true
	var partikel_ok := true
	for wirkung: Dictionary in BiomStil.PRAEFIX_STIMMUNG + BiomStil.SUFFIX_STIMMUNG:
		for k in wirkung.get("misch", {}):
			pal_ok = pal_ok and Stil3D.PAL.has(wirkung["misch"][k][0])
		for art in wirkung.get("streu", []):
			deko_ok = deko_ok and art in BiomKulisse.DEKO
		for art in wirkung.get("kronen", []):
			deko_ok = deko_ok and art in BiomKulisse.KRONEN
		var setze: Dictionary = wirkung.get("setze", {})
		if setze.has("partikel"):
			partikel_ok = partikel_ok and setze["partikel"] in BiomStil.PARTIKEL_ARTEN
		if setze.has("pfuetze_farbe"):
			pal_ok = pal_ok and Stil3D.PAL.has(setze["pfuetze_farbe"])
	for ton in BiomStil.SEED_TOENE:
		pal_ok = pal_ok and Stil3D.PAL.has(ton)
	_check(pal_ok, "Varianten mischen nur PAL-Farben")
	_check(deko_ok, "Streu-Deko und Kronen der Varianten sind bekannte Bauteile")
	_check(partikel_ok, "Partikel der Varianten sind bekannte Arten")
	var karte := DungeonCard.new()
	karte.biome = Enums.Biome.RUINS
	karte.seed = 4242
	karte.name_teile = [0, 1, 8]
	var a := BiomStil.fuer_karte(karte)
	var b := BiomStil.fuer_karte(karte)
	_check(_stil_abstand(a, b) == 0.0 and a["streu"] == b["streu"] and a["kulisse"] == b["kulisse"],
		"gleiche Karte = gleiche Abwandlung")
	var grund := BiomStil.fuer(Enums.Biome.RUINS)
	_check(_stil_abstand(a, grund) > 0.05, "Variante weicht sichtbar vom Biom-Stil ab")
	# Jeder Präfix (bei festem Suffix) und jeder Suffix (bei festem Präfix) ist
	# von jedem anderen messbar verschieden.
	var min_p := INF
	for p1 in BiomStil.PRAEFIX_STIMMUNG.size():
		for p2 in range(p1 + 1, BiomStil.PRAEFIX_STIMMUNG.size()):
			min_p = minf(min_p, _stil_abstand(BiomStil.variante(Enums.Biome.CAVE, [p1, 0, 4], 7),
				BiomStil.variante(Enums.Biome.CAVE, [p2, 0, 4], 7)))
	_check(min_p > 0.05, "alle Präfixe messbar verschieden (kleinster Abstand %.3f)" % min_p)
	var min_s := INF
	for s1 in BiomStil.SUFFIX_STIMMUNG.size():
		for s2 in range(s1 + 1, BiomStil.SUFFIX_STIMMUNG.size()):
			min_s = minf(min_s, _stil_abstand(BiomStil.variante(Enums.Biome.CAVE, [2, 0, s1], 7),
				BiomStil.variante(Enums.Biome.CAVE, [2, 0, s2], 7)))
	_check(min_s > 0.05, "alle Suffixe messbar verschieden (kleinster Abstand %.3f)" % min_s)
	var seed_a := BiomStil.variante(Enums.Biome.FOREST, [], 1)
	var seed_b := BiomStil.variante(Enums.Biome.FOREST, [], 2)
	var seed_c := BiomStil.variante(Enums.Biome.FOREST, [], 3)
	_check(_stil_abstand(seed_a, seed_b) + _stil_abstand(seed_b, seed_c) > 0.0
		and _farb_abstand(seed_a["wand"], grund["wand"]) < 0.5,
		"ohne Namensteile nur ein kleiner Seed-Farbversatz")
	var blutig := BiomStil.variante(Enums.Biome.FOREST, [3, 0, 0], 1)
	_check((blutig["fuge"] as Color).r > (blutig["fuge"] as Color).g * 1.5 and float(blutig["pfuetzen"]) > 0.3,
		"Blutiger: rötliche Fugen und Lachen")
	var moosig := BiomStil.variante(Enums.Biome.CRYPT, [5, 0, 4], 1)
	_check(float(moosig["moos_wand"]) > 0.3 and float(moosig["bewuchs"]) > 0.3, "Moosiger: Bewuchs auch in der Krypta")
	var still := BiomStil.variante(Enums.Biome.CAVE, [6, 0, 4], 1)
	_check(float(still["partikel_menge"]) < 0.2, "Stiller und der Stille: kaum Partikel")
	var finster := BiomStil.variante(Enums.Biome.FOREST, [2, 0, 7], 1)
	_check(float(finster["licht_energie"]) < float(BiomStil.fuer(Enums.Biome.FOREST)["licht_energie"]) * 0.7,
		"der Finsternis: dunkler")
	var angst := BiomStil.variante(Enums.Biome.FOREST, [2, 0, 6], 1)
	_check(float(angst["laterne_flackern"]) > 0.9, "der Angst: flackernde Laterne")
	var glut := BiomStil.variante(Enums.Biome.FOREST, [2, 0, 8], 1)
	_check(glut["partikel"] == "glut" and float(glut["fackel_anteil"]) > 1.2, "der Glut: Funken, mehr Fackeln")
	var gier := BiomStil.variante(Enums.Biome.FOREST, [2, 0, 3], 1)
	_check("muenzen" in gier["streu"] and _farb_abstand(gier["fuge"], Stil3D.farbe("gold")) < 0.2,
		"der Gier: Goldglanz in den Fugen, Münzen")
	var zerkl := BiomStil.variante(Enums.Biome.RUINS, [1, 0, 4], 1)
	_check(float(zerkl["wand_zacken"]) > 0.3 and "bruchkante" in zerkl["kulisse"]["kronen"]
		and float(zerkl["risse"]) > 0.6, "Zerklüfteter: Risse, zackige Wände, Kronen-Bruch")
	var vergessen := BiomStil.variante(Enums.Biome.RUINS, [4, 0, 4], 1)
	_check("spinnweben" in vergessen["streu"] and vergessen["partikel"] == "staub", "Vergessener: Spinnweben und Staub")
	# Die Abwandlung lässt die Biom-Tabelle selbst unangetastet.
	_check((BiomStil.DATEN[Enums.Biome.RUINS]["kulisse"]["kronen"] as Array).size() == 4
		and BiomStil.fuer(Enums.Biome.RUINS)["streu"].is_empty(), "Biom-Datensatz bleibt unverändert")
	for art in ["spinnweben", "blutlache", "muenzen"]:
		var bs := BiomKulisse.deko(art, grund)
		var aabb := bs.mesh().get_aabb()
		_check(not bs.ist_leer() and aabb.position.y > -0.05 and aabb.end.y < 0.8
			and (art in BiomKulisse.FLACH) == (art != "spinnweben"),
			"Streu-Deko %s gebacken (Netz nur in breiten Zellen)" % art)
	for art in ["glut", "staub"]:
		var p := WeltMaterial.partikel(art, Color.WHITE, 0.5)
		var voll := WeltMaterial.partikel(art, Color.WHITE)
		_check(p.amount >= 4 and p.amount < voll.amount, "Partikel %s mit Menge" % art)
		p.free()
		voll.free()
	_check(WeltBau.wand_hoehe(Vector2i(3, 4)) == WeltBau.wand_hoehe(Vector2i(3, 4), 0.0), "Wandhöhe ohne Zacken unverändert")


static func _farb_abstand(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)


## Summe der Unterschiede über Farben und Zahlwerte zweier Stile.
static func _stil_abstand(a: Dictionary, b: Dictionary) -> float:
	var summe := 0.0
	for k in a:
		if not b.has(k):
			continue
		if a[k] is Color:
			summe += _farb_abstand(a[k], b[k])
		elif a[k] is float or a[k] is int:
			summe += absf(float(a[k]) - float(b[k]))
		elif a[k] is String and a[k] != b[k]:
			summe += 1.0
		elif a[k] is Array and a[k] != b[k] and k != "variante":
			summe += 0.5
		elif a[k] is Dictionary and a[k] != b[k]:
			summe += 0.5
	return summe


func _test_wand_hoehe() -> void:
	print("Wandhöhe:")
	var alle_im_rahmen := true
	var verschieden := {}
	for y in 40:
		for x in 40:
			var h := WeltBau.wand_hoehe(Vector2i(x, y))
			alle_im_rahmen = alle_im_rahmen and h >= 0.86 and h <= 1.26
			verschieden[snappedf(h, 0.001)] = true
	_check(alle_im_rahmen, "Höhe immer zwischen 0.86 und 1.26")
	_check(verschieden.size() >= 5, "Höhen-Jitter erzeugt mehrere Stufen (%d)" % verschieden.size())
	_check(is_equal_approx(WeltBau.wand_hoehe(Vector2i(7, 3)), WeltBau.wand_hoehe(Vector2i(7, 3))),
		"Höhe deterministisch je Zelle")
	# Sicht-Regel: verdeckende Wände senken sich auf einen dunklen Stumpf.
	var voll := WeltBau.wand_hoehe(Vector2i(7, 3))
	_check(is_equal_approx(WeltBau.stand_hoehe(1.0, voll), voll)
		and is_equal_approx(WeltBau.stand_hoehe(0.0, voll), WeltBau.STUMPF_HOEHE),
		"Wand steht in voller Höhe, abgesenkt bleibt ein Stumpf (%.2f » %.2f)" % [voll, WeltBau.STUMPF_HOEHE])
	var steigt := true
	for k in 10:
		steigt = steigt and WeltBau.stand_hoehe(k / 10.0, voll) < WeltBau.stand_hoehe((k + 1) / 10.0, voll)
	_check(steigt and WeltBau.stand_weich(0.5) == 0.5 and WeltBau.stand_weich(0.1) < 0.1,
		"Absenken läuft stetig und fährt weich an")
	_check(WeltBau.STUMPF_HOEHE >= 0.05 and WeltBau.STUMPF_HOEHE <= 0.25 and WeltBau.STUMPF_TON < 0.85
		and "1.0 - dunkel" in WeltMaterial.WAND_CODE and "dunkel = INSTANCE_CUSTOM.r" in WeltMaterial.WAND_CODE,
		"Stumpf bleibt als niedrige, dunklere Mauer stehen (nie ganz weg; Abdunklung je Instanz)")


func _test_licht_pool() -> void:
	print("Licht-Pool:")
	_check(WeltBau.POOL_GROESSE + 1 <= 8, "Laterne + Pool unter 8 Lichtern pro Objekt")
	var orte: Array[Vector3] = [Vector3(10, 0, 0), Vector3(1, 0, 0), Vector3(30, 0, 0), Vector3(0, 0, 2),
		Vector3(3, 0, 3), Vector3(-5, 0, 0), Vector3(0, 0, -7), Vector3(8, 0, 8)]
	var wahl := WeltBau.pool_auswahl(orte, Vector3.ZERO, 3, 13.0)
	_check(wahl == [1, 3, 4], "die drei nächsten aufsteigend (%s)" % [wahl])
	var weit := WeltBau.pool_auswahl(orte, Vector3.ZERO, 20, 13.0)
	_check(weit.size() == 7 and not weit.has(2), "nur innerhalb der Reichweite (%d)" % weit.size())
	var leer: Array[Vector3] = []
	_check(WeltBau.pool_auswahl(leer, Vector3.ZERO, 6, 13.0).is_empty(), "keine Fackeln » kein Licht")


func _test_hopser() -> void:
	print("Lauf-Hopser:")
	var p := 0.0
	for i in 10:
		p = WeltBau.naechster_hopser(p, true, 0.05)
	_check(p > 1.0, "beim Laufen läuft die Phase weiter (%.2f)" % p)
	for i in 30:
		p = WeltBau.naechster_hopser(p, false, 0.05)
	_check(is_equal_approx(p, ceilf(p)), "im Stand landet der Held (Phase ganzzahlig: %.3f)" % p)
	var fest := p
	p = WeltBau.naechster_hopser(p, false, 0.05)
	_check(is_equal_approx(p, fest), "im Stand bleibt er am Boden")


func _test_fasen_box() -> void:
	print("Fasen-Box:")
	var mesh := WeltMaterial.fasen_box(Vector3(1.0, 0.12, 1.0), 0.035)
	var aabb := mesh.get_aabb()
	_check(aabb.size.is_equal_approx(Vector3(1.0, 0.12, 1.0)), "Maße wie angegeben (%s)" % aabb.size)
	var arrays := mesh.surface_get_arrays(0)
	var ecken: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normalen: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	# 6 Flächen + 12 Fasen (je 2 Dreiecke) + 8 Ecken = 44 Dreiecke.
	_check(ecken.size() == 44 * 3, "44 Dreiecke (%d Ecken)" % ecken.size())
	var aussen := true
	for i in range(0, ecken.size(), 3):
		var mitte := (ecken[i] + ecken[i + 1] + ecken[i + 2]) / 3.0
		aussen = aussen and normalen[i].dot(mitte) > 0.0 and is_equal_approx(normalen[i].length(), 1.0)
	_check(aussen, "alle Normalen zeigen nach außen")


func _test_fackel() -> void:
	print("Fackel:")
	var mit := FigurenBau.fackel()
	_check(mit.has_meta("licht") and not mit.find_children("*", "OmniLight3D", true, false).is_empty(),
		"Menü/Kampf-Fackel trägt ihr Licht")
	# Weiches Toon-Licht: Menü/Kampf-Fackeln brauchen flacheren Abfall und
	# Energie-Ausgleich, sonst verschwinden ihre warmen Flecken.
	var licht: OmniLight3D = mit.get_meta("licht")
	_check(licht.omni_attenuation < 1.0 and Stil3D.PUNKTLICHT_AUSGLEICH > 1.0,
		"Menü/Kampf-Fackel mit flachem Abfall und Energie-Ausgleich")
	var dungeon := FigurenBau.fackel(false, true)
	_check(not dungeon.has_meta("licht") and dungeon.find_children("*", "OmniLight3D", true, false).is_empty(),
		"Dungeon-Fackel ohne Eigenlicht (Licht-Pool)")
	_check(dungeon.get_child_count() > mit.get_child_count() - 1, "Dungeon-Fackel hat einen Wandhalter")
	mit.free()
	dungeon.free()


func _test_shader_code() -> void:
	print("Wand- und Kontur-Shader:")
	# Verdeckende Wände senken sich ab (Sicht-Regel) — das frühere Punktraster
	# (Screen-Door) ist aus Wand und Kontur verschwunden, auch im Schaukasten.
	_check(not "INSTANCE_CUSTOM" in Stil3D.KONTUR_CODE and not "discard" in Stil3D.KONTUR_CODE,
		"Kontur ohne Instanzdaten und ohne Punktraster")
	_check(not "discard" in WeltMaterial.WAND_CODE and not "bayer" in WeltMaterial.WAND_CODE
		and not "ALPHA" in WeltMaterial.WAND_CODE and not "INSTANCE_CUSTOM.a" in WeltMaterial.WAND_CODE,
		"Wand bleibt opak: kein Punktraster, keine Transparenz")
	var schaukasten := FileAccess.get_file_as_string("res://scripts/stil3d/stil_showcase.gd")
	_check(schaukasten.contains("WeltBau.stand_hoehe") and schaukasten.contains("WeltBau.STUMPF_TON")
		and not schaukasten.contains("DECKKRAFT"), "Schaukasten: Wände senken sich wie im Dungeon")
	_check("ATTENUATION" in Stil3D.TOON_LICHT and "stufe * ATTENUATION" in Stil3D.TOON_LICHT,
		"Toon-Stufen nur auf N·L, Abschwächung weich")


func _test_bausatz() -> void:
	print("Bausatz:")
	var box := Stil3D.box(0.4, 0.2, 0.3)
	var dick: BoxMesh = Bausatz.aufgeblaeht(box, 0.02)
	_check(dick.size.is_equal_approx(Vector3(0.44, 0.24, 0.34)) and box.size.is_equal_approx(Vector3(0.4, 0.2, 0.3)),
		"Hülle: Box um 2·Dicke größer, Original unverändert")
	var spitze: CylinderMesh = Bausatz.aufgeblaeht(Stil3D.kegel(0.2, 0.5), 0.02)
	_check(is_zero_approx(spitze.top_radius) and is_equal_approx(spitze.bottom_radius, 0.22),
		"Hülle: Kegelspitze bleibt spitz")
	var b := Bausatz.new()
	b.teil(Stil3D.box(0.2, 0.2, 0.2), Color("e8b44a"), Vector3(1, 0, 0))
	b.teil(Stil3D.kugel(0.1), Color("ff9a3a"), Vector3(0, 0.5, 0), Vector3.ZERO, false, 1.0)
	var mesh := b.mesh()
	var farben: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var leuchtet := false
	var normal := false
	for f in farben:
		leuchtet = leuchtet or is_zero_approx(f.a)
		normal = normal or is_equal_approx(f.a, 1.0)
	_check(leuchtet and normal, "Vertex-Alpha trägt das Leuchten (0 = volles Leuchten)")
	_check(absf(farben[0].r - Color("e8b44a").r) < 0.01, "Vertexfarbe bleibt sRGB (Godot wandelt COLOR selbst)")
	_check(mesh.get_aabb().position.x < 0.0 and mesh.get_aabb().end.x > 1.09, "Teile an ihrer Position gebacken")
	var huelle := b.huelle()
	_check(huelle != null and huelle.get_aabb().end.x > 1.11, "Hülle nur aus Kontur-Teilen, aufgebläht")
	var knoten := b.knoten("Test")
	_check(knoten.get_child_count() == 2, "ein Objekt = Körper + Hülle (zwei Zeichenaufrufe)")
	knoten.free()


func _test_kulisse() -> void:
	print("Biom-Kulisse:")
	for biom in Enums.Biome.values():
		var stil := BiomStil.fuer(biom)
		var kulisse: Dictionary = stil.get("kulisse", {})
		_check(String(kulisse.get("saeule", "")) in BiomKulisse.SAEULEN, "Biom %d: Hallen-Säule bekannt" % biom)
		var kronen: Array = kulisse.get("kronen", [])
		_check(not kronen.is_empty() and kronen.all(func(k: String) -> bool: return k in BiomKulisse.KRONEN),
			"Biom %d: Kronen bekannt" % biom)
		var anteil := float(kulisse.get("krone_anteil", 0.0))
		_check(anteil > 0.0 and anteil <= 0.5, "Biom %d: nur ein Teil der Wände trägt Kronen (%.2f)" % [biom, anteil])
		var varianten: Dictionary = kulisse.get("deko_varianten", {})
		for art in stil["deco"]:
			var liste: Array = varianten.get(art, [])
			_check(not liste.is_empty() and liste.all(func(v: String) -> bool: return v in BiomKulisse.DEKO),
				"Biom %d: Deko-Art %s hat Biom-Varianten" % [biom, art])
		var saeule := BiomKulisse.saeule(stil)
		var aabb := (saeule.get_child(0) as MeshInstance3D).mesh.get_aabb()
		_check(aabb.end.y > 3.5 and aabb.position.y > -0.05,
			"Biom %d: Hallen-Säule steht und ist hoch (%.1f)" % [biom, aabb.end.y])
		saeule.free()
	var stil := BiomStil.fuer(Enums.Biome.FOREST)
	for art in BiomKulisse.KRONEN:
		var b := BiomKulisse.krone(art, stil)
		var aabb := b.mesh().get_aabb()
		_check(not b.ist_leer() and b.hat_huelle() and b.dreiecke() < 3000,
			"Krone %s gebacken mit Kontur (%d Dreiecke)" % [art, b.dreiecke()])
		_check(aabb.position.x >= -0.62 and aabb.end.x <= 0.62 and aabb.position.z >= -0.62
			and aabb.end.z <= 0.62 and aabb.position.y > -0.05, "Krone %s bleibt auf ihrer Wand" % art)
	for art in BiomKulisse.DEKO:
		var b := BiomKulisse.deko(art, stil)
		var aabb := b.mesh().get_aabb()
		_check(not b.ist_leer() and b.dreiecke() < 3000, "Deko %s gebacken (%d Dreiecke)" % [art, b.dreiecke()])
		_check(aabb.position.x >= -0.5 and aabb.end.x <= 0.5 and aabb.position.z >= -0.5
			and aabb.end.z <= 0.5 and aabb.position.y > -0.05, "Deko %s bleibt im Feld (%s)" % [art, aabb])
		if art in BiomKulisse.FLACH:
			_check(aabb.end.y <= 0.36, "flache Deko %s bleibt niedrig (%.2f)" % [art, aabb.end.y])
	var krypta := BiomStil.fuer(Enums.Biome.CRYPT)
	var schmal_ok := true
	var verschieden := {}
	for i in 60:
		var zelle := Vector2i(i * 3, i * 7)
		var v := BiomKulisse.deko_variante(krypta, "grabstein", zelle, true)
		schmal_ok = schmal_ok and v in BiomKulisse.FLACH
		verschieden[BiomKulisse.deko_variante(krypta, "grabstein", zelle, false)] = true
	_check(schmal_ok, "schmale Gänge bekommen nur flache Deko (Weg bleibt frei)")
	_check(verschieden.size() >= 2, "breite Zellen streuen die Varianten (%d)" % verschieden.size())
	_check(BiomKulisse.deko_variante(krypta, "grabstein", Vector2i(4, 4), false)
		== BiomKulisse.deko_variante(krypta, "grabstein", Vector2i(4, 4), false), "Variante deterministisch je Zelle")
	_check(BiomKulisse.deko_variante(krypta, "unbekannt", Vector2i.ZERO, false) == "",
		"unbekannte Art » Einzelstück (FigurenBau.deko)")


func _test_kronen_wahl() -> void:
	print("Kronen-Auswahl:")
	var mit := 0
	var varianten_ok := true
	for y in 50:
		for x in 50:
			if WeltBau.hat_krone(Vector2i(x, y), 0.3):
				mit += 1
			var v := WeltBau.kronen_variante(Vector2i(x, y), 4)
			varianten_ok = varianten_ok and v >= 0 and v < 4
	var anteil := float(mit) / 2500.0
	_check(absf(anteil - 0.3) < 0.05, "Anteil der Kronen folgt dem Biom-Wert (%.2f)" % anteil)
	_check(varianten_ok, "Varianten-Index im Bereich")
	_check(WeltBau.hat_krone(Vector2i(9, 2), 0.3) == WeltBau.hat_krone(Vector2i(9, 2), 0.3), "deterministisch")


## Boss-Ebene wie der Generator sie baut: Gang (3 breit) mündet mittig in
## einen 9×9-Raum — hier von Hand nachgebaut (ohne Generator/Autoloads).
func _test_boss_raum() -> void:
	print("Boss-Arena:")
	var map := DungeonMap.new()
	map.width = 42
	map.height = 13
	map.cells.resize(map.width * map.height)
	for x in range(3, 31):
		for y in range(5, 8):
			map.set_floor(Vector2i(x, y))
	for x in range(31, 40):
		for y in range(2, 11):
			map.set_floor(Vector2i(x, y))
	map.has_boss = true
	map.boss_cell = Vector2i(37, 6)
	var raum := WeltBau.boss_raum(map)
	_check(raum == Rect2i(31, 2, 9, 9), "Raum aus dem Grundriss gelesen (%s)" % raum)
	var schalen := WeltBau.boss_schalen(map, raum)
	_check(schalen.size() == 6 and Vector2i(31, 2) in schalen and Vector2i(39, 10) in schalen
		and Vector2i(31, 4) in schalen and Vector2i(31, 8) in schalen, "vier Ecken + Eingang flankiert (%s)" % [schalen])
	_check(not map.boss_cell in schalen and not Vector2i(31, 6) in schalen, "nie auf Boss oder in der Mündung")
	_check(WeltBau.boss_eingang(map, raum) == Vector2i(30, 6), "Eingang = Gangzelle vor der Mündung")
	var ohne := DungeonMap.new()
	_check(WeltBau.boss_raum(ohne).size == Vector2i.ZERO, "ohne Boss keine Arena")


func _test_ziel_modelle() -> void:
	print("Ziel-Modelle (gebacken):")
	var modelle := {"Truhe": FigurenBau.truhe(Color.RED), "Tresor": FigurenBau.tresor(),
		"Risikotruhe": FigurenBau.risikotruhe(), "Schrein": FigurenBau.schrein(Color.GREEN),
		"Altar": FigurenBau.altar(), "Feuerschale": FigurenBau.feuerschale(), "Banner": FigurenBau.banner()}
	for name in modelle:
		var n: Node3D = modelle[name]
		var meshes := n.find_children("*", "MeshInstance3D", true, false)
		_check(meshes.size() <= 4, "%s: höchstens 4 Zeichenaufrufe (%d)" % [name, meshes.size()])
		n.free()
	var schrein := FigurenBau.schrein(Color.BLUE)
	_check(schrein.has_meta("kristall"), "Schrein trägt einen schwebenden Kristall")
	schrein.free()
	# Kronen sinken mit ihrer Wand ein (Sicht-Regel), statt zu dithern: die
	# Kulisse braucht weder Instanzdaten noch ausgelassene Bildpunkte.
	_check(not "INSTANCE_CUSTOM" in WeltMaterial.KULISSE_CODE and not "discard" in WeltMaterial.KULISSE_CODE,
		"Kulisse (Deko, Wandkronen) ohne Instanzdaten und ohne Punktraster")
	_check("blend_add" in WeltMaterial.SAEULE_CODE and "rausch" in WeltMaterial.SAEULE_CODE,
		"Lichtsäule additiv mit Dither gegen Banding")


func _test_kampfhalle() -> void:
	print("Kampfhalle:")
	var saeulen := KampfHalle.saeulen_stellen()
	_check(saeulen.size() == KampfHalle.SAEULEN_WINKEL.size(), "eine Stelle je Säulenwinkel")
	_check(saeulen.all(func(p: Vector3) -> bool: return p.z < -4.0),
		"Säulen nur auf dem hinteren Bogen (z < -4, nie hinter dem Befehlsmenü)")
	_check(saeulen.all(func(p: Vector3) -> bool:
		return is_equal_approx(p.distance_to(KampfHalle.MITTE), KampfHalle.SAEULEN_RADIUS)),
		"Säulen stehen auf dem Kreisbogen um die Mitte")
	_check(KampfHalle.FACKEL_SAEULEN.all(func(i: int) -> bool: return i >= 0 and i < saeulen.size()),
		"Fackeln hängen an vorhandenen Säulen")
	_check(KampfHalle.LICHT_BUDGET["fackeln"] == KampfHalle.FACKEL_SAEULEN.size()
		and KampfHalle.LICHT_BUDGET["effekte"] >= 1,
		"Licht-Budget passt zu Fackeln und Effekt-Pool")
	_check(KampfHalle.licht_summe() <= KampfHalle.MAX_LICHTER,
		"höchstens 8 Punkt-/Spotlichter je Objekt (%d)" % KampfHalle.licht_summe())
	_check(KampfHalle.licht_summe(KampfHalle.FIGUR_LICHT_BUDGET) <= KampfHalle.MAX_LICHTER
		and KampfHalle.HALLE_EBENE & KampfHalle.FIGUR_EBENE == 0,
		"Figuren: höchstens 8 Lichter (Randlicht statt Boss-Spot), getrennte Render-Ebenen")
	# Wendet sich ein Teil zur Mitte, zeigt seine +z-Achse dorthin.
	var stelle := saeulen[1]
	var vorn := Basis(Vector3.UP, KampfHalle.zur_mitte(stelle)) * Vector3.BACK
	_check(vorn.dot((KampfHalle.MITTE - stelle).normalized()) > 0.99, "zur_mitte dreht +z zur Hallenmitte")
	var kulisse := KampfHalle.kulisse_stellen()
	_check(kulisse.size() == KampfHalle.KULISSE_ANZAHL, "Kulissen-Ring vollständig")
	_check(kulisse.all(func(k: Dictionary) -> bool:
		return (k["pos"] as Vector3).distance_to(KampfHalle.MITTE) > KampfHalle.SAEULEN_RADIUS + 1.5),
		"Kulisse steht hinter den Säulen")
	_check(str(kulisse) == str(KampfHalle.kulisse_stellen()), "Kulissen-Stellen sind deterministisch")
	for biom in Enums.Biome.values():
		var stil := BiomStil.fuer(biom)
		var normal := KampfHalle.stimmung(stil, 0)
		var boss := KampfHalle.stimmung(stil, 1)
		var phase3 := KampfHalle.stimmung(stil, 3)
		_check(float(normal["boss_spot"]) == 0.0 and float(boss["boss_spot"]) > 0.0,
			"Biom %d: roter Boss-Spot nur im Bosskampf" % biom)
		_check(float(normal["boss_rand"]) == 0.0 and float(boss["boss_rand"]) > 0.0
			and float(phase3["boss_rand"]) >= float(boss["boss_rand"]), "Biom %d: rotes Randlicht nur im Bosskampf" % biom)
		# Führungslicht der Figuren bleibt fast neutral (Boss in Eigenfarben):
		# Grün- und Blauanteil des Spots höchstens um ein Drittel unter Rot.
		var spot3: Color = phase3["spot"]
		_check(spot3.g >= spot3.r * 0.66 and spot3.b >= spot3.r * 0.58,
			"Biom %d: Spot färbt den Boss nicht um (%s)" % [biom, spot3])
		_check(float(boss["sonne_energie"]) < float(normal["sonne_energie"])
			and float(boss["spot_energie"]) < float(normal["spot_energie"])
			and float(boss["fackeln"]) < float(normal["fackeln"]), "Biom %d: Boss-Halle dunkelt ab" % biom)
		_check([normal, boss, phase3].all(func(w: Dictionary) -> bool:
			return float(w["ambient_energie"]) >= KampfHalle.MIN_UMGEBUNG),
			"Biom %d: Umgebung bleibt hell genug (nichts versinkt im Dunkeln)" % biom)
		# Roter Spot tönt den Boss, färbt ihn nicht um; das Siegel unter den
		# Gegnerwerten bleibt gedämpft (Review Paket 3: Golem wurde rosa).
		_check(float(phase3["boss_spot"]) <= 3.0 and float(phase3["siegel_staerke"]) <= 0.6,
			"Biom %d: Boss-Spot und Siegel bleiben dezent" % biom)
		var rot := func(c: Color) -> float: return c.r - (c.g + c.b) * 0.5
		_check(rot.call(phase3["ambient"]) > rot.call(boss["ambient"]) and rot.call(boss["ambient"])
			> rot.call(normal["ambient"]), "Biom %d: jede Boss-Stufe färbt die Halle röter" % biom)
		var halle := BiomKulisse.hallen_kulisse(stil, kulisse)
		_check(not halle.ist_leer() and halle.hat_huelle(), "Biom %d: Kulissen-Ring gebacken mit Kontur" % biom)
		# Felsen dürfen leicht einsinken, nichts hängt tief unter dem Boden.
		_check(halle.mesh().get_aabb().position.y > -0.2, "Biom %d: Kulisse steht auf dem Boden" % biom)
		var saeule := BiomKulisse.saeule_bausatz(stil, KampfHalle.SAEULEN_HOEHE)
		_check(saeule.hat_huelle() and BiomKulisse.SAEULE_RADIUS.has(stil["kulisse"]["saeule"]),
			"Biom %d: Hallen-Säule mit Kontur und Fackel-Abstand" % biom)
	_check("ATTENUATION" in WeltMaterial.ARENA_CODE and "mitte" in WeltMaterial.ARENA_CODE,
		"Arena-Boden mit Toon-Licht und Lichtinsel zur Mitte")


func _test_schweif() -> void:
	print("Projektil-Schweif:")
	var punkte := PackedVector3Array([Vector3(0, 1, 0), Vector3(-0.2, 1, 0.1), Vector3(-0.4, 1, 0.2),
		Vector3(-0.6, 1, 0.3)])
	var auge := Vector3(0, 6, 8.5)
	var ecken := Schweif.band(punkte, auge, 0.3)
	_check(ecken.size() == punkte.size() * 2, "zwei Ecken je Stützpunkt")
	_check(is_equal_approx(ecken[0].distance_to(ecken[1]), 0.3), "Kopf in voller Breite")
	_check(ecken[6].distance_to(ecken[7]) < 0.001, "Ende läuft spitz aus")
	var quer := (ecken[0] - ecken[1]).normalized()
	_check(absf(quer.dot((punkte[0] - punkte[1]).normalized())) < 0.01, "Band liegt quer zur Flugrichtung")
	_check(Schweif.band(PackedVector3Array([Vector3.ZERO]), auge, 0.3).is_empty(), "ein Punkt » kein Band")
	_check("blend_mix" in Schweif.SHADER_CODE and not "blend_add" in Schweif.SHADER_CODE,
		"Schweif gemischt (additiv würde auf hellem Boden weiß)")


func _test_gold() -> void:
	print("Güldene (echtes Gold):")
	var toon := Stil3D.material(Stil3D.farbe("fell"), 0)
	var gold := Stil3D.gold(toon)
	_check(gold == Stil3D.gold(toon), "Gold-Material je Ausgangsmaterial gecacht")
	_check(gold.next_pass == toon.next_pass and Stil3D.ist_kontur(gold.next_pass), "Kontur bleibt erhalten")
	_check(gold.get_shader_parameter("farbe") == toon.get_shader_parameter("farbe"), "Grundfarbe übernommen")
	_check("SPECULAR_LIGHT" in Stil3D.GOLD_CODE and "mix(grund, g" in Stil3D.GOLD_CODE
		and not "blend_add" in Stil3D.GOLD_CODE, "Albedo-Lerp zu Gold + Glanzstufe, kein Additiv-Overlay")
	var figur := FigurenBau.schmuecken(FigurenBau.fuer_archetyp(&"wolf"), "", true)
	var gold_teile := 0
	var overlays := 0
	for mi in figur.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.material_override is ShaderMaterial and (m.material_override as ShaderMaterial).shader == gold.shader:
			gold_teile += 1
		if m.material_overlay != null:
			overlays += 1
		_check(not Stil3D.ist_toon(m.material_override), "kein Teil bleibt im normalen Toon")
	_check(gold_teile > 3 and overlays == 0, "Güldener Wolf aus Gold-Material, ohne Overlay (%d Teile)" % gold_teile)
	figur.free()


## Unterhalb der Wurzel keine Node-Skalierung (Kontur bliebe sonst ungleich).
func _ohne_skalierung(figur: Node3D) -> bool:
	for kind in figur.find_children("*", "Node3D", true, false):
		if not (kind is CPUParticles3D) and not (kind as Node3D).scale.is_equal_approx(Vector3.ONE):
			return false
	return figur.scale.is_equal_approx(Vector3.ONE)


func _test_gliederpuppe() -> void:
	print("Gliederpuppe (Figuren 2.0, Beispiel Troll):")
	var troll := FigurenBau.fuer_archetyp(&"troll")
	var glieder: Dictionary = troll.get_meta("glieder", {})
	_check(glieder.has("arm_r") and glieder.has("arm_l") and glieder.size() <= Gliederpuppe.MAX_GLIEDER,
		"benannte Pivots arm_r/arm_l, höchstens %d (%d)" % [Gliederpuppe.MAX_GLIEDER, glieder.size()])
	var teile := troll.find_children("*", "MeshInstance3D", true, false)
	_check(teile.size() <= 2 * (1 + glieder.size()),
		"je Teil Körper + Hülle: %d MeshInstances bei %d Pivots" % [teile.size(), glieder.size()])
	_check(_ohne_skalierung(troll), "keine Node-Skalierung (Größe 1.4 steckt im Mesh)")
	var daten := Gliederpuppe.cache_daten("troll|1.400|false|-")
	_check(not daten.is_empty() and int(daten["dreiecke"]) <= 6000,
		"Dreiecks-Budget Gegner höchstens 6000 (%d)" % int(daten.get("dreiecke", -1)))
	var zweiter := FigurenBau.fuer_archetyp(&"troll")
	_check((zweiter.get_child(0) as MeshInstance3D).mesh == (troll.get_child(0) as MeshInstance3D).mesh,
		"Mesh-Cache: gleiche Gegner teilen dieselben Meshes")
	var arm: Node3D = glieder["arm_r"]
	_check(arm.position.y > 0.8 and arm.position.y < 1.1, "Schultergelenk auf Figurhöhe x 1.4")
	# Animation: Angriff weicht ab, am Ende exakt Ruhe; Wurzel-Versatz zurück auf 0.
	var mitte := Gliederpuppe.beleben(troll, -1.0, 0.3)
	var aus_ruhe := not arm.rotation.is_equal_approx(arm.get_meta("ruhe"))
	_check(aus_ruhe and not mitte.is_zero_approx(), "Angriff hebt die Keule und neigt die Wurzel")
	var ende := Gliederpuppe.beleben(troll, -1.0, Gliederpuppe.dauer("troll"),
		Gliederpuppe.dauer("troll", "treffer"), false, Gliederpuppe.dauer("troll", "phase"))
	var alle_ruhe := ende.is_zero_approx()
	for glied_name in glieder:
		var g: Node3D = glieder[glied_name]
		alle_ruhe = alle_ruhe and g.rotation.is_equal_approx(g.get_meta("ruhe"))
	_check(alle_ruhe, "nach Angriff/Treffer/Phase exakt Ruhepose")
	_check(Gliederpuppe.dauer("troll") > 0.4 and Gliederpuppe.dauer("troll", "phase") > 1.0,
		"Animationstabelle: Angriff und Phasen-Pose je Profil")
	Gliederpuppe.beleben(troll, 1.3, -1.0, -1.0, true)
	_check(not arm.rotation.is_equal_approx(arm.get_meta("ruhe")), "Gehen schwingt die Arme")
	Gliederpuppe.ruhe(troll)
	_check(arm.rotation.is_equal_approx(arm.get_meta("ruhe")), "ruhe() setzt die Ruhepose")
	# Kampfbühne: Angriff startet an der steigenden Puls-Flanke.
	var e := {"puls_alt": 1.0, "aktion": -1.0, "treffer_t": -1.0, "phase_t": -1.0}
	Gliederpuppe.kampf_takt(e, troll, 0.0, 1.0, 0.016)
	_check(float(e["aktion"]) < 0.0, "Kampfbühne: ohne Puls kein Angriff")
	for i in 16:
		Gliederpuppe.kampf_takt(e, troll, 0.0, 1.05, 0.016)
	_check(float(e["aktion"]) > 0.2 and not arm.rotation.is_equal_approx(arm.get_meta("ruhe")),
		"Kampfbühne: Puls-Flanke startet die Angriffs-Pose")
	# Gesichts-Bausteine: Auge mit Pupille und Glanz (leuchtend), ohne Hülle.
	var b := Bausatz.new()
	Gliederpuppe.auge(b, Vector3(0, 1, 0.2), 0.05, {"iris": Stil3D.farbe("glut"), "iris_leuchten": 0.8})
	Gliederpuppe.braue(b, Vector3(0, 1.07, 0.2), 0.07, 1.0)
	Gliederpuppe.mund(b, Vector3(0, 0.9, 0.2), 0.08, "fies")
	var farben: PackedColorArray = b.mesh().surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var leuchtet := false
	for f in farben:
		leuchtet = leuchtet or f.a < 0.6
	_check(b.huelle() == null and leuchtet, "Gesicht ohne Hülle, Iris/Glanz leuchten über Vertex-Alpha")
	# Gold: alle Körperteile echtes Gold, Hüllen bleiben Kontur.
	var gold := FigurenBau.schmuecken(FigurenBau.fuer_archetyp(&"troll"), "", true)
	var gold_ok := true
	var huellen := 0
	for mi in gold.find_children("*", "MeshInstance3D", true, false):
		var mat := (mi as MeshInstance3D).material_override
		if Stil3D.ist_kontur(mat):
			huellen += 1
		else:
			gold_ok = gold_ok and mat is ShaderMaterial and (mat as ShaderMaterial).shader.code == Stil3D.GOLD_CODE
	_check(gold_ok and huellen >= 3, "Güldener Troll: Körper aus Gold, %d Hüllen unverändert" % huellen)
	for f in [troll, zweiter, gold]:
		f.free()


func _test_massstab() -> void:
	print("Maßstab im Mesh (Kontur gleich dick):")
	var b := Bausatz.new()
	b.massstab = 2.0
	b.teil(Stil3D.box(0.2, 0.2, 0.2), Color.WHITE, Vector3(0.5, 0, 0))
	var koerper := b.mesh().get_aabb()
	var huelle := b.huelle().get_aabb()
	_check(is_equal_approx(koerper.size.x, 0.4) and is_equal_approx(koerper.get_center().x, 1.0),
		"Bausatz.massstab skaliert Maße und Lage")
	_check(is_equal_approx(huelle.size.x - koerper.size.x, 2.0 * Stil3D.KONTUR_DICKE),
		"Hülle nach dem Skalieren aufgebläht: Kontur bleibt %.3f" % Stil3D.KONTUR_DICKE)
	var klein := FigurenBau.fuer_archetyp(&"wolf")
	var gross := FigurenBau.fuer_archetyp(&"wolf", {"massstab": 1.5})
	var h_klein := FigurenBau.umriss_lokal(klein).size.y
	var h_gross := FigurenBau.umriss_lokal(gross).size.y
	_check(absf(h_gross / h_klein - 1.5) < 0.03 and _ohne_skalierung(gross),
		"Grundkörper-Figur x1.5 ohne Node-Skalierung (%.2f > %.2f)" % [h_klein, h_gross])
	_check(is_equal_approx(float(gross.get_meta("groesse")), 1.5), "Meta groesse merkt den Faktor")
	var troll := FigurenBau.fuer_archetyp(&"troll")
	var boss := FigurenBau.fuer_archetyp(&"troll", {"boss": true, "massstab": 1.5})
	var r := FigurenBau.umriss_lokal(boss).size.y / FigurenBau.umriss_lokal(troll).size.y
	_check(r > 1.4 and _ohne_skalierung(boss), "Boss-Troll x1.5 im Mesh (Faktor %.2f)" % r)
	var daten := Gliederpuppe.cache_daten("troll|2.100|true|-")
	_check(not daten.is_empty() and int(daten["dreiecke"]) <= 12000,
		"Boss-Budget höchstens 12000 Dreiecke (%d)" % int(daten.get("dreiecke", -1)))
	for f in [klein, gross, troll, boss]:
		f.free()


func _test_schmuck() -> void:
	print("Rang- und Boss-Schmuck:")
	var elite := FigurenBau.schmuecken(FigurenBau.fuer_archetyp(&"fledermaus"), "elite", false)
	var boden: Array = elite.get_meta("boden_teile", [])
	_check(boden.size() == 1, "Elite: ein gebackener Leuchtring am Boden")
	FigurenBau.boden_halten(elite, 0.2)
	_check(not boden.is_empty() and is_equal_approx((boden[0] as Node3D).position.y, 0.015 - 0.2),
		"Ring bleibt am Boden, auch wenn die Figur schwebt")
	var ring_mi := (boden[0] as Node3D).get_child(0) as MeshInstance3D
	_check(ring_mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		and ring_mi.get_aabb().size.y < 0.3, "Ring flach (keine Pfütze) und ohne Schattenwurf")
	var strahl := FigurenBau.schmuecken(FigurenBau.fuer_archetyp(&"wolf"), "", false, "strahlend")
	var kontur_overlay := false
	var koerper_overlay := false
	for mi in strahl.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if Stil3D.ist_kontur(m.material_override):
			kontur_overlay = kontur_overlay or m.material_overlay != null
		else:
			koerper_overlay = koerper_overlay or m.material_overlay != null
	_check(koerper_overlay and not kontur_overlay, "Strahlend: Glanz nur auf Körpern, nie auf Konturen")
	var karte := FigurenBau.schmuecken(FigurenBau.fuer_archetyp(&"golem"), "", false, "karte")
	var rolle_hoch := false
	for teil in karte.get_meta("schmuck", []):
		if String((teil as Node).name).contains("karte_rolle"):
			rolle_hoch = (teil as Node3D).position.y > 1.1
	_check(not rolle_hoch, "Kartenhüter: Rolle auf dem Rücken, nicht über dem Kopf")
	var boss_wolf := FigurenBau.schmuecken(FigurenBau.fuer_archetyp(&"wolf", {"boss": true, "massstab": 1.1}),
		"", false, "", true)
	_check(boss_wolf.has_meta("boss_krone") and boss_wolf.find_child("Schmuck_boss_siegel", true, false) != null,
		"Boss: Krone und Bodensiegel")
	var koenig := FigurenBau.fuer_archetyp(&"koenigschleim", {"boss": true})
	var koenig_normal := FigurenBau.fuer_archetyp(&"koenigschleim")
	var kg: Dictionary = koenig.get_meta("glieder")
	var kn: Dictionary = koenig_normal.get_meta("glieder")
	_check(koenig.get_meta("hat_krone", false) and not koenig.has_meta("boss_krone")
		and ((kg["kerne"] as Node).get_child(0) as MeshInstance3D).mesh
			!= ((kn["kerne"] as Node).get_child(0) as MeshInstance3D).mesh,
		"König-Schleim als Boss: eigene Boss-Kerne (Siegelrot) im Kerne-Glied, keine Zusatzkrone")
	koenig_normal.free()
	var troll_boss := FigurenBau.fuer_archetyp(&"troll", {"boss": true, "massstab": 1.1})
	var krone: Node3D = troll_boss.get_meta("boss_krone")
	_check(krone != null and krone.is_inside_tree() == false and krone.get_parent() != null,
		"Gliederpuppe trägt die Boss-Krone am Kopf-Anker")
	var champ := FigurenBau.schmuecken(FigurenBau.fuer_archetyp(&"troll"), "champion", false)
	_check(champ.find_child("Schmuck_champion_hoerner", true, false) != null,
		"Champion: Hörnerstummel aus Segmentketten")
	for f in [elite, strahl, karte, boss_wolf, koenig, troll_boss, champ]:
		f.free()


## Gliederpuppe gültig: höchstens 5 Glieder, je Teil Körper + Hülle, keine
## Node-Skalierung, nach Angriff/Treffer/Phase exakt Ruhepose.
func _puppe_ok(f: Node3D) -> bool:
	var glieder: Dictionary = f.get_meta("glieder", {})
	if glieder.is_empty() or glieder.size() > Gliederpuppe.MAX_GLIEDER:
		return false
	var teile := 0
	for mi in f.find_children("*", "MeshInstance3D", true, false):
		if not String((mi as Node).get_parent().name).begins_with("Schmuck"):
			teile += 1
	if teile > 2 * (1 + glieder.size()) or not _ohne_skalierung(f):
		return false
	var anim := String(f.get_meta("anim", ""))
	if Gliederpuppe.profil(anim).is_empty():
		return false
	Gliederpuppe.beleben(f, 1.7, 0.2, 0.1, true, 0.4)
	var ende := Gliederpuppe.beleben(f, -1.0, Gliederpuppe.dauer(anim), Gliederpuppe.dauer(anim, "treffer"),
		false, Gliederpuppe.dauer(anim, "phase"))
	var ruhe := ende.is_zero_approx()
	for glied_name in glieder:
		var g: Node3D = glieder[glied_name]
		ruhe = ruhe and g.rotation.is_equal_approx(g.get_meta("ruhe"))
	return ruhe


func _test_zweibeiner() -> void:
	print("Zweibeiner 2.0 (Gliederpuppen, ZweibeinerBau):")
	var fehler: Array[String] = []
	var budget_fehler: Array[String] = []
	var dreh_fehler: Array[String] = []
	for id in ZweibeinerBau.ARTEN:
		var f := FigurenBau.fuer_archetyp(id)
		if not _puppe_ok(f):
			fehler.append(String(id))
		if not is_equal_approx(float(f.get_meta("drehung", 0.0)), 12.0):
			dreh_fehler.append(String(id))
		var key := "zb|%s|%.3f|false|-|-" % [id, float(ZweibeinerBau.GROESSE.get(id, 1.0))]
		var grenze := 12000 if id in [&"todesmeister", &"demonenkonig"] else 6000
		var dreiecke := int(Gliederpuppe.cache_daten(key).get("dreiecke", 99999))
		if dreiecke > grenze:
			budget_fehler.append("%s %d" % [id, dreiecke])
		f.free()
	_check(fehler.is_empty(), "alle %d Zweibeiner: Glieder, Hüllen, keine Skalierung, Ruhepose %s"
		% [ZweibeinerBau.ARTEN.size(), fehler])
	_check(budget_fehler.is_empty(), "Dreiecks-Budget Gegner 6000 / Boss 12000 %s" % [budget_fehler])
	_check(dreh_fehler.is_empty(), "Zweibeiner stehen im Kampf in 3/4-Ansicht (drehung 12) %s" % [dreh_fehler])
	# Mesh-Cache, Boss-Varianten, Anker am Kopf-Glied
	var a := FigurenBau.fuer_archetyp(&"skelett")
	var b := FigurenBau.fuer_archetyp(&"skelett")
	_check((a.get_child(0) as MeshInstance3D).mesh == (b.get_child(0) as MeshInstance3D).mesh,
		"Mesh-Cache: zwei Skelette teilen dieselben Meshes")
	_check((a.get_meta("glieder") as Dictionary).has("kiefer"), "Skelett hat einen beweglichen Kiefer")
	var tod := FigurenBau.fuer_archetyp(&"todesmeister", {"boss": true, "massstab": FigurenBau.KAMPF_BOSS_MASSSTAB})
	var tg: Dictionary = tod.get_meta("glieder")
	_check(tg.has("orbit") and tg.has("kopf") and tod.get_meta("hat_krone", false) and not tod.has_meta("boss_krone"),
		"Todesmeister: Orbit, Kopf-Glied, eigene Großkrone statt Zusatzkrone")
	var orbit: Node3D = tg["orbit"]
	Gliederpuppe.beleben(tod, 1.0)
	var w1 := orbit.rotation.y
	Gliederpuppe.beleben(tod, 2.0)
	_check(not is_equal_approx(w1, orbit.rotation.y), "Orbit dreht sich dauerhaft (Form 2)")
	var bandit := FigurenBau.fuer_archetyp(&"bandit", {"boss": true, "massstab": 1.5})
	_check(bandit.has_meta("boss_krone") and _ohne_skalierung(bandit), "Boss-Bandit: Boss-Krone, Größe im Mesh")
	var diener := FigurenBau.fuer_archetyp(&"toddiener", {"boss": true})
	var krone: Node3D = diener.get_meta("boss_krone")
	_check(krone.get_parent() == (diener.get_meta("glieder") as Dictionary)["kopf"],
		"Boss-Krone hängt am Kopf-Glied (nickt mit)")
	var hexe := FigurenBau.fuer_archetyp(&"hexenmeisterin")
	var kristall: Node3D = (hexe.get_meta("glieder") as Dictionary)["kristall"]
	_check(kristall.get_parent().name == "arm_r", "Hexen-Kristall ist Kind des Stab-Arms (folgt dem Angriff)")
	var gold := FigurenBau.schmuecken(FigurenBau.fuer_archetyp(&"nekromant"), "", true)
	var gold_ok := true
	var huellen := 0
	for mi in gold.find_children("*", "MeshInstance3D", true, false):
		var mat := (mi as MeshInstance3D).material_override
		if Stil3D.ist_kontur(mat):
			huellen += 1
		else:
			gold_ok = gold_ok and (mat as ShaderMaterial).shader.code == Stil3D.GOLD_CODE
	_check(gold_ok and huellen >= 3, "Güldener Nekromant: alle Körper Gold, Hüllen unverändert")
	var elite := FigurenBau.fuer_archetyp(&"kultist", {"akzent": Stil3D.farbe("lila")})
	_check(Gliederpuppe.cache_daten("zb|kultist|1.000|false|%s|-" % Stil3D.farbe("lila").to_html(false)).size() > 0,
		"Elite-Akzent: eigener Cache-Eintrag (lila Augen)")
	for f in [a, b, tod, bandit, diener, hexe, gold, elite]:
		f.free()


func _test_helden() -> void:
	print("Helden 2.0 (Rollen nach Ausrüstung, Farbwahl, Sonderfarben):")
	# Rollen-Zuordnung
	var rollen := {
		"tank": {},
		"krieger": {"bekannt": true, "waffe": "axt", "ruestung": Enums.ArmorClass.CHAIN},
		"schurke": {"bekannt": true, "waffe": "dolch", "neben": "dolch", "ruestung": Enums.ArmorClass.LEATHER},
		"magier": {"bekannt": true, "waffe": "offensivstab", "neben": "relikt"},
		"heiler": {"bekannt": true, "waffe": "heiligstab", "neben": "heiligkreuz"},
		"abenteurer": {"bekannt": true, "waffe": "schwert"},
	}
	var falsch: Array[String] = []
	for rolle in rollen:
		var f := FigurenBau.held_mit(Stil3D.farbe("ruestung"), rollen[rolle])
		if String(f.get_meta("rolle", "")) != rolle:
			falsch.append("%s>%s" % [rolle, f.get_meta("rolle", "")])
		f.free()
	_check(falsch.is_empty(), "Rolle folgt Rüstung und Waffe %s" % [falsch])
	# Alle Starter-Loadouts x Rüstungsklassen x Farben (inkl. Sonderfarben)
	var alle_sonder: Array = []
	for eintrag in FigurenBau.SONDER_FARBEN:
		alle_sonder.append(eintrag[0])
	var farben: Array[Color] = []
	for tile in FigurenBau.farb_tiles(alle_sonder):
		farben.append(FigurenBau.held_farbe_aus(tile, ""))
	var kaputt: Array[String] = []
	var max_dreiecke := 0
	var anzahl := 0
	for loadout in HeroLibrary.STARTER_LOADOUTS:
		var kit: Dictionary = HeroLibrary.STARTER_LOADOUTS[loadout]
		for klasse in [Enums.ArmorClass.NONE, Enums.ArmorClass.LEATHER, Enums.ArmorClass.CHAIN, Enums.ArmorClass.PLATE]:
			for farbe in farben:
				var aus := {"bekannt": true, "waffe": String(kit["weapon"]), "neben": String(kit["offhand"]),
					"ruestung": klasse, "haar": anzahl % 15}
				var f := FigurenBau.held_mit(farbe, aus)
				anzahl += 1
				if not _puppe_ok(f):
					kaputt.append("%s/%d" % [loadout, klasse])
				var d := Gliederpuppe.cache_daten("held:%s|%s" % [farbe.to_html(false), str(aus)])
				max_dreiecke = maxi(max_dreiecke, int(d.get("dreiecke", 99999)))
				f.free()
	_check(kaputt.is_empty(), "%d Helden (Loadouts x Rüstung x %d Farben) gültig %s" % [anzahl, farben.size(), kaputt])
	_check(max_dreiecke <= 8000, "Dreiecks-Budget Helden höchstens 8000 (max %d)" % max_dreiecke)
	_test_gegenstand_look(farben[0])
	# Farbwahl-Symbol = Tank; dunkle Sonderfarben mit aufgehellter Sekundärfarbe
	var tank := FigurenBau.held_mit(Stil3D.farbe("obsidian"))
	_check(String(tank.get_meta("rolle")) == "tank", "Farbwahl zeigt den Tank")
	_check(ZweibeinerBau.sekundaer(Stil3D.farbe("obsidian")).get_luminance() > Stil3D.farbe("obsidian").get_luminance()
		and ZweibeinerBau.sekundaer(Stil3D.farbe("gold")).get_luminance() < Stil3D.farbe("gold").get_luminance(),
		"Sekundärfarbe: dunkle Farben aufgehellt, helle abgedunkelt")
	var silber := FigurenBau.held_mit(Stil3D.farbe("silber"))
	_check((silber.get_child(0) as MeshInstance3D).mesh != (tank.get_child(0) as MeshInstance3D).mesh,
		"Sonderfarben haben eigene Meshes (Kamm, Nieten, Umhang)")
	for f in [tank, silber]:
		f.free()
	# Starter mit Feuerstab: Kristall flammt (Element aus dem Loadout)
	var feuer := FigurenBau.starter_held(SpriteLib.HERO_PORTRAITS[3], &"feuerstab")
	_check(String(feuer.get_meta("rolle")) == "magier" and String(feuer.get_meta("anim")) == "held_stab",
		"Starter Feuerstab: Magier mit Stab-Animation")
	feuer.free()


func _test_vierbeiner() -> void:
	print("Vierbeiner und Schleime 2.0 (Gliederpuppen, VierbeinerBau):")
	var fehler: Array[String] = []
	var budget_fehler: Array[String] = []
	var aufrufe_fehler: Array[String] = []
	for id in VierbeinerBau.ARTEN:
		for boss in [false, true]:
			var m := FigurenBau.KAMPF_BOSS_MASSSTAB if boss else 1.0
			var f := FigurenBau.fuer_archetyp(id, {"boss": boss, "massstab": m})
			if not _puppe_ok(f):
				fehler.append("%s%s" % [id, "/boss" if boss else ""])
			var g := float(VierbeinerBau.GROESSE.get(id, 1.0)) * m
			var dreiecke := int(Gliederpuppe.cache_daten("vb|%s|%.3f|%s|-|-||-" % [id, g, boss]).get("dreiecke", 99999))
			var grenze := 12000 if boss or id == &"schleimgott" else 6000
			if dreiecke > grenze:
				budget_fehler.append("%s %d" % [id, dreiecke])
			# Zeichenaufrufe: Körper + Hülle je Teil, höchstens 8 (Wolf & Co.)
			var teile := 0
			for mi in f.find_children("*", "MeshInstance3D", true, false):
				if not String((mi as Node).get_parent().name).begins_with("Schmuck"):
					teile += 1
			if teile > 8:
				aufrufe_fehler.append("%s %d" % [id, teile])
			f.free()
	_check(fehler.is_empty(), "alle %d Arten (normal + Boss): Glieder, Hüllen, keine Skalierung, Ruhepose %s"
		% [VierbeinerBau.ARTEN.size(), fehler])
	_check(budget_fehler.is_empty(), "Dreiecks-Budget Gegner 6000 / Boss 12000 %s" % [budget_fehler])
	_check(aufrufe_fehler.is_empty(), "höchstens 8 Zeichenaufrufe je Figur (vorher bis ~39) %s" % [aufrufe_fehler])
	# Wolf: vier Glieder, Kopf/Kiefer verschachtelt, 3/4-Ansicht, Mesh-Cache
	var wolf := FigurenBau.fuer_archetyp(&"wolf")
	var wg: Dictionary = wolf.get_meta("glieder")
	_check(wg.has("koerper") and wg.has("kopf") and wg.has("kiefer") and wg.has("schwanz")
		and (wg["kiefer"] as Node).get_parent() == wg["kopf"] and (wg["kopf"] as Node).get_parent() == wg["koerper"],
		"Wolf: Koerper > Kopf > Kiefer, Schwanz am Koerper")
	var igel := FigurenBau.fuer_archetyp(&"verfluchtigel")
	_check(is_equal_approx(float(wolf.get_meta("drehung")), 38.0) and is_equal_approx(float(igel.get_meta("drehung")), 30.0),
		"Vierbeiner 38°, Igel 30° (3/4-Ansicht im Kampf)")
	var wolf2 := FigurenBau.wolf()
	var kopf_mesh := ((wg["kopf"] as Node).get_child(0) as MeshInstance3D).mesh
	var kopf2: Node = (wolf2.get_meta("glieder") as Dictionary)["kopf"]
	_check(kopf_mesh == (kopf2.get_child(0) as MeshInstance3D).mesh, "Mesh-Cache: Beschwörungs-Wolf teilt die Meshes")
	# Boss: Krone am Kopf-Glied, größere Hörner; Elite: eigener Cache-Eintrag
	var boss := FigurenBau.fuer_archetyp(&"demonenjager", {"boss": true, "massstab": 1.5})
	var krone: Node = boss.get_meta("boss_krone", null)
	_check(krone != null and krone.get_parent() == (boss.get_meta("glieder") as Dictionary)["kopf"],
		"Boss-Krone hängt am Kopf-Glied (nickt mit)")
	# Kronen-Sitz (Rest Paket 4): Leichenfresser auf dem Hinterkopf (hinter dem
	# Anker, nach hinten geneigt, kleiner), Schattenbestie tiefer, Hexe um den Hut.
	var lf := FigurenBau.fuer_archetyp(&"leichenfresser", {"boss": true, "massstab": 1.1})
	var lf_krone: Node3D = lf.get_meta("boss_krone")
	var lf_anker: Vector3 = lf.get_meta("anker_kopf")
	_check(lf_krone.position.z < lf_anker.z - 0.03 and lf_krone.rotation_degrees.x < -20.0,
		"Leichenfresser: Boss-Krone auf dem Hinterkopf (z %.2f < Anker %.2f), nach hinten geneigt"
			% [lf_krone.position.z, lf_anker.z])
	var sb := FigurenBau.fuer_archetyp(&"schattenbestie", {"boss": true, "massstab": 1.1})
	_check((sb.get_meta("boss_krone") as Node3D).position.y < (sb.get_meta("anker_kopf") as Vector3).y - 0.05,
		"Schattenbestie: Boss-Krone sitzt tiefer als der Kopf-Anker (schwebte)")
	var hexe_boss := FigurenBau.fuer_archetyp(&"hexenmeisterin", {"boss": true, "massstab": 1.1})
	_check((hexe_boss.get_meta("boss_krone") as Node3D).position.y < (hexe_boss.get_meta("anker_kopf") as Vector3).y - 0.2,
		"Hexenmeisterin: Boss-Krone um den Hut statt auf der Spitze")
	var wolf_boss := FigurenBau.fuer_archetyp(&"wolf", {"boss": true, "massstab": 1.1})
	var wk: Node3D = wolf_boss.get_meta("boss_krone")
	_check(is_equal_approx(wk.rotation_degrees.z, 10.0) and wk.position.distance_to(
		(wolf_boss.get_meta("anker_kopf") as Vector3) + Vector3(0, -0.03 * float(wolf_boss.get_meta("groesse")), 0)) < 0.001,
		"ohne krone_sitz: Krone wie bisher am Anker, 10° schräg")
	for f: Node in [lf, sb, hexe_boss, wolf_boss]:
		f.free()
	var normal := VierbeinerBau.gegner(&"demonenjager", 1.5)
	var ohne_krone := VierbeinerBau.gegner(&"demonenjager", 1.5, true)
	var hb := FigurenBau.umriss_lokal(ohne_krone).end.y
	var hn := FigurenBau.umriss_lokal(normal).end.y
	ohne_krone.free()
	_check(hb > hn, "Boss-Hörner x1.3 (Umriss %.2f > %.2f)" % [hb, hn])
	FigurenBau.fuer_archetyp(&"wolf", {"akzent": Stil3D.farbe("lila")}).free()
	_check(not Gliederpuppe.cache_daten("vb|wolf|1.000|false|%s|-||-" % Stil3D.farbe("lila").to_html(false)).is_empty(),
		"Elite-Akzent: eigener Cache-Eintrag (lila Augen)")
	# Schleim mit Farbe (Beschwörung, bunter Fallback) = gleiches Modell, eigene Meshes
	var bunt := FigurenBau.schleim({"farbe": Color(0.9, 0.3, 0.6)})
	var gruen := FigurenBau.schleim()
	_check(bunt.has_meta("glieder") and (bunt.get_child(0) as MeshInstance3D).mesh != (gruen.get_child(0) as MeshInstance3D).mesh,
		"bunter Schleim: Gliederpuppe mit eigener Farbe")
	var fremd := FigurenBau.fuer_archetyp(&"gibts_nicht_xyz")
	_check(fremd.has_meta("glieder") and String(fremd.get_meta("anim")) == "schleim", "unbekannter Archetyp: bunter Schleim")
	# Gottschleim: Glutscheibe als Bodenteil, Schein statt Zusatzkrone, Orbit dreht
	var gott := FigurenBau.schmuecken(FigurenBau.fuer_archetyp(&"schleimgott", {"boss": true}), "", false, "", true)
	var gg: Dictionary = gott.get_meta("glieder")
	_check(gott.find_child("Schmuck_gott_ring", true, false) != null and not gott.has_meta("boss_krone")
		and gg.has("schein") and gg.has("orbit"), "Gottschleim: Glutscheibe am Boden, Schein statt Krone, Orbit")
	Gliederpuppe.beleben(gott, 1.0)
	var w1 := (gg["orbit"] as Node3D).rotation.y
	Gliederpuppe.beleben(gott, 2.0)
	_check(not is_equal_approx(w1, (gg["orbit"] as Node3D).rotation.y), "Orbit der Trabanten dreht sich")
	# Hub: Sprung/Platsch der Wurzel, Glieder unskaliert, Bodenteile bleiben am Boden
	var schleim := FigurenBau.schmuecken(FigurenBau.schleim(), "elite", false)
	Gliederpuppe.beleben(schleim, -1.0, 0.12)
	var hub := Gliederpuppe.hub()
	_check(hub.z > 0.1 and hub.y < 0.0, "Schleim-Angriff: Stretch nach oben (%s)" % hub)
	var ring: Node3D = (schleim.get_meta("boden_teile") as Array)[0]
	FigurenBau.boden_halten(schleim, 0.0)
	Gliederpuppe.hub_anwenden(schleim)
	var ring_welt := ring.position.y * schleim.scale.y + schleim.position.y
	_check(schleim.scale.y > 1.1 and absf(ring_welt - 0.015) < 0.002 and _ohne_skalierung_glieder(schleim),
		"hub_anwenden: Wurzel gestreckt, Ring bleibt am Boden (%.3f), Glieder unskaliert" % ring_welt)
	Gliederpuppe.beleben(schleim, -1.0, Gliederpuppe.dauer("schleim"))
	_check(Gliederpuppe.hub().is_zero_approx(), "Hub nach dem Angriff wieder 0")
	var panther := FigurenBau.fuer_archetyp(&"schattenbestie")
	Gliederpuppe.beleben(panther, -1.0, 0.24)
	_check(Gliederpuppe.hub().x > 0.2, "Panther: Sprung im Bogen (Hub %.2f)" % Gliederpuppe.hub().x)
	var baer := FigurenBau.fuer_archetyp(&"baer")
	var bk: Node3D = (baer.get_meta("glieder") as Dictionary)["koerper"]
	Gliederpuppe.beleben(baer, -1.0, 0.26)
	_check(bk.rotation.x < -0.4, "Bär richtet sich beim Prankenhieb auf (%.0f°)" % rad_to_deg(bk.rotation.x))
	var ik: Node3D = (igel.get_meta("glieder") as Dictionary)["koerper"]
	Gliederpuppe.beleben(igel, -1.0, 0.25)
	_check(ik.rotation.x > 2.0, "Igel rollt sich nach vorn (%.0f°)" % rad_to_deg(ik.rotation.x))
	# Wellenformen 3 (Stoß im Fenster) und 4 (Ruck-Scan)
	var stoss := {"idle": [0, 10.0, 0.5, 0.0, 3, 4.0, 1.0]}
	_check(is_zero_approx(Gliederpuppe._versatz(stoss, 2.0, -1.0, -1.0, false, -1.0).x)
		and Gliederpuppe._versatz(stoss, 0.5, -1.0, -1.0, false, -1.0).x > 5.0, "Form 3: Stoß nur im Fenster")
	var scan := {"idle": [1, 20.0, 1.0, 0.0, 4]}
	_check(is_equal_approx(Gliederpuppe._versatz(scan, 0.5, -1.0, -1.0, false, -1.0).y, -20.0)
		and is_equal_approx(Gliederpuppe._versatz(scan, 2.5, -1.0, -1.0, false, -1.0).y, 20.0),
		"Form 4: Ruck-Scan -1/0/+1/0")
	for f in [wolf, wolf2, boss, normal, bunt, gruen, fremd, gott, schleim, panther, baer, igel]:
		f.free()


func _ohne_skalierung_glieder(figur: Node3D) -> bool:
	for g in (figur.get_meta("glieder", {}) as Dictionary).values():
		if not (g as Node3D).scale.is_equal_approx(Vector3.ONE):
			return false
	return true


func _test_kreaturen() -> void:
	print("Krabbler, Flieger, Golems, Geist, Mimic 2.0 (Gliederpuppen, KreaturenBau):")
	var fehler: Array[String] = []
	var budget_fehler: Array[String] = []
	var aufrufe_fehler: Array[String] = []
	for id in KreaturenBau.ARTEN:
		for boss in [false, true]:
			var m := FigurenBau.KAMPF_BOSS_MASSSTAB if boss else 1.0
			var f := FigurenBau.fuer_archetyp(id, {"boss": boss, "massstab": m})
			if not _puppe_ok(f) or (f.get_meta("glieder") as Dictionary).size() > 3:
				fehler.append("%s%s" % [id, "/boss" if boss else ""])
			var g := float(KreaturenBau.GROESSE.get(id, 1.0)) * m
			var var_kennung := "asche" if id == &"aschekoloss" else ""  # Aschekoloss: feste Variante
			var dreiecke := int(Gliederpuppe.cache_daten("kb|%s|%.3f|%s|-|%s|-" % [id, g, boss, var_kennung]).get(
				"dreiecke", 99999))
			if dreiecke > (12000 if boss else 6000):
				budget_fehler.append("%s %d" % [id, dreiecke])
			# Zeichenaufrufe: Körper + Hülle je Teil, höchstens 8 (vorher 12–42)
			var teile := 0
			for mi in f.find_children("*", "MeshInstance3D", true, false):
				if not String((mi as Node).get_parent().name).begins_with("Schmuck"):
					teile += 1
			if teile > 8:
				aufrufe_fehler.append("%s %d" % [id, teile])
			if not f.has_meta("anker_kopf") or not f.has_meta("anker_ruecken"):
				fehler.append("%s ohne Anker" % id)
			f.free()
	_check(fehler.is_empty(), "alle %d Arten (normal + Boss): höchstens 3 Glieder, Hüllen, keine Skalierung, Ruhepose %s"
		% [KreaturenBau.ARTEN.size(), fehler])
	_check(budget_fehler.is_empty(), "Dreiecks-Budget Gegner 6000 / Boss 12000 %s" % [budget_fehler])
	_check(aufrufe_fehler.is_empty(), "höchstens 8 Zeichenaufrufe je Figur %s" % [aufrufe_fehler])
	# Mesh-Cache, Hüllen auf KreaturenBau, Pilzkrabbel-Größe im Mesh
	var a := FigurenBau.fuer_archetyp(&"spinne")
	var b := FigurenBau.krabbler()
	var ga: Node = (a.get_meta("glieder") as Dictionary)["koerper"]
	var gb: Node = (b.get_meta("glieder") as Dictionary)["koerper"]
	_check((ga.get_child(0) as MeshInstance3D).mesh == (gb.get_child(0) as MeshInstance3D).mesh
		and (a.get_meta("glieder") as Dictionary).has("beine_a"), "Mesh-Cache: Spinnen teilen Meshes, Beine als Glieder")
	var krabbe := FigurenBau.fuer_archetyp(&"pilzkrabbel")
	_check(is_equal_approx(float(krabbe.get_meta("groesse")), 0.8) and _ohne_skalierung(krabbe),
		"Pilzkrabbel 0.8 im Mesh, ohne Node-Skalierung")
	var alt: Array[Node3D] = [FigurenBau.golem(), FigurenBau.fledermaus(), FigurenBau.geist(), FigurenBau.mimic(),
		FigurenBau.krabbler({"pilzhut": true})]
	var alt_ok := true
	for f in alt:
		alt_ok = alt_ok and f.has_meta("glieder")
		f.free()
	_check(alt_ok, "Einzelbauer (golem, fledermaus, geist, mimic, krabbler) liefern Gliederpuppen")
	# Animation: Spinne bäumt sich auf, Mimic reißt den Deckel auf, Fledermaus schlägt
	var sk: Node3D = ga as Node3D
	Gliederpuppe.beleben(a, -1.0, 0.18)
	_check(sk.rotation.x < -0.4, "Spinne bäumt sich beim Biss auf (%.0f°)" % rad_to_deg(sk.rotation.x))
	var mimic := FigurenBau.fuer_archetyp(&"mimic")
	var deckel: Node3D = (mimic.get_meta("glieder") as Dictionary)["deckel"]
	_check(absf(rad_to_deg(deckel.rotation.x) + 55.0) < 0.1, "Mimic-Deckel in Ruhe 55° offen")
	Gliederpuppe.beleben(mimic, -1.0, 0.16)
	var auf := deckel.rotation.x
	Gliederpuppe.beleben(mimic, -1.0, 0.28)
	_check(rad_to_deg(auf) < -85.0 and rad_to_deg(deckel.rotation.x) > -25.0,
		"Mimic: Deckel reißt auf (%.0f°) und schnappt zu (%.0f°)" % [rad_to_deg(auf), rad_to_deg(deckel.rotation.x)])
	var maus := FigurenBau.fuer_archetyp(&"fledermaus")
	var fl: Node3D = (maus.get_meta("glieder") as Dictionary)["fluegel_l"]
	Gliederpuppe.beleben(maus, 0.04)
	var z1 := fl.rotation.z
	Gliederpuppe.beleben(maus, 0.12)
	_check(absf(z1 - fl.rotation.z) > 0.3, "Fledermaus: Flügelschlag im Idle")
	# Boss: Urgolem trägt die Kristallkrone selbst, Mimic-Krone aufrecht
	var urgolem := FigurenBau.schmuecken(FigurenBau.fuer_archetyp(&"golem", {"boss": true, "massstab": 1.5}),
		"", false, "", true)
	_check(urgolem.get_meta("hat_krone", false) and not urgolem.has_meta("boss_krone") and _ohne_skalierung(urgolem),
		"Urgolem: eigene Kristallkrone statt Zusatzkrone, Größe im Mesh")
	var boss_mimic := FigurenBau.fuer_archetyp(&"mimic", {"boss": true})
	var krone: Node3D = boss_mimic.get_meta("boss_krone")
	var boss_deckel: Node3D = (boss_mimic.get_meta("glieder") as Dictionary)["deckel"]
	var welt_hoch := (boss_deckel.transform.basis * krone.transform.basis * Vector3.UP).normalized()
	_check(krone.get_parent().name == "deckel" and welt_hoch.y > 0.95,
		"Mimic-Boss: Krone am Deckel, in Ruhe aufrecht (%.2f)" % welt_hoch.y)
	# Ringe breiter Figuren: ring_faktor
	var golem_elite := FigurenBau.schmuecken(FigurenBau.fuer_archetyp(&"golem"), "elite", false)
	var ring: Node3D = (golem_elite.get_meta("boden_teile") as Array)[0]
	_check(((ring.get_child(0) as MeshInstance3D).get_aabb().size.x) > 1.3, "Golem: Elite-Ring weiter als der Körper")
	# Geist: Farben aus PAL (geist, geist_tief), Leuchten über Vertex-Alpha
	_check(Stil3D.PAL.has("geist") and Stil3D.PAL.has("geist_tief"), "PAL kennt geist und geist_tief")
	var geist := FigurenBau.fuer_archetyp(&"geist")
	var farben: PackedColorArray = (geist.get_child(0) as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var leuchtet := 0
	for c in farben:
		if c.a < 0.9 and c.a > 0.7:
			leuchtet += 1
	_check(leuchtet > 50, "Geist leuchtet weich von innen (Vertex-Alpha)")
	# Bausatz: gefaste Box, Halbzylinder, Dreieck mit gleich dicker Hülle
	var bs := Bausatz.new()
	bs.massstab = 1.5
	bs.fasenbox(Vector3(0.2, 0.2, 0.2), 0.03, Color.WHITE, Transform3D())
	bs.halbzylinder(0.2, 0.4, 8, Color.WHITE, Transform3D(Basis(), Vector3(1, 0, 0)))
	bs.dreieck(Vector3(0, 0, -1), Vector3(0.4, 0, -1), Vector3(0, 0.4, -1), 0.02, Color.WHITE)
	var koerper := bs.mesh().get_aabb()
	var huelle := bs.huelle().get_aabb()
	_check(absf(koerper.size.x - (1.5 + 0.15 + 0.3)) < 0.01 and absf(huelle.position.y - (koerper.position.y
		- Stil3D.KONTUR_DICKE)) < 0.002, "Bausatz: Fasenbox/Halbzylinder/Dreieck mit Maßstab, Hülle +Konturdicke")
	for f in [a, b, krabbe, mimic, maus, urgolem, boss_mimic, golem_elite, geist]:
		f.free()


## Jeder Archetyp der Bibliothek ist eine Gliederpuppe (keine Grundkörper-
## Figur mehr) und baut als Boss und Elite fehlerfrei.
func _test_alle_gegner() -> void:
	print("Alle Gegner als Gliederpuppen (Figuren 2.0):")
	var fehlt: Array[String] = []
	for arch in EnemyLibrary.all_archetypes():
		for opt in [{}, {"akzent": Stil3D.farbe("lila")}, {"boss": true, "massstab": 1.5}]:
			var f := FigurenBau.schmuecken(FigurenBau.fuer_archetyp(arch.id, opt), "champion", false, "karte",
				opt.has("boss"))
			if not f.has_meta("glieder") or not _ohne_skalierung_glieder(f):
				fehlt.append(String(arch.id))
			f.free()
	_check(fehlt.is_empty(), "%d Archetypen x normal/Elite/Boss: alle Gliederpuppen %s"
		% [EnemyLibrary.all_archetypes().size(), fehlt])


## Höhlen-Familie (2026-11-02): neue Figuren aus vorhandenen Bauteilen.
func _test_hoehlen_figuren() -> void:
	print("Höhlen-Figuren (Grubenratte, Blindolm, Kristallkäfer, Kristallkönigin):")
	var kaefer := FigurenBau.fuer_archetyp(&"kristallkaefer")
	var kg: Dictionary = kaefer.get_meta("glieder")
	_check(kg.has("koerper") and kg.has("beine_a") and kg.has("beine_b") and kg.size() == 3
		and String(kaefer.get_meta("anim")) == "spinne", "Kristallkäfer: Körper + zwei Beingruppen, Spinnen-Animation")
	var koenigin := FigurenBau.fuer_archetyp(&"kristallkoenigin", {"boss": true, "massstab": FigurenBau.KAMPF_BOSS_MASSSTAB})
	_check(float(koenigin.get_meta("groesse")) > float(kaefer.get_meta("groesse")) * 1.4
		and koenigin.has_meta("boss_krone") and _ohne_skalierung(koenigin),
		"Kristallkönigin: größer als der Käfer, Boss-Krone, Größe im Mesh")
	_check(_aufrufe(kaefer) <= 8 and _aufrufe(koenigin) <= 8, "Käfer/Königin: höchstens 8 Zeichenaufrufe")
	for id in [&"grubenratte", &"blindolm"]:
		var f := FigurenBau.fuer_archetyp(id)
		var g: Dictionary = f.get_meta("glieder")
		_check(g.has("koerper") and g.has("kopf") and g.has("schwanz") and f.has_meta("anker_kopf"),
			"%s: Körper, Kopf, Schwanz und Kopf-Anker" % id)
		f.free()
	var ratte := FigurenBau.fuer_archetyp(&"grubenratte")
	var olm := FigurenBau.fuer_archetyp(&"blindolm")
	_check(float(ratte.get_meta("groesse")) < 0.8 and String(olm.get_meta("anim")) == "dachs",
		"Ratte klein (0.75), Olm duckt sich wie der Dachs")
	for f in [kaefer, koenigin, ratte, olm]:
		f.free()


## Zeichenaufrufe einer Figur (MeshInstances ohne Schmuck = Körper + Hüllen).
func _aufrufe(f: Node3D) -> int:
	var n := 0
	for mi in f.find_children("*", "MeshInstance3D", true, false):
		if not String((mi as Node).get_parent().name).begins_with("Schmuck"):
			n += 1
	return n


func _koerper_farben(f: Node3D) -> Dictionary:
	var farben := {}
	for mi in f.find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).mesh
		if m is ArrayMesh and (m as ArrayMesh).get_surface_count() > 0:
			var a := (m as ArrayMesh).surface_get_arrays(0)
			if a[Mesh.ARRAY_COLOR] != null:
				for c: Color in a[Mesh.ARRAY_COLOR]:
					farben[c.to_html(false)] = true
	return farben


func _test_varianten_akzente() -> void:
	print("Varianten- und Element-Akzente (STIL-3D.md 9):")
	_check(FigurenBau.akzent_kennung("metall", Enums.Element.FIRE) == "metall"
		and FigurenBau.akzent_kennung("", Enums.Element.FIRE) == "el%d" % Enums.Element.FIRE
		and FigurenBau.akzent_kennung("unbekannt", Enums.Element.NONE) == "",
		"Kennung: Variante vor Element-Schicht, sonst leer")
	_check(FigurenBau.kennung_farbe("el%d" % Enums.Element.ICE) == Stil3D.ELEMENT_FARBEN[Enums.Element.ICE]
		and FigurenBau.kennung_farbe("frost") == FigurenBau.VARIANTEN_AKZENT["frost"]
		and FigurenBau.kennung_farbe("") == null, "Akzentfarbe aus Variante bzw. Element (Effekt-Farbe)")
	var faelle := [[&"schleim", "metall"], [&"schleim", "gift"], [&"schleim", "heil"], [&"schleimstapel", "gift"],
		[&"golem", "rost"], [&"golem", "kristall"], [&"golem", "obsidian"], [&"geist", "zorn"], [&"geist", "frost"],
		[&"geist", "polter"], [&"wolf", "alpha"], [&"baer", "ur"], [&"fledermaus", "blut"], [&"spinne", "gift"],
		[&"bandit", "krieger"], [&"kultist", "magier"], [&"skelett", "bogenschütze"], [&"todesmeister", "beschwörer"]]
	var budget_fehler: Array[String] = []
	var aufruf_fehler: Array[String] = []
	var gleich_fehler: Array[String] = []
	for fall in faelle:
		var id: StringName = fall[0]
		var normal := FigurenBau.fuer_archetyp(id)
		var a := FigurenBau.fuer_archetyp(id, {"variante": fall[1]})
		var b := FigurenBau.fuer_archetyp(id, {"variante": fall[1]})
		var grenze := 12000 if id in [&"todesmeister", &"demonenkonig", &"schleimgott"] else 6000
		var tris := 0
		for mi in a.find_children("*", "MeshInstance3D", true, false):
			var m := (mi as MeshInstance3D).mesh
			if m is ArrayMesh:
				tris += (m as ArrayMesh).surface_get_array_index_len(0) / 3
		if tris > grenze:
			budget_fehler.append("%s/%s %d" % [id, fall[1], tris])
		if _aufrufe(a) > (8 if grenze == 6000 else 12) or _aufrufe(a) != _aufrufe(normal):
			aufruf_fehler.append("%s/%s %d" % [id, fall[1], _aufrufe(a)])
		var mesh_a := (a.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		var mesh_b := (b.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		var mesh_n := (normal.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		if mesh_a != mesh_b or mesh_a == mesh_n:
			gleich_fehler.append("%s/%s" % [id, fall[1]])
		for f in [normal, a, b]:
			f.free()
	_check(budget_fehler.is_empty(), "Varianten im Dreiecks-Budget (Gegner 6000, Boss 12000) %s" % [budget_fehler])
	_check(aufruf_fehler.is_empty(), "Varianten: gleiche Zeichenaufrufe wie die Grundform, höchstens 8 %s"
		% [aufruf_fehler])
	_check(gleich_fehler.is_empty(), "Varianten teilen ihre Meshes untereinander, eigene gegenüber der Grundform %s"
		% [gleich_fehler])
	# Körperfarben: Metallschleim silbern, Obsidian-Golem dunkel — die Grundform nicht.
	var metall := FigurenBau.fuer_archetyp(&"schleim", {"variante": "metall"})
	var obsidian := FigurenBau.fuer_archetyp(&"golem", {"variante": "obsidian"})
	var schleim := FigurenBau.fuer_archetyp(&"schleim")
	var silber: String = (VierbeinerBau.SCHLEIM_VARIANTEN["metall"]["farbe"] as Color).to_html(false)
	_check(_koerper_farben(metall).has(silber) and not _koerper_farben(schleim).has(silber),
		"Metallschleim: silberner Körper")
	_check(_koerper_farben(obsidian).has((KreaturenBau.GOLEM_VARIANTEN["obsidian"]["stein"] as Color).to_html(false)),
		"Obsidian-Golem: schwarzer Stein")
	# Element-Schicht ohne Variante: Stirnmal und Augen in der Element-Farbe;
	# ohne Variante und Element bleibt alles wie bisher.
	var feuer := FigurenBau.fuer_archetyp(&"wolf", {"element": Enums.Element.FIRE})
	var wolf := FigurenBau.fuer_archetyp(&"wolf", {"element": Enums.Element.NONE})
	var wolf_n := FigurenBau.fuer_archetyp(&"wolf")
	_check(_koerper_farben(feuer).has((Stil3D.ELEMENT_FARBEN[Enums.Element.FIRE] as Color).to_html(false)),
		"Feuer-Wolf: Stirnmal und Augen in der Feuerfarbe")
	_check((wolf.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		== (wolf_n.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh,
		"ohne Variante/Element: gleiche Meshes wie bisher")
	# Elite (lila Augen) + Variante: der Gürtelstein behält die Variantenfarbe.
	var elite := FigurenBau.fuer_archetyp(&"bandit", FigurenBau.gegner_optionen(false, "elite", "magier",
		Enums.Element.NONE))
	var farben := _koerper_farben(elite)
	_check(farben.has((FigurenBau.VARIANTEN_AKZENT["magier"] as Color).to_html(false))
		and farben.has(Stil3D.farbe("lila").to_html(false)), "Elite-Magier: lila Augen, Gürtelstein in Magierblau")
	# Kampf-Kämpfer: Meta "variante" » Figur und Porträt-Schlüssel.
	var kaempfer := Combatant.create("Test", StatBlock.new(), false)
	kaempfer.archetype_id = &"golem"
	var k1 := FigurenBau.schluessel_fuer(kaempfer)
	kaempfer.set_meta(&"variante", "rost")
	var fig := FigurenBau.fuer_kaempfer(kaempfer)
	_check(FigurenBau.schluessel_fuer(kaempfer) != k1
		and _koerper_farben(fig).has((KreaturenBau.GOLEM_VARIANTEN["rost"]["stein"] as Color).to_html(false)),
		"Kämpfer mit Variante: eigene Figur und eigener Porträt-Schlüssel")
	for f in [metall, obsidian, schleim, feuer, wolf, wolf_n, elite, fig]:
		f.free()


func _test_sonderposen() -> void:
	print("Sonderposen der Fähigkeiten (STIL-3D.md 7k):")
	var selbst := Enums.SkillForm.SELF
	_check(Gliederpuppe.pose_fuer("igel", "Stachelpanzer", selbst, true) == "stachel"
		and Gliederpuppe.pose_fuer("baer", "Brüllen", Enums.SkillForm.SINGLE, true) == "heulen"
		and Gliederpuppe.pose_fuer("koenig", "Königliche Gnade", Enums.SkillForm.AURA, true) == "segen"
		and Gliederpuppe.pose_fuer("koenig", "Schleimwoge", Enums.SkillForm.AOE, true) == "woge"
		and Gliederpuppe.pose_fuer("geist", "Klagelied", Enums.SkillForm.SINGLE, true) == "heulen",
		"Heulen, Stachelpanzer, Königliche Gnade, Schleimwoge, Klagelied haben ihre Pose")
	_check(Gliederpuppe.pose_fuer("schattenkrieger", "Panzer", selbst, true) == "panzer"
		and Gliederpuppe.pose_fuer("dachs", "Panzer", selbst, true) == "panzer"
		and Gliederpuppe.pose_fuer("nekromant", "Totenruf", Enums.SkillForm.SUMMON, true) == "ruf"
		and Gliederpuppe.pose_fuer("kultist", "Dunkle Weihe", Enums.SkillForm.AURA, true) == "segen",
		"Panzer/Beschwörung/Aura nach Form (Zweibeiner-Posen für alle Zweibeiner-Gegner)")
	_check(Gliederpuppe.pose_fuer("hund", "Biss", Enums.SkillForm.SINGLE, false) == ""
		and Gliederpuppe.pose_fuer("spinne", "Steinhaut", selbst, true) == ""
		and Gliederpuppe.pose_fuer("held_einhand", "Panzer", selbst, true) == "",
		"ohne passende Pose: normaler Angriff (auch Helden)")
	# Jede Pose kehrt exakt in die Ruhe zurück (erstes und letztes Bild 0).
	var ruhe_fehler: Array[String] = []
	for anim in Gliederpuppe.POSEN:
		for pose in Gliederpuppe.POSEN[anim]:
			var spur: Variant = Gliederpuppe.POSEN[anim][pose]
			if spur is String:
				if Gliederpuppe.dauer(anim, spur) <= 0.0:
					ruhe_fehler.append("%s/%s: Spur %s fehlt" % [anim, pose, spur])
				continue
			for glied_name in spur:
				var keys: Array = spur[glied_name]
				var erstes: Vector3 = keys[0][1]
				var letztes: Vector3 = keys[keys.size() - 1][1]
				# Orbit: volle Umdrehungen, nahtlos
				var dauerdrehung := is_zero_approx(fmod(letztes.y, 360.0)) and is_zero_approx(letztes.x) \
					and is_zero_approx(letztes.z)
				if not erstes.is_zero_approx() or not (letztes.is_zero_approx() or dauerdrehung):
					ruhe_fehler.append("%s/%s/%s" % [anim, pose, glied_name])
	_check(ruhe_fehler.is_empty(), "alle Posen beginnen und enden in der Ruhe %s" % [ruhe_fehler])
	# Igel: Stachelpanzer dreht Körper und Kopf, danach exakt zurück.
	var igel := FigurenBau.fuer_archetyp(&"verfluchtigel")
	var kopf: Node3D = (igel.get_meta("glieder") as Dictionary)["kopf"]
	Gliederpuppe.beleben(igel, -1.0, -1.0, -1.0, false, -1.0, 0.6, "stachel")
	var mitten := kopf.rotation
	var hub := Gliederpuppe.hub()
	Gliederpuppe.beleben(igel, -1.0, -1.0, -1.0, false, -1.0, Gliederpuppe.pose_dauer("igel", "stachel") + 0.01,
		"stachel")
	_check(not mitten.is_equal_approx(kopf.get_meta("ruhe")) and hub.z < 0.0
		and kopf.rotation.is_equal_approx(kopf.get_meta("ruhe")),
		"Igel rollt sich ein (Kopf, Stauchung) und kehrt in die Ruhe zurück")
	# Kampftakt: eine frische Pose ersetzt den Angriff des Pulses; ohne Pose greift er an.
	var e := {"aktion": -1.0, "treffer_t": -1.0, "phase_t": -1.0, "puls_alt": 1.0, "pose": "stachel", "pose_t": 0.0}
	Gliederpuppe.kampf_takt(e, igel, 0.0, 1.2, 0.016)
	var e2 := {"aktion": -1.0, "treffer_t": -1.0, "phase_t": -1.0, "puls_alt": 1.0}
	Gliederpuppe.kampf_takt(e2, igel, 0.0, 1.2, 0.016)
	_check(float(e["aktion"]) < 0.0 and float(e["pose_t"]) > 0.0 and float(e2["aktion"]) >= 0.0,
		"Kampftakt: Sonderpose statt Angriff, sonst Angriff am Puls")
	# Gegenstandsträger: der freie Arm reißt hoch, der Stab-Arm hebt nur wenig
	# (Stab bleibt aufrecht, Selbsttest _test_figur_lagen).
	var nekro := FigurenBau.fuer_archetyp(&"nekromant")
	var arm: Node3D = (nekro.get_meta("glieder") as Dictionary)["arm_r"]
	var frei: Node3D = (nekro.get_meta("glieder") as Dictionary)["arm_l"]
	Gliederpuppe.beleben(nekro, -1.0, -1.0, -1.0, false, -1.0, 0.6, "ruf")
	_check(frei.rotation.x < (frei.get_meta("ruhe") as Vector3).x - 1.0
		and arm.rotation.x < (arm.get_meta("ruhe") as Vector3).x - 0.3
		and arm.rotation.x > (arm.get_meta("ruhe") as Vector3).x - 0.8,
		"Nekromant: Ruf hebt den freien Arm voll, den Stab-Arm nur wenig")
	Gliederpuppe.ruhe(nekro)
	for f in [igel, nekro]:
		f.free()


func _test_feinschliff() -> void:
	print("Feinschliff (Geist-Schweif, Fledermaus-Flügel):")
	var geist := FigurenBau.fuer_archetyp(&"geist")
	var schweif: Node3D = (geist.get_meta("glieder") as Dictionary)["schweif"]
	_check(schweif.get_child_count() == 2, "Schweif: ein Körper, eine Hülle (Gelenkkugeln tragen die Kontur)")
	var bat := FigurenBau.fuer_archetyp(&"fledermaus")
	var fluegel: Node3D = (bat.get_meta("glieder") as Dictionary)["fluegel_l"]
	var normale := Basis.from_euler(fluegel.get_meta("ruhe")) * Vector3.BACK
	_check(normale.y > 0.5, "Fledermaus: Flughaut in Ruhe nach hinten gekippt — breit von oben (Normale y %.2f)"
		% normale.y)
	for f in [geist, bat]:
		f.free()


func _test_vorwaermen_und_formen() -> void:
	print("Figuren vorwärmen, Formen-Cache:")
	FigurenBau.vorwaermen([&"pilzstamm", &"mimic"], &"golem", 1.5, null)
	_check(not Gliederpuppe.cache_daten("kb|pilzstamm|1.000|false|-||-").is_empty()
		and not Gliederpuppe.cache_daten("kb|mimic|1.000|false|-||-").is_empty()
		and not Gliederpuppe.cache_daten("kb|golem|1.500|true|-||-").is_empty(),
		"Dungeon-Aufbau backt die Gegnerarten der Ebene und den Boss vorab")
	var a := Stil3D.kugel(0.1)
	var b := Stil3D.kugel(0.1)
	var c := Stil3D.kugel(0.1, 0.15)
	_check(Bausatz._form_schluessel(a) == Bausatz._form_schluessel(b)
		and Bausatz._form_schluessel(a) != Bausatz._form_schluessel(c)
		and Bausatz._form_schluessel(Stil3D.zylinder(0.1, 0.1, 0.2)) != Bausatz._form_schluessel(Stil3D.kegel(0.1, 0.2)),
		"Formen-Cache: gleiche Maße = gleicher Schlüssel, andere Maße = anderer")
	var offen := Stil3D.zylinder(0.1, 0.1, 0.2)
	offen.cap_top = false
	_check(Bausatz._form_schluessel(offen) != Bausatz._form_schluessel(Stil3D.zylinder(0.1, 0.1, 0.2)),
		"Formen-Cache unterscheidet offene Röhren")
	var b1 := Bausatz.new()
	b1.teil(Stil3D.kugel(0.2), Color.RED, Vector3.ZERO)
	var b2 := Bausatz.new()
	b2.teil(Stil3D.kugel(0.2), Color.RED, Vector3.ZERO)
	_check(b1.dreiecke() == b2.dreiecke() and b1.dreiecke() > 0, "gecachte Form liefert dieselbe Geometrie")


# --- Große Bosse (BossBau, BossArena) -----------------------------------------------

func _test_grosse_bosse() -> void:
	print("Große Bosse:")
	_check(GrosseBosse.REIHE.all(func(id: StringName) -> bool: return id in BossBau.ARTEN),
		"alle zehn Bosse stehen in BossBau.ARTEN")
	for gestalt in BossBau.ARTEN:
		var da := BossBau.bauplan(gestalt) != null and BossBau.hat_funktion(gestalt, "bauen")
		_check(da, "%s: Bauplan vorhanden und lädt" % gestalt)
		if da:
			_gestalt_pruefen(gestalt)
	# Begleiter sind schon als Figur höchstens halb so hoch und breit wie ihr
	# Boss; auf der Bühne sorgt GEFOLGE dafür (kampfszene_selftest).
	for gestalt: StringName in BossBau.GEFOLGE:
		var klein := BossBau.gegner_masse(gestalt)
		var gross := BossBau.gegner_masse(BossBau.GEHOERT[gestalt], FigurenBau.KAMPF_BOSS_MASSSTAB)
		if klein.is_empty() or gross.is_empty():
			continue  # Bauplan fehlt, oben schon gemeldet
		var a: AABB = klein["koerper"]
		var b: AABB = gross["koerper"]
		_check(a.size.y <= b.size.y * 0.55 and a.size.x <= b.size.x * 0.55 and float(BossBau.GEFOLGE[gestalt][0]) <= 0.5,
			"%s: %.2f × %.2f neben %.2f × %.2f" % [gestalt, a.size.x, a.size.y, b.size.x, b.size.y])
	_check(int(BossBau.GEFOLGE[&"schildarm"][1]) == -1 and int(BossBau.GEFOLGE[&"schlagarm"][1]) == 1,
		"Schildarm steht links, Schlagarm rechts")
	var golem := FigurenBau.gegner_figur(&"golem", &"", {"boss": true, "massstab": 1.1})
	_check(BossBau.masse(golem).is_empty() and BossBau.gefolge_anteil(golem) == 0.0,
		"gewöhnlicher Boss: gemessen wie bisher")
	golem.free()
	var stil := BiomStil.fuer(Enums.Biome.CAVE)
	for id in GrosseBosse.REIHE:
		_arena_pruefen(id, stil)
	# Gewöhnliche Bosse: Siegelrot, Krone, dieselbe Halle wie immer.
	_check(is_same(BossArena.stil(stil, &""), stil) and is_same(BossArena.stil(stil, &"unbekannt"), stil),
		"ohne großen Boss bleibt der Biom-Stil derselbe")
	var normal := KampfHalle.stimmung(stil, 1)
	_check(normal["siegel"] == Color(1.0, 0.3, 0.24) and normal["schimmer"] == Color(1.0, 0.3, 0.3)
		and (normal["spot"] as Color).is_equal_approx(KampfHalle.SPOT_FARBE.lerp(Color(1.0, 0.78, 0.7), 0.25)),
		"gewöhnlicher Boss: Hallen-Stimmung unverändert rot")
	_check(not KampfHalle._backen(stil).has("mitte"), "gewöhnliche Halle: kein Mittelstück")
	var wolf := FigurenBau.schmuecken(FigurenBau.gegner_figur(&"wolf", &"", {"boss": true, "massstab": 1.1}),
		"", false, "", true)
	_check(wolf.has_meta("boss_krone") and _hat_farbe(wolf.find_child("Schmuck_boss_siegel", true, false),
		Stil3D.farbe("boss_siegel")), "gewöhnlicher Boss: Krone und rotes Siegel")
	wolf.free()
	# Seitenverkehrtes Profil (Frostzwilling): Arme getauscht, y/z umgekehrt.
	var muster := {"arm_r": {"idle": [2, 4.0, 0.5, 0.0, 0], "angriff": [[0.0, Vector3.ZERO], [0.2, Vector3(1, 2, 3)]]},
		"hub": {"phase": [[0.3, Vector3(1, 2, 3)]]}}
	var kehr := BossBau.spiegeln(muster)
	_check(kehr.keys() == ["arm_l", "hub"] and kehr["arm_l"]["angriff"][1][1] == Vector3(1, -2, -3)
		and float(kehr["arm_l"]["idle"][1]) == -4.0 and kehr["hub"]["phase"][0][1] == Vector3(1, 2, 3)
		and muster["arm_r"]["angriff"][1][1] == Vector3(1, 2, 3), "Profil gespiegelt, Vorlage unberührt")


## Eine Gestalt im Kampf-Maßstab: Budget, Glieder, Anker, Ruhepose, Schmuck.
func _gestalt_pruefen(gestalt: StringName) -> void:
	var gross := GrosseBosse.gibt_es(gestalt) or gestalt == &"zwilling_frost"
	var massstab := FigurenBau.KAMPF_BOSS_MASSSTAB if gross else 1.0
	var f := FigurenBau.gegner_figur(&"golem", gestalt, {"boss": gross, "massstab": massstab})
	var dreiecke := int(Gliederpuppe.cache_daten(BossBau.schluessel(gestalt, massstab)).get("dreiecke", 99999))
	_check(dreiecke <= BossBau.DREIECKE_MAX and _aufrufe(f) <= BossBau.AUFRUFE_MAX,
		"%s: im Budget (%d Dreiecke, %d Zeichenaufrufe)" % [gestalt, dreiecke, _aufrufe(f)])
	var anim := String(f.get_meta("anim", ""))
	_check(_puppe_ok(f), "%s: höchstens 5 Glieder, Größe im Mesh, Profil %s, endet in Ruhe" % [gestalt, anim])
	_check(f.has_meta("anker_kopf") and f.has_meta("anker_ruecken") and f.has_meta("leit"),
		"%s: Kopf- und Rücken-Anker, Leitfarbe" % gestalt)
	if anim.begins_with(Gliederpuppe.BOSS_PROFIL):
		var glieder: Dictionary = f.get_meta("glieder", {})
		var fremd := Gliederpuppe.profil(anim).keys().filter(func(g: Variant) -> bool:
			return not glieder.has(g) and not String(g) in ["wurzel", "hub"])
		_check(fremd.is_empty(), "%s: Profil bewegt nur vorhandene Glieder %s" % [gestalt, fremd])
	var wahr := BossBau.masse(f)
	var box: AABB = wahr.get("koerper", AABB())
	var hoch := 0.0
	for p: Vector3 in wahr.get("oben", PackedVector3Array()):
		hoch = maxf(hoch, p.y)
	_check(f.scale == Vector3.ONE and box.size.y > 0.3 and hoch > box.end.y * 0.3 and hoch <= box.end.y + 0.001
		and is_same(BossBau.masse(f), wahr), "%s: Maße aus den Eckpunkten, einmal gemerkt (%s)" % [gestalt, box])
	if gross:
		FigurenBau.schmuecken(f, "", false, "", true)
		_check(not f.has_meta("boss_krone") and _hat_farbe(f.find_child("Schmuck_boss_siegel", true, false),
			BossBau.leitfarbe(gestalt)), "%s: Siegel in der Leitfarbe, keine Zusatzkrone" % gestalt)
	f.free()


## Arena eines großen Bosses: STIL, Hallen-Stimmung, Mittelstück.
func _arena_pruefen(id: StringName, basis: Dictionary) -> void:
	var fehler := _stil_fehler(id, basis)
	_check(fehler.is_empty(), "%s: STIL nur aus PAL-Farben und bekannten Bauteilen %s" % [id, fehler])
	var vorher := str(basis)
	var arena := BossArena.stil(basis, id)
	_check(str(basis) == vorher and not basis.has("leit"), "%s: Biom-Stil bleibt unverändert" % id)
	var leit := BossBau.leitfarbe(id)
	_check(StringName(arena.get("boss_id", &"")) == id and arena.get("leit") == leit, "%s: Stil trägt ID und Leitfarbe" % id)
	var ohne := arena.duplicate()
	ohne.erase("leit")
	var gleich_hell := true
	var spot_ok := true
	for phase in [1, 2, 3]:
		var mit_leit := KampfHalle.stimmung(arena, phase)
		var rot := KampfHalle.stimmung(ohne, phase)
		for k: String in rot:
			if not rot[k] is Color:
				gleich_hell = gleich_hell and rot[k] == mit_leit[k]
		var spot: Color = mit_leit["spot"]
		spot_ok = spot_ok and minf(spot.r, minf(spot.g, spot.b)) >= maxf(spot.r, maxf(spot.g, spot.b)) * 0.58
	_check(gleich_hell, "%s: Halle so hell wie bei jedem Boss" % id)
	_check(spot_ok, "%s: Spot färbt den Boss nicht um" % id)
	_check(BossBau.hat_funktion(id, "mittelstueck"), "%s: Bauplan hat ein Mittelstück" % id)
	var stueck := BossArena.mittelstueck(arena)
	_check(stueck != null, "%s: Mittelstück ist nicht leer" % id)
	if stueck == null:
		return
	var box := stueck.mesh().get_aabb()
	# Ein eingesunkener Fuß darf im Dungeon nicht unter dem Podest vorschauen.
	_check(stueck.dreiecke() <= BossArena.DREIECKE_MAX and box.size.x <= BossArena.BREITE_MAX + 0.01
		and box.end.y <= BossArena.HOEHE_MAX + 0.01 and box.position.y > -1.3,
		"%s: Mittelstück im Rahmen (%d Dreiecke, %s)" % [id, stueck.dreiecke(), box])
	var lage := KampfHalle.mittelstueck_lage(box) * box
	_check(lage.end.z <= KampfHalle.MITTELSTUECK_VORN + 0.01 and lage.size.x <= KampfHalle.MITTELSTUECK_BREITE + 0.01
		and lage.end.y <= KampfHalle.MITTELSTUECK_HOEHE + 0.1 and absf(lage.get_center().x) < 0.01,
		"%s: Mittelstück steht mittig hinter dem Runenkreis" % id)
	_check(KampfHalle._backen(arena).has("mitte"), "%s: Halle backt das Mittelstück" % id)


## Unbekannte Schlüssel, Farben und Bauteile im STIL eines Bosses.
func _stil_fehler(id: StringName, basis: Dictionary) -> Array[String]:
	var fehler: Array[String] = []
	var tabelle: Variant = BossBau.konstante(id, &"STIL", null)
	if not tabelle is Dictionary:
		fehler.append("STIL fehlt")
		return fehler
	for k: String in tabelle:
		if not k in ["misch", "mal", "plus", "setze", "kronen", "streu"]:
			fehler.append(k)
	var misch: Dictionary = tabelle.get("misch", {})
	for k: String in misch:
		if not basis.get(k) is Color or not Stil3D.PAL.has(misch[k][0]):
			fehler.append("misch " + k)
	for art: String in ["mal", "plus"]:
		for k: String in tabelle.get(art, {}):
			if not basis.has(k) and not (art == "mal" and k == "krone_anteil"):
				fehler.append(art + " " + k)
	for stueck in tabelle.get("streu", []):
		if not stueck in BiomKulisse.DEKO:
			fehler.append("streu " + str(stueck))
	var setze: Dictionary = tabelle.get("setze", {})
	for stueck in (tabelle.get("kronen", []) as Array) + (setze.get("kronen", []) as Array):
		if not stueck in BiomKulisse.KRONEN:
			fehler.append("kronen " + str(stueck))
	for art in setze.get("deko_varianten", {}):
		for stueck in setze["deko_varianten"][art]:
			if not stueck in BiomKulisse.DEKO:
				fehler.append("deko " + str(stueck))
	if setze.has("partikel") and not setze["partikel"] in BiomStil.PARTIKEL_ARTEN:
		fehler.append("partikel")
	if setze.has("saeule") and not setze["saeule"] in BiomKulisse.SAEULEN:
		fehler.append("saeule")
	for k: String in setze:
		if basis.get(k) is Color and not Stil3D.PAL.has(setze[k]):
			fehler.append("setze " + k)
		elif not basis.has(k) and not k in BossArena.KULISSE_SCHLUESSEL:
			fehler.append("setze " + k)
	# Nach dem Überlagern: jeder Wert hat noch den Typ des Biom-Stils.
	var arena := BossArena.stil(basis, id)
	for k: String in basis:
		var zahl: bool = (basis[k] is int or basis[k] is float) and (arena[k] is int or arena[k] is float)
		if typeof(arena[k]) != typeof(basis[k]) and not zahl:
			fehler.append("Typ " + k)
	return fehler


## Trägt ein Mesh unter n (Vertexfarben) diese Farbe?
func _hat_farbe(n: Node, farbe: Color) -> bool:
	if n == null:
		return false
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).mesh as ArrayMesh
		if m == null or m.get_surface_count() == 0:
			continue
		var farben: Variant = m.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		if farben == null:
			continue
		for c: Color in farben:
			if absf(c.r - farbe.r) + absf(c.g - farbe.g) + absf(c.b - farbe.b) < 0.03:
				return true
	return false


# --- Figur-Lagen: Waffen und Kleidung sitzen (ZweibeinerBau.messpunkte) -----------

## Posen der Prüfung: Ruhe, Idle, Gehen, Angriff (fein), Treffer, Phase.
const _MESS_POSEN := [["ruhe", 0.0], ["idle", 0.4], ["idle", 1.1], ["geh", 0.11], ["geh", 0.34], ["angriff", 0.1],
	["angriff", 0.2], ["angriff", 0.25], ["angriff", 0.3], ["angriff", 0.36], ["angriff", 0.45], ["treffer", 0.08],
	["phase", 0.5]]

## Gegenstandslänge (Griff bis Spitze, Lage +Y) der Träger in Sonderposen.
const _TRAEGER_LAENGE := {&"nekromant": [-0.3, 1.0], &"demonenbeschwoerer": [-0.32, 0.9],
	&"hexenmeisterin": [-0.34, 0.86], &"pilzhexe": [-0.5, 0.45], &"kultist": [0.0, 0.17], &"toddiener": [-0.25, 0.0],
	&"skelett": [-0.08, 0.6], &"schattenkrieger": [-0.08, 0.77], &"todesmeister": [-0.42, 0.95],
	&"demonenkonig": [-0.1, 0.97]}


## Frisch gebaute Puppe als Figur samt ihren Messpunkten.
func _mess_figur(puppe: Gliederpuppe) -> Dictionary:
	return {"mp": ZweibeinerBau.messpunkte.duplicate(true), "m": puppe.massstab,
		"fig": Gliederpuppe.instanz(puppe.backen())}


func _mess_held(farbe: String, waffe: String, neben: String, klasse: int) -> Dictionary:
	return _mess_figur(ZweibeinerBau.held_puppe(Stil3D.farbe(farbe), {"bekannt": true, "waffe": waffe,
		"neben": neben, "ruestung": klasse}))


## Lage eines Messpunkts in Figurmaßen in der aktuellen Pose.
func _mess_lage(f: Dictionary, name: String) -> Transform3D:
	var mp: Dictionary = f["mp"][name]
	var t: Transform3D = mp["t"]
	t = Transform3D(t.basis, t.origin * float(f["m"]))
	if mp["glied"] == "":
		return t
	var fig: Node3D = f["fig"]
	var k: Node = (fig.get_meta("glieder") as Dictionary)[mp["glied"]]
	while k != fig:
		t = (k as Node3D).transform * t
		k = k.get_parent()
	return t


func _mess_r(f: Dictionary, name: String) -> float:
	return float(f["mp"][name]["r"]) * float(f["m"])


func _pose(fig: Node3D, art: String, t: float) -> void:
	match art:
		"ruhe":
			Gliederpuppe.ruhe(fig)
		"idle":
			Gliederpuppe.beleben(fig, t)
		"geh":
			Gliederpuppe.beleben(fig, t, -1.0, -1.0, true)
		"angriff":
			Gliederpuppe.beleben(fig, -1.0, t)
		"treffer":
			Gliederpuppe.beleben(fig, -1.0, -1.0, t)
		"phase":
			Gliederpuppe.beleben(fig, -1.0, -1.0, -1.0, false, t)
		_:
			Gliederpuppe.beleben(fig, -1.0, -1.0, -1.0, false, -1.0, t, art)


## Vorzeichen-Abstand eines Punkts (lokal) zu einem Quader mit Halbmaßen h.
func _box_abstand(q: Vector3, h: Vector3) -> float:
	var d := q.abs() - h
	return Vector3(maxf(d.x, 0.0), maxf(d.y, 0.0), maxf(d.z, 0.0)).length() + minf(maxf(d.x, maxf(d.y, d.z)), 0.0)


## Abstand eines Punkts zur Achse (Ursprung, +Y) einer Lage.
func _achs_abstand(p: Vector3, t: Transform3D) -> float:
	var d := t.basis.y.normalized()
	var v := p - t.origin
	return (v - d * v.dot(d)).length()


## Kleinster Abstand der Strecke a..b entlang +Y einer Lage zu einem Punkt.
func _strecke_abstand(t: Transform3D, a: float, b: float, p: Vector3) -> float:
	var d := t.basis.y.normalized()
	var best := INF
	for i in 21:
		best = minf(best, (t.origin + d * lerpf(a, b, i / 20.0) - p).length())
	return best


## Punkt p liegt in der Ansicht (Figur um psi Grad gedreht, Kamera von +Z)
## neben der Kopfsilhouette oder hinter dem Kopf.
func _neben_gesicht(p: Vector3, kopf: Vector3, kr: float, psi: float, rand := 0.0) -> bool:
	var dreh := Basis(Vector3.UP, deg_to_rad(psi))
	var a := dreh * p
	var k := dreh * kopf
	return Vector2(a.x - k.x, a.y - k.y).length() >= kr + rand or a.z < k.z


## Tank-Zweihand: kleinster Abstand des Griffs (rechte Hand bis linke Hand)
## zu Brustplatte, Grat und Rumpf in der aktuellen Pose.
func _brust_abstand(f: Dictionary) -> float:
	var wt := _mess_lage(f, "waffe")
	var hl := _mess_lage(f, "hand_l").origin
	var bt := _mess_lage(f, "brust").affine_inverse()
	var d := wt.basis.y.normalized()
	var bis := (hl - wt.origin).length()
	var m := INF
	for i in 21:
		var q := wt.origin + d * lerpf(-0.06, bis, i / 20.0)
		var ql := bt * q
		m = minf(m, minf(minf(_box_abstand(ql, Vector3(0.16, 0.11, 0.03)),
			_box_abstand(ql - Vector3(0, 0.003, 0.015), Vector3(0.0175, 0.1, 0.035))), _rumpf_abstand(q)))
	return m


## Abstand zum Keil-Rumpf (Tank): in der Breite gestreckt, um die längeren
## Beine angehoben.
func _rumpf_abstand(q: Vector3) -> float:
	var r := 0.18 + clampf((q.y - ZweibeinerBau.BEIN_PLUS - 0.325) / 0.31, 0.0, 1.0) * 0.07
	return Vector2(q.x / ZweibeinerBau.BREIT, q.z).length() - r


## Punkte im Kopf einer Großaxt (Doppelblatt, Griff 0.1 tiefer gefasst) bzw.
## eines Kriegshammers (Kopf 0.27 × 0.14 × 0.14), Lage wt = Griff.
func _waffenkopf_punkte(waffe: String, wt: Transform3D) -> Array:
	var r: Array = []
	if waffe == "kriegshammer":
		for i in 11:
			for j in 5:
				for k in 5:
					r.append(wt * Vector3(-0.16 + i * 0.032, 0.55 + j * 0.035, -0.075 + k * 0.0375))
		return r
	var ky := 0.1 + 0.86 * 0.62
	for i in 21:
		var x := -0.27 + i * 0.027
		var h := clampf((absf(x) - 0.035) / 0.2, 0.0, 1.0) * 0.135 + 0.06
		for j in 7:
			r.append(wt * Vector3(x, ky + lerpf(-h, h, j / 6.0), 0))
	return r


## Gesicht frei: kleinster Bildabstand von Mund, Wangen und Augen zu
## Waffenkopf-Punkten, die vor ihnen liegen (Figur um 0/±24/±40° gedreht,
## Kamera waagrecht bzw. 19° von oben). INF = nichts davor.
func _gesicht_frei(f: Dictionary, waffe: String) -> float:
	var kopf := _mess_lage(f, "kopf").origin
	var proben := _waffenkopf_punkte(waffe, _mess_lage(f, "waffe"))
	var m := INF
	var skala := _mess_r(f, "kopf") / 0.21  # Gesichtspunkte wachsen mit dem Kopf
	for psi in [0.0, 24.0, 40.0, -24.0, -40.0]:
		for hoch in [0.0, 19.0]:
			var dreh := Basis(Vector3.RIGHT, deg_to_rad(hoch)) * Basis(Vector3.UP, deg_to_rad(psi))
			for v in [Vector3(0, -0.085, 0.192), Vector3(0.118, -0.045, 0.165), Vector3(-0.118, -0.045, 0.165),
					Vector3(0.075, 0.01, 0.2), Vector3(-0.075, 0.01, 0.2)]:
				var g: Vector3 = dreh * (kopf + v * skala)
				for q in proben:
					var qq: Vector3 = dreh * q
					if qq.z > g.z:
						m = minf(m, Vector2(qq.x - g.x, qq.y - g.y).length())
	return m


## Stab (Kristallstab bzw. Ringstab) gegen die Kopfkugel: kleinster Abstand
## von Schaft (r 0.026) und Stabkopf (Streben bzw. Ring) zur Kopfoberfläche.
func _stab_kopf_abstand(f: Dictionary, ring: bool) -> float:
	var wt := _mess_lage(f, "waffe")
	var kopf := _mess_lage(f, "kopf").origin
	var kr := _mess_r(f, "kopf")
	var m := _strecke_abstand(wt, -0.28, 0.72, kopf) - kr - 0.026
	var oben: Array = []
	if ring:
		for i in 8:
			var w := TAU * i / 8.0
			oben.append(Vector3(sin(w) * 0.1, 0.84 + cos(w) * 0.1, 0))
	else:
		oben = [Vector3(0.07, 0.82, 0), Vector3(-0.07, 0.82, 0), Vector3(0.035, 0.93, 0), Vector3(-0.035, 0.93, 0),
			Vector3(0, 0.93, 0)]
	for q in oben:
		m = minf(m, (wt * q - kopf).length() - kr - 0.03)
	return m


func _test_figur_lagen() -> void:
	print("Figur-Lagen (Waffen und Kleidung sitzen, in Ruhe und allen Posen):")
	var klassen := {"tank": Enums.ArmorClass.PLATE, "krieger": Enums.ArmorClass.CHAIN,
		"schurke": Enums.ArmorClass.LEATHER, "abenteurer": Enums.ArmorClass.NONE}
	# Zweihandwaffen: Achse durch beide Handmitten, Griff/Kopf nie im Kopf,
	# Waffenkopf in Front- und Porträtansicht neben dem Gesicht.
	var griff_max := 0.0
	var anim_max := 0.0
	var brust_min := INF
	var kopf_fehler: Array[String] = []
	var gesicht_fehler: Array[String] = []
	for waffe in ["zweihandschwert", "zweihandaxt", "kriegshammer"]:
		for rolle in klassen:
			var f := _mess_held("ruestung", waffe, "", klassen[rolle])
			var fig: Node3D = f["fig"]
			var kr := _mess_r(f, "kopf")
			for p in _MESS_POSEN:
				_pose(fig, p[0], p[1])
				var wt := _mess_lage(f, "waffe")
				var hl := _mess_lage(f, "hand_l").origin
				var hr := _mess_lage(f, "hand_r").origin
				var kopf := _mess_lage(f, "kopf").origin
				var spalt := maxf(_achs_abstand(hl, wt), (hr - wt.origin).length())
				if p[0] == "ruhe":
					griff_max = maxf(griff_max, spalt)
				anim_max = maxf(anim_max, spalt)
				if rolle == "tank" and p[0] in ["ruhe", "idle"]:  # Griff vor Brustplatte, Grat und Rumpf
					var bt := _mess_lage(f, "brust").affine_inverse()
					var d := wt.basis.y.normalized()
					var bis := (hl - wt.origin).length()
					for i in 21:
						var q := wt.origin + d * lerpf(-0.06, bis, i / 20.0)
						var ql := bt * q
						brust_min = minf(brust_min, minf(minf(_box_abstand(ql, Vector3(0.16, 0.11, 0.03)),
							_box_abstand(ql - Vector3(0, 0.003, 0.015), Vector3(0.0175, 0.1, 0.035))),
							_rumpf_abstand(q)))
				if _strecke_abstand(wt, -0.15, 1.0, kopf) < kr + 0.03 or (hl - kopf).length() < kr + 0.06 \
						or (hr - kopf).length() < kr + 0.06:
					kopf_fehler.append("%s/%s/%s%.2f" % [waffe, rolle, p[0], p[1]])
			Gliederpuppe.ruhe(fig)
			var wt := _mess_lage(f, "waffe")
			var kopf := _mess_lage(f, "kopf").origin
			var d := wt.basis.y.normalized()
			var proben: Array = [wt.origin + d * 0.62] if waffe == "kriegshammer" else \
				([wt.origin + d * 0.63] if waffe == "zweihandaxt" else [])
			if waffe == "zweihandschwert":
				var griff := (_mess_lage(f, "hand_l").origin - wt.origin).length()
				for i in 6:
					proben.append(wt.origin + d * (griff + 0.12 + i * 0.12))
			for q in proben:
				for psi in [0.0, -24.0, -40.0]:
					if not _neben_gesicht(q, kopf, kr, psi, 0.06):
						gesicht_fehler.append("%s/%s/%.0f°" % [waffe, rolle, psi])
			fig.free()
	_check(griff_max <= 0.02, "Zweihand: Griffachse durch beide Handmitten (max %.3f)" % griff_max)
	_check(brust_min >= 0.02, "Zweihand Tank: Griff liegt in Ruhe/Idle vor Brustplatte, Grat und Rumpf (min %.3f)"
		% brust_min)
	_check(anim_max <= 0.05, "Zweihand: Griff bleibt in Idle/Gehen/Angriff/Treffer in beiden Händen (max %.3f)"
		% anim_max)
	_check(kopf_fehler.is_empty(), "Zweihand: Griff, Klinge und Hände nie im Kopf %s" % [kopf_fehler])
	_check(gesicht_fehler.is_empty(), "Zweihand: Waffenkopf/Klinge neben dem Gesicht (vorn, Porträt, −40°) %s"
		% [gesicht_fehler])
	# Tank-Zweihand (eigenes Profil held_zweihand_keil): der Griff streift die
	# Brustplatte auch beim Schlag, Gehen und Treffer nicht.
	var schlag_min := INF
	for waffe in ["zweihandschwert", "zweihandaxt", "kriegshammer"]:
		var f := _mess_held("ruestung", waffe, "", Enums.ArmorClass.PLATE)
		for p in _MESS_POSEN + [["angriff", 0.33], ["angriff", 0.4], ["geh", 0.2]]:
			_pose(f["fig"], p[0], p[1])
			schlag_min = minf(schlag_min, _brust_abstand(f))
		(f["fig"] as Node3D).free()
	_check(schlag_min >= 0.01, "Zweihand Tank: Griff streift die Brustplatte auch beim Schlag nicht (min %.3f)"
		% schlag_min)
	# Großaxt und Kriegshammer: Kopf flach gefasst unter Mund, Wangen und Augen —
	# frei in Front-, Porträt- und Schrägansicht (0, ±24°, ±40°), waagrecht und
	# von schräg oben (Prüfstand 19°), in Ruhe, Idle, Gehen, Angriff, Treffer.
	var gesicht_min := INF
	var gesicht_wo := ""
	for waffe in ["zweihandaxt", "kriegshammer"]:
		for rolle in klassen:
			var f := _mess_held("ruestung", waffe, "", klassen[rolle])
			for p in _MESS_POSEN:
				_pose(f["fig"], p[0], p[1])
				var d := _gesicht_frei(f, waffe)
				if d < gesicht_min:
					gesicht_min = d
					gesicht_wo = "%s/%s/%s%.2f" % [waffe, rolle, p[0], p[1]]
			(f["fig"] as Node3D).free()
	_check(gesicht_min >= 0.03, "Großaxt/Kriegshammer: Kopf verdeckt Mund, Wangen und Augen nie (auch +40°, min %.3f %s)"
		% [gesicht_min, gesicht_wo])
	# Magier und Heiler (Stab, Ringstab; mit Buch, Schild, in jeder Rüstung):
	# der Stab geht beim Ausholen, Schlag und Treffer am Kopf vorbei.
	var stab_min := INF
	var stab_wo := ""
	var stab_posen: Array = _MESS_POSEN.duplicate()
	for i in 31:
		stab_posen.append(["angriff", i * 0.02])
	for spec in [["lila", "offensivstab", "", Enums.ArmorClass.NONE], ["lila", "offensivstab", "zauberbuch", Enums.ArmorClass.NONE],
			["lila", "offensivstab", "schild", Enums.ArmorClass.NONE], ["gold", "heiligstab", "", Enums.ArmorClass.NONE],
			["gold", "heiligstab", "heiligkreuz", Enums.ArmorClass.NONE], ["gold", "heiligstab", "schild", Enums.ArmorClass.NONE],
			["ruestung", "offensivstab", "", Enums.ArmorClass.LEATHER], ["ruestung", "heiligstab", "", Enums.ArmorClass.CHAIN],
			["mitternacht", "offensivstab", "relikt", Enums.ArmorClass.PLATE]]:
		var f := _mess_held(spec[0], spec[1], spec[2], spec[3])
		for p in stab_posen:
			_pose(f["fig"], p[0], p[1])
			var d := _stab_kopf_abstand(f, spec[1] == "heiligstab")
			if d < stab_min:
				stab_min = d
				stab_wo = "%s/%s%.2f" % [spec[1], p[0], p[1]]
		(f["fig"] as Node3D).free()
	_check(stab_min > 0.0, "Magier/Heiler: Stab geht am Kopf vorbei (Ausholen, Schlag, Treffer; min %.3f %s)"
		% [stab_min, stab_wo])
	# Armbrust: Schaft durch die rechte Hand, Bolzenschiene oben (lokal +Z nach oben).
	var arm_fehler: Array[String] = []
	for klasse in klassen.values():
		var f := _mess_held("smaragd", "armbrust", "koecher", klasse)
		for p in [["ruhe", 0.0], ["angriff", 0.2], ["geh", 0.3]]:
			_pose(f["fig"], p[0], p[1])
			var wt := _mess_lage(f, "waffe")
			if _achs_abstand(_mess_lage(f, "hand_r").origin, wt) > 0.02 or wt.basis.z.normalized().y < 0.9:
				arm_fehler.append("%d/%s" % [klasse, p[0]])
		(f["fig"] as Node3D).free()
	_check(arm_fehler.is_empty(), "Armbrust: Schaft durch die Handmitte, Schiene und Sehne oben %s" % [arm_fehler])
	# Zauberbuch offen (Seiten oben), Heiligkreuz lotrecht unter der Hand.
	var buch := _mess_held("lila", "offensivstab", "zauberbuch", Enums.ArmorClass.NONE)
	Gliederpuppe.ruhe(buch["fig"])
	_check(_mess_lage(buch, "buch").basis.z.normalized().y > 0.9, "Zauberbuch: Seiten oben, Deckel als V")
	var bbuch := _mess_figur(ZweibeinerBau.gegner_puppe(&"demonenbeschwoerer", 1.0, {}))
	Gliederpuppe.ruhe(bbuch["fig"])
	_check(_mess_lage(bbuch, "buch").basis.z.normalized().y > 0.9, "Beschwörer-Buch: Seiten oben, Deckel als V")
	(bbuch["fig"] as Node3D).free()
	var kreuz := _mess_held("gold", "heiligstab", "heiligkreuz", Enums.ArmorClass.NONE)
	Gliederpuppe.ruhe(kreuz["fig"])
	var kb := _mess_lage(kreuz, "kreuz").basis.orthonormalized()
	_check(kb.y.dot(Vector3.UP) > 0.999 and kb.x.dot(Vector3.RIGHT) > 0.999,
		"Heiligkreuz hängt in Ruhe lotrecht, Fläche nach vorn")
	for f in [buch, kreuz]:
		(f["fig"] as Node3D).free()
	# Schilde: Hand direkt dahinter, vor der Kleidung, Kante nie im Kopf.
	var schild_fehler: Array[String] = []
	for spec in [["ruestung", "schwert", "kette"], ["ruestung", "schwert", "platte"], ["lila", "offensivstab", "keine"],
			["gold", "heiligstab", "keine"], ["moos", "dolch", "leder"], ["umhang", "axt", "keine"]]:
		var klasse: int = {"keine": Enums.ArmorClass.NONE, "leder": Enums.ArmorClass.LEATHER,
			"kette": Enums.ArmorClass.CHAIN, "platte": Enums.ArmorClass.PLATE}[spec[2]]
		var f := _mess_held(spec[0], spec[1], "schild", klasse)
		for p in _MESS_POSEN:
			_pose(f["fig"], p[0], p[1])
			var st := _mess_lage(f, "schild")
			var n := st.basis.z.normalized()
			var spalt := (st.origin - n * 0.02 - _mess_lage(f, "hand_l").origin).dot(n) - 0.06
			var kopf := _mess_lage(f, "kopf").origin
			var rand_kopf := INF
			for i in 16:
				var w := TAU * i / 16.0
				rand_kopf = minf(rand_kopf, (st * (Vector3(cos(w), sin(w), 0) * 0.2) - kopf).length())
			var ok := spalt >= -0.005 and spalt <= 0.03 and rand_kopf >= _mess_r(f, "kopf") + 0.03
			if p[0] == "ruhe":
				ok = ok and n.z > cos(deg_to_rad(10.5)) and st.origin.z >= 0.28
			if not ok:
				schild_fehler.append("%s/%s%.2f" % [spec[1], p[0], p[1]])
		(f["fig"] as Node3D).free()
	_check(schild_fehler.is_empty(), "Rundschild: vor der Kleidung (Mitte z ≥ 0.28, Gieren ≤ 10°), Hand direkt " +
		"dahinter, Rand nie im Gesicht %s" % [schild_fehler])
	var turm_fehler: Array[String] = []
	for klasse in [Enums.ArmorClass.PLATE, Enums.ArmorClass.CHAIN]:
		var f := _mess_held("obsidian", "turmschild", "", klasse)
		for p in _MESS_POSEN:
			_pose(f["fig"], p[0], p[1])
			var tt := _mess_lage(f, "waffe")
			var n := tt.basis.z.normalized()
			var spalt := (tt.origin - n * 0.027 - _mess_lage(f, "hand_l").origin).dot(n) - 0.06
			var kopf := _mess_lage(f, "kopf").origin
			var ok := spalt >= -0.005 and spalt <= 0.03
			for x in [-0.22, 0.0, 0.22]:
				ok = ok and (tt * Vector3(x, 0.35, 0) - kopf).length() >= _mess_r(f, "kopf")
			if p[0] == "ruhe":  # Rückseite vor Brustplatte, Grat und Wappenrock (Brust x −0.16…0, y 0.4–0.62)
				for x in [-0.16, -0.08, -0.02]:
					for y in [0.4, 0.5, 0.62]:
						var q := tt.affine_inverse() * Vector3(x, y, 0)
						var hinten := tt * Vector3(q.x, q.y, -0.027)
						ok = ok and (absf(q.x) > 0.22 or hinten.z >= 0.27)
			if not ok:
				turm_fehler.append("%d/%s%.2f" % [klasse, p[0], p[1]])
		(f["fig"] as Node3D).free()
	_check(turm_fehler.is_empty(), "Turmschild: Rückseite vor der Brust (z ≥ 0.27), Hand dahinter, Kante unter " +
		"dem Kinn %s" % [turm_fehler])
	# Bogen: Zughand beim Spannen vor Brust/Kinn (nicht seitlich hinaus).
	var bogen_fehler: Array[String] = []
	for rolle in klassen:
		var f := _mess_held("moos", "bogen", "koecher", klassen[rolle])
		for t in [0.15, 0.25, 0.3, 0.34]:
			_pose(f["fig"], "angriff", t)
			var hr := _mess_lage(f, "hand_r").origin
			if hr.z < 0.2 or hr.x > 0.27 or hr.x < 0.0:  # Schultern seit 2026-12-17 breiter
				bogen_fehler.append("%s/%.2f %s" % [rolle, t, hr.snapped(Vector3.ONE * 0.01)])
		(f["fig"] as Node3D).free()
	_check(bogen_fehler.is_empty(), "Bogen: Zughand vor Brust und Kinn, zur Sehne hin %s" % [bogen_fehler])
	# Tank mit Stab: Stab an Schulterplatte (0.29/0.645, r 0.125 × 0.075) und Messingrand
	# vorbei; Helden stehen seit 2026-12-17 um dy höher (längere Beine).
	var dy := ZweibeinerBau.HELD_BEIN_PLUS - ZweibeinerBau.BEIN_PLUS
	var schlank := ZweibeinerBau.HELD_SCHLANK
	var stab_fehler: Array[String] = []
	for waffe in ["offensivstab", "heiligstab"]:
		var f := _mess_held("mitternacht", waffe, "relikt", Enums.ArmorClass.PLATE)
		for p in _MESS_POSEN:
			_pose(f["fig"], p[0], p[1])
			var wt := _mess_lage(f, "waffe")
			var d := wt.basis.y.normalized()
			for i in 60:
				var q := wt.origin + d * (-0.3 + i * 0.02)
				var quer := Vector2(q.x - 0.29 * schlank.x, q.z).length()
				if pow(quer / (0.125 * schlank.x + 0.026), 2) + pow((q.y - 0.645 - dy) / 0.101, 2) < 1.0 \
						or (absf(q.y - 0.605 - dy) <= 0.038 and quer < 0.13 * schlank.x + 0.026):
					stab_fehler.append("%s/%s%.2f" % [waffe, p[0], p[1]])
					break
		(f["fig"] as Node3D).free()
	_check(stab_fehler.is_empty(), "Tank mit Stab: Stab an Schulterplatte und Goldrand vorbei %s" % [stab_fehler])
	# Köcher am Rücken jeder Rolle mit Köcher.
	var koecher_fehler: Array[String] = []
	for spec in [["bogen", Enums.ArmorClass.PLATE], ["armbrust", Enums.ArmorClass.CHAIN],
			["bogen", Enums.ArmorClass.NONE], ["offensivstab", Enums.ArmorClass.NONE]]:
		var f := _mess_held("ruestung", spec[0], "koecher", spec[1])
		if not (f["mp"] as Dictionary).has("koecher") or _mess_lage(f, "koecher").origin.z > -0.24 * ZweibeinerBau.HELD_SCHLANK.z:
			koecher_fehler.append("%s/%d" % spec)
		(f["fig"] as Node3D).free()
	_check(koecher_fehler.is_empty(), "Köcher auf dem Rücken (hinter Rumpf bzw. Umhang) für jede Rolle %s"
		% [koecher_fehler])
	# Todesmeister: Sensenblatt außen über der rechten Schulter, nie an der Krone.
	var sense_fehler: Array[String] = []
	for boss in [false, true]:
		var f := _mess_figur(ZweibeinerBau.gegner_puppe(&"todesmeister", 1.3, {"boss": boss}))
		for p in _MESS_POSEN + [["segen", 0.6], ["ruf", 0.6], ["panzer", 0.6]]:
			_pose(f["fig"], p[0], p[1])
			var kl := _mess_lage(f, "klinge")
			var kopf := _mess_lage(f, "kopf").origin
			var aussen: bool = (kl * Vector3(0.3, 0, 0)).x > kl.origin.x or p[0] != "ruhe"
			for x in [0.05, 0.15, 0.25, 0.35, 0.42]:
				for y in [-0.02, -0.1, -0.2]:
					aussen = aussen and (kl * (Vector3(x, y, 0) * 1.3) - kopf).length() > 0.45
			if not aussen:
				sense_fehler.append("%s/%s%.2f" % [boss, p[0], p[1]])
		(f["fig"] as Node3D).free()
	_check(sense_fehler.is_empty(), "Todesmeister: Sensenblatt außen, weit von Kopf und Krone %s" % [sense_fehler])
	# Dämonenfürst: Klinge in Ruhe neben dem Kopf (vorn, −30°, Porträt).
	var fuerst := _mess_figur(ZweibeinerBau.gegner_puppe(&"demonenkonig", 1.5, {}))
	Gliederpuppe.ruhe(fuerst["fig"])
	var fw := _mess_lage(fuerst, "waffe")
	var fkopf := _mess_lage(fuerst, "kopf").origin
	var fuerst_ok := true
	for i in 9:
		var q := fw.origin + fw.basis.y.normalized() * (0.2 + i * 0.1) * 1.5
		for psi in [0.0, -24.0, -30.0]:
			fuerst_ok = fuerst_ok and _neben_gesicht(q, fkopf, _mess_r(fuerst, "kopf"), psi, 0.06)
	_check(fuerst_ok, "Dämonenfürst: Flammenschwert neben Gesicht und Krone, einhändig")
	(fuerst["fig"] as Node3D).free()
	# Sonderposen: Gegenstände bleiben aufrecht (≤ 45° zur Senkrechten), nie im
	# Kopf; Panzer-Pose von Skelett/Schattenkrieger hält Klinge und Schild vom Kopf.
	var pose_fehler: Array[String] = []
	for id in _TRAEGER_LAENGE:
		var g := float(ZweibeinerBau.GROESSE.get(id, 1.0))
		var f := _mess_figur(ZweibeinerBau.gegner_puppe(id, g, {}))
		var l: Array = _TRAEGER_LAENGE[id]
		for pose in ["panzer", "segen", "ruf", "woge"]:
			if Gliederpuppe.pose_fuer(String(id), "", {"panzer": Enums.SkillForm.SELF, "segen": Enums.SkillForm.AURA,
					"ruf": Enums.SkillForm.SUMMON, "woge": Enums.SkillForm.AOE}[pose], true) == "":
				continue
			for t in [0.3, 0.38, 0.5, 0.55, 0.7, 0.9]:
				_pose(f["fig"], pose, t)
				var wt := _mess_lage(f, "waffe")
				var kopf := _mess_lage(f, "kopf").origin
				var kr := _mess_r(f, "kopf")
				var neig := rad_to_deg(wt.basis.y.normalized().angle_to(Vector3.UP))
				var zu_steil: bool = neig > 46.0 and not (pose == "panzer" and id in [&"skelett", &"schattenkrieger"])
				var im_kopf: bool = _strecke_abstand(wt, float(l[0]) * g, float(l[1]) * g, kopf) \
					< kr + (0.02 if pose == "panzer" else 0.0)
				if f["mp"].has("schild") and pose == "panzer":
					var st := _mess_lage(f, "schild")
					for x in [-0.18, 0.0, 0.18]:
						for y in [-0.25, 0.0, 0.2]:
							im_kopf = im_kopf or (st * (Vector3(x, y, 0) * g) - kopf).length() < kr + 0.02
				if zu_steil or im_kopf:
					pose_fehler.append("%s/%s%.2f(%.0f°)" % [id, pose, t, neig])
		(f["fig"] as Node3D).free()
	_check(pose_fehler.is_empty(), "Sonderposen: Gegenstände aufrecht, Spitze über der Hand, nie im Kopf %s"
		% [pose_fehler])
	var kultist := _mess_figur(ZweibeinerBau.gegner_puppe(&"kultist", 1.0, {}))
	var kerze_max := 0.0
	for t in [0.1, 0.2, 0.3, 0.4]:
		_pose(kultist["fig"], "angriff", t)
		kerze_max = maxf(kerze_max, rad_to_deg(_mess_lage(kultist, "waffe").basis.y.normalized().angle_to(Vector3.UP)))
	_check(kerze_max <= 45.0, "Kultist: Kerze beim Angriff aufrecht (max %.0f° zur Senkrechten)" % kerze_max)
	(kultist["fig"] as Node3D).free()
	# Hexenmeisterin: Stab nach außen geneigt, an der Hutkrempe vorbei (Scheibe
	# r 0.34, −6° gekippt) — in Ruhe, Idle, Gehen, Angriff und Treffer.
	var hexe := _mess_figur(ZweibeinerBau.gegner_puppe(&"hexenmeisterin", 1.15, {}))
	var hm := float(hexe["m"])
	var krempe_min := INF
	for p in _MESS_POSEN:
		_pose(hexe["fig"], p[0], p[1])
		var wt := _mess_lage(hexe, "waffe")
		var hut := Transform3D(Basis.from_euler(Vector3(-6, 0, 0) * PI / 180.0),
			_mess_lage(hexe, "kopf").origin + Vector3(0, 0.14, -0.01) * hm).affine_inverse()
		for i in 61:
			var q: Vector3 = hut * (wt * (Vector3(0, lerpf(-0.34, 0.86, i / 60.0), 0) * hm))
			krempe_min = minf(krempe_min, Vector2(maxf(Vector2(q.x, q.z).length() - 0.34 * hm, 0.0),
				maxf(absf(q.y) - 0.015 * hm, 0.0)).length() - 0.022 * hm)
	_check(krempe_min > 0.0, "Hexenmeisterin: Stab an der Hutkrempe vorbei (min %.3f)" % krempe_min)
	(hexe["fig"] as Node3D).free()


## Stufe und Seltenheit: an den Bildern und an der Heldenfigur sichtbar.
func _test_gegenstand_look(farbe: Color) -> void:
	_check(GegenstandLook.stufe(1) == 1 and GegenstandLook.stufe(13) == 2 and GegenstandLook.stufe(63) == 5,
		"Optik-Stufe folgt dem Item-Level (Werkstoff-Stufen)")
	# Bilder: jede Basis in jeder Stufe und Seltenheit baubar, Legendär reicher
	var leer: Array[String] = []
	var gleich: Array[String] = []
	var basen := ItemLibrary.bases_for_tier(999)
	for base in basen:
		var bilder := {}  # Seltenheit » Teile und Farben auf Stufe 3
		for stufe in range(1, 6):
			for selten in 5:
				var n := GegenstandIcons.bauen(base, stufe, selten)
				var meshes := n.find_children("*", "MeshInstance3D", true, false).size()
				if meshes == 0 or not n.has_meta("icon_rand"):
					leer.append("%s %d/%d" % [base.id, stufe, selten])
				if stufe == 3:
					bilder[selten] = _bild_kennung(n)
				n.free()
		for selten in range(1, 5):
			if bilder[selten] == bilder[selten - 1]:
				gleich.append("%s %d" % [base.id, selten])
	_check(leer.is_empty(), "%d Basen x 5 Stufen x 5 Seltenheiten: Bild baubar %s" % [basen.size(), leer])
	_check(gleich.is_empty(), "Jede Seltenheit sieht anders aus als die darunter %s" % [gleich])
	var schwert := ItemLibrary.get_base(&"schwert")
	_check(GegenstandIcons.schluessel(schwert, 1, 0) != GegenstandIcons.schluessel(schwert, 2, 0)
		and GegenstandIcons.schluessel(schwert, 1, 0) != GegenstandIcons.schluessel(schwert, 1, 4),
		"Eigenes Bild je Stufe und Seltenheit")
	# Figur: Ausrüstung meldet ihr Aussehen, Stufe färbt, Seltenheit glänzt
	var held := Combatant.new()
	var klinge := ItemLibrary.make_item(&"schwert", 20)
	klinge.rarity = Enums.Rarity.EPIC
	held.equipment[Enums.EquipSlot.WEAPON] = klinge
	var a := FigurenBau.ausruestung_von(held)
	_check(int((a.get("look", {}) as Dictionary).get("waffe", 0)) == 23, "Figur kennt Stufe und Seltenheit %s" % [a])
	var schmuck := Combatant.new()
	for platz: Array in [[Enums.EquipSlot.AMULET, &"amulett"], [Enums.EquipSlot.RING_1, &"ring"],
			[Enums.EquipSlot.RING_2, &"ring"]]:
		var stueck := ItemLibrary.make_item(platz[1], 60)
		stueck.rarity = Enums.Rarity.LEGENDARY
		schmuck.equipment[platz[0]] = stueck
	_check(FigurenBau.ausruestung_von(schmuck) == FigurenBau.ausruestung_von(Combatant.new()),
		"Halskette und Ringe ändern die Figur nicht")
	var max_dreiecke := 0
	var fehlt: Array[String] = []
	for waffe in ["schwert", "zweihandschwert", "dolch", "axt", "zweihandaxt", "knueppel", "kriegshammer", "bogen",
			"armbrust", "turmschild", "offensivstab", "heiligstab"]:
		for klasse in [Enums.ArmorClass.NONE, Enums.ArmorClass.LEATHER, Enums.ArmorClass.CHAIN, Enums.ArmorClass.PLATE]:
			for neben in ["schild", "dolch", "koecher", "zauberbuch", "kristallfokus", "heiligkreuz"]:
				var groessen: Array[int] = []
				for code: int in [10, 54]:
					var look := {}
					for platz in ["waffe", "neben", "ruestung", "helm", "handschuhe", "stiefel"]:
						look[platz] = code
					var aus := {"bekannt": true, "waffe": waffe, "neben": neben, "ruestung": klasse, "haar": 1,
						"helm": "helm_schwer", "handschuhe": "handschuhe_schwer", "stiefel": "stiefel_schwer",
						"look": look}
					var f := FigurenBau.held_mit(farbe, aus)
					var d := Gliederpuppe.cache_daten("held:%s|%s" % [farbe.to_html(false), str(aus)])
					groessen.append(int(d.get("dreiecke", 99999)))
					f.free()
				max_dreiecke = maxi(max_dreiecke, groessen[1])
				if groessen[1] <= groessen[0]:
					fehlt.append("%s/%s/%d" % [waffe, neben, klasse])
	_check(fehlt.is_empty(), "Legendäre Ausrüstung glänzt an jeder Figur %s" % [fehlt])
	_check(max_dreiecke <= 8000, "Voll legendär bleibt im Helden-Budget 8000 (max %d)" % max_dreiecke)
	_check(HeldenTeile.werkstoff.is_empty() and ZweibeinerBau._stoff.is_empty(),
		"Werkstofffarben bleiben nach dem Bau nicht hängen")


## Formen und Farben eines Icon-Modells als Zeichenkette (Vergleiche).
func _bild_kennung(n: Node3D) -> String:
	var teile := PackedStringArray()
	for knoten in n.find_children("*", "MeshInstance3D", true, false):
		var mi := knoten as MeshInstance3D
		var mat := mi.material_override as ShaderMaterial
		teile.append("%s %s %s %s" % [mi.mesh.get_class(), mi.position, mat.get_shader_parameter("farbe"),
			mat.get_shader_parameter("leuchten")])
	return ";".join(teile)
