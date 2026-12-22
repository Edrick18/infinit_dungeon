class_name MerchantOrders
extends RefCounted
## Händler-Aufträge: 3 rotierende Aufgaben mit Gold oder Materialien als
## Belohnung — gibt gezielten Farm-Loops eine Struktur.
## Arten: Material liefern (deliver), N Gegner besiegen (hunt), einen
## beliebigen Boss eines Bioms ab Stufe N besiegen (clear) und — mit Bezug zum
## Bestiarium (2026-11-02) — N Gegner eines Grundtyps (hunt_type), Elite mit
## Merkmal (elite), Eigenheit auslösen (eigenheit) und einen bestimmten Boss
## eines Bioms ab Stufe N (boss). Bosse zählen im Haupt-Dungeon und in Portalen.
## Die Welt des Haupt-Dungeons steht fest. Biome, Grundtypen, Merkmale,
## Eigenheiten, Bosse und Mindeststufen kommen deshalb nur aus Ebenen, die der
## Spieler vom aktuellen Stand aus erreicht (ziel_ebenen). Portale sind Zufall
## und zählen dafür nicht.

const ORDER_SLOTS := 3

## Wahrscheinlichkeiten der Auftragsarten (Summe 1). Fehlt ein passendes Ziel,
## wird ein Jagd-Auftrag daraus.
const ARTEN := [
	["deliver", 0.28], ["hunt", 0.18], ["clear", 0.14], ["hunt_type", 0.16],
	["elite", 0.09], ["eigenheit", 0.08], ["boss", 0.07],
]
## Ab welchem Party-Schnitt eine Art vorkommt.
const ARTEN_AB := {"elite": 3, "boss": 3, "eigenheit": 2}
## Gold-Belohnung je Art (Mühe), Faktor auf den Grundwert.
const GOLD_FAKTOR := {"hunt_type": 1.3, "elite": 1.5, "eigenheit": 1.4, "boss": 2.0}
## Arten, die nur ein Boss erfüllt; alle anderen brauchen normale Gegner.
const BOSS_ARTEN := ["clear", "boss"]
## Ziele kommen aus dem Abschnitt (zwei normale Ebenen + Boss) des Einstiegs,
## der zum Party-Schnitt passt, aus so vielen Abschnitten davor …
const ABSCHNITTE_DAVOR := 2
## … und so vielen dahinter (9 Ebenen).
const ABSCHNITTE_TIEFER := 3
## Bis zu diesem Party-Schnitt liegt kein Ziel hinter dieser Ebene (Index 5 =
## Ebene 6): Die drei Plätze füllen sich nicht mit Zielen, die erst viel später
## erreichbar sind.
const FRUEH_BIS_LEVEL := 5
const FRUEH_LETZTE_EBENE := 5

## Aus der festen Welt abgelesen und gemerkt, solange das Programm läuft.
static var _block_karten: Dictionary = {}   ## Block » Karte seiner letzten Ebene
static var _ebenen_bosse: Dictionary = {}   ## Boss-Ebene (Index) » Grundtyp
static var _ebenen_gruppen: Dictionary = {} ## normale Ebene (Index) » {"typen", "merkmale"}


## state (optional): GameState, für den tiefsten Einstieg.
static func make_order(avg_level: int, rng: RandomNumberGenerator, state: Node = null) -> Dictionary:
	var art := _art_wuerfeln(avg_level, rng)
	var order := _ziel_wuerfeln(art, avg_level, rng, ziel_ebenen(avg_level, state))
	if order.is_empty():
		order = {"type": "hunt", "count": rng.randi_range(6, 11), "progress": 0}
	order["reward"] = _roll_reward(avg_level, rng, float(GOLD_FAKTOR.get(order["type"], 1.0)))
	return order


static func _art_wuerfeln(avg_level: int, rng: RandomNumberGenerator) -> String:
	var roll := rng.randf()
	for eintrag in ARTEN:
		roll -= float(eintrag[1])
		if roll < 0.0:
			return eintrag[0] if avg_level >= int(ARTEN_AB.get(eintrag[0], 1)) else "hunt"
	return "hunt"


# --- Erreichbare Ziele -------------------------------------------------------------

## Erste und letzte Ebene (Index), aus denen neue Ziele kommen. Mitte ist der
## tiefste offene Einstieg, dessen Gegnerstufe höchstens dem Party-Schnitt
## entspricht (wie GameState.einstieg_vorgabe). Ohne state gilt jeder als offen.
static func ziel_ebenen(avg_level: int, state: Node = null) -> Vector2i:
	var mitte := HauptDungeon.abschnitt_fuer_stufe(avg_level)
	if state != null:
		mitte = mini(mitte, HauptDungeon.abschnitt(int(state.tiefste_ebene)))
	var letzte := (mitte + ABSCHNITTE_TIEFER + 1) * DungeonGenerator.BOSS_ALLE - 1
	if avg_level <= FRUEH_BIS_LEVEL:
		letzte = mini(letzte, FRUEH_LETZTE_EBENE)
	return Vector2i(maxi(0, mitte - ABSCHNITTE_DAVOR) * DungeonGenerator.BOSS_ALLE, letzte)


## Niedrigste Gegnerstufe, auf der Aufträge zu normalen Gegnern zählen: Darunter
## ist die Party weit überlegen und siegt sofort, ganz ohne Kampf.
static func _kampf_ab_stufe(avg_level: int) -> int:
	return avg_level - DungeonGenerator.UEBERLEGEN_AB + 1


## Eine Karte je Block genügt für Seed und Elite-Merkmale, beides gilt im ganzen
## Block. Die letzte Ebene, weil die ersten Stufen noch keine Merkmale tragen.
static func _block_karte(ebene: int) -> DungeonCard:
	var block := HauptDungeon.block(ebene)
	if not _block_karten.has(block):
		_block_karten[block] = HauptDungeon.karte_fuer((block + 1) * HauptDungeon.BLOCK - 1)
	return _block_karten[block]


## Gegnerstufe einer Haupt-Ebene samt Zuschlag der dunklen Ebene.
static func _gegner_stufe(ebene: int) -> int:
	var karte := _block_karte(ebene)
	return HauptDungeon.stufe(ebene) + DungeonGenerator.gegner_stufe(karte, ebene) - karte.tier


static func _boss_auf(ebene: int) -> StringName:
	if not _ebenen_bosse.has(ebene):
		_ebenen_bosse[ebene] = HauptDungeon.boss_figur_id(ebene)
	return _ebenen_bosse[ebene]


## Grundtypen und Elite-Merkmale, die auf einer normalen Ebene wirklich stehen:
## aus ihren ersten Gruppen, gebaut wie im Spiel (DungeonScene._start_battle).
## Was der Pool nur erlaubt, kann in den fest gewürfelten Gruppen fehlen. Arenen
## bleiben leer, ihre Wellen zählen anders.
static func _gruppen_auf(ebene: int) -> Dictionary:
	if _ebenen_gruppen.has(ebene):
		return _ebenen_gruppen[ebene]
	var typen: Array[StringName] = []
	var merkmale: Array[StringName] = []
	var karte := HauptDungeon.karte_fuer(ebene)
	var art := DungeonGenerator.ebenen_art(karte, ebene)
	if art != DungeonGenerator.EbenenArt.ARENA:
		for id in DungeonGenerator.gruppen_nach_art(DungeonGenerator.gruppen_auf(karte, ebene), art):
			var rng := RandomNumberGenerator.new()
			rng.seed = EnemyFactory.encounter_seed(karte, ebene, id)
			for gegner in EnemyFactory.make_encounter(karte, rng, false, ebene):
				if gegner.archetype_id not in typen:
					typen.append(gegner.archetype_id)
				for merkmal in gegner.merkmale:
					if merkmal not in merkmale and traegt_merkmal(gegner, merkmal):
						merkmale.append(merkmal)
	_ebenen_gruppen[ebene] = {"typen": typen, "merkmale": merkmale}
	return _ebenen_gruppen[ebene]


## Würfelt erst eine Ebene des Bereichs, dann ein Ziel, das es dort gibt. Leer,
## wenn keine passt.
static func _ziel_wuerfeln(art: String, avg_level: int, rng: RandomNumberGenerator, bereich: Vector2i) -> Dictionary:
	match art:
		"deliver":
			var mat_ids: Array = MaterialLibrary.basis_ids()
			return {"type": "deliver", "material": mat_ids[rng.randi_range(0, mat_ids.size() - 1)],
				"count": rng.randi_range(3, 6)}
		"hunt":
			return {"type": "hunt", "count": rng.randi_range(6, 11), "progress": 0}
	var ebenen: Array[int] = []
	for ebene in range(bereich.x, bereich.y + 1):
		if DungeonGenerator.ist_boss_ebene(null, ebene) == (art in BOSS_ARTEN) \
				and (art in BOSS_ARTEN or _gegner_stufe(ebene) >= _kampf_ab_stufe(avg_level)):
			ebenen.append(ebene)
	while not ebenen.is_empty():
		var ebene: int = ebenen.pop_at(rng.randi_range(0, ebenen.size() - 1))
		if art in BOSS_ARTEN:
			var order := {"type": art, "biome": int(HauptDungeon.biom_fuer(ebene)),
				"min_tier": HauptDungeon.stufe(ebene), "count": 1, "progress": 0}
			if art == "boss":
				order["archetype"] = _boss_auf(ebene)
			return order
		var ziele: Array[StringName] = _gruppen_auf(ebene)["merkmale" if art == "elite" else "typen"]
		if ziele.is_empty():
			continue
		var ziel := ziele[rng.randi_range(0, ziele.size() - 1)]
		match art:
			"hunt_type":
				return {"type": "hunt_type", "archetype": ziel, "count": rng.randi_range(3, 6), "progress": 0}
			"elite":
				return {"type": "elite", "modifier": ziel, "count": rng.randi_range(1, 3), "progress": 0}
			"eigenheit":
				if Eigenheiten.fuer(ziel) != &"":
					return {"type": "eigenheit", "eigenheit": Eigenheiten.fuer(ziel),
						"count": rng.randi_range(1, 3), "progress": 0}
	return {}


## Kann es das Ziel des Auftrags auf dieser Ebene geben? Prüft nur Biom, Pool
## und Merkmale des Blocks, baut also keine Gruppen. Mimics gehören zu keinem
## Biom, und ihre Eigenheit löst im Kampf nie aus: Beides fehlt hier zu Recht.
static func _ziel_moeglich(order: Dictionary, ebene: int) -> bool:
	var biom := HauptDungeon.biom_fuer(ebene)
	match order["type"]:
		"clear":
			return int(biom) == int(order["biome"])
		"boss":
			return int(biom) == int(order["biome"]) and _boss_auf(ebene) == order["archetype"]
		"elite":
			return HauptDungeon.stufe(ebene) >= EnemyFactory.ELITE_AB_STUFE \
				and order["modifier"] in _block_karte(ebene).modifier_ids
	for archetype in EnemyLibrary.archetypes_for_biome(biom, false, _gegner_stufe(ebene)):
		if (order["type"] == "hunt_type" and archetype.id == order["archetype"]) \
				or (order["type"] == "eigenheit" and Eigenheiten.fuer(archetype.id) == order["eigenheit"]):
			return true
	return false


## Lässt sich der Auftrag auf den Haupt-Ebenen 0 bis `bis` erfüllen? Sucht von
## der tiefsten Ebene aufwärts und endet, sobald die Stufe zu niedrig wird.
static func erfuellbar(order: Dictionary, avg_level: int, bis: int) -> bool:
	if order["type"] in ["deliver", "hunt"]:
		return true
	var boss_ziel: bool = order["type"] in BOSS_ARTEN
	var ab_stufe := int(order["min_tier"]) if boss_ziel else _kampf_ab_stufe(avg_level)
	for ebene in range(bis, -1, -1):
		if HauptDungeon.stufe(ebene) + 1 < ab_stufe:  # +1: dunkle Ebenen
			return false
		if DungeonGenerator.ist_boss_ebene(null, ebene) == boss_ziel and _gegner_stufe(ebene) >= ab_stufe \
				and _ziel_moeglich(order, ebene):
			return true
	return false


## Ein Auftrag ohne Fortschritt, dessen Ziel es bis zur letzten Ebene neuer
## Ziele nicht gibt (etwa aus einem alten Spielstand). GameState.ensure_orders
## ersetzt ihn; angefangene und erfüllte bleiben immer.
static func ist_hinfaellig(order: Dictionary, avg_level: int, state: Node) -> bool:
	return int(order.get("progress", 0)) <= 0 and not is_complete(order, state) \
		and not erfuellbar(order, avg_level, ziel_ebenen(avg_level, state).y)


# --- Belohnung und Texte -----------------------------------------------------------

## Gold statt einer Wunsch-Karte (Belohnung alter Aufträge): die Gold-Belohnung
## dieser Stufe mit dem Mittelwert der Zufallsspanne.
static func karte_in_gold(avg_level: int) -> int:
	return roundi((40 + avg_level * 12 + 10) * Scaling.factor(avg_level))


static func _roll_reward(avg_level: int, rng: RandomNumberGenerator, gold_faktor := 1.0) -> Dictionary:
	var roll := rng.randf()
	if roll < 0.6:
		return {"kind": "gold", "gold": roundi((40 + avg_level * 12 + rng.randi_range(0, 20)) * gold_faktor
			* Scaling.factor(avg_level))}
	var mat_ids: Array = MaterialLibrary.basis_ids()
	var first: StringName = mat_ids[rng.randi_range(0, mat_ids.size() - 1)]
	var second: StringName = mat_ids[rng.randi_range(0, mat_ids.size() - 1)]
	var menge := 3 if gold_faktor > 1.0 else 2
	var mats := {first: menge}
	mats[second] = mats.get(second, 0) + menge
	return {"kind": "materials", "materials": mats}


static func _grundtyp_name(id: StringName) -> String:
	var archetype := EnemyLibrary.get_archetype(id)
	return archetype.display_name if archetype != null else String(id)


static func _merkmal_name(id: StringName) -> String:
	var modifier := EnemyLibrary.get_modifier(id)
	return modifier.display_name if modifier != null else String(id)


## Auftragstext für die Händler-UI.
static func describe(order: Dictionary) -> String:
	match order["type"]:
		"deliver":
			return Loc.pick("Liefere %d× %s", "Deliver %d× %s") % [order["count"],
				MaterialLibrary.display_name(order["material"])]
		"hunt":
			return Loc.pick("Besiege %d Gegner (%d/%d)", "Defeat %d enemies (%d/%d)") % [order["count"],
				order["progress"], order["count"]]
		"clear":
			return Loc.pick("Besiege einen Boss (Biom %s, Stufe %d+)%s", "Defeat a boss (biome %s, tier %d+)%s") % [
				CardFactory.biome_name(order["biome"]), order["min_tier"],
				" [OK]" if order["progress"] >= 1 else ""]
		"hunt_type":
			return Loc.pick("Besiege %d Gegner vom Grundtyp %s (%d/%d)", "Defeat %d enemies of the base type %s (%d/%d)") \
				% [order["count"], _grundtyp_name(order["archetype"]), order["progress"], order["count"]]
		"elite":
			return Loc.pick("Besiege %d Elite-Gegner mit dem Merkmal %s (%d/%d)",
				"Defeat %d elite enemies with the trait %s (%d/%d)") \
				% [order["count"], _merkmal_name(order["modifier"]), order["progress"], order["count"]]
		"eigenheit":
			return Loc.pick("Löse die Eigenheit %s aus (%d/%d)", "Trigger the trait %s (%d/%d)") \
				% [Eigenheiten.name_von(order["eigenheit"]), order["progress"], order["count"]]
		"boss":
			return Loc.pick("Besiege den Boss %s (Biom %s, Stufe %d+)%s",
				"Defeat the boss %s (biome %s, tier %d+)%s") % [_grundtyp_name(order["archetype"]),
				CardFactory.biome_name(order["biome"]), order["min_tier"],
				" [OK]" if order["progress"] >= 1 else ""]
	return "?"


static func reward_text(order: Dictionary) -> String:
	var reward: Dictionary = order["reward"]
	match reward["kind"]:
		"gold":
			return "%d Gold" % reward["gold"]
		"materials":
			var parts: Array[String] = []
			for id in reward["materials"]:
				parts.append("%d× %s" % [reward["materials"][id],
					MaterialLibrary.display_name(id)])
			return ", ".join(parts)
	return "?"


## Erfüllt? deliver prüft den Materialvorrat, alle anderen den Fortschritt.
static func is_complete(order: Dictionary, state: Node) -> bool:
	match order["type"]:
		"deliver":
			return state.material_count(order["material"]) >= order["count"]
		"hunt", "clear", "hunt_type", "elite", "eigenheit", "boss":
			return order["progress"] >= order["count"]
	return false


# --- Fortschritt ---------------------------------------------------------------

## Trägt ein Gegner dieses Elite-Merkmal? Merkmale stehen im Namen
## („… [Gepanzert, Schnell]“), Elite/Champion im Meta „rang“.
static func traegt_merkmal(gegner: Combatant, modifier_id: StringName) -> bool:
	if String(gegner.get_meta(&"rang", "")) not in ["elite", "champion"]:
		return false
	var modifier := EnemyLibrary.get_modifier(modifier_id)
	if modifier == null:
		return false
	var name := gegner.display_name
	var auf := name.rfind("[")
	if auf < 0:
		return false
	for teil in name.substr(auf + 1).trim_suffix("]").split(","):
		if teil.strip_edges() == modifier.display_name:
			return true
	return false


## Gewonnener Kampf: Grundtyp-, Elite- und Boss-Aufträge zählen mit.
## besiegte = die gefallenen Gegner (ohne Beschwörungen). stufe = Gegnerstufe
## der Ebene (DungeonGenerator.gegner_stufe), dieselbe wie für „clear“: Seltene
## Portal-Karten liegen über card.tier. Ohne Angabe gilt card.tier.
static func kampf_zaehlen(orders: Array, besiegte: Array, is_boss: bool, card: DungeonCard, stufe := 0) -> void:
	for order in orders:
		var vorher := int(order.get("progress", 0))
		match order["type"]:
			"hunt_type":
				for foe: Combatant in besiegte:
					if foe.archetype_id == order["archetype"]:
						order["progress"] = int(order["progress"]) + 1
			"elite":
				for foe: Combatant in besiegte:
					if traegt_merkmal(foe, order["modifier"]):
						order["progress"] = int(order["progress"]) + 1
			"boss":
				if is_boss and card != null and card.biome == int(order["biome"]) \
						and (stufe if stufe > 0 else card.tier) >= int(order["min_tier"]):
					for foe: Combatant in besiegte:
						if (foe.ist_bossgegner or foe.is_boss) and foe.archetype_id == order["archetype"]:
							order["progress"] = 1
		if order.has("count") and order["type"] != "deliver":
			order["progress"] = mini(int(order["count"]), maxi(vorher, int(order["progress"])))


## Eine Eigenheit hat gewirkt (Kampf-Signal).
static func eigenheit_zaehlen(orders: Array, eigenheit: StringName) -> void:
	for order in orders:
		if order["type"] == "eigenheit" and StringName(order["eigenheit"]) == eigenheit:
			order["progress"] = mini(int(order["count"]), int(order["progress"]) + 1)


# --- Serialisierung (StringName/Enum » JSON-tauglich) ---------------------------

static func to_dict(order: Dictionary) -> Dictionary:
	var out := {
		"type": order["type"],
		"count": order.get("count", 0),
		"progress": order.get("progress", 0),
		"min_tier": order.get("min_tier", 0),
		"biome": int(order.get("biome", -1)),
	}
	for schluessel in ["material", "archetype", "modifier", "eigenheit"]:
		if order.has(schluessel):
			out[schluessel] = String(order[schluessel])
	var reward: Dictionary = order["reward"]
	var reward_out := {"kind": reward["kind"]}
	if reward.has("gold"):
		reward_out["gold"] = reward["gold"]
	if reward.has("materials"):
		var mats := {}
		for id in reward["materials"]:
			mats[String(id)] = reward["materials"][id]
		reward_out["materials"] = mats
	out["reward"] = reward_out
	return out


## avg_level (Party-Schnitt) bestimmt das Gold, das eine Wunsch-Karte aus
## einem alten Stand ersetzt.
static func from_dict(data: Dictionary, avg_level := 1) -> Dictionary:
	var order := {
		"type": data.get("type", "hunt"),
		"count": int(data.get("count", 1)),
		"progress": int(data.get("progress", 0)),
	}
	for schluessel in ["material", "archetype", "modifier", "eigenheit"]:
		if data.has(schluessel):
			order[schluessel] = StringName(data[schluessel])
	if int(data.get("biome", -1)) >= 0:
		order["biome"] = int(data["biome"])
	if int(data.get("min_tier", 0)) > 0:
		order["min_tier"] = int(data["min_tier"])
	# Unbekannte Art (neuerer Spielstand) oder fehlendes Ziel: Jagd-Auftrag.
	var ziel_fehlt: bool = (order["type"] == "hunt_type" and not order.has("archetype")) \
		or (order["type"] == "elite" and not order.has("modifier")) \
		or (order["type"] == "eigenheit" and not order.has("eigenheit")) \
		or (order["type"] == "clear" and not order.has("biome")) \
		or (order["type"] == "boss" and not (order.has("biome") and order.has("archetype")))
	if order["type"] not in ["deliver", "hunt", "clear", "hunt_type", "elite", "eigenheit", "boss"] or ziel_fehlt:
		order["type"] = "hunt"
	if order["type"] in ["clear", "boss"] and not order.has("min_tier"):
		order["min_tier"] = 1
	order["reward"] = _belohnung_laden(data.get("reward"), avg_level)
	return order


## Belohnung aus dem Spielstand. Wunsch-Karten gibt es nicht mehr: Sie werden zu
## Gold, ebenso eine Belohnung ohne lesbaren Inhalt. Eine unbekannte Art bleibt
## stehen (GameState.claim_order löst sie nicht ein).
static func _belohnung_laden(roh: Variant, avg_level: int) -> Dictionary:
	var ersatz := {"kind": "gold", "gold": karte_in_gold(avg_level)}
	if not roh is Dictionary:
		return ersatz
	var daten: Dictionary = roh
	var art := str(daten.get("kind", "gold"))
	match art:
		"card":
			return ersatz
		"gold":
			# "amount": Schreibweise der Migration.
			var betrag: Variant = daten.get("gold", daten.get("amount"))
			return {"kind": "gold", "gold": int(betrag)} if betrag is int or betrag is float else ersatz
		"materials":
			var mats := {}
			var mats_in: Variant = daten.get("materials")
			if mats_in is Dictionary:
				for id_str in mats_in:
					if mats_in[id_str] is int or mats_in[id_str] is float:
						mats[StringName(str(id_str))] = int(mats_in[id_str])
			return {"kind": "materials", "materials": mats} if not mats.is_empty() else ersatz
	return {"kind": art}
