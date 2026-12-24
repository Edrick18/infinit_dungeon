class_name Smith
extends RefCounted
## Schmiede-Logik (Lutz 2026-10-14): Man wählt nur, WAS FÜR EINE ART Gegenstand
## (Kategorie-Reiter), aus welcher WERKSTOFF-STUFE und auf welchem ITEM-LEVEL
## geschmiedet wird — welche Basis, welche Rarität und welche Affixe
## herauskommen, ist Zufall.
## - Höheres Level = mehr Gold (eine Stufe niedriger schmieden spart Gold).
## - Edlere Werkstoffe erlauben höhere Level und erhöhen die CHANCE auf
##   bessere Rarität, garantieren sie aber nicht.
## - Eine Rune (seltener Boss-Drop) garantiert eine Mindest-Rarität.
## Dazu: Affixe eines Items neu würfeln (Material-/Gold-Sink fürs Endgame), Funde
## zu Splittern zerlegen und damit einen Affix setzen, ein Teil auf das Party-Level
## heben (Nachschmieden) und einen Boss-Affix aus einer Boss-Essenz prägen.

## Pro Werkstoff-Stufe über 1: so wahrscheinlich steigt die Rarität um eins.
const RARITAET_BONUS_JE_STUFE := 0.3
## So weit über das höchste Helden-Level hinaus darf man schmieden.
const LEVEL_UEBER_PARTY := 3

## Reiter der Schmiede: Basis-Pool + Rezept (Material-Arten × Anzahl).
const KATEGORIEN := [
	{"id": &"nahkampf", "name": "Nahkampf", "name_en": "Melee",
		"bases": [&"schwert", &"zweihandschwert", &"dolch", &"axt", &"zweihandaxt",
			&"knueppel", &"kriegshammer"],
		"rezept": {&"erz": 3, &"leder": 1}},
	{"id": &"fernkampf", "name": "Fernkampf", "name_en": "Ranged",
		"bases": [&"bogen", &"armbrust"],
		"rezept": {&"leder": 2, &"erz": 1}},
	{"id": &"staebe", "name": "Stäbe", "name_en": "Staves",
		"bases": [&"offensivstab", &"heiligstab"],
		"rezept": {&"kristall": 2, &"leder": 1}},
	{"id": &"nebenhand", "name": "Nebenhand", "name_en": "Off-hand",
		"bases": [&"schild", &"turmschild", &"zauberbuch", &"kristallfokus",
			&"relikt", &"heiligkreuz", &"koecher"],
		"rezept": {&"erz": 1, &"leder": 1, &"kristall": 1}},
	{"id": &"ruestung", "name": "Rüstung", "name_en": "Armor",
		"bases": [&"ruestung_leicht", &"ruestung_mittel", &"ruestung_schwer",
			&"robe_schaden", &"robe_heil", &"robe_kampf",
			&"helm_leicht", &"helm_schwer", &"handschuhe_leicht", &"handschuhe_schwer",
			&"stiefel_leicht", &"stiefel_schwer"],
		"rezept": {&"leder": 2, &"erz": 2}},
	{"id": &"schmuck", "name": "Schmuck", "name_en": "Jewelry",
		"bases": [&"ring", &"amulett"],
		"rezept": {&"kristall": 2, &"erz": 1}},
]


static func kategorie(id: StringName) -> Dictionary:
	for k in KATEGORIEN:
		if k["id"] == id:
			return k
	return {}


static func kategorie_name(k: Dictionary) -> String:
	return Loc.pick(k["name"], k["name_en"])


## Höchstes schmiedbares Level: Grenze der Werkstoff-Stufe und höchstes
## Helden-Level + LEVEL_UEBER_PARTY.
static func max_level(stufe: int, party_max_level: int) -> int:
	var grenze: int = MaterialLibrary.STUFE_MAX_LEVEL[clampi(stufe, 1, 5) - 1]
	var party := party_max_level + LEVEL_UEBER_PARTY
	return party if grenze <= 0 else mini(grenze, party)


## Basen der Kategorie, die auf diesem Level schon existieren.
static func moegliche_basen(kategorie_id: StringName, level: int) -> Array[ItemBase]:
	var result: Array[ItemBase] = []
	for base_id in kategorie(kategorie_id).get("bases", []):
		var base := ItemLibrary.get_base(base_id)
		if base != null and base.min_tier <= level:
			result.append(base)
	return result


## Kleinstes Level, auf dem es von dieser Kategorie etwas gibt (Fernkampf: 2).
static func kleinstes_level(kategorie_id: StringName) -> int:
	var kleinstes := 0
	for base_id in kategorie(kategorie_id).get("bases", []):
		var base := ItemLibrary.get_base(base_id)
		if base != null and (kleinstes == 0 or base.min_tier < kleinstes):
			kleinstes = base.min_tier
	return maxi(1, kleinstes)


## Kosten: Gold wächst mit dem Item-Level (Welt-Kurve), Materialien nach
## Rezept in der gewählten Werkstoff-Stufe.
static func kosten(kategorie_id: StringName, stufe: int, level: int) -> Dictionary:
	var materials := {}
	var rezept: Dictionary = kategorie(kategorie_id).get("rezept", {})
	for art in rezept:
		materials[MaterialLibrary.werkstoff(art, stufe)] = rezept[art]
	return {"gold": roundi((25 + level * 10) * Scaling.factor(level)), "materials": materials}


## Schmiedet einen zufälligen Gegenstand der Kategorie. `rune` (oder &"")
## garantiert eine Mindest-Rarität. Kosten zieht der Aufrufer ab.
static func schmieden(kategorie_id: StringName, stufe: int, level: int,
		rune: StringName, rng: RandomNumberGenerator) -> ItemInstance:
	var basen := moegliche_basen(kategorie_id, level)
	if basen.is_empty():
		return null
	var item := ItemInstance.new()
	item.base = basen[rng.randi_range(0, basen.size() - 1)]
	item.item_level = level
	item.rarity = roll_raritaet(stufe, rune, rng)
	item.gemacht = true  # selbst Geschmiedetes gibt beim Zerlegen nichts
	LootGenerator.apply_random_affixes(item, rng)
	if rune == &"rune_regel":
		LootGenerator.regelbruch_hinzufuegen(item, rng)
	return item


## Rarität: normaler Wurf, mindestens Magisch (keine grauen Schmiedestücke),
## je Werkstoff-Stufe über 1 eine Chance auf eine Stufe mehr, Rune als Boden.
static func roll_raritaet(stufe: int, rune: StringName, rng: RandomNumberGenerator) -> Enums.Rarity:
	var r := int(LootGenerator.roll_rarity(rng))
	r = maxi(r, int(Enums.Rarity.MAGIC))
	for i in clampi(stufe, 1, 5) - 1:
		if rng.randf() < RARITAET_BONUS_JE_STUFE:
			r += 1
	if MaterialLibrary.RUNEN_RARITAET.has(rune):
		r = maxi(r, int(MaterialLibrary.RUNEN_RARITAET[rune]))
	return mini(r, int(Enums.Rarity.LEGENDARY)) as Enums.Rarity


## Ungefähre Chancen je Rarität (für die Anzeige) — ausgewürfelt mit festem
## Seed, damit die Zahlen nicht flackern.
static func raritaets_chancen(stufe: int, rune: StringName) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var zaehler := {}
	const WUERFE := 4000
	for i in WUERFE:
		var r := roll_raritaet(stufe, rune, rng)
		zaehler[r] = int(zaehler.get(r, 0)) + 1
	var result := {}
	for r in zaehler:
		result[r] = float(zaehler[r]) / WUERFE
	return result


## Werkstoff-Stufe, die zu einem Item-Level passt.
static func stufe_fuer_level(level: int) -> int:
	for i in MaterialLibrary.STUFE_MAX_LEVEL.size():
		var grenze: int = MaterialLibrary.STUFE_MAX_LEVEL[i]
		if grenze <= 0 or level <= grenze:
			return i + 1
	return 5


# --- Verbrauch ab einer Stufe: Kristalle beim Neuwürfeln, Splitter beim Setzen --------
# Hier zählen auch edlere Stücke, die niedrigste passende Stufe geht zuerst. Schmieden,
# Nachschmieden, Aufträge und Tausch nehmen genau ihre Stufe (GameState.pay).

## Stücke dieser Material-Art der Stufe `stufe_min` und höher im Vorrat von `state`.
static func vorrat_ab(state: Node, art: StringName, stufe_min: int) -> int:
	var summe := 0
	for s in range(clampi(stufe_min, 1, 5), 6):
		summe += int(state.material_count(MaterialLibrary.werkstoff(art, s)))
	return summe


## Was `anzahl` Stück ab Stufe `stufe_min` aus dem Vorrat nehmen: {id: Anzahl}, die
## niedrigste passende Stufe zuerst. Reicht der Vorrat nicht für alle: {}.
static func verbrauch_ab(state: Node, art: StringName, anzahl: int, stufe_min: int) -> Dictionary:
	var mats := {}
	if vorrat_ab(state, art, stufe_min) < anzahl:
		return mats
	var rest := anzahl
	for s in range(clampi(stufe_min, 1, 5), 6):
		var id := MaterialLibrary.werkstoff(art, s)
		var nimm := mini(rest, int(state.material_count(id)))
		if nimm > 0:
			mats[id] = nimm
			rest -= nimm
	return mats


# --- Neu würfeln ----------------------------------------------------------------------

## Kristalle je Neuwurf.
const REROLL_KRISTALLE := 1
const GRUND_NICHTS := &"nichts"          ## es gibt nichts zu würfeln (reroll_wuerfelt)
const GRUND_KRISTALL := &"kristall"      ## kein Kristall ab reroll_stufe


## Gold für einen Neuwurf, nach dem Item-Level.
static func reroll_gold(item: ItemInstance) -> int:
	return roundi((15 + item.item_level * 5) * Scaling.factor(item.item_level))


## Kristall-Stufe für einen Neuwurf: nach dem höheren von Item-Level und Party-Level
## (hebe_ziel, dasselbe Maß wie beim Nachschmieden; Lutz 2026-12-24). Nach dem Item-Level
## allein würfelte man ein niedriges Teil mit Kristallstaub vom Händler und höbe es dann.
static func reroll_stufe(state: Node, item: ItemInstance) -> int:
	return stufe_fuer_level(maxi(item.item_level, hebe_ziel(state)))


## Was ein Neuwurf jetzt verbraucht: Gold und Kristalle der reroll_stufe, danach der
## nächsthöheren. Reicht der Vorrat nicht, steht der passende Kristall da (nicht bezahlbar).
static func reroll_zahlung(state: Node, item: ItemInstance) -> Dictionary:
	var stufe := reroll_stufe(state, item)
	var kristalle := verbrauch_ab(state, &"kristall", REROLL_KRISTALLE, stufe)
	if kristalle.is_empty():
		kristalle = {MaterialLibrary.werkstoff(&"kristall", stufe): REROLL_KRISTALLE}
	return {"gold": reroll_gold(item), "materials": kristalle}


## &"" = der Neuwurf ist möglich und bezahlbar, sonst der Grund (GRUND_*).
static func reroll_pruefen(state: Node, item: ItemInstance) -> StringName:
	if reroll_wuerfelt(item) <= 0:
		return GRUND_NICHTS
	var kosten := reroll_zahlung(state, item)
	if not state.can_pay({"gold": kosten["gold"]}):
		return GRUND_GOLD
	return &"" if state.can_pay(kosten) else GRUND_KRISTALL


## Zahlt den Neuwurf und würfelt. Rückgabe wie reroll_pruefen (&"" = gewürfelt); bei
## einem Grund bleibt alles unberührt.
static func neu_wuerfeln(state: Node, item: ItemInstance, rng: RandomNumberGenerator) -> StringName:
	var grund := reroll_pruefen(state, item)
	if grund != &"":
		return grund
	if not state.pay(reroll_zahlung(state, item)):
		return GRUND_KRISTALL
	reroll(item, rng)
	return &""


## Wie viele Affixe würfelt „Neu würfeln“ bei diesem Item tatsächlich neu? Die
## Affix-Anzahl der Seltenheit minus den gezielt gesetzten Affix (er bleibt); ein
## Boss-Affix liegt darüber und zählt nicht mit. 0 = der Wurf würde nichts ändern.
static func reroll_wuerfelt(item: ItemInstance) -> int:
	if item == null:
		return 0
	var bleibt := 0
	if item.gezielt_id != &"":
		for affix in item.affixes:
			if affix.id == item.gezielt_id and affix.boss_id == &"":
				bleibt = 1
				break
	return maxi(0, int(LootGenerator.AFFIX_COUNT.get(item.rarity, 0)) - bleibt)


## Würfelt die Affixe eines Items neu — Basis, Level und Rarity bleiben,
## ein Boss-Affix (BossBeute) bleibt samt Qualitäts-Roll erhalten, ebenso der
## mit Splittern gezielt gesetzte Affix (Item.gezielt_id): er zählt als einer der
## Affix-Plätze, die übrigen werden neu gewürfelt.
## Auch die Qualitäts-Rolls werden neu gewürfelt (der eigentliche Jackpot).
static func reroll(item: ItemInstance, rng: RandomNumberGenerator) -> void:
	var boss_affix: Affix = null
	var boss_roll := 1.0
	var gezielt: Affix = null
	var gezielt_roll := 1.0
	for i in item.affixes.size():
		if item.affixes[i].boss_id != &"":
			boss_affix = item.affixes[i]
			boss_roll = item.affix_roll(i)
		elif item.gezielt_id != &"" and item.affixes[i].id == item.gezielt_id:
			gezielt = item.affixes[i]
			gezielt_roll = item.affix_roll(i)
	var empty: Array[Affix] = []
	var empty_rolls: Array[float] = []
	item.affixes = empty
	item.affix_rolls = empty_rolls
	if gezielt != null:
		item.affixes.append(gezielt)
		item.affix_rolls.append(gezielt_roll)
	LootGenerator.apply_random_affixes(item, rng)
	if boss_affix != null:
		item.affixes.append(boss_affix)
		item.affix_rolls.append(boss_roll)


# --- Affix-Splitter: Zerlegen und gezielt Setzen -----------------------------------
# Funde lassen sich zu Splittern zerlegen (Ertrag je Affix nach dessen Seltenheit);
# mit Splittern setzt die Schmiede einen gewählten Affix anstelle eines vorhandenen.
# Höchstens ein gezielter Affix je Item; die Güte (Qualitäts-Roll) bleibt Zufall.
# Selbst Geschmiedetes, Gekauftes und Graues gibt keine Splitter. Die Kosten liegen
# beim Dreifachen des Ertrags: Zerlegen und neu Setzen lohnt nie.

## Splitter je zerlegtem Affix, nach Affix.rarity (Boss- und Regel-Affixe: legendär).
const SPLITTER_ERTRAG := {
	Enums.Rarity.COMMON: 1,
	Enums.Rarity.MAGIC: 2,
	Enums.Rarity.RARE: 3,
	Enums.Rarity.EPIC: 5,
	Enums.Rarity.LEGENDARY: 8,
}
## Splitter, die ein gezielter Affix dieser Seltenheit kostet.
const SPLITTER_KOSTEN := {
	Enums.Rarity.COMMON: 4,
	Enums.Rarity.MAGIC: 7,
	Enums.Rarity.RARE: 10,
	Enums.Rarity.EPIC: 16,
	Enums.Rarity.LEGENDARY: 25,
}

## Gründe, warum ein gezielter Affix nicht gesetzt wird (affix_setzen); &"" = geht.
const GRUND_TASCHEN := &"taschen"    ## das Item liegt nicht in den Taschen
const GRUND_GEZIELT := &"gezielt"    ## das Item trägt schon einen gezielten Affix
const GRUND_STELLE := &"stelle"      ## diese Stelle gibt es nicht oder ist Boss/Regelbruch
const GRUND_AFFIX := &"affix"        ## der Affix passt nicht auf dieses Item
const GRUND_GOLD := &"gold"
const GRUND_SPLITTER := &"splitter"


## Das Splitter-Material einer Stufe (1..5).
static func splitter_id(stufe: int) -> StringName:
	return MaterialLibrary.werkstoff(&"splitter", clampi(stufe, 1, 5))


## Splitter-Stufe zu einem Item-Level: dieselben Grenzen wie bei den Werkstoffen.
static func splitter_stufe(level: int) -> int:
	return stufe_fuer_level(level)


## Stufe der Splitter, die dieses Teil beim Zerlegen gibt.
static func zerlege_stufe(item: ItemInstance) -> int:
	return splitter_stufe(item.ursprungs_level())


## Splitter, die dieses Teil beim Zerlegen gibt: Summe über seine Affixe, nach
## deren Seltenheit. Selbst Gemachtes und Teile ohne Affix: 0.
static func zerlege_ertrag(item: ItemInstance) -> int:
	if item == null or item.gemacht:
		return 0
	var summe := 0
	for affix in item.affixes:
		summe += int(SPLITTER_ERTRAG.get(affix.rarity, 0))
	return summe


## Zerlegt die Teile aus den Taschen von `state` (GameState) zu Splittern der
## Stufe ihres Ursprungs-Levels: Nachschmieden macht aus billigen Teilen keine edlen
## Splitter. Teile ohne Ertrag und Teile außerhalb der Taschen
## bleiben unberührt. Danach rückt die Warteliste nach. Liefert {"teile": Zahl der
## zerlegten Teile, "splitter": Summe, "stufen": {Stufe: Splitter}}.
static func zerlegen(state: Node, items: Array) -> Dictionary:
	var ergebnis := {"teile": 0, "splitter": 0, "stufen": {}}
	for item: ItemInstance in items:
		var ertrag := zerlege_ertrag(item)
		if ertrag <= 0 or not state.inventory.has(item):
			continue
		var stufe := zerlege_stufe(item)
		state.inventory.erase(item)
		state.add_material(splitter_id(stufe), ertrag)
		ergebnis["teile"] = int(ergebnis["teile"]) + 1
		ergebnis["splitter"] = int(ergebnis["splitter"]) + ertrag
		ergebnis["stufen"][stufe] = int(ergebnis["stufen"].get(stufe, 0)) + ertrag
	if int(ergebnis["teile"]) > 0:
		state.warteliste_nachruecken()
	return ergebnis


## Splitter der Stufe `stufe_min` und höher im Vorrat von `state`.
static func splitter_vorrat(state: Node, stufe_min: int) -> int:
	return vorrat_ab(state, &"splitter", stufe_min)


## Zieht `anzahl` Splitter ab Stufe `stufe_min` ab, die niedrigste passende Stufe
## zuerst. Ganz oder gar nicht.
static func splitter_abziehen(state: Node, anzahl: int, stufe_min: int) -> bool:
	if anzahl <= 0:
		return true
	var mats := verbrauch_ab(state, &"splitter", anzahl, stufe_min)
	return not mats.is_empty() and state.pay({"materials": mats})


## Kann dieser Affix auf dem Item ersetzt werden? Boss-Affixe, Regelbrecher und
## Wandel-Affixe nicht (reine Funde).
static func ist_ersetzbar(affix: Affix) -> bool:
	return affix.boss_id == &"" and affix.regelbruch == &"" and not affix.ist_wandel()


## Stellen im Affix-Feld des Items, die ein gezielter Affix ersetzen darf.
static func ersetzbare_stellen(item: ItemInstance) -> Array[int]:
	var result: Array[int] = []
	for i in item.affixes.size():
		if ist_ersetzbar(item.affixes[i]):
			result.append(i)
	return result


## Kann das Item einen gezielten Affix bekommen (noch keinen, mindestens eine
## ersetzbare Stelle)?
static func ist_zielbar(item: ItemInstance) -> bool:
	return item != null and item.gezielt_id == &"" and not ersetzbare_stellen(item).is_empty()


## Affixe, die anstelle von Stelle `index` gesetzt werden dürfen: der Pool des
## Items (Level, Slot) ohne die Affixe, die es schon trägt, und ohne Konflikt mit
## den übrigen (Affix.passt_zu). Seltenste zuerst, sonst in Pool-Reihenfolge.
static func setzbare_affixe(item: ItemInstance, index: int) -> Array[Affix]:
	var rest: Array[Affix] = []
	var vorhanden := {}
	for i in item.affixes.size():
		vorhanden[item.affixes[i].id] = true
		if i != index:
			rest.append(item.affixes[i])
	var kandidaten: Array[Affix] = []
	for affix in LootGenerator.affix_pool(item):
		if not vorhanden.has(affix.id) and affix.passt_zu(rest):
			kandidaten.append(affix)
	var stelle := {}
	for i in kandidaten.size():
		stelle[kandidaten[i]] = i
	kandidaten.sort_custom(func(a: Affix, b: Affix) -> bool:
		if a.rarity != b.rarity:
			return a.rarity > b.rarity
		return stelle[a] < stelle[b])
	return kandidaten


## Gruppe eines Affixes für die Auswahl: skill (Skill-Affixe, MP-Ersparnis),
## element (Rider, Resistenzen), prozent oder werte (Attribute, Schaden, Rüstung,
## Zauberkraft).
static func affix_gruppe(affix: Affix) -> StringName:
	if affix.ist_skill_affix() or affix.mp_cost_reduction > 0:
		return &"skill"
	if affix.element_damage > 0 or affix.element_resist > 0:
		return &"element"
	if affix.prozent_art != &"":
		return &"prozent"
	return &"werte"


## Kosten eines gezielten Affixes: {"splitter": Anzahl, "stufe": niedrigste
## nutzbare Splitter-Stufe, "gold": Neuwurf-Gold × (1 + Seltenheit des Affixes)}.
static func setzen_kosten(item: ItemInstance, affix: Affix) -> Dictionary:
	return {
		"splitter": int(SPLITTER_KOSTEN.get(affix.rarity, 0)),
		"stufe": splitter_stufe(item.item_level),
		"gold": reroll_gold(item) * (1 + int(affix.rarity)),
	}


## &"" = der Affix darf anstelle von Stelle `index` gesetzt und bezahlt werden,
## sonst der Grund (GRUND_*).
static func setzen_pruefen(state: Node, item: ItemInstance, index: int, affix: Affix) -> StringName:
	if item == null or not state.inventory.has(item):
		return GRUND_TASCHEN
	if item.gezielt_id != &"":
		return GRUND_GEZIELT
	if index < 0 or index >= item.affixes.size() or not ist_ersetzbar(item.affixes[index]):
		return GRUND_STELLE
	var passend := false
	for kandidat in setzbare_affixe(item, index):
		if kandidat.id == affix.id:
			passend = true
			break
	if not passend:
		return GRUND_AFFIX
	var kosten := setzen_kosten(item, affix)
	if int(state.gold) < int(kosten["gold"]):
		return GRUND_GOLD
	if splitter_vorrat(state, int(kosten["stufe"])) < int(kosten["splitter"]):
		return GRUND_SPLITTER
	return &""


## Setzt `affix` anstelle von Stelle `index`: zahlt Gold und Splitter, würfelt die
## Güte neu und merkt den Affix als gezielt. Rückgabe wie setzen_pruefen (&"" =
## gesetzt); bei einem Grund bleibt alles unberührt.
static func affix_setzen(state: Node, item: ItemInstance, index: int, affix: Affix,
		rng: RandomNumberGenerator) -> StringName:
	var grund := setzen_pruefen(state, item, index, affix)
	if grund != &"":
		return grund
	var kosten := setzen_kosten(item, affix)
	if not state.pay({"gold": int(kosten["gold"])}):
		return GRUND_GOLD
	if not splitter_abziehen(state, int(kosten["splitter"]), int(kosten["stufe"])):
		state.gold += int(kosten["gold"])  # Vorrat reichte doch nicht: Gold zurück
		return GRUND_SPLITTER
	while item.affix_rolls.size() < item.affixes.size():
		item.affix_rolls.append(1.0)
	item.affixes[index] = affix
	item.affix_rolls[index] = snappedf(rng.randf_range(LootGenerator.AFFIX_ROLL_MIN,
		LootGenerator.AFFIX_ROLL_MAX), 0.01) if affix.rollt() else 1.0
	item.gezielt_id = affix.id
	return &""


# --- Nachschmieden: ein Teil auf das Party-Level heben -------------------------------
# Es steigt nur das Item-Level: Basis, Seltenheit, Affixe samt Güte, Boss-Affix,
# Regelbrecher, Wandel und gezielter Affix bleiben, die Werte wachsen wie bei einem
# gleich guten Teil dieses Levels. Ein weiter Sprung zählt mehrere Hebungen: Sonst
# würfelte man ein Teil auf Level 1 für Kleingeld perfekt und höbe es zum Preis einer.
# Das Teil merkt sich die Zahl der Hebungen (jede macht die nächste teurer) und sein
# Ursprungs-Level (Stufe seiner Splitter).

## Normale Kämpfe, die die erste Hebung kostet, und der Faktor je früherer Hebung.
const HEBEN_KAEMPFE := 2.0
const HEBEN_FAKTOR := 1.5
## Je angefangene so viele Level zählt ein Sprung eine Hebung.
const HEBEN_SPRUNG := 10
## Höchster Preis (sicher als JSON-Zahl speicherbar).
const PREIS_MAX := 9_000_000_000_000_000

const GRUND_BESITZ := &"besitz"          ## weder in den Taschen noch von eigenen Helden getragen
const GRUND_LEVEL := &"level"            ## steht schon auf dem Ziel-Level oder darüber
const GRUND_WERKSTOFF := &"werkstoff"


## Teile, die Nachschmieden und Prägen nehmen: Ausrüstung der eigenen Helden (beide
## Waffensätze, Party vor Bank), dann die Taschen. Die Warteliste zählt nicht.
static func eigene_teile(state: Node) -> Array[ItemInstance]:
	var teile: Array[ItemInstance] = []
	for eintrag: Array in getragenes(state):
		teile.append(eintrag[1])
	teile.append_array(state.inventory)
	return teile


## Der eigene Held, der das Teil trägt, sonst null.
static func traeger(state: Node, item: ItemInstance) -> Combatant:
	for eintrag: Array in getragenes(state):
		if eintrag[1] == item:
			return eintrag[0]
	return null


## [[Held, Teil], …] der eigenen Helden (ohne die Helden von Koop-Gästen).
static func getragenes(state: Node) -> Array:
	var result := []
	var helden: Array[Combatant] = state.eigene_helden()
	helden.append_array(state.reserve)
	for held in helden:
		for satz: Dictionary in [held.equipment, held.weapon_set_b]:
			for slot in satz:
				if satz[slot] != null:
					result.append([held, satz[slot]])
	return result


## Level, auf das Nachschmieden hebt: das durchschnittliche Party-Level. Helden von
## Koop-Gästen können es senken, aber nicht über den Schnitt der eigenen heben.
static func hebe_ziel(state: Node) -> int:
	return mini(int(state.average_party_level()), int(state.eigenes_party_level()))


## Gegnerstufe, auf der eine Party dieses Levels üblicherweise kämpft. Funde haben als
## Item-Level die Stufe ihrer Ebene, eine Party liegt darüber: gemessen am 2026-12-23
## Level 9 auf Stufe 7, 16 auf 14, 34 auf 29, 58 auf 53, 68 auf 63. Der Preis der
## Hebung hängt an dieser Stufe, sonst wären es auf Party-Level rund drei Kämpfe.
static func stufe_fuer_party(level: int) -> int:
	return maxi(1, level - mini(5, level / 8))


## Gegnerstufe, nach der ein Teil beim Prägen zählt: Funde ihr Item-Level, gehobene
## Teile die übliche Stufe ihres Party-Levels, nie weniger als vor der Hebung.
static func teil_stufe(item: ItemInstance) -> int:
	return maxi(item.ursprungs_level(), stufe_fuer_party(item.item_level))


## Kategorie (KATEGORIEN), zu der eine Basis gehört; {} = keine.
static func kategorie_von(base_id: StringName) -> Dictionary:
	for k in KATEGORIEN:
		if base_id in k["bases"]:
			return k
	return {}


## Wie viele Hebungen der Sprung des Teils auf `ziel` zählt (0 = es ist nicht darunter).
static func hebe_zahl(item: ItemInstance, ziel: int) -> int:
	return ceili(maxi(0, ziel - item.item_level) / float(HEBEN_SPRUNG))


## Kosten des Sprungs auf `ziel`, alle gezählten Hebungen zusammen und zum Preis des
## Ziel-Levels: Gold von HEBEN_KAEMPFE Kämpfen × HEBEN_FAKTOR je früherer Hebung
## (geometrische Summe) und je Hebung ein Werkstoff der Stufe des Ziel-Levels (die
## erste Art im Rezept der Kategorie).
static func heben_kosten(item: ItemInstance, ziel: int) -> Dictionary:
	var anzahl := hebe_zahl(item, ziel)
	var kaempfe := HEBEN_KAEMPFE * pow(HEBEN_FAKTOR, item.hebungen) \
		* (pow(HEBEN_FAKTOR, anzahl) - 1.0) / (HEBEN_FAKTOR - 1.0)
	var stufe := stufe_fuer_party(ziel)
	var gold := PREIS_MAX
	if kaempfe * LootGenerator.kampf_gold(stufe) < PREIS_MAX:
		gold = LootGenerator.kampf_preis(kaempfe, stufe)
	var rezept: Dictionary = kategorie_von(item.base.id).get("rezept", {&"erz": 1})
	return {"gold": gold, "materials": {
		MaterialLibrary.werkstoff(rezept.keys()[0], stufe_fuer_level(ziel)): anzahl}}


## Das Teil, wie es nach der Hebung auf `ziel` aussähe (Kopie für die Vorschau).
static func gehoben(item: ItemInstance, ziel: int) -> ItemInstance:
	var kopie := ItemInstance.from_dict(item.to_dict())
	if kopie != null:
		_auf_level(kopie, ziel)
	return kopie


static func _auf_level(item: ItemInstance, ziel: int) -> void:
	item.herkunft_level = item.ursprungs_level()
	item.hebungen += hebe_zahl(item, ziel)
	item.item_level = ziel


## &"" = das Teil lässt sich heben und bezahlen, sonst der Grund (GRUND_*).
static func heben_pruefen(state: Node, item: ItemInstance) -> StringName:
	if item == null or not eigene_teile(state).has(item):
		return GRUND_BESITZ
	var ziel := hebe_ziel(state)
	if item.item_level >= ziel:
		return GRUND_LEVEL
	var kosten := heben_kosten(item, ziel)
	if not state.can_pay({"gold": kosten["gold"]}):
		return GRUND_GOLD
	return &"" if state.can_pay(kosten) else GRUND_WERKSTOFF


## Hebt das Teil auf hebe_ziel und zahlt. Rückgabe wie heben_pruefen (&"" =
## gehoben); bei einem Grund bleibt alles unberührt.
static func heben(state: Node, item: ItemInstance) -> StringName:
	var grund := heben_pruefen(state, item)
	if grund != &"":
		return grund
	var ziel := hebe_ziel(state)
	if not state.pay(heben_kosten(item, ziel)):
		return GRUND_GOLD
	_auf_level(item, ziel)
	var held := traeger(state, item)
	if held != null:
		held.recompute_derived()  # Attribute des Teils wirken auf HP und MP
	return &""


# --- Prägen: ein Boss-Affix aus einer Boss-Essenz ------------------------------------
# Eine Essenz (GameState.essenzen_frei) setzt einen der Boss-Affixe ihres großen
# Bosses auf ein Teil der Wahl. Es bleibt bei höchstens einem Boss-Affix je Teil: ein
# vorhandener wird ersetzt. Güte, Plätze und Obergrenzen (BossBeute.DECKEL) sind
# dieselben wie bei Boss-Beute; wie dort steht ein Boss-Affix neben jedem anderen Affix
# („+x Rüstung“ neben „+x % Rüstung“: erst die Summe, dann die Prozente).

## Normale Kämpfe, die eine Prägung kostet.
const PRAEGE_KAEMPFE := 10.0

const GRUND_ESSENZ := &"essenz"          ## keine freie Essenz dieses Bosses
const GRUND_SLOT := &"slot"              ## diesen Affix gibt es nicht auf diesem Platz


## Boss-Affixe, die die Essenz dieses großen Bosses prägen kann.
static func praege_affixe(boss_id: StringName) -> Array[Affix]:
	return ItemLibrary.boss_affixe(GrosseBosse.grundtyp(boss_id))


## Stelle des Boss-Affixes im Affix-Feld des Teils, −1 = keiner.
static func boss_affix_stelle(item: ItemInstance) -> int:
	for i in item.affixes.size():
		if item.affixes[i].boss_id != &"":
			return i
	return -1


## &"" = diesen Affix gibt es auf dem Platz des Teils, sonst GRUND_SLOT. Dieselbe
## Bedingung wie BossBeute.boss_affix_hinzufuegen.
static func praege_passt(item: ItemInstance, affix: Affix) -> StringName:
	if not affix.allowed_slots.is_empty() and item.base.slot not in affix.allowed_slots:
		return GRUND_SLOT
	return &""


## Kosten einer Prägung (ohne die Essenz): Gold von PRAEGE_KAEMPFE Kämpfen auf der
## höheren Stufe aus Teil und Boss.
static func praege_kosten(item: ItemInstance, boss_id: StringName) -> Dictionary:
	return {"gold": LootGenerator.kampf_preis(PRAEGE_KAEMPFE,
		maxi(teil_stufe(item), GrosseBosse.stufe(boss_id)))}


## &"" = die Prägung ist möglich und bezahlbar, sonst der Grund (GRUND_*).
static func praege_pruefen(state: Node, item: ItemInstance, boss_id: StringName, affix: Affix) -> StringName:
	if item == null or not eigene_teile(state).has(item):
		return GRUND_BESITZ
	if int(state.essenzen_frei(boss_id)) <= 0:
		return GRUND_ESSENZ
	if affix == null or not praege_affixe(boss_id).has(affix):
		return GRUND_AFFIX
	var grund := praege_passt(item, affix)
	if grund != &"":
		return grund
	return &"" if state.can_pay(praege_kosten(item, boss_id)) else GRUND_GOLD


## Prägt `affix` auf das Teil: zahlt Gold und eine Essenz, würfelt die Güte und
## ersetzt einen vorhandenen Boss-Affix. Rückgabe wie praege_pruefen (&"" = geprägt);
## bei einem Grund bleibt alles unberührt.
static func praegen(state: Node, item: ItemInstance, boss_id: StringName, affix: Affix,
		rng: RandomNumberGenerator) -> StringName:
	var grund := praege_pruefen(state, item, boss_id, affix)
	if grund != &"":
		return grund
	if not state.pay(praege_kosten(item, boss_id)):
		return GRUND_GOLD
	state.essenz_verbrauchen(boss_id)
	while item.affix_rolls.size() < item.affixes.size():
		item.affix_rolls.append(1.0)
	var stelle := boss_affix_stelle(item)
	if stelle < 0:
		stelle = item.affixes.size()
		item.affixes.append(affix)
		item.affix_rolls.append(1.0)
	item.affixes[stelle] = affix
	item.affix_rolls[stelle] = snappedf(rng.randf_range(LootGenerator.AFFIX_ROLL_MIN,
		LootGenerator.AFFIX_ROLL_MAX), 0.01)
	item.essenz = boss_id
	var held := traeger(state, item)
	if held != null:
		held.recompute_derived()
	return &""
