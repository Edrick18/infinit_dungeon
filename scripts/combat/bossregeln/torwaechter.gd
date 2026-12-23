extends BossRegel
## Kampfregel des Letzten Torwächters (GrosseBosse, Ebene 150), „Zwei Arme“:
## Schildarm und Schlagarm sind eigene Ziele neben dem Körper.
## - Solange der Schildarm lebt, nimmt der Körper weniger direkten Schaden und
##   verliert keine Standfestigkeit. Ohne ihn verliert er doppelt so viel.
##   Der Schildarm greift nie an.
## - Der Schlagarm schlägt jede Runde einen Helden. Nur solange er lebt, lädt
##   der Körper seinen Flächenangriff auf.
## - Fällt ein Arm, wächst am Ende der Runde der andere nach, falls er fehlt.
##   Die Party wählt also: Schildarm weg heißt brechen, Schlagarm weg heißt
##   weniger Schaden. Beides zugleich geht nicht.
## Taumelt der Körper, setzen beide Arme mit aus.
##
## Die Arme zählen nicht für den Sieg und geben nichts (is_summon). Gefallene
## Arme bleiben in der Gegnerliste stehen, damit sie nachwachsen können.

const SCHILDARM_HP := 0.05      ## Anteil der Max-HP des Körpers
const SCHLAGARM_HP := 0.05
const SCHUTZ_FAKTOR := 0.5      ## direkter Schaden am Körper, solange der Schildarm lebt
const OFFEN_STAND := 2          ## Faktor auf den Verlust an Standfestigkeit ohne Schildarm
const SCHLAGARM_SCHADEN := 1.0  ## Stärke und Waffe des Schlagarms, gemessen am Körper
const LADE_PAUSE := 3           ## Züge des Körpers bis zur Aufladung, wenn der Schlagarm nachwächst
## Ohne Krit fällt kein Treffer einen vollen Tank, auch nicht in Phase 3 mit Fluch.
const AUFLADUNG_SCHADEN := 0.75
const SKILL_SCHADEN := {"Seelenfressen": 0.6, "Todesurteil": 0.6, "Dunkelheit": 0.85}
const OHNE_ABLAUF := 9999       ## Züge, nach denen ein Arm sich auflöste (nie)
const SIM_OFFEN_HP := 0.6       ## Sim: ab so viel mittleren HP der Party fällt der Schildarm …
const SIM_SICHER_HP := 0.3      ## … und darunter wieder der Schlagarm
const SIM_SICHER := 1.1         ## Sim: Reserve auf den erwarteten Schaden

var _schildarm: Combatant = null
var _schlagarm: Combatant = null
var _waechst: Combatant = null   ## wächst am Ende dieser Runde nach
var _aktion := {}                ## Sim: Ziel -> Schaden der laufenden Aktion, ohne Schutz, Standfestigkeit und Konzentration
var _schnitt := {}               ## Sim: Held -> [Summe, Angriffe, Züge]
var _fokus := 1.0


## Skills des Grundtyps, aber ohne solche, die selbst aufladen (Seelenernte):
## Ohne Schlagarm soll es keine Aufladung geben.
func skills(stufe: int) -> Array[Skill]:
	var eigene: Array[Skill] = []
	for skill in grund_skills(GrosseBosse.BOSSE[&"torwaechter"]["basis"], stufe, SKILL_SCHADEN):
		if not skill.hat(Enums.SkillModifier.AUFLADEN):
			eigene.append(skill)
	return eigene


func mitkaempfer(koerper: Combatant, _stufe: int, _rng: RandomNumberGenerator) -> Array[Combatant]:
	var schild := _arm_bauen(koerper, &"schildarm", SCHILDARM_HP)
	var schlag := _arm_bauen(koerper, &"schlagarm", SCHLAGARM_HP)
	schlag.stats.strength = roundi(koerper.stats.strength * SCHLAGARM_SCHADEN)
	schlag.innate_weapon_damage = roundi(koerper.innate_weapon_damage * SCHLAGARM_SCHADEN)
	var arme: Array[Combatant] = [schild, schlag]
	return arme


## Gebaut hat die Arme eine andere Instanz dieser Regel (EnemyFactory), deshalb
## hier über die Gestalt suchen.
func kampfstart() -> void:
	for gegner in kampf.enemies:
		if gegner.boss_figur == &"schildarm":
			_schildarm = gegner
		elif gegner.boss_figur == &"schlagarm":
			_schlagarm = gegner


func gegner_zug(handelnder: Combatant) -> bool:
	if handelnder == boss:
		# Gleich danach zählt battle.gd einen Zug herunter und lüde bei 0 auf.
		if not _lebt(_schlagarm):
			boss.charge_cooldown = maxi(boss.charge_cooldown, 2)
		return false
	if handelnder == _schildarm:
		return true
	if handelnder == _schlagarm:
		if not kampf.taumelt(boss):
			_zuschlagen()
		return true
	return false


func schaden_faktor(angreifer: Combatant, ziel: Combatant, _geplant: bool) -> float:
	if ziel == boss:
		return SCHUTZ_FAKTOR if _lebt(_schildarm) else 1.0
	if angreifer == boss and kampf.aufladung_bricht_los:
		return AUFLADUNG_SCHADEN
	return 1.0


func stand_verlust(_angreifer: Combatant, ziel: Combatant, menge: int) -> int:
	if ziel != boss:
		return menge
	return 0 if _lebt(_schildarm) else menge * OFFEN_STAND


func nach_treffer(angreifer: Combatant, ziel: Combatant, schaden: int) -> void:
	if angreifer != null and angreifer.is_player and schaden > 0:
		_sim_merken(ziel, schaden)


## Keine Begleiter in den Phasen.
func phase(_wer: Combatant, _nummer: int) -> int:
	return 0


func tod(wer: Combatant) -> bool:
	if not boss.is_alive() or (wer != _schildarm and wer != _schlagarm):
		return false
	var anderer := _schlagarm if wer == _schildarm else _schildarm
	# Fallen beide in einer Runde, kommt der erste wieder, der letzte bleibt unten.
	_waechst = anderer if not _lebt(anderer) else null
	if wer == _schildarm:
		kampf.log_line.emit(Loc.pick("Der Schildarm ist zerstört, der Körper nimmt vollen Schaden und verliert doppelt Standfestigkeit.",
			"The shield arm is destroyed, the body takes full damage and loses double poise."))
	elif boss.charge_active:
		boss.charge_active = false
		kampf.log_line.emit(Loc.pick("Der Schlagarm ist zerstört, die Aufladung verfällt.",
			"The striking arm is destroyed, the charge-up fades."))
	else:
		kampf.log_line.emit(Loc.pick("Der Schlagarm ist zerstört, der Körper lädt nicht mehr auf.",
			"The striking arm is destroyed, the body no longer charges up."))
	return false


## Erst am Rundenende: So steht vor den Befehlen fest, welcher Arm lebt.
func rundenende() -> void:
	var arm := _waechst
	_waechst = null
	if arm == null or arm.is_alive() or not boss.is_alive():
		return
	arm.statuses.clear()
	arm.armor_shred = 0
	arm.hp = arm.max_hp
	if arm == _schlagarm:
		boss.charge_cooldown = maxi(boss.charge_cooldown, LADE_PAUSE)
	kampf._fx(&"beschwoerung", boss, arm)
	kampf.log_line.emit(Loc.pick("%s wächst nach.", "%s grows back.") % arm.display_name)


## Am Körper: was die Arme gerade für ihn bedeuten. An den Armen selbst sagt
## der HP-Balken alles.
func anzeige(kaempfer: Combatant) -> Dictionary:
	if kaempfer != boss or not boss.is_alive():
		return {}
	if _lebt(_schildarm):
		return {"art": &"schildarm", "wert": roundi((1.0 - SCHUTZ_FAKTOR) * 100.0), "max": 100,
			"runden": 0, "warnung": false}
	if boss.stand > 0 and not kampf.taumelt_geplant(boss):
		return {"art": &"offen", "wert": OFFEN_STAND, "max": 0, "runden": 0, "warnung": false}
	return {}


func _lebt(arm: Combatant) -> bool:
	return arm != null and arm.is_alive()


# --- Balance-Sim --------------------------------------------------------------
# Spielweise eines aufmerksamen Menschen: Geht es der Party gut oder ist der
# Boss gebrochen, fällt der Schildarm, sonst der Schlagarm. Im Taumeln
# schlagen alle auf den offenen Körper. Der Schlagarm fällt auch, wenn das in
# dieser Runde noch eine Aufladung beendet.

func sim_ziel(held: Combatant) -> Combatant:
	var schild := _lebt(_schildarm)
	if kampf.taumelt(boss):
		# Der Schildarm zuerst, wenn der Rest danach mehr anrichtet als alle durch ihn hindurch.
		if schild and _schildarm.hp < _sim_erwartet(held) * (1.0 - SCHUTZ_FAKTOR):
			return _schildarm
		return boss
	if _sim_aufladung_brechbar(held):
		return _schlagarm
	if _sim_offen():
		return _schildarm if schild else boss
	return _schlagarm if _lebt(_schlagarm) else boss


## Will die Party den Körper gerade offen haben?
func _sim_offen() -> bool:
	if boss.stand <= 0:
		return true
	var summe := 0.0
	var anzahl := 0
	for held in kampf.players:
		if not held.is_summon:
			summe += float(held.hp) / held.max_hp
			anzahl += 1
	return summe / maxi(1, anzahl) >= (SIM_OFFEN_HP if _lebt(_schildarm) else SIM_SICHER_HP)


func sim_leiste_fest() -> bool:
	return _lebt(_schildarm)


## Der Boss ist gebrochen, und der Schildarm fällt noch in dieser Runde, oder
## der Schlagarm und mit ihm die Aufladung.
func sim_dringend(held: Combatant) -> bool:
	if kampf.taumelt(boss):
		return false
	return _sim_aufladung_brechbar(held) \
		or (boss.stand <= 0 and _lebt(_schildarm) and _sim_erwartet(held) >= _schildarm.hp)


func sim_gegen_aufladung(held: Combatant) -> bool:
	return _sim_aufladung_brechbar(held)


## Flächenschaden soll nicht den Arm fällen, der gerade stehen bleiben soll.
func sim_ohne_flaeche(held: Combatant) -> bool:
	if kampf.taumelt(boss) or _lebt(_schildarm) == _lebt(_schlagarm):
		return false
	var steht := _schildarm if _lebt(_schildarm) else _schlagarm
	return (steht == _schlagarm) == _sim_offen() and steht.hp <= 1.3 * _sim_schlag(held, true)


func _sim_aufladung_brechbar(held: Combatant) -> bool:
	return boss.charge_active and _lebt(_schlagarm) and _sim_erwartet(held) >= _schlagarm.hp * SIM_SICHER


## Erwarteter Schaden gegen einen Arm von diesem Helden und allen, die in dieser
## Runde nach ihm kommen. Der Mensch liest ihn aus der Schadensvorschau.
func _sim_erwartet(held: Combatant) -> float:
	var summe := _sim_schlag(held, true)
	for wer in kampf._queue:
		if wer != held and wer.is_player and not wer.is_summon and wer.is_alive():
			summe += _sim_schlag(wer, false)
	return summe


func _sim_schlag(held: Combatant, greift_an: bool) -> float:
	var eintrag: Array = _schnitt.get(held, [])
	if eintrag.is_empty():
		return 0.03 * boss.max_hp
	if int(eintrag[1]) == 0:
		return 0.0
	var fokus := held.get_status(Enums.Status.FOCUS)
	return float(eintrag[0]) / int(eintrag[1]) * (1.0 if fokus.is_empty() else 1.0 + int(fokus["potency"]) / 100.0) \
		* (1.0 if greift_an else float(eintrag[1]) / int(eintrag[2]))


func zug_beginn(kaempfer: Combatant) -> void:
	var fokus := kaempfer.get_status(Enums.Status.FOCUS)
	_fokus = 1.0 if fokus.is_empty() else 1.0 + int(fokus["potency"]) / 100.0
	_aktion.clear()


func _sim_merken(ziel: Combatant, schaden: int) -> void:
	var faktor := schaden_faktor(null, ziel, false) * kampf.stand_faktor(ziel) * _fokus
	_aktion[ziel] = float(_aktion.get(ziel, 0.0)) + schaden / faktor


func nach_aktion(handelnder: Combatant) -> void:
	if not handelnder.is_player or handelnder.is_summon:
		return
	var eintrag: Array = _schnitt.get(handelnder, [0.0, 0, 0])
	eintrag[2] += 1
	if not _aktion.is_empty():
		eintrag[0] += float(_aktion.values().max())
		eintrag[1] += 1
	_schnitt[handelnder] = eintrag
	_aktion.clear()


# --- Arme ---------------------------------------------------------------------

## Panzerung, Schwächen und Grundtyp wie der Körper, keine Skills.
func _arm_bauen(koerper: Combatant, gestalt: StringName, anteil: float) -> Combatant:
	var werte := StatBlock.new()
	werte.agility = koerper.stats.agility
	var arm := Combatant.create(GrosseBosse.koerper_name(gestalt), werte, false)
	arm.boss_figur = gestalt
	arm.level = koerper.level
	arm.max_hp = maxi(1, roundi(koerper.max_hp * anteil))
	arm.hp = arm.max_hp
	arm.armor = koerper.armor
	arm.magic_resist = koerper.magic_resist
	arm.natur_klasse = koerper.natur_klasse
	arm.is_undead = koerper.is_undead
	arm.element_faktoren = koerper.element_faktoren.duplicate()
	arm.archetype_id = koerper.archetype_id
	arm.sprite = koerper.sprite
	arm.is_summon = true
	arm.summon_turns_left = OHNE_ABLAUF
	arm.loot_mult = 0.0
	arm.xp_mult = 0.0
	return arm


## Ein Einzeltreffer, auf den Provokateur, sonst auf irgendeinen Helden.
func _zuschlagen() -> void:
	var ziele := kampf._treffbare(_schlagarm)
	if ziele.is_empty():
		return
	var ziel: Combatant = ziele[kampf.rng.randi_range(0, ziele.size() - 1)]
	for held in ziele:
		if held.has_status(Enums.Status.PROVOKATION):
			ziel = held
			break
	kampf.basic_attack(_schlagarm, ziel)
