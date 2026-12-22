class_name Haendler
extends RefCounted
## Händler-Logik (Lutz 2026-10-14): Kräuter und einfache Werkstoffe für Gold,
## dazu Ausrüstung — zufällig wie beim Schmieden, aber NUR für Gold, und ohne
## jede Einflussnahme: das Level liegt etwa beim Party-Schnitt, Basis und
## Rarität entscheidet der Zufall.

## Kaufpreise der Materialien (Kräuter + Werkstoffe Stufe 1). Edlere
## Werkstoffe und Runen gibt es nur als Beute.
const MATERIAL_PREIS := {
	&"heilkraut": 12, &"manabluete": 12, &"reinigungssalz": 15,
	&"eisenerz": 25, &"lederreste": 25, &"kristallstaub": 35,
}
## Preis eines Werkstoffs oder Krauts auf dieser Stufe (Scaling.gold_preis).
static func material_preis(id: StringName, level: int) -> int:
	return Scaling.gold_preis(int(MATERIAL_PREIS.get(id, 0)), level)


## Verkauft der Händler dieses Material?
static func fuehrt(id: StringName) -> bool:
	return int(MATERIAL_PREIS.get(id, 0)) > 0


# --- Fehlendes Material eines Schmiedestücks -----------------------------------------

## Gründe, warum fehlendes_kaufen nichts kauft; &"" = gekauft.
const GRUND_NICHTS_FEHLT := &"nichts_fehlt"
const GRUND_NICHT_KAEUFLICH := &"nicht_kaeuflich"
const GRUND_GOLD := &"gold"


## Was im Vorrat von `state` (GameState) an Material für `kosten` (Smith.kosten,
## auch mit Rune) fehlt und was der Händler dafür nimmt, zu denselben Preisen wie im
## Laden. Das Gold fürs Schmieden zählt nicht mit. Liefert {"fehlt": {ID: Anzahl},
## "preis": Gold für alles (0, wenn nicht käuflich), "kaeuflich": es fehlt etwas und
## der Händler führt alles davon, "nicht_kaeuflich": fehlende IDs, die er nicht führt}.
static func fehlendes_material(state: Node, kosten: Dictionary) -> Dictionary:
	var fehlt := {}
	var ohne: Array[StringName] = []
	var preis := 0
	var stufe: int = state.preisstufe()
	var mats: Dictionary = kosten.get("materials", {})
	for id: StringName in mats:
		var anzahl := int(mats[id]) - int(state.material_count(id))
		if anzahl <= 0:
			continue
		fehlt[id] = anzahl
		if fuehrt(id):
			preis += material_preis(id, stufe) * anzahl
		else:
			ohne.append(id)
	var kaeuflich := not fehlt.is_empty() and ohne.is_empty()
	return {"fehlt": fehlt, "preis": preis if kaeuflich else 0, "kaeuflich": kaeuflich, "nicht_kaeuflich": ohne}


## Kauft alles, was fehlendes_material nennt, oder nichts. &"" = gekauft, sonst der
## Grund (GRUND_*), dann bleibt alles unberührt. Speichern und Klang macht der Aufrufer.
static func fehlendes_kaufen(state: Node, kosten: Dictionary) -> StringName:
	var stand := fehlendes_material(state, kosten)
	var fehlt: Dictionary = stand["fehlt"]
	if fehlt.is_empty():
		return GRUND_NICHTS_FEHLT
	if not stand["kaeuflich"]:
		return GRUND_NICHT_KAEUFLICH
	if not state.pay({"gold": int(stand["preis"])}):
		return GRUND_GOLD
	for id: StringName in fehlt:
		state.add_material(id, int(fehlt[id]))
	return &""


# --- Ausrüstung ----------------------------------------------------------------------

## Abweichung des Item-Levels vom Party-Schnitt (±).
const LEVEL_STREUUNG := 1
## Grundpreis eines Teils (Scaling.gold_preis). Er liegt zwischen der Schmiede mit
## eigenem und mit gekauftem Material und über jedem Verkaufswert: Kaufen und
## wieder Verkaufen bringt nie Gewinn, Zerlegen gibt nichts (gemacht).
const AUSRUESTUNG_PREIS := 110


## Preis eines Ausrüstungs-Kaufs auf diesem Level.
static func ausruestung_preis(level: int) -> int:
	return Scaling.gold_preis(AUSRUESTUNG_PREIS, level)


## Zufälliger Gegenstand der Kategorie (Smith.KATEGORIEN) um den Party-Schnitt.
## Mindestens Magisch — für so viel Gold gibt es keinen grauen Ramsch. Gibt es die
## Art so früh noch nicht (Fernkampf auf Level 1), gilt ihr kleinstes Level.
static func ausruestung_kaufen(kategorie_id: StringName, party_schnitt: int,
		rng: RandomNumberGenerator) -> ItemInstance:
	var level := maxi(Smith.kleinstes_level(kategorie_id),
		party_schnitt + rng.randi_range(-LEVEL_STREUUNG, LEVEL_STREUUNG))
	var basen := Smith.moegliche_basen(kategorie_id, level)
	if basen.is_empty():
		return null
	var item := ItemInstance.new()
	item.base = basen[rng.randi_range(0, basen.size() - 1)]
	item.item_level = level
	item.rarity = maxi(int(LootGenerator.roll_rarity(rng)), int(Enums.Rarity.MAGIC)) as Enums.Rarity
	item.gemacht = true  # Gekauftes gibt beim Zerlegen keine Splitter
	LootGenerator.apply_random_affixes(item, rng)
	return item
