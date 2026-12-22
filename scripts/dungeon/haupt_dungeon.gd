class_name HauptDungeon
extends RefCounted
## Der eine endlose Haupt-Dungeon. Aufbau, Biom, Gegnerstufe und Boss jeder
## Ebene sind eine reine Funktion von (WELT_SEED, Ebenen-Index) und damit bei
## jedem Spieler gleich. Deshalb gilt hier: kein GameState, kein Spielerwert,
## kein globaler Zufall und kein Godot-hash() (dafür WeltHash).
##
## Ebenen zählen ab 0 (Index 0 = „Ebene 1“). Jede Ebene bekommt ihre
## Parameter als flüchtige DungeonCard (karte_fuer); gespeichert wird sie nie.
## Das Echo besiegter Bosse setzt GameState nachträglich auf die Karte.
##
## Wer WELT_SEED, KURVE, VORGABEN, WeltHash oder eine Konstante des Generators ändert,
## verändert die Welt aller Spieler: neue Prüfsumme im Test und
## Net.PROTOCOL_VERSION + 1.

const WELT_SEED := 20261221
const BLOCK := 10  ## Ebenen je Block (ein Seed, ein Biom, ein Name) = DungeonGenerator.TIEFE_ALLE

## Gegnerstufe je Abschnitt (zwei normale Ebenen + Boss): [Abschnitt b, Stufe S],
## dazwischen linear und gerundet. b = Zahl der Bosse vor dieser Ebene.
## Handrechnung: Ebenen-Index 0..2 (b 0) = 1, Index 15 (b 5) = 8,
## Index 300 (b 100) = 95; b 1 = 1 + 7 * 1/5 = 2,4 » 2.
const KURVE := [[0, 1], [5, 8], [10, 16], [20, 30], [30, 43], [40, 54], [50, 64], [75, 82],
	[100, 95], [115, 103], [150, 119], [200, 137], [300, 164]]
## Hinter dem letzten Punkt der Kurve: +1 Stufe je so viele Abschnitte.
const KURVE_JENSEITS_BOSSE_JE_STUFE := 5

## Biome der ersten Blöcke in fester Reihenfolge, danach entscheidet ein Wurf.
const BIOME_ANFANG: Array[Enums.Biome] = [Enums.Biome.FOREST, Enums.Biome.CAVE,
	Enums.Biome.RUINS, Enums.Biome.CRYPT, Enums.Biome.INFERNAL]
## Ab diesem Block (Ebene eine Million) bleibt das Biom stehen. Schützt vor
## endlosem Rechnen bei unsinnigen Ebenen aus Spielstand oder Netz.
const BLOCK_DECKEL := 100000

## Von Hand gesetzte Ebenen: Index » was dort fest steht. Nur das Genannte
## weicht vom Wurf ab, die Würfe selbst laufen weiter; alle übrigen Ebenen
## bleiben dadurch, wie sie sind. Gilt nie für Portal-Karten.
##   "art"        DungeonGenerator.EbenenArt der Ebene (nie auf Boss-Ebenen)
##   "boss"       Grundtyp des Bosses (nie auf den Ebenen der GrosseBosse)
##   "truhen_max" höchste Seltenheit der gewöhnlichen Truhen
const VORGABEN := {
	0: {"truhen_max": Enums.Rarity.RARE},                # Ebene 1
	4: {"art": DungeonGenerator.EbenenArt.LABYRINTH},    # Ebene 5
	5: {"boss": &"verfluchtbock"},                       # Ebene 6
	13: {"art": DungeonGenerator.EbenenArt.ARENA},       # Ebene 14
}

## Ebenen der Welt-Prüfsumme: Anfang samt Vorgaben, erste Bosse, Blockgrenzen, Tiefe.
const PRUEFSUMME_EBENEN := [0, 1, 2, 4, 5, 8, 9, 10, 13, 14, 29, 30, 59, 100, 299]

static var _biome: Array[Enums.Biome] = []  ## Biom je Block, wächst bei Bedarf
static var _pruefsumme := -1


# --- Stufe ------------------------------------------------------------------------

## Abschnitt einer Ebene: 0 = Ebenen 1 bis 3, 1 = Ebenen 4 bis 6 …
static func abschnitt(ebene: int) -> int:
	@warning_ignore("integer_division")
	return maxi(0, ebene) / DungeonGenerator.BOSS_ALLE


## Gegnerstufe eines Abschnitts. Ganzzahlig gerundet (Hälften aufwärts, wie
## roundi), damit keine Kommazahl in der Welt steckt.
static func stufe_fuer_abschnitt(b: int) -> int:
	var nr := maxi(0, b)
	for i in range(1, KURVE.size()):
		var b1 := int(KURVE[i][0])
		if nr > b1:
			continue
		var b0 := int(KURVE[i - 1][0])
		var s0 := int(KURVE[i - 1][1])
		var breite := b1 - b0
		@warning_ignore("integer_division")
		return s0 + (2 * (nr - b0) * (int(KURVE[i][1]) - s0) + breite) / (2 * breite)
	@warning_ignore("integer_division")
	return int(KURVE[-1][1]) + (nr - int(KURVE[-1][0])) / KURVE_JENSEITS_BOSSE_JE_STUFE


## Gegnerstufe einer Ebene ohne den Bonus der dunklen Ebene
## (mit Bonus: DungeonGenerator.gegner_stufe).
static func stufe(ebene: int) -> int:
	return stufe_fuer_abschnitt(abschnitt(ebene))


## Tiefster Abschnitt, dessen Stufe s nicht übersteigt (mindestens 0).
static func abschnitt_fuer_stufe(s: int) -> int:
	var ende: Array = KURVE[-1]
	if s >= int(ende[1]):
		return int(ende[0]) + (s - int(ende[1]) + 1) * KURVE_JENSEITS_BOSSE_JE_STUFE - 1
	var b := 0
	while stufe_fuer_abschnitt(b + 1) <= s:
		b += 1
	return b


## Einstiegsebene zu einer Stufe: Anfang des Abschnitts, ein Vielfaches von 3.
static func ebene_fuer_stufe(s: int) -> int:
	return DungeonGenerator.BOSS_ALLE * abschnitt_fuer_stufe(s)


# --- Vorgaben einzelner Ebenen --------------------------------------------------------

## Fester Boss-Grundtyp dieser Ebene, &"" = keine Vorgabe (es gilt der Wurf).
static func vorgabe_boss(ebene: int) -> StringName:
	return (VORGABEN.get(ebene, {}) as Dictionary).get("boss", &"")


## Feste Art dieser Ebene (DungeonGenerator.EbenenArt), -1 = keine Vorgabe.
static func vorgabe_art(ebene: int) -> int:
	return int((VORGABEN.get(ebene, {}) as Dictionary).get("art", -1))


## Höchste Seltenheit der gewöhnlichen Truhen dieser Ebene (ohne Vorgabe Legendär).
static func truhen_max(ebene: int) -> int:
	return int((VORGABEN.get(ebene, {}) as Dictionary).get("truhen_max", Enums.Rarity.LEGENDARY))


# --- Blöcke und Biome ---------------------------------------------------------------

static func block(ebene: int) -> int:
	@warning_ignore("integer_division")
	return maxi(0, ebene) / BLOCK


static func block_seed(block_nr: int) -> int:
	return WeltHash.mische([WELT_SEED, "block", block_nr])


## Biom einer Ebene: Blöcke 0 bis 4 fest, danach ein Wurf unter den Biomen, die
## auf der Anfangsstufe des Blocks freigeschaltet sind, nie zweimal dasselbe
## hintereinander. Jeder Block braucht das Biom seines Vorgängers, daher die
## Reihe von vorn (gemerkt) statt einer Rekursion.
static func biom_fuer(ebene: int) -> Enums.Biome:
	var ziel := mini(block(ebene), BLOCK_DECKEL)
	if _biome.is_empty():
		_biome.assign(BIOME_ANFANG)
	while _biome.size() <= ziel:
		var nr := _biome.size()
		var anfang := stufe(nr * BLOCK)
		var kandidaten: Array[Enums.Biome] = []
		for biom: int in Enums.Biome.values():
			if biom != _biome[nr - 1] and anfang >= int(CardFactory.BIOME_UNLOCK_TIER.get(biom, 1)):
				kandidaten.append(biom as Enums.Biome)
		_biome.append(kandidaten[WeltHash.mische([WELT_SEED, "biom", nr]) % kandidaten.size()])
	return _biome[ziel]


# --- Ebenen-Karte -------------------------------------------------------------------

## Parametersatz einer Ebene, bei jedem Aufruf eine neue Karte. Seed, Name
## und Elite-Merkmale gelten für den ganzen Block; der Generator mischt den
## Ebenen-Index selbst dazu. Würfelreihenfolge des Blocks (nie umstellen):
## Präfix, Ort, Suffix, Elite-Merkmale.
static func karte_fuer(ebene: int) -> DungeonCard:
	var index := maxi(0, ebene)
	var block_nr := block(index)
	var karte := DungeonCard.new()
	karte.seed = block_seed(block_nr)
	karte.tier = stufe(index)
	karte.stufe_fest = true
	karte.haupt_ebene = index
	karte.biome = biom_fuer(index)
	karte.card_rarity = Enums.Rarity.COMMON
	var rng := RandomNumberGenerator.new()
	rng.seed = WeltHash.mische([WELT_SEED, "karte", block_nr])
	karte.name_teile = CardFactory.name_wuerfeln(karte.biome, rng)
	karte.grundriss_version = CardFactory.GRUNDRISS_VERSION
	# Merkmale nach der Anfangsstufe des Blocks: im ganzen Block dieselben, und
	# keine Ebene trägt eines, das für ihre Stufe zu früh käme.
	if karte.tier >= EnemyFactory.ELITE_AB_STUFE:
		karte.modifier_ids = EnemyLibrary.roll_modifiers(
			maxi(EnemyFactory.ELITE_AB_STUFE, stufe(block_nr * BLOCK)), rng)
	karte.tiefen_regel = Sonderregeln.tiefen_regel_fuer(karte, index)
	return karte


## Grundtyp des Bosses einer Ebene (&"" ohne Boss).
static func boss_figur_id(ebene: int) -> StringName:
	if not DungeonGenerator.ist_boss_ebene(null, ebene):
		return &""
	return EnemyFactory.boss_figur_id(karte_fuer(ebene), ebene)


# --- Einstieg -----------------------------------------------------------------------

## Einstiegsebenen: jeder Abschnittsanfang bis tiefste_ebene (Index 0, 3, 6 …).
static func einstiegsebenen(tiefste_ebene: int) -> Array[int]:
	var ebenen: Array[int] = []
	for ebene in range(0, maxi(0, tiefste_ebene) + 1, DungeonGenerator.BOSS_ALLE):
		ebenen.append(ebene)
	return ebenen


static func ist_einstieg(ebene: int, tiefste_ebene: int) -> bool:
	return ebene >= 0 and ebene <= maxi(0, tiefste_ebene) and ebene % DungeonGenerator.BOSS_ALLE == 0


# --- Welt-Prüfsumme -----------------------------------------------------------------

## Prüfsumme über Kurve und Beispiel-Ebenen (ohne Portale): Host und Gast
## vergleichen sie beim Verbinden. Erzeugt beim ersten Aufruf 15 Ebenen (sieben
## davon Boss-Gänge) und merkt sich das Ergebnis.
static func pruefsumme() -> int:
	if _pruefsumme >= 0:
		return _pruefsumme
	var teile: Array = [KURVE_JENSEITS_BOSSE_JE_STUFE]
	for punkt: Array in KURVE:
		teile.append_array(punkt)
	for ebene: int in PRUEFSUMME_EBENEN:
		_ebene_erfassen(teile, ebene)
	teile.append_array(GrosseBosse.pruefteile())
	_pruefsumme = WeltHash.mische(teile)
	return _pruefsumme


static func _ebene_erfassen(teile: Array, ebene: int) -> void:
	var karte := karte_fuer(ebene)
	var map := DungeonGenerator.generate(karte, ebene)
	teile.append_array([ebene, DungeonGenerator.gegner_stufe(karte, ebene), int(karte.biome),
		karte.tiefen_regel, boss_figur_id(ebene), map.ebenen_art, map.width, map.height,
		# MD5 ist genormt und läuft in der Engine; je Feld ein WeltHash-Schritt
		# wäre bei rund 25000 Feldern spürbar langsam.
		map.cells.hex_encode().md5_text()])
	teile.append_array(karte.modifier_ids)
	teile.append_array(karte.name_teile)
	for zelle: Vector2i in [map.spawn, map.stairs_cell, map.boss_cell, map.tresor_cell, map.arena_treppe]:
		teile.append_array([zelle.x, zelle.y])
	teile.append(map.schluessel_id)
	_liste_erfassen(teile, map.enemies)
	_liste_erfassen(teile, map.chests)
	_liste_erfassen(teile, map.events)
	for welle: Array in map.arena_wellen:
		_liste_erfassen(teile, welle)
	if not map.arena_truhe.is_empty():
		_liste_erfassen(teile, [map.arena_truhe])


## Gegner, Truhen oder Ereignisse: Anzahl, dann je Eintrag ID, Zelle und (falls
## vorhanden) Gold, Seltenheit und Ereignisart.
static func _liste_erfassen(teile: Array, liste: Array) -> void:
	teile.append(liste.size())
	for eintrag: Dictionary in liste:
		var zelle: Vector2i = eintrag["cell"]
		teile.append_array([int(eintrag["id"]), zelle.x, zelle.y, int(eintrag.get("gold", 0)),
			int(eintrag.get("rarity", 0)), int(eintrag.get("type", -1))])
