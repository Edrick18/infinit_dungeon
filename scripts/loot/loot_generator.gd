class_name LootGenerator
extends RefCounted
## Prozedurale Item-Drops: Rarity würfeln » Basis-Item wählen » Affixe rollen.
## Anders als das Dungeon-Layout ist Loot bewusst NICHT deterministisch pro
## Karte — beim Farmen derselben Karte fallen jedes Mal neue Items.

## Rarity » Anzahl Affixe.
const AFFIX_COUNT := {
	Enums.Rarity.COMMON: 0,
	Enums.Rarity.MAGIC: 1,
	Enums.Rarity.RARE: 2,
	Enums.Rarity.EPIC: 3,
	Enums.Rarity.LEGENDARY: 4,
}

## Seltenheitsnamen nur über rarity_name() anzeigen (übersetzt).
const _RARITY_DE := {
	Enums.Rarity.COMMON: "Gewöhnlich",
	Enums.Rarity.MAGIC: "Magisch",
	Enums.Rarity.RARE: "Selten",
	Enums.Rarity.EPIC: "Episch",
	Enums.Rarity.LEGENDARY: "Legendär",
}
const _RARITY_EN := {
	Enums.Rarity.COMMON: "Common",
	Enums.Rarity.MAGIC: "Magic",
	Enums.Rarity.RARE: "Rare",
	Enums.Rarity.EPIC: "Epic",
	Enums.Rarity.LEGENDARY: "Legendary",
}
## Fertige Truhen-Namen (deutsche Beugung: „Seltene Truhe“).
const _TRUHE_DE := {
	Enums.Rarity.COMMON: "Gewöhnliche Truhe",
	Enums.Rarity.MAGIC: "Magische Truhe",
	Enums.Rarity.RARE: "Seltene Truhe",
	Enums.Rarity.EPIC: "Epische Truhe",
	Enums.Rarity.LEGENDARY: "Legendäre Truhe",
}


## Seltenheit in der aktuellen Sprache.
static func rarity_name(r: Enums.Rarity) -> String:
	return Loc.pick(_RARITY_DE.get(r, "?"), _RARITY_EN.get(r, "?"))


## Truhe einer Seltenheit in der aktuellen Sprache („Seltene Truhe“ / „Rare chest“).
static func truhen_name(r: Enums.Rarity) -> String:
	return Loc.pick(_TRUHE_DE.get(r, "Truhe"), "%s chest" % _RARITY_EN.get(r, "?"))

const RARITY_COLORS := {
	Enums.Rarity.COMMON: Color(0.9, 0.9, 0.9),
	Enums.Rarity.MAGIC: Color(0.42, 0.62, 1.0),
	Enums.Rarity.RARE: Color(1.0, 0.85, 0.3),
	Enums.Rarity.EPIC: Color(0.75, 0.48, 1.0),
	Enums.Rarity.LEGENDARY: Color(1.0, 0.61, 0.25),
}

const ITEM_DROP_CHANCE := 0.35
const BOSS_ITEM_COUNT := 2
## Funde je Kampf: höchstens so viele Teile bleiben Gegenstände, der Rest wird
## zum Verkaufspreis Gold (funde_deckeln).
const FUND_DECKEL := 2
const FUND_DECKEL_STARK := 3  ## Champion, güldener Gegner, Boss
const GRAU_ALS_GOLD_AB := 10  ## ab dieser Itemstufe wird Graues direkt Gold


static func roll_item(tier: int, rng: RandomNumberGenerator) -> ItemInstance:
	return roll_item_with_rarity(tier, roll_rarity(rng), rng)


## Item mit VORGEGEBENER Rarität (Truhen: die Truhen-Rarität bestimmt die
## Item-Rarität, nicht die Häufigkeit).
static func roll_item_with_rarity(tier: int, rarity: Enums.Rarity,
		rng: RandomNumberGenerator) -> ItemInstance:
	var bases := ItemLibrary.bases_for_tier(tier)
	var item := ItemInstance.new()
	item.base = bases[rng.randi_range(0, bases.size() - 1)]
	item.rarity = rarity
	item.item_level = tier
	apply_random_affixes(item, rng)
	return item


## Wie oft eine Affix-Rarität im gewichteten Pool gezogen wird.
const AFFIX_RARITY_WEIGHTS := {
	Enums.Rarity.COMMON: 100,
	Enums.Rarity.MAGIC: 55,
	Enums.Rarity.RARE: 25,
	Enums.Rarity.EPIC: 10,
	Enums.Rarity.LEGENDARY: 4,
}

## Spanne des Qualitäts-Rolls pro Affix: "+3" wird zu "+3 bis +5".
const AFFIX_ROLL_MIN := 1.0
const AFFIX_ROLL_MAX := 1.6


## Kleinster und größter Wert, den ein Affix-Grundwert nach dem
## Qualitäts-Roll annehmen kann — gerundet wie ItemInstance.affix_value.
static func wert_spanne(basis: float) -> Vector2:
	return Vector2(roundi(basis * AFFIX_ROLL_MIN), roundi(basis * AFFIX_ROLL_MAX))


## Anteil der Affix-Plätze, die ein Skill-Affix werden (falls einer passt).
const SKILL_AFFIX_ANTEIL := 1.0 / 3.0

## Anteil der Affix-Plätze, die ein Wandel-Affix werden (Wandel): nur Selten und
## besser, höchstens einer je Item, nur wenn einer zu Stufe und Platz passt. Der
## Wurf fällt vor dem Skill-Wurf und nur dann, wenn der Wandel-Pool nicht leer ist
## (Gewöhnlich/Magisch und niedrige Stufen würfeln wie bisher). Ergibt ~3,5 %
## aller Funde (6 % je Platz × 2–4 Plätze, ab Selten).
const WANDEL_ANTEIL := 0.06


## Würfelt die zur Rarity passende Affix-Anzahl auf ein Item. Pro Platz zuerst
## die Art: mit SKILL_AFFIX_ANTEIL ein Skill-Affix, sonst ein Werte-Affix
## (feste und prozentuale gemeinsam im Pool, Prefix/Suffix im Wechsel); dann
## nach Affix-Rarität gewichtet. Gruppen-Ausschluss über Affix.konflikt;
## pro Affix ein Qualitäts-Roll. Auch von der Schmiede genutzt (Craften +
## Neuwürfeln).
static func apply_random_affixes(item: ItemInstance, rng: RandomNumberGenerator) -> void:
	var tier := item.item_level
	var prefixes := _pool_for_slot(ItemLibrary.affixes_for_tier(tier, true), item.base.slot)
	var suffixes := _pool_for_slot(ItemLibrary.affixes_for_tier(tier, false), item.base.slot)
	var skill_pool := _pool_for_slot(ItemLibrary.skill_affixes_for_tier(tier), item.base.slot)
	var wandel_pool: Array[Affix] = []
	if item.rarity >= Enums.Rarity.RARE:
		wandel_pool = _pool_for_slot(ItemLibrary.wandel_affixes_for_tier(tier), item.base.slot)
	var gewaehlt: Array[Affix] = item.affixes.duplicate()
	var want: int = AFFIX_COUNT[item.rarity]
	var take_prefix := rng.randf() < 0.5
	while item.affixes.size() < want:
		prefixes = _ohne_konflikt(prefixes, gewaehlt)
		suffixes = _ohne_konflikt(suffixes, gewaehlt)
		skill_pool = _ohne_konflikt(skill_pool, gewaehlt)
		wandel_pool = _ohne_konflikt(wandel_pool, gewaehlt)
		if prefixes.is_empty() and suffixes.is_empty() and skill_pool.is_empty():
			break
		var pool: Array[Affix]
		if not wandel_pool.is_empty() and rng.randf() < WANDEL_ANTEIL:
			pool = wandel_pool
		elif (rng.randf() < SKILL_AFFIX_ANTEIL and not skill_pool.is_empty()) \
				or (prefixes.is_empty() and suffixes.is_empty()):
			pool = skill_pool
		else:
			pool = prefixes if (take_prefix and not prefixes.is_empty()) else suffixes
			if pool.is_empty():
				pool = prefixes
			take_prefix = not take_prefix
		var index := _pick_weighted(pool, rng)
		var affix: Affix = pool[index]
		item.affixes.append(affix)
		item.affix_rolls.append(snappedf(rng.randf_range(AFFIX_ROLL_MIN, AFFIX_ROLL_MAX), 0.01)
			if affix.rollt() else 1.0)
		gewaehlt.append(affix)
		pool.remove_at(index)
	if item.rarity == Enums.Rarity.LEGENDARY and rng.randf() < REGELBRUCH_CHANCE:
		regelbruch_hinzufuegen(item, rng)


## Pool ohne Affixe, die sich mit einem gewählten ausschließen (Affix.konflikt).
static func _ohne_konflikt(pool: Array[Affix], gewaehlt: Array[Affix]) -> Array[Affix]:
	if gewaehlt.is_empty():
		return pool
	var result: Array[Affix] = []
	for affix in pool:
		# Schon vorhandene (vorbelegter gezielter Affix beim Neuwürfeln) nie doppelt,
		# verglichen nach id (nicht nach Objekt).
		if affix.passt_zu(gewaehlt) and not gewaehlt.any(func(a: Affix) -> bool: return a.id == affix.id):
			result.append(affix)
	return result


## Legendäre Items tragen selten einen Regelbrecher; die Regelrune garantiert ihn.
const REGELBRUCH_CHANCE := 0.03


static func regelbruch_hinzufuegen(item: ItemInstance, rng: RandomNumberGenerator) -> void:
	for affix in item.affixes:
		if affix.regelbruch != &"":
			return
	var pool := ItemLibrary.regel_affixe()
	item.affixes.append(pool[rng.randi_range(0, pool.size() - 1)])
	item.affix_rolls.append(1.0)


## Gewichtete Ziehung: häufige Affixe oft, legendäre selten.
static func _pick_weighted(pool: Array[Affix], rng: RandomNumberGenerator) -> int:
	var total := 0
	for affix in pool:
		total += AFFIX_RARITY_WEIGHTS[affix.rarity]
	var roll := rng.randi_range(1, total)
	for i in pool.size():
		roll -= AFFIX_RARITY_WEIGHTS[pool[i].rarity]
		if roll <= 0:
			return i
	return pool.size() - 1


## Alle Affixe, die auf diesem Item würfeln dürften (Kartenstufe = Item-Level,
## Slot-Bindung): Werte-, Prozent- und Skill-Affixe. Ohne Boss-Affixe, Regelbrecher
## und Wandel-Affixe: die bleiben reine Funde und lassen sich nicht gezielt setzen.
## Die Schmiede („Affix setzen“) wählt daraus; Konflikte mit den übrigen Affixen des
## Items prüft der Aufrufer.
static func affix_pool(item: ItemInstance) -> Array[Affix]:
	var tier := item.item_level
	var result: Array[Affix] = []
	result.append_array(_pool_for_slot(ItemLibrary.affixes_for_tier(tier, true), item.base.slot))
	result.append_array(_pool_for_slot(ItemLibrary.affixes_for_tier(tier, false), item.base.slot))
	result.append_array(_pool_for_slot(ItemLibrary.skill_affixes_for_tier(tier), item.base.slot))
	return result


## Affixe mit Slot-Bindung (Element-Rider nur auf Waffen, Resistenzen nur
## auf Rüstung/Schmuck, …) aus dem Pool filtern.
static func _pool_for_slot(pool: Array[Affix], slot: Enums.EquipSlot) -> Array[Affix]:
	var result: Array[Affix] = []
	for affix in pool:
		if affix.allowed_slots.is_empty() or slot in affix.allowed_slots:
			result.append(affix)
	return result


static func roll_rarity(rng: RandomNumberGenerator) -> Enums.Rarity:
	var roll := rng.randf()
	if roll < 0.45:
		return Enums.Rarity.COMMON
	if roll < 0.75:
		return Enums.Rarity.MAGIC
	if roll < 0.90:
		return Enums.Rarity.RARE
	if roll < 0.98:
		return Enums.Rarity.EPIC
	return Enums.Rarity.LEGENDARY


## Gold wächst mit derselben Exponential-Kurve wie Gegner und Items —
## die Ökonomie (Glücksbude, Händler) bleibt so in jeder Spielphase bezahlbar.
static func gold_for_kill(tier: int, loot_mult: float, rng: RandomNumberGenerator) -> int:
	return roundi((8 + tier * 4 + rng.randi_range(0, 6)) * loot_mult
		* Scaling.factor(tier))


## Mittleres Gold eines Gegners dieser Stufe (die 3 ist die Mitte des Würfels).
static func _gold_grundwert(stufe: int) -> float:
	return (11.0 + stufe * 4.0) * Scaling.factor(stufe)


## Gold eines normalen Kampfs dieser Stufe im Mittel, ohne Serie, Glück und
## Blitzsieg: Grundwert × Ausgleich × Gegner je Gruppe (samt Merkmalen), gemessen
## am 2026-12-23 auf Ebene 3 bis 150 (±15 %). Es wächst schneller als
## Scaling.gold_preis, weil Gruppen in der Tiefe größer werden und mehr zahlen.
static func kampf_gold(stufe: int) -> float:
	var s := maxi(1, stufe)
	return _gold_grundwert(s) * DungeonGenerator.beute_faktor(s) * minf(5.6, 2.0 + 0.18 * (s - 1))


## Preis, der auf jeder Tiefe gleich viele normale Kämpfe kostet: für Ausgaben, die
## nicht mit der Tiefe billig werden sollen. Waren des Dorfs: Scaling.gold_preis.
static func kampf_preis(kaempfe: float, stufe: int) -> int:
	return maxi(1, roundi(kaempfe * kampf_gold(stufe)))


## Boss-Gold (Lutz 2026-12-23, „Gold und Belohnungen“): So viele normale Kämpfe
## zahlt der Boss selbst auf jeder Tiefe, der große Boss mehr. Sein eigener
## Beutefaktor (Combatant.beute_grund) ist darin aufgegangen; Echo, Serie und
## Glück kommen darauf. Seine Begleiter zahlen BOSS_BEGLEITER_GOLD je Körper,
## Funde und Material rechnen wie bisher mit dem ganzen loot_mult.
const BOSS_KAEMPFE := 2.0
const BOSS_KAEMPFE_GROSS := 3.0
const BOSS_BEGLEITER_GOLD := 2
## Bis zu dieser Stufe (Portal-Karten der Ebenen 4 bis 15) zahlt ein Boss mit
## mehreren Merkmalen mindestens, was sein eigener Beutefaktor ergibt: Dort lägen
## zwei Kämpfe sonst unter dem Gold, das er vor dieser Regel gab.
const BOSS_GOLD_FRUEH := 10


## Faktor auf gold_for_kill des Bosses, im Mittel BOSS_KAEMPFE × kampf_gold.
## grund: sein eigener Beutefaktor (Combatant.beute_grund), siehe BOSS_GOLD_FRUEH.
static func boss_gold_faktor(stufe: int, gross := false, grund := 0.0) -> float:
	var s := maxi(1, stufe)
	var faktor := (BOSS_KAEMPFE_GROSS if gross else BOSS_KAEMPFE) * kampf_gold(s) / _gold_grundwert(s)
	if s <= BOSS_GOLD_FRUEH:
		faktor = maxf(faktor, 2.0 * grund * DungeonGenerator.beute_faktor(s))
	return faktor


## XP eines Gegners dieses Levels ohne alle Faktoren.
static func _xp_grundwert(level: int) -> float:
	return 8.0 + level * 4.0 + level * level / 20.0


## Boss-XP (Lutz 2026-12-22, „Bosse zahlen mehr“): Bis zu dieser Stufe (Ebenen 13
## bis 15) bekommt der Boss selbst auf seine XP denselben Ausgleich wie normale
## Gruppen (DungeonGenerator.beute_faktor). Darüber bleibt sein Betrag stehen, bis
## der eigene Wert ihn von selbst erreicht (ab Stufe 22): Kein tieferer Boss und
## kein stärkeres Echo gibt weniger. Begleiter bekommen nichts davon.
const BOSS_XP_STUFE := 7


## level: Level des Bosses, beim Echo also samt Stufenbonus.
static func boss_xp_faktor(level: int) -> float:
	if level <= BOSS_XP_STUFE:
		return DungeonGenerator.beute_faktor(level)
	return maxf(1.0, DungeonGenerator.beute_faktor(BOSS_XP_STUFE) * _xp_grundwert(BOSS_XP_STUFE) / _xp_grundwert(level))


static func _ist_boss_koerper(foe: Combatant) -> bool:
	return foe.ist_bossgegner or foe.is_boss


## Verkaufswert eines Items beim Händler.
static func sell_price(item: ItemInstance) -> int:
	# Folgt der Welt-Wachstumskurve — hochstufige Beute bleibt relativ wertvoll.
	return roundi((3 + item.item_level * 2) * (1 + int(item.rarity))
		* Scaling.factor(item.item_level))


const MATERIAL_DROP_CHANCE := 0.4

## Themen-Drops (DQ-Prinzip): Jeder Grundtyp lässt bevorzugt SEINE Material-Art
## fallen — Karten mit den richtigen Gegnern werden gezielte Farm-Ziele. Die
## Stufe (Eisen … Sternen) bestimmt die Kartenstufe.
const ARCHETYPE_MATERIALS := {
	&"bandit": &"leder",
	&"wolf": &"leder", &"baer": &"leder", &"fledermaus": &"leder",
	&"spinne": &"leder", &"troll": &"leder", &"schattenbestie": &"leder",
	&"skelett": &"erz", &"golem": &"erz", &"mimic": &"erz",
	&"schleim": &"kristall", &"schleimstapel": &"kristall",
	&"koenigschleim": &"kristall", &"schleimgott": &"kristall",
	&"nekromant": &"kristall",
	&"kultist": &"kraut", &"geist": &"kraut",
	# Höllenschlund (2026-11-02): Peiniger » Leder, Aschekoloss » Erz.
	&"peiniger": &"leder", &"aschekoloss": &"erz",
}
const THEMED_DROP_CHANCE := 0.6  ## sonst: globale Tabelle (Kräuter & Co.)


## Material-Drop eines Gegners: meist sein Themen-Material, sonst global.
static func material_for_enemy(enemy: Combatant, rng: RandomNumberGenerator, tier := 1) -> StringName:
	if ARCHETYPE_MATERIALS.has(enemy.archetype_id) and rng.randf() < THEMED_DROP_CHANCE:
		return MaterialLibrary.roll_der_art(ARCHETYPE_MATERIALS[enemy.archetype_id], rng, tier)
	return MaterialLibrary.roll(rng, tier)


## Komplette Beute eines gewonnenen Kampfs: Gold + evtl. Items + Materialien.
## Tränke droppen bewusst NICHT — sie werden gekauft oder aus den
## Materialien gecraftet. Elite-Gegner droppen häufiger (loot_mult),
## Bosse garantiert mehrere Items.
## luck = Ø-Glück der Party: erhöht Gold (+0,4%/Punkt) und die
## Item-Drop-Chance (+0,5%/Punkt relativ) — Glücks zweiter Job neben Krit.
## Level-Abstand: schwächere Gegner geben weniger XP (−8 % je Level, min.
## 10 % — alte Karten farmen lohnt nicht), stärkere mehr (+5 % je Level,
## max. +50 % — höhere Karten wagen lohnt).
const XP_UNTER_JE_LEVEL := 0.08
const XP_UNTER_MIN := 0.1
const XP_UEBER_JE_LEVEL := 0.05
const XP_UEBER_MAX := 1.5


static func xp_level_faktor(held_level: int, gegner_level: int) -> float:
	var abstand := gegner_level - held_level
	if abstand >= 0:
		return minf(XP_UEBER_MAX, 1.0 + XP_UEBER_JE_LEVEL * abstand)
	return maxf(XP_UNTER_MIN, 1.0 + XP_UNTER_JE_LEVEL * abstand)


## Nachzügler-Bonus (Lutz 2026-10-16): Haben die Helden im Kampf
## unterschiedliche Level, bekommt der niedrigste (bzw. die gleich niedrigen
## zusammen) die HÄLFTE der Kampf-XP, der Rest teilt sich die andere Hälfte.
## So holt ein frisch eingewechselter Held schnell auf. Bank-Helden: nichts.
const NACHZUEGLER_ANTEIL := 0.5


## Anteil (0..1) der Kampf-XP für jeden Helden: {Combatant: float}.
static func xp_verteilung(helden: Array[Combatant]) -> Dictionary:
	var verteilung := {}
	if helden.is_empty():
		return verteilung
	var tiefst := helden[0].level
	var hoechst := helden[0].level
	for held in helden:
		tiefst = mini(tiefst, held.level)
		hoechst = maxi(hoechst, held.level)
	if tiefst == hoechst:
		for held in helden:
			verteilung[held] = 1.0 / helden.size()
		return verteilung
	var nachzuegler: Array[Combatant] = []
	for held in helden:
		if held.level == tiefst:
			nachzuegler.append(held)
	var rest := helden.size() - nachzuegler.size()
	# Stellen die Nachzügler die Mehrheit, würde „die Hälfte geteilt“ sie
	# SCHLECHTER stellen als gleichmäßig (Spieltest 2026-10-24: Leader +7,
	# zwei Lv-1-Helden je +4) — dann gilt die gleichmäßige Verteilung.
	var anteil := maxf(NACHZUEGLER_ANTEIL, float(nachzuegler.size()) / helden.size())
	for held in helden:
		if held in nachzuegler:
			verteilung[held] = anteil / nachzuegler.size()
		else:
			verteilung[held] = (1.0 - anteil) / rest
	return verteilung


## XP jedes Helden für diesen Sieg: Nachzügler-Verteilung × sein Level-Faktor.
## serie: Faktor der Serie (siehe xp_fuer).
static func xp_fuer_helden(enemies: Array[Combatant], is_boss: bool, run_affixes: Array,
		helden: Array[Combatant], serie := 1.0) -> Dictionary:
	var ergebnis := {}
	var verteilung := xp_verteilung(helden)
	for held in helden:
		# Niemand besiegt (alle entwischt) » keine XP; sonst mindestens 1.
		ergebnis[held] = 0 if enemies.is_empty() \
			else maxi(1, roundi(xp_fuer(enemies, is_boss, run_affixes, held.level, serie) * verteilung[held]))
	return ergebnis


## XP-Anteil EINES Helden: die Kampf-XP (mit seinem Level-Faktor) geteilt
## durch die Zahl der Helden im Kampf (Lutz: XP wird geteilt — wer einen
## Helden gezielt leveln will, setzt den Rest auf die Bank). Gefallene
## bekommen ihren Anteil trotzdem (kein Feel-Bad).
static func xp_anteil(enemies: Array[Combatant], is_boss: bool, run_affixes: Array,
		held_level: int, helden: int) -> int:
	return maxi(1, roundi(float(xp_fuer(enemies, is_boss, run_affixes, held_level)) / maxi(1, helden)))


## Kampf-XP über diese Gegner (VOR der Teilung): leicht überproportional mit
## dem Gegnerlevel, × xp_mult (Metallschleim), Bosskampf ×3 und der Boss selbst
## × boss_xp_faktor, Kartenaffix „uralt“ ×1.25. held_level ≥ 0: mit Level-Faktor für diesen Helden. serie: Faktor
## der Serie des Laufs (DungeonGenerator.serien_faktor), 1.0 = ohne.
static func xp_fuer(enemies: Array[Combatant], is_boss: bool, run_affixes: Array,
		held_level := -1, serie := 1.0) -> int:
	var xp := 0
	for foe in enemies:
		if foe.is_summon:
			continue
		var faktor := 1.0 if held_level < 0 else xp_level_faktor(held_level, foe.level)
		if not is_boss:
			faktor *= DungeonGenerator.beute_faktor(foe.level)
		elif _ist_boss_koerper(foe):
			faktor *= boss_xp_faktor(foe.level)
		xp += roundi(_xp_grundwert(foe.level) * foe.xp_mult * faktor)
	if is_boss:
		xp *= 3
	if &"uralt" in run_affixes:
		xp = roundi(xp * 1.25)
	if serie != 1.0:
		xp = roundi(xp * serie)
	return xp


## legacy: Bosskampf auf einer legendären Karte (öfter Boss-Beute).
## serie: Faktor der Serie des Laufs (DungeonGenerator.serien_faktor). Er wirkt
## wie ein Beutefaktor des Gegners auf Gold, Item- und Material-Chance. Die
## festen Boss-Zugaben (Mindestzahl Items, Boss-Materialien, Rune, Boss-Affix)
## bleiben unberührt; mit 1.0 ist die Würfelfolge dieselbe wie ohne Serie.
## gross: großer Boss (Gold: BOSS_KAEMPFE_GROSS, Funde: boss_mindestens). "items" ist
## ungekürzt, "deckel" nennt, wie viele davon als Gegenstand bleiben (funde_deckeln,
## je Empfänger).
static func roll_battle_loot(enemies: Array[Combatant], tier: int, is_boss: bool,
		rng: RandomNumberGenerator, luck := 0, legacy := false, serie := 1.0,
		gross := false) -> Dictionary:
	var gold := 0
	var boss_gold := 0
	var items: Array[ItemInstance] = []
	var material_ids: Array[StringName] = []
	var drop_mult := 1.0 + luck * 0.005
	# Weniger, dafür lohnendere Gegner (DungeonGenerator.beute_faktor) —
	# Chancen über 100 % geben mehrere Drops.
	var dichte := 1.0 if is_boss else DungeonGenerator.beute_faktor(tier)
	for enemy in enemies:
		var beute_mult := enemy.loot_mult * serie
		if is_boss and _ist_boss_koerper(enemy):
			boss_gold += roundi(gold_for_kill(tier, beute_mult / enemy.beute_grund, rng)
				* boss_gold_faktor(tier, gross, enemy.beute_grund))
		else:
			gold += roundi(gold_for_kill(tier, beute_mult, rng) * dichte)
		var item_chance := ITEM_DROP_CHANCE * beute_mult * drop_mult * dichte
		while item_chance > 0.0:
			if rng.randf() < item_chance:
				items.append(roll_item(tier, rng))
			item_chance -= 1.0
		var material_chance := MATERIAL_DROP_CHANCE * beute_mult * dichte
		while material_chance > 0.0:
			if rng.randf() < material_chance:
				material_ids.append(material_for_enemy(enemy, rng, tier))
			material_chance -= 1.0
	var glueck := 1.0 + luck * 0.004
	gold = roundi(gold * glueck)
	if is_boss:
		while items.size() < BOSS_ITEM_COUNT:
			items.append(roll_item(tier, rng))
		material_ids.append(MaterialLibrary.roll(rng, tier, true))
		material_ids.append(MaterialLibrary.roll(rng, tier, true))
		# Selten: eine Rune, die beim Schmieden eine Mindest-Rarität garantiert.
		var rune := MaterialLibrary.roll_rune(rng)
		if rune != &"":
			material_ids.append(rune)
		gold = gold * BOSS_BEGLEITER_GOLD + roundi(boss_gold * glueck)
		boss_mindestens(items, gross, rng)
		# Boss-Beute: Chance auf einen Boss-Affix je Item (BossBeute).
		BossBeute.beute_wuerfeln(items, BossBeute.boss_von(enemies), rng,
			BossBeute.CHANCE_LEGACY if legacy else BossBeute.CHANCE)
	return {"gold": gold, "items": items, "materials": material_ids,
		"deckel": fund_deckel(enemies, is_boss)}


## Boss-Beute: alles mindestens Magisch, eines mindestens Selten — beim großen
## Boss eines mindestens Episch. Angehobene Teile würfeln ihre Affixe neu.
static func boss_mindestens(items: Array[ItemInstance], gross: bool,
		rng: RandomNumberGenerator) -> void:
	if items.is_empty():
		return
	var bestes := items[0]
	for item in items:
		_anheben(item, Enums.Rarity.MAGIC, rng)
		if item.rarity > bestes.rarity:
			bestes = item
	_anheben(bestes, Enums.Rarity.EPIC if gross else Enums.Rarity.RARE, rng)


## Ein seltenes Teil mit sicherem Wandel-Affix, das einer der Helden gleich
## gebrauchen kann (GameState: erster Sieg über die Blinde Ahnin). Der Wandel wirkt
## mit seinen jetzigen Skills (Wandel.nutzbar); die Basis trägt er schon, oder es
## ist Schmuck. Stufe wie die übrige Beute (`stufe`), aber nicht unter der des
## Helden. Die Mindeststufe des Wandels (ItemLibrary.WANDEL_AFFIXE) gilt nur hier
## nicht; der zweite Affix fällt wie bei jedem Fund.
static func wandel_teil(stufe: int, helden: Array[Combatant], rng: RandomNumberGenerator) -> ItemInstance:
	var held: Combatant = helden[rng.randi_range(0, helden.size() - 1)] if not helden.is_empty() else null
	# Erst der Wandel, dann die Basis: Bedachtheit passt auf die meisten Plätze und
	# käme sonst fast immer.
	var wandel: Array[Affix] = []
	for affix in ItemLibrary.wandel_affixes_for_tier(_JEDE_STUFE):
		if Wandel.nutzbar(held, affix):
			wandel.append(affix)
	var affix: Affix = wandel[rng.randi_range(0, wandel.size() - 1)]
	var basen := _basen_fuer(held, [affix])
	var item := ItemInstance.new()
	item.base = basen[rng.randi_range(0, basen.size() - 1)]
	item.rarity = Enums.Rarity.RARE
	item.item_level = maxi(stufe, held.level if held != null else 1)
	item.affixes.append(affix)
	item.affix_rolls.append(snappedf(rng.randf_range(AFFIX_ROLL_MIN, AFFIX_ROLL_MAX), 0.01)
		if affix.rollt() else 1.0)
	apply_random_affixes(item, rng)
	return item

const _JEDE_STUFE := 1 << 30


## Basen, mit denen dieser Held gleich etwas anfangen kann: Schmuck und was er schon
## trägt, soweit einer der Affixe auf den Platz passt.
static func _basen_fuer(held: Combatant, affixe: Array[Affix]) -> Array[ItemBase]:
	var basen: Array[ItemBase] = [ItemLibrary.get_base(&"ring"), ItemLibrary.get_base(&"amulett")]
	if held == null:
		return basen
	for slot in held.equipment:
		var getragen: ItemInstance = held.equipment[slot]
		var basis := ItemLibrary.get_base(getragen.base.id) if getragen != null else null
		if basis != null and basis not in basen and affixe.any(func(affix: Affix) -> bool:
				return affix.allowed_slots.is_empty() or basis.slot in affix.allowed_slots):
			basen.append(basis)
	return basen


## Ein seltenes Teil mit sicherem Boss-Affix aus dem Pool dieses Bosses, auf einer
## Basis, die einer der Helden gebrauchen kann (BossWahl). Item-Level und die zwei
## übrigen Affixe wie bei der Beute eines Bosses dieser Stufe.
static func boss_teil(stufe: int, boss_id: StringName, helden: Array[Combatant],
		rng: RandomNumberGenerator) -> ItemInstance:
	var held: Combatant = helden[rng.randi_range(0, helden.size() - 1)] if not helden.is_empty() else null
	var basen := _basen_fuer(held, ItemLibrary.boss_affixe(BossBeute.pool_boss(boss_id)))
	var item := ItemInstance.new()
	item.base = basen[rng.randi_range(0, basen.size() - 1)]
	item.rarity = Enums.Rarity.RARE
	item.item_level = stufe
	apply_random_affixes(item, rng)
	BossBeute.boss_affix_hinzufuegen(item, boss_id, rng)
	return item


static func _anheben(item: ItemInstance, rarity: Enums.Rarity, rng: RandomNumberGenerator) -> void:
	if item.rarity >= rarity:
		return
	item.rarity = rarity
	item.affixes.clear()
	item.affix_rolls.clear()
	apply_random_affixes(item, rng)


## So viele Teile bleiben nach diesem Kampf höchstens Gegenstände.
static func fund_deckel(enemies: Array[Combatant], is_boss: bool) -> int:
	if is_boss:
		return FUND_DECKEL_STARK
	for foe in enemies:
		if bool(foe.get_meta(&"gulden", false)) or String(foe.get_meta(&"rang", "")) == "champion":
			return FUND_DECKEL_STARK
	return FUND_DECKEL


## Kürzt die Kampfbeute auf den Deckel. verkauft (Callable(item) -> bool) nennt,
## was der Auto-Verkauf des Empfängers ohnehin nimmt: das bleibt in der Liste und
## zählt nicht. Boss-Affixe, Regelbrecher und was geschuetzt (Callable(item) ->
## bool, die Behalten-Regel des Filters) nennt, werden nie umgewandelt (sie
## belegen die Plätze zuerst); übriges Graues ab GRAU_ALS_GOLD_AB wird Gold; vom
## Rest bleiben die seltensten. Das seltenste Teil bleibt immer (Boss-Zusage),
## auch wenn die geschützten schon alle Plätze belegen. Liefert {"items": die
## bleibenden in Würfelfolge, "gold": Verkaufswert der übrigen, "anzahl": ihre Zahl}.
static func funde_deckeln(items: Array[ItemInstance], deckel: int,
		verkauft := Callable(), geschuetzt := Callable()) -> Dictionary:
	var bleibt := {}  ## Stelle » true
	var kandidaten: Array[int] = []
	var belegt := 0
	var geschuetzt_beste := -1  ## höchste Seltenheit der geschützten Teile
	for i in items.size():
		var item := items[i]
		if verkauft.is_valid() and verkauft.call(item):
			bleibt[i] = true
		elif BeuteFilter.ist_besonders(item) or (geschuetzt.is_valid() and geschuetzt.call(item)):
			bleibt[i] = true
			belegt += 1
			geschuetzt_beste = maxi(geschuetzt_beste, item.rarity)
		elif item.rarity != Enums.Rarity.COMMON or item.item_level < GRAU_ALS_GOLD_AB:
			kandidaten.append(i)
	# Seltenste zuerst, bei Gleichstand die früher gewürfelte (sort_custom ist
	# nicht stabil, darum die Stelle als zweiter Schlüssel).
	kandidaten.sort_custom(func(a: int, b: int) -> bool:
		if items[a].rarity != items[b].rarity:
			return items[a].rarity > items[b].rarity
		return a < b)
	for i in mini(kandidaten.size(), maxi(0, deckel - belegt)):
		bleibt[kandidaten[i]] = true
	if belegt >= deckel and not kandidaten.is_empty() \
			and items[kandidaten[0]].rarity > geschuetzt_beste:
		bleibt[kandidaten[0]] = true
	var behalten: Array[ItemInstance] = []
	var gold := 0
	for i in items.size():
		if bleibt.has(i):
			behalten.append(items[i])
		else:
			gold += sell_price(items[i])
	return {"items": behalten, "gold": gold, "anzahl": items.size() - behalten.size()}
