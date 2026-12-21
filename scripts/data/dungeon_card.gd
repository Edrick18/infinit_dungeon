class_name DungeonCard
extends Resource
## Eine Dungeon-Karte: speicherbar, wiederholbar, farmbar, löschbar.
## Alle Eigenschaften (inkl. Elite-/Boss-Modifikatoren) werden bei der
## Erstellung fix festgelegt und bleiben bei jedem Betreten gleich —
## dadurch sind Karten gezielt planbar zum Farmen.
## Nach Abschluss eines Dungeons erhält man eine neue Karte auf Stufe −2 bis +5.

## Anzeigename. Karten aus den Namens-Pools bauen ihn beim Lesen aus
## name_teile in der aktuellen Sprache (CardFactory.karten_name), die
## Startkarte aus name_key. Wer einen Text zuweist, setzt einen festen Namen.
@export var display_name: String:
	get:
		var gebaut := CardFactory.karten_name(self)
		return gebaut if not gebaut.is_empty() else display_name
	set(wert):
		display_name = wert
		name_teile = []
		name_key = ""

## Indizes [Präfix, Ort, Suffix] in die Namens-Pools von CardFactory; leer =
## fester Text in display_name.
@export var name_teile: Array[int] = []
## Fester Namens-Schlüssel (CardFactory.START_NAME_KEY für die Startkarte).
@export var name_key := ""

## Seed für die prozedurale Generierung — gleicher Seed = gleiches Layout,
## gleiche Gegner-Platzierung, gleiche Loot-Tabellen-Rolls des Layouts.
@export var seed: int = 0

## Kartenstufe: bestimmt Gegnerstärke, Loot-Tier und die Stufe der Folgekarte.
@export var tier: int = 1

@export var biome: Enums.Biome = Enums.Biome.FOREST

## Endlose Ebenen (2026-11-09): jede dritte Ebene ist eine Boss-Ebene
## (DungeonGenerator.ist_boss_ebene). Gesicherter Fortschritt: Ebenen-Index
## direkt nach dem tiefsten besiegten Boss (0 = noch keiner). Im Kartenlager
## kann man dort wieder einsteigen.
@export var fortschritt_ebene: int = 0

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

## Wie oft die Karte bereits abgeschlossen wurde (Statistik/Anzeige —
## und bei legendären Karten der Boss-Level-Zähler!).
@export var times_completed: int = 0

## Legendäre Karte (DQ9-Legacy-Boss): Der Boss wird bei JEDEM Abschluss
## stärker (+2 Stufen pro Abschluss) und gibt entsprechend mehr Beute —
## eine endlose, selbst-eskalierende Herausforderung pro Karte.
@export var legendary := false

## Karten-Rarität (Diablo-Prinzip auch für Karten): seltene Karten haben
## STÄRKERE Gegner (Bonus-Stufen) und lukrativere Beute/XP.
@export var card_rarity: Enums.Rarity = Enums.Rarity.COMMON
## Favorit (Kartenlager): steht oben und lässt sich nicht versehentlich löschen.
@export var favorit := false
## Eigene Notiz des Spielers (z.B. „guter Boss für Runen“) — Tooltip im Kartenlager.
@export var notiz := ""
## Sonderregel (Sonderregeln.gd) — besondere Dungeons, fix bei Erstellung.
@export var sonderregel: StringName = &""
## Element des Elementarsturms (Enums.Element), sonst -1.
@export var sonder_element := -1
## Zweite Sonderregel (nur Kampfregeln, ab Stufe 50), sonst leer.
@export var sonderregel_2: StringName = &""
## Grundriss-Version (2026-11-02): ab 1 neigt der Ort im Namen die Layout-
## Wahl (DungeonGenerator.ORT_GRUNDRISS). Ältere Karten (0, auch aus alten
## Spielständen) behalten ihren bisherigen Grundriss.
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


## Legacy-Boss: was jeder besiegte Boss der Karte (times_completed) hinzufügt.
## Stufenbonus, Beute und Erfahrung wachsen bis zu LEGACY_BELOHNUNG_DECKEL
## besiegten Bossen; danach bleibt der Boss, wie er ist. Ohne Deckel wüchse
## die Belohnung weiter, während der Boss gleich stark bleibt: das ließe sich
## endlos auf derselben Karte farmen (Messung: balance_sim LEGACY=1).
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
		"name_key": name_key,
		"seed": seed,
		"tier": tier,
		"biome": biome,
		"fortschritt_ebene": fortschritt_ebene,
		"modifier_ids": mod_ids,
		"card_affix_ids": affix_ids,
		"times_completed": times_completed,
		"legendary": legendary,
		"card_rarity": int(card_rarity),
		"favorit": favorit,
		"notiz": notiz,
		"sonderregel": String(sonderregel),
		"sonder_element": sonder_element,
		"sonderregel_2": String(sonderregel_2),
		"grundriss_version": grundriss_version,
	}


static func from_dict(data: Dictionary) -> DungeonCard:
	var card := DungeonCard.new()
	card.display_name = data.get("display_name", "")
	# Migration: frühere Legendär-Karten trugen ein Stern-Zeichen im
	# Namen, das die Schrift nicht darstellen kann.
	if card.display_name.begins_with("★ "):
		card.display_name = card.display_name.substr(2)
	card.seed = int(data.get("seed", 0))
	card.tier = int(data.get("tier", 1))
	card.biome = int(data.get("biome", Enums.Biome.FOREST))
	_namen_laden(card, data)
	card.fortschritt_ebene = maxi(0, int(data.get("fortschritt_ebene", 0)))
	var mods: Array[StringName] = []
	for id_str in data.get("modifier_ids", []):
		mods.append(StringName(id_str))
	card.modifier_ids = mods
	var affixes: Array[StringName] = []
	for id_str in data.get("card_affix_ids", []):
		affixes.append(StringName(id_str))
	card.card_affix_ids = affixes
	card.times_completed = int(data.get("times_completed", 0))
	card.legendary = bool(data.get("legendary", false))
	card.card_rarity = int(data.get("card_rarity", Enums.Rarity.COMMON)) as Enums.Rarity
	card.favorit = bool(data.get("favorit", false))
	card.notiz = String(data.get("notiz", ""))
	card.sonderregel = StringName(String(data.get("sonderregel", "")))
	card.sonder_element = int(data.get("sonder_element", -1))
	card.sonderregel_2 = StringName(String(data.get("sonderregel_2", "")))
	card.grundriss_version = int(data.get("grundriss_version", 0))
	return card


## Namens-Teile laden (nach biome, der Ort hängt vom Biom ab). Alte
## Spielstände ohne Teile: den gespeicherten Text gegen die DE- und EN-Pools
## zerlegen; passt er nicht eindeutig, bleibt er als fester Name.
static func _namen_laden(card: DungeonCard, data: Dictionary) -> void:
	var key := String(data.get("name_key", ""))
	var teile: Array[int] = []
	for wert in data.get("name_teile", []):
		teile.append(int(wert))
	if data.has("name_key") or data.has("name_teile"):
		if key.is_empty() and teile.is_empty():
			return  # fester Name (z. B. nicht zerlegbarer Alt-Name)
	else:
		var text := card.display_name
		if text in CardFactory.START_NAME:
			key = CardFactory.START_NAME_KEY
		else:
			teile = CardFactory.name_zerlegen(text, card.biome)
	card.name_teile = teile
	card.name_key = key
