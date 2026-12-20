class_name EbenenArten
extends RefCounted
## Besondere Ebenen (Lutz 2026-12-18): zwischen den Bossen ersetzen sie ab und
## zu eine normale Ebene (DungeonGenerator.ebenen_art: ab Ebene 4, etwa jede
## 6. normale Ebene, deterministisch aus dem Karten-Seed).
##  • Schatzebene: viele Truhen, nur wenige Gegner.
##  • Arena: eine Halle, drei Wellen Gegner. Die Treppe fehlt, bis die letzte
##    Welle besiegt ist; danach steht eine Beute-Truhe bereit.
##  • Labyrinth: 2 Felder breite Gänge, wenige Gegner, eine große Truhe
##    (mindestens Selten) am Ende eines Seitenwegs.
##  • Dunkle Ebene: normale Ebene, Gegner eine Stufe höher, Truhen eine
##    Seltenheitsstufe besser, dunkleres Licht.
## Der Stand der Arena (Welle) steht NICHT extra im Lauf: er folgt aus den
## besiegten Gegnern (run["defeated"]), die auch im Koop geteilt werden.
## Reine Klasse: headless testbar (dungeon_selftest).

const WELLEN := 3
const WELLEN_GRUPPEN: Array[int] = [1, 2, 3]   ## Gegnergruppen je Welle
const DUNKEL_LICHT := 0.6                       ## Licht-Faktor der dunklen Ebene
const WELLEN_ID_SCHRITT := 10                   ## Gegner-ID einer Welle: welle * 10 + n


static func name_von(art: int) -> String:
	match art:
		DungeonGenerator.EbenenArt.SCHATZ:
			return Loc.pick("Schatzebene", "Treasure floor")
		DungeonGenerator.EbenenArt.ARENA:
			return Loc.pick("Arena", "Arena")
		DungeonGenerator.EbenenArt.LABYRINTH:
			return Loc.pick("Labyrinth", "Labyrinth")
		DungeonGenerator.EbenenArt.DUNKEL:
			return Loc.pick("Dunkle Ebene", "Dark floor")
	return ""


## Meldung beim ersten Betreten (leer auf normalen Ebenen).
static func hinweis(art: int) -> String:
	match art:
		DungeonGenerator.EbenenArt.SCHATZ:
			return Loc.pick("Schatzebene: viele Truhen, nur wenige Gegner.",
				"Treasure floor: many chests, only a few enemies.")
		DungeonGenerator.EbenenArt.ARENA:
			return Loc.pick("Arena: %d Wellen Gegner. Die Treppe öffnet sich nach der letzten Welle, danach steht eine Beute-Truhe bereit.",
				"Arena: %d waves of enemies. The stairs open after the last wave, then a loot chest is ready.") % WELLEN
		DungeonGenerator.EbenenArt.LABYRINTH:
			return Loc.pick("Labyrinth: verwinkelte Gänge, wenige Gegner. Am Ende eines Seitenwegs steht eine große Truhe (mindestens Selten).",
				"Labyrinth: winding passages, few enemies. A big chest (rare or better) waits at the end of a side path.")
		DungeonGenerator.EbenenArt.DUNKEL:
			return Loc.pick("Dunkle Ebene: Gegner eine Stufe höher, Truhen eine Seltenheitsstufe besser.",
				"Dark floor: enemies one tier higher, chests one rarity tier better.")
	return ""


## Zusatz im Ebenen-Chip des HUD („Arena · Welle 2/3“); leer auf normalen Ebenen.
static func chip(map: DungeonMap, defeated: Array, floor_index: int, offset: int) -> String:
	var name := name_von(map.ebenen_art)
	if name.is_empty() or map.ebenen_art != DungeonGenerator.EbenenArt.ARENA:
		return name
	var aktuelle := welle(map, defeated, floor_index, offset)
	if aktuelle >= map.arena_wellen.size():
		return Loc.pick("%s · geschafft", "%s · cleared") % name
	return Loc.pick("%s · Welle %d/%d", "%s · wave %d/%d") % [name, aktuelle + 1, map.arena_wellen.size()]


## Meldung beim Wechsel der Welle (leer, wenn es keine Arena ist).
static func wellen_meldung(map: DungeonMap, defeated: Array, floor_index: int, offset: int) -> String:
	if map.ebenen_art != DungeonGenerator.EbenenArt.ARENA:
		return ""
	var aktuelle := welle(map, defeated, floor_index, offset)
	if aktuelle >= map.arena_wellen.size():
		return Loc.pick("Arena geschafft: Die Treppe ist frei, eine Beute-Truhe steht bereit.",
			"Arena cleared: the stairs are open and a loot chest is ready.")
	return Loc.pick("Arena: Welle %d von %d.", "Arena: wave %d of %d.") % [aktuelle + 1, map.arena_wellen.size()]


# --- Arena: Wellen ---------------------------------------------------------------

## Welche Welle gerade läuft (0-basiert): die erste, in der noch ein Gegner
## fehlt. Gleich der Zahl der Wellen: alles besiegt. `offset` und `floor_index`
## machen aus der Gegner-ID die Ebenen-ID von run["defeated"].
static func welle(map: DungeonMap, defeated: Array, floor_index: int, offset: int) -> int:
	for w in map.arena_wellen.size():
		for gegner: Dictionary in map.arena_wellen[w]:
			if (floor_index * offset + int(gegner["id"])) not in defeated:
				return w
	return map.arena_wellen.size()


static func geschafft(map: DungeonMap, defeated: Array, floor_index: int, offset: int) -> bool:
	return map.ebenen_art == DungeonGenerator.EbenenArt.ARENA \
		and welle(map, defeated, floor_index, offset) >= map.arena_wellen.size()


## Legt die Gegner der laufenden Welle (und noch nicht besiegte früherer
## Wellen) in den Bestand der Ebene (GegnerNachschub.bestand). true: etwas
## kam dazu. Der Host ruft das beim Betreten der Ebene und nach jedem Kampf
## (die Szene lädt neu); Gäste bekommen den Bestand vom Host.
static func nachruecken(map: DungeonMap, bestand: Array, defeated: Array, floor_index: int, offset: int) -> bool:
	if map.ebenen_art != DungeonGenerator.EbenenArt.ARENA:
		return false
	var aktuelle := mini(welle(map, defeated, floor_index, offset), map.arena_wellen.size() - 1)
	var vorhanden := {}
	for eintrag in bestand:
		vorhanden[int(eintrag[0])] = true
	var neu := false
	for w in aktuelle + 1:
		for gegner: Dictionary in map.arena_wellen[w]:
			var id := int(gegner["id"])
			if vorhanden.has(id) or (floor_index * offset + id) in defeated:
				continue
			var cell: Vector2i = gegner["cell"]
			bestand.append([id, cell.x, cell.y])
			neu = true
	return neu


## Licht der dunklen Ebene (Stil-Dictionary von DungeonWelt3D.karten_stil).
static func licht_anwenden(stil: Dictionary, art: int) -> void:
	if art != DungeonGenerator.EbenenArt.DUNKEL:
		return
	for schluessel in ["ambient_energie", "licht_energie"]:
		if stil.has(schluessel):
			stil[schluessel] = float(stil[schluessel]) * DUNKEL_LICHT


## Beim Laden der Szene: Treppe und Beute-Truhe der Arena erst nach dem Sieg.
## `opened` = run["opened"] (Ebenen-IDs geöffneter Truhen).
static func ausgang_anwenden(map: DungeonMap, defeated: Array, opened: Array, floor_index: int, offset: int) -> void:
	if map.ebenen_art != DungeonGenerator.EbenenArt.ARENA:
		return
	if not geschafft(map, defeated, floor_index, offset):
		map.stairs_cell = Vector2i(-1, -1)
		return
	map.stairs_cell = map.arena_treppe
	if not map.arena_truhe.is_empty() and (floor_index * offset + int(map.arena_truhe["id"])) not in opened \
			and not map.chests.has(map.arena_truhe):
		map.chests.append(map.arena_truhe)
