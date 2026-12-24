class_name BossWahl
extends RefCounted
## Wahl beim ersten Sieg (Lutz 2026-12-23): Wer einen Boss des Haupt-Dungeons besiegt
## und damit tiefer kommt als je zuvor, nimmt eines von drei offen gezeigten Dingen,
## zusätzlich zur übrigen Beute. Die Angebote werden einmal gewürfelt, wenn der Boss
## fällt, und liegen im Spielstand (GameState.boss_wahlen), bis gewählt ist; das
## Fenster dazu ist BossWahlFenster. Reine Logik ohne Autoloads.
##
## Eine Wahl: {"ebene": Ebenen-Index des Bosses, "boss": Grundtyp-ID, "teil":
## ItemInstance oder null, "rune": Material-ID, "buendel": {Material-ID: Anzahl},
## "nur_einstieg": Co-op-Gast, dessen Einstieg über diesen Boss gewachsen ist, während
## er einen tieferen besiegt hat (fehlt es, wurde dieser besiegt)}.

## Die drei Angebote (Schlüssel der Wahl), in der Reihenfolge des Fensters.
const TEIL := &"teil"
const RUNE := &"rune"
const BUENDEL := &"buendel"
const ANGEBOTE: Array[StringName] = [TEIL, RUNE, BUENDEL]

## Ab dieser Ebene (Index, Ebene 45) sind Rune und Bündel eine Seltenheit besser.
const TIEF_AB := 44

## Umfang des Bündels: Es ersetzt, was das Teil und die Rune sonst kosten.
## Splitter: genau ein selbst gewählter Affix in der Schmiede (Smith.SPLITTER_KOSTEN),
## ein seltener bzw. epischer. Zerlegt gäbe das Teil im Mittel rund 12.
## Werkstoffe je Erz, Leder und Kristall: So viele Schmiedestücke (3 bis 4 Werkstoffe
## je Stück), wie es ohne Rune im Mittel bis zu ihrer Seltenheit braucht: mindestens
## Selten in 25 bis 43 % der Fälle, also 2 bis 4 Stücke, mindestens Episch ab Ebene 45
## in 19 bis 25 %, also 4 bis 5.
const BUENDEL_SPLITTER := {Enums.Rarity.RARE: 10, Enums.Rarity.EPIC: 16}
const BUENDEL_WERKSTOFF := {Enums.Rarity.RARE: 4, Enums.Rarity.EPIC: 6}
const _WERKSTOFFE: Array[StringName] = [&"erz", &"leder", &"kristall"]
const _ANZAHL_MAX := 99  ## Obergrenze beim Lesen eines Spielstands


## Würfelt die drei Angebote für den Boss dieser Haupt-Ebene (Index).
static func angebote(ebene: int, helden: Array[Combatant], rng: RandomNumberGenerator) -> Dictionary:
	var karte := HauptDungeon.karte_fuer(ebene)
	var stufe := DungeonGenerator.gegner_stufe(karte, ebene)
	var boss := EnemyFactory.boss_figur_id(karte, ebene)
	return {"ebene": ebene, "boss": boss,
		"teil": LootGenerator.boss_teil(stufe, boss, helden, rng),
		"rune": rune_fuer(ebene), "buendel": buendel_fuer(ebene, stufe)}


## Rune der Seltenheit, ab Ebene 45 Rune der Pracht.
static func rune_fuer(ebene: int) -> StringName:
	return &"rune_episch" if ebene >= TIEF_AB else &"rune_selten"


## Splitter und Werkstoffe der Stufe, die dort auch fällt.
static func buendel_fuer(ebene: int, stufe: int) -> Dictionary:
	var seltenheit: int = MaterialLibrary.RUNEN_RARITAET[rune_fuer(ebene)]
	var inhalt := {Smith.splitter_id(Smith.splitter_stufe(stufe)): int(BUENDEL_SPLITTER[seltenheit])}
	for art in _WERKSTOFFE:
		inhalt[MaterialLibrary.werkstoff(art, MaterialLibrary.stufe_fuer_karte(stufe))] = int(BUENDEL_WERKSTOFF[seltenheit])
	return inhalt


## Gibt es dieses Angebot in der Wahl? (Ein Teil, das dieses Spiel nicht kennt, fehlt.)
static func hat(wahl: Dictionary, was: StringName) -> bool:
	match was:
		TEIL:
			return wahl.get("teil") != null
		RUNE:
			return StringName(wahl.get("rune", &"")) != &""
		BUENDEL:
			return not (wahl.get("buendel", {}) as Dictionary).is_empty()
	return false


# --- Spielstand ---------------------------------------------------------------------

static func liste_schreiben(wahlen: Array[Dictionary]) -> Array:
	var liste: Array = []
	for wahl in wahlen:
		var buendel := {}
		for id in wahl["buendel"]:
			buendel[String(id)] = int(wahl["buendel"][id])
		var teil: ItemInstance = wahl["teil"]
		liste.append({"ebene": int(wahl["ebene"]), "boss": String(wahl["boss"]),
			"teil": teil.to_dict() if teil != null else {}, "rune": String(wahl["rune"]), "buendel": buendel,
			"nur_einstieg": bool(wahl.get("nur_einstieg", false))})
	return liste


## Offene Wahlen aus einem Spielstand; Stände ohne das Feld: keine. Was sich nicht
## lesen lässt, fehlt in der Wahl; eine Wahl ganz ohne Angebot fällt weg.
static func liste_lesen(wert: Variant) -> Array[Dictionary]:
	var wahlen: Array[Dictionary] = []
	if not wert is Array:
		return wahlen
	for roh: Variant in wert:
		if not roh is Dictionary:
			continue
		var teil_roh: Variant = roh.get("teil")
		var rune_roh: Variant = roh.get("rune")
		var rune := StringName(rune_roh) if rune_roh is String else &""
		var buendel := {}
		var buendel_roh: Variant = roh.get("buendel")
		if buendel_roh is Dictionary:
			for schluessel in buendel_roh:
				var id := StringName(str(schluessel))
				var anzahl := clampi(_zahl(buendel_roh[schluessel]), 0, _ANZAHL_MAX)
				if MaterialLibrary.MATERIALS.has(id) and anzahl > 0:
					buendel[id] = anzahl
		var wahl := {"ebene": maxi(0, _zahl(roh.get("ebene"))), "boss": StringName(str(roh.get("boss", ""))),
			"teil": ItemInstance.from_dict(teil_roh) if teil_roh is Dictionary else null,
			"rune": rune if MaterialLibrary.RUNEN_RARITAET.has(rune) else &"", "buendel": buendel,
			"nur_einstieg": roh.get("nur_einstieg") is bool and bool(roh["nur_einstieg"])}
		if ANGEBOTE.any(func(was: StringName) -> bool: return hat(wahl, was)):
			wahlen.append(wahl)
	return wahlen


static func _zahl(wert: Variant) -> int:
	return int(wert) if wert is int or wert is float else 0
