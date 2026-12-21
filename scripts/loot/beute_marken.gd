class_name BeuteMarken
extends RefCounted
## Marken an frischen Funden, nur bei eindeutigen Fällen:
##  • „Neu“: Basis, Boss-Affix, Regelbrecher oder Wandel noch nie gefunden
##    (GameState.funde).
##  • „Besser für X“: gleiche Basis wie das Getragene, kein Wert und keine
##    Eigenschaft kleiner, mindestens eine größer, gleiche Wandel-Affixe (ein
##    Wandel zählt nicht in der Wertung; wer einen anderen trägt, ist nie
##    „besser“). Ein freier Platz zählt nur bei Rüstung und Schmuck.
## Reine Logik (keine Autoloads, keine Oberfläche).

## Von GameState beim Aufnehmen an ein erstmals gefundenes Teil gehängt.
const META_NEU := &"neu_gefunden"

## Basis-Plätze, bei denen ein freier Platz schon „besser“ ist.
const _LEER_ZAEHLT: Array[Enums.EquipSlot] = [Enums.EquipSlot.HELMET, Enums.EquipSlot.ARMOR,
	Enums.EquipSlot.GLOVES, Enums.EquipSlot.BOOTS, Enums.EquipSlot.RING_1, Enums.EquipSlot.AMULET]


## Schlüssel, unter denen ein Teil als gefunden gilt.
static func schluessel(item: ItemInstance) -> Array[String]:
	var result: Array[String] = ["basis:%s" % item.base.id]
	for affix in item.affixes:
		if affix.boss_id != &"" or affix.regelbruch != &"" or affix.ist_wandel():
			result.append("affix:%s" % affix.id)
	return result


static func ist_neu(item: ItemInstance, gefunden: Dictionary) -> bool:
	for s in schluessel(item):
		if not gefunden.has(s):
			return true
	return false


## Alles, was ein Teil gibt: Schlüssel » Stärke. Kein Eintrag ist ein Nachteil.
static func _profil(item: ItemInstance) -> Dictionary:
	var profil := {
		"schaden": item.get_total_damage(), "zauber": item.get_total_spell_damage(),
		"ruestung": item.get_total_armor(), "magieschutz": Combatant.magieschutz_von(item),
		"mp": item.get_mp_cost_reduction(),
	}
	var bonus := item.get_total_stat_bonus()
	for stat in StatBlock.STAT_NAMES:
		profil[String(stat)] = int(bonus.get(stat))
	var riders := item.get_element_riders()
	for element in riders:
		profil["element:%d" % element] = riders[element]
	for i in item.affixes.size():
		var affix := item.affixes[i]
		if affix.prozent_art != &"":
			_dazu(profil, "prozent:%s" % affix.prozent_art, item.affix_value(i, affix.prozent_wert))
		if affix.element_resist > 0:
			_dazu(profil, "resist:%d" % affix.element, item.affix_value(i, affix.element_resist))
		if affix.ist_skill_affix() and not affix.ist_wandel():  # Wandel stehen nicht in der Wertung
			_dazu(profil, "skill:%s:%s" % [affix.klotz_bezug, affix.klotz_wirkung], item.affix_wert(i))
		if affix.boss_effekt != &"":
			_dazu(profil, "boss:%s" % affix.boss_effekt, item.affix_value(i, affix.boss_wert))
		if affix.regelbruch != &"":
			_dazu(profil, "regel:%s" % affix.regelbruch, 1)
	return profil


static func _dazu(profil: Dictionary, key: String, wert: int) -> void:
	profil[key] = int(profil.get(key, 0)) + wert


## Die Wandel-Affixe eines Teils (Kennungen, sortiert). Ein Wandel verändert, wie
## Skills wirken, und lässt sich nicht gegen Werte aufwiegen.
static func _wandel_von(item: ItemInstance) -> Array[String]:
	var ids: Array[String] = []
	for affix in item.affixes:
		if affix.ist_wandel():
			ids.append(String(affix.id))
	ids.sort()
	return ids


## Gleiche Basis, gleiche Wandel, nirgends weniger, irgendwo mehr.
static func dominiert(neu: ItemInstance, alt: ItemInstance) -> bool:
	if neu.base.id != alt.base.id or _wandel_von(neu) != _wandel_von(alt):
		return false
	var a := _profil(neu)
	var b := _profil(alt)
	for key in b:
		if int(a.get(key, 0)) < int(b[key]):
			return false
	for key in a:
		if int(a[key]) > int(b.get(key, 0)):
			return true
	return false


## Plätze, an die das Teil ohne Umbau passt (Ringe beide, Dolch auch Nebenhand).
static func _plaetze(item: ItemInstance) -> Array[Enums.EquipSlot]:
	match item.base.slot:
		Enums.EquipSlot.RING_1, Enums.EquipSlot.RING_2:
			return [Enums.EquipSlot.RING_1, Enums.EquipSlot.RING_2]
		Enums.EquipSlot.WEAPON:
			if item.base.light:
				return [Enums.EquipSlot.WEAPON, Enums.EquipSlot.OFF_HAND]
	return [item.base.slot]


static func ist_besser(item: ItemInstance, held: Combatant) -> bool:
	# Ein Köcher wirkt nur mit Fernkampfwaffe.
	if item.base.quiver:
		var waffe: ItemInstance = held.equipment.get(Enums.EquipSlot.WEAPON)
		if waffe == null or not waffe.base.ranged:
			return false
	for slot in _plaetze(item):
		var alt: ItemInstance = held.equipment.get(slot)
		if alt == item:
			return false
		if alt == null:
			if item.base.slot in _LEER_ZAEHLT:
				return true
		elif dominiert(item, alt):
			return true
	return false


## Namen der Helden, für die das Teil eindeutig besser ist.
static func besser_fuer(item: ItemInstance, helden: Array[Combatant]) -> Array[String]:
	var namen: Array[String] = []
	for held in helden:
		if ist_besser(item, held):
			namen.append(held.display_name)
	return namen


## {"neu": bool, "besser": Namen} eines Funds.
static func marken(item: ItemInstance, helden: Array[Combatant]) -> Dictionary:
	return {"neu": item.has_meta(META_NEU), "besser": besser_fuer(item, helden)}


static func neu_text() -> String:
	return Loc.pick("Neu", "New")


## „Besser für Mira, Talin“ (leer ohne Namen).
static func besser_text(namen: Array) -> String:
	if namen.is_empty():
		return ""
	return Loc.pick("Besser für %s", "Better for %s") % ", ".join(PackedStringArray(namen))


## Beide Marken in einer Zeile (leer ohne Marke).
static func zeile(m: Dictionary) -> String:
	var teile: Array[String] = []
	if bool(m.get("neu", false)):
		teile.append(neu_text())
	var besser := besser_text(m.get("besser", []))
	if not besser.is_empty():
		teile.append(besser)
	return "  ·  ".join(teile)


## Das Getragene, neben das die Item-Karte dieses Teil stellt (null: Platz frei).
static func gegenstueck(item: ItemInstance, held: Combatant) -> ItemInstance:
	var treffer: ItemInstance = null
	for slot in _plaetze(item):
		var alt: ItemInstance = held.equipment.get(slot)
		if alt == item:
			continue
		if alt == null:
			if item.base.slot in _LEER_ZAEHLT:
				return null
			continue
		if dominiert(item, alt):
			return alt
		if treffer == null or (alt.base.id == item.base.id
				and (treffer.base.id != item.base.id or alt.item_level < treffer.item_level)):
			treffer = alt
	return treffer


## Mit wem verglichen wird: {"held", "teil"} — der erste Held, für den das Teil
## besser ist, sonst der mit derselben Basis (niedrigste Stufe), sonst der erste
## mit etwas an diesem Platz. Ohne Helden leer.
static func vergleich(item: ItemInstance, helden: Array[Combatant]) -> Dictionary:
	var wahl := {}
	var bester := -1  ## 3 = besser, 2 = gleiche Basis, 1 = Platz belegt, 0 = frei
	var stufe := 0
	for held in helden:
		var teil := gegenstueck(item, held)
		var rang := 0
		if ist_besser(item, held):
			rang = 3
		elif teil != null:
			rang = 2 if teil.base.id == item.base.id else 1
		if rang > bester or (rang == 2 and bester == 2 and teil.item_level < stufe):
			bester = rang
			stufe = teil.item_level if teil != null else 0
			wahl = {"held": held, "teil": teil}
	return wahl
