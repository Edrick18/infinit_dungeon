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
		"hp": 3.7, "schaden": 6.0, "rune": &"",
		"name": ["Der Leere König", "The Hollow King"],
		"titel": ["Herr des verlassenen Throns", "Lord of the Forsaken Throne"],
		"regel": ["Hofstaat: Solange ein Diener lebt, verliert er durch Treffer keine Standfestigkeit. Jeder gefallene Diener nimmt ihm Standfestigkeit.",
			"Court: while a servant lives, hits do not reduce his poise. Every fallen servant takes some of his poise."]},
	&"schmied": {"ebene": 44, "basis": &"aschekoloss", "farbe": "flamme",
		"hp": 7.5, "schaden": 3.5, "rune": &"",
		"name": ["Der Kettenschmied", "The Chain Smith"],
		"titel": ["Meister der letzten Esse", "Master of the Last Forge"],
		"regel": ["Hitze: jede Runde +2 je Held, der ihn trifft, −1 je anderem. Je Hitze erleidet er 10 % mehr direkten Schaden. Voll am Rundenende: Feuerausbruch auf alle, seine Standfestigkeit füllt sich. Taumeln leert die Hitze.",
			"Heat: each round +2 per hero who hits him, −1 per other hero. He takes 10% more direct damage per heat. Full at the end of a round: eruption on all heroes, his poise refills. Staggering empties the heat."]},
	&"wurm": {"ebene": 59, "basis": &"troll", "farbe": "bernstein",
		"hp": 3.55, "schaden": 2.25, "rune": &"",
		"name": ["Der Schlundwurm", "The Maw Worm"],
		"titel": ["Der Hunger unter dem Stein", "The Hunger Beneath the Stone"],
		"regel": ["Im Rachen: Ist sein Maul leer, verschluckt er einen Helden. Der verliert HP, seine Treffer nehmen doppelt Standfestigkeit. Brechen befreit ihn. Bricht der Verschluckte selbst, nimmt der Wurm fünf- statt dreifachen direkten Schaden.",
			"In the Maw: when his maw is empty, he swallows a hero, who loses HP while their hits take double poise. Breaking frees them. If they break him themselves, he takes five times instead of three times the direct damage."]},
	&"glocke": {"ebene": 74, "basis": &"golem", "farbe": "messing_hell",
		"hp": 12.6, "schaden": 1.79, "rune": &"rune_legendaer",
		"name": ["Der Glockenwächter", "The Bell Warden"],
		"titel": ["Der die Stunden zählt", "He Who Counts the Hours"],
		"regel": ["Glockenschlag: Jeder seiner Züge ist ein Schlag. Im Taumeln nimmt er je Schlag dreifachen direkten Schaden, danach zählt er neu. Ab dem vierten Schlag handelt er zweimal je Runde.",
			"Bell toll: each of his turns is one toll. While staggered he takes triple direct damage per toll, then the count restarts. From the fourth toll he acts twice per round."]},
	&"wurzel": {"ebene": 89, "basis": &"baer", "farbe": "moos",
		"hp": 3.95, "schaden": 2.15, "rune": &"",
		"name": ["Der Wurzelvater", "The Root Father"],
		"titel": ["Der älteste Wald", "The Oldest Forest"],
		"regel": ["Dornenrinde: Angriffe der Helden bis zur Grenze nehmen 2 Standfestigkeit zusätzlich. Was ein Angriff darüber hinaus anrichtet, trifft den Angreifer selbst. Gebrochen und im Taumeln gilt das nicht.",
			"Thorn bark: hero attacks up to the limit take 2 extra poise. Whatever an attack deals beyond it strikes the attacker. This does not apply while he is broken or staggering."]},
	&"zwillinge": {"ebene": 104, "basis": &"demonenkonig", "farbe": "glut",
		"hp": 1.35, "schaden": 1.9, "rune": &"",
		"name": ["Die Zwillingsglut", "The Twin Embers"],
		"titel": ["Glut und Frost aus einem Herzen", "Ember and Frost of One Heart"],
		"regel": ["Zwillingsseelen: Fällt nur einer der beiden, steht er nach einer Runde wieder auf, und der andere richtet bis dahin mehr Schaden an. Sie sterben nur gemeinsam.",
			"Twin souls: if only one of the two falls, it rises again after one round, and until then the other deals more damage. They only die together."]},
	&"hirsch": {"ebene": 119, "basis": &"verfluchtbock", "farbe": "stern",
		"hp": 5.0, "schaden": 5.1, "rune": &"",
		"name": ["Der Laternenhirsch", "The Lantern Stag"],
		"titel": ["Wächter der verirrten Seelen", "Keeper of Lost Souls"],
		"regel": ["Irrlicht: Der Hirsch greift den Träger an, dessen Treffer je Stufe 15 % mehr Schaden anrichten. Wer sich konzentriert, zieht es auf sich. Es steigt jede Runde und erlischt nach dem Taumeln.",
			"Will-o'-wisp: the stag attacks its bearer, whose hits deal 15% more damage per stage. Whoever focuses draws it to themselves. It grows every round and goes out after he staggers."]},
	&"weberin": {"ebene": 134, "basis": &"hexenmeisterin", "farbe": "seele",
		"hp": 6.82, "schaden": 4.2, "rune": &"",
		"name": ["Die Weberin", "The Weaver"],
		"titel": ["Spinnerin der letzten Fäden", "Spinner of the Last Threads"],
		"regel": ["Gelege: Sie legt Kokons, aus denen nach zwei Runden Begleiter schlüpfen. Kokons lassen sich zerstören und zerfallen, sobald sie gebrochen ist.",
			"Brood: she lays cocoons that hatch into companions after two rounds. Cocoons can be destroyed and crumble as soon as she is broken."]},
	&"torwaechter": {"ebene": 149, "basis": &"todesmeister", "farbe": "treppe_licht",
		"hp": 3.25, "schaden": 2.52, "rune": &"rune_regel",
		"name": ["Der Letzte Torwächter", "The Last Gatekeeper"],
		"titel": ["Was hinter ihm liegt, hat keinen Namen", "What Lies Behind Him Has No Name"],
		"regel": ["Zwei Arme: Mit Schildarm erleidet der Körper halben direkten Schaden und verliert keine Standfestigkeit, ohne ihn die doppelte. Der Schlagarm greift an und lädt auf. Fällt ein Arm, wächst der andere nach.",
			"Two arms: with the shield arm, the body takes half direct damage and loses no poise, without it double poise. The striking arm attacks and charges up. If one arm falls, the other grows back."]},
}

## Zustand einer Boss-Regel für die Anzeige: [Deutsch, Englisch] mit {wert},
## {max} und {runden}. Übers Netz gehen nur Art und Zahlen.
const ANZEIGEN := {
	&"ebbe": ["Ebbe, noch {runden} R.", "Ebb, {runden} rd. left"],
	&"flut": ["Flut, noch {runden} R.", "Flood, {runden} rd. left"],
	&"hofstaat": ["Diener {wert}/{max}", "Servants {wert}/{max}"],
	&"hitze": ["Hitze {wert}/{max}", "Heat {wert}/{max}"],
	&"rachen_boss": ["Verschluckt: {runden} R.", "Swallowed: {runden} rd."],
	&"rachen_held": ["Im Rachen: −{wert} % HP, {runden} R.", "In the maw: −{wert}% HP, {runden} rd."],
	&"rachen_bruch": ["Von innen gebrochen: ×{wert}", "Broken from within: ×{wert}"],
	&"schlag": ["Schläge {wert}/{max}", "Tolls {wert}/{max}"],
	&"dornen": ["Dornen über {max} Schaden", "Thorns above {max} damage"],
	&"zwilling": ["Steht auf in {runden} R.", "Rises in {runden} rd."],
	&"irrlicht": ["Irrlicht Stufe {wert}", "Wisp stage {wert}"],
	&"kokon": ["Schlüpft in {runden} R.", "Hatches in {runden} rd."],
	&"schildarm": ["Schildarm: −{wert} % Schaden", "Shield arm: −{wert}% damage"],
	&"offen": ["Offen: Standfestigkeit ×{wert}", "Open: poise loss ×{wert}"],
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
