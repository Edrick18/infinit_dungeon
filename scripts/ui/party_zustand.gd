class_name PartyZustand
extends RefCounted
## Zustand eines Helden AUSSERHALB des Kampfs, für alle Bildschirme gleich
## (Dungeon-HUD, Inventar-Heldenleiste, Portal-Fenster, Rastlager). Seit HP
## und MP nach dem Kampf bleiben und Brand, Gift und Blutung beim Laufen
## weiterticken (Combatant.BLEIBENDE_DOTS), entscheidet der Spieler ständig
## nach diesen Werten — sie sollen überall gleich heißen und gleich aussehen.
## Namen und Stack-Schreibweise kommen darum aus dem Kampf
## (Battle.status_label), die Balken aus KampfUi, die Farben von den
## Kampf-Effekten. Nur statische Funktionen; nimmt jeden Combatant, auch die
## Gast-Helden im Koop.

const TRENNER := " · "
## HP-Balken wie auf der Party-Karte des Dungeon-HUDs; der MP-Balken ist
## schmaler, damit HP die erste Zeile bleibt (im Kampf 16 zu 12).
const HP_HOEHE := 14
const MP_HOEHE := 10
## Farbe je Leiden: dieselbe wie die Funken des Schadens im Kampf (Feuer,
## Gift, Blut — KampfEffekte), aus der Palette.
const LEIDEN_FARBEN := {
	Enums.Status.BURN: Stil3D.ELEMENT_FARBEN[Enums.Element.FIRE],
	Enums.Status.POISON_DOT: Stil3D.ELEMENT_FARBEN[Enums.Element.POISON],
	Enums.Status.BLEED: Stil3D.PAL["maehne"],
}
## Merker am Marken-Control: Kürzel oder ganzer Name, gezeigter Stand, Zähler.
const _META_KURZ := &"leiden_kurz"
const _META_STAND := &"leiden_stand"
const _META_AUFBAUTEN := &"leiden_aufbauten"


# --- Text ---------------------------------------------------------------------

## Eine Zeile je Held: „Aldric L12 · 45/60 HP · 12/20 MP · Gift ×3“, Gefallene
## „Aldric L12 · gefallen“. mit_punkten hängt unverteilte Status- und
## Skillpunkte an (punkte_text).
static func zeile(held: Combatant, mit_punkten := false) -> String:
	var teile: Array[String] = ["%s %s" % [held.display_name, stufe_text(held)]]
	if held.is_alive():
		teile.append("%d/%d HP" % [held.hp, held.max_hp])
		teile.append("%d/%d MP" % [held.mp, held.max_mp])
		var plagen := leiden_text(held)
		if not plagen.is_empty():
			teile.append(plagen)
	else:
		teile.append(gefallen_text())
	if mit_punkten:
		var punkte := punkte_text(held)
		if not punkte.is_empty():
			teile.append(punkte)
	return TRENNER.join(teile)


## zeile() für mehrere Helden, in der gegebenen Reihenfolge.
static func zeilen(helden: Array, mit_punkten := false) -> Array[String]:
	var liste: Array[String] = []
	for held: Combatant in helden:
		liste.append(zeile(held, mit_punkten))
	return liste


static func stufe_text(held: Combatant) -> String:
	return "L%d" % held.level


## Das eine Wort für Helden mit 0 HP — in der Zeile und als Marke gleich.
static func gefallen_text() -> String:
	return Loc.pick("gefallen", "fallen")


## Unverteilte Status- und Skillpunkte zusammen (0 = nichts offen).
static func offene_punkte(held: Combatant) -> int:
	return maxi(0, held.stat_points) + maxi(0, held.skill_points)


## „frei: 3 Statuspunkte, 1 Skillpunkt“ — leer, wenn nichts offen ist.
static func punkte_text(held: Combatant) -> String:
	var teile: Array[String] = []
	if held.stat_points > 0:
		teile.append(Loc.anzahl(held.stat_points, "Statuspunkt", "Statuspunkte", "stat point", "stat points"))
	if held.skill_points > 0:
		teile.append(Loc.anzahl(held.skill_points, "Skillpunkt", "Skillpunkte", "skill point", "skill points"))
	if teile.is_empty():
		return ""
	return Loc.pick("frei: %s", "free: %s") % ", ".join(teile)


# --- Bleibende Leiden -----------------------------------------------------------

## Brand, Gift und Blutung des Helden in fester Reihenfolge (BLEIBENDE_DOTS),
## je Eintrag: "status" (Enums.Status), "stacks", "name" („Gift“), "kuerzel"
## („Gi“), "text" („Gift ×3“: Name und Stack-Zahl wie im Kampf, ohne dessen
## Zusatz „(2/Zug)“ für den gedeckelten Schaden), "kurz" („Gi ×3“), "farbe".
## Gefallene haben keine Leiden (sie ticken nicht, Battle.feld_tick).
static func leiden(held: Combatant) -> Array[Dictionary]:
	var liste: Array[Dictionary] = []
	if held == null or not held.is_alive():
		return liste
	for status in Combatant.BLEIBENDE_DOTS:
		var eintrag := held.get_status(status)
		if eintrag.is_empty() or int(eintrag["potency"]) <= 0:
			continue
		var stacks := int(eintrag["potency"])
		liste.append({
			"status": status,
			"stacks": stacks,
			"name": Battle.status_display_name(status),
			"kuerzel": kuerzel(status),
			"text": Battle.status_label(eintrag),
			"kurz": "%s ×%d" % [kuerzel(status), stacks],
			"farbe": farbe(status),
		})
	return liste


## Alle Leiden als Text: „Brand ×2, Gift ×3“ (kurz: „Br ×2, Gi ×3“), leer ohne.
static func leiden_text(held: Combatant, kurz := false) -> String:
	var teile: Array[String] = []
	for eintrag in leiden(held):
		teile.append(eintrag["kurz"] if kurz else eintrag["text"])
	return ", ".join(teile)


## Zwei Buchstaben des Namens aus dem Kampf („Br“, „Gi“, „Bl“) — für schmale
## Stellen; die Farbe allein reicht nicht.
static func kuerzel(status: Enums.Status) -> String:
	return Battle.status_display_name(status).left(2)


static func farbe(status: Enums.Status) -> Color:
	return LEIDEN_FARBEN.get(status, UiTheme.TEXT)


# --- Marken ---------------------------------------------------------------------

## Leere Marken-Reihe für die Leiden eines Helden; marken_setzen füllt sie.
## kurz: Kürzel („Gi ×3“) statt Name („Gift ×3“). Bricht um, wenn drei
## Marken nicht nebeneinander passen. Unsichtbar, solange kein Leiden da ist.
static func marken(kurz := true) -> HFlowContainer:
	var reihe := HFlowContainer.new()
	reihe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reihe.add_theme_constant_override("h_separation", 4)
	reihe.add_theme_constant_override("v_separation", 2)
	reihe.set_meta(_META_KURZ, kurz)
	reihe.visible = false
	return reihe


## Spiegelt die Leiden des Helden in die Marken-Reihe. Darf jedes Bild
## laufen: baut nur neu, wenn sich Leiden, Stacks oder die Sprache geändert
## haben. Gibt zurück, ob neu gebaut wurde.
static func marken_setzen(reihe: Control, held: Combatant) -> bool:
	var stand := _stand(held)
	if stand == String(reihe.get_meta(_META_STAND, "")):
		return false
	reihe.set_meta(_META_STAND, stand)
	reihe.set_meta(_META_AUFBAUTEN, marken_aufbauten(reihe) + 1)
	for kind in reihe.get_children():
		reihe.remove_child(kind)
		kind.queue_free()
	var kurz := bool(reihe.get_meta(_META_KURZ, true))
	for eintrag in leiden(held):
		reihe.add_child(KampfUi.chip(eintrag["kurz"] if kurz else eintrag["text"], eintrag["farbe"]))
	reihe.visible = reihe.get_child_count() > 0
	return true


## Wie oft die Reihe neu gebaut wurde (Dev/Selbsttest).
static func marken_aufbauten(reihe: Control) -> int:
	return int(reihe.get_meta(_META_AUFBAUTEN, 0))


## Texte der gezeigten Marken (Dev/Selbsttest).
static func marken_texte(reihe: Control) -> Array[String]:
	var texte: Array[String] = []
	for marke in reihe.get_children():
		if marke.is_queued_for_deletion():
			continue
		for kind in marke.get_children():
			if kind is Label:
				texte.append((kind as Label).text)
	return texte


## Gezeigter Stand als kurzer Vergleichswert. Ohne Leiden (der Normalfall,
## jedes Bild für jeden Helden) wird nichts zusammengebaut.
static func _stand(held: Combatant) -> String:
	if held == null or held.statuses.is_empty() or not held.is_alive():
		return ""
	var stand := ""
	for status in Combatant.BLEIBENDE_DOTS:
		var eintrag := held.get_status(status)
		if not eintrag.is_empty() and int(eintrag["potency"]) > 0:
			stand += "%d:%d " % [status, int(eintrag["potency"])]
	return stand if stand.is_empty() else Loc.language + " " + stand


# --- Balken ---------------------------------------------------------------------

## HP-Balken des Kampfs (KampfUi.balken): Farbe nach Füllstand, Zahl mittig.
static func hp_balken(hoehe := HP_HOEHE, mit_zahl := true) -> ProgressBar:
	return KampfUi.balken(hoehe, KampfUi.HP_GUT, true, mit_zahl)


## Schmaler MP-Balken in der Mana-Farbe des Kampfs, passend unter hp_balken.
static func mp_balken(hoehe := MP_HOEHE, mit_zahl := true) -> ProgressBar:
	return KampfUi.balken(hoehe, KampfUi.MP_FARBE, false, mit_zahl)


## Werte des Helden in die Balken schreiben (einer darf fehlen: null).
static func balken_spiegeln(hp: Range, mp: Range, held: Combatant) -> void:
	if hp != null:
		hp.max_value = held.max_hp
		hp.value = held.hp
	if mp != null:
		mp.max_value = held.max_mp
		mp.value = held.mp
