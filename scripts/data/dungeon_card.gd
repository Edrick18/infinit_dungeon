class_name DungeonCard
extends Resource
## Parametersatz einer Dungeon-Ebene bzw. einer Portal-Karte. Kein Besitz des
## Spielers: Für den Haupt-Dungeon baut HauptDungeon.karte_fuer je Ebene eine
## flüchtige Karte (gespeichert wird nur die Ebene), für Portale würfelt
## PortalKarte eine, die mit dem Lauf gespeichert wird.
## Alle Eigenschaften stehen ab der Erstellung fest: gleiche Karte = gleiche
## Ebenen, Gegner und Truhen.

## Anzeigename. Karten aus den Namens-Pools bauen ihn beim Lesen aus
## name_teile in der aktuellen Sprache (CardFactory.karten_name).
## Wer einen Text zuweist, setzt einen festen Namen.
@export var display_name: String:
	get:
		var gebaut := CardFactory.karten_name(self)
		return gebaut if not gebaut.is_empty() else display_name
	set(wert):
		display_name = wert
		name_teile = []

## Indizes [Präfix, Ort, Suffix] in die Namens-Pools von CardFactory; leer =
## fester Text in display_name.
@export var name_teile: Array[int] = []

## Seed für die prozedurale Generierung — gleicher Seed = gleiches Layout,
## gleiche Gegner-Platzierung, gleiche Loot-Tabellen-Rolls des Layouts.
@export var seed: int = 0

## Stufe: bestimmt Gegnerstärke, Beute und die Form der Ebene (Größe, Gruppen).
@export var tier: int = 1

@export var biome: Enums.Biome = Enums.Biome.FOREST

## tier ist schon die volle Stufe der Ebene (Haupt-Dungeon): Tiefe und Rarität
## zählen nicht noch einmal dazu (DungeonGenerator.gegner_stufe). Wie
## haupt_ebene nie gespeichert; @export nur, damit duplicate() sie mitnimmt.
@export var stufe_fest := false
## Ebenen-Index im Haupt-Dungeon, für den diese Karte gebaut wurde (-1 = keine).
@export var haupt_ebene := -1
## > 0: Portal-Karte mit so vielen normalen Ebenen vor der Boss-Ebene.
@export var portal_ebenen := 0

## Kampfregel der aktuellen Tiefe (Sonderregeln.tiefen_regel_fuer) — nur zur
## Laufzeit, wird beim Betreten jeder Ebene neu gesetzt und nie gespeichert.
var tiefen_regel: StringName = &""

## Elite-/Boss-Modifikator-IDs, fix bei Erstellung gewürfelt.
## Aufgelöst werden sie vom Gegner-Baukasten-System.
@export var modifier_ids: Array[StringName] = []

## Karten-Affixe (fix bei Erstellung): verändern die ganze Karte —
## mehr Gold, mehr Gegner, mehr Truhen, Elite-Dichte … (CardFactory.CARD_AFFIXES).
## Machen jede Karte zu einem eigenen Angebot mit Risiko/Belohnungs-Profil.
@export var card_affix_ids: Array[StringName] = []

## Echo: wie oft der Boss dieser Ebene schon besiegt wurde. Setzt GameState
## auf die Karte einer Boss-Ebene, zusammen mit legendary.
@export var times_completed: int = 0

## Echo an: Der Boss ist je früherem Sieg stärker (+2 Stufen) und gibt mehr
## Beute und Erfahrung (LEGACY_*). Welcher Boss wartet, ändert das nicht.
@export var legendary := false

## Karten-Rarität (Diablo-Prinzip auch für Karten): seltene Karten haben
## STÄRKERE Gegner (Bonus-Stufen) und lukrativere Beute/XP.
@export var card_rarity: Enums.Rarity = Enums.Rarity.COMMON
## Sonderregel (Sonderregeln.gd) — besondere Dungeons, fix bei Erstellung.
@export var sonderregel: StringName = &""
## Element des Elementarsturms (Enums.Element), sonst -1.
@export var sonder_element := -1
## Zweite Sonderregel (nur Kampfregeln, ab Stufe 50), sonst leer.
@export var sonderregel_2: StringName = &""
## Grundriss-Version (2026-11-02): ab 1 neigt der Ort im Namen die Layout-
## Wahl (DungeonGenerator.ORT_GRUNDRISS). 0 = keine Neigung.
@export var grundriss_version := 0


func rarity_level_bonus() -> int:
	match card_rarity:
		Enums.Rarity.MAGIC: return 1
		Enums.Rarity.RARE: return 1
		Enums.Rarity.EPIC: return 2
		Enums.Rarity.LEGENDARY: return 2
	return 0


func rarity_loot_mult() -> float:
	match card_rarity:
		Enums.Rarity.MAGIC: return 1.15
		Enums.Rarity.RARE: return 1.3
		Enums.Rarity.EPIC: return 1.6
		Enums.Rarity.LEGENDARY: return 2.0
	return 1.0


func rarity_xp_mult() -> float:
	match card_rarity:
		Enums.Rarity.RARE: return 1.15
		Enums.Rarity.EPIC: return 1.3
		Enums.Rarity.LEGENDARY: return 1.5
	return 1.0


## Echo-Boss: was jeder frühere Sieg über ihn (times_completed) hinzufügt.
## Stufenbonus, Beute und Erfahrung wachsen bis zu LEGACY_BELOHNUNG_DECKEL
## besiegten Bossen; danach bleibt der Boss, wie er ist. Ohne Deckel wüchse
## die Belohnung weiter, während der Boss gleich stark bleibt: das ließe sich
## endlos am selben Boss farmen.
const LEGACY_STUFEN_PRO_ABSCHLUSS := 2
const LEGACY_STUFEN_DECKEL := 40  ## Stufenbonus, erreicht bei LEGACY_BELOHNUNG_DECKEL Bossen
const LEGACY_BEUTE_PRO_ABSCHLUSS := 0.15
const LEGACY_XP_PRO_ABSCHLUSS := 0.1
const LEGACY_BELOHNUNG_DECKEL := 20


## Besiegte Bosse, die für den Legacy-Boss zählen (höchstens LEGACY_BELOHNUNG_DECKEL).
func legacy_abschluesse() -> int:
	return clampi(times_completed, 0, LEGACY_BELOHNUNG_DECKEL)


## Effektiver Boss-Stufen-Bonus durchs Legacy-Leveln.
func legacy_boss_bonus() -> int:
	if not legendary:
		return 0
	return mini(LEGACY_STUFEN_DECKEL, LEGACY_STUFEN_PRO_ABSCHLUSS * times_completed)


## Beute-Faktor des Legacy-Bosses (1,0 ohne Legacy; ab dem Deckel gleich).
func legacy_beute_faktor() -> float:
	if not legendary:
		return 1.0
	return 1.0 + LEGACY_BEUTE_PRO_ABSCHLUSS * legacy_abschluesse()


## Erfahrungs-Faktor des Legacy-Bosses (1,0 ohne Legacy; ab dem Deckel gleich).
func legacy_xp_faktor() -> float:
	if not legendary:
		return 1.0
	return 1.0 + LEGACY_XP_PRO_ABSCHLUSS * legacy_abschluesse()


func to_dict() -> Dictionary:
	var mod_ids: Array = []
	for id in modifier_ids:
		mod_ids.append(String(id))
	var affix_ids: Array = []
	for id in card_affix_ids:
		affix_ids.append(String(id))
	return {
		"display_name": display_name,
		"name_teile": name_teile.duplicate(),
		"seed": seed,
		"tier": tier,
		"biome": biome,
		"portal_ebenen": portal_ebenen,
		"modifier_ids": mod_ids,
		"card_affix_ids": affix_ids,
		"times_completed": times_completed,
		"legendary": legendary,
		"card_rarity": int(card_rarity),
		"sonderregel": String(sonderregel),
		"sonder_element": sonder_element,
		"sonderregel_2": String(sonderregel_2),
		"grundriss_version": grundriss_version,
	}


## Tolerant: fehlende Felder bekommen ihren Grundwert, alte Felder (Favorit,
## Notiz, Fortschritt …) werden übergangen. Die Daten kommen aus dem
## Spielstand oder vom Host, daher wird jeder Wert geprüft.
static func from_dict(data: Dictionary) -> DungeonCard:
	var card := DungeonCard.new()
	card.display_name = str(data.get("display_name", ""))
	card.seed = _zahl(data, "seed", 0)
	card.tier = maxi(1, _zahl(data, "tier", 1))
	var biom := _zahl(data, "biome", Enums.Biome.FOREST)
	if biom in Enums.Biome.values():
		card.biome = biom as Enums.Biome
	var teile: Array[int] = []
	for wert: Variant in _liste(data, "name_teile"):
		if wert is int or wert is float:
			teile.append(int(wert))
	card.name_teile = teile
	card.modifier_ids = _kennungen(data, "modifier_ids")
	card.card_affix_ids = _kennungen(data, "card_affix_ids")
	card.times_completed = _zahl(data, "times_completed", 0)
	card.legendary = data.get("legendary") is bool and data["legendary"]
	var seltenheit := _zahl(data, "card_rarity", Enums.Rarity.COMMON)
	if seltenheit in Enums.Rarity.values():
		card.card_rarity = seltenheit as Enums.Rarity
	card.sonderregel = StringName(str(data.get("sonderregel", "")))
	card.sonder_element = _zahl(data, "sonder_element", -1)
	card.sonderregel_2 = StringName(str(data.get("sonderregel_2", "")))
	card.grundriss_version = _zahl(data, "grundriss_version", 0)
	card.portal_ebenen = maxi(0, _zahl(data, "portal_ebenen", 0))
	return card


## Zahl aus fremden Daten; alles andere (Text, Liste …) ergibt den Grundwert.
static func _zahl(data: Dictionary, feld: String, sonst: int) -> int:
	var wert: Variant = data.get(feld)
	return int(wert) if wert is int or wert is float else sonst


static func _liste(data: Dictionary, feld: String) -> Array:
	var wert: Variant = data.get(feld)
	return wert if wert is Array else []


static func _kennungen(data: Dictionary, feld: String) -> Array[StringName]:
	var ids: Array[StringName] = []
	for id: Variant in _liste(data, feld):
		ids.append(StringName(str(id)))
	return ids
