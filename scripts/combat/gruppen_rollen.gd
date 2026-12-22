class_name GruppenRollen
extends RefCounted
## Gruppen-Rollen (Lutz 2026-12-18, „Gegner und Boss-Mechaniken“): in manchen
## normalen Gruppen übernimmt EIN Mitglied eine Rolle, die der Gruppe hilft.
## Angezeigt wird vorher nichts außer dem Namen („Leibwache: Wolf“) — die
## Wirkung zeigt sich im Kampf (Log) und steht im Lexikon. Gegenweg jeder
## Rolle: den Träger ausschalten (oder seine Rolle mit einem konzentrierten
## Treffer aufheben). Bosse und ihre Begleiter haben keine Rollen.
## Die Wirkung steckt in Battle (_rolle_*, beim Jäger die Zielwahl der KI).
## Der Jäger zwingt zu Entscheidungen: sein Ziel ist vorhersehbar (der Held mit
## dem kleinsten HP-Anteil), also lässt es sich schützen, heilen oder
## wegprovozieren — oder man schaltet ihn zuerst aus.

const LEIBWACHE := &"leibwache"  ## fängt Einzeltreffer auf jeden Verbündeten ab
const FELDSCHER := &"feldscher"  ## heilt zu Zugbeginn den am schwersten Verletzten
const RUFER := &"rufer"          ## holt ab Runde 2 bis zu zweimal Verstärkung
const PARIERER := &"parierer"    ## pariert dieselbe Angriffsart in Folge
const SCHIRM := &"schirmtraeger" ## Flächenschaden gegen die Gruppe wirkt nur halb
const TROMMLER := &"trommler"    ## stärkt zu Zugbeginn die ganze Gruppe
const JAEGER := &"jaeger"        ## gewählte Einzelziele: der Held mit dem kleinsten HP-Anteil
const ALLE: Array[StringName] = [LEIBWACHE, FELDSCHER, RUFER, PARIERER, SCHIRM, TROMMLER, JAEGER]

## Die ersten Rollen: Ihr Gegenweg (Träger zuerst, Angriffsart wechseln) braucht keine gebauten Skills.
const EINSTIEG: Array[StringName] = [LEIBWACHE, PARIERER]

const AB_STUFE := 4              ## Kartenstufe, ab der Rollen vergeben werden
const ALLE_AB_STUFE := 5         ## darunter nur EINSTIEG
const MIN_GRUPPE := 2            ## so viele Gegner braucht eine Gruppe dafür
const CHANCE := 0.65             ## Anteil der passenden Gruppen mit Rolle
const BEUTE := 1.2               ## Beute-Faktor des Rollenträgers

const LEIBWACHE_CHANCE := 60     ## % je Einzeltreffer
const LEIBWACHE_FAKTOR := 0.5     ## Schaden eines abgefangenen Treffers
const FELDSCHER_SCHWELLE := 0.8  ## Verbündete unter diesem HP-Anteil werden geheilt
const FELDSCHER_HEIL := 0.3      ## Anteil der Max-HP des Geheilten
const RUFER_AB_RUNDE := 2        ## lebt er dann noch, ruft er
const RUFER_ABSTAND := 2         ## und danach wieder nach so vielen Runden
const RUFER_MAX_RUFE := 2         ## so oft ruft ein Rufer insgesamt
const RUFER_MAX_GEGNER := 5      ## so viele stehen höchstens gegenüber
const PARIER_FAKTOR := 0.4       ## Schaden bei derselben Angriffsart in Folge
const SCHIRM_FAKTOR := 0.5       ## Flächenschaden gegen die Gruppe
const TROMMLER_STAERKE := 30     ## Stärken-Prozent je Stufe (höchstens zwei)
const TROMMLER_DAUER := 2        ## eigene Züge der Gestärkten


static func name_von(rolle: StringName) -> String:
	match rolle:
		LEIBWACHE:
			return Loc.pick("Leibwache", "Bodyguard")
		FELDSCHER:
			return Loc.pick("Feldscher", "Field medic")
		RUFER:
			return Loc.pick("Rufer", "Caller")
		PARIERER:
			return Loc.pick("Parierer", "Parrier")
		SCHIRM:
			return Loc.pick("Schirmträger", "Screen bearer")
		TROMMLER:
			return Loc.pick("Trommler", "Drummer")
		JAEGER:
			return Loc.pick("Jäger", "Hunter")
	return ""


## Vergibt (mit Chance) eine Rolle an ein Mitglied der Gruppe. Eigener Würfel
## aus dem Zustand des Haupt-Würfels — zieht dort nichts ab, die Gruppen
## bestehender Karten bleiben also dieselben.
static func vergeben(gruppe: Array[Combatant], tier: int, zustand: int,
		rollen: Array[StringName] = ALLE) -> void:
	if tier < ALLE_AB_STUFE:
		rollen = rollen.filter(func(r: StringName) -> bool: return r in EINSTIEG)
	if tier < AB_STUFE or gruppe.size() < MIN_GRUPPE or rollen.is_empty():
		return
	var w := RandomNumberGenerator.new()
	w.seed = WeltHash.mische([zustand, "gruppen_rolle"])
	var wurf := w.randf()
	var rolle: StringName = rollen[w.randi_range(0, rollen.size() - 1)]
	var kandidaten: Array[Combatant] = []
	for gegner in gruppe:
		# Sondergegner (Güldene, Strahlende) behalten ihre eigene Rolle.
		if not gegner.has_meta(&"gulden") and not gegner.has_meta(&"sonder"):
			kandidaten.append(gegner)
	var pick := w.randi_range(0, maxi(0, kandidaten.size() - 1))
	if wurf >= CHANCE or kandidaten.is_empty():
		return
	var traeger := kandidaten[pick]
	traeger.rolle = rolle
	traeger.display_name = name_von(rolle) + ": " + traeger.display_name
	traeger.loot_mult *= BEUTE
