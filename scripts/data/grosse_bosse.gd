class_name GrosseBosse
extends RefCounted
## Die zehn benannten großen Bosse des Haupt-Dungeons (Ebene 15, 30 … 150).
## Eine Tabelle für Kampf, Optik, Anzeige, Fortschritt und Welt-Prüfsumme.
##
## `ebene` ist der Index ab 0 (14 = „Ebene 15“). `basis` ist der Grundtyp für
## Beute, Material, Bestiarium und Händler-Aufträge; Gestalt, Regel und Name
## gehören dem großen Boss. Ab Ebene 165 stehen wieder gewürfelte große Bosse.
##
## Wer Reihenfolge, Ebene, Basis oder Faktoren ändert, ändert die Welt aller
## Spieler: neue Prüfsumme im Test und Net.PROTOCOL_VERSION + 1.

const REIHE: Array[StringName] = [&"ahnin", &"koenig", &"schmied", &"wurm", &"glocke",
	&"wurzel", &"zwillinge", &"hirsch", &"weberin", &"torwaechter"]

## `hp` und `schaden`: Faktoren auf die üblichen Boss-Werte dieser Stufe
## (gemessen mit balance_sim.gd, Schalter GROSS=1). `farbe`: Leitfarbe, ein
## Schlüssel aus Stil3D.PAL. `rune`: zusätzliche Belohnung beim ersten Sieg.
const BOSSE := {
	&"ahnin": {"ebene": 14, "basis": &"kristallkoenigin", "farbe": "kristall",
		"hp": 6.6, "schaden": 2.45, "rune": &"",
		"name": ["Die Blinde Ahnin", "The Blind Ancestress"],
		"titel": ["Mutter der stillen Wasser", "Mother of the Still Waters"],
		"regel": ["Gezeiten: Zwei Runden Ebbe, alle direkten Treffer +30 % Schaden und doppelter Verlust an Standfestigkeit. Dann zwei Runden Flut, −25 % Schaden und kein Verlust. Ihre Aufladung ist ausgenommen.",
			"Tides: two rounds of ebb, all direct hits +30% damage and double poise loss. Then two rounds of flood, −25% damage and no poise loss. Her charge-up is exempt."]},
	&"koenig": {"ebene": 29, "basis": &"nekromant", "farbe": "gold",
		"hp": 3.7, "schaden": 5.5, "rune": &"",
		"name": ["Der Leere König", "The Hollow King"],
		"titel": ["Herr des verlassenen Throns", "Lord of the Forsaken Throne"],
		"regel": ["Hofstaat: Solange ein Diener lebt, verliert er durch Treffer keine Standfestigkeit. Jeder gefallene Diener nimmt ihm Standfestigkeit.",
			"Court: while a servant lives, hits do not reduce his poise. Every fallen servant takes some of his poise."]},
	&"schmied": {"ebene": 44, "basis": &"aschekoloss", "farbe": "flamme",
		"hp": 4.2, "schaden": 3.8, "rune": &"",
		"name": ["Der Kettenschmied", "The Chain Smith"],
		"titel": ["Meister der letzten Esse", "Master of the Last Forge"],
		"regel": ["Hitze: Treffer heizen ihn auf, jede Runde kühlt er ab. Bei voller Hitze trifft ein Feuerausbruch alle Helden. Taumeln leert die Hitze.",
			"Heat: hits heat him up, every round he cools down. At full heat an eruption strikes all heroes. Staggering empties the heat."]},
	&"wurm": {"ebene": 59, "basis": &"troll", "farbe": "bernstein",
		"hp": 2.9, "schaden": 2.25, "rune": &"",
		"name": ["Der Schlundwurm", "The Maw Worm"],
		"titel": ["Der Hunger unter dem Stein", "The Hunger Beneath the Stone"],
		"regel": ["Im Rachen: In jeder Phase verschluckt er einen Helden. Der Verschluckte verliert HP, seine Treffer nehmen doppelt Standfestigkeit. Brechen befreit ihn, sonst kommt er nach drei Runden frei.",
			"In the Maw: in every phase he swallows a hero. The swallowed hero loses HP, and their hits take double poise. Breaking him frees them, otherwise they are released after three rounds."]},
	&"glocke": {"ebene": 74, "basis": &"golem", "farbe": "messing_hell",
		"hp": 3.0, "schaden": 1.95, "rune": &"rune_legendaer",
		"name": ["Der Glockenwächter", "The Bell Warden"],
		"titel": ["Der die Stunden zählt", "He Who Counts the Hours"],
		"regel": ["Glockenschlag: Jeder Zug, den er ungebrochen erlebt, ist ein Schlag. Ab dem vierten Schlag handelt er zweimal je Runde. Brechen setzt die Schläge auf null.",
			"Bell toll: every turn he takes unbroken is one toll. From the fourth toll he acts twice per round. Breaking him resets the tolls."]},
	&"wurzel": {"ebene": 89, "basis": &"baer", "farbe": "moos",
		"hp": 2.9, "schaden": 2.05, "rune": &"",
		"name": ["Der Wurzelvater", "The Root Father"],
		"titel": ["Der älteste Wald", "The Oldest Forest"],
		"regel": ["Dornenrinde: Verliert er in einer Runde durch direkte Treffer zu viele HP, trifft die Hälfte des Überschusses die Party. Im Taumeln gilt das nicht.",
			"Thorn bark: if he loses too many HP to direct hits in one round, half of the excess strikes the party. This does not apply while he staggers."]},
	&"zwillinge": {"ebene": 104, "basis": &"demonenkonig", "farbe": "glut",
		"hp": 1.35, "schaden": 1.9, "rune": &"",
		"name": ["Die Zwillingsglut", "The Twin Embers"],
		"titel": ["Glut und Frost aus einem Herzen", "Ember and Frost of One Heart"],
		"regel": ["Zwillingsseelen: Fällt nur einer der beiden, steht er nach einer Runde wieder auf, und der andere richtet bis dahin mehr Schaden an. Sie sterben nur gemeinsam.",
			"Twin souls: if only one of the two falls, it rises again after one round, and until then the other deals more damage. They only die together."]},
	&"hirsch": {"ebene": 119, "basis": &"verfluchtbock", "farbe": "stern",
		"hp": 2.9, "schaden": 2.55, "rune": &"",
		"name": ["Der Laternenhirsch", "The Lantern Stag"],
		"titel": ["Wächter der verirrten Seelen", "Keeper of Lost Souls"],
		"regel": ["Irrlicht: Ein Held trägt das Irrlicht und verliert HP. Am Rundenende springt es zum gesündesten Helden und wird stärker. Brechen setzt es zurück.",
			"Will-o'-wisp: one hero carries the wisp and loses HP. At the end of the round it leaps to the healthiest hero and grows stronger. Breaking him resets it."]},
	&"weberin": {"ebene": 134, "basis": &"hexenmeisterin", "farbe": "seele",
		"hp": 5.0, "schaden": 3.35, "rune": &"",
		"name": ["Die Weberin", "The Weaver"],
		"titel": ["Spinnerin der letzten Fäden", "Spinner of the Last Threads"],
		"regel": ["Gelege: Sie legt Kokons, aus denen nach zwei Runden Begleiter schlüpfen. Kokons lassen sich zerstören und zerfallen, wenn sie taumelt.",
			"Brood: she lays cocoons that hatch into companions after two rounds. Cocoons can be destroyed and crumble when she staggers."]},
	&"torwaechter": {"ebene": 149, "basis": &"todesmeister", "farbe": "treppe_licht",
		"hp": 2.05, "schaden": 2.0, "rune": &"rune_regel",
		"name": ["Der Letzte Torwächter", "The Last Gatekeeper"],
		"titel": ["Was hinter ihm liegt, hat keinen Namen", "What Lies Behind Him Has No Name"],
		"regel": ["Zwei Arme: Der Schildarm halbiert direkte Treffer auf den Körper, der Schlagarm führt die schweren Angriffe. Beide sind eigene Ziele und wachsen in jeder Phase nach.",
			"Two arms: the shield arm halves direct hits on the body, the striking arm delivers the heavy attacks. Both are separate targets and grow back in every phase."]},
}

## Zustand einer Boss-Regel für die Anzeige: [Deutsch, Englisch] mit {wert},
## {max} und {runden}. Übers Netz gehen nur Art und Zahlen.
const ANZEIGEN := {
	&"ebbe": ["Ebbe, noch {runden} R.", "Ebb, {runden} rd. left"],
	&"flut": ["Flut, noch {runden} R.", "Flood, {runden} rd. left"],
	&"hofstaat": ["Diener {wert}/{max}", "Servants {wert}/{max}"],
	&"hitze": ["Hitze {wert}/{max}", "Heat {wert}/{max}"],
	&"rachen_boss": ["Verschluckt: {runden} R.", "Swallowed: {runden} rd."],
	&"rachen_held": ["Im Rachen, {runden} R.", "In the maw, {runden} rd."],
	&"schlag": ["Schläge {wert}/{max}", "Tolls {wert}/{max}"],
	&"dornen": ["Dornen {wert}/{max} %", "Thorns {wert}/{max} %"],
	&"zwilling": ["Steht auf in {runden} R.", "Rises in {runden} rd."],
	&"irrlicht": ["Irrlicht Stufe {wert}", "Wisp stage {wert}"],
	&"kokon": ["Schlüpft in {runden} R.", "Hatches in {runden} rd."],
	&"schildarm": ["Schildarm: −{wert} % Schaden", "Shield arm: −{wert}% damage"],
	&"schlagarm": ["Ohne Schlagarm: keine Aufladung", "No striking arm: no charge-up"],
}

## Körper mit eigenem Namen neben dem Boss (Combatant.boss_figur): [DE, EN]. Der
## Koop-Gast übersetzt sie damit in seine Sprache.
const KOERPER_NAMEN := {
	&"zwillinge": ["Glutzwilling", "Ember Twin"],
	&"zwilling_frost": ["Frostzwilling", "Frost Twin"],
	&"diener": ["Diener des Throns", "Servant of the Throne"],
	&"kokon": ["Kokon", "Cocoon"],
	&"schildarm": ["Schildarm", "Shield Arm"],
	&"schlagarm": ["Schlagarm", "Striking Arm"],
}

const GOLD_BASIS := 600  ## Erstsieg: Scaling.gold_preis(GOLD_BASIS, Boss-Stufe)


## Nur für die Balance-Sim (GROSS=1): Faktoren zusätzlich zu denen der Tabelle.
static var mess_faktor := {"hp": 1.0, "schaden": 1.0}


## Faktor eines Bosses auf HP („hp“) oder Angriffswerte („schaden“).
static func faktor(id: StringName, feld: String) -> float:
	return float(BOSSE[id][feld]) * float(mess_faktor[feld])


## Boss auf dieser Haupt-Ebene (Index ab 0), &"" = keiner der zehn.
static func auf_ebene(ebene: int) -> StringName:
	for id in REIHE:
		if int(BOSSE[id]["ebene"]) == ebene:
			return id
	return &""


## Wie auf_ebene, aber nur im Haupt-Dungeon: Portal- und Testkarten haben
## keine großen Bosse mit Namen.
static func auf_karte(card: DungeonCard, ebene: int) -> StringName:
	if card == null or card.haupt_ebene < 0:
		return &""
	return auf_ebene(ebene)


## Beitrag zur Welt-Prüfsumme. Faktoren als ganze Tausendstel, damit keine
## Kommazahl in der Welt steckt.
static func pruefteile() -> Array:
	var teile: Array = []
	for id in REIHE:
		var daten: Dictionary = BOSSE[id]
		teile.append_array([String(id), int(daten["ebene"]), String(daten["basis"]),
			roundi(float(daten["hp"]) * 1000.0), roundi(float(daten["schaden"]) * 1000.0)])
	return teile


static func gibt_es(id: StringName) -> bool:
	return BOSSE.has(id)


static func anzeige_name(id: StringName) -> String:
	return _text(id, "name")


## Name eines Körpers aus KOERPER_NAMEN, "" = trägt keinen eigenen.
static func koerper_name(gestalt: StringName) -> String:
	var paar: Array = KOERPER_NAMEN.get(gestalt, [])
	return Loc.pick(String(paar[0]), String(paar[1])) if not paar.is_empty() else ""


static func titel(id: StringName) -> String:
	return _text(id, "titel")


static func regel_text(id: StringName) -> String:
	return _text(id, "regel")


static func farbe(id: StringName) -> String:
	return String(BOSSE[id]["farbe"]) if BOSSE.has(id) else "boss_siegel"


static func _text(id: StringName, feld: String) -> String:
	if not BOSSE.has(id):
		return ""
	var paar: Array = BOSSE[id][feld]
	return Loc.pick(String(paar[0]), String(paar[1]))


## Neue Regel-Instanz für einen Kampf; null für unbekannte Bosse.
static func regel_fuer(id: StringName) -> BossRegel:
	if not BOSSE.has(id):
		return null
	var skript := load("res://scripts/combat/bossregeln/%s.gd" % id) as GDScript
	return skript.new() as BossRegel if skript != null else null


## Text zu einem Zustand aus BossRegel.anzeige ({} = kein Text). Zahlen kommen
## beim Koop-Gast als Kommazahlen an, deshalb int().
static func anzeige_text(daten: Dictionary) -> String:
	var paar: Array = ANZEIGEN.get(StringName(String(daten.get("art", ""))), [])
	if paar.is_empty():
		return ""
	return Loc.pick(String(paar[0]), String(paar[1])).format({"wert": int(daten.get("wert", 0)),
		"max": int(daten.get("max", 0)), "runden": int(daten.get("runden", 0))})
