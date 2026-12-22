extends SceneTree
## Balancing-Simulation: spielt Auto-Kämpfe und komplette Dungeon-Läufe
## (Party Level L gegen Stufe T) und druckt eine Ergebnistabelle.
##   godot\Godot_v4.7-stable_win64_console.exe --headless -s scripts/dev/balance_sim.gd
## Kein Test (kein OK/FEHLER) — ein Werkzeug, um Skalierungs-Schrauben zu prüfen.
## Zwei Welten: VERSCHLEISS, URSACHE, PFAD und ECHO spielen die echten Ebenen
## des Haupt-Dungeons (HauptDungeon.karte_fuer). Alle Einzelkampf-Tabellen
## (BOSS, BOSSDIAG, KURVE …) würfeln breit gestreute Karten einer Stufe mit
## Seltenheit und Affixen (CardFactory.make_card), wie Portale sie haben: Sie
## vergleichen Kämpfe, keine Ebenen.
## Env-Schalter: PFAD=1 (Abstieg von Ebene 1 an: Level der Party gegen die
## Stufen-Kurve), PORTAL=1 (Portal-Karten gegen Haupt-Abschnitte), ECHO=1
## (Belohnung und Härte eines Bosses je früherem Sieg), GROSS=1 (Sieg-% gegen
## die zehn großen Bosse mit Namen), VERSCHLEISS=1
## (Verschleiß über einen Abschnitt mit Tränken, Schreinen und Feldzaubern;
## mit VORSPRUNG=-3,0,3 auf anderem Party-Level), URSACHE=1 (welche Gruppen die
## Party vor dem Boss besiegen), BOSS=1 (Boss-Tabelle, mit STUFEN=40,50,60 eigene Stufen),
## BOSSDIAG=1 (Sieg-% je Boss-Typ; NACH=mods gruppiert nach Modifikatoren),
## KURVE=1 (Schaden Party↔Boss pro Runde je Level), SOLO=1 (Schaden je Held allein,
## 6 Runden inkl. Brand/Gift), SKILLS=1 (je Skill, NURBOSS=1 ohne Begleiter),
## PARTY=1, DIAG=1, EXTREME=1. Die Helden spielen wie Spieler (_spieler_zug).

const RUNS_PER_CELL := 60
const BATTLES_PER_RUN := 6  ## normale Kämpfe vor dem Boss
const MAX_TURNS := 400
var _letzte_aktion := ""  ## ZUGDIAG: was der Held zuletzt getan hat
## Belebungselixiere, die eine Sim-Party in einem Bosskampf höchstens einsetzt
## (wie ein vorsorgender Spieler); pro Battle gezählt. Jeder Held trägt so
## viele im Inventar (_elixiere_packen), damit der eingreifen kann, der
## gerade dran ist.
const SIM_ELIXIERE := 2
var _elixiere := {}
var _wiederbelebt := 0  ## GEFAHR: Wiederbelebungen (Zauber + Elixier)
## Kennt die Party die Regel eines großen Bosses (BossRegel.sim_ziel,
## sim_zurueckhalten)? GROSS=1 misst beides.
var _kennt_regel := true
var _kampf_log := false  ## GROSS=1 LAGE=1 LOG=1: Log eines Kampfs ausgeben
var _sofort := 0  ## LAGE: Helden, die eine einzige Gegner-Aktion aus voller HP (ab 90 %) fällt
var _sofort_messen := false
var _brueche := 0  ## GROSS: wie oft ein Boss gebrochen wurde


func _init() -> void:
	print("Party-Level gegen Stufe der Karte — %d Läufe pro Zelle" % RUNS_PER_CELL)
	print("Lauf = %d Kämpfe + Boss ohne Heilung dazwischen, keine Tränke (genauer: VERSCHLEISS=1)" % BATTLES_PER_RUN)
	print("")
	print("  L=Level T=Tier | Einzelkampf% | Lauf geschafft% | Ø Runden/Kampf")
	var pairs := [[1, 1], [3, 3], [5, 5], [8, 8], [12, 12], [5, 3], [5, 8], [10, 13],
			# Endgame-Zellen (Exponential-Skalierung): hält die Balance auch
			# auf hohen Stufen? [Level, Stufe] — Gear = eigenes Level.
			[25, 25], [50, 50], [100, 100], [200, 200],
			# Karte über dem eigenen Stand » muss spürbar wehtun.
			[50, 60], [100, 120]]
	# EXTREME=1: das Level-1000-Ziel gegenrechnen (dauert etwas länger).
	if OS.get_environment("EXTREME") == "1":
		pairs += [[400, 400], [700, 700], [1000, 1000]]
	if OS.get_environment("VERSCHLEISS") == "1":
		_verschleiss()
		quit(0)
		return
	if OS.get_environment("URSACHE") == "1":
		_ursache()
		quit(0)
		return
	# BOSS=1: Gegner-Druck pro Stufe — normale Kämpfe vs. Boss (DQ9-Prinzip:
	# normale Gegner sind Alltag, der Boss ist die Hürde).
	if OS.get_environment("GEFAHR") == "1":
		_gefahr()
		quit(0)
		return
	if OS.get_environment("PFAD") == "1":
		_pfad()
		quit(0)
		return
	if OS.get_environment("PORTAL") == "1":
		_portal_vergleich()
		quit(0)
		return
	if OS.get_environment("ECHO") == "1":
		_echo_tabelle()
		quit(0)
		return
	if OS.get_environment("GROSS") == "1":
		_grosse_bosse()
		quit(0)
		return
	if OS.get_environment("WAFFEN_PARTY") == "1":
		_waffen_party()
		quit(0)
		return
	if OS.get_environment("WAFFEN") == "1":
		_waffen_matrix()
		quit(0)
		return
	if OS.get_environment("ROHWERTE") == "1":
		_rohwerte()
		quit(0)
		return
	if OS.get_environment("ZUGDIAG") == "1":
		_zug_diagnose()
		quit(0)
		return
	if OS.get_environment("SOLO") == "1":
		_solo_schaden()
		quit(0)
		return
	if OS.get_environment("SKILLS") == "1":
		_skill_schaden()
		quit(0)
		return
	if OS.get_environment("KOERPERMESS") == "1":
		_koerper_messen()
		quit(0)
		return
	if OS.get_environment("KURVE") == "1":
		_kurve()
		quit(0)
		return
	if OS.get_environment("BOSSDIAG") == "1":
		_boss_diagnose()
		quit(0)
		return
	if OS.get_environment("BOSS") == "1":
		_boss_tabelle()
		quit(0)
		return
	# PARTY=1: zeigt, womit die Sim-Party auf einigen Leveln antritt.
	if OS.get_environment("PARTY") == "1":
		for lv in [5, 25, 100]:
			_party_zeigen(lv)
	for pair in pairs:
		_simulate_cell(pair[0], pair[1])
	quit(0)


func _simulate_cell(level: int, tier: int) -> void:
	var battle_wins := 0
	var battle_total := 0
	var runs_completed := 0
	var rounds_total := 0

	for i in RUNS_PER_CELL:
		var rng := RandomNumberGenerator.new()
		rng.seed = 100000 + i * 977 + level * 13 + tier
		var card := CardFactory.make_card(tier, rng)
		# Gear entspricht dem eigenen Fortschritt (Level), nicht der Karte.
		var party := _make_party(level, level)
		var run_alive := true

		# Diagnose (per Env DIAG=1): Kennzahlen der ersten Begegnung.
		if i == 0 and OS.get_environment("DIAG") == "1":
			var probe_rng := RandomNumberGenerator.new()
			probe_rng.seed = rng.seed
			var probe := EnemyFactory.make_encounter(card, probe_rng)
			var hero := party[1]  # der Schadens-Held
			var foe := probe[0]
			var battle := Battle.new()
			battle.start(party, probe)
			print("    DIAG Held: HP %d  Rüstung %d  Waffe %d  STR %d » Netto an Gegner: %d" % [
				hero.max_hp, hero.total_armor(), hero.weapon_damage(), hero.stat(&"strength"),
				battle.preview_mitigated(hero, foe,
					float(Battle.BASIC_ATTACK_BASE + hero.stat(&"strength") + hero.weapon_damage()),
					Enums.DamageAxis.PHYSICAL, hero.weapon_subtypes())])
			print("    DIAG Gegner (%s ×%d): HP %d  Rüstung %d  Waffe %d  STR %d » Netto an Held: %d" % [
				foe.display_name, probe.size(), foe.max_hp, foe.armor,
				foe.innate_weapon_damage, foe.stat(&"strength"),
				battle.preview_mitigated(foe, hero,
					float(Battle.BASIC_ATTACK_BASE + foe.stat(&"strength") + foe.weapon_damage()),
					Enums.DamageAxis.PHYSICAL, foe.weapon_subtypes())])

		for battle_index in BATTLES_PER_RUN + 1:
			var is_boss := battle_index == BATTLES_PER_RUN
			var foes := EnemyFactory.make_encounter(card, rng, is_boss)
			var result := _run_battle(party, foes, rng.randi())
			battle_total += 1
			rounds_total += result["rounds"]
			if result["won"]:
				battle_wins += 1
				# Keine Heilung nach dem Kampf (Lutz 2026-11-09): HP/MP und
				# Gefallene bleiben; nur Brand/Gift/Blutung überdauern den Kampf.
				for member in party:
					member.reset_for_battle(false)
			else:
				run_alive = false
				break
		if run_alive:
			runs_completed += 1

	print("  L%2d vs T%2d    |      %5.1f%%  |         %5.1f%%  |  %5.1f" % [
		level, tier,
		100.0 * battle_wins / battle_total,
		100.0 * runs_completed / RUNS_PER_CELL,
		float(rounds_total) / battle_total,
	])


func _run_battle(party: Array[Combatant], foes: Array[Combatant], seed_value: int) -> Dictionary:
	var battle := Battle.new()
	battle.rng.seed = seed_value
	for member in party:
		member.statuses.clear()
	battle.start(party, foes)
	battle.effekt.connect(_bruch_zaehlen)
	var turns := 0
	while not battle.is_over and turns < MAX_TURNS:
		_runde_planen(battle, party)
		var actor := battle.next_turn()
		if actor == null:
			break
		# Gegenspiel wie echte Spieler: kündigt ein Boss seinen Spezialangriff
		# an, geht die Party in Verteidigungshaltung.
		if actor.is_player and not actor.is_summon and _boss_is_charging(battle):
			_gegen_aufladung(battle, actor)
		elif actor.is_player and not actor.is_summon:
			_spieler_zug(battle, actor)
		else:
			battle.ai_take_turn(actor)
		turns += 1
	# Sieg = Kampf vorbei und die Party lebt — geflohene Gegner (Güldene,
	# Metallschleime) zählen wie im Spiel als Sieg, nicht als Niederlage.
	return {"won": battle.is_over and not battle._living(party).is_empty(),
		"rounds": battle.round_number}


func _bruch_zaehlen(daten: Dictionary) -> void:
	var an: Combatant = daten.get("an")
	if daten.get("art") == &"status" and daten.get("status", -1) == Enums.Status.STUN \
			and an != null and an.stand_max > 0 and an.stand <= 0:
		_brueche += 1


## Inventare für diesen Kampf: vor einem Boss trägt jeder Held SIM_ELIXIERE
## Belebungselixiere, sonst keine (die Party wird über Kämpfe hinweg
## wiederverwendet).
func _elixiere_packen(battle: Battle) -> void:
	_elixiere[battle] = SIM_ELIXIERE if battle.has_boss() else 0
	for held in battle.players:
		held.items.clear()
		for i in _elixiere[battle]:
			held.item_einstecken(&"belebungselixier")


## Ein Held spielt wie ein Mensch (im Spiel plant der Spieler selbst — die
## Gegner-KI greift in 40 % der Züge zur Waffe, für einen Magier ein
## wertloser Stabhieb): heilen, wenn jemand angeschlagen ist; fehlende
## Stärkungen und Schwächungen auffrischen; sonst den Angriffs-Skill nutzen.
## Grundangriff nur ohne passendes Mana.
func _spieler_zug(battle: Battle, actor: Combatant) -> void:
	var foes := battle._living(battle.opponents_of(actor))
	if foes.is_empty():
		return
	# Geplanter Schutzwall (steht seit Rundenbeginn): der Zug gehört ihm.
	var schutz := _schutz_skill(actor)
	if schutz != null and actor.has_status(Enums.Status.PROTECT):
		_letzte_aktion = "schutzwall"
		battle.use_skill(actor, schutz, actor)
		return
	# 0. Gefallene zurückholen: Wiederbelebungs-Zauber, sonst ein Elixier.
	var gefallen: Combatant = null
	for ally in battle.allies_of(actor):
		if not ally.is_alive() and not ally.is_summon:
			gefallen = ally
			break
	if gefallen != null:
		for skill in actor.skills:
			for effekt in skill.get_effect_blocks():
				if effekt.status == Enums.Status.REVIVE and actor.mp >= skill.get_mp_cost(actor) \
						and skill.is_valid(actor):
					_letzte_aktion = "wiederbeleben"
					battle.use_skill(actor, skill, actor)
					_wiederbelebt += 1
					return
		if not _elixiere.has(battle):
			_elixiere_packen(battle)
		var vorrat: int = _elixiere[battle]
		if vorrat > 0 and actor.item_nehmen(&"belebungselixier"):
			_elixiere[battle] = vorrat - 1
			_letzte_aktion = "elixier"
			battle.use_consumable(actor, ConsumableLibrary.get_def(&"belebungselixier"), gefallen)
			_wiederbelebt += 1
			return
	var heilen: Array[Skill] = []
	var helfen: Array[Skill] = []
	var schwaechen: Array[Skill] = []
	var angreifen: Array[Skill] = []
	for skill in actor.skills:
		if not (skill.is_valid(actor) and skill.usable_with_weapon(actor)) \
				or actor.mp < skill.get_mp_cost(actor):
			continue
		match Battle.ki_rolle(skill):
			&"heilen": heilen.append(skill)
			&"helfen": helfen.append(skill)
			_:
				var schwaecht := false
				for effekt in skill.get_effect_blocks():
					if effekt.ziel in [EffectBlock.Ziel.ZIEL, EffectBlock.Ziel.ALLE_GEGNER] \
							and effekt.status in Combatant.STUFEN_STATUS:
						schwaecht = true
				if schwaecht:
					schwaechen.append(skill)
				else:
					angreifen.append(skill)
	# 1. Heilen: der am schwersten Verwundete unter 50 %.
	var verwundet := battle._am_meisten_verwundet(actor)
	if not heilen.is_empty() and verwundet != null \
			and float(verwundet.hp) / verwundet.max_hp < Battle.KI_HEILEN_UNTER:
		var skill: Skill = heilen[battle.rng.randi_range(0, heilen.size() - 1)]
		if skill.get_form() != Enums.SkillForm.SELF or verwundet == actor:
			_letzte_aktion = "heilen"
			battle.use_skill(actor, skill, verwundet)
			return
	_letzte_aktion = "buffen"
	# 2. Stärkungen, die gerade fehlen — gegen Bosse bis Stufe 2 (DQ9-Spiel:
	# erst aufbauen, dann zuschlagen).
	var boss := battle.has_boss()
	# Ursachen-Messung: ohne Stärken und Schwächungen in Alltagskämpfen.
	if _alltag_sparsam and not boss:
		helfen.clear()
		schwaechen.clear()
	for skill in helfen:
		if skill.hat_effekt(Enums.Status.PROTECT):
			continue  # Schutzwall wird für die Runde geplant (_runde_planen)
		var ziel := battle._ki_hilfsziel(actor, skill)
		if ziel != null:
			battle.use_skill(actor, skill, ziel)
			return
	if boss:
		for skill in helfen:
			for ally in battle._living(battle.allies_of(actor)):
				if skill.get_form() == Enums.SkillForm.SELF and ally != actor:
					continue
				if _ausbaufaehig(ally, skill):
					battle.use_skill(actor, skill, ally)
					return
	_letzte_aktion = "debuffen"
	# 2b. Entzaubern, sobald ein Gegner ≥ 2 Buff-Stufen trägt (Anführer-Auren).
	for skill in actor.skills:
		var entzaubert := false
		for effekt in skill.get_effect_blocks():
			entzaubert = entzaubert or effekt.status == Enums.Status.ENTZAUBERN
		if not entzaubert or actor.mp < skill.get_mp_cost(actor):
			continue
		for foe in foes:
			if Battle._stufen_summe(foe, Battle.HELDEN_BUFFS) >= 2:
				_letzte_aktion = "entzaubern"
				battle.use_skill(actor, skill, foe)
				return
	# 3. Schwächungen am stärksten Gegner: fehlende zuerst, gegen Bosse bis Stufe 2.
	var haupt := foes[0]
	for foe in foes:
		if foe.max_hp > haupt.max_hp:
			haupt = foe
	var regel := battle.regel if _kennt_regel else null
	var wunsch: Combatant = regel.sim_ziel(actor) if regel != null else null
	if wunsch != null and wunsch.is_alive():
		haupt = wunsch
	else:
		wunsch = null
	for skill in schwaechen:
		for effekt in skill.get_effect_blocks():
			if effekt.status in Combatant.STUFEN_STATUS and not haupt.has_status(effekt.status):
				battle.use_skill(actor, skill, haupt)
				return
	if boss:
		for skill in schwaechen:
			if _ausbaufaehig(haupt, skill):
				battle.use_skill(actor, skill, haupt)
				return
	# 3b. Brechen und entladen: wer zum Brechen nicht gebraucht wird, sammelt.
	# Ebenso, wenn die Regel eines großen Bosses gerade zum Warten rät.
	if _sammeln(battle, actor) or (regel != null and regel.sim_zurueckhalten(actor)):
		var fokus := actor.get_status(Enums.Status.FOCUS)
		if fokus.is_empty() or int(fokus["potency"]) < Battle.FOCUS_MAX:
			_letzte_aktion = "konzentrieren"
			battle.concentrate(actor)
		else:
			_letzte_aktion = "verteidigen"
			battle.defend(actor)
		return
	# 4. Angreifen: Skill, solange das Mana reicht (Waffen-Skills kosten seit
	# der MP-Formel 1 MP + 3 % der Max-MP — Sparen lohnt sich nicht mehr).
	if not angreifen.is_empty():
		# Wie ein Spieler mit Element-Wissen: Schwächen bevorzugen, Resistenzen meiden.
		var passend: Array[Skill] = []
		var neutral: Array[Skill] = []
		for skill in angreifen:
			var element := skill.get_element()
			var faktor := haupt.element_faktor(element.element) if element != null else 1.0
			if faktor > 1.0:
				passend.append(skill)
			elif faktor >= 1.0:
				neutral.append(skill)
		var wahl: Array[Skill] = passend if not passend.is_empty() else 			(neutral if not neutral.is_empty() else angreifen)
		var skill: Skill = wahl[battle.rng.randi_range(0, wahl.size() - 1)]
		_letzte_aktion = "skill"
		battle.use_skill(actor, skill, wunsch if wunsch != null else battle._ki_angriffsziel(actor, skill, foes))
		return
	_letzte_aktion = "grundangriff"
	battle.basic_attack(actor, wunsch if wunsch != null else foes[battle.rng.randi_range(0, foes.size() - 1)])


## Hat `ziel` einen Stufen-Effekt des Skills noch unter Stufe 2?
func _ausbaufaehig(ziel: Combatant, skill: Skill) -> bool:
	for effekt in skill.get_effect_blocks():
		if effekt.status in Combatant.STUFEN_STATUS:
			var eintrag := ziel.get_status(effekt.status)
			if eintrag.is_empty() or int(eintrag.get("stufe", 0)) < Combatant.STUFEN_MAX:
				return true
	return false


## Der Boss lädt auf: wer den Schutzwall für die Runde geplant hat, setzt
## ihn ein, alle anderen gehen in Verteidigung.
func _gegen_aufladung(battle: Battle, actor: Combatant) -> void:
	var skill := _schutz_skill(actor)
	if skill != null and actor.has_status(Enums.Status.PROTECT):
		battle.use_skill(actor, skill, actor)
		return
	battle.defend(actor)


func _schutz_skill(actor: Combatant) -> Skill:
	for skill in actor.skills:
		if skill.hat_effekt(Enums.Status.PROTECT) and actor.mp >= skill.get_mp_cost(actor) \
				and skill.is_valid(actor) and skill.usable_with_weapon(actor):
			return skill
	return null


## Vor jeder neuen Runde (wie die Befehlsphase): lädt ein Boss auf oder ist
## ein Verbündeter unter 35 % HP, plant der Tank den Schutzwall — er steht
## dann ab Rundenbeginn; seinen Zug verbraucht er dafür.
## Gegen Bosse mit Standfestigkeit sammeln statt schlagen: die Leiste ist schon
## leer (das Fenster kommt), oder die Helden, die in dieser Runde noch dran sind,
## leeren sie allein. Im Taumeln schlagen alle zu.
func _sammeln(battle: Battle, actor: Combatant) -> bool:
	# Zwei Bosskörper: Taumelt einer, wird zugeschlagen.
	for gegner in battle._living(battle.opponents_of(actor)):
		if battle.taumelt(gegner):
			return false
	for gegner in battle._living(battle.opponents_of(actor)):
		if gegner.stand_max <= 0 or battle.taumelt(gegner):
			continue
		if gegner.stand <= 0:
			return true
		var spaeter := 0
		for wer in battle._queue:
			if wer != actor and wer.is_player and not wer.is_summon and wer.is_alive():
				# Wen die Regel des großen Bosses auf Arm, Kokon oder Diener
				# schickt, der hilft nicht beim Brechen.
				var wunsch: Combatant = battle.regel.sim_ziel(wer) if battle.regel != null and _kennt_regel else null
				if wunsch == null or wunsch == gegner:
					spaeter += wer.weapon_hit_count()
		return spaeter >= gegner.stand
	return false


func _runde_planen(battle: Battle, party: Array[Combatant]) -> void:
	if not battle._queue.is_empty():
		return
	# Schützen, wenn der Boss auflädt — oder ein Verbündeter kurz vorm Umfallen ist.
	var noetig := _boss_is_charging(battle)
	for held in party:
		if held.is_alive() and _schutz_skill(held) == null and float(held.hp) / held.max_hp < 0.35:
			noetig = true
	if not noetig:
		return
	for held in party:
		var skill: Skill = _schutz_skill(held) if held.is_alive() else null
		if skill != null:
			battle.schutz_vormerken(held, skill, held)
			return


func _boss_is_charging(battle: Battle) -> bool:
	for enemy in battle.enemies:
		if enemy.is_alive() and enemy.charge_active:
			return true
	return false


## Typische 4er-Party (Skillbau 3.0, 2026-10-15): Tank, Axt-Kämpfer, Magier,
## Heiler. Je Held: Stat-Gewichte, Ausrüstung, Waffen-Training (der Reihe
## nach) und Skill-Rezepte (Reihenfolge = Wichtigkeit).
## Axt: wie ein Spieler baut — der dickste Hieb (Raserei, sonst Überladung)
## mit Blutung und Hinrichtung, ein Flächenhieb und ein Hieb mit Kampfrausch.
## Heiler-Rolle (Lutz): heilen, Helden stärken, Gegner schwächen — eigener
## Schaden ist Nebensache.
const PARTY_BAU := [
	{"name": "Tank", "gewichte": {&"vitality": 0.5, &"strength": 0.3, &"agility": 0.2},
		"ausruestung": [&"schwert", &"schild", &"ruestung_schwer", &"helm_schwer",
			&"handschuhe_schwer", &"stiefel_schwer", &"ring", &"ring", &"amulett"],
		"training": [&"schild", &"schwert"],
		"rezepte": [
			[&"src_koerper", &"form_self", &"eff_protect"],
			[&"src_weapon", &"tech_konter", &"mod_wucht"],
			[&"src_weapon", &"tech_duellstoss", &"mod_praezision"],
		]},
	{"name": "Axt", "gewichte": {&"strength": 0.5, &"agility": 0.3, &"vitality": 0.2},
		"ausruestung": [&"axt", &"ruestung_mittel", &"helm_leicht",
			&"handschuhe_leicht", &"stiefel_leicht", &"ring", &"ring", &"amulett"],
		"training": [&"axt", &"bogen"],
		"rezepte": [
			[&"src_weapon", &"tech_ax_overload2", &"mod_overload", &"tech_klaffende_wunde",
				&"tech_kopfspalter", &"mod_praezision", &"mod_schwachstelle"],
			[&"src_weapon", &"form_aoe", &"mod_wucht", &"tech_klaffende_wunde", &"mod_overload"],
			[&"src_weapon", &"tech_kampfrausch", &"tech_klaffende_wunde", &"mod_praezision"],
			[&"src_weapon", &"elem_fire", &"mod_treffer"],
		]},
	{"name": "Magier", "gewichte": {&"intelligence": 0.5, &"spirit": 0.3, &"vitality": 0.2},
		"ausruestung": [&"offensivstab", &"zauberbuch", &"robe_schaden", &"helm_leicht",
			&"handschuhe_leicht", &"stiefel_leicht", &"ring", &"ring", &"amulett"],
		"training": [&"offensivstab", &"heiligstab"],
		"rezepte": [
			[&"src_spell", &"elem_fire", &"form_aoe", &"tech_elementfokus", &"mod_overload"],
			[&"src_spell", &"elem_ice", &"mod_praezision", &"mod_overload"],
			[&"src_spell", &"elem_lightning", &"mod_treffer", &"mod_ziel_wechsel"],
		]},
	{"name": "Heiler", "gewichte": {&"spirit": 0.5, &"intelligence": 0.3, &"vitality": 0.2},
		"ausruestung": [&"heiligstab", &"relikt", &"robe_heil", &"helm_leicht",
			&"handschuhe_leicht", &"stiefel_leicht", &"ring", &"ring", &"amulett"],
		"training": [&"heiligstab", &"offensivstab"],
		"rezepte": [
			[&"src_spell", &"elem_holy", &"form_ally", &"mod_vollheilung"],
			[&"src_spell", &"form_aoe", &"eff_weaken", &"eff_ruestung_schwaechen", &"eff_slow"],
			[&"src_spell", &"elem_holy", &"form_aura", &"eff_regen"],
			[&"src_spell", &"form_aura", &"eff_def_up", &"eff_atk_up"],
			[&"src_spell", &"form_aura", &"eff_magieschild", &"eff_elementschutz"],
			[&"src_spell", &"form_aoe", &"eff_magiebruch", &"eff_elementschwaeche"],
			[&"src_spell", &"form_aoe", &"eff_entzaubern"],
			[&"src_spell", &"form_ally", &"eff_revive"],
		]},
]


## Die Party aus PARTY_BAU auf Level L: volle Ausrüstung auf eigenem Level
## (Selten mit zufälligen Affixen), Waffen-Training in die eigene Waffe,
## Skills nur aus freigeschalteten Klötzen innerhalb der Sockel.
## Gear-Level = `tier`.
func _make_party(level: int, tier: int) -> Array[Combatant]:
	var gear_rng := RandomNumberGenerator.new()
	# GEARMIX=1: je Kampf eine andere Ausrüstung (Mittel über viele Würfe
	# statt eines einzigen Gear-Satzes je Stufe).
	gear_rng.seed = level * 7919 + tier + _gear_salz * 104729

	var party: Array[Combatant] = []
	for bau: Dictionary in PARTY_BAU:
		var held := _hero(bau["name"], level, bau["gewichte"])
		_ausruesten(held, tier, gear_rng, bau["ausruestung"])
		_trainieren(held, bau["training"])
		held.skills = _skills(held, bau["rezepte"])
		party.append(held)

	# GEARWAHL=n: je Slot n Würfe, behalten wird der mit den meisten
	# Skill-Affixen, die auf die eigenen Skills passen (wie ein Spieler, der
	# Beute nach seinem Build sortiert). Ohne Skill-Affixe bleibt der erste Wurf.
	for held in party:
		if _gear_wahl > 1:
			_gear_waehlen(held, gear_rng, _gear_wahl)
		held.recompute_derived()
		held.hp = held.max_hp
		held.mp = held.max_mp
	return party


func _gear_waehlen(held: Combatant, rng: RandomNumberGenerator, wahl: int) -> void:
	for slot in held.equipment.keys():
		var bestes: ItemInstance = held.equipment[slot]
		var beste_passung := _passung(held, bestes)
		for k in wahl - 1:
			var kandidat := ItemInstance.new()
			kandidat.base = bestes.base
			kandidat.item_level = bestes.item_level
			kandidat.rarity = bestes.rarity
			LootGenerator.apply_random_affixes(kandidat, rng)
			var passung := _passung(held, kandidat)
			if passung > beste_passung:
				bestes = kandidat
				beste_passung = passung
		held.equipment[slot] = bestes


## Zahl der Skill-Affixe des Items, die auf mindestens einen Skill passen.
func _passung(held: Combatant, item: ItemInstance) -> int:
	var n := 0
	for affix in item.affixes:
		if not affix.ist_skill_affix():
			continue
		for skill in held.skills:
			if skill.passt_bezug(affix.klotz_bezug):
				n += 1
				break
	return n


## Alle Skillpunkte in die Gattungen (der Reihe nach, je höchstens 100);
## die Meisterschaft des ersten vollen Baums kommt in den Slot.
func _trainieren(hero: Combatant, gattungen: Array) -> void:
	hero.skill_points = Combatant.skill_punkte_bis(hero.level)
	for gattung in gattungen:
		hero.invest_point(gattung, mini(100, hero.skill_points))
	for gattung in gattungen:
		if hero.invested(gattung) >= 100:
			hero.meisterschaft = gattung
			break


## Skills wie ein Spieler sie bauen würde: pro Rezept nur Klötze, die schon
## freigeschaltet sind, und nur so viele, wie Sockel da sind (Reihenfolge =
## Wichtigkeit). Rezepte ohne Quelle oder ungültige fallen weg.
func _skills(hero: Combatant, rezepte: Array) -> Array[Skill]:
	var result: Array[Skill] = []
	for rezept in rezepte:
		var skill := Skill.new()
		skill.display_name = "Sim"
		for id in rezept:
			var block := BlockLibrary.get_block(id)
			if block == null or skill.blocks.size() >= hero.block_sockets():
				continue
			if not BlockLibrary.is_unlocked(block, hero.level, [], hero):
				continue
			skill.blocks.append(block)
			if not skill.is_valid(hero):
				skill.blocks.pop_back()
		var leer := Battle._is_friendly_form(skill.get_form()) and skill.get_element() == null \
			and skill.get_effect_blocks().is_empty()
		if not skill.get_sources().is_empty() and skill.is_valid(hero) and not leer \
				and result.size() < hero.skill_slots():
			result.append(skill)
	return result


## Ausrüstung auf eigenem Level, Rarität Selten mit zufälligen Affixen.
## Basen, die es auf dem Level noch nicht gibt, fallen weg.
func _ausruesten(hero: Combatant, level: int, rng: RandomNumberGenerator, ids: Array) -> void:
	for id in ids:
		var base := ItemLibrary.get_base(id)
		if base == null or base.min_tier > level:
			continue
		var item := ItemInstance.new()
		item.base = base
		item.item_level = level
		item.rarity = Enums.Rarity.RARE
		LootGenerator.apply_random_affixes(item, rng)
		hero.equip(item)


func _hero(name: String, level: int, weights: Dictionary) -> Combatant:
	var stats := StatBlock.new()
	for stat in StatBlock.STAT_NAMES:
		stats.set(stat, 5)
	# Punkte wie ein fleißiger Spieler: echte Kurve (ab Level 100 wachsend).
	# PREP=1 simuliert zusätzlich eine Wiedergeburt pro 100 Level
	# (+1 Punkt/Level je Leben) — die „alles ausgekitzelt“-Schätzung.
	var rebirths := level / 100 if OS.get_environment("PREP") == "1" else 0
	var points := 0
	for l in range(2, level + 1):
		points += Combatant.stat_points_for_level(l, rebirths)
	var spent := 0
	for stat in weights:
		var share := int(points * weights[stat])
		stats.set(stat, stats.get(stat) + share)
		spent += share
	# Rest in den ersten Gewichts-Stat.
	if spent < points:
		var first: StringName = weights.keys()[0]
		stats.set(first, stats.get(first) + points - spent)
	var hero := Combatant.create(name, stats, true)
	hero.level = level
	hero.peak_level = level  # Sockel und Skill-Slots hängen am Höchstlevel
	return hero


func _party_zeigen(level: int) -> void:
	print("  Party auf Level %d:" % level)
	for held in _make_party(level, level):
		var skills: Array[String] = []
		for skill in held.skills:
			var ids: Array[String] = []
			for block in skill.blocks:
				ids.append(String(block.id))
			skills.append("+".join(ids))
		print("    %-7s HP %6d MP %5d  Sockel %d  Training %s  Skills: %s" % [held.display_name, held.max_hp,
			held.max_mp, held.block_sockets(), held.weapon_invest, " | ".join(skills)])



const BOSS_STUFEN := [1, 5, 10, 20, 30, 50, 75, 100, 125, 150, 200]
const BOSS_LAEUFE := 40
var _gear_salz := 0  ## GEARMIX=1: Kampf-Index als Gear-Seed-Zusatz
var _gear_wahl := maxi(1, int(OS.get_environment("GEARWAHL")))  ## GEARWAHL=n: Würfe je Slot


## Pro Stufe T (Party-Level = T): normale Kämpfe (Sieg-%, HP-Verlust
## der Party) und der Boss der Karte (letzte Ebene) aus voller Gesundheit —
## einmal auf gleichem Level, einmal mit 10 Leveln Vorsprung (Farmen).
func _boss_tabelle() -> void:
	print("Stufe | normal: Sieg  HP-Verlust | Boss gleiches Lv | Boss +10 Lv | Boss +25 Lv | Ø Runden Boss")
	# STUFEN=40,45,50: eigene Stufen statt der Standard-Liste.
	var stufen: Array = BOSS_STUFEN
	if OS.get_environment("STUFEN") != "":
		stufen = Array(OS.get_environment("STUFEN").split(",")).map(func(t): return int(t))
	for stufe in stufen:
		# BOSSNUR=1: nur der Boss auf gleichem Level (schneller Vorher/Nachher-Vergleich).
		if OS.get_environment("BOSSNUR") == "1":
			print("%5d | Boss gleiches Lv %5.1f %%" % [stufe, _kaempfe(stufe, stufe, true)["sieg"] * 100.0])
			continue
		var normal := _kaempfe(stufe, stufe, false)
		var boss := _kaempfe(stufe, stufe, true)
		var boss_plus := _kaempfe(stufe + 10, stufe, true)
		var boss_plus25 := _kaempfe(stufe + 25, stufe, true)
		print("%5d | %9.0f %%  %8.0f %% | %13.0f %% | %9.0f %% | %9.0f %% | %6.1f" % [stufe,
			normal["sieg"] * 100.0, normal["verlust"] * 100.0, boss["sieg"] * 100.0,
			boss_plus["sieg"] * 100.0, boss_plus25["sieg"] * 100.0, boss["runden"]])


## BOSS_LAEUFE Kämpfe einer Sorte aus voller Gesundheit. Gibt Sieg-Anteil,
## mittleren HP-Verlust der Party (bei Siegen) und Runden zurück.
func _kaempfe(level: int, stufe: int, boss: bool) -> Dictionary:
	var siege := 0
	var verlust := 0.0
	var runden := 0
	var laeufe := int(OS.get_environment("LAEUFE")) if OS.get_environment("LAEUFE") != "" else BOSS_LAEUFE
	for i in laeufe:
		var rng := RandomNumberGenerator.new()
		rng.seed = 900000 + i * 613 + stufe * 17 + (1 if boss else 0)
		var card := CardFactory.make_card(stufe, rng)
		_gear_salz = i if OS.get_environment("GEARMIX") == "1" else 0
		var party := _make_party(level, level)
		var hp_vorher := 0
		for held in party:
			hp_vorher += held.max_hp
		var foes := EnemyFactory.make_encounter(card, rng, boss, _alte_boss_ebene(card) if boss else 0)
		var ergebnis := _run_battle(party, foes, rng.randi())
		runden += int(ergebnis["rounds"])
		if ergebnis["won"]:
			siege += 1
			var hp_nachher := 0
			for held in party:
				hp_nachher += maxi(0, held.hp)
			verlust += 1.0 - float(hp_nachher) / hp_vorher
	_gear_salz = 0
	return {"sieg": float(siege) / laeufe, "verlust": verlust / maxi(1, siege),
		"runden": float(runden) / laeufe}


## BOSSDIAG=1 (STUFEN=30,50,75): Sieg-% pro Boss-Typ auf gleichem Level —
## zeigt, welcher Boss eine Stufe leicht oder schwer macht.
func _boss_diagnose() -> void:
	var stufen: Array = [30, 50, 75]
	if OS.get_environment("STUFEN") != "":
		stufen = Array(OS.get_environment("STUFEN").split(",")).map(func(t): return int(t))
	for stufe in stufen:
		var je_boss := {}
		for i in 120:
			var rng := RandomNumberGenerator.new()
			rng.seed = 900000 + i * 613 + stufe * 17 + 1
			var card := CardFactory.make_card(stufe, rng)
			var party := _make_party(stufe, stufe)
			var foes := EnemyFactory.make_encounter(card, rng, true, _alte_boss_ebene(card))
			var name := String(foes[0].archetype_id)
			if OS.get_environment("NACH") == "mods":
				name = "%d Modifikatoren, %d Begleiter" % [card.modifier_ids.size(), foes.size() - 1]
			var info: Dictionary = je_boss.get(name, {"n": 0, "sieg": 0, "hp": 0, "str": 0, "runden": 0})
			info["n"] += 1
			info["hp"] += foes[0].max_hp
			info["str"] += maxi(foes[0].stats.strength, foes[0].stats.intelligence)
			var ergebnis := _run_battle(party, foes, rng.randi())
			info["runden"] += int(ergebnis["rounds"])
			if ergebnis["won"]:
				info["sieg"] += 1
			je_boss[name] = info
		var party_hp := 0
		for held in _make_party(stufe, stufe):
			party_hp += held.max_hp
		print("Stufe %d (Party-HP gesamt %d):" % [stufe, party_hp])
		for name in je_boss:
			var info: Dictionary = je_boss[name]
			print("  %-40s %3d Kämpfe  Sieg %3.0f %%  Ø HP %7d  Ø STR/INT %5d  Ø Runden %4.1f" % [name, info["n"],
				100.0 * info["sieg"] / info["n"], info["hp"] / info["n"], info["str"] / info["n"],
				float(info["runden"]) / info["n"]])


## KURVE=1: Wer wächst schneller? Pro Level ein nackter Boss (ohne Karten-
## Modifikatoren, ohne Begleiter) gegen die Party, 3 Runden lang:
## Party-Schaden in % der Boss-HP pro Runde und Boss-Schaden in % der Party-HP.
func _kurve() -> void:
	print("Level | Party » Boss %HP/Runde | Boss » Party %HP/Runde | Sockel | Bäume | Party-HP/Welt | Boss-HP/Welt")
	for level in [10, 20, 25, 30, 35, 40, 45, 50, 55, 60, 70, 80, 90, 100]:
		var aus := 0.0
		var ein := 0.0
		var boss_hp := 0.0
		var party_hp := 0.0
		var n := 30
		var je_held := {}
		for i in n:
			var rng := RandomNumberGenerator.new()
			rng.seed = 700000 + i * 131 + level
			var card := CardFactory.make_card(level, rng)
			card.modifier_ids.clear()
			card.card_affix_ids.clear()
			card.card_rarity = Enums.Rarity.COMMON
			card.legendary = false
			var foes := EnemyFactory.make_encounter(card, rng, true, _alte_boss_ebene(card))
			var boss := foes[0]
			var nur_boss: Array[Combatant] = [boss]
			var party := _make_party(level, level)
			var hp_party := 0
			for held in party:
				hp_party += held.max_hp
			var battle := Battle.new()
			battle.rng.seed = rng.randi()
			battle.start(party, nur_boss)
			var zuege := 0
			while not battle.is_over and battle.round_number <= 3 and zuege < 200:
				_runde_planen(battle, party)
				var actor := battle.next_turn()
				if actor == null:
					break
				var vorher := boss.hp
				if actor.is_player and not actor.is_summon:
					_spieler_zug(battle, actor)
				else:
					battle.ai_take_turn(actor)
				var wer := actor.display_name if actor.is_player else "Rest"
				je_held[wer] = je_held.get(wer, 0.0) + float(vorher - maxi(0, boss.hp)) / boss.max_hp
				zuege += 1
			var runden := maxf(1.0, battle.round_number - 1)
			var rest := 0
			for held in party:
				rest += maxi(0, held.hp)
			aus += (1.0 - float(maxi(0, boss.hp)) / boss.max_hp) / runden
			ein += (1.0 - float(rest) / hp_party) / runden
			boss_hp += boss.max_hp
			party_hp += hp_party
		var anteile: Array[String] = []
		for name in je_held:
			anteile.append("%s %.0f" % [name, 100.0 * je_held[name] / n / 3.0])
		print("      " + "  ".join(anteile))
		var probe := _make_party(level, level)[1]
		var welt := Scaling.factor(level)
		print("%5d | %20.1f %% | %20.1f %% | %6d | %s | %13.0f | %12.0f" % [level, 100.0 * aus / n, 100.0 * ein / n,
			probe.block_sockets(), probe.weapon_invest, party_hp / n / welt, boss_hp / n / welt])


## SKILLS=1: Ø Schaden jedes Party-Skills (und des Grundangriffs) gegen einen
## nackten Boss, in % seiner HP — plus MP-Kosten in % der eigenen MP.
func _skill_schaden() -> void:
	var stufen := [10, 30, 50, 100]
	if OS.get_environment("STUFEN") != "":
		stufen = Array(OS.get_environment("STUFEN").split(",")).map(func(t): return int(t))
	# NORMAL=1: normale Begegnungen statt Boss (Spieltest 2026-10-22: Flächen-Brand).
	var boss := OS.get_environment("NORMAL") != "1"
	for level in stufen:
		print("Level %d:" % level)
		var party := _make_party(level, level)
		for held in party:
			var zeilen: Array = [["Grundangriff", null]]
			for skill in held.skills:
				var ids: Array[String] = []
				for block in skill.blocks:
					ids.append(String(block.id).trim_prefix("src_").trim_prefix("elem_").trim_prefix("mod_").trim_prefix("tech_").trim_prefix("form_").trim_prefix("eff_"))
				zeilen.append(["+".join(ids), skill])
			for zeile in zeilen:
				var summe := 0.0
				var n := 20
				var mp := 0
				for i in n:
					var rng := RandomNumberGenerator.new()
					rng.seed = 500000 + i * 71 + level
					var card := CardFactory.make_card(level, rng)
					card.modifier_ids.clear()
					card.card_affix_ids.clear()
					card.card_rarity = Enums.Rarity.COMMON
					card.legendary = false
					var foes := EnemyFactory.make_encounter(card, rng, boss, _alte_boss_ebene(card) if boss else 0)
					if OS.get_environment("NURBOSS") == "1":
						foes = [foes[0]]
					var neu_party := _make_party(level, level)
					var ich: Combatant = neu_party[party.find(held)]
					var battle := Battle.new()
					battle.rng.seed = rng.randi()
					battle.start(neu_party, foes)
					var vorher := 0
					for f in foes:
						vorher += f.hp
					var skill: Skill = null
					if zeile[1] != null:
						skill = ich.skills[held.skills.find(zeile[1])]
					if skill == null:
						battle.basic_attack(ich, foes[0])
					else:
						mp = skill.get_mp_cost(ich)
						var ziel: Combatant = foes[0]
						if Battle._is_friendly_form(skill.get_form()):
							ziel = ich
						battle.use_skill(ich, skill, ziel)
					# Vier Gegnerzüge: Brand/Gift ticken mit (ohne Gegner-Aktion).
					for runde in 4:
						for f in foes:
							if f.is_alive():
								battle._process_turn_start(f)
					var nachher := 0
					for f in foes:
						nachher += maxi(0, f.hp)
					summe += float(vorher - nachher) / foes[0].max_hp
				print("    %-7s %-48s %6.1f %% Boss-HP   MP %5d (%4.1f %% der MP)" % [held.display_name, zeile[0],
					100.0 * summe / n, mp, 100.0 * mp / maxi(1, held.max_mp)])


## SOLO=1: Jeder Held allein, 6 Runden gegen einen Boss, der stillhält —
## Ø Boss-HP pro Runde inkl. Brand/Gift, mit echtem Mana-Verbrauch und
## Axt-Erschöpfung. Die ehrliche Schadens-Rangliste der Rollen.
func _solo_schaden() -> void:
	const RUNDEN := 6
	for level in [10, 30, 50, 75, 100]:
		var zeile: Array[String] = []
		for index in 4:
			var summe := 0.0
			var name := ""
			var n := 20
			for i in n:
				var rng := RandomNumberGenerator.new()
				rng.seed = 300000 + i * 97 + level
				var card := CardFactory.make_card(level, rng)
				card.modifier_ids.clear()
				card.card_affix_ids.clear()
				card.card_rarity = Enums.Rarity.COMMON
				card.legendary = false
				var boss := EnemyFactory.make_encounter(card, rng, true, _alte_boss_ebene(card))[0]
				boss.max_hp *= 50  # überlebt sicher, Prozente rechnen auf die echte HP
				boss.hp = boss.max_hp
				var held: Combatant = _make_party(level, level)[index]
				name = held.display_name
				var allein: Array[Combatant] = [held]
				var gegner: Array[Combatant] = [boss]
				var battle := Battle.new()
				battle.rng.seed = rng.randi()
				battle.start(allein, gegner)
				var zuege := 0
				while not battle.is_over and battle.round_number <= RUNDEN and zuege < 100:
					_runde_planen(battle, allein)
					var actor := battle.next_turn()
					if actor == null:
						break
					if actor == held:
						_spieler_zug(battle, held)
					zuege += 1
				summe += float(boss.max_hp - boss.hp) / (boss.max_hp / 50.0) / RUNDEN
			zeile.append("%s %5.1f %%" % [name, 100.0 * summe / n])
		print("Level %3d:  %s" % [level, "   ".join(zeile)])


## ZUGDIAG=1: Wohin gehen die Runden in ECHTEN Bosskämpfen? Pro Level:
## Boss-HP gegenüber dem nackten Boss (Modifikatoren/Karten-Rarität),
## Schadensanteil auf Boss vs. Begleiter, und was die Helden-Züge tun.
func _zug_diagnose() -> void:
	for level in [30, 50, 100]:
		var zaehler := {}
		var hp_echt := 0.0
		var hp_nackt := 0.0
		var auf_boss := 0.0
		var auf_rest := 0.0
		var runden := 0
		var n := 40
		for i in n:
			var rng := RandomNumberGenerator.new()
			rng.seed = 900000 + i * 613 + level * 17 + 1
			var card := CardFactory.make_card(level, rng)
			var party := _make_party(level, level)
			var foes := EnemyFactory.make_encounter(card, rng, true, _alte_boss_ebene(card))
			var boss := foes[0]
			hp_echt += boss.max_hp
			var nackt_rng := RandomNumberGenerator.new()
			nackt_rng.seed = 1
			hp_nackt += EnemyFactory.boss_hp_faktor(level + _alte_boss_ebene(card) / 3) \
				* EnemyFactory.build(EnemyLibrary.get_archetype(boss.archetype_id), level + _alte_boss_ebene(card) / 3,
					nackt_rng, [], card.biome).max_hp
			var battle := Battle.new()
			battle.rng.seed = rng.randi()
			for member in party:
				member.statuses.clear()
			battle.start(party, foes)
			var zuege := 0
			while not battle.is_over and zuege < MAX_TURNS:
				var vorher := {}
				for f in battle.enemies:
					vorher[f] = f.hp
				_runde_planen(battle, party)
				var actor := battle.next_turn()
				if actor == null:
					break
				if actor.is_player and not actor.is_summon:
					var art := ""
					if _boss_is_charging(battle):
						art = "verteidigen (Boss lädt)"
						battle.defend(actor)
					else:
						_spieler_zug(battle, actor)
						art = _letzte_aktion
					zaehler[art] = zaehler.get(art, 0) + 1
					for f in vorher:
						var weg := float(vorher[f] - maxi(0, f.hp))
						if f == boss:
							auf_boss += weg / boss.max_hp
						else:
							auf_rest += weg / boss.max_hp
				else:
					battle.ai_take_turn(actor)
				zuege += 1
			runden += battle.round_number
		var summe := 0
		for art in zaehler:
			summe += zaehler[art]
		var teile: Array[String] = []
		for art in zaehler:
			teile.append("%s %.0f %%" % [art, 100.0 * zaehler[art] / summe])
		print("Level %d: Ø %.1f Runden · Boss-HP echt = ×%.2f vom nackten Boss · Helden-Schaden: Boss %.0f %% / Begleiter %.0f %% (in Boss-HP)" % [
			level, float(runden) / n, hp_echt / hp_nackt, 100.0 * auf_boss / n, 100.0 * auf_rest / n])
		print("    Heldenzüge: " + " · ".join(teile))


## ROHWERTE=1: die Bausteine des Schadens je Level, geteilt durch die Welt-
## Kurve (Scaling.factor) — was nicht mitwächst, fällt hier sofort auf.
func _rohwerte() -> void:
	print("Level | Welt  | Axt: STR  Waffe  Roh(Grund) | Magier: INT  Zauber  | Boss: Rüstung  MagRes  HP   (alles ÷ Welt)")
	for level in [10, 30, 50, 75, 100]:
		var party := _make_party(level, level)
		var axt: Combatant = party[1]
		var mage: Combatant = party[2]
		var rng := RandomNumberGenerator.new()
		rng.seed = 42
		var arch := EnemyLibrary.get_archetype(&"troll")
		var boss := EnemyFactory.build(arch, level, rng, [], Enums.Biome.FOREST)
		var w := Scaling.factor(level)
		var roh := Battle.BASIC_ATTACK_BASE + axt.stat(&"strength") + axt.weapon_damage()
		print("%5d | %5.1f | %8.0f %6.0f %10.0f | %11.0f %7.0f | %13.0f %7.0f %6.0f" % [level, w,
			axt.stat(&"strength") / w, axt.weapon_damage() / w, roh / w,
			mage.stat(&"intelligence") / w, mage.spell_damage() / w,
			boss.armor_against(Enums.PhysicalSubtype.SLASH) / w, boss.total_magic_resist() / w,
			boss.max_hp * EnemyFactory.boss_hp_faktor(level) / w])
		print("        Axt: Waffe=%s  Training ×%.2f  Gear-Level %d" % [axt.equipment.get(Enums.EquipSlot.WEAPON).base.id,
			axt.training_weapon_mult(), axt.equipment.get(Enums.EquipSlot.WEAPON).item_level])


## Spieler-Builds je Schadens-Waffe: [Ausrüstung, zweiter Baum, Stat-Gewichte,
## Rezepte (stärkster Skill zuerst; was noch nicht frei ist, fällt weg)].
const WAFFEN_BUILDS := {
	&"schwert": [[&"zweihandschwert"], &"schild",
		{&"strength": 0.5, &"agility": 0.3, &"vitality": 0.2}, [
		[&"src_weapon", &"tech_sw_meister", &"tech_duellmeister", &"tech_duellstoss", &"tech_schwertkunst",
			&"mod_praezision", &"mod_overload", &"mod_schwachstelle"],
		[&"src_weapon", &"tech_klingentanz", &"mod_treffer", &"mod_treffer", &"mod_overload"],
		[&"src_weapon", &"tech_kampfruf", &"mod_praezision", &"mod_overload"]]],
	&"dolch": [[&"dolch", &"dolch"], &"bogen",
		{&"strength": 0.5, &"agility": 0.3, &"vitality": 0.2}, [
		[&"src_weapon", &"tech_serienschlag", &"tech_blutung", &"tech_giftklinge", &"tech_meucheln",
			&"mod_praezision", &"mod_overload"],
		[&"src_weapon", &"tech_do_execute2", &"tech_hinterhalt", &"tech_schwachpunkt", &"mod_overload"],
		[&"src_weapon", &"elem_fire", &"tech_elementklinge", &"mod_treffer"]]],
	&"axt": [[&"zweihandaxt"], &"bogen",
		{&"strength": 0.5, &"agility": 0.3, &"vitality": 0.2}, [
		[&"src_weapon", &"tech_ax_overload2", &"mod_overload", &"tech_klaffende_wunde",
			&"tech_kopfspalter", &"mod_praezision", &"mod_schwachstelle"],
		[&"src_weapon", &"form_aoe", &"mod_wucht", &"tech_klaffende_wunde", &"mod_overload"],
		[&"src_weapon", &"tech_kampfrausch", &"tech_klaffende_wunde", &"mod_praezision"]]],
	&"stumpf": [[&"kriegshammer"], &"schild",
		{&"strength": 0.5, &"agility": 0.3, &"vitality": 0.2}, [
		[&"src_weapon", &"tech_zermalmen", &"tech_st_riss2", &"tech_ruestungsriss", &"mod_overload",
			&"mod_praezision", &"mod_schwachstelle"],
		[&"src_weapon", &"tech_st_stun2", &"eff_stun", &"mod_overload"],
		[&"src_weapon", &"form_aoe", &"mod_wucht"]]],
	&"bogen": [[&"bogen", &"koecher"], &"dolch",
		{&"strength": 0.5, &"agility": 0.3, &"vitality": 0.2}, [
		[&"src_weapon", &"tech_volltreffer", &"tech_scharfschuetze", &"tech_adlerauge", &"tech_zielen",
			&"mod_praezision", &"tech_markieren", &"mod_overload"],
		[&"src_weapon", &"tech_giftpfeil", &"mod_treffer", &"mod_overload"],
		[&"src_weapon", &"tech_markieren", &"mod_overload"]]],
	&"armbrust": [[&"armbrust", &"koecher"], &"dolch",
		{&"strength": 0.5, &"agility": 0.3, &"vitality": 0.2}, [
		[&"src_weapon", &"tech_schwerer_bolzen", &"tech_ar_pierce3", &"tech_ar_pierce2", &"tech_widerhaken",
			&"tech_brandbolzen", &"mod_praezision", &"mod_overload"],
		[&"src_weapon", &"tech_markierbolzen", &"mod_overload"],
		[&"src_weapon", &"form_aoe", &"mod_wucht"]]],
	&"offensivstab": [[&"offensivstab", &"zauberbuch"], &"heiligstab",
		{&"intelligence": 0.5, &"spirit": 0.3, &"vitality": 0.2}, [
		[&"src_spell", &"elem_fire", &"form_aoe", &"tech_elementfokus", &"mod_overload", &"tech_echo",
			&"tech_os_meister"],
		[&"src_spell", &"elem_ice", &"mod_praezision", &"mod_overload", &"tech_konzentration"],
		[&"src_spell", &"elem_lightning", &"mod_treffer", &"mod_ziel_wechsel", &"mod_overload"]]],
}


func _waffen_held(familie: StringName, level: int) -> Combatant:
	var bau: Array = WAFFEN_BUILDS[familie]
	var held := _hero(String(familie), level, bau[2])
	var rng := RandomNumberGenerator.new()
	rng.seed = level * 7919 + 5
	_ausruesten(held, level, rng, bau[0] + [&"ruestung_mittel", &"helm_leicht", &"handschuhe_leicht",
		&"stiefel_leicht", &"ring", &"ring", &"amulett"])
	_trainieren(held, [familie, bau[1]])
	held.skills = _skills(held, bau[3])
	held.recompute_derived()
	held.hp = held.max_hp
	held.mp = held.max_mp
	return held


## WAFFEN=1: jede Schadens-Waffe mit Spieler-Build allein gegen einen Boss,
## der stillhält — Ø Runden, bis er fällt (echte HP, Hinrichtung greift),
## inkl. Brand/Gift/Blutung, Mana-Verbrauch und Waffen-Eigenheiten.
func _waffen_matrix() -> void:
	const RUNDEN := 60
	var stufen: Array = [10, 30, 50, 75, 100]
	if OS.get_environment("STUFEN") != "":
		stufen = Array(OS.get_environment("STUFEN").split(",")).map(func(t): return int(t))
	var kopf := "Waffe        "
	for level in stufen:
		kopf += " | Lv %3d" % level
	print(kopf + "   (Ø Runden, bis der Boss allein fällt — kleiner = stärker)")
	for familie in WAFFEN_BUILDS:
		var zeile := "%-12s " % familie
		for level in stufen:
			var summe := 0.0
			var n := 16
			for i in n:
				var rng := RandomNumberGenerator.new()
				rng.seed = 300000 + i * 97 + level
				var card := CardFactory.make_card(level, rng)
				card.modifier_ids.clear()
				card.card_affix_ids.clear()
				card.card_rarity = Enums.Rarity.COMMON
				card.legendary = false
				var boss := EnemyFactory.make_encounter(card, rng, true, _alte_boss_ebene(card))[0]
				var held := _waffen_held(familie, level)
				var allein: Array[Combatant] = [held]
				var gegner: Array[Combatant] = [boss]
				var battle := Battle.new()
				battle.rng.seed = rng.randi()
				battle.start(allein, gegner)
				var zuege := 0
				while not battle.is_over and battle.round_number <= RUNDEN and zuege < 400:
					_runde_planen(battle, allein)
					var actor := battle.next_turn()
					if actor == null:
						break
					if actor == held:
						_spieler_zug(battle, held)
					zuege += 1
				summe += battle.round_number if not boss.is_alive() else RUNDEN + 1
			zeile += " | %6.1f" % (summe / n)
		print(zeile)
	if OS.get_environment("BAUTEN") == "1":
		for familie in WAFFEN_BUILDS:
			var held := _waffen_held(familie, 100)
			var namen: Array[String] = []
			for skill in held.skills:
				var ids: Array[String] = []
				for block in skill.blocks:
					ids.append(String(block.id))
				namen.append("+".join(ids))
			print("  %s Lv100 MP %d: %s" % [familie, held.max_mp, " | ".join(namen)])


## WAFFEN_PARTY=1: echte Bosskämpfe (Boss greift an, Begleiter, Phasen) —
## der Schadens-Platz der Party (sonst die Axt) wird mit jeder Waffe besetzt.
## Zeigt Sieg-% und Ø Runden: Parade, Betäubung, Gift … zählen hier mit.
func _waffen_party() -> void:
	var stufen: Array = [30, 50, 100]
	if OS.get_environment("STUFEN") != "":
		stufen = Array(OS.get_environment("STUFEN").split(",")).map(func(t): return int(t))
	var kopf := "Waffe        "
	for level in stufen:
		kopf += " | Lv %3d Sieg  Runden" % level
	print(kopf)
	for familie in WAFFEN_BUILDS:
		var zeile := "%-12s " % familie
		for level in stufen:
			var siege := 0
			var runden := 0
			var n := 30
			for i in n:
				var rng := RandomNumberGenerator.new()
				rng.seed = 900000 + i * 613 + level * 17 + 1
				var card := CardFactory.make_card(level, rng)
				var party := _make_party(level, level)
				party[1] = _waffen_held(familie, level)
				var foes := EnemyFactory.make_encounter(card, rng, true, _alte_boss_ebene(card))
				var ergebnis := _run_battle(party, foes, rng.randi())
				runden += int(ergebnis["rounds"])
				if ergebnis["won"]:
					siege += 1
			zeile += " | %10.0f %% %6.1f" % [100.0 * siege / n, float(runden) / n]
		print(zeile)


## GEFAHR=1: Wie gefährlich sind Bosskämpfe auf gleichem Level? Pro Stufe:
## Sieg, Runden, Tode und Wiederbelebungen pro Kampf, Anteil Kämpfe mit
## mindestens einem Tod, One-Shot-Anteil je Rolle (mit ≥ 90 % HP durch EINEN
## Gegnerzug gefallen) und welchen Anteil des Schadens der Tank fängt.
func _gefahr() -> void:
	var stufen: Array = [10, 30, 50, 100]
	if OS.get_environment("STUFEN") != "":
		stufen = Array(OS.get_environment("STUFEN").split(",")).map(func(t): return int(t))
	print("Stufe | Sieg | Runden | Tode/Kampf | Kämpfe mit Tod | Wiederbel./Kampf | One-Shots Tank/Axt/Mag/Heil | Tank fängt")
	for level in stufen:
		var n := 40
		var siege := 0
		var runden := 0
		var tode := 0
		var mit_tod := 0
		_wiederbelebt = 0
		var treffer := {}
		var one := {}
		var schaden := {}
		var schutz_n := 0
		var schutz_verlust := 0.0
		var schutz_max := 0.0
		var schutz_tod := 0
		var schutz_one := 0
		var schutz_voll := 0
		for i in n:
			var rng := RandomNumberGenerator.new()
			rng.seed = 900000 + i * 613 + level * 17 + 1
			var card := CardFactory.make_card(level, rng)
			var party := _make_party(level, level)
			var foes := EnemyFactory.make_encounter(card, rng, true, _alte_boss_ebene(card))
			var battle := Battle.new()
			battle.rng.seed = rng.randi()
			battle.start(party, foes)
			var tode_hier := 0
			var zuege := 0
			var abgefangen := [0]
			battle.log_line.connect(func(t: String) -> void:
				if "schützend" in t or "leaps in front" in t:
					abgefangen[0] += 1)
			var tank: Combatant = party[0]
			while not battle.is_over and zuege < MAX_TURNS:
				_runde_planen(battle, party)
				var actor := battle.next_turn()
				if actor == null:
					break
				var vorher := {}
				for held in party:
					vorher[held] = held.hp
				abgefangen[0] = 0
				if actor.is_player and not actor.is_summon:
					if _boss_is_charging(battle):
						_gegen_aufladung(battle, actor)
					else:
						_spieler_zug(battle, actor)
				else:
					battle.ai_take_turn(actor)
					# Tank fängt einen Flächenangriff für mehrere ab?
					if abgefangen[0] >= 2 and int(vorher[tank]) > 0:
						schutz_n += 1
						var anteil := float(int(vorher[tank]) - maxi(0, tank.hp)) / tank.max_hp
						schutz_verlust += anteil
						schutz_max = maxf(schutz_max, anteil)
						if not tank.is_alive():
							schutz_tod += 1
							if float(vorher[tank]) / tank.max_hp >= 0.9:
								schutz_one += 1
						if float(vorher[tank]) / tank.max_hp >= 0.9:
							schutz_voll += 1
				for held in party:
					var verlust := int(vorher[held]) - maxi(0, held.hp)
					if verlust > 0 and not actor.is_player:
						var rolle := held.display_name
						treffer[rolle] = treffer.get(rolle, 0) + 1
						schaden[rolle] = schaden.get(rolle, 0) + verlust
						if float(vorher[held]) / held.max_hp >= 0.9 and not held.is_alive():
							one[rolle] = one.get(rolle, 0) + 1
					if int(vorher[held]) > 0 and held.hp <= 0:
						tode_hier += 1
				zuege += 1
			runden += battle.round_number
			tode += tode_hier
			if tode_hier > 0:
				mit_tod += 1
			if battle.is_over and not battle._living(party).is_empty():
				siege += 1
		var gesamt := 0
		for rolle in schaden:
			gesamt += schaden[rolle]
		var os: Array[String] = []
		for rolle in ["Tank", "Axt", "Magier", "Heiler"]:
			os.append("%.0f%%" % (100.0 * one.get(rolle, 0) / maxi(1, treffer.get(rolle, 0))))
		print("%5d | %3.0f%% | %6.1f | %10.1f | %13.0f%% | %16.1f | %27s | %7.0f%%" % [level, 100.0 * siege / n,
			float(runden) / n, float(tode) / n, 100.0 * mit_tod / n, float(_wiederbelebt) / n,
			" / ".join(os), 100.0 * schaden.get("Tank", 0) / maxi(1, gesamt)])
		print("        Schutzwall gegen Flächen: %d× — Tank verliert Ø %.0f %%, max %.0f %%, stirbt %d× (%.0f %%); aus voller HP: %d von %d tödlich" % [
			schutz_n, 100.0 * schutz_verlust / maxi(1, schutz_n), 100.0 * schutz_max, schutz_tod,
			100.0 * schutz_tod / maxi(1, schutz_n), schutz_one, schutz_voll])


## KOERPERMESS=1: Werte des Sim-Tanks je Level (Grundlage der Körper-Quelle).
func _koerper_messen() -> void:
	print("Level | Waffe+STR | Rüstung | VIT | MaxHP | Axt Waffe+STR")
	for level in [1, 5, 10, 25, 50, 75, 100]:
		var party := _make_party(level, level)
		var tank: Combatant = party[0]
		var axt: Combatant = party[1]
		print("%5d | %9d | %7d | %3d | %5d | %d" % [level, tank.weapon_damage() + tank.stat(&"strength"),
			tank.total_armor(), tank.stat(&"vitality"), tank.max_hp, axt.weapon_damage() + axt.stat(&"strength")])


## Endlose Ebenen (2026-11-09): Die Messungen vergleichen weiter den Boss der
## früher tiefsten Ebene (Stufe der Karte + bis zu 4 Stufen). Ein normaler
## Ebenen-Index des passenden Abschnitts — kein großer Boss, keine Tiefe.
static func _alte_boss_ebene(card: DungeonCard) -> int:
	return DungeonGenerator.BOSS_ALLE * (clampi(1 + (card.tier - 1) / 4, 1, 5) - 1)


# --- PFAD=1: Abstieg durch den Haupt-Dungeon -----------------------------------------

## Zeitmodell (Annahme, keine Messung am Spiel): 0,9 s je Zug und 0,54 s je
## Runde wie die Kampfszene bei normalem Tempo, dazu die Zeit für Befehle und
## für Übergang und Ergebnis eines Kampfs. Nur für Vergleiche untereinander.
const ZEIT_ZUG := 0.9
const ZEIT_RUNDE := 0.54
const ZEIT_BEFEHLE := 4.0
const ZEIT_KAMPF := 8.0

## So oft wiederholt die Party einen Abschnitt, bevor der Lauf als
## festgefahren gilt.
const PFAD_VERSUCHE := 12


## Eine Party (Level 1, vier Helden) steigt Abschnitt für Abschnitt ab, ohne
## Vorgabe ihres Levels: Es ergibt sich aus der XP der bekämpften Gruppen. So
## zeigt sich, ob HauptDungeon.KURVE zum Tempo der Party passt. Jeder Abschnitt
## läuft wie bei VERSCHLEISS=1 (Regeln dort). Nach einer Niederlage beginnt
## derselbe Abschnitt neu, die XP bleibt.
## Vor jedem Abschnitt geht die Party in die Stadt (STADT=0: nur nach einer
## Niederlage, sonst Kette mit Serie): volle Heilung, Ausstattung aufgefüllt.
## Ausrüstung: Stufe des zuletzt geschafften Abschnitts (Beute hat die Stufe der
## Gegner), wie bei VERSCHLEISS Selten in jedem Slot.
## Portale: Jede normale Ebene kann eins haben (DungeonPortale), die Party
## nimmt jedes am Ende der Ebene (PORTALE=0: keins). Eine Niederlage darin
## beendet den Versuch wie im Spiel.
##   PFAD=1 [LAEUFE=4] [PFAD_VON=0] [PFAD_BIS=60] (Abschnitte) [ANTEIL=1.0]
##       [STADT=1] [PORTALE=1] [VORSPRUNG=0] (Start-Level gegen die Kurve)
##       [AUSSTATTUNG=standard] [BLOCK=5] (Abschnitte je Zeile)
## Gemessen beim ersten Versuch jedes Abschnitts: Level der Party am Anfang des
## Abschnitts minus Stufe („Vorsprung“), Stand beim Boss und Boss-Sieg.
## Nicht abgebildet: Gold und Einkauf (die Ausstattung ist immer bezahlbar),
## Truhen-Ausrüstung, nur ein Held am Anfang, Bank, gezieltes Farmen.
func _pfad() -> void:
	var laeufe := _zahl("LAEUFE", 4)
	var von := _zahl("PFAD_VON", 0)
	var bis := _zahl("PFAD_BIS", 60)
	var anteil := float(OS.get_environment("ANTEIL")) if OS.get_environment("ANTEIL") != "" else 1.0
	var stadt := OS.get_environment("STADT") != "0"
	var portale := OS.get_environment("PORTALE") != "0"
	var ausstattung := OS.get_environment("AUSSTATTUNG") if OS.get_environment("AUSSTATTUNG") != "" else "standard"
	var breite := maxi(1, _zahl("BLOCK", 5))
	print("Abstieg im Haupt-Dungeon: %d Läufe, Abschnitte %d bis %d, %s Gruppen, Ausstattung „%s“, %s, %s"
		% [laeufe, von, bis - 1, "alle" if anteil >= 1.0 else "%.0f %% der" % (anteil * 100.0), ausstattung,
		"vor jedem Abschnitt in die Stadt" if stadt else "ohne Stadt bis zur Niederlage",
		"mit Portalen" if portale else "ohne Portale"])
	var bloecke := {}
	var enden: Array[String] = []
	for lauf in laeufe:
		enden.append(_pfad_lauf(lauf, von, bis, anteil, stadt, portale, ausstattung, breite, bloecke))
	print("Abschnitte | Ebenen    | Stufe     | Party-Lv | Vorsprung (min / max) | Boss erreicht | HP / MP beim Boss | Boss-Sieg | großer Boss | Versuche | Level je Abschnitt | Stufen je Abschnitt | Minuten | Portale (geschafft)")
	for nr: int in bloecke:
		var w: Dictionary = bloecke[nr]
		var n := float(w["n"])
		var erreicht := maxf(1.0, w["erreicht"])
		print("%4d–%-4d  | %4d–%-4d | %3d–%-3d   | %8.1f | %+8.1f (%+.1f / %+.1f) | %11.0f %% | %6.0f / %3.0f %%    | %7.0f %% | %5d/%-5d | %8.2f | %18.2f | %19.2f | %7.1f | %d (%d)" % [
			nr * breite, mini(bis, (nr + 1) * breite) - 1, nr * breite * 3 + 1, mini(bis, (nr + 1) * breite) * 3,
			HauptDungeon.stufe_fuer_abschnitt(maxi(von, nr * breite)), HauptDungeon.stufe_fuer_abschnitt(mini(bis, (nr + 1) * breite) - 1),
			w["level"] / n, w["vorsprung"] / n, w["min"], w["max"], 100.0 * w["erreicht"] / n,
			100.0 * w["hp"] / erreicht, 100.0 * w["mp"] / erreicht, 100.0 * w["sieg"] / erreicht, w["gross_sieg"], w["gross"],
			w["versuche"] / n, w["zuwachs"] / n, w["stufen"] / n, w["zeit"] / n / 60.0, w["portale"], w["portal_sieg"]])
	for ende in enden:
		print("  " + ende)


func _pfad_lauf(lauf: int, von: int, bis: int, anteil: float, stadt: bool, portale: bool, ausstattung: String,
		breite: int, bloecke: Dictionary) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5300000 + lauf * 7919 + von * 131
	var start_stufe := HauptDungeon.stufe_fuer_abschnitt(von)
	var level := maxi(1, start_stufe + _zahl("VORSPRUNG", 0))
	_gear_salz = lauf + 1
	var party := _make_party(level, start_stufe)
	_gear_salz = 0
	var z := _zustand(party, ausstattung)
	z["portale"] = portale
	z["abschnitt"] = 1  # keine Zähler des ersten Abschnitts
	var stunden := 0.0
	var versuche_gesamt := 0
	var ergebnis := ""
	for b in range(von, bis):
		var stufe := HauptDungeon.stufe_fuer_abschnitt(b)
		var gear := HauptDungeon.stufe_fuer_abschnitt(maxi(von, b - 1))
		var anfang := _level_schnitt(party)
		var w: Dictionary = bloecke.get_or_add(b / breite, {"n": 0, "level": 0.0, "vorsprung": 0.0, "min": 1e9, "max": -1e9,
			"erreicht": 0, "hp": 0.0, "mp": 0.0, "sieg": 0, "gross": 0, "gross_sieg": 0, "versuche": 0.0, "zuwachs": 0.0,
			"stufen": 0.0, "zeit": 0.0, "portale": 0, "portal_sieg": 0})
		z["zeit"] = 0.0
		z["portal_zahl"] = 0
		z["portal_siege"] = 0
		var geschafft := false
		var versuche := 0
		while not geschafft and versuche < PFAD_VERSUCHE:
			versuche += 1
			if stadt or versuche > 1 or b == von:
				_stadt(z, ausstattung, gear, rng)
			z["wurf"] = lauf * 1000 + versuche
			z["run_seed"] = rng.randi_range(1, 0xFFFFFFFF)
			var a := _abschnitt_spielen(z, b * DungeonGenerator.BOSS_ALLE, anteil)
			geschafft = a["sieg"]
			if versuche == 1:
				var gross := DungeonGenerator.ist_grosser_boss(b * 3 + 2)
				w["erreicht"] += 1 if a["boss_erreicht"] else 0
				w["hp"] += a["hp"]
				w["mp"] += a["mp"]
				w["sieg"] += 1 if geschafft else 0
				if gross and a["boss_erreicht"]:
					w["gross"] += 1
					w["gross_sieg"] += 1 if geschafft else 0
		w["n"] += 1
		w["level"] += anfang
		w["vorsprung"] += anfang - stufe
		w["min"] = minf(w["min"], anfang - stufe)
		w["max"] = maxf(w["max"], anfang - stufe)
		w["versuche"] += versuche
		w["zuwachs"] += _level_schnitt(party) - anfang
		w["stufen"] += HauptDungeon.stufe_fuer_abschnitt(b + 1) - stufe
		w["zeit"] += z["zeit"]
		w["portale"] += z["portal_zahl"]
		w["portal_sieg"] += z["portal_siege"]
		stunden += float(z["zeit"]) / 3600.0
		versuche_gesamt += versuche
		if OS.get_environment("VERLAUF") == "1":
			print("    Lauf %d, Abschnitt %d (Stufe %d): Level %.1f » %.1f, %d Versuche" % [lauf, b, stufe, anfang, _level_schnitt(party), versuche])
		if not geschafft:
			ergebnis = "festgefahren in Abschnitt %d (Ebene %d, Stufe %d)" % [b, b * 3 + 1, stufe]
			break
		_nach_kampf(party)
		if not stadt:
			if z["boss_zaehlt"]:
				z["serie"] += 1
			_ausruestung_erneuern(party, rng, stufe)
	if ergebnis.is_empty():
		ergebnis = "Ziel erreicht"
	(z["lager"] as Node).free()
	return "Lauf %d: %s, Party Lv %.1f, %.2f Versuche je Abschnitt, %.1f Stunden (Zeitmodell)" % [lauf, ergebnis,
		_level_schnitt(party), float(versuche_gesamt) / maxi(1, bis - von), stunden]


## Zahl aus einem Env-Schalter, sonst der Grundwert.
static func _zahl(schalter: String, sonst: int) -> int:
	return int(OS.get_environment(schalter)) if OS.get_environment(schalter) != "" else sonst


## Zahlenliste aus einem Env-Schalter („10,30“), sonst der Grundwert.
static func _zahlen(schalter: String, sonst: Array) -> Array:
	if OS.get_environment(schalter) == "":
		return sonst
	return Array(OS.get_environment(schalter).split(",")).map(func(t: String) -> int: return int(t))


## Level der Party im Schnitt, angefangene Level anteilig.
static func _level_schnitt(party: Array[Combatant]) -> float:
	var summe := 0.0
	for held in party:
		summe += held.level + float(held.xp) / held.xp_to_next()
	return summe / party.size()


## Rückkehr in die Stadt: Heilung, Ausstattung aufgefüllt (selbst gebraute
## Tränke bleiben, soweit Platz ist), Ausrüstung auf Stufe `gear`, Serie weg.
func _stadt(z: Dictionary, ausstattung: String, gear: int, rng: RandomNumberGenerator) -> void:
	var party: Array[Combatant] = z["party"]
	z["serie"] = 0
	z["segen"] = &""
	for held in party:
		held.items.clear()
		for id: String in AUSSTATTUNGEN[ausstattung]:
			held.item_einstecken(StringName(id))
	_ausruestung_erneuern(party, rng, gear)
	for held in party:
		held.reset_for_battle(true)


# --- PORTAL=1: Portal-Karten gegen Haupt-Abschnitte -----------------------------------

## Portal-Karten (PortalKarte.fuer_portal, wie im Spiel gewürfelt) je Zuschlag
## +0 bis +3, gegen Haupt-Abschnitte derselben Stufe. Die Party beginnt beides
## voll, auf der Stufe der Haupt-Ebene (VORSPRUNG=n), Ausstattung „standard“.
## Im Spiel kommt sie mit den Wunden der Ebene ins Portal und danach ohne
## Heilung zurück: Die Werte sind also eher zu gut.
## XP und Gold je Minute (Zeitmodell wie PFAD) mit Truhengold und
## Abschlussprämie, über alle Läufe samt Niederlagen; „×“ gegen Haupt-Abschnitte.
##   PORTAL=1 [STUFEN=10,30,60,100] [LAEUFE=24] (je Zuschlag) [VORSPRUNG=0]
func _portal_vergleich() -> void:
	var laeufe := _zahl("LAEUFE", 24)
	print("Portal-Karten gegen Haupt-Abschnitte, %d Läufe je Zeile, Party-Level = Stufe %+d" % [laeufe, _zahl("VORSPRUNG", 0)])
	print("Stufe | Inhalt       | Gegner Ø | Boss erreicht | Boss-Sieg | geschafft | Minuten | XP/min | ×Haupt | Gold/min | ×Haupt | Funde/min | ×Haupt")
	for stufe: int in _zahlen("STUFEN", [10, 30, 60, 100]):
		var haupt := _ertrag_leer()
		for lauf in laeufe:
			var ebene := _abschnitt_nahe(stufe, lauf) * DungeonGenerator.BOSS_ALLE
			_ertrag_messen(haupt, ebene, lauf, null)
		_ertrag_zeile(stufe, "Haupt", haupt, haupt)
		var alle := _ertrag_leer()
		var je_rarity := {}
		for delta in PortalKarte.DELTA_GEWICHTE.size():
			var werte := _ertrag_leer()
			var run_seed := 0
			while int(werte["n"]) < laeufe:
				run_seed += 1
				var ebene := _abschnitt_nahe(stufe, run_seed) * DungeonGenerator.BOSS_ALLE + run_seed % 2
				var karte := PortalKarte.fuer_portal(run_seed * 7919, ebene)
				if karte.tier - HauptDungeon.stufe(ebene) != delta:
					continue
				var rarity: Dictionary = je_rarity.get_or_add(karte.card_rarity, _ertrag_leer())
				# Der Schnitt aller Portale gewichtet die Zuschläge wie das Spiel.
				_ertrag_messen(werte, ebene, run_seed, karte, [[rarity, 1.0], [alle, float(PortalKarte.DELTA_GEWICHTE[delta])]])
			_ertrag_zeile(stufe, "Portal +%d" % delta, werte, haupt)
		for rarity: int in Enums.Rarity.values():
			if je_rarity.has(rarity):
				_ertrag_zeile(stufe, "  %s (%d)" % [String(Enums.Rarity.keys()[rarity]).capitalize(), int(je_rarity[rarity]["n"])],
					je_rarity[rarity], haupt)
		_ertrag_zeile(stufe, "Portal Ø", alle, haupt)


static func _ertrag_leer() -> Dictionary:
	return {"n": 0.0, "stufe": 0.0, "erreicht": 0.0, "sieg": 0.0, "zeit": 0.0, "xp": 0.0, "gold": 0.0, "funde": 0.0}


## Spielt ein Portal (karte) oder den Haupt-Abschnitt ab `ebene` mit einer
## frischen Party und zählt das Ergebnis zu `ziel` und den Paaren
## [Ziel, Gewicht] aus `weitere`.
func _ertrag_messen(ziel: Dictionary, ebene: int, lauf: int, karte: DungeonCard, weitere: Array = []) -> void:
	var stufe := HauptDungeon.stufe(ebene)
	_gear_salz = lauf + 1
	var party := _make_party(maxi(1, stufe + _zahl("VORSPRUNG", 0)), stufe)
	_gear_salz = 0
	var z := _zustand(party, "standard")
	z["wurf"] = lauf
	z["abschnitt"] = 1
	var a := _abschnitt_spielen(z, ebene, 1.0) if karte == null else _portal_spielen(z, karte)
	var probe: DungeonCard = karte if karte != null else HauptDungeon.karte_fuer(ebene)
	var werte := {"n": 1.0, "stufe": float(DungeonGenerator.gegner_stufe(probe, karte.portal_ebenen if karte != null else ebene + 2 - ebene % 3)),
		"erreicht": 1.0 if a["boss_erreicht"] else 0.0, "sieg": 1.0 if a["sieg"] else 0.0,
		"zeit": z["zeit"], "xp": z["xp"], "gold": z["gold"], "funde": z["funde"]}
	(z["lager"] as Node).free()
	for paar: Array in [[ziel, 1.0]] + weitere:
		for schluessel: String in werte:
			paar[0][schluessel] += float(werte[schluessel]) * float(paar[1])


static func _ertrag_zeile(stufe: int, name: String, w: Dictionary, haupt: Dictionary) -> void:
	var minuten := float(w["zeit"]) / 60.0
	var haupt_minuten := float(haupt["zeit"]) / 60.0
	var teile := ""
	for wert: String in ["xp", "gold", "funde"]:
		var rate := float(w[wert]) / maxf(0.001, minuten)
		teile += " | %8.1f | %5.2f" % [rate, rate / maxf(0.001, float(haupt[wert]) / maxf(0.001, haupt_minuten))]
	print("%5d | %-12s | %8.1f | %11.0f %% | %7.0f %% | %7.0f %% | %7.1f%s" % [stufe, name, w["stufe"] / w["n"],
		100.0 * w["erreicht"] / w["n"], 100.0 * w["sieg"] / maxf(1.0, w["erreicht"]), 100.0 * w["sieg"] / w["n"],
		minuten / w["n"], teile])


# --- ECHO=1: Bosse des Haupt-Dungeons je früherem Sieg ---------------------------------

## Was derselbe Boss mit wachsendem Echo (GameState.echo, wirkt über
## DungeonCard.legendary und times_completed) an Gegnerstufe, Beute und XP
## bringt und wie schwer er wird. Die Haupt-Bosse sind fest, darum Mittel über
## BOSSE benachbarte Boss-Ebenen. Gold = Kampfgold plus Gold der Funde über dem
## Deckel (funde_deckeln, ohne Auto-Verkauf); XP vor der Teilung auf die Helden,
## mit dem Level-Faktor eines Helden auf der Stufe der Ebene. „×Normal“: gegen
## eine gewöhnliche Gruppe der Ebene davor. „Besondere“ = gewürfelte Teile mit
## Boss-, Regelbruch- oder Wandel-Affix (BeuteFilter.ist_besonders).
## „Lv/Held“ = Teil einer Stufe, den ein Held von der Boss-XP bekommt (vier
## Helden teilen).
## Boss-Sieg: einzelner Bosskampf ohne Tränke (_run_battle), Party auf der Stufe
## der Ebene und mit dem größten Vorsprung, bei dem der Sieg noch fürs Echo
## zählt (UEBERLEGEN_AB − 1), Ausrüstung auf der Stufe der Ebene.
##   ECHO=1 [STUFEN=10,30,60,100] [SIEGE=0,1,3,5,10,20] [BOSSE=8] [WUERFE=20] (je Boss) [KAEMPFE=6] (je Boss)
const ECHO_NORMAL_GRUPPEN := 40  ## Gruppen, über die der normale Kampf gemittelt wird


func _echo_tabelle() -> void:
	var siege: Array = _zahlen("SIEGE", [0, 1, 3, 5, 10, 20])
	var bosse := maxi(1, _zahl("BOSSE", 8))
	var wuerfe := maxi(1, _zahl("WUERFE", 20))
	var kaempfe := _zahl("KAEMPFE", 6)
	var vorsprung := DungeonGenerator.UEBERLEGEN_AB - 1
	print("Echo: Mittel über %d benachbarte Bosse des Haupt-Dungeons, je %d Beutewürfe und %d Kämpfe" % [bosse, wuerfe, kaempfe])
	for stufe: int in _zahlen("STUFEN", [10, 30, 60, 100]):
		var ebenen: Array[int] = []
		for i in bosse:
			ebenen.append((maxi(0, HauptDungeon.abschnitt_fuer_stufe(stufe) - bosse / 2) + i) * 3 + 2)
		var normal := _echo_messen(ebenen, 0, false, wuerfe)
		print("")
		print("Stufe %d (Ebenen %d bis %d), eine gewöhnliche Gruppe: XP %.0f, Gold %.0f, %.1f Material"
			% [stufe, ebenen[0] + 1, ebenen[-1] + 1, normal["xp"], normal["gold"], normal["material"]])
		print("  Siege | Boss-Lv | Beute× |  XP× | XP Boss | ×Normal | Lv/Held | Gold Boss | ×Normal | Material | Teile | Besondere | Boss-Sieg gleiches Level | mit +%d" % vorsprung)
		for n: int in siege:
			var w := _echo_messen(ebenen, n, true, wuerfe)
			print("  %5d | %7.1f | %6.2f | %4.2f | %7.0f | %7.1f | %5.0f %% | %9.0f | %7.1f | %8.1f | %5.2f | %9.2f | %22.0f %% | %5.0f %%" % [n, w["level"],
				w["loot_mult"], w["xp_mult"], w["xp"], w["xp"] / normal["xp"], 100.0 * w["lv_held"], w["gold"], w["gold"] / normal["gold"],
				w["material"], w["teile"], w["besonders"], _echo_sieg(ebenen, n, 0, kaempfe), _echo_sieg(ebenen, n, vorsprung, kaempfe)])


## Karte einer Boss-Ebene mit dem Echo von n früheren Siegen (wie
## GameState.ebenen_karte_bauen).
static func _echo_karte(ebene: int, n: int) -> DungeonCard:
	var karte := HauptDungeon.karte_fuer(ebene)
	karte.legendary = n > 0
	karte.times_completed = n
	return karte


## Mittel einer Begegnung über alle Boss-Ebenen: der Boss mit n Siegen im Echo
## (feste Gruppe, nur die Beute wird neu gewürfelt) oder reihum gewöhnliche
## Gruppen der Ebene davor.
func _echo_messen(ebenen: Array[int], n: int, boss: bool, wuerfe: int) -> Dictionary:
	var summe := {"level": 0.0, "loot_mult": 0.0, "xp_mult": 0.0, "xp": 0.0, "lv_held": 0.0, "gold": 0.0,
		"material": 0.0, "teile": 0.0, "besonders": 0.0}
	for boss_ebene in ebenen:
		var ebene := boss_ebene if boss else boss_ebene - 1
		var karte := _echo_karte(ebene, n)
		var stufe := HauptDungeon.stufe(ebene)
		for i in wuerfe:
			var rng := RandomNumberGenerator.new()
			rng.seed = EnemyFactory.encounter_seed(karte, ebene, -1 if boss else i % ECHO_NORMAL_GRUPPEN)
			var gegner := EnemyFactory.make_encounter(karte, rng, boss, ebene)
			var wurf := RandomNumberGenerator.new()
			wurf.seed = 5150 + i * 131
			var beute := LootGenerator.roll_battle_loot(gegner, DungeonGenerator.gegner_stufe(karte, ebene), boss, wurf, 0,
				boss and karte.legendary, 1.0, boss and DungeonGenerator.ist_grosser_boss(ebene))
			var gedeckelt := LootGenerator.funde_deckeln(beute["items"], int(beute["deckel"]))
			var xp := LootGenerator.xp_fuer(gegner, boss, [], stufe)
			summe["level"] += gegner[0].level
			summe["loot_mult"] += gegner[0].loot_mult
			summe["xp_mult"] += gegner[0].xp_mult
			summe["xp"] += xp
			summe["lv_held"] += xp / 4.0 / Combatant.xp_bedarf(stufe)
			summe["gold"] += int(beute["gold"]) + int(gedeckelt["gold"])
			summe["material"] += (beute["materials"] as Array).size()
			summe["teile"] += (gedeckelt["items"] as Array).size()
			for item: ItemInstance in beute["items"]:
				if BeuteFilter.ist_besonders(item):
					summe["besonders"] += 1
	for schluessel in summe:
		summe[schluessel] /= ebenen.size() * wuerfe
	return summe


func _echo_sieg(ebenen: Array[int], n: int, vorsprung: int, kaempfe: int) -> float:
	var siege := 0
	for ebene in ebenen:
		var karte := _echo_karte(ebene, n)
		var stufe := HauptDungeon.stufe(ebene)
		for i in kaempfe:
			_gear_salz = i + 1
			var party := _make_party(stufe + vorsprung, stufe)
			var rng := RandomNumberGenerator.new()
			rng.seed = EnemyFactory.encounter_seed(karte, ebene, -1)
			var gegner := EnemyFactory.make_encounter(karte, rng, true, ebene)
			siege += 1 if _run_battle(party, gegner, 880000 + ebene * 97 + i * 613)["won"] else 0
	_gear_salz = 0
	return 100.0 * siege / maxi(1, ebenen.size() * kaempfe)


# --- GROSS=1: die zehn großen Bosse mit Namen ------------------------------------

## Einzelner Kampf je Boss mit voller Party, ohne Tränke (_run_battle),
## Ausrüstung auf der Stufe der Ebene. LEVEL = Vorsprung der Party auf die
## Stufe des Bosses. „kennt“ = die Party spielt nach der Regel, „ohne“ = sie
## beachtet sie nicht. HP und SCHADEN probieren Faktoren zusätzlich zu denen
## der Tabelle (GrosseBosse.BOSSE) durch, ohne sie zu ändern.
##   GROSS=1 [EBENEN=15,30] [LEVEL=0,3,6] [KAEMPFE=40] [HELDEN=4] [HP=1.0,1.2] [SCHADEN=1.0] [OHNE=0]
## LAGE=1 misst dagegen den ersten Versuch wie bei PFAD: siehe _gross_lage.
func _grosse_bosse() -> void:
	if OS.get_environment("LAGE") == "1":
		_gross_lage()
		return
	var kaempfe := maxi(1, _zahl("KAEMPFE", 40))
	var helden := clampi(_zahl("HELDEN", 4), 1, 4)
	var ebenen: Array = _zahlen("EBENEN", GrosseBosse.REIHE.map(func(id: StringName) -> int:
		return int(GrosseBosse.BOSSE[id]["ebene"]) + 1))
	print("Große Bosse: %d Kämpfe je Zelle, %d Helden" % [kaempfe, helden])
	print("  Ebene | Stufe | Boss                 | Vorsprung |   HP× | Schad× | Sieg kennt | Runden | Gefallen | Brüche | Sieg ohne")
	for ebene_ab_1: int in ebenen:
		var id := GrosseBosse.auf_ebene(ebene_ab_1 - 1)
		if id == &"":
			print("  Ebene %d hat keinen großen Boss mit Namen." % ebene_ab_1)
			continue
		var stufe := HauptDungeon.stufe(ebene_ab_1 - 1)
		for hp in _faktoren("HP"):
			for schaden in _faktoren("SCHADEN"):
				for vorsprung: int in _zahlen("LEVEL", [0, 3, 6]):
					var mit := _gross_messen(ebene_ab_1 - 1, vorsprung, kaempfe, helden, hp, schaden, true)
					var ohne := _gross_messen(ebene_ab_1 - 1, vorsprung, kaempfe, helden, hp, schaden, false) \
						if _zahl("OHNE", 1) == 1 else {"sieg": -1.0}
					print("  %5d | %5d | %-20s | %+9d | %5.2f | %6.2f | %8.0f %% | %6.1f | %8.1f | %6.1f | %6.0f %%" % [ebene_ab_1,
						stufe, GrosseBosse.anzeige_name(id), vorsprung, hp, schaden, mit["sieg"], mit["runden"],
						mit["gefallen"], mit["brueche"], ohne["sieg"]])


## Vorsprung der Party (Level minus Stufe) zu Beginn des Abschnitts, je Boss in
## der Reihe. Gemessen mit PFAD, alle Gruppen bekämpft.
const LAGE_VORSPRUNG := [2, 2, 3, 5, 5, 5, 5, 5, 5, 5]
const LAGE_SCHRITTE := 6  ## Halbierungen der Suche
const LAGE_SOFORT_MAX := 2.0  ## Einpendeln: höchstens so viele Sofort-Tode je Kampf (Magier und Heiler dürfen fallen)
const LAGE_FRUEH_MAX := 10.0  ## … und so viel Prozent Niederlagen vor Runde 4


## Erster Versuch wie im Spiel: Die Party beginnt den Abschnitt mit dem üblichen
## Vorsprung und voller Ausstattung, spielt die beiden Ebenen davor (ohne
## Portale) und steht mit dem, was übrig ist, vor dem Boss. Dieser Stand wird
## gemerkt und gegen verschiedene Faktoren gespielt.
## SUCHE=35 sucht je HP-Faktor den Schadensfaktor, bei dem die Party so oft
## gewinnt (Prozent); ohne SUCHE gelten die Werte aus SCHADEN.
##   GROSS=1 LAGE=1 [EBENEN=15,30] [KAEMPFE=20] [WUERFE=2] [MEHR=0,2] (Level
##       zusätzlich zum üblichen Vorsprung) [HP=1.0,1.5] [SCHADEN=1.0] [SUCHE=35] [OHNE=0]
##       [RUNDEN=10] (mit SUCHE: pendelt HP- und Schadensfaktor zugleich ein, [SCHRITTE=14])
##       [LOG=1] (je Zeile dazu das Log des ersten Kampfs)
func _gross_lage() -> void:
	var kaempfe := maxi(1, _zahl("KAEMPFE", 20))
	var ziel := _zahl("SUCHE", 0)
	print("Große Bosse, erster Versuch mit Verschleiß: %d Läufe × %d Würfe" % [kaempfe, maxi(1, _zahl("WUERFE", 2))])
	print("  Ebene | Stufe | Boss                 | Level | erreicht | HP/MP beim Boss | HP× | Schad× | Sieg | Runden | Gefallen | Brüche | Sofort-Tode | vor Runde 4 verloren | Sieg ohne Regel")
	for ebene_ab_1: int in _zahlen("EBENEN", GrosseBosse.REIHE.map(func(id: StringName) -> int:
			return int(GrosseBosse.BOSSE[id]["ebene"]) + 1)):
		var ebene := ebene_ab_1 - 1
		var id := GrosseBosse.auf_ebene(ebene)
		if id == &"":
			continue
		for mehr: int in _zahlen("MEHR", [0]):
			var vorsprung: int = LAGE_VORSPRUNG[GrosseBosse.REIHE.find(id)] + mehr
			var staende := _lagen_vorbereiten(ebene, vorsprung, kaempfe)
			if staende.is_empty():
				print("  %5d | %-20s | %+d: kein Lauf erreicht den Boss" % [ebene_ab_1, GrosseBosse.anzeige_name(id), vorsprung])
				continue
			var kopf := "  %5d | %5d | %-20s | %+5d | %6.0f %% | %5.0f / %3.0f %%   |" % [ebene_ab_1, HauptDungeon.stufe(ebene),
				GrosseBosse.anzeige_name(id), vorsprung, 100.0 * staende.size() / kaempfe,
				_mittel(staende, "hp_anteil"), _mittel(staende, "mp_anteil")]
			if _zahl("RUNDEN", 0) > 0 and ziel > 0:
				_lage_einpendeln(kopf, ebene, staende, float(ziel), float(_zahl("RUNDEN", 0)))
				continue
			for hp in _faktoren("HP"):
				if ziel <= 0:
					for schaden in _faktoren("SCHADEN"):
						_lage_zeile(kopf, ebene, staende, hp, schaden)
					continue
				var unten := 0.4
				var oben := 5.0
				for i in LAGE_SCHRITTE:
					var mitte := sqrt(unten * oben)
					if float(_lage_messen(ebene, staende, hp, mitte, true)["sieg"]) > ziel:
						unten = mitte
					else:
						oben = mitte
				_lage_zeile(kopf, ebene, staende, hp, snappedf(sqrt(unten * oben), 0.01))


## Beide Faktoren zugleich: HP nach der Kampflänge, Schaden nach dem Anteil der
## Siege. Kleiner werdende Schritte, das Ergebnis ist das Mittel der zweiten Hälfte.
func _lage_einpendeln(kopf: String, ebene: int, staende: Array[Dictionary], ziel: float, ziel_runden: float) -> void:
	var hp := log(_faktoren("HP")[0])
	var schaden := log(_faktoren("SCHADEN")[0])
	var summe := Vector2.ZERO
	var schritte := maxi(4, _zahl("SCHRITTE", 14))
	@warning_ignore("integer_division")
	var ab := schritte / 2
	for i in schritte:
		var w := _lage_messen(ebene, staende, exp(hp), exp(schaden), true)
		var kraft := 1.0 / (1.0 + 0.25 * i)
		hp = clampf(hp + kraft * log(ziel_runden / float(w["runden"])), log(0.5), log(12.0))
		# Zu viele Sofort-Tode: Der Schaden sinkt, dann entscheidet die Länge.
		var zu_hart := float(w["sofort"]) > LAGE_SOFORT_MAX or float(w["frueh"]) > LAGE_FRUEH_MAX
		if zu_hart:
			schaden -= kraft * 0.35
		else:
			schaden += kraft * 1.2 * (float(w["sieg"]) - ziel) / 100.0
		schaden = clampf(schaden, log(0.3), log(8.0))
		if i >= ab:
			summe += Vector2(hp, schaden)
	summe /= float(schritte - ab)
	_lage_zeile(kopf, ebene, staende, snappedf(exp(summe.x), 0.05), snappedf(exp(summe.y), 0.05))


func _lage_zeile(kopf: String, ebene: int, staende: Array[Dictionary], hp: float, schaden: float) -> void:
	var mit := _lage_messen(ebene, staende, hp, schaden, true)
	var ohne := _lage_messen(ebene, staende, hp, schaden, false) if _zahl("OHNE", 1) == 1 else {"sieg": -1.0}
	print(kopf + " %4.2f | %5.2f | %3.0f %% | %5.1f | %7.1f | %5.1f | %5.2f | %3.0f %% | %3.0f %%" % [hp, schaden, mit["sieg"], mit["runden"],
		mit["gefallen"], mit["brueche"], mit["sofort"], mit["frueh"], ohne["sieg"]])
	if OS.get_environment("LOG") == "1":
		_kampf_log = true
		_lage_messen(ebene, [staende[0]] as Array[Dictionary], hp, schaden, true)
		_kampf_log = false


static func _mittel(staende: Array[Dictionary], feld: String) -> float:
	var summe := 0.0
	for stand in staende:
		summe += 100.0 * float(stand[feld])
	return summe / staende.size()


## Spielt je Lauf den Abschnitt bis vor den Boss und merkt sich den Stand der
## Party. Läufe, die vorher enden, fehlen.
func _lagen_vorbereiten(ebene: int, vorsprung: int, kaempfe: int) -> Array[Dictionary]:
	var staende: Array[Dictionary] = []
	var b := HauptDungeon.abschnitt(ebene)
	var gear := HauptDungeon.stufe_fuer_abschnitt(maxi(0, b - 1))
	for i in kaempfe:
		_gear_salz = i + 1
		var party := _make_party(HauptDungeon.stufe(ebene) + vorsprung, gear)
		_gear_salz = 0
		var z := _zustand(party, "standard")
		z["abschnitt"] = 1
		z["wurf"] = i * 1000 + 1
		z["run_seed"] = 77001 + i * 7919
		for held in party:
			held.reset_for_battle(true)
		var steht := true
		for davor in range(b * DungeonGenerator.BOSS_ALLE, ebene):
			steht = steht and _verschleiss_ebene(z, davor, 1.0)
		if steht:
			_laufen(z, float(_ebene_lesen(_karte(z, ebene), ebene)["ziel"]))
			_versorgen(party, VERSORGUNG_HP_BOSS, VERSORGUNG_MP_BOSS)
			var helden: Array = []
			for held in party:
				helden.append({"hp": held.hp, "mp": held.mp, "items": held.items.duplicate(),
					"statuses": held.statuses.duplicate(true)})
			staende.append({"party": party, "segen": z["segen"], "helden": helden,
				"hp_anteil": _stand(party, true), "mp_anteil": _stand(party, false)})
		(z["lager"] as Node).free()
	return staende


func _lage_messen(ebene: int, staende: Array[Dictionary], hp: float, schaden: float, kennt: bool) -> Dictionary:
	var karte := HauptDungeon.karte_fuer(ebene)
	var wuerfe := maxi(1, _zahl("WUERFE", 2))
	var siege := 0
	var runden := 0
	var gefallen := 0
	var frueh := 0
	_brueche = 0
	_sofort = 0
	_sofort_messen = true
	_kennt_regel = kennt
	for nr in staende.size():
		var stand: Dictionary = staende[nr]
		var party: Array[Combatant] = stand["party"]
		for wurf in wuerfe:
			for i in party.size():
				var merk: Dictionary = stand["helden"][i]
				party[i].hp = merk["hp"]
				party[i].mp = merk["mp"]
				party[i].items.assign(merk["items"])
				party[i].statuses.assign((merk["statuses"] as Array).duplicate(true))
			GrosseBosse.mess_faktor = {"hp": hp, "schaden": schaden}
			var rng := RandomNumberGenerator.new()
			rng.seed = EnemyFactory.encounter_seed(karte, ebene, -1)
			var gegner := EnemyFactory.make_encounter(karte, rng, true, ebene)
			GrosseBosse.mess_faktor = {"hp": 1.0, "schaden": 1.0}
			var ergebnis := _verschleiss_kampf(party, gegner, 990000 + ebene * 97 + nr * 613 + wurf * 31, stand["segen"])
			siege += 1 if ergebnis["won"] else 0
			var dauer := (ergebnis["battle"] as Battle).round_number
			runden += dauer
			frueh += 1 if not ergebnis["won"] and dauer < 4 else 0
			gefallen += party.size() - _lebende(party)
	_kennt_regel = true
	_sofort_messen = false
	var n := float(staende.size() * wuerfe)
	return {"sieg": 100.0 * siege / n, "runden": runden / n, "gefallen": gefallen / n, "brueche": _brueche / n,
		"sofort": _sofort / n, "frueh": 100.0 * frueh / n}


## Kommazahlen aus einem Schalter, ohne ihn [1.0].
static func _faktoren(schalter: String) -> Array[float]:
	var liste: Array[float] = []
	for teil in OS.get_environment(schalter).split(",", false):
		liste.append(teil.to_float())
	return liste if not liste.is_empty() else [1.0] as Array[float]


func _gross_messen(ebene: int, vorsprung: int, kaempfe: int, helden: int, hp: float, schaden: float,
		kennt: bool) -> Dictionary:
	var karte := HauptDungeon.karte_fuer(ebene)
	var stufe := HauptDungeon.stufe(ebene)
	var siege := 0
	var runden := 0
	var gefallen := 0
	_brueche = 0
	_kennt_regel = kennt
	for i in kaempfe:
		_gear_salz = i + 1
		var party := _make_party(stufe + vorsprung, stufe)
		while party.size() > helden:
			party.pop_back()
		var rng := RandomNumberGenerator.new()
		rng.seed = EnemyFactory.encounter_seed(karte, ebene, -1)
		GrosseBosse.mess_faktor = {"hp": hp, "schaden": schaden}
		var gegner := EnemyFactory.make_encounter(karte, rng, true, ebene)
		GrosseBosse.mess_faktor = {"hp": 1.0, "schaden": 1.0}
		var ergebnis := _run_battle(party, gegner, 770000 + ebene * 97 + i * 613)
		siege += 1 if ergebnis["won"] else 0
		runden += int(ergebnis["rounds"])
		for held in party:
			gefallen += 0 if held.is_alive() else 1
	_gear_salz = 0
	_kennt_regel = true
	return {"sieg": 100.0 * siege / kaempfe, "runden": float(runden) / kaempfe,
		"gefallen": float(gefallen) / kaempfe, "brueche": float(_brueche) / kaempfe}


# --- VERSCHLEISS=1: Verschleiß über einen Abschnitt -----------------------------

## Seit „keine Heilung nach dem Kampf“ (Lutz 2026-11-09) entscheidet nicht der
## einzelne Kampf, sondern was von HP, MP und Tränken beim Boss noch da ist.
## Diese Messung spielt deshalb ganze Abschnitte (zwei normale Ebenen und die
## Boss-Ebene) ohne Auffrischen, so nah am Spiel wie die Sim es kann. Sie
## spielt die echten Ebenen des Haupt-Dungeons: Weil jede Ebene fest ist,
## verteilen sich die Läufe einer Stufe auf alle Abschnitte in ihrer Nähe
## (_abschnitt_nahe; jeder fünfte hat einen großen Boss), die Party steht
## jeweils auf der Stufe ihres Abschnitts.
##   VERSCHLEISS=1 [STUFEN=10,30,50,100] [LAEUFE=60] [ABSCHNITTE=6] [VERLAUF=1]
##       [VORSPRUNG=-3,0,3] (Party-Level gegen die Stufe, Ausrüstung bleibt auf der Stufe)
##       [AUSSTATTUNG=standard] [ANTEIL=1.0]   (nur diese Zeilen, für schnelle Vergleiche)
##       [RASTSTAETTE=0] (ohne Raststätte: der Stand vor ihrem Einbau)
##       [KRAEUTER=0] (Startbestand je Kraut: Heilkraut, Manablüte, Reinigungssalz)
##   godot\Godot_v4.7-stable_win64_console.exe --headless -s scripts/dev/balance_sim.gd
## Ausgabe: je Anteil bekämpfter Gruppen (alle / jede zweite) eine Tabelle mit
## einer Zeile je Stufe und Ausstattung (die volle Tabelle braucht rund
## 10 Minuten). VERLAUF=1 druckt zusätzlich je Lauf, wo er endete (Ebene, Zahl
## der Kämpfe, Stand der Party).
##
## Aus dem Spielcode (keine Kopien): Karte (HauptDungeon.karte_fuer), Ebenen mit
## Gruppen, Schreinen und Wegen (DungeonGenerator.generate), Gruppen und Boss
## mit dem Seed des Spiels (EnemyFactory.encounter_seed/make_encounter),
## Gegnerstufe, Boss-Ebene und Serienfaktor (DungeonGenerator), XP mit
## Nachzügler-Verteilung (LootGenerator.xp_fuer_helden), Aufstieg mit voller
## Heilung (Combatant.gain_xp), Zustände nach dem Kampf
## (Combatant.reset_for_battle(false) wie die Kampfszene), Ticks beim Laufen
## (Battle.feld_tick), Feldzauber (FeldZauber), Tränke (ConsumableDef),
## Schrein-Werte und Segen (DungeonGenerator.SCHREIN_*, segen_status),
## Materialien aus der Kampfbeute (LootGenerator.roll_battle_loot, Lager =
## eine GameState-Instanz ohne Szene) und das Brauen (Raststaette.brauen).
## Nachgebaut, weil die Regel in einer Szene steckt (der durchlauf_selftest
## vergleicht sie mit dem Spiel): Lauftempo und Tick-Takt, Schrein-Wirkung,
## Sofortsieg-Anteil und die Frage, ob ein Boss für die Serie zählt.
##
## Ablauf eines Laufs: Die Party startet voll auf Level = Stufe des Abschnitts mit
## eigener gewürfelter Ausrüstung je Lauf; jeder Held trägt die Tränke der
## Ausstattung (AUSSTATTUNGEN). Je normaler Ebene läuft sie die Gruppen der
## echten Karte ab (immer zur nächstgelegenen, dann zur Treppe) und bekämpft
## davon den Anteil `anteil`. Zwischen zwei Kämpfen:
##   1. gleich nach dem Kampf: Gefallene beleben (Zauber, sonst Elixier),
##      Gift und Blutung kurieren (Reinigungszauber, sonst Kur-Trank). Brand
##      bleibt, er halbiert sich mit jedem Tick;
##   2. der Weg: je DOT_TAKT Sekunden Laufzeit ein Tick (nie tödlich). Die
##      Dungeon-Szene beginnt nach jedem Kampf neu zu zählen, die Sim auch;
##   3. vor dem nächsten Kampf: Wer unter VERSORGUNG_HP liegt, wird geheilt —
##      erst per Feldzauber, solange dem Wirkenden MP_RESERVE seiner MP
##      bleiben, dann mit Heiltränken (eigene zuerst). Wer unter VERSORGUNG_MP
##      liegt, trinkt Manatränke. Vor dem Boss gelten die höheren Schwellen
##      VERSORGUNG_HP_BOSS und VERSORGUNG_MP_BOSS;
##   4. Schreine der Ebene liegen gleichmäßig verteilt am Weg. Heil- und
##      Manaschrein nimmt die Party, sobald ihr im Schnitt SCHREIN_AB fehlt,
##      spätestens an der Treppe; Kraft und Schutz gelten dem nächsten Kampf,
##      auf der Ebene vor dem Boss hebt sie einen für den Boss auf;
##   5. die Raststätte jeder normalen Ebene, einmal, am Ende der Ebene: Sie
##      liegt kurz vor der Treppe (Raststaette.TREPPE_MAX), dann sind alle
##      Kräuter der Ebene gefallen. Die Party braut reihum Mana, Heilung, Mana
##      … (Mana zuerst: es ist der gemessene Engpass), je den größten Trank,
##      den die Kräuter hergeben (5 Kräuter den großen, sonst 2 den kleinen),
##      solange ein lebender Held einen Platz frei hat; der Trank geht an den,
##      der am wenigsten dieser Art trägt. Getrunken wird wie sonst vor dem
##      nächsten Kampf (3.), nicht eigens an der Raststätte. Kräuter: nur was
##      im Lauf aus Kämpfen fällt (Startbestand KRAEUTER, sonst 0).
## Im Kampf spielt die Sim-KI (_spieler_zug). Dazu trinkt der Held, der dran
## ist, aus dem EIGENEN Inventar: einen Heiltrank für den am schwersten
## Verwundeten unter TRANK_KAMPF_HP (wenn er selbst nicht heilen kann), einen
## Manatrank unter TRANK_KAMPF_MP; Belebungselixiere nutzt _spieler_zug.
## Ist die Party einer Ebene weit überlegen (UEBERLEGEN_AB), geben normale
## Gruppen kampflos auf (halbe XP). Aufstiege verteilen Punkte, Training und
## Skills nach PARTY_BAU. Eine Niederlage beendet den Lauf.
## Nach dem Boss geht es ohne Stadt weiter hinab (Serie +1, wenn der Boss
## zählt), bis zur Niederlage oder ABSCHNITTE Abschnitten; am Rastlager legt
## die Party Ausrüstung auf der Stufe des geschafften Abschnitts an (Beute hat
## die Stufe der Gegner). Eine Arena kämpft sie Welle für Welle leer.
##
## Nicht abgebildet: Kampfregeln der Sonder-Dungeons und der Tiefe (ab Stufe 15
## gilt im Haupt-Dungeon je zehn Ebenen eine), Portale (dafür PFAD und PORTAL),
## Erstschlag und Hinterhalt, Flucht, Mimics und Risiko-Truhen, Opferstein,
## fahrender Händler, Gefangene, nachrückende Gegner, Gold und Einkauf,
## Materialien aus Truhen (jede zweite Truhe 1–2), Opferstein und
## Risiko-Truhe, die übrigen Rezepte (Belebungselixier, Kuren).
const VERSCHLEISS_STUFEN := [10, 30, 50, 100]
const VERSCHLEISS_LAEUFE := 60
const VERSCHLEISS_ABSCHNITTE := 6

## Was JEDER Held zu Beginn im Inventar trägt (Combatant.ITEM_PLAETZE = 10).
## „standard“: was ein vorsorgender Spieler beim Händler mitnimmt (8 Plätze,
## 355 Gold je Held); „voll“: alle 10 Plätze mit den großen Tränken.
const AUSSTATTUNGEN := {
	"leer": [],
	"standard": ["heiltrank", "heiltrank", "heiltrank", "manatrank", "manatrank",
		"belebungselixier", "gegengift", "verbandszeug"],
	"voll": ["grosser_heiltrank", "grosser_heiltrank", "grosser_heiltrank", "grosser_heiltrank",
		"grosser_manatrank", "grosser_manatrank", "belebungselixier", "belebungselixier",
		"gegengift", "verbandszeug"],
}

const VERSORGUNG_HP := 0.5
const VERSORGUNG_MP := 0.3
const VERSORGUNG_HP_BOSS := 0.8
const VERSORGUNG_MP_BOSS := 0.6
const MP_RESERVE := 0.5
const SCHREIN_AB := 0.25
const TRANK_KAMPF_HP := 0.3
const TRANK_KAMPF_MP := 0.15
## Je Art [großer Trank, kleiner Trank, Kraut]; die Reihenfolge ist die des Brauens.
const RAST_REZEPTE := [[&"grosser_manatrank", &"manatrank", &"manabluete"],
	[&"grosser_heiltrank", &"heiltrank", &"heilkraut"]]
const KRAEUTER: Array[StringName] = [&"heilkraut", &"manabluete", &"reinigungssalz"]
## Ab diesem HP-Stand der Party vor dem letzten Kampf gilt eine Niederlage als
## jäh: Eine einzelne Gruppe hat die Party besiegt, nicht der Verschleiß.
const JAEH_AB := 0.7

## Nachbauten von Werten der Dungeon-Szene (dungeon_scene.gd: SPEED, DOT_TAKT,
## SOFORTSIEG_ANTEIL). Der durchlauf_selftest vergleicht sie mit dem Spiel.
const LAUF_TEMPO := 170.0
const DOT_TAKT := 2.0
const SOFORTSIEG_ANTEIL := 0.5

const SCHREIN_ARTEN := [DungeonGenerator.EventType.SHRINE_HEAL, DungeonGenerator.EventType.SHRINE_MANA,
	DungeonGenerator.EventType.SHRINE_POWER, DungeonGenerator.EventType.SHRINE_WARD]

## Gruppen, Wege und Schreine je Karte und Ebene (alle Ausstattungen eines
## Laufs spielen dieselbe Karte).
var _ebenen_cache := {}


## Party-Level minus Stufe des Abschnitts in _verschleiss_lauf.
var _vorsprung := 0


## Abschnitt des Haupt-Dungeons für den Lauf `lauf` einer Messung auf dieser
## Stufe: reihum alle, deren Stufe höchstens NAHE_STUFEN abweicht, die
## passenden zuerst. In der Tiefe steigt die Kurve flacher, dort sind es mehr
## (Stufe 10 und 30: fünf, Stufe 100: rund zwanzig). Fünf feste Bosse allein
## wären dort Zufall.
const NAHE_STUFEN := 3

static func _abschnitt_nahe(stufe: int, lauf: int) -> int:
	var mitte := HauptDungeon.abschnitt_fuer_stufe(stufe)
	var nahe: Array[int] = [mitte]
	var schritt := 1
	while true:
		var dazu := false
		for b: int in [mitte - schritt, mitte + schritt]:
			if b >= 0 and absi(HauptDungeon.stufe_fuer_abschnitt(b) - stufe) <= NAHE_STUFEN:
				nahe.append(b)
				dazu = true
		if not dazu:
			return nahe[lauf % nahe.size()]
		schritt += 1
	return mitte


func _verschleiss() -> void:
	var stufen: Array = _zahlen("STUFEN", VERSCHLEISS_STUFEN)
	var laeufe := _zahl("LAEUFE", VERSCHLEISS_LAEUFE)
	var abschnitte := _zahl("ABSCHNITTE", VERSCHLEISS_ABSCHNITTE)
	print("Verschleiß über einen Abschnitt des Haupt-Dungeons (2 Ebenen + Boss), %d Läufe je Zeile" % laeufe)
	print("Vorspr.: Party-Level minus Stufe des Abschnitts (die Ausrüstung bleibt auf der Stufe).")
	print("HP/MP: Stand der Party beim Boss-Start in % (Mittel ± Streuung der Läufe, die ihn erreichen).")
	print("Boss-Sieg: Anteil dieser Läufe, groß: davon Siege gegen große Bosse. Tränke, Level-Ups (je Held) und Gefallene: Mittel im ersten Abschnitt.")
	print("Jäh: Anteil der Niederlagen vor dem Boss, deren letzter Kampf mit mindestens %d %% HP begann (– = keine)."
		% roundi(JAEH_AB * 100))
	print("Weiter hinab: geschaffte Bosse in Folge ohne Stadt (Median, höchstens %d)." % abschnitte)
	print("Raststätte: %s; Startbestand je Kraut %d. Kräuter: im ersten Abschnitt gefallen (Heilkraut/Manablüte/Salz)."
		% ["aus" if OS.get_environment("RASTSTAETTE") == "0" else "an", int(OS.get_environment("KRAEUTER"))])
	print("Gebraut: Tränke im ersten Abschnitt (Mana groß+klein / Heilung groß+klein). Mittel über alle Läufe.")
	var anteile: Array = [1.0, 0.5]
	if OS.get_environment("ANTEIL") != "":
		anteile = [float(OS.get_environment("ANTEIL"))]
	for anteil: float in anteile:
		print("")
		print("Bekämpfte Gruppen: %s" % ("alle" if anteil >= 1.0 else "jede zweite"))
		print("Stufe | Vorspr. | Ausstattung | Boss erreicht |   Jäh | HP beim Boss | MP beim Boss | Boss-Sieg |  groß |  Tränke | Level-Ups | Gefallene | Weiter hinab |     Kräuter H/M/S |   Gebraut Mana / Heilung")
		for stufe in stufen:
			for vorsprung: int in _zahlen("VORSPRUNG", [0]):
				_vorsprung = vorsprung
				for ausstattung: String in AUSSTATTUNGEN:
					if OS.get_environment("AUSSTATTUNG") not in ["", ausstattung]:
						continue
					_verschleiss_zeile(stufe, ausstattung, anteil, laeufe, abschnitte)
			_vorsprung = 0


func _verschleiss_zeile(stufe: int, ausstattung: String, anteil: float, laeufe: int, abschnitte: int) -> void:
	var start := Time.get_ticks_msec()
	var m := _verschleiss_messen(stufe, ausstattung, anteil, laeufe, abschnitte)
	print("%5d | %+7d | %-11s | %11.0f %% | %5s | %5.0f ± %2.0f %% | %5.0f ± %2.0f %% | %7.0f %% | %2d/%-2d | %4.1f/%2d | %9.1f | %9.1f | %12.1f | %5.1f/%5.1f/%5.1f | %4.1f+%4.1f / %4.1f+%4.1f   (%d s)" % [
		stufe, _vorsprung, ausstattung, m["boss_erreicht"], "%.0f %%" % m["jaeh"] if m["boss_erreicht"] < 100.0 else "–",
		m["hp"], m["hp_streuung"], m["mp"], m["mp_streuung"],
		m["boss_sieg"], m["gross_sieg"], m["gross"], m["traenke"], (AUSSTATTUNGEN[ausstattung] as Array).size() * PARTY_BAU.size(),
		m["aufstiege"], m["gefallene"], m["abschnitte"],
		m["heilkraut"], m["manabluete"], m["reinigungssalz"],
		m["grosser_manatrank"], m["manatrank"], m["grosser_heiltrank"], m["heiltrank"],
		(Time.get_ticks_msec() - start) / 1000])


## `laeufe` Läufe einer Zelle. Rückgabe: boss_erreicht und boss_sieg in %
## (Sieg unter den Läufen, die den Boss erreichen), gross und gross_sieg als
## Zahl der Kämpfe gegen einen großen Boss, jaeh in % der Niederlagen
## vor dem Boss (siehe JAEH_AB), hp/mp mit Streuung in % beim Boss-Start, traenke, aufstiege (je Held) und gefallene als Mittel im
## ersten Abschnitt, abschnitte als Median der geschafften Bosse in Folge.
## Dazu je Kraut (KRAEUTER) die im ersten Abschnitt gefallene Zahl und je
## Trank aus RAST_REZEPTE die dort gebraute Zahl (Mittel über alle Läufe).
func _verschleiss_messen(stufe: int, ausstattung: String, anteil: float, laeufe: int,
		max_abschnitte: int) -> Dictionary:
	var erreicht := 0
	var siege := 0
	var gross := 0
	var gross_sieg := 0
	var jaeh := 0
	var hp: Array[float] = []
	var mp: Array[float] = []
	var traenke := 0.0
	var aufstiege := 0.0
	var gefallene := 0.0
	var abschnitte: Array[int] = []
	var raststaette := {}
	for lauf in laeufe:
		var e := _verschleiss_lauf(stufe, ausstattung, anteil, lauf, max_abschnitte)
		for id: StringName in e["raststaette"]:
			raststaette[id] = float(raststaette.get(id, 0.0)) + float(e["raststaette"][id]) / laeufe
		if e["boss_erreicht"]:
			erreicht += 1
			hp.append(e["hp"])
			mp.append(e["mp"])
			if e["boss_sieg"]:
				siege += 1
			if e["gross"]:
				gross += 1
				gross_sieg += 1 if e["boss_sieg"] else 0
		elif float(e["hp_letzter_kampf"]) >= JAEH_AB:
			jaeh += 1
		traenke += e["traenke"]
		aufstiege += e["aufstiege"]
		gefallene += e["gefallene"]
		abschnitte.append(e["abschnitte"])
	abschnitte.sort()
	var mitte := abschnitte.size() / 2
	var median := float(abschnitte[mitte]) if abschnitte.size() % 2 == 1 \
		else (abschnitte[mitte - 1] + abschnitte[mitte]) / 2.0
	var hp_werte := _mittel_streuung(hp)
	var mp_werte := _mittel_streuung(mp)
	var m := {"boss_erreicht": 100.0 * erreicht / laeufe, "boss_sieg": 100.0 * siege / maxi(1, erreicht),
		"jaeh": 100.0 * jaeh / maxi(1, laeufe - erreicht), "gross": gross, "gross_sieg": gross_sieg,
		"hp": hp_werte[0], "hp_streuung": hp_werte[1], "mp": mp_werte[0], "mp_streuung": mp_werte[1],
		"traenke": traenke / laeufe, "aufstiege": aufstiege / laeufe, "gefallene": gefallene / laeufe,
		"abschnitte": median}
	m.merge(raststaette)
	return m


## [Mittel, Standardabweichung] in Prozent.
static func _mittel_streuung(werte: Array[float]) -> Array[float]:
	if werte.is_empty():
		return [0.0, 0.0]
	var summe := 0.0
	for wert in werte:
		summe += wert
	var mittel := summe / werte.size()
	var quadrate := 0.0
	for wert in werte:
		quadrate += (wert - mittel) * (wert - mittel)
	return [100.0 * mittel, 100.0 * sqrt(quadrate / werte.size())]


## Ein Lauf: Abschnitt für Abschnitt bis zur Niederlage oder max_abschnitte.
## Die Kennzahlen außer "abschnitte" gelten dem ersten Abschnitt.
func _verschleiss_lauf(stufe: int, ausstattung: String, anteil: float, lauf: int,
		max_abschnitte: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	# Ohne Ausstattung und Anteil im Seed: alle Varianten spielen dieselben
	# Kämpfe mit derselben Ausrüstung, die Zeilen sind direkt vergleichbar.
	rng.seed = 4200000 + lauf * 7919 + stufe * 131
	var b := _abschnitt_nahe(stufe, lauf)
	var ziel := HauptDungeon.stufe_fuer_abschnitt(b)
	var level := maxi(1, ziel + _vorsprung)
	# Je Lauf eine andere Ausrüstung (ein einzelner Satz verfälscht die Messung).
	_gear_salz = lauf + 1
	var party := _make_party(level, ziel)
	_gear_salz = 0
	var z := _zustand(party, ausstattung)
	z["wurf"] = lauf
	var zaehler: Dictionary = z["zaehler"]
	var e := {"boss_erreicht": false, "boss_sieg": false, "gross": DungeonGenerator.ist_grosser_boss(b * 3 + 2),
		"hp": 0.0, "mp": 0.0, "traenke": 0,
		"aufstiege": 0.0, "gefallene": 0, "abschnitte": 0, "hp_letzter_kampf": 0.0, "raststaette": zaehler}
	var traenke_start := _traenke(party)
	while int(e["abschnitte"]) < max_abschnitte:
		var a := _abschnitt_spielen(z, b * DungeonGenerator.BOSS_ALLE, anteil)
		if int(e["abschnitte"]) == 0:
			e["boss_erreicht"] = a["boss_erreicht"]
			e["hp"] = a["hp"]
			e["mp"] = a["mp"]
			e["boss_sieg"] = a["sieg"]
			e["hp_letzter_kampf"] = z["hp_vor_kampf"]
			e["traenke"] = traenke_start + int(z["gebraut"]) - _traenke(party)
			e["raststaette"] = zaehler.duplicate()
			e["gefallene"] = z["gefallene"]
			var gewonnen := 0
			for held in party:
				gewonnen += held.level - level
			e["aufstiege"] = float(gewonnen) / party.size()
		if not a["sieg"]:
			break
		e["abschnitte"] += 1
		z["abschnitt"] = e["abschnitte"]
		_nach_kampf(party)
		if z["boss_zaehlt"]:
			z["serie"] += 1
		_ausruestung_erneuern(party, rng, HauptDungeon.stufe_fuer_abschnitt(b))
		b += 1
	if OS.get_environment("VERLAUF") == "1":
		print("    Lauf %2d: Ende in Abschnitt %d (Ebene %d) nach %d Kämpfen, %d Bosse, Party Lv %.1f, HP %.0f %%, MP %.0f %%, %d Tränke übrig"
			% [lauf, b, b * 3 + 1, z["kaempfe"], e["abschnitte"], _level_schnitt(party),
			100.0 * _stand(party, true), 100.0 * _stand(party, false), _traenke(party)])
	(z["lager"] as Node).free()
	return e


## Zustand eines Laufs: Party mit ihrer Ausstattung, Lager und Zähler.
## "lager" gibt der Aufrufer frei. "wurf" unterscheidet Wiederholungen derselben
## festen Ebene (Kampfverlauf und Beute); xp (Summe aller Helden), gold, funde
## und zeit (Sekunden, Zeitmodell bei PFAD) laufen mit.
func _zustand(party: Array[Combatant], ausstattung: String) -> Dictionary:
	for held in party:
		for id: String in AUSSTATTUNGEN[ausstattung]:
			held.item_einstecken(StringName(id))
	# Materialien der Party: eine GameState-Instanz ohne Szene als Lager, damit
	# Bezahlen und Brauen der Code des Spiels sind (Raststaette.brauen).
	var lager: Node = load("res://autoload/game_state.gd").new()
	lager.party = party
	for id in KRAEUTER:
		lager.add_material(id, int(OS.get_environment("KRAEUTER")))
	# zaehler: gefallene Kräuter und gebraute Tränke des ersten Abschnitts.
	var zaehler := {}
	for id in KRAEUTER:
		zaehler[id] = 0
	for rezept: Array in RAST_REZEPTE:
		zaehler[rezept[0]] = 0
		zaehler[rezept[1]] = 0
	return {"portal": null, "karten": {}, "party": party, "serie": 0, "segen": &"", "gefallene": 0, "boss_zaehlt": false,
		"kaempfe": 0, "hp_vor_kampf": 1.0, "abschnitt": 0, "lager": lager, "zaehler": zaehler, "gebraut": 0,
		"rast": OS.get_environment("RASTSTAETTE") != "0", "wurf": 0, "zeit": 0.0, "xp": 0.0, "gold": 0.0, "funde": 0.0,
		"portale": false, "run_seed": 0, "portal_zahl": 0, "portal_siege": 0}


## Karte der Ebene, auf der die Party steht: im Portal die Portal-Karte, sonst
## die feste Karte des Haupt-Dungeons (ohne Echo).
static func _karte(z: Dictionary, ebene: int) -> DungeonCard:
	if z["portal"] != null:
		return z["portal"]
	var karten: Dictionary = z["karten"]
	if not karten.has(ebene):
		karten[ebene] = HauptDungeon.karte_fuer(ebene)
	return karten[ebene]


## Von `ebene` bis zum nächsten Boss, wie sie steht (ohne Heilung davor).
## {"boss_erreicht", "sieg", "hp", "mp"} (hp/mp: Stand beim Boss-Start, 0 bis 1).
func _abschnitt_spielen(z: Dictionary, ebene: int, anteil: float) -> Dictionary:
	var party: Array[Combatant] = z["party"]
	var a := {"boss_erreicht": false, "sieg": false, "hp": 0.0, "mp": 0.0}
	while not DungeonGenerator.ist_boss_ebene(_karte(z, ebene), ebene):
		if not _verschleiss_ebene(z, ebene, anteil) or not _portal_der_ebene(z, ebene):
			return a
		ebene += 1
	_laufen(z, float(_ebene_lesen(_karte(z, ebene), ebene)["ziel"]))
	_versorgen(party, VERSORGUNG_HP_BOSS, VERSORGUNG_MP_BOSS)
	a["boss_erreicht"] = true
	a["hp"] = _stand(party, true)
	a["mp"] = _stand(party, false)
	a["sieg"] = _verschleiss_gruppe(z, ebene, -1, true)
	return a


## Steht im Lauf z["run_seed"] auf dieser Haupt-Ebene ein Portal, nimmt die
## Party es. false = sie wurde darin besiegt.
func _portal_der_ebene(z: Dictionary, ebene: int) -> bool:
	if not z["portale"] or z["portal"] != null or not DungeonPortale.hat_portal(ebene, int(z["run_seed"])) \
			or DungeonGenerator.ebenen_art(_karte(z, ebene), ebene) == DungeonGenerator.EbenenArt.ARENA:
		return true
	z["portal_zahl"] += 1
	var sieg: bool = _portal_spielen(z, PortalKarte.fuer_portal(int(z["run_seed"]), ebene))["sieg"]
	z["portal_siege"] += 1 if sieg else 0
	return sieg


## Eine Portal-Karte von ihrer ersten Ebene bis zum Boss, danach die
## Abschlussprämie. Serie und Segen des Haupt-Laufs ruhen solange.
func _portal_spielen(z: Dictionary, karte: DungeonCard) -> Dictionary:
	var vorher := [z["serie"], z["segen"], z["boss_zaehlt"]]
	z["serie"] = 0
	z["segen"] = &""
	z["portal"] = karte
	var a := _abschnitt_spielen(z, 0, 1.0)
	if a["sieg"]:
		_nach_kampf(z["party"])
		var praemie: Dictionary = (z["lager"] as Node).portal_praemie(karte)
		z["gold"] += int(praemie["gold"])
	z["portal"] = null
	z["serie"] = vorher[0]
	z["segen"] = vorher[1]
	z["boss_zaehlt"] = vorher[2]
	return a


## Eine normale Ebene. false = die Party wurde besiegt.
func _verschleiss_ebene(z: Dictionary, ebene: int, anteil: float) -> bool:
	var card := _karte(z, ebene)
	var party: Array[Combatant] = z["party"]
	var info := _ebene_lesen(card, ebene)
	var gruppen: Array = info["gruppen"]
	var schreine: Array = (info["schreine"] as Array).duplicate()
	var am_weg: Array = []
	var gefunden := 0
	var vor_boss := DungeonGenerator.ist_boss_ebene(card, ebene + 1)
	var weg := 0.0
	for i in gruppen.size():
		weg += float(gruppen[i][1])
		# Der Anteil verteilt sich gleichmäßig über den Weg (0,5 = jede zweite).
		if floori((i + 1) * anteil) == floori(i * anteil):
			continue
		_laufen(z, weg)
		weg = 0.0
		# Schrein j von S liegt hinter dem Anteil (j + 1) / (S + 1) der Gruppen.
		while not schreine.is_empty() \
				and (gefunden + 1) * gruppen.size() <= i * ((info["schreine"] as Array).size() + 1):
			am_weg.append(schreine.pop_front())
			gefunden += 1
		_versorgen(party, VERSORGUNG_HP, VERSORGUNG_MP)
		_schreine_nutzen(z, am_weg, vor_boss, false)
		if not _verschleiss_gruppe(z, ebene, int(gruppen[i][0]), false):
			return false
		_nach_kampf(party)
	_laufen(z, weg + float(info["ziel"]))
	z["gold"] += info["truhengold"]
	am_weg.append_array(schreine)
	_schreine_nutzen(z, am_weg, vor_boss, true)
	if z["rast"]:
		_rast_brauen(z)
	return true


## Raststätte am Ende der Ebene (Ablauf, 5.): braut reihum je Art den größten
## Trank, den die Kräuter hergeben, bis kein lebender Held mehr Platz hat oder
## kein Rezept mehr geht.
func _rast_brauen(z: Dictionary) -> void:
	var party: Array[Combatant] = z["party"]
	var lager: Node = z["lager"]
	var weiter := true
	while weiter:
		weiter = false
		for rezept: Array in RAST_REZEPTE:
			var def: ConsumableDef = null
			for id: StringName in [rezept[0], rezept[1]]:
				var kandidat := ConsumableLibrary.get_def(id)
				if def == null and lager.material_count(rezept[2]) >= int(kandidat.craft_materials[rezept[2]]):
					def = kandidat
			var ziel: Combatant = null
			for held in party:
				if not held.is_alive() or held.items_frei() <= 0:
					continue
				if ziel == null or _traenke_der_art(held, rezept) < _traenke_der_art(ziel, rezept):
					ziel = held
			if def == null or ziel == null or not Raststaette.brauen(def, ziel, lager):
				continue
			weiter = true
			z["gebraut"] += 1
			if int(z["abschnitt"]) == 0:
				z["zaehler"][def.id] += 1


static func _traenke_der_art(held: Combatant, rezept: Array) -> int:
	return held.item_anzahl(rezept[0]) + held.item_anzahl(rezept[1])


## Materialien aus der Kampfbeute ins Lager (wie battle_scene: Gegnerstufe
## der Ebene, Glück der Party, Serienfaktor). Eigener Würfel je Gruppe.
func _beute_einsammeln(z: Dictionary, gegner: Array[Combatant], ebene: int, gegner_id: int, boss: bool) -> void:
	var card := _karte(z, ebene)
	var party: Array[Combatant] = z["party"]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([card.seed, ebene, gegner_id, "beute", int(z["wurf"])])
	var glueck := 0
	for held in party:
		glueck += held.stat(&"luck")
	var beute := LootGenerator.roll_battle_loot(gegner, DungeonGenerator.gegner_stufe(card, ebene), boss, rng,
		glueck / maxi(1, party.size()), card.legendary, DungeonGenerator.serien_faktor(int(z["serie"])),
		boss and card.portal_ebenen == 0 and DungeonGenerator.ist_grosser_boss(ebene))
	var gedeckelt := LootGenerator.funde_deckeln(beute["items"], int(beute["deckel"]))
	z["gold"] += int(beute["gold"]) + int(gedeckelt["gold"])
	z["funde"] += (gedeckelt["items"] as Array).size()
	for id: StringName in beute["materials"]:
		(z["lager"] as Node).add_material(id)
		if int(z["abschnitt"]) == 0 and (z["zaehler"] as Dictionary).has(id):
			z["zaehler"][id] += 1


## Eine Gruppe (oder der Boss) wie im Spiel: Gegner aus dem Seed der Karte,
## Kampf, XP. false = die Party wurde besiegt.
func _verschleiss_gruppe(z: Dictionary, ebene: int, gegner_id: int, boss: bool) -> bool:
	var card := _karte(z, ebene)
	var party: Array[Combatant] = z["party"]
	var rng := RandomNumberGenerator.new()
	rng.seed = EnemyFactory.encounter_seed(card, ebene, gegner_id)
	var gegner := EnemyFactory.make_encounter(card, rng, boss, ebene)
	var stufe := DungeonGenerator.gegner_stufe(card, ebene)
	var xp_anteil := 1.0
	if not boss and ueberlegen(party, stufe):
		xp_anteil = SOFORTSIEG_ANTEIL
	else:
		var lebend := _lebende(party)
		z["kaempfe"] += 1
		z["hp_vor_kampf"] = _stand(party, true)
		var ursache := {}
		if _ursache_messen and not boss and int(z["abschnitt"]) == 0:
			ursache = _gruppen_merkmale(card, gegner, party, stufe)
		var kampf := _verschleiss_kampf(party, gegner, hash([card.seed, ebene, gegner_id, "kampf", int(z["wurf"])]), z["segen"])
		z["segen"] = &""
		var battle: Battle = kampf["battle"]
		z["zeit"] += ZEIT_KAMPF + int(kampf["zuege"]) * ZEIT_ZUG + battle.round_number * (ZEIT_RUNDE + ZEIT_BEFEHLE)
		z["gefallene"] += maxi(0, lebend - _lebende(party))
		if not ursache.is_empty():
			_ursache_abschliessen(ursache, battle, not kampf["won"])
		if not kampf["won"]:
			return false
		# Geflohen (nur in der Ursachen-Messung): die Gruppe bleibt stehen, keine XP.
		if kampf["geflohen"]:
			return true
		# Wie die Kampfszene: XP für alle echten Gegner des Kampfs.
		gegner = []
		for foe in battle.enemies:
			if not foe.is_summon:
				gegner.append(foe)
		# Materialien gibt nur ein gewonnener Kampf (der Sofortsieg gibt nur Gold).
		_beute_einsammeln(z, gegner, ebene, gegner_id, boss)
	# Ob der Boss für die Serie zählt, entscheidet das Level VOR den Sieg-XP.
	if boss:
		z["boss_zaehlt"] = serien_boss_zaehlt(party, stufe)
	var xp := LootGenerator.xp_fuer_helden(gegner, boss, card.card_affix_ids, party,
		DungeonGenerator.serien_faktor(int(z["serie"])))
	for i in party.size():
		z["xp"] += int(xp[party[i]]) * xp_anteil
		if party[i].gain_xp(roundi(int(xp[party[i]]) * xp_anteil)) > 0:
			_aufstieg_einarbeiten(party[i], PARTY_BAU[i])
	return true


## Nachbau von dungeon_scene._ueberlegen: Party-Schnitt minus Gegnerstufe.
static func ueberlegen(party: Array, gegner_stufe: int) -> bool:
	var summe := 0
	for held: Combatant in party:
		summe += held.level
	return float(summe) / maxi(1, party.size()) - gegner_stufe >= DungeonGenerator.UEBERLEGEN_AB


## Nachbau von GameState.serien_boss_zaehlt (der Autoload fehlt der Sim):
## höchstes Level im Kampf minus Gegnerstufe unter UEBERLEGEN_AB.
static func serien_boss_zaehlt(party: Array, gegner_stufe: int) -> bool:
	var hoechstes := 0
	for held: Combatant in party:
		hoechstes = maxi(hoechstes, held.level)
	return hoechstes - gegner_stufe < DungeonGenerator.UEBERLEGEN_AB


## Kampf mit dem Stand, den die Party mitbringt (wie battle_scene._ready:
## Wunden und Brand/Gift/Blutung bleiben, der Schrein-Segen wirkt auf diesen
## Kampf), dazu Tränke aus dem eigenen Inventar.
func _verschleiss_kampf(party: Array[Combatant], gegner: Array[Combatant], seed_value: int,
		segen: StringName) -> Dictionary:
	var battle := Battle.new()
	battle.rng.seed = seed_value
	for held in party:
		held.reset_for_battle(false)
	var wirkung := DungeonGenerator.segen_status(segen)
	if not wirkung.is_empty():
		for held in party:
			if held.is_alive():
				held.add_status(wirkung[0], DungeonGenerator.SEGEN_RUNDEN, wirkung[1])
	if _kampf_log:
		battle.log_line.connect(func(text: String) -> void: print("      | " + text))
	battle.start(party, gegner)
	battle.effekt.connect(_bruch_zaehlen)
	_spur = {"r1": 0.0, "oneshot": 0, "flaeche": 0, "kontrolle": 0, "tote_r2": 0, "heiler_r2": 0, "aufbau": 0, "zuege": 0}
	var geflohen := false
	var zuege := 0
	while not battle.is_over and zuege < MAX_TURNS:
		_runde_planen(battle, party)
		var actor := battle.next_turn()
		if actor == null:
			break
		if actor.is_player and not actor.is_summon:
			if _boss_is_charging(battle):
				_gegen_aufladung(battle, actor)
			elif _mit_flucht and not battle.has_boss() and _lage_schlecht(party):
				geflohen = battle.attempt_flee(actor)
			elif not _trank_zug(battle, actor):
				# Kein Vorrat für den Kampf (_elixiere_packen leerte die Inventare):
				# Jeder nutzt die Elixiere, die er selbst trägt.
				_elixiere[battle] = Combatant.ITEM_PLAETZE
				_spieler_zug(battle, actor)
				if _ursache_messen and battle.round_number <= 2:
					_spur["zuege"] += 1
					if _letzte_aktion in ["buffen", "debuffen", "entzaubern"]:
						_spur["aufbau"] += 1
		elif _ursache_messen:
			var vorher: Array[int] = []
			for held in party:
				vorher.append(held.hp)
			battle.ai_take_turn(actor)
			_spur_gegnerzug(battle, party, vorher)
		elif _sofort_messen:
			var volle: Array[Combatant] = []
			for held in party:
				if held.hp >= 0.9 * held.max_hp:
					volle.append(held)
			battle.ai_take_turn(actor)
			for held in volle:
				_sofort += 0 if held.is_alive() else 1
		else:
			battle.ai_take_turn(actor)
		zuege += 1
	_elixiere.erase(battle)
	_spur["mp_ende"] = _mp_roh(party)
	return {"won": battle.is_over and not battle._living(party).is_empty(), "battle": battle, "geflohen": geflohen,
		"zuege": zuege}


## Trank aus dem eigenen Inventar statt des normalen Zugs? true = getrunken.
func _trank_zug(battle: Battle, actor: Combatant) -> bool:
	# Gefallene gehen vor: das regelt _spieler_zug (Zauber, sonst Elixier).
	for ally in battle.allies_of(actor):
		if not ally.is_alive() and not ally.is_summon and _kann_beleben(actor):
			return false
	var heiltrank := _trank_von(actor, Enums.ConsumableEffect.HEAL_HP)
	var verwundet := battle._am_meisten_verwundet(actor)
	if heiltrank != null and verwundet != null and not _kann_heilen(actor) \
			and float(verwundet.hp) / verwundet.max_hp < TRANK_KAMPF_HP \
			and battle.use_consumable(actor, heiltrank, verwundet):
		actor.item_nehmen(heiltrank.id)
		return true
	var manatrank := _trank_von(actor, Enums.ConsumableEffect.RESTORE_MP)
	if manatrank != null and float(actor.mp) / maxi(1, actor.max_mp) < TRANK_KAMPF_MP \
			and battle.use_consumable(actor, manatrank, actor):
		actor.item_nehmen(manatrank.id)
		return true
	return false


func _kann_beleben(actor: Combatant) -> bool:
	if actor.item_anzahl(&"belebungselixier") > 0:
		return true
	for skill in actor.skills:
		if skill.hat_effekt(Enums.Status.REVIVE) and skill.is_valid(actor) and actor.mp >= skill.get_mp_cost(actor):
			return true
	return false


func _kann_heilen(actor: Combatant) -> bool:
	for skill in actor.skills:
		if Battle.ki_rolle(skill) == &"heilen" and skill.is_valid(actor) and skill.usable_with_weapon(actor) \
				and actor.mp >= skill.get_mp_cost(actor):
			return true
	return false


## Der stärkste Trank mit dieser Wirkung im Inventar des Helden (null: keiner).
static func _trank_von(held: Combatant, wirkung: Enums.ConsumableEffect, kuriert := -1) -> ConsumableDef:
	var bester: ConsumableDef = null
	for id in held.items:
		var def := ConsumableLibrary.get_def(id)
		if def == null or def.effect != wirkung or (kuriert >= 0 and kuriert not in def.cures):
			continue
		if bester == null or def.potency_percent > bester.potency_percent:
			bester = def
	return bester


static func _lebende(party: Array[Combatant]) -> int:
	var zahl := 0
	for held in party:
		if held.is_alive():
			zahl += 1
	return zahl


## Zahl aller Tränke, die die Party trägt.
static func _traenke(party: Array[Combatant]) -> int:
	var summe := 0
	for held in party:
		summe += held.items.size()
	return summe


## HP- bzw. MP-Stand der ganzen Party als Anteil (Gefallene zählen mit 0 HP).
static func _stand(party: Array[Combatant], hp: bool) -> float:
	var ist := 0
	var voll := 0
	for held in party:
		ist += maxi(0, held.hp) if hp else (held.mp if held.is_alive() else 0)
		voll += held.max_hp if hp else held.max_mp
	return float(ist) / maxi(1, voll)


## Laufen im Dungeon: je DOT_TAKT Sekunden ein Tick von Brand, Gift und
## Blutung (Battle.feld_tick, nie tödlich).
func _laufen(z: Dictionary, sekunden: float) -> void:
	var party: Array[Combatant] = z["party"]
	z["zeit"] += sekunden
	for tick in int(sekunden / DOT_TAKT):
		var schaden := 0
		for held in party:
			schaden += Battle.feld_tick(held)
		if schaden == 0:
			return


## Trank außerhalb des Kampfs (Wirkung wie Inventar » Tränke): aus dem
## Inventar des Ziels, sonst von einem anderen Helden. true = benutzt.
func _trank_geben(party: Array[Combatant], ziel: Combatant, wirkung: Enums.ConsumableEffect,
		kuriert := -1) -> bool:
	var traeger: Array[Combatant] = [ziel]
	for held in party:
		if held != ziel:
			traeger.append(held)
	for held in traeger:
		var def := _trank_von(held, wirkung, kuriert)
		if def == null:
			continue
		match wirkung:
			Enums.ConsumableEffect.HEAL_HP:
				ziel.heal(def.heal_amount(ziel))
			Enums.ConsumableEffect.RESTORE_MP:
				ziel.mp = mini(ziel.max_mp, ziel.mp + def.mana_amount(ziel))
			Enums.ConsumableEffect.CURE_AILMENTS:
				for eintrag in ziel.statuses.duplicate():
					if eintrag["status"] in def.cures:
						ziel.statuses.erase(eintrag)
			Enums.ConsumableEffect.REVIVE:
				ziel.hp = maxi(1, roundi(ziel.max_hp * def.potency / 100.0))
		held.item_nehmen(def.id)
		return true
	return false


## Feldzauber eines lebenden Helden auf `ziel`, wenn `passt` den Skill annimmt
## und dem Wirkenden danach `reserve` seiner MP bleibt. true = gewirkt.
func _feld_wirken(party: Array[Combatant], ziel: Combatant, passt: Callable, reserve: float) -> bool:
	for wirker in party:
		if not wirker.is_alive():
			continue
		for skill in wirker.skills:
			if not FeldZauber.ist_feldzauber(skill, wirker) or not passt.call(skill):
				continue
			var ziele := FeldZauber.ziele(skill, wirker, ziel, party)
			if ziel in ziele and FeldZauber.wirkbar(skill, wirker, ziele) \
					and wirker.mp - FeldZauber.kosten(skill, wirker, ziele) >= wirker.max_mp * reserve:
				FeldZauber.wirken(skill, wirker, ziele)
				return true
	return false


## Gleich nach dem Kampf: Gefallene beleben, Gift und Blutung kurieren.
func _nach_kampf(party: Array[Combatant]) -> void:
	for held in party:
		if not held.is_alive() and not _feld_wirken(party, held,
				func(skill: Skill) -> bool: return skill.hat_effekt(Enums.Status.REVIVE), 0.0):
			_trank_geben(party, held, Enums.ConsumableEffect.REVIVE)
	for held in party:
		for leiden: Enums.Status in [Enums.Status.POISON_DOT, Enums.Status.BLEED]:
			if held.is_alive() and held.has_status(leiden) and not _feld_wirken(party, held,
					func(skill: Skill) -> bool: return skill.hat_effekt(Enums.Status.CLEANSE), 0.0):
				_trank_geben(party, held, Enums.ConsumableEffect.CURE_AILMENTS, leiden)


## Vor dem nächsten Kampf: HP und MP bis über die Schwellen bringen, soweit
## Feldzauber und Tränke reichen.
func _versorgen(party: Array[Combatant], hp_schwelle: float, mp_schwelle: float) -> void:
	# Obergrenze: 4 Helden × 10 Tränke plus Zauber.
	for schritt in 80:
		var ziel: Combatant = null
		for held in party:
			if held.is_alive() and float(held.hp) / held.max_hp < hp_schwelle \
					and (ziel == null or float(held.hp) / held.max_hp < float(ziel.hp) / ziel.max_hp):
				ziel = held
		if ziel == null:
			break
		if _feld_wirken(party, ziel, func(skill: Skill) -> bool: return FeldZauber._heilig(skill), MP_RESERVE):
			continue
		if not _trank_geben(party, ziel, Enums.ConsumableEffect.HEAL_HP):
			break
	for held in party:
		for schritt in Combatant.ITEM_PLAETZE * party.size():
			if not held.is_alive() or float(held.mp) / maxi(1, held.max_mp) >= mp_schwelle \
					or not _trank_geben(party, held, Enums.ConsumableEffect.RESTORE_MP):
				break


## Wirkung von Heil- und Manaschrein auf die Party (Nachbau von
## dungeon_scene._use_shrine mit den Werten des Generators).
static func schrein_wirken(party: Array, typ: int) -> void:
	for held: Combatant in party:
		if not held.is_alive():
			continue
		if typ == DungeonGenerator.EventType.SHRINE_HEAL:
			held.heal(roundi(held.max_hp * DungeonGenerator.SCHREIN_HEIL_ANTEIL))
		elif typ == DungeonGenerator.EventType.SHRINE_MANA:
			held.mp = mini(held.max_mp, held.mp + roundi(held.max_mp * DungeonGenerator.SCHREIN_MANA_ANTEIL))


## Schreine am Weg nutzen (siehe Ablauf oben); genutzte verschwinden aus `am_weg`.
func _schreine_nutzen(z: Dictionary, am_weg: Array, vor_boss: bool, ebenen_ende: bool) -> void:
	var party: Array[Combatant] = z["party"]
	var ab := 0.1 if ebenen_ende else SCHREIN_AB
	for typ: int in am_weg.duplicate():
		match typ:
			DungeonGenerator.EventType.SHRINE_HEAL, DungeonGenerator.EventType.SHRINE_MANA:
				var hp := typ == DungeonGenerator.EventType.SHRINE_HEAL
				# Wie im Spiel wirkt der Schrein nur, wenn einem Lebenden etwas fehlt.
				var fehlt := false
				for held in party:
					fehlt = fehlt or (held.is_alive() and (held.hp < held.max_hp if hp else held.mp < held.max_mp))
				if fehlt and 1.0 - _stand(party, hp) >= ab:
					schrein_wirken(party, typ)
					am_weg.erase(typ)
			_:
				# Ein Segen wartet auf den nächsten Kampf; vor dem Boss für ihn aufheben.
				if z["segen"] == &"" and (ebenen_ende or not vor_boss):
					z["segen"] = &"segen_kraft" if typ == DungeonGenerator.EventType.SHRINE_POWER else &"segen_schutz"
					am_weg.erase(typ)


## Gruppen in Laufreihenfolge mit Laufzeit dorthin, Laufzeit zum Ziel der
## Ebene (Treppe bzw. Boss), die Schreine und das Gold aller Truhen — aus der
## echten Karte. In einer Arena folgen die Wellen aufeinander.
## {"gruppen": [[Gegner-ID, Sekunden], …], "ziel": Sekunden, "schreine": [Typ, …], "truhengold": Gold}
func _ebene_lesen(card: DungeonCard, ebene: int) -> Dictionary:
	var schluessel := "%d:%d" % [card.seed, ebene]
	if _ebenen_cache.has(schluessel):
		return _ebenen_cache[schluessel]
	var map := DungeonGenerator.generate(card, ebene)
	var info := {"gruppen": [], "ziel": 0.0, "schreine": [], "truhengold": 0}
	var ort := map.spawn
	if map.has_boss:
		info["ziel"] = _laufzeit(int(map.distances_from(ort).get(map.boss_cell, 0)))
	else:
		var arena := map.ebenen_art == DungeonGenerator.EbenenArt.ARENA
		for welle: Array in (map.arena_wellen if arena else [map.enemies]):
			var offen: Array = welle.duplicate()
			while not offen.is_empty():
				var dist := map.distances_from(ort)
				var naechste: Dictionary = offen[0]
				for gruppe: Dictionary in offen:
					if int(dist.get(gruppe["cell"], 1 << 30)) < int(dist.get(naechste["cell"], 1 << 30)):
						naechste = gruppe
				(info["gruppen"] as Array).append([int(naechste["id"]), _laufzeit(int(dist.get(naechste["cell"], 0)))])
				ort = naechste["cell"]
				offen.erase(naechste)
		info["ziel"] = _laufzeit(int(map.distances_from(ort).get(map.arena_treppe if arena else map.stairs_cell, 0)))
		for truhe: Dictionary in map.chests + ([map.arena_truhe] if arena else []):
			info["truhengold"] += int(truhe.get("gold", 0))
		for ereignis in map.events:
			if int(ereignis["type"]) in SCHREIN_ARTEN:
				(info["schreine"] as Array).append(int(ereignis["type"]))
	_ebenen_cache[schluessel] = info
	return info


## Sekunden für einen Weg von `felder` Feldern.
static func _laufzeit(felder: int) -> float:
	return felder * DungeonMap.TILE_SIZE / LAUF_TEMPO


## Nach einem Aufstieg (Combatant.gain_xp hat schon voll geheilt): die neuen
## Punkte wie in _hero und _trainieren verteilen, Skills neu bauen.
func _aufstieg_einarbeiten(held: Combatant, bau: Dictionary) -> void:
	var gewichte: Dictionary = bau["gewichte"]
	var punkte := held.stat_points
	for stat: StringName in gewichte:
		for i in int(punkte * float(gewichte[stat])):
			held.spend_stat_point(stat)
	while held.stat_points > 0:
		held.spend_stat_point(gewichte.keys()[0])
	for gattung: StringName in bau["training"]:
		held.invest_point(gattung, mini(100 - held.invested(gattung), held.skill_points))
	for gattung: StringName in bau["training"]:
		if held.invested(gattung) >= 100:
			held.meisterschaft = gattung
			break
	held.skills = _skills(held, bau["rezepte"])
	held.recompute_derived()
	held.hp = held.max_hp
	held.mp = held.max_mp


## Rastlager oder Stadt: neue Ausrüstung auf Stufe `gear` anlegen (Beute hat die
## Stufe der Gegner). Heilt nicht: HP und MP bleiben, höchstens bis zum neuen
## Höchstwert.
func _ausruestung_erneuern(party: Array[Combatant], rng: RandomNumberGenerator, gear: int) -> void:
	for i in party.size():
		var held := party[i]
		var hp := held.hp
		var mp := held.mp
		for slot: Enums.EquipSlot in held.equipment.keys():
			held.unequip(slot)
		_ausruesten(held, gear, rng, PARTY_BAU[i]["ausruestung"])
		held.recompute_derived()
		held.hp = mini(hp, held.max_hp)
		held.mp = mini(mp, held.max_mp)


# --- URSACHE=1: Welche Gruppen besiegen die Party vor dem Boss? ------------------

## Zerlegt die Niederlagen der Verschleiß-Messung (Ausstattung „standard“, alle
## Gruppen, erster Abschnitt): Jeder normale Kampf wird mit den Merkmalen
## seiner Gruppe und seinem Verlauf festgehalten. Die Auswertung zeigt, welche
## Merkmale unter den tödlichen Gruppen häufiger sind als unter allen.
##   URSACHE=1 [STUFEN=30,50,100] [LAEUFE=60] [LISTE=1] [SPIELWEISE=0]
## Dazu der Anteil der Sim-KI: dieselben Läufe noch einmal mit Flucht (die
## Party flieht, sobald zwei Helden liegen oder ihr weniger als FLUCHT_AB der
## HP bleiben; echte Fluchtchance, Battle.attempt_flee), ohne Stärken und
## Schwächungen in Alltagskämpfen, und mit beidem (SPIELWEISE=0 lässt das
## weg). LISTE=1 druckt jede tödliche Gruppe einzeln.
const FLUCHT_AB := 0.35

## Je normalem Kampf des ersten Abschnitts ein Eintrag (nur mit _ursache_messen).
var _ursachen: Array = []
var _ursache_messen := false
## Varianten der Sim-KI für die Ursachen-Messung (sonst aus).
var _mit_flucht := false
var _alltag_sparsam := false
## Verlauf des laufenden Kampfs für die Ursachen-Messung.
var _spur := {}


func _ursache() -> void:
	var stufen: Array = [30, 50, 100]
	if OS.get_environment("STUFEN") != "":
		stufen = Array(OS.get_environment("STUFEN").split(",")).map(func(t): return int(t))
	var laeufe := int(OS.get_environment("LAEUFE")) if OS.get_environment("LAEUFE") != "" else VERSCHLEISS_LAEUFE
	for stufe: int in stufen:
		_ursachen.clear()
		_ursache_messen = true
		var m := _verschleiss_messen(stufe, "standard", 1.0, laeufe, 1)
		_ursache_messen = false
		_ursache_auswerten(stufe, laeufe, m)
		if OS.get_environment("SPIELWEISE") == "0":
			continue
		print("  Anteil der Sim-KI (dieselben Läufe, andere Spielweise):   Boss erreicht | Boss-Sieg | Gefallene")
		for variante: Array in [["wie gemessen", false, false], ["mit Flucht", true, false],
				["ohne Stärken im Alltag", false, true], ["Flucht und ohne Stärken", true, true]]:
			_mit_flucht = variante[1]
			_alltag_sparsam = variante[2]
			var v := _verschleiss_messen(stufe, "standard", 1.0, laeufe, 1)
			print("    %-52s %11.0f %% | %7.0f %% | %9.1f" % [variante[0], v["boss_erreicht"], v["boss_sieg"], v["gefallene"]])
		_mit_flucht = false
		_alltag_sparsam = false


func _ursache_auswerten(stufe: int, laeufe: int, m: Dictionary) -> void:
	var alle := _ursachen.size()
	var toedlich: Array = _ursachen.filter(func(e: Dictionary) -> bool: return e["toedlich"])
	print("")
	print("Stufe %d: %d Läufe, %d normale Kämpfe, %d Niederlagen vor dem Boss (%.1f %% der Kämpfe), Boss erreicht %.0f %%"
		% [stufe, laeufe, alle, toedlich.size(), 100.0 * toedlich.size() / maxi(1, alle), m["boss_erreicht"]])
	if toedlich.is_empty():
		return
	# Mittelwerte des Verlaufs: tödliche Kämpfe gegen alle.
	print("  Verlauf (Mittel)                         alle Kämpfe | tödliche")
	for wert: Array in [["gegner", "Gegner je Gruppe", 1.0], ["r1", "Schaden in Runde 1 (% der Party-HP)", 100.0],
			["hp_start", "HP der Party vor dem Kampf (%)", 100.0], ["mp_start", "MP der Party vor dem Kampf (%)", 100.0],
			["runden", "Runden", 1.0], ["aufbau", "Heldenzüge R1–2 für Stärken/Schwächen (%)", 100.0],
			["staerke", "HP der Gruppe / HP der Party", 1.0], ["mp_kosten", "MP-Verbrauch im Kampf (% der Party-MP)", 100.0]]:
		var summe_alle := 0.0
		var summe_tod := 0.0
		for e: Dictionary in _ursachen:
			summe_alle += float(e["werte"][wert[0]])
		for e: Dictionary in toedlich:
			summe_tod += float(e["werte"][wert[0]])
		print("    %-42s %9.1f | %8.1f" % [wert[1], wert[2] * summe_alle / alle, wert[2] * summe_tod / toedlich.size()])
	# Merkmale: Anteil unter allen, unter den tödlichen, Faktor, Sterberate.
	var zahl_alle := {}
	var zahl_tod := {}
	var mp_summe := {}
	var mp_gesamt := 0.0
	for e: Dictionary in _ursachen:
		mp_gesamt += float(e["werte"]["mp_kosten"])
		for merkmal: String in e["merkmale"]:
			zahl_alle[merkmal] = int(zahl_alle.get(merkmal, 0)) + 1
			mp_summe[merkmal] = float(mp_summe.get(merkmal, 0.0)) + float(e["werte"]["mp_kosten"])
			if e["toedlich"]:
				zahl_tod[merkmal] = int(zahl_tod.get(merkmal, 0)) + 1
	var zeilen: Array = []
	for merkmal: String in zahl_tod:
		var anteil_alle := float(zahl_alle[merkmal]) / alle
		var anteil_tod := float(zahl_tod[merkmal]) / toedlich.size()
		zeilen.append([anteil_tod / anteil_alle, merkmal, anteil_alle, anteil_tod, zahl_tod[merkmal],
			float(zahl_tod[merkmal]) / zahl_alle[merkmal], float(mp_summe[merkmal]) / zahl_alle[merkmal],
			float(mp_summe[merkmal]) / maxf(0.0001, mp_gesamt)])
	zeilen.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("  MP je Kampf: Verbrauch der Party in % ihrer MP; MP-Anteil: Anteil am MP-Verbrauch aller Kämpfe.")
	print("  Merkmal (mindestens 3 tödliche Gruppen)         unter allen | unter tödlichen | Faktor | tödlich | Sterberate | MP je Kampf | MP-Anteil")
	for zeile: Array in zeilen:
		if int(zeile[4]) >= 3:
			print("    %-46s %8.1f %% | %13.1f %% | %5.1fx | %7d | %8.1f %% | %9.1f %% | %7.1f %%" % [zeile[1], 100.0 * zeile[2],
				100.0 * zeile[3], zeile[0], zeile[4], 100.0 * zeile[5], 100.0 * zeile[6], 100.0 * zeile[7]])
	if OS.get_environment("LISTE") == "1":
		for e: Dictionary in toedlich:
			print("    † %s" % e["text"])


## Merkmale einer Gruppe vor dem Kampf (Zusammensetzung, Karte, Lage der Party).
func _gruppen_merkmale(card: DungeonCard, gegner: Array[Combatant], party: Array[Combatant], stufe: int) -> Dictionary:
	var merkmale: Array[String] = ["Größe %d" % gegner.size()]
	var champions := 0
	var eliten := 0
	var auren := 0
	var schichten := 0
	var einzeln := {}
	var namen: Array[String] = []
	for foe in gegner:
		namen.append(foe.display_name)
		var rang := String(foe.get_meta(&"rang", ""))
		champions += 1 if rang == "champion" else 0
		eliten += 1 if rang != "" else 0
		auren += 1 if not (foe.get_meta(&"auren", []) as Array).is_empty() else 0
		schichten += 1 if foe.has_meta(&"element_schicht") else 0
		einzeln["Grundtyp: %s" % foe.archetype_id] = true
		if foe.eigenheit != &"":
			einzeln["Eigenheit: %s" % foe.eigenheit] = true
		if foe.has_meta(&"variante"):
			einzeln["Variante: %s" % foe.get_meta(&"variante")] = true
		if foe.get_meta(&"gulden", false) or foe.has_meta(&"sonder"):
			einzeln["Sondergegner (gülden, strahlend)"] = true
		# Elite-Merkmale stehen in eckigen Klammern im Namen.
		if foe.display_name.contains("["):
			for merkmal in foe.display_name.get_slice("[", 1).get_slice("]", 0).split(", "):
				einzeln["Merkmal: %s" % merkmal] = true
	merkmale.append_array(einzeln.keys())
	for grenze in [1, 2]:
		if champions >= grenze:
			merkmale.append("Champions ≥ %d" % grenze)
		if auren >= grenze:
			merkmale.append("Auren-Träger ≥ %d" % grenze)
	for grenze in [1, 2, 3]:
		if eliten >= grenze:
			merkmale.append("Elite oder Champion ≥ %d" % grenze)
	if gegner.any(func(foe: Combatant) -> bool: return foe.has_meta(&"gruppen_deckel")):
		merkmale.append("Gruppen-Deckel greift")
	if gegner.size() >= 4 and eliten >= 2:
		merkmale.append("Größe ≥ 4 mit Elite oder Champion ≥ 2")
	var gruppen_hp := 0
	for foe in gegner:
		gruppen_hp += foe.max_hp
	var party_hp := 0
	for held in party:
		party_hp += held.max_hp
	var staerke := float(gruppen_hp) / maxi(1, party_hp)
	for grenze: float in [1.5, 2.0, 3.0]:
		if staerke >= grenze:
			merkmale.append("HP der Gruppe ≥ %.1f × HP der Party" % grenze)
	if eliten == 0:
		merkmale.append("ohne Elite")
	if schichten >= 3:
		merkmale.append("Element-Schicht ≥ 3")
	for affix in card.card_affix_ids:
		merkmale.append("Karte: %s" % affix)
	if card.rarity_level_bonus() > 0:
		merkmale.append("Karte: seltener (+%d Stufen)" % card.rarity_level_bonus())
	var level := 0.0
	for held in party:
		level += held.level
	if stufe > level / party.size():
		merkmale.append("Gegner über dem Party-Level")
	var hp := _stand(party, true)
	var mp := _stand(party, false)
	if hp < JAEH_AB:
		merkmale.append("Party vor dem Kampf unter %d %% HP" % roundi(JAEH_AB * 100))
	if mp < 0.3:
		merkmale.append("Party vor dem Kampf unter 30 % MP")
	return {"merkmale": merkmale, "text": "%s  (HP %.0f %%, MP %.0f %%)" % [" + ".join(namen), 100.0 * hp, 100.0 * mp],
		"werte": {"gegner": gegner.size(), "hp_start": hp, "mp_start": mp, "staerke": staerke, "mp_roh": _mp_roh(party)}}


## Ergänzt den Eintrag um den Verlauf des Kampfs (_spur) und seinen Ausgang.
func _ursache_abschliessen(eintrag: Dictionary, battle: Battle, toedlich: bool) -> void:
	var merkmale: Array[String] = eintrag["merkmale"]
	eintrag["toedlich"] = toedlich
	eintrag["werte"]["r1"] = _spur["r1"]
	eintrag["werte"]["mp_kosten"] = maxf(0.0, float(eintrag["werte"]["mp_roh"]) - float(_spur["mp_ende"]))
	eintrag["werte"]["runden"] = battle.round_number
	eintrag["werte"]["aufbau"] = float(_spur["aufbau"]) / maxi(1, int(_spur["zuege"]))
	if float(_spur["r1"]) >= 0.4:
		merkmale.append("Verlauf: Runde 1 kostet ≥ 40 % der Party-HP")
	if int(_spur["oneshot"]) > 0:
		merkmale.append("Verlauf: One-Shot (≥ 90 % HP, ein Zug)")
	if int(_spur["flaeche"]) > 0:
		merkmale.append("Verlauf: ein Gegnerzug trifft ≥ 3 Helden")
	if int(_spur["kontrolle"]) > 0:
		merkmale.append("Verlauf: Held betäubt oder eingefroren")
	if int(_spur["tote_r2"]) > 0:
		merkmale.append("Verlauf: Held fällt bis Runde 2")
	if int(_spur["heiler_r2"]) > 0:
		merkmale.append("Verlauf: Heiler fällt bis Runde 2")
	eintrag["text"] += "  R1 %.0f %%, %d Runden" % [100.0 * float(_spur["r1"]), battle.round_number]
	_ursachen.append(eintrag)


## Verlauf eines Gegnerzugs festhalten: `vorher` = HP der Helden davor.
func _spur_gegnerzug(battle: Battle, party: Array[Combatant], vorher: Array[int]) -> void:
	var voll := 0
	var verlust := 0
	var getroffen := 0
	for i in party.size():
		var held := party[i]
		voll += held.max_hp
		var weg := vorher[i] - maxi(0, held.hp)
		if weg <= 0:
			continue
		verlust += weg
		getroffen += 1
		if not held.is_alive():
			if float(vorher[i]) / held.max_hp >= 0.9:
				_spur["oneshot"] += 1
			if battle.round_number <= 2:
				_spur["tote_r2"] += 1
				if i == party.size() - 1:
					_spur["heiler_r2"] += 1
	if getroffen >= 3:
		_spur["flaeche"] += 1
	if battle.round_number <= 1:
		_spur["r1"] += float(verlust) / maxi(1, voll)
	for held in party:
		if held.is_alive() and (held.has_status(Enums.Status.STUN) or held.has_status(Enums.Status.FROZEN)):
			_spur["kontrolle"] += 1
			break


## MP der Party als Anteil, Gefallene mitgezählt (für den Verbrauch im Kampf).
static func _mp_roh(party: Array[Combatant]) -> float:
	var ist := 0
	var voll := 0
	for held in party:
		ist += held.mp
		voll += held.max_mp
	return float(ist) / maxi(1, voll)


## Lage, in der ein Mensch fliehen würde (nur für die Ursachen-Messung).
func _lage_schlecht(party: Array[Combatant]) -> bool:
	return _lebende(party) <= party.size() - 2 or _stand(party, true) < FLUCHT_AB
