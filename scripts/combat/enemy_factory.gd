class_name EnemyFactory
extends RefCounted
## Baut aus Archetyp + Kartenstufe + Elite-Modifikatoren konkrete Gegner —
## das gleiche Baukasten-Prinzip wie bei Items (Basis + Affixe) und
## Skills (Bausteine). Alles deterministisch aus dem übergebenen RNG.

const ELITE_CHANCE := 0.25
## Erste Stufen ohne Eliten (Lutz 2026-10-24: der Startheld starb sonst
## schon im ersten Kampf an einem gepanzerten Wolf).
const ELITE_AB_STUFE := 3
## Boss-HP (Lutz: Bosskämpfe sollen ~10 Runden dauern, damit Buffs, Debuffs
## und Taktik zählen — nicht in 5 Runden umfallen; schwerer = gerne länger).
const BOSS_HP_MULT := 6.0
## Ab Stufe 10 bis 60 wächst die Boss-HP zusätzlich (bis ×1,6): dort kommen
## Baum-Boni, Sockel und Meisterschaften rein — ohne Rampe fielen Bosse auf
## Stufe 30-50 nach 5-7 Runden (Balance-Sim mit Spieler-Builds).
const BOSS_HP_RAMPE := 0.012
const BOSS_HP_RAMPE_START := 10
const BOSS_HP_RAMPE_ENDE := 60
## Boss-Schaden (Lutz 2026-10-16): in Bosskämpfen sollen ALLE in Gefahr
## geraten können — Magier und Heiler auch auf gleichem Level mal mit einem
## Schlag (vernichtende Treffer, Battle.BOSS_KRIT_*), der Tank schützt per
## Schutzwall (mit Abklingzeit). Wächst mit der Stufe: sanfter Einstieg (der
## Heiler kann erst ab ~Level 26 wiederbeleben), ab Stufe 60 voll (×2,5).
const BOSS_DMG_MULT := 1.9
const BOSS_DMG_RAMPE := 0.012
const BOSS_DMG_RAMPE_START := 10
const BOSS_DMG_RAMPE_ENDE := 60


## Harte Bosse (Lutz 2026-12-19, „sehr hart“): ab Stufe 30 sollen klug
## spielende Parties nach einem Abschnitt nur 40 bis 50 % der Bosskämpfe
## gewinnen. [Stufe, HP-Faktor, Schadens-Faktor], dazwischen linear, darüber
## gleich. Gemessen mit balance_sim (Verschleiß); der Schaden entscheidet die
## Siegquote. Gegen Spammen wirkt dagegen die Länge: Auf Stufe 30 bis 40
## haben Bosse deshalb viel HP und weniger Schaden (Lutz 2026-12-20). Die Werte wirken ungleichmäßig, weil sie auf
## BOSS_FRUEH aufsetzen (dort fällt der Faktor zwischen 30 und 40 von 2,5 auf 1).
static var BOSS_HAERTE := [[20, 1.0, 1.0], [25, 1.02, 1.0], [30, 1.5, 1.34], [35, 1.26, 1.6], [40, 1.05, 2.75],
		[50, 0.8, 1.83], [75, 0.92, 1.63], [100, 0.99, 1.55], [150, 1.06, 0.98]]


static func boss_haerte_hp(tier: int) -> float:
	return _stuetzen(BOSS_HAERTE, tier, 1)


static func boss_haerte_schaden(tier: int) -> float:
	return _stuetzen(BOSS_HAERTE, tier, 2)


## Ausgleich je Boss-Typ (Lutz 2026-12-19): die Härte oben traf die Typen sehr
## ungleich (Troll 1 %, Schleimgott 68 % Sieg im Einzelkampf auf Stufe 60).
## Schadens-Faktor, ab Stufe 30 voll, bis Stufe 20 ohne Wirkung. Schlüssel sind
## Strings (StringNames verschieben die Sortierung der Sim).
static var BOSS_TYP_SCHADEN := {
	"schattenbestie": 0.47, "troll": 0.62, "demonenkonig": 0.47, "hexenmeisterin": 0.44,
	"verfluchtbock": 0.71, "todesmeister": 0.69, "kristallkoenigin": 0.93, "baer": 1.15,
	"nekromant": 1.26, "golem": 0.98, "kultist": 1.62, "schleimgott": 1.95,
	"aschekoloss": 1.6,
}


## HP-Ausgleich je Boss-Typ, wie oben ab Stufe 30 voll. Der Haltungswechsel der
## Schattenbestie zog ihre Kämpfe auf 16 bis 20 Runden.
static var BOSS_TYP_LEBEN := {"schattenbestie": 0.82}


static func boss_typ_leben(id: StringName, tier: int) -> float:
	return lerpf(1.0, float(BOSS_TYP_LEBEN.get(String(id), 1.0)), clampf((tier - 20) / 10.0, 0.0, 1.0))


static func boss_typ_schaden(id: StringName, tier: int) -> float:
	return lerpf(1.0, float(BOSS_TYP_SCHADEN.get(String(id), 1.0)), clampf((tier - 20) / 10.0, 0.0, 1.0))


static func boss_schaden_faktor(tier: int) -> float:
	var stufen := clampi(tier - BOSS_DMG_RAMPE_START, 0, BOSS_DMG_RAMPE_ENDE - BOSS_DMG_RAMPE_START)
	return (BOSS_DMG_MULT + BOSS_DMG_RAMPE * stufen) * boss_frueh_schaden(tier) \
		* boss_haerte_schaden(tier)


## Frühe Bosse als Hürde (Lutz 2026-12-09), seit 2026-12-11 kürzer statt zäher:
## weniger Boss-HP, mehr Boss-Schaden, damit ein früher Bosskampf rund 10 statt
## 14 bis 19 Runden dauert. Gemessen: Abschnitts-Simulation (40 Läufe je Stufe)
## rund 90 bis 97 % Boss-Sieg mit Tränken; Sofort-Tode von Nicht-Tanks aus voller
## HP 1 bis 9 % der Treffer. Stufe 1 und 2 bleiben unverändert leicht, ab Stufe 40
## gilt wieder 1,0. [Kartenstufe, HP-Faktor, Schadens-Faktor], dazwischen linear.
const BOSS_FRUEH := [[2, 1.0, 1.0], [3, 0.95, 2.45], [5, 0.55, 2.0], [8, 0.74, 2.76],
	[10, 0.75, 2.6], [12, 0.9, 2.4], [15, 1.0, 2.2], [20, 1.0, 1.7],
	[25, 1.15, 2.4], [30, 1.02, 2.47], [40, 1.0, 1.0]]


static func boss_frueh_hp(tier: int) -> float:
	return _boss_frueh(tier, 1)


static func boss_frueh_schaden(tier: int) -> float:
	return _boss_frueh(tier, 2)


static func _boss_frueh(tier: int, spalte: int) -> float:
	return _stuetzen(BOSS_FRUEH, tier, spalte)


## Lineare Stützstellen-Tabelle [[Stufe, Wert, ...]]; außerhalb gilt der Rand.
static func _stuetzen(tabelle: Array, tier: int, spalte: int) -> float:
	if tier <= int(tabelle[0][0]):
		return float(tabelle[0][spalte])
	for i in range(1, tabelle.size()):
		var a: Array = tabelle[i - 1]
		var b: Array = tabelle[i]
		if tier <= int(b[0]):
			return lerpf(float(a[spalte]), float(b[spalte]), float(tier - int(a[0])) / (int(b[0]) - int(a[0])))
	return float(tabelle[-1][spalte])


## Signature-Mechanik pro Boss-Archetyp (ausgewertet in Battle):
## Wut (Bär), Steinpanzer (Golem), Regeneration (Troll), Adds (Kultist/
## Nekromant), Haltungswechsel (Schattenbestie). Seit 2026-11-02 haben
## Hexenmeisterin, Verfluchter Bock und Kristallkönigin ein Gefolge (Phase 2
## ruft einen, ab Phase 3 zwei Begleiter; vorher ohne Signatur — doppelte
## Rufe drückten die Hexenmeisterin auf Stufe 10 von 78 auf 59 % Sieg).
## Todesmeister und Dämonen-König bleiben ohne:
## sie sind laut Balance-Sim schon die härtesten Bosse (Stufe 10: 25-46 %
## Sieg) und rufen nur passender (BOSS_RUF).
const BOSS_SIGNATURES := {
	&"baer": &"wut",
	&"golem": &"steinpanzer",
	&"troll": &"regeneration",
	&"kultist": &"adds",
	&"nekromant": &"adds",
	&"schattenbestie": &"haltung",
	&"schleimgott": &"verschlingen",  # ruft Schleime und frisst sie
	&"hexenmeisterin": &"gefolge",
	&"verfluchtbock": &"gefolge",
	&"kristallkoenigin": &"gefolge",
	&"aschekoloss": &"gefolge",
}

## Boss-Ruf (Lutz 2026-11-02): wen ein Boss in seinen Phasen ruft — passend
## zu ihm, aus dem Biom der Karte. Nur Grundtypen, die auf dieser Karte
## schon auftreten (Biom + Freischaltstufe), sonst ein zufälliger Gegner
## des Bioms wie bisher. Der Schleimgott ruft immer Schleime.
const BOSS_RUF := {
	&"baer": [&"wolf", &"verfluchtkatz"],
	&"golem": [&"kristallkaefer", &"golem", &"skelett"],
	&"troll": [&"grubenratte", &"fledermaus", &"bandit"],
	&"kultist": [&"kultist", &"skelett", &"geist"],
	&"nekromant": [&"skelett", &"toddiener", &"geist"],
	&"schattenbestie": [&"geist", &"kultist", &"leichenfresser"],
	&"hexenmeisterin": [&"pilzhexe", &"pilzkrabbel"],
	&"verfluchtbock": [&"verfluchtkatz", &"verfluchtigel", &"verfluchtdachs"],
	&"todesmeister": [&"toddiener", &"leichenfresser"],
	&"demonenkonig": [&"kleindaemon", &"demonenjager", &"peiniger"],
	&"kristallkoenigin": [&"kristallkaefer"],
	&"aschekoloss": [&"kleindaemon", &"peiniger"],
}
## Höchstens so viele lebende Gegner, dann ruft der Boss niemanden mehr
## (die Kampfbühne zeigt 8 Gegner sauber).
const BOSS_RUF_MAX_GEGNER := 8

## Boss-Aufstieg (Lutz 2026-11-02, M1): ab Kartenstufe 50 bekommt jeder Boss
## je erreichter Schwelle eine zusätzliche Stärke aus dem Baukasten, statt
## nur Werte zu steigern. Welche, würfelt die Karte (Seed) — dieselbe Karte
## hat immer denselben Boss. Unter Stufe 50 bleibt alles wie bisher (früh
## überlevelt sein ist gewollt).
##   phase      — eine vierte Phase bei 15 % HP (Stärkung + Begleiter)
##   kombo      — ein Kombo-Skill eines Grundtyps aus seinem Biom
##   signatur   — zweite Signatur-Stufe (stärkere Wut, Steinpanzer wächst
##                nach, mehr Regeneration, drei Begleiter je Phase …);
##                Bosse ohne Signatur bekommen stattdessen einen Kombo-Skill
##   aufladung  — lädt alle 3 statt alle 4 eigenen Züge auf
## Ab Stufe 250 kommt alle 50 Stufen ein weiterer Kombo-Skill dazu.
const AUFSTIEG_STUFEN := [50, 100, 150, 200]
const AUFSTIEGE: Array[StringName] = [&"phase", &"kombo", &"signatur", &"aufladung"]
const AUFSTIEG_WEITERE_ALLE := 50
const AUFSTIEG_MAX := 8
## Die erste Stärke (Stufe 50) ist nie die Aufladung: die zieht am meisten an.
const AUFSTIEG_ERSTE_NICHT: StringName = &"aufladung"


## Wie viele Aufstiege ein Boss auf dieser Kartenstufe hat (0 unter 50).
static func aufstieg_anzahl(tier: int) -> int:
	var n := 0
	for schwelle in AUFSTIEG_STUFEN:
		if tier >= int(schwelle):
			n += 1
	var letzte := int(AUFSTIEG_STUFEN[-1])
	if tier >= letzte + AUFSTIEG_WEITERE_ALLE:
		n += (tier - letzte) / AUFSTIEG_WEITERE_ALLE
	return mini(n, AUFSTIEG_MAX)


## Die Aufstiege eines Bosses: deterministisch aus Karten-Seed und Grundtyp,
## eigener Würfel (der Haupt-Würfel der Begegnung bleibt unberührt). Die
## vier Grund-Stärken kommen je einmal in Kartenreihenfolge, danach Kombos.
static func boss_aufstiege(card_seed: int, archetype_id: StringName, tier: int) -> Array[StringName]:
	var anzahl := aufstieg_anzahl(tier)
	var result: Array[StringName] = []
	if anzahl <= 0:
		return result
	var w := RandomNumberGenerator.new()
	w.seed = WeltHash.mische([card_seed, archetype_id, &"aufstieg"])
	var reihe: Array[StringName] = AUFSTIEGE.duplicate()
	for i in range(reihe.size() - 1, 0, -1):  # Fisher-Yates
		var j := w.randi_range(0, i)
		var tausch := reihe[i]
		reihe[i] = reihe[j]
		reihe[j] = tausch
	if reihe[0] == AUFSTIEG_ERSTE_NICHT:
		reihe.remove_at(0)
		reihe.append(AUFSTIEG_ERSTE_NICHT)
	var ohne_signatur: bool = BOSS_SIGNATURES.get(archetype_id, &"") == &""
	for i in anzahl:
		var staerke: StringName = reihe[i] if i < reihe.size() else &"kombo"
		if staerke == &"signatur" and ohne_signatur:
			staerke = &"kombo"
		result.append(staerke)
	return result


## Kennungen aufsteigend nach ihrem TEXT sortieren. Array.sort() ordnet
## StringNames nicht alphabetisch, sondern danach, wann sie im laufenden
## Programm entstanden sind: Derselbe Boss bekam so je nach Programmstand
## andere Kombo-Skills.
static func nach_text_sortieren(kennungen: Array) -> void:
	kennungen.sort_custom(func(a: Variant, b: Variant) -> bool: return String(a) < String(b))


## Zusätzliche Kombo-Skills (Aufstieg „kombo“): aus den Kombos der Grundtypen
## im Biom der Karte, die der Boss noch nicht kann. Eigener Würfel.
static func aufstieg_kombos(card_seed: int, boss: Combatant, biome: int, tier: int, anzahl: int) -> Array[Skill]:
	var kandidaten: Array[Skill] = []
	var namen := {}
	for skill in boss.skills:
		namen[skill.display_name] = true
	var arten: Array = []
	if biome >= 0:
		for archetype in EnemyLibrary.archetypes_for_biome(biome as Enums.Biome, false, tier):
			arten.append(archetype.id)
	# Stabile Reihenfolge, unabhängig vom Katalog: der Würfel unten greift per
	# Index in die Kandidaten.
	nach_text_sortieren(arten)
	for id in arten:
		if id == boss.archetype_id:
			continue
		for kombo in EnemyLibrary.kombos_fuer(id, tier):
			if namen.has(kombo.display_name) or kombo.get_form() == Enums.SkillForm.SUMMON:
				continue
			namen[kombo.display_name] = true
			kandidaten.append(kombo)
	var result: Array[Skill] = []
	var w := RandomNumberGenerator.new()
	w.seed = WeltHash.mische([card_seed, boss.archetype_id, &"aufstieg_kombo"])
	for i in anzahl:
		if kandidaten.is_empty():
			break
		result.append(kandidaten.pop_at(w.randi_range(0, kandidaten.size() - 1)))
	return result


## Begleiter-Grundtyp eines Bosses (BOSS_RUF), nur aus dem Pool der Karte.
static func boss_ruf_id(archetype_id: StringName, escort_pool: Array[EnemyArchetype],
		card_seed: int) -> StringName:
	var passend: Array[StringName] = []
	for id in BOSS_RUF.get(archetype_id, []):
		for archetype in escort_pool:
			if archetype.id == id:
				passend.append(id)
	if passend.is_empty():
		return &""
	var w := RandomNumberGenerator.new()
	w.seed = WeltHash.mische([card_seed, archetype_id, &"ruf"])
	return passend[w.randi_range(0, passend.size() - 1)]
const STONE_ARMOR_BONUS := 8  ## Golem-Steinpanzer, bis Stumpf ihn bricht
## Lern-Treppe der Bosse: Standfestigkeit ab Stufe 1, dazu die Aufladung ab
## BOSS_AUFLADUNG_AB, alles Übrige (Phasen, Ruf, Signatur, Besonderheit, vernichtende
## Treffer) ab BOSS_MECHANICS_MIN_TIER. Die Stufe zählt samt Echo.
const BOSS_AUFLADUNG_AB := 2
const BOSS_MECHANICS_MIN_TIER := 3
const BOSS_ERSTE_AUFLADUNG := 4        ## in diesem eigenen Zug holt ein Boss zum ersten Mal aus
const BOSS_ERSTE_AUFLADUNG_FRUEH := 2  ## unter BOSS_MECHANICS_MIN_TIER: die Kämpfe sind kürzer

## Champion-Rarität: seltene, deutlich stärkere Einzelgegner mit
## zwei Modifikatoren und fetter Beute (ab Stufe 5).
const CHAMPION_CHANCE := 0.08
const CHAMPION_MIN_TIER := 5
const CHAMPION_HP_MULT := 1.5
const CHAMPION_LOOT_MULT := 2.0

## Region-Variante: das Biom der Karte prägt jeden Gegner (Namens-Präfix +
## Stat-Akzent) — ein Wald-Wolf spielt sich anders als ein Krypta-Wolf.
const BIOME_VARIANTS := {
	Enums.Biome.FOREST: {"prefix": "Wald-", "prefix_en": "Forest ", "agi": 1.1, "hp": 1.0, "int": 1.0, "armor": 0},
	Enums.Biome.CAVE: {"prefix": "Höhlen-", "prefix_en": "Cave ", "agi": 1.0, "hp": 1.12, "int": 1.0, "armor": 0},
	Enums.Biome.RUINS: {"prefix": "Ruinen-", "prefix_en": "Ruin ", "agi": 1.0, "hp": 1.0, "int": 1.0, "armor": 2},
	Enums.Biome.CRYPT: {"prefix": "Krypta-", "prefix_en": "Crypt ", "agi": 1.0, "hp": 1.0, "int": 1.15, "armor": 0},
	Enums.Biome.INFERNAL: {"prefix": "Höllen-", "prefix_en": "Infernal ", "agi": 1.0, "hp": 1.08, "int": 1.08, "armor": 0},
}

## Element-Schicht: Gegner können einen Element-Typ tragen (Elementangriff +
## Resistenz + Namenszusatz). Höhere Stufen schalten mehr Elemente frei.
const ELEMENT_LAYER_UNLOCK := {
	Enums.Element.FIRE: 2,
	Enums.Element.POISON: 3,
	Enums.Element.ICE: 5,
	Enums.Element.LIGHTNING: 7,
	Enums.Element.DARK: 9,
}
const ELEMENT_LAYER_BASE_CHANCE := 0.15  ## + 2% pro Stufe, max 50%

## Klassen-Schicht: Humanoide nutzen die Waffenarten des Spiels (Krieger/
## Bogenschütze/Magier/Beschwörer), Schleime kommen als Metall-/Gift-/
## Heilschleim daher. "sep" steuert den Namen: "-" » "Skelett-Krieger",
## "" » "Metallschleim" (Variante + kleingeschriebener Grundname).
const VARIANT_CHANCE := 0.75
## So oft bekommt ein normaler Gegner einen Kombo-Skill (EnemyLibrary.KOMBOS).
const KOMBO_CHANCE := 0.7
const VARIANT_GROUPS := {
	&"humanoid": [
		{"name": "Krieger", "name_en": "Warrior", "sep": "-", "str": 1.2, "vit": 1.1, "armor": 2,
			"klasse": Enums.ArmorClass.CHAIN,
			"skill_name": "Wuchthieb", "skill_name_en": "Heavy Slash", "blocks": [&"src_weapon", &"mod_wucht"]},
		{"name": "Bogenschütze", "name_en": "Archer", "sep": "-", "agi": 1.25, "dmg": 0.75, "hits": 2,
			"skill_name": "Pfeilhagel", "skill_name_en": "Arrow Hail", "blocks": [&"src_weapon", &"mod_treffer", &"mod_ziel_zufall"]},
		{"name": "Magier", "name_en": "Mage", "sep": "-", "int": 1.35, "spi": 1.15, "armor": -1,
			"skill_name": "Arkanblitz", "skill_name_en": "Arcane Bolt", "blocks": [&"src_spell"]},
		{"name": "Beschwörer", "name_en": "Summoner", "sep": "-", "int": 1.2, "spi": 1.25,
			"skill_name": "Totenruf", "skill_name_en": "Call of the Dead", "blocks": [&"src_spell", &"elem_dark", &"form_summon"]},
	],
	&"bestie": [  # Wolf, Bär, Fledermaus, Riesenspinne
		{"name": "Alpha", "sep": "-", "str": 1.25, "vit": 1.2, "min_tier": 3},
		{"name": "Gift", "name_en": "Venom", "sep": "-", "min_tier": 2,
			"skill_name": "Giftbiss", "skill_name_en": "Venom Bite", "blocks": [&"src_spell", &"elem_poison"]},
		{"name": "Blut", "name_en": "Blood", "sep": "-", "str": 1.15,
			"skill_name": "Aderlass", "skill_name_en": "Bloodletting", "blocks": [&"src_weapon", &"eff_lifesteal"]},
		{"name": "Ur", "name_en": "Primal", "sep": "-", "vit": 1.4, "armor": 2, "min_tier": 6},
	],
	&"geist": [  # Ruhelose Seele
		{"name": "Zorn", "name_en": "Wrath", "sep": "-", "int": 1.3,
			"skill_name": "Seelenriss", "skill_name_en": "Soul Rend", "blocks": [&"src_spell", &"elem_dark"]},
		{"name": "Frost", "sep": "-", "min_tier": 3,
			"skill_name": "Frosthauch", "skill_name_en": "Frost Breath", "blocks": [&"src_spell", &"elem_ice"]},
		{"name": "Polter", "sep": "-", "agi": 1.3, "str": 1.2,
			"skill_name": "Wurfgeschoss", "skill_name_en": "Projectile", "blocks": [&"src_weapon"]},
	],
	&"konstrukt": [  # Golem
		{"name": "Rost", "name_en": "Rust", "sep": "-", "armor": -2, "str": 1.25},
		{"name": "Kristall", "name_en": "Crystal", "sep": "-", "int": 1.35, "min_tier": 4,
			"skill_name": "Splitterstrahl", "skill_name_en": "Shard Beam", "blocks": [&"src_spell", &"elem_lightning"]},
		{"name": "Obsidian", "sep": "-", "armor": 4, "vit": 1.2, "min_tier": 6},
	],
	&"schleim": [
		# Metallschleim (DQ-Jackpot): fast unverwundbar, flüchtet gern —
		# aber wer ihn erwischt, kassiert das 8-fache an Erfahrung.
		# Erst ab Stufe 4 (auf Stufe 1 wäre er nur eine unkaputtbare Bremse).
		{"name": "Metall", "name_en": "Metal", "sep": "", "agi": 1.5, "armor": 120,
			"klasse": Enums.ArmorClass.PLATE,
			"xp": 8.0, "flee": 0.5, "hp_set": 8, "min_tier": 4},
		{"name": "Gift", "name_en": "Venom", "sep": "",
			"skill_name": "Giftspritzer", "skill_name_en": "Poison Splash", "blocks": [&"src_spell", &"elem_poison"]},
		{"name": "Heil", "name_en": "Healing", "sep": "", "spi": 1.3, "min_tier": 3,
			"skill_name": "Heilende Aura", "skill_name_en": "Healing Aura", "blocks": [&"src_spell", &"form_aura", &"eff_regen"]},
	],
}

## Gegen-Elemente für Element-Schichten: ein Feuer-Gegner ist eisschwach usw.
const GEGEN_ELEMENT := {
	Enums.Element.FIRE: Enums.Element.ICE, Enums.Element.ICE: Enums.Element.FIRE,
	Enums.Element.LIGHTNING: Enums.Element.POISON, Enums.Element.POISON: Enums.Element.LIGHTNING,
	Enums.Element.HOLY: Enums.Element.DARK, Enums.Element.DARK: Enums.Element.HOLY,
}

## Globale Tier-Skalierung zusätzlich zum Archetyp-Wachstum: hält Gegner
## gegenüber Party-Statuspunkten + Gear auf allen Stufen gefährlich
## (Balancing-Sim 2026-07-02: ohne das gewinnt die Party alles zu 100%).
## Seit der geschichteten Generierung tragen Region/Element/Rarität selbst
## zur Schwierigkeit bei — die globale Skalierung ist entsprechend flacher.
## Seit der zentralen Exponential-Kurve (Scaling) auf 0: Die Kurve übernimmt
## genau diesen Job. Obendrauf gestapelt drifteten Gegner quadratisch davon —
## Balance-Sim: T200-Treffer fraß 48% der Held-HP statt konstant ~20%.
const TIER_HP_SCALE := 0.0
const TIER_DMG_SCALE := 0.0

## Endgame-Schere (DQ-Grotten-Gefühl, User-Design): Gegner legen ZUSÄTZLICH
## zum Welt-Wachstum linear zu — Stufe 50 ≈ ×1,9, Stufe 100 ≈ ×2,3,
## Stufe 150 ≈ ×2,9, Stufe 200 ≈ ×3,6. Die Lücke schließt nur, wer ALLES
## auskitzelt: Punkte-Kurve ab Level 100, Waffen-Training, Affix-Gear,
## Wiedergeburten und Taktik.
## Die erste Rampe (Stufe 25-50) spiegelt die Baum-Boni der Helden, die
## genau dort reinkommen (+50 % Waffenschaden, +20 % Krit bis Level ~50) —
## vorher startete die Schere erst auf 50 und Stufe 40-65 war ein
## Boss-Spaziergang (Balance-Sim: 85-98 % Sieg gegenüber 70 % auf Stufe 30).
## Steil (3,5 %/Stufe), seit die Sim-Party wie ein Spieler baut und spielt.
## [ab Stufe, +x je Stufe] — die Abschnitte addieren sich.
const BRUTAL_RAMPEN := [[25, 0.035], [50, 0.008], [100, 0.005]]
## Anteil der Schere, der auf den SCHADEN wirkt (HP: voll).
const BRUTAL_SCHADEN_ANTEIL := 0.5
## Die erste Rampe endet auf 50 (die Baum-Boni sind dann voll).
const BRUTAL_RAMPE1_ENDE := 50


## HP-Faktor eines Bosses auf einer Kartenstufe.
static func boss_hp_faktor(tier: int) -> float:
	var rampe := clampi(tier - BOSS_HP_RAMPE_START, 0, BOSS_HP_RAMPE_ENDE - BOSS_HP_RAMPE_START)
	return BOSS_HP_MULT * (1.0 + BOSS_HP_RAMPE * rampe) * boss_frueh_hp(tier) \
		* boss_haerte_hp(tier)


## Endgame-Schere als Faktor für eine Kartenstufe (1.0 bis Stufe 25).
static func brutal_faktor(tier: int) -> float:
	var faktor := 1.0
	for i in BRUTAL_RAMPEN.size():
		var ab: int = BRUTAL_RAMPEN[i][0]
		var stufen := maxi(0, tier - ab)
		if i == 0:
			stufen = mini(stufen, BRUTAL_RAMPE1_ENDE - ab)
		faktor += float(BRUTAL_RAMPEN[i][1]) * stufen
	return faktor


## Erzeugt einen einzelnen Gegner aus dem geschichteten Baukasten:
## Grundtyp + Region-Variante (Biom) + Element-Typ + Elite-Modifikatoren.
static func build(archetype: EnemyArchetype, tier: int, rng: RandomNumberGenerator,
		modifiers: Array[EnemyModifier] = [], biome := -1,
		element := Enums.Element.NONE, with_variant := true) -> Combatant:
	var stats := archetype.base_stats.duplicated()
	stats.add_scaled(archetype.stats_per_tier, maxi(0, tier - 1))

	# Lineare Feinabstimmung × zentrale Exponential-Kurve (Scaling) — Items
	# wachsen mit demselben Faktor, die Balance Held↔Welt bleibt pro Stufe.
	# Obendrauf die Endgame-Schere: hohe Karten verlangen volle Vorbereitung.
	var world_growth := Scaling.factor(tier)
	var brutal := brutal_faktor(tier)
	# Die Schere wirkt voll auf die HP, nur zur Hälfte auf den Schaden: der
	# weiche Deckel soll über Ausdauer kommen, nicht über One-Shots (Balance-
	# Check 2026-10-16: Magier fielen auf Stufe 50-150 mit voller HP auf einen Schlag).
	var brutal_schaden := 1.0 + (brutal - 1.0) * BRUTAL_SCHADEN_ANTEIL
	var hp_mult := (1.0 + TIER_HP_SCALE * (tier - 1)) * world_growth * brutal
	var dmg_mult := (1.0 + TIER_DMG_SCALE * (tier - 1)) * world_growth * brutal_schaden
	var speed_mult := 1.0
	var armor_bonus := 0
	for modifier in modifiers:
		hp_mult *= modifier.hp_multiplier
		dmg_mult *= modifier.damage_multiplier
		speed_mult *= modifier.speed_multiplier
		armor_bonus += modifier.armor_bonus

	# Region-Variante: das Biom prägt den Gegner.
	var region: Dictionary = BIOME_VARIANTS.get(biome, {})
	if not region.is_empty():
		hp_mult *= region["hp"]
		speed_mult *= region["agi"]
		armor_bonus += region["armor"]
		stats.intelligence = roundi(stats.intelligence * region["int"])
		stats.spirit = roundi(stats.spirit * region["int"])

	# Klassen-Variante (Humanoide/Schleime): Rolle + Stat-Akzent + Skill.
	var variant := _roll_variant(archetype, tier, rng) if with_variant else {}
	if not variant.is_empty():
		stats.strength = roundi(stats.strength * variant.get("str", 1.0))
		stats.intelligence = roundi(stats.intelligence * variant.get("int", 1.0))
		stats.spirit = roundi(stats.spirit * variant.get("spi", 1.0))
		stats.vitality = roundi(stats.vitality * variant.get("vit", 1.0))
		speed_mult *= variant.get("agi", 1.0)
		armor_bonus += variant.get("armor", 0)

	# Schaden skaliert über die Angriffs-Stats, Tempo über AGI.
	stats.strength = roundi(stats.strength * dmg_mult)
	stats.intelligence = roundi(stats.intelligence * dmg_mult)
	stats.spirit = roundi(stats.spirit * dmg_mult)
	stats.agility = roundi(stats.agility * speed_mult)

	var enemy := Combatant.create(
		_compose_name(archetype, modifiers,
			region.get("prefix_en" if Loc.language == "en" else "prefix", ""),
			element, variant),
		stats, false)
	enemy.sprite = SpriteLib.enemy(archetype.id)
	enemy.sprite_scale = archetype.sprite_scale
	enemy.archetype_id = archetype.id
	enemy.eigenheit = Eigenheiten.fuer(archetype.id)
	enemy.level = tier
	enemy.max_hp = maxi(1, roundi(enemy.max_hp * hp_mult))
	enemy.hp = enemy.max_hp
	# Rüstung/Resistenz wachsen mit — sonst durchschlägt exponentielles
	# Helden-Gear die flachen Werte und Mitigation wird bedeutungslos.
	# Rüstung/Resistenz bleiben PUNKTE — sie wachsen im Kampf mit dem Level
	# (Combatant.natuerliche_einheit) und mindern prozentual.
	enemy.armor = archetype.armor + armor_bonus
	enemy.magic_resist = archetype.magic_resist
	enemy.natur_klasse = variant.get("klasse", archetype.armor_class)
	enemy.is_undead = archetype.undead
	enemy.element_faktoren = archetype.element_faktoren.duplicate()
	# Element-Schicht (Feuer-Wolf …): eigenes Element resistent, Gegenteil schwach.
	if element != Enums.Element.NONE:
		enemy.set_meta(&"element_schicht", int(element))
		enemy.element_faktoren[element] = 0.5
		var gegen: int = GEGEN_ELEMENT.get(element, -1)
		# Untote nehmen Heilig ohnehin ×1.5 — nicht doppelt schwächen.
		if gegen >= 0 and not (gegen == Enums.Element.HOLY and archetype.undead):
			enemy.element_faktoren[gegen] = 1.5
	# Gegner tragen keine Items » innewohnende Waffen-/Zauberwerte aus den Stats
	# (Phase-3-Rework: Schaden kommt aus der "Waffe", auch bei Gegnern).
	# Bewusst moderat, da der Angriffs-Stat im Kampf nochmal obendrauf kommt.
	enemy.innate_weapon_damage = 1 + roundi(stats.strength * 0.5)
	enemy.innate_spell_damage = 1 + roundi((stats.intelligence + stats.spirit) * 0.5)
	for modifier in modifiers:
		enemy.loot_mult *= modifier.loot_multiplier
		enemy.xp_mult *= modifier.xp_multiplier
		enemy.merkmale.append(modifier.id)
		if modifier.aura_status >= 0:
			var auren: Array = enemy.get_meta(&"auren", [])
			auren.append([modifier.aura_status, modifier.aura_potency, modifier.display_name])
			enemy.set_meta(&"auren", auren)

	enemy.skills = _pick_skills(archetype, rng)
	# Kombo-Skill (Skillbau 3.0): meist einer der freigeschalteten. Eigener
	# Würfel aus dem Zustand des Haupt-Würfels — zieht dort nichts ab, die
	# Gruppen bestehender Karten bleiben also dieselben.
	var kombos := EnemyLibrary.kombos_fuer(archetype.id, tier)
	if not kombos.is_empty():
		var kombo_rng := RandomNumberGenerator.new()
		kombo_rng.seed = WeltHash.mische([rng.state, archetype.id])
		if kombo_rng.randf() < KOMBO_CHANCE:
			enemy.skills.append(kombos[kombo_rng.randi_range(0, kombos.size() - 1)])
	for modifier in modifiers:
		if modifier.granted_skill != null:
			enemy.skills.append(modifier.granted_skill)

	# Klassen-Variante: Bogenschützen feuern doppelt (schwächer pro Pfeil),
	# und die Klasse bringt ihren eigenen Skill mit (Waffenart/Zauber/Beschwörung).
	if not variant.is_empty():
		# Reine Anzeige: die Figur trägt die Akzente ihrer Variante
		# (FigurenBau.fuer_kaempfer, STIL-3D.md 9) — keine Regel liest das.
		enemy.set_meta(&"variante", String(variant["name"]).to_lower())
		enemy.innate_hit_count = variant.get("hits", 1)
		enemy.innate_weapon_damage = maxi(1,
			roundi(enemy.innate_weapon_damage * variant.get("dmg", 1.0)))
		enemy.xp_mult *= variant.get("xp", 1.0)
		enemy.flee_chance = variant.get("flee", 0.0)
		if variant.has("hp_set"):  # Metallschleim: hauchdünne HP, fixe Zahl
			enemy.set_meta(&"feste_hp", true)  # der Gruppen-Deckel lässt sie stehen
			enemy.max_hp = int(variant["hp_set"])
			enemy.hp = enemy.max_hp
		if variant.has("blocks"):
			var variant_skill := Skill.new()
			variant_skill.display_name = Loc.pick(variant["skill_name"],
				variant.get("skill_name_en", variant["skill_name"]))
			variant_skill.set_meta(&"fx_id", variant["skill_name"])  # sprachfest (Sonderposen)
			for block_id in variant["blocks"]:
				var block := BlockLibrary.get_block(block_id)
				if block != null:
					variant_skill.blocks.append(block)
			enemy.skills.append(variant_skill)
	enemy.can_call_reinforcements = archetype.calls_reinforcements

	# Element-Schicht: Elementangriff + Resistenz + etwas mehr Beute.
	if element != Enums.Element.NONE:
		var element_block := _element_block_for(element)
		if element_block != null:
			var elemental_skill := Skill.new()
			elemental_skill.display_name = Loc.pick("%s-Angriff", "%s Attack") \
				% element_block.display_name
			elemental_skill.blocks.append(BlockLibrary.get_block(&"src_spell"))
			elemental_skill.blocks.append(element_block)
			enemy.skills.append(elemental_skill)
			enemy.magic_resist += 3
			enemy.loot_mult *= 1.15
	return enemy


static func _element_block_for(element: Enums.Element) -> ElementBlock:
	for block in BlockLibrary.all_blocks():
		if block is ElementBlock and block.element == element:
			return block
	return null


## Würfelt die Element-Schicht eines Gegners (oder NONE).
static func _roll_element_layer(tier: int, rng: RandomNumberGenerator) -> Enums.Element:
	var chance := minf(0.5, ELEMENT_LAYER_BASE_CHANCE + tier * 0.02)
	if rng.randf() > chance:
		return Enums.Element.NONE
	var available: Array = []
	for element in ELEMENT_LAYER_UNLOCK:
		if ELEMENT_LAYER_UNLOCK[element] <= tier:
			available.append(element)
	if available.is_empty():
		return Enums.Element.NONE
	return available[rng.randi_range(0, available.size() - 1)]


## Stufe des Bosses auf dieser Ebene: Gegnerstufe seines Abschnitts
## (DungeonGenerator.gegner_stufe) + Echo-Bonus (frühere Siege über ihn).
## Gleiche Rechnung wie make_encounter. ohne_legacy: ohne Echo-Bonus, für alles,
## was die Auswahl des Bosses betrifft.
static func boss_stufe(card: DungeonCard, ebene: int, ohne_legacy := false) -> int:
	var stufe := DungeonGenerator.gegner_stufe(card, ebene)
	return stufe if ohne_legacy else stufe + card.legacy_boss_bonus()


## Boss-Pool eines Bioms auf einer Stufe. Fallback: auf sehr niedrigen
## Stufen den am FRÜHESTEN freigeschalteten Boss — niemals den Schleimgott
## auf Stufe 1.
static func boss_pool(biome: Enums.Biome, tier: int) -> Array[EnemyArchetype]:
	var pool := EnemyLibrary.archetypes_for_biome(biome, true, tier)
	if pool.is_empty():
		var all_bosses := EnemyLibrary.archetypes_for_biome(biome, true)
		var min_unlock := 9999
		for archetype in all_bosses:
			min_unlock = mini(min_unlock, archetype.unlock_tier)
		for archetype in all_bosses:
			if archetype.unlock_tier == min_unlock:
				pool.append(archetype)
	return pool


## Welcher Boss-Grundtyp auf dieser Ebene wartet. Gemeinsam für den Kampf
## (make_encounter) und die Figur auf der Boss-Ebene, damit beide gleich
## sind. Pool nach der Stufe ohne Echo: Der Boss einer Ebene bleibt derselbe,
## egal wie oft er schon besiegt wurde. Nutzt genau einen rng-Griff; null,
## wenn das Biom keinen Boss hat.
static func boss_archetyp(card: DungeonCard, ebene: int,
		rng: RandomNumberGenerator) -> EnemyArchetype:
	var pool := boss_pool(card.biome, boss_stufe(card, ebene, true))
	if pool.is_empty():
		return null
	var gewuerfelt := pool[rng.randi_range(0, pool.size() - 1)]
	# Große Bosse mit Namen stehen fest; der Griff davor bleibt derselbe.
	var gross := GrosseBosse.auf_karte(card, ebene)
	if gross != &"":
		return EnemyLibrary.get_archetype(GrosseBosse.BOSSE[gross]["basis"])
	# Ebenso der von Hand gesetzte Boss einer Ebene des Haupt-Dungeons (nie in Portalen).
	var vorgabe := HauptDungeon.vorgabe_boss(ebene) if card.haupt_ebene >= 0 else &""
	if vorgabe != &"":
		return EnemyLibrary.get_archetype(vorgabe)
	return gewuerfelt


## Großer Boss (jeder fünfte): zwei zusätzliche Merkmale und doppelte Beute.
const GROSSER_BOSS_MERKMALE := 2
const GROSSER_BOSS_BEUTE := 2.0


## Die zusätzlichen Merkmale eines großen Bosses — fest aus Karten-Seed und
## Ebene (eigener Würfel), ohne Anführer-Auren (siehe Boss-Merkmale unten)
## und ohne Merkmale, die er schon trägt.
static func grosser_boss_merkmale(card: DungeonCard, ebene: int, tier: int,
		vorhanden: Array[EnemyModifier]) -> Array[EnemyModifier]:
	var pool: Array[EnemyModifier] = []
	for modifier in EnemyLibrary.all_modifiers():
		if modifier.aura_status < 0 and not modifier.kampfregel \
				and modifier.min_tier <= tier and modifier not in vorhanden:
			pool.append(modifier)
	var rng := RandomNumberGenerator.new()
	rng.seed = WeltHash.mische([card.seed, ebene, "grosser_boss"])
	var result: Array[EnemyModifier] = []
	for i in GROSSER_BOSS_MERKMALE:
		if pool.is_empty():
			break
		result.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return result


## Gegnergruppe eines großen Bosses mit Namen: der Boss samt Mitkämpfern seiner
## Regel. Nichts daran ist gewürfelt: keine Variante, kein Element, keine
## Merkmale, keine Besonderheit, kein Aufstieg.
static func _grosser_boss_bauen(card: DungeonCard, id: StringName, archetype: EnemyArchetype,
		tier: int, grundstufe: int, rng: RandomNumberGenerator) -> Array[Combatant]:
	var regel := GrosseBosse.regel_fuer(id)
	var boss := grosser_boss_koerper(id, archetype, tier, card.biome, rng)
	boss.loot_mult *= 1.5 * GROSSER_BOSS_BEUTE
	boss.beute_grund = boss.loot_mult
	if card.legendary:
		boss.loot_mult *= card.legacy_beute_faktor()
		boss.xp_mult *= card.legacy_xp_faktor()
	var escort_pool := EnemyLibrary.archetypes_for_biome(card.biome, false, grundstufe)
	var ruf := boss_ruf_id(archetype.id, escort_pool, card.seed)
	boss.boss_add_id = ruf if ruf != &"" else escort_pool[rng.randi_range(0, escort_pool.size() - 1)].id
	var gruppe: Array[Combatant] = [boss]
	gruppe.append_array(regel.mitkaempfer(boss, tier, rng))
	_apply_dangerous_affix(gruppe, card)
	_apply_card_rarity(gruppe, card)
	return gruppe


## Ein Körper eines großen Bosses mit den Werten seiner Stufe (bei den Zwillingen
## zweimal gebraucht). Beute und Begleiter setzt _grosser_boss_bauen.
static func grosser_boss_koerper(id: StringName, archetype: EnemyArchetype, tier: int, biome: int,
		rng: RandomNumberGenerator) -> Combatant:
	var boss := build(archetype, tier, rng, [], biome, Enums.Element.NONE, false)
	boss.display_name = GrosseBosse.anzeige_name(id)
	boss.grosser_boss = id
	boss.boss_figur = id
	boss.ist_bossgegner = true
	boss.is_boss = true
	boss.eigenheit = &""
	boss.charge_cooldown = 4
	boss.max_hp = roundi(boss.max_hp * boss_hp_faktor(tier) * boss_typ_leben(archetype.id, tier)
		* GrosseBosse.faktor(id, "hp"))
	boss.hp = boss.max_hp
	var schlag := boss_schaden_faktor(tier) * boss_typ_schaden(archetype.id, tier)
	boss.stats.strength = roundi(boss.stats.strength * schlag)
	boss.stats.intelligence = roundi(boss.stats.intelligence * schlag)
	# Der eigene Faktor wirkt auch auf die Waffen- und Zauberwerte. Sonst machte
	# er auf niedriger Stufe kaum etwas aus.
	daempfe_schaden(boss, GrosseBosse.faktor(id, "schaden"))
	var eigene := GrosseBosse.regel_fuer(id).skills(tier)
	if not eigene.is_empty():
		boss.skills = eigene
		return boss
	for kombo in EnemyLibrary.kombos_fuer(archetype.id, tier):
		var schon := false
		for skill in boss.skills:
			schon = schon or skill.display_name == kombo.display_name
		if not schon:
			boss.skills.append(kombo)
	return boss


## Seed eines Encounters: Karten-Seed + Ebene + Gegner-ID (Boss: -1).
## Dieselbe Karte liefert beim Farmen immer dieselben Gruppen.
static func encounter_seed(card: DungeonCard, ebene: int, enemy_id: int) -> int:
	return card.seed + ebene * 31337 + (enemy_id + 2) * 7919


## Grundtyp der Boss-Figur auf der Boss-Ebene — exakt der Boss, den
## make_encounter für diese Ebene würfelt.
static func boss_figur_id(card: DungeonCard, ebene: int) -> StringName:
	var rng := RandomNumberGenerator.new()
	rng.seed = encounter_seed(card, ebene, -1)
	var archetype := boss_archetyp(card, ebene, rng)
	return archetype.id if archetype != null else &""


## Erzeugt eine komplette Gegnergruppe für einen Dungeon-Encounter.
## Elite-Gegner (25% Chance) tragen einen der fix auf der Karte
## festgelegten Modifikatoren; der Boss trägt alle.
## ebene: Ebenen-Index — tiefere Ebenen sind stärker
## (DungeonGenerator.gegner_stufe); auf Ebene 15, 30 … großer Boss.
static func make_encounter(card: DungeonCard, rng: RandomNumberGenerator,
		is_boss := false, ebene := 0) -> Array[Combatant]:
	var card_modifiers := _resolve_modifiers(card.modifier_ids)
	# Erste Stufen ohne Eliten — auch der Boss trägt dort keine Merkmale
	# (Spieltest 2026-10-24: „Wald-Bär [Brennend]“ auf Stufe 1).
	if card.tier < ELITE_AB_STUFE:
		card_modifiers = []
	# Stufe der Ebene, für ALLE Gegner. Der Boss hat die Stufe seines Abschnitts.
	var tier := DungeonGenerator.gegner_stufe(card, ebene)

	if is_boss:
		# Echo: je früherem Sieg +2 Stufen. Das macht den Boss stärker, ändert aber
		# weder Grundtyp noch Element, Merkmale oder Begleiter-Pool: die folgen
		# der Stufe ohne Echo.
		var grundstufe := tier
		tier = boss_stufe(card, ebene)
		# Erster rng-Griff = Pool-Griff (wie boss_figur_id).
		var archetype := boss_archetyp(card, ebene, rng)
		assert(archetype != null, "Kein Boss-Archetyp für Biom %d" % card.biome)
		var gross_id := GrosseBosse.auf_karte(card, ebene)
		if gross_id != &"":
			return _grosser_boss_bauen(card, gross_id, archetype, tier, grundstufe, rng)
		var boss_element := _roll_element_layer(grundstufe, rng)
		if card.sonderregel == Sonderregeln.ELEMENTARSTURM:
			boss_element = card.sonder_element
		# Anführer-Auren nur für Elite-Gegner: ein Boss mit Aura stärkte sich jeden
		# Zug selbst auf Stufe 2 (Schutzherr + Bannwirker = doppelte Rüstung und
		# −50 % Magie) und wurde unbesiegbar (Balance-Spur Schleimgott Stufe 60).
		var boss_modifiers: Array[EnemyModifier] = []
		for modifier in card_modifiers:
			if modifier.aura_status < 0 and not modifier.kampfregel:
				boss_modifiers.append(modifier)
		var gross := DungeonGenerator.ist_grosser_boss(ebene)
		if gross:
			boss_modifiers.append_array(grosser_boss_merkmale(card, ebene, grundstufe, boss_modifiers))
		var boss := build(archetype, tier, rng, boss_modifiers, card.biome, boss_element)
		boss.display_name = "Boss: " + boss.display_name
		boss.ist_bossgegner = true
		boss.max_hp = roundi(boss.max_hp * boss_hp_faktor(tier) * boss_typ_leben(archetype.id, tier))
		boss.hp = boss.max_hp
		boss.eigenheit = &""  # Bosse: Signaturen statt Eigenheiten
		boss.loot_mult *= 1.5
		if gross:
			boss.loot_mult *= GROSSER_BOSS_BEUTE
		boss.beute_grund = boss.loot_mult
		# Echo: je früherem Sieg mehr Beute und XP, bis zum Deckel
		# (DungeonCard.LEGACY_BELOHNUNG_DECKEL, wie der Stufenbonus).
		if card.legendary:
			boss.loot_mult *= card.legacy_beute_faktor()
			boss.xp_mult *= card.legacy_xp_faktor()
		var schlag := boss_schaden_faktor(tier) * boss_typ_schaden(archetype.id, tier)
		boss.stats.strength = roundi(boss.stats.strength * schlag)
		boss.stats.intelligence = roundi(boss.stats.intelligence * schlag)
		var escort_pool := EnemyLibrary.archetypes_for_biome(card.biome, false, grundstufe)
		boss.is_boss = true
		if tier < BOSS_MECHANICS_MIN_TIER:
			boss.set_meta(Battle.BOSS_UMFANG,
				Battle.BOSS_MIT_AUFLADUNG if tier >= BOSS_AUFLADUNG_AB else Battle.BOSS_NUR_STAND)
			boss.charge_cooldown = BOSS_ERSTE_AUFLADUNG_FRUEH
		# Boss-Mechaniken (ab Stufe 3): Phasen + Aufladung + Signature + Adds.
		else:
			boss.boss_signature = BOSS_SIGNATURES.get(archetype.id, &"")
			boss.boss_besonderheit = BossBesonderheiten.waehlen(card.seed, ebene, archetype.id, tier)
			boss.charge_cooldown = BOSS_ERSTE_AUFLADUNG
			boss.boss_add_id = escort_pool[rng.randi_range(0, escort_pool.size() - 1)].id
			# Passender Ruf statt Zufall (eigener Würfel, der Haupt-Würfel oben
			# bleibt gleich — bestehende Karten behalten ihre Begegnungen).
			var ruf := boss_ruf_id(archetype.id, escort_pool, card.seed)
			if ruf != &"":
				boss.boss_add_id = ruf
			if boss.boss_signature == &"verschlingen":
				boss.boss_add_id = &"schleim"  # der Schleimgott ruft seine Kinder
			if boss.boss_signature == &"steinpanzer":
				boss.armor += STONE_ARMOR_BONUS
			elif boss.boss_signature == &"haltung":
				boss.armor += 8  # startet in der physischen Haltung
				boss.magic_resist = maxi(0, boss.magic_resist - 3)
		# Bosse beherrschen ALLE Kombos ihres Grundtyps.
		for kombo in EnemyLibrary.kombos_fuer(archetype.id, tier):
			var schon := false
			for skill in boss.skills:
				if skill.display_name == kombo.display_name:
					schon = true
			if not schon:
				boss.skills.append(kombo)
		# Boss-Aufstieg ab Stufe 50: zusätzliche Stärken (Battle wertet sie aus).
		if tier >= BOSS_MECHANICS_MIN_TIER:
			boss.boss_aufstiege = boss_aufstiege(card.seed, archetype.id, tier)
			var kombo_n := boss.boss_aufstiege.count(&"kombo")
			if kombo_n > 0:
				boss.skills.append_array(aufstieg_kombos(card.seed, boss, card.biome, tier, kombo_n))
			if &"aufladung" in boss.boss_aufstiege:
				boss.charge_cooldown = 3
		var bosses: Array[Combatant] = [boss]
		# Ab Stufe 6 bringt der Boss Begleiter mit (max. 2 ab Stufe 12).
		for i in mini(2, tier / 6):
			bosses.append(build(escort_pool[rng.randi_range(0, escort_pool.size() - 1)],
				tier, rng, [], card.biome))
		_apply_dangerous_affix(bosses, card)
		_apply_card_rarity(bosses, card)
		return bosses

	var pool := EnemyLibrary.archetypes_for_biome(card.biome, false, tier)
	assert(not pool.is_empty(), "Keine Archetypen für Biom %d" % card.biome)
	# ERSTER Wurf = Anführer. Der Dungeon-Marker (_archetype_for_enemy)
	# würfelt mit derselben Seed-Formel denselben Archetyp — das Monster,
	# das man in der Welt sieht, führt auch die Kampfgruppe an!
	var leader := pool[rng.randi_range(0, pool.size() - 1)]
	var group: Array[Combatant] = []
	# Höhere Stufen bringen größere Gruppen (Action-Economy vs. 4 Helden);
	# die ersten Stufen bleiben bewusst klein (sanfter Einstieg, Balance-Sim).
	var base_max := 2 if tier <= 2 else 3
	# Der Stufen-Bonus ist ein WÜRFEL (0..2), kein Fixwert — sonst wären ab
	# Stufe ~16 ALLE Gruppen 5er-Packs (Action-Economy erschlägt die Party;
	# Balance-Sim). So bleiben auch im Endgame kleine Gruppen im Mix.
	var count := clampi(rng.randi_range(1, base_max)
		+ rng.randi_range(0, mini(2, tier / 8)), 1, 5)
	if card.sonderregel == Sonderregeln.RIESENWUCHS:
		count = mini(count, Sonderregeln.RIESEN_GRUPPE)
	var champion_chance := CHAMPION_CHANCE
	if card.sonderregel == Sonderregeln.JAGDGEBIET:
		champion_chance *= Sonderregeln.JAGD_CHAMPION
	# Karten-Affix "Elitär": doppelte Elite-Chance.
	var elite_chance := ELITE_CHANCE
	if &"elitaer" in card.card_affix_ids:
		elite_chance *= 2.0
	# HP-Gewicht jedes Gegners für den Gruppen-Deckel.
	var gewichte: Array[float] = []
	for i in count:
		var archetype := leader if i == 0 else pool[rng.randi_range(0, pool.size() - 1)]
		var element := _roll_element_layer(tier, rng)
		if card.sonderregel == Sonderregeln.ELEMENTARSTURM:
			element = card.sonder_element
		# Rarität: Normal » Elite (1 Modifikator) » Champion (2 + Stat-Schub).
		var modifiers: Array[EnemyModifier] = []
		var is_champion := tier >= CHAMPION_MIN_TIER \
			and card_modifiers.size() >= 2 and rng.randf() < champion_chance
		if is_champion:
			modifiers = card_modifiers.slice(0, 2)
		elif not card_modifiers.is_empty() and rng.randf() < elite_chance:
			modifiers.append(card_modifiers[rng.randi_range(0, card_modifiers.size() - 1)])
		elif i == 0 and not card_modifiers.is_empty() and card.sonderregel == Sonderregeln.JAGDGEBIET:
			modifiers.append(card_modifiers[0])  # Jagdgebiet: der Anführer ist immer Elite
		var enemy := build(archetype, tier, rng, modifiers, card.biome, element)
		if is_champion:
			enemy.set_meta(&"rang", "champion")  # 3D-Schmuck (FigurenBau.schmuecken)
			enemy.display_name = "Champion: " + enemy.display_name
			enemy.max_hp = roundi(enemy.max_hp * CHAMPION_HP_MULT)
			enemy.hp = enemy.max_hp
			enemy.loot_mult *= CHAMPION_LOOT_MULT
		elif not modifiers.is_empty():
			enemy.set_meta(&"rang", "elite")
		group.append(enemy)
		gewichte.append(gegner_gewicht(modifiers, is_champion))
		enemy.set_meta(&"hp_gewicht", gewichte[i])  # nur für Tests und Messung
	# Güldene Gegner (Metallschleim-Prinzip für JEDE Art): selten, zäh,
	# flüchtig — und ein XP-/Beute-Jackpot. DAS Farm-Ziel beim Grinden.
	for enemy in group:
		var wurf := rng.randf()
		if wurf < GOLDEN_CHANCE:
			_gild(enemy)
		elif wurf < GOLDEN_CHANCE + STRAHLEND_CHANCE:
			_strahlen(enemy)
	_normale_gruppe_daempfen(group, tier)
	gruppen_deckel(group, gewichte)
	var rollen := GruppenRollen.ALLE.duplicate()
	if card.sonderregel == Sonderregeln.RIESENWUCHS:  # „höchstens 2 Gegner pro Gruppe“
		rollen.erase(GruppenRollen.RUFER)
	GruppenRollen.vergeben(group, tier, rng.state, rollen)
	if card.sonderregel == Sonderregeln.RIESENWUCHS:
		for enemy in group:
			enemy.max_hp = roundi(enemy.max_hp * Sonderregeln.RIESEN_HP)
			enemy.hp = enemy.max_hp
			enemy.stats.strength = roundi(enemy.stats.strength * Sonderregeln.RIESEN_SCHADEN)
			enemy.stats.intelligence = roundi(enemy.stats.intelligence * Sonderregeln.RIESEN_SCHADEN)
			enemy.loot_mult *= Sonderregeln.RIESEN_BEUTE
			enemy.xp_mult *= Sonderregeln.RIESEN_BEUTE
			enemy.sprite_scale *= 1.3
	_apply_dangerous_affix(group, card)
	_apply_card_rarity(group, card)
	_apply_auftakt(group, card, ebene)
	return group


## Sondergegner (Lutz 2026-10-16), EIN Wurf pro Gegner (gleiche Zufallsfolge
## wie früher — Karten bleiben bei jedem Besuch identisch), nicht bei Bossen:
## Güldene = Gold-Jackpot, Strahlende = XP-Jackpot.
const GOLDEN_CHANCE := 0.03
const STRAHLEND_CHANCE := 0.03


## Vergoldet einen Gegner — der GOLD-Jackpot: ×6 Beute (Gold und Item-
## Chance), ×1,5 XP, dick gepanzert, flüchtet gern.
static func _gild(enemy: Combatant) -> void:
	enemy.set_meta(&"gulden", true)  # glänzt golden (FigurenBau.schmuecken)
	enemy.display_name = Loc.pick("Güldener ", "Gilded ") + enemy.display_name
	enemy.xp_mult *= 1.5
	enemy.loot_mult *= 6.0
	enemy.armor = roundi(enemy.armor * 1.5) + 5
	enemy.magic_resist = roundi(enemy.magic_resist * 1.5) + 5
	enemy.flee_chance = maxf(enemy.flee_chance, 0.3)


## Strahlender Gegner — der XP-Jackpot: ×8 XP, gepanzert, flüchtet gern.
static func _strahlen(enemy: Combatant) -> void:
	enemy.set_meta(&"sonder", "strahlend")  # leuchtet (FigurenBau.schmuecken)
	enemy.display_name = Loc.pick("Strahlender ", "Radiant ") + enemy.display_name
	enemy.xp_mult *= 8.0
	enemy.armor = roundi(enemy.armor * 1.5) + 5
	enemy.magic_resist = roundi(enemy.magic_resist * 1.5) + 5
	enemy.flee_chance = maxf(enemy.flee_chance, 0.3)


## DQ9-Prinzip (Lutz 2026-10-15): normale Gegner sind Alltag, der Boss ist
## die Hürde. Normale Gruppen machen weniger Schaden und halten etwas weniger
## aus — Bosse und ihre Begleiter bleiben unverändert.
const NORMAL_SCHADEN := 0.8
const NORMAL_HP := 0.9

## Zähere Kämpfe (Lutz 2026-12-19: „sonst spammt man nur dasselbe“ — normale
## Kämpfe dauerten 1 bis 2 Runden): weniger Gruppen je Ebene
## (DungeonGenerator.GRUPPEN_BASIS), dafür hält jeder normale Gegner mehr aus.
## Stufe 1 und 2 bleiben leicht, ab ZAEH_VOLL gilt der ganze Faktor.
const ZAEH_AB := 2
const ZAEH_VOLL := 8
const ZAEH_HP := 2.0
## Damit der längere Kampf die Party nicht aufzehrt, trifft jeder normale
## Gegner schwächer.
const ZAEH_SCHADEN := 0.75


static func _zaeh(tier: int, voll: float) -> float:
	return lerpf(1.0, voll, clampf(float(tier - ZAEH_AB) / (ZAEH_VOLL - ZAEH_AB), 0.0, 1.0))


static func zaeh_hp(tier: int) -> float:
	return _zaeh(tier, ZAEH_HP)


static func zaeh_schaden(tier: int) -> float:
	return _zaeh(tier, ZAEH_SCHADEN)


static func daempfe_schaden(enemy: Combatant, faktor: float) -> void:
	enemy.stats.strength = roundi(enemy.stats.strength * faktor)
	enemy.stats.intelligence = roundi(enemy.stats.intelligence * faktor)
	enemy.innate_weapon_damage = maxi(1, roundi(enemy.innate_weapon_damage * faktor))
	enemy.innate_spell_damage = maxi(1, roundi(enemy.innate_spell_damage * faktor))


## tier = Stufe der Gruppe; ohne Angabe ohne den Zäh-Faktor (Verstärkung).
static func _normale_gruppe_daempfen(group: Array[Combatant], tier := 0) -> void:
	var schaden := NORMAL_SCHADEN * zaeh_schaden(tier)
	for enemy in group:
		daempfe_schaden(enemy, schaden)
		var zaeh := 1.0 if enemy.get_meta(&"feste_hp", false) else zaeh_hp(tier)
		enemy.max_hp = maxi(1, roundi(enemy.max_hp * NORMAL_HP * zaeh))
		enemy.hp = enemy.max_hp


## Gruppen-Deckel (Lutz 2026-11-13: „Ausreißer-Gruppen dämpfen“). Gemessen
## mit balance_sim.gd, URSACHE=1: Vor dem Boss verliert die Party gegen
## Gruppen, deren HP sich aus Größe, Champion und Elite-Merkmalen aufschichten.
## Gruppen mit mindestens doppelt so vielen HP wie die Party sind ein Fünftel
## (Stufe 50) bis ein Drittel (Stufe 100) aller Gruppen, aber 61 bis 74 % der
## Niederlagen; Fünfergruppen sind 12 % der Gruppen und 31 bis 48 % der
## Niederlagen. Solche Kämpfe dauern lang und zehren das Mana auf.
## Jeder Gegner zählt mit seinem HP-Gewicht: 1, mal die HP-Faktoren seiner
## Elite-Merkmale (Gepanzert, Kolossal …), Champion mal CHAMPION_HP_MULT.
## Liegt die Summe einer Gruppe über GRUPPEN_DECKEL_HP, sinken die HP ALLER
## Mitglieder anteilig: Die Gruppe hält dann zusammen so viel aus wie drei
## gewöhnliche Gegner. Größe, Merkmale, Schaden und Züge bleiben; Gruppen bis
## zum Deckel sind unverändert. Ausgenommen: Bosse und ihre Begleiter, und
## Gegner mit fester HP-Zahl (Metallschleim).
## Gemessen mit Deckel 3,0 (120 Läufe, Ausstattung „standard“, alle Gruppen):
## Boss erreicht auf Stufe 30 / 50 / 100 von 97 / 68 / 27 % auf 100 / 83 / 53 %.
const GRUPPEN_DECKEL_HP := 3.0


## HP-Gewicht eines Gegners für den Gruppen-Deckel.
static func gegner_gewicht(modifiers: Array[EnemyModifier], champion: bool) -> float:
	var gewicht := CHAMPION_HP_MULT if champion else 1.0
	for modifier in modifiers:
		gewicht *= modifier.hp_multiplier
	return gewicht


## Faktor, mit dem die HP einer Gruppe dieser Gewichtssumme sinken (1 = gar nicht).
static func deckel_faktor(gewichte: Array[float]) -> float:
	var summe := 0.0
	for gewicht in gewichte:
		summe += gewicht
	return minf(1.0, GRUPPEN_DECKEL_HP / maxf(0.001, summe))


static func gruppen_deckel(group: Array[Combatant], gewichte: Array[float]) -> void:
	var faktor := deckel_faktor(gewichte)
	if faktor >= 1.0:
		return
	for enemy in group:
		if enemy.get_meta(&"feste_hp", false):
			continue
		enemy.max_hp = maxi(1, roundi(enemy.max_hp * faktor))
		enemy.hp = enemy.max_hp
		enemy.set_meta(&"gruppen_deckel", faktor)  # nur für Tests und Messung


## Karten-Affix "Gefährlich": stärkere Gegner, dafür mehr Beute.
static func _apply_dangerous_affix(group: Array[Combatant], card: DungeonCard) -> void:
	if &"gefaehrlich" not in card.card_affix_ids:
		return
	for enemy in group:
		enemy.stats.strength = roundi(enemy.stats.strength * 1.15)
		enemy.stats.intelligence = roundi(enemy.stats.intelligence * 1.15)
		enemy.stats.spirit = roundi(enemy.stats.spirit * 1.15)
		enemy.innate_weapon_damage = roundi(enemy.innate_weapon_damage * 1.15)
		enemy.innate_spell_damage = roundi(enemy.innate_spell_damage * 1.15)
		enemy.loot_mult *= 1.3


static func _pick_skills(archetype: EnemyArchetype, rng: RandomNumberGenerator) -> Array[Skill]:
	var pool := archetype.skill_pool.duplicate()
	var picked: Array[Skill] = []
	while picked.size() < archetype.skill_count and not pool.is_empty():
		var index := rng.randi_range(0, pool.size() - 1)
		picked.append(pool[index])
		pool.remove_at(index)
	return picked


static func _resolve_modifiers(ids: Array[StringName]) -> Array[EnemyModifier]:
	var result: Array[EnemyModifier] = []
	for id in ids:
		var modifier := EnemyLibrary.get_modifier(id)
		if modifier != null:
			result.append(modifier)
	return result


## Würfelt die Klassen-Variante eines Archetyps (leer = keine/Basisform).
## Stufe 1 bleibt varianten-frei (sanfter Einstieg, wie die Element-Schicht);
## einzelne Varianten haben eigene Mindest-Stufen (Metallschleim erst ab 4).
static func _roll_variant(archetype: EnemyArchetype, tier: int,
		rng: RandomNumberGenerator) -> Dictionary:
	if tier < 2 or archetype.variant_group == &"" \
			or not VARIANT_GROUPS.has(archetype.variant_group) \
			or rng.randf() > VARIANT_CHANCE:
		return {}
	var pool: Array = []
	for entry in VARIANT_GROUPS[archetype.variant_group]:
		if entry.get("min_tier", 1) <= tier:
			pool.append(entry)
	if pool.is_empty():
		return {}
	return pool[rng.randi_range(0, pool.size() - 1)]


## Name aus allen Schichten:
## "Krypta-Skelett-Krieger (Feuer) [Gepanzert, Schnell]" / "Metallschleim".
static func _compose_name(archetype: EnemyArchetype, modifiers: Array[EnemyModifier],
		region_prefix := "", element := Enums.Element.NONE,
		variant: Dictionary = {}) -> String:
	var base_name := archetype.display_name
	if not variant.is_empty():
		if Loc.language == "en":
			# Englisch: Variante als vorangestelltes Wort ("Alpha Wolf").
			base_name = "%s %s" % [variant.get("name_en", variant["name"]), base_name]
		elif variant.get("sep", "-") == "-":
			base_name = "%s-%s" % [base_name, variant["name"]]
		else:
			base_name = variant["name"] + base_name.to_lower()
	# Bei Namen aus zwei Wörtern gehört die Region vor das zweite
	# („Verfluchter Wald-Bock“); die englische ist selbst ein Wort und bleibt vorn.
	var luecke := base_name.rfind(" ") + 1 if region_prefix.ends_with("-") else 0
	var name := base_name.insert(luecke, region_prefix)
	if element != Enums.Element.NONE:
		var element_block := _element_block_for(element)
		if element_block != null:
			name += " (%s)" % element_block.display_name
	if modifiers.is_empty():
		return name
	var names: Array[String] = []
	for modifier in modifiers:
		names.append(modifier.display_name)
	return "%s [%s]" % [name, ", ".join(names)]


## Auftakt auf Ebene 1 und 2 (DungeonGenerator.ist_auftakt): weniger Gruppen,
## jeder normale Gegner dafür mit mehr XP und Beute.
static func _apply_auftakt(foes: Array[Combatant], card: DungeonCard, ebene: int) -> void:
	var faktor := DungeonGenerator.auftakt_faktor(card, ebene)
	for foe in foes:
		foe.loot_mult *= faktor
		foe.xp_mult *= faktor


## Karten-Rarität: seltene Karten zahlen besser (Beute + XP auf allen Gegnern).
static func _apply_card_rarity(foes: Array[Combatant], card: DungeonCard) -> void:
	for foe in foes:
		foe.loot_mult *= card.rarity_loot_mult() * Sonderregeln.beute_mult(card)
		foe.xp_mult *= card.rarity_xp_mult() * Sonderregeln.xp_mult(card)
		# Totenreich: alle Gegner untot (Heilig ×1,5) und zäher.
		if card.sonderregel == Sonderregeln.TOTENREICH:
			foe.is_undead = true
			foe.max_hp = roundi(foe.max_hp * Sonderregeln.TOTENREICH_HP)
			foe.hp = foe.max_hp
