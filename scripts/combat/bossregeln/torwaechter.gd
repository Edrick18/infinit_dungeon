extends BossRegel
## Kampfregel des Letzten Torwächters (GrosseBosse, Ebene 150), „Zwei Arme“:
## Schildarm und Schlagarm sind eigene Ziele neben dem Körper.
## - Solange der Schildarm lebt, nimmt der Körper weniger direkten Schaden. Er
##   greift nie an.
## - Der Schlagarm schlägt jede Runde einen Helden. Nur solange er lebt, lädt
##   der Körper seinen Flächenangriff auf.
## - In Phase 2 und 3 wachsen gefallene Arme nach. Taumelt der Körper, setzen
##   beide mit aus.
##
## Die Arme zählen nicht für den Sieg und geben nichts (is_summon). Sie haben
## keine Standfestigkeit: Treffer auf sie brechen den Körper nicht. Gefallene
## Arme bleiben in der Gegnerliste stehen, damit sie nachwachsen können.

const SCHILDARM_HP := 0.12      ## Anteil der Max-HP des Körpers
const SCHLAGARM_HP := 0.12
const SCHUTZ_FAKTOR := 0.5      ## direkter Schaden am Körper, solange der Schildarm lebt
const SCHLAGARM_SCHADEN := 1.2  ## Stärke und Waffe des Schlagarms, gemessen am Körper
const NACHWACHSEN_HP := 0.7     ## mit so viel ihrer Max-HP wachsen Arme nach
const LADE_PAUSE := 3           ## Züge des Körpers bis zur Aufladung, wenn der Schlagarm nachwächst
const OHNE_ABLAUF := 9999       ## Züge, nach denen ein Arm sich auflöste (nie)
const PHASEN_GRENZEN: Array[float] = [0.66, 0.33]  ## wie Battle._update_boss_phases
const SIM_PHASE_NAH := 0.08     ## Sim: so knapp vor einer Phase lohnt der Schlagarm nicht mehr

var _schildarm: Combatant = null
var _schlagarm: Combatant = null


## Skills und Kombos des Grundtyps, aber ohne solche, die selbst aufladen
## (Seelenernte): Ohne Schlagarm soll es keine Aufladung geben.
func skills(stufe: int) -> Array[Skill]:
	var eigene: Array[Skill] = []
	var basis: StringName = GrosseBosse.BOSSE[&"torwaechter"]["basis"]
	var archetyp := EnemyLibrary.get_archetype(basis)
	if archetyp != null:
		eigene.append_array(archetyp.skill_pool)
	for kombo in EnemyLibrary.kombos_fuer(basis, stufe):
		if not kombo.hat(Enums.SkillModifier.AUFLADEN):
			eigene.append(kombo)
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


func schaden_faktor(_angreifer: Combatant, ziel: Combatant, _geplant: bool) -> float:
	return SCHUTZ_FAKTOR if ziel == boss and _lebt(_schildarm) else 1.0


func phase(wer: Combatant, _nummer: int) -> int:
	if wer == boss:
		_nachwachsen(_schildarm)
		if _nachwachsen(_schlagarm):
			boss.charge_cooldown = maxi(boss.charge_cooldown, LADE_PAUSE)
	return 0


func tod(wer: Combatant) -> bool:
	if not boss.is_alive():
		return false
	if wer == _schildarm:
		kampf.log_line.emit(Loc.pick("Der Schildarm ist zerstört, der Körper nimmt vollen Schaden.",
			"The shield arm is destroyed, the body takes full damage."))
	elif wer == _schlagarm:
		if boss.charge_active:
			boss.charge_active = false
			kampf.log_line.emit(Loc.pick("Der Schlagarm ist zerstört, die Aufladung verfällt.",
				"The striking arm is destroyed, the charge-up fades."))
		else:
			kampf.log_line.emit(Loc.pick("Der Schlagarm ist zerstört, der Körper lädt nicht mehr auf.",
				"The striking arm is destroyed, the body no longer charges up."))
	return false


## Am Körper: was die Arme gerade für ihn bedeuten. An den Armen selbst sagt
## der HP-Balken alles.
func anzeige(kaempfer: Combatant) -> Dictionary:
	if kaempfer != boss or not boss.is_alive():
		return {}
	if _lebt(_schildarm):
		return {"art": &"schildarm", "wert": roundi((1.0 - SCHUTZ_FAKTOR) * 100.0), "max": 100,
			"runden": 0, "warnung": false}
	if _schlagarm != null and not _schlagarm.is_alive():
		return {"art": &"schlagarm", "wert": 0, "max": 100, "runden": 0, "warnung": false}
	return {}


## Schildarm, dann Schlagarm, dann Körper. Im Taumeln alle auf den Körper. Kurz
## vor einer Phase bleibt der Schlagarm stehen, er wüchse gleich nach.
func sim_ziel(_held: Combatant) -> Combatant:
	if kampf.taumelt(boss):
		return boss
	if _lebt(_schildarm):
		return _schildarm
	if _lebt(_schlagarm) and not _phase_nah():
		return _schlagarm
	return boss


func _lebt(arm: Combatant) -> bool:
	return arm != null and arm.is_alive()


func _phase_nah() -> bool:
	var naechste := boss.boss_phase - 1
	if naechste < 0 or naechste >= PHASEN_GRENZEN.size():
		return false
	return float(boss.hp) / boss.max_hp - PHASEN_GRENZEN[naechste] < SIM_PHASE_NAH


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


## Holt einen gefallenen Arm zurück; er handelt ab der nächsten Runde.
func _nachwachsen(arm: Combatant) -> bool:
	if arm == null or arm.is_alive() or not kampf.enemies.has(arm):
		return false
	arm.statuses.clear()
	arm.armor_shred = 0
	arm.hp = maxi(1, roundi(arm.max_hp * NACHWACHSEN_HP))
	kampf._queue.erase(arm)
	kampf._fx(&"beschwoerung", boss, arm)
	kampf.log_line.emit(Loc.pick("%s wächst nach.", "%s grows back.") % arm.display_name)
	return true
