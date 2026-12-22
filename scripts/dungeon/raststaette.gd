class_name Raststaette
extends RefCounted
## Raststätte (Lutz 2026-11-13): auf jeder normalen Ebene genau eine, per [E].
## Ein Ort mit mehreren Funktionen (Fenster: RaststaetteFenster) — heute
## Brauen und Umpacken. Sie heilt nicht und füllt kein Mana (keine
## Gratis-Heilung), ist beliebig oft benutzbar und wird nie verbraucht.
## Nicht zu verwechseln mit dem Rastlager (Bildschirm nach dem Boss).
##  • Brauen: die Rezepte des Alchemisten (ConsumableLibrary.craftable_defs),
##    bezahlt aus GameState.materials. Der Trank geht in das Inventar eines
##    Helden nach Wahl; Zutaten-Tränke (Allheilmittel) kommen aus den
##    Inventaren der Helden. Der Vorrat liegt in der Stadt und bleibt unberührt.
##  • Umpacken: Tränke zwischen den Helden (GameState.trank_geben).
## Platzierung per Karten-Seed mit eigenem Würfel und hinten angehängt:
## bestehende Karten behalten Layout, Gegner, Truhen und alte Ereignisse.
## Nur im eigenen Spielstand, nicht im Koop (DungeonScene blendet sie dort aus).
## Reine Klasse: headless testbar (dungeon_selftest, crafting_selftest).

## Die Raststätte liegt kurz vor der Treppe (Wegfelder): Man findet sie auf dem
## Weg nach unten und braut mit dem, was auf der Ebene gefallen ist.
const TREPPE_MIN := 3
const TREPPE_MAX := 8

## Gründe, warum ein Rezept gerade nicht geht (pruefen).
const OK := &""
const MATERIAL_FEHLT := &"material"
const ZUTAT_FEHLT := &"zutat"
const KEIN_PLATZ := &"platz"


## Die Raststätte einer normalen Ebene ergänzen (DungeonGenerator.generate,
## nach allen anderen Platzierungen).
static func platzieren(map: DungeonMap, card: DungeonCard, floor_index: int) -> void:
	if map.stairs_cell.x < 0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = WeltHash.mische([card.seed, floor_index, "raststaette"])
	var used: Array[Vector2i] = [map.boss_cell, map.stairs_cell, map.spawn, map.tresor_cell]
	var next_id := 0
	for liste in [map.enemies, map.chests, map.events]:
		for eintrag in liste:
			used.append(eintrag["cell"])
	for event in map.events:
		next_id = maxi(next_id, int(event["id"]) + 1)
	var zur_treppe := map.distances_from(map.stairs_cell)
	var zellen := DungeonGenerator._shuffled_floor(map, rng)
	# Erst kurz vor der Treppe; auf sehr engen Karten irgendein freies Feld mit
	# Abstand zur Treppe, zuletzt irgendein freies Feld.
	for bereich: Array in [[TREPPE_MIN, TREPPE_MAX], [TREPPE_MIN, 1 << 30], [1, 1 << 30]]:
		for cell in zellen:
			var weg := int(zur_treppe.get(cell, -1))
			if weg >= int(bereich[0]) and weg <= int(bereich[1]) and cell not in used:
				map.events.append({"id": next_id, "cell": cell, "type": DungeonGenerator.EventType.RASTSTAETTE})
				return


## Was gebraut werden kann: dieselben Rezepte wie beim Alchemisten.
static func rezepte() -> Array[ConsumableDef]:
	return ConsumableLibrary.craftable_defs()


## Wie viele Exemplare von `id` die Helden zusammen tragen.
static func getragen(id: StringName, helden: Array) -> int:
	var anzahl := 0
	for held: Combatant in helden:
		anzahl += held.item_anzahl(id)
	return anzahl


## Wie viele Zutaten-Tränke des Rezepts der Held selbst abgäbe (sie werden
## zuerst bei ihm genommen): Das macht bei ihm Platz für das Ergebnis.
static func _eigene_zutaten(def: ConsumableDef, held: Combatant) -> int:
	var anzahl := 0
	for id in def.craft_consumables:
		anzahl += mini(held.item_anzahl(id), int(def.craft_consumables[id]))
	return anzahl


## Geht das Rezept für diesen Helden? OK oder der Grund. state = GameState.
static func pruefen(def: ConsumableDef, held: Combatant, state: Node) -> StringName:
	if def == null or not def.is_craftable():
		return MATERIAL_FEHLT
	for id in def.craft_materials:
		if state.material_count(id) < int(def.craft_materials[id]):
			return MATERIAL_FEHLT
	var helden: Array = state.eigene_helden()
	for id in def.craft_consumables:
		if getragen(id, helden) < int(def.craft_consumables[id]):
			return ZUTAT_FEHLT
	if held == null or held not in helden or held.items_frei() + _eigene_zutaten(def, held) <= 0:
		return KEIN_PLATZ
	return OK


## Braut einen Trank in das Inventar von `held`: Materialien aus
## state.materials, Zutaten-Tränke aus den Inventaren (erst beim Helden selbst,
## dann in der Reihenfolge der Party). false = nichts verbraucht.
static func brauen(def: ConsumableDef, held: Combatant, state: Node) -> bool:
	if pruefen(def, held, state) != OK:
		return false
	if not state.pay({"materials": def.craft_materials}):
		return false
	var traeger: Array = [held]
	for anderer: Combatant in state.eigene_helden():
		if anderer != held:
			traeger.append(anderer)
	for id in def.craft_consumables:
		var offen := int(def.craft_consumables[id])
		for quelle: Combatant in traeger:
			while offen > 0 and quelle.item_nehmen(id):
				offen -= 1
	return held.item_einstecken(def.id)


## „2× Manablüte“ bzw. „3× Heilkraut + 3× Manablüte“; braucht ein Rezept von
## vielen Tränken je einen (Allheilmittel): „je 1× Brandsalbe, Gegengift, …“.
static func rezept_text(def: ConsumableDef) -> String:
	var teile: Array[String] = []
	for id in def.craft_materials:
		teile.append("%d× %s" % [int(def.craft_materials[id]), MaterialLibrary.display_name(id)])
	var namen: Array[String] = []
	var je_einer := def.craft_consumables.size() >= 3
	for id in def.craft_consumables:
		namen.append(ConsumableLibrary.get_def(id).display_name)
		je_einer = je_einer and int(def.craft_consumables[id]) == 1
	if je_einer:
		teile.append(Loc.pick("je 1× ", "1× each: ") + ", ".join(namen))
	else:
		var i := 0
		for id in def.craft_consumables:
			teile.append("%d× %s" % [int(def.craft_consumables[id]), namen[i]])
			i += 1
	return " + ".join(teile)


## Der Grund aus pruefen als Zeile ("" bei OK).
static func grund_text(grund: StringName, held: Combatant) -> String:
	match grund:
		MATERIAL_FEHLT:
			return Loc.pick("Material fehlt", "Materials missing")
		ZUTAT_FEHLT:
			return Loc.pick("Zutaten fehlen in den Inventaren", "Ingredients missing in the inventories")
		KEIN_PLATZ:
			return Loc.pick("Inventar von %s ist voll", "%s's inventory is full") \
				% (held.display_name if held != null else "?")
	return ""
