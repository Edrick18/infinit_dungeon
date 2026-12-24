class_name ItemInstance
extends Resource
## Ein konkret gedropptes/generiertes Item: Basis-Item + zufällige Affixe.
## Das ist, was im Inventar liegt und ausgerüstet wird.

@export var base: ItemBase
@export var affixes: Array[Affix] = []
## Pro Affix gewürfelte Qualität (1,0–1,6): derselbe Affix fällt mal schwach,
## mal stark aus — "+3 Schaden" wird so zu "+3 bis +5". Parallel zu affixes.
@export var affix_rolls: Array[float] = []
@export var rarity: Enums.Rarity = Enums.Rarity.COMMON
@export var item_level: int = 1  ## Kartenstufe, auf der das Item gedroppt ist
## Affixe aus dem Spielstand, die dieses Spiel nicht kennt (andere
## Spielversion): {"stelle", "id", "roll"}. Sie wirken nicht; to_dict()
## schreibt sie an ihrer alten Stelle zurück, solange die bekannten Affixe
## dieselben sind wie beim Laden (_affix_ids_geladen) — würfelt die Schmiede
## neu, gelten nur die neuen.
var unbekannte_affixe: Array[Dictionary] = []
var _affix_ids_geladen: Array = []
## Affix, den die Schmiede mit Splittern gezielt gesetzt hat (&"" = keiner).
## Höchstens einer je Item; das Neuwürfeln lässt ihn stehen. Gespeichert nur,
## wenn gesetzt (Smith.affix_setzen).
var gezielt_id: StringName = &""
## Selbst Geschmiedetes, Gekauftes und Medaillen-Tausch: kein Fund, es gibt
## beim Zerlegen keine Splitter. Gespeichert nur bei true.
var gemacht := false
## Nachschmieden (Smith.heben): Zahl der gezählten Hebungen dieses Teils (macht die nächste
## teurer; ein weiter Sprung zählt mehrere) und sein Item-Level davor (0 = nie gehoben, siehe ursprungs_level).
## Gespeichert nur, wenn gehoben.
var hebungen := 0
var herkunft_level := 0
## Großer Boss (GrosseBosse), aus dessen Essenz der Boss-Affix geprägt wurde
## (Smith.praegen): Er steht dann im Namen statt des Grundtyps. &"" = kein geprägter
## Affix. Gespeichert nur, wenn gesetzt.
var essenz: StringName = &""


## Item-Level, auf dem das Teil gefunden oder gemacht wurde (Stufe seiner Splitter).
func ursprungs_level() -> int:
	return herkunft_level if herkunft_level > 0 else item_level


## Qualitäts-Roll eines Affixes (1,0 wenn keiner gespeichert — alte Saves).
func affix_roll(index: int) -> float:
	return affix_rolls[index] if index < affix_rolls.size() else 1.0


## Effektiver Wert eines Affix-Grundwerts nach dem Qualitäts-Roll.
func affix_value(index: int, base_value: int) -> int:
	if base_value == 0:
		return 0
	return roundi(base_value * affix_roll(index))


## Angezeigter Wert eines Affixes (Affix.grundwert × Qualitäts-Roll, feste
## Kampfwerte zusätzlich × Item-Level-Faktor wie in den Gesamtwerten).
func affix_wert(index: int) -> int:
	var affix := affixes[index]
	var wert := affix_value(index, affix.grundwert())
	return roundi(wert * _level_mult()) if affix.skaliert_mit_level() else wert


## Mögliche Spanne dieses Affixes auf diesem Item: [Wert bei Roll-Minimum,
## Wert bei Roll-Maximum] — dieselbe Rundung und Level-Skalierung wie
## affix_wert(). Ohne Qualitäts-Roll (Regelbrecher, „+1 Runde“): fester Wert.
func affix_spanne(index: int) -> Vector2:
	var affix := affixes[index]
	if not affix.rollt():
		var fest := float(affix_wert(index))
		return Vector2(fest, fest)
	var spanne := LootGenerator.wert_spanne(affix.grundwert())
	if affix.skaliert_mit_level():
		var faktor := _level_mult()
		spanne = Vector2(roundi(spanne.x * faktor), roundi(spanne.y * faktor))
	return spanne


## Güte des Wurfs: 0 = schwächster, 1 = bester möglicher Wert
## ((Roll − Minimum) ÷ (Maximum − Minimum)); fehlender Roll (alte Saves) = 1,0.
func affix_guete(index: int) -> float:
	return clampf((affix_roll(index) - LootGenerator.AFFIX_ROLL_MIN)
		/ (LootGenerator.AFFIX_ROLL_MAX - LootGenerator.AFFIX_ROLL_MIN), 0.0, 1.0)


## Summe der Prozent-Affixe einer Art (Affix.prozent_art) auf diesem Item.
func get_prozent(art: StringName) -> int:
	var total := 0
	for i in affixes.size():
		if affixes[i].prozent_art == art:
			total += affix_value(i, affixes[i].prozent_wert)
	return total


## Genus der Basis-Items (fehlt = Neutrum): Präfixe sind in der Neutrum-Form
## hinterlegt („Flammendes“) und werden ohne Artikel stark dekliniert —
## „Flammender Heiligstab“, „Grausame Panzerstiefel“, „Robuste Axt“.
const GENUS := {
	&"dolch": "m", &"knueppel": "m", &"kriegshammer": "m", &"bogen": "m",
	&"offensivstab": "m", &"heiligstab": "m", &"schild": "m", &"turmschild": "m",
	&"kristallfokus": "m", &"koecher": "m", &"helm_leicht": "m", &"helm_schwer": "m",
	&"ring": "m",
	&"axt": "f", &"zweihandaxt": "f", &"armbrust": "f", &"ruestung_leicht": "f",
	&"ruestung_mittel": "f", &"ruestung_schwer": "f", &"robe_schaden": "f",
	&"robe_heil": "f", &"robe_kampf": "f",
	&"handschuhe_leicht": "pl", &"handschuhe_schwer": "pl",
	&"stiefel_leicht": "pl", &"stiefel_schwer": "pl",
}
const ENDUNG := {"m": "er", "f": "e", "n": "es", "pl": "e"}


## Präfix passend zum Genus des Basis-Items (nur Deutsch).
static func praefix_fuer(name_part: String, basis: ItemBase) -> String:
	if Loc.language != "de" or not name_part.ends_with("es"):
		return name_part
	var genus: String = GENUS.get(basis.id, "n")
	return name_part.left(name_part.length() - 2) + ENDUNG[genus]


## Basisname in der aktuellen Sprache: Namen werden beim Bibliotheks-Aufbau
## gebacken — ein vor dem Sprachwechsel erzeugtes Item hält noch die alte
## Basis, darum über die ID neu nachschlagen (gespeichert werden nur IDs).
func basis_name() -> String:
	var aktuell := ItemLibrary.get_base(base.id)
	return aktuell.display_name if aktuell != null else base.display_name


## Namensteil eines Affixes in der aktuellen Sprache (wie basis_name()).
static func affix_name(affix: Affix) -> String:
	var aktuell := ItemLibrary.get_affix(affix.id)
	return aktuell.name_part if aktuell != null else affix.name_part


## Namensteil des Boss-Affixes dieses Teils: aus einer Essenz der große Boss („der
## Blinden Ahnin“), sonst der Grundtyp aus der Bibliothek („der Kristallkönigin“).
func boss_affix_name(affix: Affix) -> String:
	return GrosseBosse.wessen(essenz) if GrosseBosse.gibt_es(essenz) else affix_name(affix)


## "Flammendes Kurzschwert des Sturms" — Prefix + Basisname + Suffix.
func get_display_name() -> String:
	var prefix := ""
	var suffix := ""
	# Boss-Beute trägt den Boss im Namen („… des Schleimgotts“), auch wenn
	# ein normaler Suffix davor steht.
	for affix in affixes:
		if affix.boss_id != &"":
			suffix = " " + boss_affix_name(affix)
			break
	for affix in affixes:
		if affix.is_prefix and prefix.is_empty():
			prefix = praefix_fuer(affix_name(affix), base) + " "
		elif not affix.is_prefix and suffix.is_empty():
			suffix = " " + affix_name(affix)
	var kern := basis_name()
	# Zweites Adjektiv klein: „Flinke schwere Rüstung“, „Robuster leichter Helm“.
	if not prefix.is_empty() and Loc.language == "de" and kern.contains(" "):
		kern = kern.left(1).to_lower() + kern.substr(1)
	return prefix + kern + suffix


## Kampfwerte wachsen mit dem Item-Level (= Kartenstufe des Drops):
## Da es kein Level-/Karten-Cap gibt, muss auch Gear endlos skalieren —
## ein Tier-12-Schwert schlägt ein Tier-1-Schwert deutlich. Seit dem
## Ein-Basis-Katalog trägt allein diese Skalierung das Gear-Wachstum.
const LEVEL_SCALE := 0.13


func _level_mult() -> float:
	# Linear (Feinschliff zwischen Nachbarstufen) × exponentiell (Scaling:
	# dieselbe Kurve wie Gegner und Gold — die Welt wächst im Gleichschritt).
	return (1.0 + LEVEL_SCALE * (item_level - 1)) * Scaling.factor(item_level)


func get_total_damage() -> int:
	var total := base.base_damage
	for i in affixes.size():
		total += affix_value(i, affixes[i].bonus_damage)
	return roundi(total * _level_mult())


## Zauberkraft skaliert genauso endlos wie Waffenschaden — sonst fallen
## Caster auf hohen Kartenstufen hinter Waffenträger zurück.
func get_total_spell_damage() -> int:
	var total := base.spell_damage
	for i in affixes.size():
		total += affix_value(i, affixes[i].bonus_spell_damage)
	if total == 0:
		return 0
	return roundi(total * _level_mult())


func get_total_armor() -> int:
	var total := base.base_armor
	for i in affixes.size():
		total += affix_value(i, affixes[i].bonus_armor)
	return roundi(total * _level_mult())


## Element-Rider dieser Waffe: Element » Zusatzschaden pro Waffennutzungs-Treffer.
func get_element_riders() -> Dictionary:
	var riders := {}
	for i in affixes.size():
		var affix := affixes[i]
		if affix.element_damage > 0 and affix.element != Enums.Element.NONE:
			riders[affix.element] = riders.get(affix.element, 0) \
				+ roundi(affix_value(i, affix.element_damage) * _level_mult())
	return riders


## Resistenz gegen ein Element in PROZENT (Affixe mit element == NONE zählen
## gegen alle Elemente) — bleibt auf jeder Stufe gleich viel wert.
func get_element_resist(element: Enums.Element) -> int:
	var total := 0
	for i in affixes.size():
		var affix := affixes[i]
		if affix.element_resist > 0 \
				and (affix.element == element or affix.element == Enums.Element.NONE):
			total += affix_value(i, affix.element_resist)
	return total


## MP-Kosten-Ersparnis in PROZENT.
func get_mp_cost_reduction() -> int:
	var total := 0
	for i in affixes.size():
		total += affix_value(i, affixes[i].mp_cost_reduction)
	return total


## Summe aller Attribut-Boni (Basis-Item + Affixe, Affixe mit Qualitäts-Roll).
func get_total_stat_bonus() -> StatBlock:
	var total := StatBlock.new()
	if base.stat_bonus != null:
		if base.stat_skaliert:
			var faktor := 1.0 + LEVEL_SCALE * (item_level - 1)
			for stat in StatBlock.STAT_NAMES:
				total.set(stat, total.get(stat) + roundi(base.stat_bonus.get(stat) * faktor))
		else:
			total.add(base.stat_bonus)
	for i in affixes.size():
		var bonus: StatBlock = affixes[i].stat_bonus
		if bonus != null:
			for stat in StatBlock.STAT_NAMES:
				total.set(stat, total.get(stat) + affix_value(i, bonus.get(stat)))
	return total


## Basis-Item und Affixe sind kanonische, geteilte Objekte aus der
## ItemLibrary — für den Spielstand reicht es, ihre IDs zu speichern.
func to_dict() -> Dictionary:
	var affix_ids: Array = []
	for affix in affixes:
		affix_ids.append(String(affix.id))
	var rolls: Array = []
	for i in affixes.size():
		rolls.append(affix_roll(i))
	if not unbekannte_affixe.is_empty() and affix_ids == _affix_ids_geladen:
		for roh in unbekannte_affixe:
			var stelle := mini(int(roh["stelle"]), affix_ids.size())
			affix_ids.insert(stelle, roh["id"])
			rolls.insert(stelle, roh["roll"])
	var daten := {
		"base_id": String(base.id),
		"affix_ids": affix_ids,
		"affix_rolls": rolls,
		"rarity": rarity,
		"item_level": item_level,
	}
	# Nur wenn gesetzt: Teile ohne Schmiede-Spuren behalten das alte Format.
	if gezielt_id != &"":
		daten["gezielt"] = String(gezielt_id)
	if gemacht:
		daten["gemacht"] = true
	if hebungen > 0:
		daten["hebungen"] = hebungen
		daten["herkunft"] = ursprungs_level()
	if essenz != &"":
		daten["essenz"] = String(essenz)
	return daten


## Kennt dieses Spiel das Basis-Item eines gespeicherten Gegenstands?
static func ist_bekannt(data: Dictionary) -> bool:
	return ItemLibrary.get_base(_id_lesen(data.get("base_id"))) != null


## Eine ID aus einem Spielstand oder dem Netz; was kein Text ist: &"".
static func _id_lesen(wert: Variant) -> StringName:
	return StringName(wert) if wert is String or wert is StringName else &""


## Eine Zahl aus einem Spielstand oder dem Netz; was keine ist: `sonst`.
static func _zahl_lesen(wert: Variant, sonst: float) -> float:
	return float(wert) if (wert is int or wert is float) and is_finite(float(wert)) else sonst


## null, falls das Basis-Item nicht (mehr) existiert (Stand aus einer anderen
## Version). GameState führt solche Rohdaten als unbekannte_items weiter.
## Felder mit falschem Typ brechen das Laden nicht ab: Affixe ohne lesbare ID fehlen,
## Güte wird zum Basiswert, das Level 1, die Seltenheit Gewöhnlich.
static func from_dict(data: Dictionary) -> ItemInstance:
	var base := ItemLibrary.get_base(_id_lesen(data.get("base_id")))
	if base == null:
		return null
	var item := ItemInstance.new()
	item.base = base
	var rolls_roh: Variant = data.get("affix_rolls")
	var rolls: Array = rolls_roh if rolls_roh is Array else []
	var ids_roh: Variant = data.get("affix_ids")
	var ids: Array = ids_roh if ids_roh is Array else []
	for index in ids.size():
		var id := _id_lesen(ids[index])
		if id == &"":
			continue
		var affix := ItemLibrary.get_affix(id)
		# Roll gehört zum Affix gleicher Position; alte Saves: Basiswert.
		var roll := _zahl_lesen(rolls[index], 1.0) if index < rolls.size() else 1.0
		if affix != null:
			item.affixes.append(affix)
			item.affix_rolls.append(roll)
			item._affix_ids_geladen.append(String(affix.id))
		else:
			item.unbekannte_affixe.append({"stelle": index, "id": String(id), "roll": roll})
	item.rarity = clampi(int(_zahl_lesen(data.get("rarity"), Enums.Rarity.COMMON)),
		Enums.Rarity.COMMON, Enums.Rarity.LEGENDARY) as Enums.Rarity
	item.item_level = maxi(1, int(_zahl_lesen(data.get("item_level"), 1.0)))
	var gezielt: Variant = data.get("gezielt", "")
	item.gezielt_id = StringName(gezielt) if gezielt is String else &""
	var gemacht: Variant = data.get("gemacht", false)
	item.gemacht = gemacht is bool and gemacht
	var hebungen: Variant = data.get("hebungen", 0)
	if (hebungen is int or hebungen is float) and int(hebungen) > 0:
		item.hebungen = int(hebungen)
		# Unlesbares Ursprungs-Level: das niedrigste, nie das gehobene.
		var herkunft: Variant = data.get("herkunft", 1)
		item.herkunft_level = clampi(int(herkunft) if herkunft is int or herkunft is float else 1,
			1, maxi(1, item.item_level))
	# Die Essenz gilt nur, solange das Teil den Boss-Affix dieses Bosses trägt.
	var essenz: Variant = data.get("essenz", "")
	if essenz is String and GrosseBosse.gibt_es(StringName(essenz)):
		var grundtyp := GrosseBosse.grundtyp(StringName(essenz))
		for affix in item.affixes:
			if affix.boss_id == grundtyp:
				item.essenz = StringName(essenz)
	return item
