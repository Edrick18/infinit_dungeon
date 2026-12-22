class_name BossArena
extends RefCounted
## Arena der großen Bosse (STIL-3D.md 7n): der Biom-Stil, überlagert mit dem
## STIL des Bauplans (scripts/stil3d/bosse/<id>.gd), und das Mittelstück
## hinter dem Boss (Thron, Esse, Glockenstuhl …). Reine Optik; der
## Ausgangsstil bleibt unverändert.

## Grenzen eines Mittelstücks (grafik_selftest): Breite, Höhe, Dreiecke.
const BREITE_MAX := 7.0
const HOEHE_MAX := 5.5
const DREIECKE_MAX := 6000
## Schlüssel unter "setze", die in die Biom-Kulisse gehören (BiomStil "kulisse").
const KULISSE_SCHLUESSEL := ["saeule", "kronen", "krone_anteil", "deko_varianten"]


## Stil der Arena: basis (BiomStil.fuer/fuer_karte) plus STIL des Bosses, dazu
## "boss_id" und "leit" (Leitfarbe). Leere oder unbekannte ID = basis selbst.
static func stil(basis: Dictionary, boss_id: StringName) -> Dictionary:
	if not GrosseBosse.gibt_es(boss_id) or StringName(basis.get("boss_id", &"")) == boss_id:
		return basis
	var neu := basis.duplicate()
	var kulisse: Dictionary = (basis.get("kulisse", {}) as Dictionary).duplicate(true)
	neu["kulisse"] = kulisse
	neu["streu"] = (basis.get("streu", []) as Array).duplicate()
	var wirkung := wirkung_von(boss_id)
	var setze: Dictionary = (wirkung.get("setze", {}) as Dictionary).duplicate()
	for k: String in KULISSE_SCHLUESSEL:
		if setze.has(k):
			kulisse[k] = setze[k]
			setze.erase(k)
	wirkung["setze"] = setze
	BiomStil._anwenden(neu, wirkung)
	# PAL-Namen aus "setze" auflösen, wo der Biom-Stil eine Farbe führt.
	for k: Variant in setze:
		if basis.get(k) is Color and not neu[k] is Color:
			neu[k] = Stil3D.farbe(String(neu[k]))
	neu["boss_id"] = boss_id
	neu["leit"] = BossBau.leitfarbe(boss_id)
	return neu


## STIL des Bauplans (flache Kopie); ohne Bauplan zieht nur die Leitfarbe in
## Fugen, Funken und Nebel.
static func wirkung_von(boss_id: StringName) -> Dictionary:
	var eigen: Variant = BossBau.konstante(boss_id, &"STIL", null)
	if eigen is Dictionary:
		return (eigen as Dictionary).duplicate()
	var leit := GrosseBosse.farbe(boss_id)
	return {"misch": {"fuge": [leit, 0.8], "funke": [leit, 0.7], "nebel": [leit, 0.12]}}


## Mittelstück zu einem Arena-Stil (Ursprung am Boden, blickt nach +Z); null,
## wenn der Stil keinem großen Boss gehört oder sein Bauplan keins hat.
static func mittelstueck(arena: Dictionary) -> Bausatz:
	var boss_id := StringName(arena.get("boss_id", &""))
	if boss_id == &"" or not BossBau.hat_funktion(boss_id, "mittelstueck"):
		return null
	var b: Bausatz = BossBau.bauplan(boss_id).call(&"mittelstueck", arena)
	return b if b != null and not b.ist_leer() else null


## Leitfarbe als Lichtfarbe: volle Helligkeit, Sättigung in lesbaren Grenzen
## (Weißblau färbt sonst nichts); anteil < 1 = blasser.
static func licht(leit: Color, anteil := 1.0) -> Color:
	return Color.from_hsv(leit.h, clampf(clampf(leit.s, 0.3, 0.8) * anteil, 0.0, 1.0), 1.0)
