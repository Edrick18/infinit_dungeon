class_name DungeonPortale
extends RefCounted
## Dungeon-Portale: seltenes [E]-Ereignis auf normalen Ebenen des Haupt-Dungeons,
## führt in eine Portal-Karte (PortalKarte). Ob und wo eins steht, hängt nur an
## (run_seed, Ebene), nicht an der Welt: Die Ebene selbst bleibt bei jedem
## Spieler gleich. Deshalb platziert DungeonGenerator.generate Portale als
## letzten Schritt mit eigenem Würfel, hinter allen anderen Ereignissen.
## Nie auf Boss-Ebenen und Arenen, nie in Portal-Karten, höchstens eins je Ebene.
## Würfelreihenfolge: Chance, dann Platz.

const CHANCE := 0.10
const AB_EBENE := 3       ## Index 3 = Ebene 4
const MIN_ABSTAND := 8    ## Wegfelder vom Spawn


static func platzieren(map: DungeonMap, card: DungeonCard, floor_index: int, run_seed: int,
		dist: Dictionary) -> void:
	if map == null or card == null or card.portal_ebenen > 0 or map.has_boss \
			or map.ebenen_art == DungeonGenerator.EbenenArt.ARENA or not _darf_auf(floor_index):
		return
	var rng := _wuerfel(run_seed, floor_index)
	if rng.randf() >= CHANCE:
		return
	var used: Array[Vector2i] = [map.boss_cell, map.stairs_cell, map.spawn, map.tresor_cell]
	for liste in [map.enemies, map.chests, map.events]:
		for eintrag in liste:
			used.append(eintrag["cell"])
	for cell in DungeonGenerator._shuffled_floor(map, rng):
		if dist.has(cell) and dist[cell] >= MIN_ABSTAND and cell not in used:
			map.events.append({"id": map.events.size(), "cell": cell,
				"type": DungeonGenerator.EventType.PORTAL})
			return


## Nur der Würfel, ohne Karte (für Tests und KI). Arenen erkennt er nicht: Dort
## steht auch bei true kein Portal.
static func hat_portal(floor_index: int, run_seed: int) -> bool:
	return _darf_auf(floor_index) and _wuerfel(run_seed, floor_index).randf() < CHANCE


static func _darf_auf(floor_index: int) -> bool:
	return floor_index >= AB_EBENE and not DungeonGenerator.ist_boss_ebene(null, floor_index)


static func _wuerfel(run_seed: int, floor_index: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = WeltHash.mische([run_seed, floor_index, "portal"])
	return rng
