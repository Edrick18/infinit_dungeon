extends BossRegel
## Kampfregel der Zwillingsglut (GrosseBosse, Ebene 105), „Zwillingsseelen“:
## Glut und Frost sind zwei volle Boss-Körper. Fällt nur einer, steht er nach
## RUNDEN_AM_BODEN ganzen Runden wieder auf; bis dahin trifft der andere härter.
## Gewonnen ist, wenn beide zugleich am Boden liegen.
##
## Er steht am Ende der Runde auf, nicht erst zu Beginn der nächsten: Dort
## wären die Befehle schon gewählt.
##
## Aufladung und Bannwelle laufen je Körper. Damit zwei Bosse der Party davon
## nicht mehr zumuten als einer, holen nie beide zugleich aus, und auf die
## Bannwelle des einen folgt für beide dieselbe Pause.

const FROST := &"zwilling_frost"   ## boss_figur des zweiten Körpers

const HP_JE_KOERPER := 0.6         ## Max-HP je Körper, Anteil eines Bosses
const SCHADEN_JE_KOERPER := 0.55   ## Angriffswerte je Körper, Anteil eines Bosses
const RESISTENT := 0.5             ## Faktor des eigenen Elements
const ANFAELLIG := 1.5             ## Faktor des Gegenelements
const RUNDEN_AM_BODEN := 1         ## ganze Runden zwischen Fall und Aufstehen
const AUFSTEHEN_HP := 0.3          ## HP-Anteil beim Aufstehen
const WUT_FAKTOR := 1.25           ## Schaden des einen, solange der andere liegt
const AUFLADUNG_VERSATZ := 2       ## Züge, die Frost später zum ersten Mal ausholt
const BANNWELLE_VERSATZ := 3       ## Züge, die Frost später zum ersten Mal bannt
## Angriffsbonus je Phase (Battle._enter_boss_phase). Beim Aufstehen sind alle
## Status weg, die Phase und ihr Bonus bleiben.
const PHASEN_STAERKE := [0, 0, 10, 20]

## Sim: Einen Taumelnden trifft die Party auch dann, wenn er schon weniger HP
## hat als der andere, bis zu diesem Unterschied im HP-Anteil.
const SIM_TAUMEL_ABSTAND := 0.25

## Eigene Skills des Frosts statt der Feuer-Skills. Nur das Einzelziel trägt
## Eis: Jeder Eistreffer friert mit Battle.ICE_FREEZE_CHANCE ein, auf alle
## gewirkt setzte er die halbe Party aus. [Name DE, Name EN, Klötze].
const FROST_SKILLS := [
	["Raureif", "Hoarfrost", [&"src_spell", &"form_aoe", &"eff_slow"]],
	["Eissturm", "Ice Storm", [&"src_spell", &"form_aoe", &"mod_aufladen"]],
	["Frostmal", "Frost Mark", [&"src_spell", &"elem_ice", &"eff_elementschwaeche"]],
]

var frost: Combatant = null        ## der zweite Körper, `boss` ist die Glut
var _gefallen: Combatant = null    ## wer am Boden liegt und wieder aufsteht
var _aufstehen_runde := 0          ## am Ende dieser Runde
var _bannt_vielleicht := false     ## die Bann-Pause des Handelnden war zu Zugbeginn vorbei


# --- Aufbau -------------------------------------------------------------------

func mitkaempfer(glut: Combatant, stufe: int, rng: RandomNumberGenerator) -> Array[Combatant]:
	var zweiter := EnemyFactory.grosser_boss_koerper(&"zwillinge",
		EnemyLibrary.get_archetype(glut.archetype_id), stufe, -1, rng)
	glut.max_hp = maxi(1, roundi(glut.max_hp * HP_JE_KOERPER))
	glut.hp = glut.max_hp
	# Auch die Waffen- und Zauberwerte: Brand entsteht aus dem Rohwert, ein
	# Faktor auf den Treffer erreichte ihn nicht.
	glut.stats.strength = maxi(1, roundi(glut.stats.strength * SCHADEN_JE_KOERPER))
	glut.stats.intelligence = maxi(1, roundi(glut.stats.intelligence * SCHADEN_JE_KOERPER))
	glut.innate_weapon_damage = maxi(1, roundi(glut.innate_weapon_damage * SCHADEN_JE_KOERPER))
	glut.innate_spell_damage = maxi(1, roundi(glut.innate_spell_damage * SCHADEN_JE_KOERPER))
	# Gleiche Werte: Der erste trägt den Einschlag seiner Region schon in sich.
	zweiter.stats = glut.stats.duplicated()
	zweiter.max_hp = glut.max_hp
	zweiter.hp = glut.max_hp
	zweiter.max_mp = glut.max_mp
	zweiter.mp = glut.max_mp
	zweiter.armor = glut.armor
	zweiter.magic_resist = glut.magic_resist
	zweiter.innate_weapon_damage = glut.innate_weapon_damage
	zweiter.innate_spell_damage = glut.innate_spell_damage
	zweiter.skills = _frost_skills(zweiter.skills)
	# Nur der erste trägt die Regel, die Beute und die Erfahrung.
	zweiter.grosser_boss = &""
	zweiter.boss_figur = FROST
	zweiter.loot_mult = 0.0
	zweiter.xp_mult = 0.0
	glut.display_name = GrosseBosse.koerper_name(&"zwillinge")
	zweiter.display_name = GrosseBosse.koerper_name(FROST)
	_element_setzen(glut, Enums.Element.FIRE)
	_element_setzen(zweiter, Enums.Element.ICE)
	return [zweiter] as Array[Combatant]


## Eigenes Element resistent, Gegenelement anfällig, der Rest vom Grundtyp. Die
## Element-Schicht hält auch das Element-Wissen der Spieler auseinander
## (Combatant.wissens_schluessel): Sonst gälte Entdecktes für beide.
static func _element_setzen(wer: Combatant, element: Enums.Element) -> void:
	wer.set_meta(&"element_schicht", int(element))
	wer.element_faktoren[element] = RESISTENT
	wer.element_faktoren[EnemyFactory.GEGEN_ELEMENT[element]] = ANFAELLIG


## Die Skills des Grundtyps ohne Feuer, dafür FROST_SKILLS.
static func _frost_skills(grundtyp: Array[Skill]) -> Array[Skill]:
	var liste: Array[Skill] = []
	for skill in grundtyp:
		var element := skill.get_element()
		if element == null or element.element != Enums.Element.FIRE:
			liste.append(skill)
	for eintrag: Array in FROST_SKILLS:
		var skill := Skill.new()
		skill.display_name = Loc.pick(eintrag[0], eintrag[1])
		skill.set_meta(&"fx_id", eintrag[0])  # sprachfest (Sonderposen)
		for id: StringName in eintrag[2]:
			var block := BlockLibrary.get_block(id)
			if block != null:
				skill.blocks.append(block)
		liste.append(skill)
	return liste


# --- Im Kampf -----------------------------------------------------------------

func kampfstart() -> void:
	var k := kampf
	if k == null:
		return
	for gegner in k.enemies:
		if gegner.boss_figur == FROST:
			frost = gegner
	if frost == null:
		return
	frost.charge_cooldown += AUFLADUNG_VERSATZ
	k._bannwelle_pause[frost] = Battle.BANNWELLE_START + BANNWELLE_VERSATZ


## Holt der andere gerade aus, wartet dieser: Sein Zug zählt gleich danach
## einen herunter (Battle._boss_pre_turn), bei 2 bleibt also 1.
func zug_beginn(kaempfer: Combatant) -> void:
	_bannt_vielleicht = int(kampf._bannwelle_pause.get(kaempfer, Battle.BANNWELLE_START)) <= 0
	var anderer := _partner(kaempfer)
	if anderer != null and anderer.is_alive() and anderer.charge_active and not kaempfer.charge_active:
		kaempfer.charge_cooldown = maxi(kaempfer.charge_cooldown, 2)


func schaden_faktor(angreifer: Combatant, _ziel: Combatant, _geplant: bool) -> float:
	var anderer := _partner(angreifer)
	return WUT_FAKTOR if anderer != null and not anderer.is_alive() else 1.0


func nach_aktion(handelnder: Combatant) -> void:
	var k := kampf
	var anderer := _partner(handelnder)
	if k == null or anderer == null or not handelnder.is_alive():
		return
	# Pause abgelaufen und jetzt wieder voll heißt: Er hat gerade gebannt.
	if _bannt_vielleicht and int(k._bannwelle_pause.get(handelnder, 0)) == Battle.BANNWELLE_PAUSE:
		k._bannwelle_pause[anderer] = Battle.BANNWELLE_PAUSE


## Keine Begleiter: Zwei Boss-Körper sind genug.
func phase(_wer: Combatant, _nummer: int) -> int:
	return 0


func tod(wer: Combatant) -> bool:
	var k := kampf
	var anderer := _partner(wer)
	if k == null or anderer == null or not anderer.is_alive():
		return false
	_gefallen = wer
	_aufstehen_runde = k.round_number + RUNDEN_AM_BODEN
	# Ein Gefallener lädt nichts auf und fängt sich auch nicht aus dem Taumeln.
	wer.charge_active = false
	wer.taumel_bis = 0
	k._aufladungen.erase(wer)
	k.log_line.emit(Loc.pick("%s fällt und steht nach %s wieder auf, wenn %s dann noch lebt. Bis dahin richtet %s mehr Schaden an.",
		"%s falls and rises again after %s if %s still lives. Until then %s deals more damage.")
		% [wer.display_name, Loc.anzahl(RUNDEN_AM_BODEN, "Runde", "Runden", "round", "rounds"),
		anderer.display_name, anderer.display_name])
	return false


func rundenende() -> void:
	var k := kampf
	if k == null or _gefallen == null or k.round_number < _aufstehen_runde:
		return
	var wer := _gefallen
	_gefallen = null
	var anderer := _partner(wer)
	if not wer.is_alive() and anderer != null and anderer.is_alive():
		_aufstehen(k, wer)


func anzeige(kaempfer: Combatant) -> Dictionary:
	var k := kampf
	var anderer := _partner(kaempfer)
	if k == null or anderer == null or kaempfer != _gefallen \
			or kaempfer.is_alive() or not anderer.is_alive():
		return {}
	return {"art": &"zwilling", "wert": 0, "max": 0, "warnung": false,
		"runden": maxi(1, _aufstehen_runde - k.round_number)}


## Wie „Letzte Kraft“ (Battle._eigenheit_tode), nur mit voller Standfestigkeit.
func _aufstehen(k: Battle, wer: Combatant) -> void:
	wer.hp = maxi(1, roundi(wer.max_hp * AUFSTEHEN_HP))
	wer.statuses.clear()
	wer.stand = wer.stand_max
	wer.taumel_bis = 0
	wer.charge_active = false
	wer.charge_cooldown = maxi(wer.charge_cooldown, 2)  # holt nicht im ersten Zug aus
	k._aufladungen.erase(wer)
	var staerke: int = PHASEN_STAERKE[mini(wer.boss_phase, PHASEN_STAERKE.size() - 1)]
	if staerke > 0:
		wer.add_status(Enums.Status.ATK_UP, 99, staerke)
	k._tot_gemeldet.erase(wer)  # sein nächster Fall zählt wieder
	k._fx(&"beschwoerung", null, wer)
	k.log_line.emit(Loc.pick("%s steht wieder auf!", "%s rises again!") % wer.display_name)


## Der andere Zwilling, null für alle übrigen Kämpfer.
func _partner(wer: Combatant) -> Combatant:
	if wer == null or boss == null or frost == null:
		return null
	if wer == boss:
		return frost
	return boss if wer == frost else null


# --- Balance-Sim --------------------------------------------------------------

## Beide gleichauf halten und kurz nacheinander fällen: der mit dem höheren
## HP-Anteil, außer der andere taumelt gerade. Zurückhalten braucht es dafür
## nicht, deshalb bleibt sim_zurueckhalten bei der Vorgabe.
func sim_ziel(_held: Combatant) -> Combatant:
	var k := kampf
	if k == null or boss == null or frost == null:
		return null
	if not boss.is_alive() or not frost.is_alive():
		return boss if boss.is_alive() else frost
	var vorsprung := float(boss.hp) / boss.max_hp - float(frost.hp) / frost.max_hp
	var voller := boss if vorsprung >= 0.0 else frost
	var leerer := _partner(voller)
	if k.taumelt(leerer) and not k.taumelt(voller) and absf(vorsprung) <= SIM_TAUMEL_ABSTAND:
		return leerer
	return voller
