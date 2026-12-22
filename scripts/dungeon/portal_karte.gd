class_name PortalKarte
extends RefCounted
## Die Mini-Karte hinter einem Dungeon-Portal: 1 oder 2 normale Ebenen und
## eine Boss-Ebene in einem fremden Biom, 0 bis 3 Stufen über der Haupt-Ebene.
## Rarität, Affixe und Sonderregel kommen aus CardFactory.make_card.
##
## Die Karte hängt nur an (run_seed, Haupt-Ebene): Vorschau und Betreten
## liefern dieselbe. Würfelreihenfolge von erzeugen (nie umstellen):
##   1. Stufen-Zuschlag (DELTA_GEWICHTE)
##   2. Biom
##   3. alle Würfe von CardFactory.make_card
##   4. Zahl der normalen Ebenen

const DELTA_GEWICHTE := [40, 30, 20, 10]  ## Gewichte für 0 bis +3 Stufen
const EBENEN_MIN := 1
const EBENEN_MAX := 2


static func karten_seed(run_seed: int, ebene: int) -> int:
	return WeltHash.mische([run_seed, ebene, "portalkarte"])


## Die Karte des Portals auf dieser Haupt-Ebene (Index) in diesem Lauf.
static func fuer_portal(run_seed: int, ebene: int) -> DungeonCard:
	var rng := RandomNumberGenerator.new()
	rng.seed = karten_seed(run_seed, ebene)
	return erzeugen(rng, HauptDungeon.stufe(ebene), HauptDungeon.biom_fuer(ebene))


static func erzeugen(rng: RandomNumberGenerator, ebenen_stufe: int, haupt_biom: int) -> DungeonCard:
	var tier := maxi(1, ebenen_stufe) + _delta_wuerfeln(rng)
	var biom := _fremdes_biom(rng, tier, haupt_biom)
	var karte := CardFactory.make_card(tier, rng, biom)
	karte.legendary = false  # kein wachsender Boss: die Karte gibt es nur einmal
	karte.times_completed = 0
	karte.portal_ebenen = rng.randi_range(EBENEN_MIN, EBENEN_MAX)
	karte.stufe_fest = false
	karte.haupt_ebene = -1
	return karte


## Alle Ebenen der Karte samt Boss-Ebene.
static func ebenen_gesamt(karte: DungeonCard) -> int:
	return karte.portal_ebenen + 1 if karte != null else 0


static func _delta_wuerfeln(rng: RandomNumberGenerator) -> int:
	var summe := 0
	for gewicht: int in DELTA_GEWICHTE:
		summe += gewicht
	var wurf := rng.randi_range(1, summe)
	for delta in DELTA_GEWICHTE.size():
		wurf -= int(DELTA_GEWICHTE[delta])
		if wurf <= 0:
			return delta
	return 0


## Ein auf dieser Stufe freigeschaltetes Biom, das nicht das der Haupt-Ebene
## ist. Auf Stufe 2 (Ebenen 4 bis 6) ist erst der Wald frei: Dann kommt das
## nächste fremde Biom der Liste (Höhle), dessen Gegner es dort schon gibt.
static func _fremdes_biom(rng: RandomNumberGenerator, tier: int, haupt_biom: int) -> int:
	var frei: Array[int] = []
	var ersatz := -1
	for biom: int in Enums.Biome.values():
		if biom == haupt_biom:
			continue
		if ersatz < 0:
			ersatz = biom
		if tier >= int(CardFactory.BIOME_UNLOCK_TIER.get(biom, 1)):
			frei.append(biom)
	if frei.is_empty():
		frei.append(ersatz)
	return frei[rng.randi_range(0, frei.size() - 1)]
