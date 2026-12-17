class_name GegenstandLook
extends RefCounted
## Aussehen eines Gegenstands, reine Optik (STIL-3D.md 7m): Stufe 1..5 nach dem
## Item-Level (Werkstoff-Stufen Eisen, Stahl, Mithril, Adamant, Sternen) und
## Seltenheit 0..4 (gewöhnlich … legendär). Dieselben Farben gelten für die
## Bilder im Inventar und für die angelegten Stücke am Helden.

## Je Stufe: Metall, Schneide, Beschlag, Leder, Holz und wie stark die
## Schneide von selbst leuchtet.
const STUFEN := [
	{"metall": Color("737a8e"), "kante": Color("a4abbd"), "beschlag": Color("8d6c46"), "leder": Color("6e5034"),
		"holz": Color("80532f"), "glanz": 0.0},
	{"metall": Color("b7c0d4"), "kante": Color("eef2fb"), "beschlag": Color("c8933f"), "leder": Color("553524"),
		"holz": Color("643c26"), "glanz": 0.0},
	{"metall": Color("7fbcd4"), "kante": Color("d9f6ff"), "beschlag": Color("cbd3de"), "leder": Color("39486a"),
		"holz": Color("4c3a55"), "glanz": 0.15},
	{"metall": Color("3d5b57"), "kante": Color("74e0b6"), "beschlag": Color("bd7f34"), "leder": Color("26382f"),
		"holz": Color("33261f"), "glanz": 0.3},
	{"metall": Color("382c66"), "kante": Color("c4aeff"), "beschlag": Color("eab94a"), "leder": Color("2c1e40"),
		"holz": Color("261a38"), "glanz": 0.65},
]


static func stufe(item_level: int) -> int:
	return Smith.stufe_fuer_level(item_level)


## Kurzform für Cache und Figur: stufe × 10 + Seltenheit (10 = schlicht).
static func code(item: ItemInstance) -> int:
	return stufe(item.item_level) * 10 + int(item.rarity)


static func farben(stufen_nr: int) -> Dictionary:
	return STUFEN[clampi(stufen_nr, 1, STUFEN.size()) - 1]


## Farbe der Seltenheit (wie der Rahmen in der Oberfläche).
static func selten_farbe(selten: int) -> Color:
	return LootGenerator.RARITY_COLORS.get(selten, Color.WHITE)


## Leuchtstärke von Steinen und Runen je Seltenheit.
static func glut(selten: int) -> float:
	return [0.0, 0.3, 0.45, 0.65, 0.95][clampi(selten, 0, 4)]
