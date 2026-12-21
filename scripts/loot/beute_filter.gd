class_name BeuteFilter
extends RefCounted
## Auto-Verkauf von Beute (Lutz 2026-12-18: Filter für Seltenheit, Arten, Werte —
## alles einstellbar). Ein Teil wird verkauft, wenn ALLE Bedingungen stimmen:
##  • seine Seltenheit ist angehakt (nichts angehakt: es wird nie etwas verkauft),
##  • seine Art ist angehakt (Waffengattung, Schild, Nebenhand, Rüstungsplatz …),
##  • seine Stufe liegt mindestens N Stufen unter dem schwächsten aktiven Helden
##    (N = 0: egal),
##  • es trägt keinen der Werte aus der Behalten-Liste (Stärke, Schaden, Rüstung …),
##  • es ist nicht besonders (Boss-Effekt, Regelbrecher, Wandel), solange „behalten“ an ist.
## „an“ schaltet nur den Verkauf beim Aufnehmen der Beute; „Jetzt verkaufen“ im
## Inventar wendet dieselben Regeln auch bei „aus“ an. Standard: aus, keine
## Seltenheit angehakt — erst der Spieler stellt etwas ein.
## Der Filter ist reine Logik (keine Autoloads, keine Oberfläche); gespeichert wird
## er in Settings, bedient im BeuteFilterFenster.

## Arten eines Teils, in der Reihenfolge des Fensters.
const ARTEN: Array[StringName] = [
	&"schwert", &"dolch", &"axt", &"stumpf", &"bogen", &"armbrust",
	&"offensivstab", &"heiligstab", &"waffe_sonst",
	&"schild", &"nebenhand", &"helm", &"koerper", &"handschuhe", &"stiefel",
	&"ring", &"halskette",
]

## Werte, die ein Teil tragen kann (Behalten-Liste), in der Reihenfolge des Fensters.
const WERTE: Array[StringName] = [
	&"strength", &"intelligence", &"vitality", &"spirit", &"agility", &"luck",
	&"schaden", &"ruestung", &"zauberkraft", &"element_schaden", &"resistenz", &"mp_ersparnis",
]

## Stufen-Grenze: 0 = egal, sonst „mindestens N Stufen unter dem schwächsten Helden“.
const STUFEN: Array[int] = [0, 1, 3, 5, 10]

static func standard() -> Dictionary:
	var arten: Array = []
	for art in ARTEN:
		arten.append(String(art))
	return {"an": false, "seltenheit": [], "arten": arten, "stufe": 0, "werte": [],
		"besonderes": true}


## Macht aus einem beliebigen Wert (Datei, Test) einen gültigen Filter: unbekannte
## Einträge fallen weg, fehlende Teile bekommen den Standard.
static func normalisieren(roh: Variant) -> Dictionary:
	var filter := standard()
	if not roh is Dictionary:
		return filter
	var daten: Dictionary = roh
	filter["an"] = _wahrheit(daten.get("an"), false)
	filter["besonderes"] = _wahrheit(daten.get("besonderes"), true)
	var stufe: Variant = daten.get("stufe")
	if (stufe is int or stufe is float) and STUFEN.has(int(stufe)):
		filter["stufe"] = int(stufe)
	var seltenheit: Variant = daten.get("seltenheit")
	if seltenheit is Array:
		var gueltig: Array = []
		for eintrag in seltenheit:
			if (eintrag is int or eintrag is float) and int(eintrag) >= 0 \
					and int(eintrag) < Enums.Rarity.size() and not gueltig.has(int(eintrag)):
				gueltig.append(int(eintrag))
		gueltig.sort()
		filter["seltenheit"] = gueltig
	if daten.has("arten"):
		filter["arten"] = _namen_auswahl(daten["arten"], ARTEN)
	filter["werte"] = _namen_auswahl(daten.get("werte"), WERTE)
	return filter


## Verkauft der Filter dieses Teil? `schwaechste_stufe` ist die Stufe des
## schwächsten aktiven Helden (für die Stufen-Grenze).
static func trifft(item: ItemInstance, filter: Dictionary, schwaechste_stufe: int) -> bool:
	if item == null or item.base == null:
		return false
	if not (filter["seltenheit"] as Array).has(int(item.rarity)):
		return false
	if not (filter["arten"] as Array).has(String(art_von(item))):
		return false
	var abstand := int(filter["stufe"])
	if abstand > 0 and item.item_level > schwaechste_stufe - abstand:
		return false
	if bool(filter["besonderes"]) and ist_besonders(item):
		return false
	var behalten: Array = filter["werte"]
	if not behalten.is_empty():
		for wert in werte_von(item):
			if behalten.has(String(wert)):
				return false
	return true


## Schützt eine Behalten-Regel des eingeschalteten Filters dieses Teil, weil es
## einen Wert aus der Behalten-Liste trägt? (Besondere Teile: ist_besonders.)
static func behaelt(item: ItemInstance, filter: Dictionary) -> bool:
	if not bool(filter["an"]):
		return false
	var behalten: Array = filter["werte"]
	for wert in werte_von(item):
		if behalten.has(String(wert)):
			return true
	return false


## Art eines Teils (Schlüssel aus ARTEN).
static func art_von(item: ItemInstance) -> StringName:
	var familie := item.base.family
	match item.base.slot:
		Enums.EquipSlot.WEAPON:
			return familie if ARTEN.has(familie) and familie != &"schild" else &"waffe_sonst"
		Enums.EquipSlot.OFF_HAND:
			return &"schild" if familie == &"schild" else &"nebenhand"
		Enums.EquipSlot.HELMET:
			return &"helm"
		Enums.EquipSlot.ARMOR:
			return &"koerper"
		Enums.EquipSlot.GLOVES:
			return &"handschuhe"
		Enums.EquipSlot.BOOTS:
			return &"stiefel"
		Enums.EquipSlot.RING_1, Enums.EquipSlot.RING_2:
			return &"ring"
		Enums.EquipSlot.AMULET:
			return &"halskette"
	return &"waffe_sonst"


## Werte, die das Teil trägt: Attribute (auch aus dem Grundwert von Schmuck) und
## die Wirkungen seiner Affixe (Schaden, Rüstung, Zauberkraft, Elemente, MP).
## Prozent-Affixe zählen zu ihrer Art (Rüstung, Schaden, Zauberkraft, Attribut).
static func werte_von(item: ItemInstance) -> Array[StringName]:
	var gefunden: Array[StringName] = []
	if item.base.stat_bonus != null:
		_attribute(item.base.stat_bonus, gefunden)
	for affix in item.affixes:
		if affix.stat_bonus != null:
			_attribute(affix.stat_bonus, gefunden)
		if affix.bonus_damage > 0:
			_merken(gefunden, &"schaden")
		if affix.bonus_armor > 0:
			_merken(gefunden, &"ruestung")
		if affix.bonus_spell_damage > 0:
			_merken(gefunden, &"zauberkraft")
		if affix.element_damage > 0:
			_merken(gefunden, &"element_schaden")
		if affix.element_resist > 0:
			_merken(gefunden, &"resistenz")
		if affix.mp_cost_reduction > 0:
			_merken(gefunden, &"mp_ersparnis")
		if affix.prozent_art != &"" and WERTE.has(affix.prozent_art):
			_merken(gefunden, affix.prozent_art)
	return gefunden


## Besondere Teile: ein Affix mit Boss-Effekt, Regelbruch oder Wandel.
static func ist_besonders(item: ItemInstance) -> bool:
	for affix in item.affixes:
		if affix.regelbruch != &"" or affix.boss_id != &"" or affix.boss_effekt != &"" \
				or affix.ist_wandel():
			return true
	return false


static func _attribute(block: StatBlock, gefunden: Array[StringName]) -> void:
	for stat in StatBlock.STAT_NAMES:
		if int(block.get(stat)) != 0:
			_merken(gefunden, stat)


static func _merken(liste: Array[StringName], wert: StringName) -> void:
	if not liste.has(wert):
		liste.append(wert)


static func _wahrheit(wert: Variant, standard_wert: bool) -> bool:
	return bool(wert) if wert is bool or wert is int or wert is float else standard_wert


## Nur Namen aus `erlaubt`, in deren Reihenfolge, ohne Doppelte (als Strings).
static func _namen_auswahl(roh: Variant, erlaubt: Array[StringName]) -> Array:
	var ergebnis: Array = []
	if not roh is Array:
		return ergebnis
	for name in erlaubt:
		if (roh as Array).has(String(name)) or (roh as Array).has(name):
			ergebnis.append(String(name))
	return ergebnis
