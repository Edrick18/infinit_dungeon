extends SceneTree
## Balancing-Simulation: spielt Auto-Kämpfe und komplette Dungeon-Läufe
## (Party Level L vs. Karte Stufe T) und druckt eine Ergebnistabelle.
##   godot\Godot_v4.7-stable_win64_console.exe --headless -s scripts/dev/balance_sim.gd
## Kein Test (kein OK/FEHLER) — ein Werkzeug, um Skalierungs-Schrauben zu prüfen.
## Env-Schalter: VERSCHLEISS=1 (Verschleiß über einen Abschnitt mit Tränken,
## Schreinen und Feldzaubern, siehe unten), URSACHE=1 (welche Gruppen die
## Party vor dem Boss besiegen), BOSS=1 (Boss-Tabelle, mit STUFEN=40,50,60 eigene Stufen),
## BOSSDIAG=1 (Sieg-% je Boss-Typ; NACH=mods gruppiert nach Modifikatoren),
## KURVE=1 (Schaden Party↔Boss pro Runde je Level), SOLO=1 (Schaden je Held allein,
## 6 Runden inkl. Brand/Gift), SKILLS=1 (je Skill, NURBOSS=1 ohne Begleiter),
## LEGACY=1 (Belohnung des Legacy-Bosses je Zahl besiegter Bosse, ohne Kämpfe),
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


func _init() -> void:
	print("Party-Level vs. Kartenstufe — %d Läufe pro Zelle" % RUNS_PER_CELL)
	print("Lauf = %d Kämpfe + Boss ohne Heilung dazwischen, keine Tränke (genauer: VERSCHLEISS=1)" % BATTLES_PER_RUN)
	print("")
	print("  L=Level T=Tier | Einzelkampf% | Lauf geschafft% | Ø Runden/Kampf")
	var pairs := [[1, 1], [3, 3], [5, 5], [8, 8], [12, 12], [5, 3], [5, 8], [10, 13],
			# Endgame-Zellen (Exponential-Skalierung): hält die Balance auch
			# auf hohen Stufen? [Level, Kartenstufe] — Gear = eigenes Level.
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
	# BOSS=1: Gegner-Druck pro Kartenstufe — normale Kämpfe vs. Boss (DQ9-Prinzip:
	# normale Gegner sind Alltag, der Boss ist die Hürde).
	if OS.get_environment("GEFAHR") == "1":
		_gefahr()
		quit(0)
		return
	if OS.get_environment("TIEFE") == "1":
		_tiefenlauf()
		quit(0)
		return
	if OS.get_environment("LEGACY") == "1":
		_legacy_belohnung()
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
	if _sammeln(battle, actor):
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
		battle.use_skill(actor, skill, battle._ki_angriffsziel(actor, skill, foes))
		return
	_letzte_aktion = "grundangriff"
	battle.basic_attack(actor, foes[battle.rng.randi_range(0, foes.size() - 1)])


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
	for gegner in battle._living(battle.opponents_of(actor)):
		if gegner.stand_max <= 0 or battle.taumelt(gegner):
			continue
		if gegner.stand <= 0:
			return true
		var spaeter := 0
		for wer in battle._queue:
			if wer != actor and wer.is_player and not wer.is_summon and wer.is_alive():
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


## Pro Kartenstufe T (Party-Level = T): normale Kämpfe (Sieg-%, HP-Verlust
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
## früher tiefsten Ebene (Kartenstufe + bis zu 4 Stufen). Ein normaler
## Ebenen-Index des passenden Abschnitts — kein großer Boss, keine Tiefe.
static func _alte_boss_ebene(card: DungeonCard) -> int:
	return DungeonGenerator.BOSS_ALLE * (clampi(1 + (card.tier - 1) / 4, 1, 5) - 1)


# --- TIEFE=1: Tiefenlauf über endlose Ebenen (nur Messung) ---------------------

## Eine Party steigt von Ebene 1 bis TIEFE_EBENEN (60) ab: je normaler Ebene
## TIEFE_KAEMPFE Kämpfe, jede dritte Ebene der Boss. Keine Heilung nach dem
## Kampf und keine am Rastlager: HP und MP bleiben, bis ein Aufstieg voll
## heilt. XP mit der echten Formel (geteilt auf 4 Helden, Level-Faktor); die
## Ausrüstung folgt dem eigenen Level (wie gefundene Beute). Eine Niederlage
## beendet den Lauf. Dasselbe auf einer legendären Karte (Legacy +2 je Boss,
## Deckel +40). Die Tabelle zeigt, wie Party- und Gegnerlevel über viele
## Ebenen auseinanderlaufen; wie weit eine versorgte Party wirklich kommt,
## misst VERSCHLEISS=1.
## Nicht abgebildet: Tränke, Schreine, Feldzauber, bleibende Zustände
## (_run_battle löscht sie je Kampf), Bank-Helden, Kampfregeln der Tiefe (die
## Sim nutzt keine Befehlssperren), Sofortsiege und Flucht.
##   TIEFE=1 [TIEFE_STUFEN=1,10,30] [LAEUFE=5] [TIEFE_EBENEN=60] [TIEFE_KAEMPFE=5]
const TIEFE_BLOCK := 10


func _tiefenlauf() -> void:
	var stufen: Array = [1, 10, 30]
	if OS.get_environment("TIEFE_STUFEN") != "":
		stufen = Array(OS.get_environment("TIEFE_STUFEN").split(",")).map(func(t): return int(t))
	var laeufe := int(OS.get_environment("LAEUFE")) if OS.get_environment("LAEUFE") != "" else 5
	var ebenen := int(OS.get_environment("TIEFE_EBENEN")) if OS.get_environment("TIEFE_EBENEN") != "" else 60
	var kaempfe := int(OS.get_environment("TIEFE_KAEMPFE")) if OS.get_environment("TIEFE_KAEMPFE") != "" else 5
	print("Tiefenlauf: %d Läufe je Zeile, %d Kämpfe je Ebene, Boss alle %d Ebenen, bis Ebene %d"
		% [laeufe, kaempfe, DungeonGenerator.BOSS_ALLE, ebenen])
	for stufe in stufen:
		for legendaer in [false, true]:
			_tiefen_tabelle(stufe, legendaer, laeufe, ebenen, kaempfe)


func _tiefen_tabelle(stufe: int, legendaer: bool, laeufe: int, ebenen: int, kaempfe: int) -> void:
	var bloecke := ceili(float(ebenen) / TIEFE_BLOCK)
	# Je Block: Summen über alle Läufe, die den Block erreicht haben.
	var daten := []
	for b in bloecke:
		daten.append({"erreicht": 0, "party": 0.0, "gegner": 0.0, "boss_lv": 0.0, "bosse": 0,
			"kampf": 0, "kampf_sieg": 0, "boss": 0, "boss_sieg": 0})
	var tiefste: Array[int] = []
	for lauf in laeufe:
		var rng := RandomNumberGenerator.new()
		rng.seed = 700000 + lauf * 811 + stufe * 37 + (1 if legendaer else 0)
		var card := CardFactory.make_card(stufe, rng)
		card.sonderregel = &""
		card.sonderregel_2 = &""
		card.card_affix_ids = []
		card.card_rarity = Enums.Rarity.LEGENDARY if legendaer else Enums.Rarity.COMMON
		card.legendary = legendaer
		card.times_completed = 0
		var level := stufe
		var xp := 0
		var party := _make_party(level, level)
		var erreicht := 0
		var lebt := true
		for ebene in ebenen:
			var block: Dictionary = daten[ebene / TIEFE_BLOCK]
			if ebene % TIEFE_BLOCK == 0:
				block["erreicht"] += 1
				block["party"] += level
				block["gegner"] += DungeonGenerator.gegner_stufe(card, ebene)
			erreicht = ebene + 1
			var boss := DungeonGenerator.ist_boss_ebene(card, ebene)
			for k in (1 if boss else kaempfe):
				var foes := EnemyFactory.make_encounter(card, rng, boss, ebene)
				if boss:
					block["boss_lv"] += foes[0].level
					block["bosse"] += 1
				var ergebnis := _run_battle(party, foes, rng.randi())
				block["boss" if boss else "kampf"] += 1
				if not ergebnis["won"]:
					lebt = false
					break
				block["boss_sieg" if boss else "kampf_sieg"] += 1
				# XP wie im Spiel: Kampf-XP mit Level-Faktor, geteilt auf 4 Helden.
				xp += maxi(1, roundi(LootGenerator.xp_fuer(foes, boss, [], level) / 4.0))
				var vorher := level
				while xp >= Combatant.xp_bedarf(level):
					xp -= Combatant.xp_bedarf(level)
					level += 1
				if level != vorher:
					party = _make_party(level, level)  # Aufstieg heilt voll
				else:
					# Keine Heilung nach dem Kampf, auch nicht am Rastlager
					# (Lutz 2026-11-09) — nur Brand/Gift/Blutung bleiben.
					for held in party:
						held.reset_for_battle(false)
			if not lebt:
				break
			if boss:
				card.times_completed += 1
		tiefste.append(erreicht)
	tiefste.sort()
	print("")
	print("Kartenstufe %d%s — erreichte Ebene je Lauf: %s" % [stufe, " (legendär)" if legendaer else "",
		", ".join(tiefste.map(func(e): return str(e)))])
	print("  Ebenen  | Läufe | Ø Party-Lv | Ø Gegner-Lv | Abstand | Ø Boss-Lv | Kämpfe Sieg | Boss Sieg")
	for b in bloecke:
		var d: Dictionary = daten[b]
		if d["erreicht"] == 0:
			continue
		var n := float(d["erreicht"])
		print("  %2d–%2d   | %5d | %10.1f | %11.1f | %+7.1f | %9s | %10.0f %% | %6s" % [
			b * TIEFE_BLOCK + 1, mini(ebenen, (b + 1) * TIEFE_BLOCK), d["erreicht"],
			d["party"] / n, d["gegner"] / n, d["party"] / n - d["gegner"] / n,
			"%.1f" % (d["boss_lv"] / d["bosse"]) if d["bosse"] > 0 else "–",
			100.0 * d["kampf_sieg"] / maxi(1, d["kampf"]),
			"%d/%d" % [d["boss_sieg"], d["boss"]]])


# --- LEGACY=1: Belohnung des Legacy-Bosses (nur Messung, keine Kämpfe) ----------

## Was der Boss einer legendären Karte je Zahl besiegter Bosse an XP, Gold und
## Material bringt, im Verhältnis zu einem normalen Kampf derselben Karte. Der
## Boss steht jedes Mal auf derselben Ebene (der ersten Boss-Ebene), damit nur
## der Legacy-Zuwachs wirkt. Gold = Kampfgold plus Gold der Funde über dem
## Deckel (funde_deckeln, ohne Auto-Verkauf); XP vor der Teilung auf die Helden,
## mit dem Level-Faktor eines Helden auf der Gegnerstufe der Ebene. „Anteil“ =
## Anteil des Bosses an Boss plus den normalen Kämpfen der zwei Ebenen davor.
## „Teile“ = Funde nach dem Deckel (funde_deckeln); „Besondere“ = gewürfelte Teile
## mit Boss-, Regelbruch- oder Wandel-Affix (BeuteFilter.ist_besonders), die der
## Deckel nie umwandelt.
## „Lv/Held“ = Teil einer Stufe, den ein Held von der Boss-XP bekommt (vier
## Helden teilen), auf der Gegnerstufe der Ebene und auf dem Level des Bosses.
## Der Boss hat Begleiter (und die sind je Karte anders, bis hin zum
## Metallschleim-Stapel mit ×12 XP): darum Mittel über KARTEN Karten derselben
## Stufe.
##   LEGACY=1 [STUFEN=10,30,60] [ABSCHLUESSE=0,5,10,20,40,100] [WUERFE=480] [KARTEN=24] [DETAIL=1]
const LEGACY_NORMAL_GRUPPEN := 40  ## Gruppen, über die der normale Kampf gemittelt wird


func _legacy_belohnung() -> void:
	var stufen: Array = [10, 30, 60]
	if OS.get_environment("STUFEN") != "":
		stufen = Array(OS.get_environment("STUFEN").split(",")).map(func(t): return int(t))
	var abschluesse: Array = [0, 5, 10, 20, 40, 100]
	if OS.get_environment("ABSCHLUESSE") != "":
		abschluesse = Array(OS.get_environment("ABSCHLUESSE").split(",")).map(func(t): return int(t))
	var wuerfe := int(OS.get_environment("WUERFE")) if OS.get_environment("WUERFE") != "" else 480
	var karten_zahl := int(OS.get_environment("KARTEN")) if OS.get_environment("KARTEN") != "" else 24
	var je_karte := maxi(1, wuerfe / karten_zahl)
	print("Legacy-Boss: Belohnung je besiegtem Boss (Mittel über %d Karten mit je %d Würfen), Boss auf Ebene %d, normale Kämpfe auf Ebene %d"
		% [karten_zahl, je_karte, DungeonGenerator.BOSS_ALLE, DungeonGenerator.BOSS_ALLE - 1])
	for stufe in stufen:
		var karten: Array[DungeonCard] = []
		for k in karten_zahl:
			var rng := RandomNumberGenerator.new()
			rng.seed = 910000 + stufe * 37 + k * 101
			var card := CardFactory.make_card(stufe, rng)
			card.sonderregel = &""
			card.sonderregel_2 = &""
			card.card_affix_ids = []
			card.card_rarity = Enums.Rarity.LEGENDARY
			card.legendary = true
			card.times_completed = 0
			karten.append(card)
		var boss_ebene := DungeonGenerator.BOSS_ALLE - 1
		var held_level := DungeonGenerator.gegner_stufe(karten[0], boss_ebene)
		var normal := _legacy_messen(karten, boss_ebene - 1, false, je_karte, held_level)
		var gruppen := float(DungeonGenerator.gruppen_auf(karten[0], boss_ebene - 1) * (DungeonGenerator.BOSS_ALLE - 1))
		var lv_xp := float(Combatant.xp_bedarf(held_level))
		print("")
		print("Kartenstufe %d (legendär), Helden Lv %d, ein normaler Kampf: XP %.0f, Gold %.0f (%.0f direkt), %.1f Material, %.2f Besondere; %.0f Gruppen je Abschnitt"
			% [stufe, held_level, normal["xp"], normal["gold"], normal["direkt"], normal["material"], normal["besonders"], gruppen])
		print("  Abschl | Boss-Lv | Beute× |   XP× |  XP Boss | ×Normal | Anteil | Lv/Held | Lv/Held auf Boss-Lv | Gold Boss | ×Normal | Anteil | davon Überschuss | Material | Teile | Besondere")
		for n in abschluesse:
			for card in karten:
				card.times_completed = n
			var boss := _legacy_messen(karten, boss_ebene, true, je_karte, held_level)
			if OS.get_environment("DETAIL") == "1":
				for card in karten.slice(0, 3):
					var detail_rng := RandomNumberGenerator.new()
					detail_rng.seed = EnemyFactory.encounter_seed(card, boss_ebene, -1)
					for foe in EnemyFactory.make_encounter(card, detail_rng, true, boss_ebene):
						print("    %s: Lv %d, XP× %.2f, Beute× %.2f, Basis-XP %.1f" % [foe.display_name, foe.level, foe.xp_mult,
							foe.loot_mult, 8 + foe.level * 4 + foe.level * foe.level / 20.0])
			# Held auf dem Level des Bosses: ohne den Level-Faktor (+50 % bei 10 Level Abstand).
			var xp_gleich: float = boss["xp"] / LootGenerator.xp_level_faktor(held_level, roundi(boss["level"]))
			print("  %6d | %7d | %6.2f | %5.2f | %8.0f | %7.1f | %5.0f %% | %6.0f %% | %18.0f %% | %9.0f | %7.1f | %5.0f %% | %16.0f | %8.1f | %5.2f | %9.2f"
				% [n, boss["level"], boss["loot_mult"], boss["xp_mult"], boss["xp"], boss["xp"] / normal["xp"],
				100.0 * boss["xp"] / (boss["xp"] + gruppen * normal["xp"]),
				100.0 * boss["xp"] / 4.0 / lv_xp,
				100.0 * xp_gleich / 4.0 / float(Combatant.xp_bedarf(roundi(boss["level"]))),
				boss["gold"], boss["gold"] / normal["gold"],
				100.0 * boss["gold"] / (boss["gold"] + gruppen * normal["gold"]),
				boss["ueberschuss"], boss["material"], boss["teile"], boss["besonders"]])


## Mittel einer Begegnung dieser Ebene über alle Karten: Boss (je Karte eine feste
## Gruppe, nur die Beute wird neu gewürfelt) oder normale Gruppen (reihum
## LEGACY_NORMAL_GRUPPEN), je_karte Würfe.
func _legacy_messen(karten: Array[DungeonCard], ebene: int, boss: bool, je_karte: int, held_level: int) -> Dictionary:
	var summe := {"level": 0.0, "loot_mult": 0.0, "xp_mult": 0.0, "xp": 0.0, "gold": 0.0,
		"direkt": 0.0, "ueberschuss": 0.0, "material": 0.0, "teile": 0.0, "besonders": 0.0}
	for card in karten:
		var tier := DungeonGenerator.gegner_stufe(card, ebene)
		for i in je_karte:
			var rng := RandomNumberGenerator.new()
			rng.seed = EnemyFactory.encounter_seed(card, ebene, -1 if boss else i % LEGACY_NORMAL_GRUPPEN)
			var gegner := EnemyFactory.make_encounter(card, rng, boss, ebene)
			var wurf := RandomNumberGenerator.new()
			wurf.seed = 5150 + i * 131
			var beute := LootGenerator.roll_battle_loot(gegner, tier, boss, wurf, 0, boss and card.legendary)
			var gedeckelt := LootGenerator.funde_deckeln(beute["items"], int(beute["deckel"]))
			summe["level"] += gegner[0].level
			summe["loot_mult"] += gegner[0].loot_mult
			summe["xp_mult"] += gegner[0].xp_mult
			summe["xp"] += LootGenerator.xp_fuer(gegner, boss, [], held_level)
			summe["gold"] += int(beute["gold"]) + int(gedeckelt["gold"])
			summe["direkt"] += int(beute["gold"])
			summe["ueberschuss"] += int(gedeckelt["gold"])
			summe["material"] += (beute["materials"] as Array).size()
			summe["teile"] += (gedeckelt["items"] as Array).size()
			for item: ItemInstance in beute["items"]:
				if BeuteFilter.ist_besonders(item):
					summe["besonders"] += 1
	for schluessel in summe:
		summe[schluessel] /= karten.size() * je_karte
	return summe


# --- VERSCHLEISS=1: Verschleiß über einen Abschnitt -----------------------------

## Seit „keine Heilung nach dem Kampf“ (Lutz 2026-11-09) entscheidet nicht der
## einzelne Kampf, sondern was von HP, MP und Tränken beim Boss noch da ist.
## Diese Messung spielt deshalb ganze Abschnitte (zwei normale Ebenen und die
## Boss-Ebene) ohne Auffrischen, so nah am Spiel wie die Sim es kann:
##   VERSCHLEISS=1 [STUFEN=10,30,50,100] [LAEUFE=60] [ABSCHNITTE=6] [VERLAUF=1]
##       [AUSSTATTUNG=standard] [ANTEIL=1.0]   (nur diese Zeilen, für schnelle Vergleiche)
##       [RASTSTAETTE=0] (ohne Raststätte: der Stand vor ihrem Einbau)
##       [KRAEUTER=0] (Startbestand je Kraut: Heilkraut, Manablüte, Reinigungssalz)
##   godot\Godot_v4.7-stable_win64_console.exe --headless -s scripts/dev/balance_sim.gd
## Ausgabe: je Anteil bekämpfter Gruppen (alle / jede zweite) eine Tabelle mit
## einer Zeile je Kartenstufe und Ausstattung (die volle Tabelle braucht rund
## 10 Minuten). VERLAUF=1 druckt zusätzlich je Lauf, wo er endete (Ebene, Zahl
## der Kämpfe, Stand der Party).
##
## Aus dem Spielcode (keine Kopien): Karte (CardFactory.make_card), Ebenen mit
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
## Ablauf eines Laufs: Die Party startet voll auf Level = Kartenstufe mit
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
## die Party Ausrüstung auf ihrem neuen Level an (wie gefundene Beute).
##
## Nicht abgebildet: Kampfregeln der Sonder-Dungeons und der Tiefe,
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


func _verschleiss() -> void:
	var stufen: Array = VERSCHLEISS_STUFEN
	if OS.get_environment("STUFEN") != "":
		stufen = Array(OS.get_environment("STUFEN").split(",")).map(func(t): return int(t))
	var laeufe := int(OS.get_environment("LAEUFE")) if OS.get_environment("LAEUFE") != "" else VERSCHLEISS_LAEUFE
	var abschnitte := int(OS.get_environment("ABSCHNITTE")) if OS.get_environment("ABSCHNITTE") != "" \
		else VERSCHLEISS_ABSCHNITTE
	print("Verschleiß über einen Abschnitt (2 Ebenen + Boss), Party-Level = Kartenstufe, %d Läufe je Zeile" % laeufe)
	print("HP/MP: Stand der Party beim Boss-Start in % (Mittel ± Streuung der Läufe, die ihn erreichen).")
	print("Boss-Sieg: Anteil dieser Läufe. Tränke, Level-Ups (je Held) und Gefallene: Mittel im ersten Abschnitt.")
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
		print("Stufe | Ausstattung | Boss erreicht |   Jäh | HP beim Boss | MP beim Boss | Boss-Sieg |  Tränke | Level-Ups | Gefallene | Weiter hinab |     Kräuter H/M/S |   Gebraut Mana / Heilung")
		for stufe in stufen:
			for ausstattung: String in AUSSTATTUNGEN:
				if OS.get_environment("AUSSTATTUNG") not in ["", ausstattung]:
					continue
				var start := Time.get_ticks_msec()
				var m := _verschleiss_messen(stufe, ausstattung, anteil, laeufe, abschnitte)
				print("%5d | %-11s | %11.0f %% | %5s | %5.0f ± %2.0f %% | %5.0f ± %2.0f %% | %7.0f %% | %4.1f/%2d | %9.1f | %9.1f | %12.1f | %5.1f/%5.1f/%5.1f | %4.1f+%4.1f / %4.1f+%4.1f   (%d s)" % [
					stufe, ausstattung, m["boss_erreicht"], "%.0f %%" % m["jaeh"] if m["boss_erreicht"] < 100.0 else "–",
					m["hp"], m["hp_streuung"], m["mp"], m["mp_streuung"],
					m["boss_sieg"], m["traenke"], (AUSSTATTUNGEN[ausstattung] as Array).size() * PARTY_BAU.size(),
					m["aufstiege"], m["gefallene"], m["abschnitte"],
					m["heilkraut"], m["manabluete"], m["reinigungssalz"],
					m["grosser_manatrank"], m["manatrank"], m["grosser_heiltrank"], m["heiltrank"],
					(Time.get_ticks_msec() - start) / 1000])


## `laeufe` Läufe einer Zelle. Rückgabe: boss_erreicht und boss_sieg in %
## (Sieg unter den Läufen, die den Boss erreichen), jaeh in % der Niederlagen
## vor dem Boss (siehe JAEH_AB), hp/mp mit Streuung in % beim Boss-Start, traenke, aufstiege (je Held) und gefallene als Mittel im
## ersten Abschnitt, abschnitte als Median der geschafften Bosse in Folge.
## Dazu je Kraut (KRAEUTER) die im ersten Abschnitt gefallene Zahl und je
## Trank aus RAST_REZEPTE die dort gebraute Zahl (Mittel über alle Läufe).
func _verschleiss_messen(stufe: int, ausstattung: String, anteil: float, laeufe: int,
		max_abschnitte: int) -> Dictionary:
	var erreicht := 0
	var siege := 0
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
		"jaeh": 100.0 * jaeh / maxi(1, laeufe - erreicht),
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
	# Ohne Ausstattung und Anteil im Seed: alle Varianten spielen dieselbe
	# Karte mit derselben Ausrüstung, die Zeilen sind direkt vergleichbar.
	rng.seed = 4200000 + lauf * 7919 + stufe * 131
	var card := CardFactory.make_card(stufe, rng)
	card.sonderregel = &""
	card.sonderregel_2 = &""
	card.times_completed = 0
	# Je Lauf eine andere Ausrüstung (ein einzelner Satz verfälscht die Messung).
	_gear_salz = lauf + 1
	var party := _make_party(stufe, stufe)
	_gear_salz = 0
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
	var z := {"karte": card, "party": party, "serie": 0, "segen": &"", "gefallene": 0, "boss_zaehlt": false,
		"kaempfe": 0, "hp_vor_kampf": 1.0, "abschnitt": 0, "lager": lager, "zaehler": zaehler, "gebraut": 0,
		"rast": OS.get_environment("RASTSTAETTE") != "0"}
	var e := {"boss_erreicht": false, "boss_sieg": false, "hp": 0.0, "mp": 0.0, "traenke": 0,
		"aufstiege": 0.0, "gefallene": 0, "abschnitte": 0, "hp_letzter_kampf": 0.0, "raststaette": zaehler}
	var traenke_start := _traenke(party)
	var ebene := 0
	while int(e["abschnitte"]) < max_abschnitte:
		var erster := int(e["abschnitte"]) == 0
		var lebt := true
		while lebt and not DungeonGenerator.ist_boss_ebene(card, ebene):
			lebt = _verschleiss_ebene(z, ebene, anteil)
			ebene += 1
		if lebt:
			_laufen(party, float(_ebene_lesen(card, ebene)["ziel"]))
			_versorgen(party, VERSORGUNG_HP_BOSS, VERSORGUNG_MP_BOSS)
			if erster:
				e["boss_erreicht"] = true
				e["hp"] = _stand(party, true)
				e["mp"] = _stand(party, false)
			lebt = _verschleiss_gruppe(z, ebene, -1, true)
			if erster:
				e["boss_sieg"] = lebt
		if erster:
			e["hp_letzter_kampf"] = z["hp_vor_kampf"]
			e["traenke"] = traenke_start + int(z["gebraut"]) - _traenke(party)
			e["raststaette"] = zaehler.duplicate()
			e["gefallene"] = z["gefallene"]
			var gewonnen := 0
			for held in party:
				gewonnen += held.level - stufe
			e["aufstiege"] = float(gewonnen) / party.size()
		if not lebt:
			break
		e["abschnitte"] += 1
		z["abschnitt"] = e["abschnitte"]
		# Wie GameState.boss_besiegt: der Legacy-Boss einer legendären Karte wächst.
		card.times_completed += 1
		_nach_kampf(party)
		if z["boss_zaehlt"]:
			z["serie"] += 1
		_ausruestung_erneuern(party, rng)
		ebene += 1
	if OS.get_environment("VERLAUF") == "1":
		var level := 0
		for held in party:
			level += held.level
		print("    Lauf %2d: Ende auf Ebene %d nach %d Kämpfen, %d Bosse, Party Lv %.1f, HP %.0f %%, MP %.0f %%, %d Tränke übrig"
			% [lauf, ebene + 1, z["kaempfe"], e["abschnitte"], float(level) / party.size(),
			100.0 * _stand(party, true), 100.0 * _stand(party, false), _traenke(party)])
	lager.free()
	return e


## Eine normale Ebene. false = die Party wurde besiegt.
func _verschleiss_ebene(z: Dictionary, ebene: int, anteil: float) -> bool:
	var card: DungeonCard = z["karte"]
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
		_laufen(party, weg)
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
	_laufen(party, weg + float(info["ziel"]))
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
	var card: DungeonCard = z["karte"]
	var party: Array[Combatant] = z["party"]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([card.seed, ebene, gegner_id, "beute"])
	var glueck := 0
	for held in party:
		glueck += held.stat(&"luck")
	var beute := LootGenerator.roll_battle_loot(gegner, DungeonGenerator.gegner_stufe(card, ebene), boss, rng,
		glueck / maxi(1, party.size()), card.legendary, DungeonGenerator.serien_faktor(int(z["serie"])))
	for id: StringName in beute["materials"]:
		(z["lager"] as Node).add_material(id)
		if int(z["abschnitt"]) == 0 and (z["zaehler"] as Dictionary).has(id):
			z["zaehler"][id] += 1


## Eine Gruppe (oder der Boss) wie im Spiel: Gegner aus dem Seed der Karte,
## Kampf, XP. false = die Party wurde besiegt.
func _verschleiss_gruppe(z: Dictionary, ebene: int, gegner_id: int, boss: bool) -> bool:
	var card: DungeonCard = z["karte"]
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
		var kampf := _verschleiss_kampf(party, gegner, hash([card.seed, ebene, gegner_id, "kampf"]), z["segen"])
		z["segen"] = &""
		var battle: Battle = kampf["battle"]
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
	battle.start(party, gegner)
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
		else:
			battle.ai_take_turn(actor)
		zuege += 1
	_elixiere.erase(battle)
	_spur["mp_ende"] = _mp_roh(party)
	return {"won": battle.is_over and not battle._living(party).is_empty(), "battle": battle, "geflohen": geflohen}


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
func _laufen(party: Array[Combatant], sekunden: float) -> void:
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
## Ebene (Treppe bzw. Boss) und die Schreine — aus der echten Karte.
## {"gruppen": [[Gegner-ID, Sekunden], …], "ziel": Sekunden, "schreine": [Typ, …]}
func _ebene_lesen(card: DungeonCard, ebene: int) -> Dictionary:
	var schluessel := "%d:%d" % [card.seed, ebene]
	if _ebenen_cache.has(schluessel):
		return _ebenen_cache[schluessel]
	var map := DungeonGenerator.generate(card, ebene)
	var info := {"gruppen": [], "ziel": 0.0, "schreine": []}
	var ort := map.spawn
	if map.has_boss:
		info["ziel"] = _laufzeit(int(map.distances_from(ort).get(map.boss_cell, 0)))
	else:
		var offen: Array = map.enemies.duplicate()
		while not offen.is_empty():
			var dist := map.distances_from(ort)
			var naechste: Dictionary = offen[0]
			for gruppe: Dictionary in offen:
				if int(dist.get(gruppe["cell"], 1 << 30)) < int(dist.get(naechste["cell"], 1 << 30)):
					naechste = gruppe
			(info["gruppen"] as Array).append([int(naechste["id"]), _laufzeit(int(dist.get(naechste["cell"], 0)))])
			ort = naechste["cell"]
			offen.erase(naechste)
		info["ziel"] = _laufzeit(int(map.distances_from(ort).get(map.stairs_cell, 0)))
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


## Rastlager: Ausrüstung auf dem eigenen Level anlegen (wie gefundene Beute).
## Heilt nicht: HP und MP bleiben, höchstens bis zum neuen Höchstwert.
func _ausruestung_erneuern(party: Array[Combatant], rng: RandomNumberGenerator) -> void:
	for i in party.size():
		var held := party[i]
		var hp := held.hp
		var mp := held.mp
		for slot: Enums.EquipSlot in held.equipment.keys():
			held.unequip(slot)
		_ausruesten(held, held.level, rng, PARTY_BAU[i]["ausruestung"])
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
	print("Kartenstufe %d: %d Läufe, %d normale Kämpfe, %d Niederlagen vor dem Boss (%.1f %% der Kämpfe), Boss erreicht %.0f %%"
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
			einzeln["Sondergegner (gülden, strahlend, Kartenhüter)"] = true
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
