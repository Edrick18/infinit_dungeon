class_name Battle
extends RefCounted
## Rundenbasierte Kampflogik, komplett UI-frei (headless testbar).
## Die UI-Szene treibt den Kampf: next_turn() liefert den aktiven Kämpfer,
## bei Spielern wartet die UI auf Eingabe, bei Gegnern ruft sie ai_take_turn().

signal log_line(text: String)
signal battle_ended(victory: bool)
## Die Party ist erfolgreich geflohen (kein Sieg, keine Niederlage).
signal battle_fled
## Für die UI: Beschwörungen erscheinen/verschwinden mitten im Kampf.
signal combatant_added(combatant: Combatant)
signal combatant_removed(combatant: Combatant)
## Ein Element traf eine Schwäche/Resistenz — die UI merkt sich das Wissen.
signal element_reaktion(target: Combatant, element: Enums.Element, faktor: float)
## Darstellbares Ereignis für die Kampf-Effekte: {"art", "von", "an", …}
## art: element/waffe/magie/heilung/status/dot/krit/block (siehe KampfEffekte).
## Reine Schrift an der Figur: widerstand (abgewehrte Kontrolle), ausweichen,
## zustand (Kontrolle/Fluch aus einer Element-Signatur oder der Wucht einer
## stumpfen Waffe — der Treffer selbst hat sein Ereignis schon).
signal effekt(daten: Dictionary)
## Eine Gegner-Eigenheit hat gewirkt (Bestiarium-Entdeckung).
signal eigenheit_ausgeloest(gegner: Combatant, eigenheit: StringName)
## Ein Treffer hat eine Eigenheit aufgehoben (Bestiarium-Entdeckung, zählt
## nicht als Auslösen für Händler-Aufträge).
signal eigenheit_gekontert(gegner: Combatant, eigenheit: StringName)

const BASIC_ATTACK_BASE := 5
const CRIT_BASE_PERCENT := 5
## Vernichtende Treffer der Bosse (Lutz 2026-10-16: auch Magier und Heiler
## sollen auf gleichem Level mal mit einem Schlag fallen können — es soll
## Momente geben, wo man wiederbeleben muss): mehr Krit-Chance, Krit ×2.
const BOSS_KRIT_BONUS := 10
const BOSS_KRIT_MULT := 2.0
const CRIT_MULTIPLIER := 1.5

# Element-Signaturen (Phase 3)
const ICE_FREEZE_CHANCE := 50        ## % Chance auf Einfrieren, sonst Verlangsamen
const ICE_SHATTER_BONUS := 1.5       ## Physischer Treffer auf Eingefrorene: Bonus + Eis bricht
const LIGHTNING_CHAIN_FACTOR := 0.5  ## Ketten-Sprung macht 50% Schaden
const LIGHTNING_STUN_CHANCE := 25    ## % Betäubungs-Chance auf das Primärziel
## Eis und Blitz treffen ganz direkt (durch die Magieresistenz), Feuer und
## Gift wirken zum Teil über Stacks, die sie ignorieren — darum schlagen Eis
## und Blitz härter zu, und die Element-Signatur (Offensivstab, Element-Fokus,
## Erzmagier) wirkt beim Direktschaden zur Hälfte, nicht nur auf die Kontrolle.
const EIS_SCHADEN := 1.3
const BLITZ_SCHADEN := 1.25
const SIGNATUR_SCHADEN_ANTEIL := 0.5
## Feuer und Gift teilen ihre Wirkung (Lutz 2026-11-11): der Treffer-Anteil
## der bisherigen Stack-Zahl trifft sofort als magischer Direktschaden, der
## Rest wird Brand bzw. Gift. Was direkt trifft, fehlt bei den Stacks. Feuer
## ist der Soforttreffer mit Nachbrennen, Gift der Dauerschaden mit Stich.
const FEUER_TREFFER_ANTEIL := 0.7
const FEUER_BRAND_ANTEIL := 0.3
const GIFT_TREFFER_ANTEIL := 0.3
const GIFT_STACK_ANTEIL := 0.7
## Wasser (2026-11-11): schwächerer magischer Direkttreffer, dafür macht er
## das Ziel „Durchnässt“ — die Vorlage für Blitz, Eis und Erde; Feuer leidet.
## Die Element-Signatur wirkt wie bei Eis und Blitz zur Hälfte auf den
## Direktschaden. Wasser bleibt ein Angriffselement (auf Verbündete wirkt
## nur Heilig).
const WASSER_SCHADEN := 0.8
const DURCHNAESST_ZUEGE := 2
const NASS_BLITZ_FAKTOR := 1.5       ## Blitz-Direktschaden auf Durchnässte
const NASS_EIS_FAKTOR := 2.0         ## Einfrier-Chance auf Durchnässte
const NASS_BRAND_FAKTOR := 0.5       ## Feuer legt auf Durchnässte nur halben Brand
const WASSER_LOESCHT := 0.5          ## jeder Wassertreffer lässt diesen Anteil vom Brand übrig
const SCHLAMM_ZUEGE := 2             ## Erde auf Durchnässte: verlangsamt („Schlamm“)
const SCHLAMM_TEMPO := 30
## Erde (2026-11-11): der einzige Zauber, dessen Direktschaden gegen RÜSTUNG
## rechnet, als Schadensart Stumpf (Platte und Knochen halten ihn schlecht
## aus). Jeder Treffer zertrümmert die Rüstung im selben Zähler wie
## Stumpf-Waffen (Combatant.armor_shred, gemeinsamer Deckel
## Combatant.ZERTRUEMMERN_MAX); die Element-Signatur skaliert diesen Wert.
## Was gilt: Zauberkraft als Quelle, Element-Resistenz, Schwäche des
## Grundtyps, Elementschutz/-schwäche, Zauberspiegel und Schweigen (es ist
## ein Zauber); auf der Seite des Ziels Rüstung, Rüstungsklasse, Durchschlag,
## Wappnen, Rüstungsriss, Zertrümmern, Schild-Block, Eiserne Abwehr und das
## Zerschmettern von Eingefrorenen. Was NICHT gilt: Magieresistenz,
## Magieschild/Magiebruch (kein Magieschaden) und alles, was am Waffenhieb
## hängt: Parade, Konter-Haltung, die Stumpf-Eigenheit der Waffe und die
## Gegner-Eigenheiten gegen Waffen (Flatterhaft, Körperlos, Schildwall,
## Stachelpanzer, stumpfe Gegenwege) — die behandeln ihn als Zauber.
const ERDE_SCHADEN := 1.0
const ERDE_ZERTRUEMMERN := 10        ## % Rüstung je Erdtreffer (× Signatur)
const STUMPF_ZERTRUEMMERN := 5       ## % Rüstung je Treffer einer Stumpf-Waffe
const HOLY_UNDEAD_BONUS := 1.5       ## Heilig gegen Untote
const DARK_LIFESTEAL := 0.3          ## Dunkel heilt den Anwender um 30% des Schadens
const CURSE_TURNS := 2
const CURSE_POTENCY := 20            ## Fluch: +20% erlittener Schaden
const EXECUTE_HP_THRESHOLD := 0.3    ## Hinrichtung greift unter 30% HP

# Beschwörungen
const SUMMON_DURATION := 4           ## Züge, die eine Beschwörung bleibt
const SUMMON_POWER_FACTOR := 0.6     ## Anteil der Zauberkraft des Beschwörers
const SUMMON_HP_PER_SPIRIT := 5      ## HP-Skalierung mit SPI des Beschwörers

# Geist (SPI) ist der Support-Wert: Prozent-Effekte (Schild, Regeneration,
# Mana-Fluss, Wappnen) und Heilung wachsen mit ihm — aus dem UNskalierten
# Geist, abnehmender Ertrag, höchstens ×2 (siehe geist_prozent_faktor).
const GEIST_SKALIERT: Array[Enums.Status] = [Enums.Status.SHIELD, Enums.Status.REGEN,
	Enums.Status.MANA_REGEN, Enums.Status.DEF_UP]
const GEIST_PROZENT_HALB := 60.0     ## +50 % bei 60 rohem Geist, höchstens ×2

# Kontroll-Effekte gegen Bosse: halbe Chance, und jeder Erfolg macht den Boss
# widerstandsfähiger (kein Dauer-Lähmen).
const KONTROLL_STATUS: Array[Enums.Status] = [Enums.Status.STUN, Enums.Status.FROZEN, Enums.Status.SCHWEIGEN]
const BOSS_KONTROLL_FAKTOR := 0.5
const BOSS_KONTROLL_ZUWACHS := 0.5   ## +50 % Resistenz je gelungener Kontrolle

## Überraschung zu Kampfbeginn (vom Dungeon gesetzt, vor der ersten Runde).
const KEINE_UEBERRASCHUNG := 0
const ERSTSCHLAG := 1     ## Party erwischt die Gegner von hinten: nur sie handelt in Runde 1
const HINTERHALT := -1    ## Gegner erwischen die Party von hinten: nur sie handeln in Runde 1

## Aus dem Tritt: hebt ein Treffer die Eigenheit eines Gegners auf, nimmt er
## ab der folgenden Aktion bis zum Ende der nächsten Runde so viel Prozent mehr
## Schaden aus direkten Treffern (nicht für Bosse).
const TRITT_PROZENT := 30
## Blitzsieg: ein gewöhnlicher Kampf (kein Boss), gewonnen bis einschließlich
## dieser Runde, bringt mehr Gold (kein XP-Bonus).
const BLITZSIEG_RUNDE := 2
const BLITZSIEG_GOLD := 0.3

var rng := RandomNumberGenerator.new()
var crit_enabled := true  ## Tests schalten Krits für Determinismus ab
var ueberraschung := KEINE_UEBERRASCHUNG

# --- Skillbau 3.0 ----------------------------------------------------------------
## Serienschlag: Trefferstärke je (Angreifer, Ziel), zugübergreifend.
var _serie: Dictionary = {}
const SERIE_START := 0.10
const SERIE_SCHRITT := 0.05
const SERIE_MAX := 1.0
## Gegner-KI: unter diesem HP-Anteil eines Verbündeten wird geheilt.
const KI_HEILEN_UNTER := 0.5
## Vollheilung: geplante Heilmenge je Ziel (wird beim Wirken verbraucht).
var _vollheil_plan: Dictionary = {}
const BLUTPREIS_FAKTOR := 1.5   ## Blutpreis: HP-Kosten = MP-Kosten × 1,5
const VOLLTREFFER := 4.0        ## Krit + Schwachstelle zugleich
const SCHWACHSTELLE_MULT := 2.0
## Vorrang aus geplanten Skills für die nächste Runde (+1 Flinkheit, −1 Wucht);
## die UI setzt ihn aus den Befehlen, der Rundenstart verbraucht ihn.
var vorrang: Dictionary = {}
## Aufgeladene Skills: Kämpfer » {"skill", "ziel"} (Eigenschaft Aufladen).
var _aufladungen: Dictionary = {}
## Wen hat diese Runde wer getroffen (Nachsetzen): Ziel » Array[Angreifer].
var _getroffen: Dictionary = {}
## Axt-Wucht: wer nach dieser Aktion erschöpft ist.
var _erschoepfen: Dictionary = {}
## Trefferkontext eines Skills für _deal_damage (Krit/Schwachstelle/Alles oder nichts).
var _kontext: Dictionary = {}
## Schaden über die Rest-HP hinaus beim letzten Treffer (Überschlag).
var _ueberschuss := 0
## Hat der laufende Skill einen direkten Treffer gesetzt (_deal_damage)? Nur
## dann verbraucht er die Konzentration — nicht, wenn nichts traf (Feuerseele
## saugt das Feuer auf, Gift perlt am Gesteinskörper ab).
var _direkt_getroffen := false
## Schirmträger, der die Fläche des laufenden Skills dämpft (null = keiner).
var _schirm: Combatant = null

var players: Array[Combatant] = []
var enemies: Array[Combatant] = []
var round_number := 0
var is_over := false

var _queue: Array[Combatant] = []

## Echo-Zutat: geplante Zauber-Wiederholungen ({actor, skill, target, power}).
var _pending_echoes: Array[Dictionary] = []
## Verhindert Konter-auf-Konter-Kaskaden.
var _retaliating := false

# Eigenheiten (Eigenheiten.gd): Diebe » Stufe, letzter Treffer gefallener
# Kämpfer (Heilig/Stumpf für „Wiederkehr“), schon verarbeitete Tode und das
# Element des laufenden Treffers.
var _diebe: Dictionary = {}
var _letzter_treffer: Dictionary = {}
var _tot_gemeldet: Dictionary = {}
var _treffer_element := -1
## Läuft gerade der Direkttreffer eines Erdzaubers? (Minderung über die
## Rüstung, sonst als Zauber behandelt — siehe ERDE_SCHADEN.)
var _erdzauber := false
var _einmal_gemeldet: Dictionary = {}
## Konzentrieren, laufende Aktion: Hauptziel ist der erste Gegner, den ein direkter Treffer der
## Aktion trifft (das gewählte Ziel oder sein Beschützer, bei Zufallszielen der erste Getroffene).
## Nur dort hebt der Treffer eine Sache (Rolle oder Eigenheit) auf, und nur einmal je Aktion;
## weitere Ziele (Sprung, Durchschuss, Überschlag, andere Hiebe) und Flächen bleiben unberührt.
var _fokus_ziel: Combatant = null
var _fokus_getan := false
## Laufender Skill hat die Quelle Körper (Effekte skalieren mit VIT statt SPI)
## und sein bisher verursachter Schaden (für Rückschlag).
var _skill_koerper := false
var _skill_summe := 0
## Skill-Affixe des laufenden Skills (Combatant.skill_bonus): +Runden für
## Effekte, +% Stacks für Brand/Gift/Blutung — 0 außerhalb eines Skills.
var _bonus_dauer := 0
var _bonus_stacks := 0.0
## Wandel „Weitergabe“: Der laufende Skill markiert seine Verlangsamung als weitergabefähig.
var _weitergabe := false
## Vom Zusatzschaden eines Wandels (Streifschuss, Verglühen) Gefallene: ihr Tod löst
## keinen weiteren Wandel aus. Gleichzeitige andere Tode laufen ganz normal weiter.
var _wandel_opfer: Dictionary = {}
var _zug_serial := 0  ## zählt die Züge; damit gilt „je Aktion“ statt je Treffer
## Kampfregel eines großen Bosses (GrosseBosse), sonst null.
var regel: BossRegel = null
var treffer_mult := 1.0  ## Krit- und Schwachstellen-Faktor des laufenden Treffers, für BossRegel.nach_treffer
var aufladung_bricht_los := false  ## Läuft gerade _unleash_charge? Für BossRegel.schaden_faktor.
## Zählt je Kampf für das Niederlagen-Fenster: "brueche" (Boss gebrochen), "aufladungen"
## (begonnene Boss-Aufladungen) und "verhindert" (davon verfallen, bevor sie losbrachen).
var bilanz: Dictionary = {"brueche": 0, "aufladungen": 0, "verhindert": 0}
var _zug_begonnen := {}         ## wer in dieser Runde schon einen Zugbeginn hatte
var _rundenende_gemeldet := true


func start(p_players: Array[Combatant], p_enemies: Array[Combatant]) -> void:
	# Kopien: Beschwörungen werden während des Kampfs hinzugefügt/entfernt —
	# das darf nie die geteilten GameState-Arrays (Party!) mutieren.
	players = p_players.duplicate()
	enemies = p_enemies.duplicate()
	round_number = 0
	is_over = false
	_queue.clear()
	_initiative_wurf.clear()
	_aufladungen.clear()
	_getroffen.clear()
	_serie.clear()
	_bannwelle_pause.clear()
	geplanter_schutz.clear()
	_schutz_offen.clear()
	_am_zug = null
	_erschoepfen.clear()
	vorrang.clear()
	_pending_echoes.clear()
	_fokus_zuruecksetzen()
	_wandel_opfer.clear()
	_weitergabe = false
	bilanz = {"brueche": 0, "aufladungen": 0, "verhindert": 0}
	for held in players:
		held.wandel_letzter = null  # Abwechslung: im neuen Kampf noch nichts gewirkt
	for gegner in enemies:
		if gegner.is_boss:
			gegner.stand_max = STAND_PUNKTE
			gegner.stand = STAND_PUNKTE
			gegner.taumel_bis = 0
	_regel_verbinden()


## Trägt ein Gegner die Kennung eines großen Bosses, gilt dessen Regel.
func _regel_verbinden() -> void:
	regel = null
	_zug_begonnen.clear()
	_rundenende_gemeldet = true
	for gegner in enemies:
		if gegner.grosser_boss == &"":
			continue
		regel = GrosseBosse.regel_fuer(gegner.grosser_boss)
		if regel != null:
			regel.verbinden(self, gegner)
			regel.kampfstart()
		return


# --- Werkzeug für die Regeln der großen Bosse (BossRegel) -------------------------

## Lebende Helden ohne Beschwörungen.
func regel_helden() -> Array[Combatant]:
	return _living_real(players)


## Schaden aus einer Regel, ohne Abwehr und ohne Krit. mindestens_1: lässt dem
## Ziel einen HP. Gibt den wirklichen Schaden zurück; das Log schreibt die Regel.
func regel_schaden(ziel: Combatant, menge: int, element := -1, mindestens_1 := false) -> int:
	if ziel == null or not ziel.is_alive() or menge <= 0:
		return 0
	if mindestens_1:
		menge = mini(menge, ziel.hp - 1)
		if menge <= 0:
			return 0
	_fx(&"dot", null, ziel, {"element": element})
	var schaden := ziel.take_damage(menge)
	_gnade_melden(ziel)
	return schaden


## Stellt einen fertigen Gegner in den Kampf (höchstens BOSS_RUF_MAX_GEGNER).
## sofort: handelt noch in dieser Runde.
func regel_gegner_dazu(neu: Combatant, sofort := false) -> bool:
	if neu == null or _living(enemies).size() >= EnemyFactory.BOSS_RUF_MAX_GEGNER:
		return false
	enemies.append(neu)
	if sofort:
		_queue.append(neu)
	combatant_added.emit(neu)
	return true


## Nimmt einen Gegner aus dem Kampf (kein Sieg über ihn, keine Beute).
func regel_gegner_weg(wer: Combatant) -> void:
	if not enemies.has(wer):
		return
	enemies.erase(wer)
	_queue.erase(wer)
	combatant_removed.emit(wer)


## Zustand der Boss-Regel an diesem Kämpfer für die Anzeige, {} = keiner.
func regel_anzeige(wer: Combatant) -> Dictionary:
	return regel.anzeige(wer) if regel != null else {}


## Gegner dieses Kämpfers, die er treffen kann: ohne Helden, die eine Boss-Regel
## gerade außer Reichweite hält.
func _treffbare(actor: Combatant) -> Array[Combatant]:
	var alle := _living(opponents_of(actor))
	if regel == null or actor.is_player:
		return alle
	var treffbar: Array[Combatant] = []
	for foe in alle:
		if regel.angreifbar(foe):
			treffbar.append(foe)
	return treffbar if not treffbar.is_empty() else alle


## Liefert den nächsten handlungsfähigen Kämpfer. Verarbeitet dabei
## Statuseffekte am Zugbeginn (DoT-Ticks, Regeneration, Betäubung).
## Gibt null zurück, wenn der Kampf vorbei ist — mit nur_laufende_runde
## auch, wenn die Runde leer ist (die UI braucht dann eine Befehlsphase).
## Spieltest 2026-10-23: Wurde der LETZTE Kämpfer einer Runde übersprungen
## (tot, betäubt, erschöpft), begann hier die nächste Runde ohne Befehle —
## alle Helden verteidigten.
func next_turn(nur_laufende_runde := false) -> Combatant:
	while true:
		if is_over:
			return null
		# Der vorige Zug ist vorbei (gespielt, ausgesetzt oder gefallen): vorab
		# gestellter Schutz, den sein Wirker dabei nicht bezahlt hat, fällt weg.
		_schutz_verfaellt(_am_zug)
		var voriger := _am_zug
		_am_zug = null
		if regel != null and voriger != null:
			regel.nach_aktion(voriger)
			if _check_battle_end():
				return null
		if _queue.is_empty():
			if regel != null and not _rundenende_gemeldet:
				_rundenende_gemeldet = true
				regel.rundenende()
				if _check_battle_end():
					return null
				if not _queue.is_empty():
					continue  # am Rundenende gerufen: handelt noch in dieser Runde
			if nur_laufende_runde:
				return null
			_start_new_round()
			if _queue.is_empty():
				is_over = true
				return null
		var actor: Combatant = _queue.pop_front()
		_am_zug = actor
		_zug_serial += 1
		if not actor.is_alive():
			continue
		# Beschwörungen laufen nach einer festen Zahl eigener Züge ab.
		if actor.is_summon:
			actor.summon_turns_left -= 1
			if actor.summon_turns_left < 0:
				_remove_summon(actor, Loc.pick("löst sich auf", "dissolves"))
				Wandel.verglueht(self, actor)  # Wandel „Verglühen“ (nur beim Ablauf, nicht beim Ersetzen)
				if _check_battle_end():
					return null
				continue
		var stunned := _process_turn_start(actor) if not _zug_begonnen.has(actor) else _zusatzzug_faellt_aus(actor)
		_zug_begonnen[actor] = true
		if _check_battle_end():
			return null
		if not actor.is_alive():
			continue
		if stunned:
			continue
		return actor
	return null


## Zweiter Zug in derselben Runde (BossRegel.zusatzzuege): Schadens-Zustände und
## Dauern laufen nicht noch einmal, aussetzen muss er trotzdem. Eine Betäubung
## seit dem ersten Zug ist damit abgegolten.
func _zusatzzug_faellt_aus(actor: Combatant) -> bool:
	var faellt_aus := taumelt(actor)
	for status in [Enums.Status.STUN, Enums.Status.FROZEN]:
		var eintrag := actor.get_status(status)
		if eintrag.is_empty():
			continue
		faellt_aus = true
		eintrag["turns"] = int(eintrag["turns"]) - 1
		if int(eintrag["turns"]) <= 0:
			actor.statuses.erase(eintrag)
	if faellt_aus:
		_aufladung_brechen(actor)
	return faellt_aus


## Betäubung/Einfrieren BRICHT die Boss-Aufladung — das Gegenspiel.
func _aufladung_brechen(actor: Combatant) -> void:
	if not actor.charge_active:
		return
	_aufladung_verfaellt(actor)
	log_line.emit(Loc.pick("Die Aufladung von %s wird unterbrochen!", "%s's charge-up is interrupted!") % actor.display_name)


## Die Aufladung ist weg, ohne loszubrechen.
func _aufladung_verfaellt(actor: Combatant) -> void:
	if actor.charge_active:
		actor.charge_active = false
		bilanz["verhindert"] += 1


func use_skill(actor: Combatant, skill: Skill, primary_target: Combatant) -> bool:
	if is_over:
		return false
	var grund := skill.fehler(actor)
	if not grund.is_empty():
		if actor.is_player:
			log_line.emit("%s: %s" % [skill.display_name, grund])
		return false
	if actor.has_status(Enums.Status.SCHWEIGEN) and skill.has_source(Enums.SkillSource.SPELL):
		log_line.emit(Loc.pick("%s ist verstummt und kann nicht zaubern.", "%s is silenced and cannot cast.")
			% actor.display_name)
		return false
	# Waffentechniken brauchen die passende geführte Waffe (DQ-Stil).
	if not skill.usable_with_weapon(actor):
		log_line.emit(Loc.pick("%s braucht dafür: %s!", "%s needs: %s for that!")
			% [skill.display_name,
			BlockLibrary.families_label(skill.required_weapon_families())])
		return false
	var cost := skill.get_mp_cost(actor)
	if skill.hat(Enums.SkillModifier.VOLLHEILUNG):
		cost = _vollheilung_planen(actor, skill, primary_target)
		if cost <= 0:
			return false
	if skill.hat(Enums.SkillModifier.BLUTPREIS):
		# Blutpreis: kostet Leben statt Mana — tötet aber nie selbst.
		var hp_kosten := maxi(1, roundi(cost * BLUTPREIS_FAKTOR))
		if actor.hp <= hp_kosten:
			log_line.emit(Loc.pick("%s hat nicht genug Leben für %s.", "%s does not have enough HP for %s.")
				% [actor.display_name, skill.display_name])
			return false
		actor.hp -= hp_kosten
		log_line.emit(Loc.pick("%s zahlt %d HP.", "%s pays %d HP.") % [actor.display_name, hp_kosten])
	else:
		if actor.mp < cost:
			log_line.emit(Loc.pick("%s hat nicht genug MP für %s.", "%s does not have enough MP for %s.") % [actor.display_name, skill.display_name])
			return false
		actor.mp -= cost
	if actor.is_player:
		actor.wandel_letzter = skill  # Wandel „Abwechslung“ merkt sich den letzten Skill
	# Vorab gestellter Rundenschutz dieses Skills ist damit bezahlt.
	if _schutz_offen.has(actor) and _schutz_offen[actor]["skill"] == skill:
		_schutz_offen.erase(actor)
	# Aufladen: jetzt bezahlen, im nächsten eigenen Zug entfesseln.
	if skill.hat(Enums.SkillModifier.AUFLADEN):
		_aufladungen[actor] = {"skill": skill, "ziel": primary_target}
		log_line.emit(Loc.pick("%s sammelt Kraft für %s …", "%s gathers power for %s …")
			% [actor.display_name, skill.display_name])
		_fx(&"status", actor, actor, {"status": Enums.Status.FOCUS})
		return true
	_skill_wirken(actor, skill, primary_target)
	return true


## Vollheilung: wie viel heilt EIN normaler Wurf dieses Skills auf ein Ziel —
## mit allen Heil-Boni (Form, Eigenschaften, Training, Geist, Heiligstab).
static func normale_heilung(actor: Combatant, skill: Skill) -> float:
	var form_block := skill.get_form_block()
	var power_mult := (form_block.power_multiplier if form_block != null else 1.0) * skill.schaden_faktor()
	for mod in skill.get_modifier_blocks():
		if mod.modifier == Enums.SkillModifier.OVERLOAD:
			power_mult *= 1.0 + mod.magnitude / 100.0
	var heal := 0.0
	for source in skill.get_sources():
		if source.source != Enums.SkillSource.SPELL:
			continue
		heal += (actor.spell_damage() + actor.stat(&"intelligence") * source.scaling_per_point) \
			* power_mult * source.power_multiplier * actor.training_spell_mult()
	heal *= geist_prozent_faktor(actor)
	heal *= actor.heil_faktor()
	return heal


## Vollheilung planen: Heilung je MP ergibt sich aus normaler Heilung ÷
## normalen Kosten. Reicht das Mana, heilt der Skill alle Ziele voll und
## kostet nur, was nötig ist; sonst kostet er ALLE MP und heilt anteilig so
## viel, wie sie hergeben. Gibt die MP-Kosten zurück (0 = nichts zu heilen).
func _vollheilung_planen(actor: Combatant, skill: Skill, primary_target: Combatant) -> int:
	_vollheil_plan.clear()
	var ziele := _resolve_targets(actor, skill.get_form(), primary_target)
	var fehlend := {}
	var summe := 0
	for ziel in ziele:
		if ziel.is_alive() and ziel.hp < ziel.max_hp:
			fehlend[ziel] = ziel.max_hp - ziel.hp
			summe += ziel.max_hp - ziel.hp
	if summe <= 0:
		log_line.emit(Loc.pick("%s: niemand ist verwundet.", "%s: nobody is wounded.") % skill.display_name)
		return 0
	var pro_wurf := normale_heilung(actor, skill) * maxi(1, ziele.size())
	var heil_pro_mp := pro_wurf / maxf(1.0, skill.get_mp_cost(actor))
	var noetig := maxi(1, ceili(summe / maxf(0.001, heil_pro_mp)))
	var zahlen := mini(noetig, actor.mp)
	if zahlen <= 0:
		log_line.emit(Loc.pick("%s hat keine MP mehr.", "%s has no MP left.") % actor.display_name)
		return 0
	var anteil := minf(1.0, float(zahlen) / noetig)
	for ziel in fehlend:
		_vollheil_plan[ziel] = maxi(1, roundi(fehlend[ziel] * anteil))
	if anteil < 1.0:
		log_line.emit(Loc.pick("%s setzt alle %d MP ein — es reicht für %d %% der Wunden.",
			"%s pours in all %d MP — enough for %d%% of the wounds.") % [actor.display_name, zahlen, roundi(anteil * 100)])
	return zahlen


## Hat der Kämpfer einen aufgeladenen Skill, der diesen Zug losbricht?
func hat_aufladung(actor: Combatant) -> bool:
	return _aufladungen.has(actor)


## Den aufgeladenen Skill entfesseln (verbraucht den Zug, keine Kosten mehr).
func aufladung_ausloesen(actor: Combatant) -> void:
	var aufladung: Dictionary = _aufladungen[actor]
	_aufladungen.erase(actor)
	var skill: Skill = aufladung["skill"]
	log_line.emit(Loc.pick("%s entfesselt %s!", "%s unleashes %s!") % [actor.display_name, skill.display_name])
	_skill_wirken(actor, skill, aufladung["ziel"], true)


## Der eigentliche Skill: Ziele, Treffer, Effekte. `entfesselt` = aus einer
## Aufladung (die Ansage kam schon).
func _skill_wirken(actor: Combatant, skill: Skill, primary_target: Combatant, entfesselt := false) -> void:
	_skill_koerper = skill.has_source(Enums.SkillSource.KOERPER)
	_skill_summe = 0
	_skill_boni_setzen(actor, skill)
	_skill_wirken_innen(actor, skill, primary_target, entfesselt)
	_skill_boni_setzen(null, null)
	# Rückschlag: ein Teil des verursachten Schadens trifft den Anwender.
	if skill.hat(Enums.SkillModifier.RUECKSCHLAG) and _skill_summe > 0 and actor.is_alive():
		var rueck := actor.take_damage(maxi(1, roundi(_skill_summe * skill.staerke(Enums.SkillModifier.RUECKSCHLAG) / 100.0)))
		_fx(&"zahl", actor, actor, {"wert": rueck})
		log_line.emit(Loc.pick("Rückschlag: %s erleidet %d Schaden.", "Recoil: %s takes %d damage.")
			% [actor.display_name, rueck])
		_check_battle_end()
	_skill_koerper = false


## Skill-Affix-Boni für Effekt-Dauer und Stacks des laufenden Skills
## (null = zurücksetzen).
func _skill_boni_setzen(actor: Combatant, skill: Skill, mit_wandel := true) -> void:
	if actor == null or skill == null:
		_bonus_dauer = 0
		_bonus_stacks = 0.0
		_weitergabe = false
		return
	_bonus_dauer = roundi(actor.skill_bonus(skill, &"dauer"))
	_bonus_stacks = actor.skill_bonus(skill, &"stacks")
	_weitergabe = false
	# Wandel „Weitergabe“: Verlangsamen wirkt kürzer und ist weitergabefähig.
	# Das Echo (mit_wandel = false) bekommt keine Wandel.
	if mit_wandel:
		_bonus_dauer -= Wandel.dauer_abzug(actor, skill)
		_weitergabe = Wandel.weitergabe_gilt(actor, skill)


## Logzeile „X setzt Y ein!“ — auch die Werkstatt-Probe erkennt sie hieran
## (sprachunabhängig, statt am Textanfang).
static func einsatz_zeile(actor: Combatant, skill: Skill) -> String:
	return Loc.pick("%s setzt %s ein!", "%s uses %s!") % [actor.display_name, skill.display_name]


func _skill_wirken_innen(actor: Combatant, skill: Skill, primary_target: Combatant, entfesselt := false) -> void:
	var form := skill.get_form()
	_direkt_getroffen = false
	_fokus_zuruecksetzen()
	if not entfesselt:
		log_line.emit(einsatz_zeile(actor, skill))
	# Reine Anzeige: welche Fähigkeit läuft (Sonderpose der Figur auf der
	# Kampfbühne, Gliederpuppe.pose_fuer) — sprachfeste Kennung + Form.
	_fx(&"faehigkeit", actor, actor, {"skill": String(skill.get_meta(&"fx_id", "")), "form": int(form),
		"zauber": skill.has_source(Enums.SkillSource.SPELL)})
	# Beschwörung: eigener Pfad — erschafft einen Verbündeten statt Ziele zu treffen.
	if form == Enums.SkillForm.SUMMON:
		_summon(actor, skill)
		_gezielte_effekte(actor, skill, true)  # Anwender/Party-Effekte trägt die Beschwörung
		_check_battle_end()
		return

	# Wiederbelebungs-Effekte wirken auf Gefallene (die in keiner
	# normalen Zielliste auftauchen).
	for effect in skill.get_effect_blocks():
		if effect.status == Enums.Status.REVIVE \
				and rng.randi_range(1, 100) <= effect.chance_percent:
			for ally in allies_of(actor):
				if not ally.is_alive() and not ally.is_summon:
					ally.hp = maxi(1, roundi(ally.max_hp * effect.potency / 100.0))
					_frisch_belebt(ally)
					_fx(&"heilung", actor, ally)
					log_line.emit(Loc.pick("%s kehrt mit %d HP zurück!", "%s returns with %d HP!")
						% [ally.display_name, ally.hp])

	var form_block := skill.get_form_block()
	var power_mult := (form_block.power_multiplier if form_block != null else 1.0) * skill.schaden_faktor()
	# Überladung: mehr Schaden (die Mehrkosten trägt der Kostenfaktor).
	# Streuung, Kette & Co. gibt es nicht als Klotz — die baut man aus
	# Zusatztreffern und Zielwahl (_offensiv_treffer).
	for mod in skill.get_modifier_blocks():
		if mod.modifier == Enums.SkillModifier.OVERLOAD:
			power_mult *= 1.0 + mod.magnitude / 100.0
	# Skill-Affixe der Ausrüstung: +% Schaden (nur Angriffe, keine Heilung).
	if not _is_friendly_form(form):
		power_mult *= 1.0 + actor.skill_bonus(skill, &"schaden") / 100.0

	var last_target: Combatant = null
	if _is_friendly_form(form):
		for target in _resolve_targets(actor, form, primary_target):
			_apply_skill_hit(actor, skill, target, power_mult)
			last_target = target
	else:
		_schirm_setzen(actor, skill)
		last_target = _offensiv_treffer(actor, skill, primary_target, power_mult)
		_schirm = null
		# Wandel „Streifschuss“: ein zweiter Gegner (einmal je Aktion) erleidet einen Teil.
		Wandel.streifschuss(self, actor, skill, primary_target, last_target, _skill_summe)

	_gezielte_effekte(actor, skill)
	_axt_erschoepfung(actor)

	# Echo: der Skill wiederholt sich beim nächsten Zug.
	if not _is_friendly_form(form):
		for mod in skill.get_modifier_blocks():
			if mod.modifier == Enums.SkillModifier.ECHO:
				_pending_echoes.append({"actor": actor, "skill": skill,
					"target": last_target, "power": mod.magnitude / 100.0})
				break

	# Konzentration wirkt nur auf direkte Treffer (bei Feuer und Gift auf den
	# Direktteil, nicht auf die Stacks). Setzt der Skill keinen, bleibt sie
	# für den nächsten Angriff, auf den sie wirkt.
	if not _is_friendly_form(form) and _direkt_getroffen:
		_consume_focus(actor)
	_check_battle_end()


## Offensive Treffer nach den Grundbausteinen: Anzahl (Zusatztreffer, der
## Schaden wird geteilt) × Zielwahl (gewählt / zufällig / wechselnd / alle).
## Überschlag trägt überschüssigen Schaden zum nächsten Gegner.
func _offensiv_treffer(actor: Combatant, skill: Skill, primary: Combatant, power_mult: float) -> Combatant:
	var treffer := skill.treffer()
	var je_treffer := skill.schaden_je_treffer()
	# Serienschlag (Dolch): viele Treffer, jeder auf dasselbe Ziel stärker —
	# zugübergreifend, siehe _serien_stufe.
	var serie := skill.hat(Enums.SkillModifier.SERIE)
	if serie:
		treffer += skill.staerke(Enums.SkillModifier.SERIE)
		je_treffer = 1.0
	# Skill-Affix „Zusatztreffer-Chance“: ein weiterer Treffer in voller Teilstärke.
	var extra_chance := actor.skill_bonus(skill, &"treffer")
	if extra_chance > 0.0 and rng.randf() * 100.0 < extra_chance:
		treffer += 1
		log_line.emit(Loc.pick("%s: Zusatztreffer (Ausrüstung).", "%s: extra hit (equipment).")
			% skill.display_name)
	var modus := &"gewaehlt"
	if skill.get_form() == Enums.SkillForm.AOE:
		modus = &"alle"
	elif skill.hat(Enums.SkillModifier.ZIEL_ZUFALL):
		modus = &"zufall"
	elif skill.hat(Enums.SkillModifier.ZIEL_WECHSEL):
		modus = &"wechsel"
	var letzter: Combatant = null
	for i in treffer:
		# Fiel der Angreifer am Rückschaden (Dornen, Konter, Stachelpanzer),
		# folgen keine weiteren Treffer (Prüfung 2026-11-09).
		if not actor.is_alive():
			break
		var pool := _treffbare(actor)
		if pool.is_empty():
			break
		var ziele: Array[Combatant] = []
		match modus:
			&"alle":
				ziele = pool
			&"zufall":
				ziele = [pool[rng.randi_range(0, pool.size() - 1)]]
			&"wechsel":
				var kandidaten := pool.filter(func(c: Combatant) -> bool: return c != letzter)
				if i == 0 and primary != null and primary.is_alive() and pool.has(primary):
					ziele = [primary]
				elif not kandidaten.is_empty():
					ziele = [kandidaten[rng.randi_range(0, kandidaten.size() - 1)]]
				else:
					ziele = [pool[0]]
			_:
				# Gewähltes Ziel; ist es gefallen (oder aus dem Kampf: geflohen,
				# verschmolzen, gefressen), springt der Rest auf einen Lebenden.
				if primary != null and primary.is_alive() and pool.has(primary):
					ziele = [primary]
				elif letzter != null and letzter.is_alive() and pool.has(letzter):
					ziele = [letzter]
				else:
					ziele = [pool[rng.randi_range(0, pool.size() - 1)]]
		# Beschützer fangen JEDEN Treffer ab, der ein Teammitglied treffen würde,
		# die Leibwache einer Gegner-Gruppe nur Einzeltreffer.
		var umgeleitet: Array[Combatant] = []
		var abgefangen := 1.0  # nur ein Ziel je Treffer außer bei Flächen
		for ziel in ziele:
			var neues := _apply_protection(ziel)
			if modus != &"alle":
				var wache := _rolle_umlenken(actor, neues)
				if wache != neues:
					abgefangen = GruppenRollen.LEIBWACHE_FAKTOR
					neues = wache
			umgeleitet.append(neues)
		for ziel in umgeleitet:
			if not actor.is_alive():
				break
			if not ziel.is_alive():
				continue
			var faktor := je_treffer
			if serie:
				faktor = _serien_stufe(actor, ziel)
			_apply_skill_hit(actor, skill, ziel, power_mult * faktor * abgefangen)
			if skill.hat(Enums.SkillModifier.UEBERSCHLAG) and _ueberschuss > 0:
				_ueberschlag(actor, ziel, _ueberschuss)
			letzter = ziel
	if serie and letzter != null:
		log_line.emit(Loc.pick("Serie auf %s: nächster Treffer %d %%", "Series on %s: next hit %d%%")
			% [letzter.display_name, roundi(_serie.get(_serien_schluessel(actor, letzter), SERIE_START) * 100)])
	return letzter


## Serienschlag: Stärke des nächsten Treffers von `actor` auf `ziel` (startet
## bei 10 %, +5 % je Treffer, höchstens 100 %) — bleibt über Züge erhalten.
func _serien_stufe(actor: Combatant, ziel: Combatant) -> float:
	var schluessel := _serien_schluessel(actor, ziel)
	var stufe: float = _serie.get(schluessel, SERIE_START)
	_serie[schluessel] = minf(SERIE_MAX, stufe + SERIE_SCHRITT)
	return stufe


## Für die Vorschau: Stärke aller Treffer zusammen, die dieser Skill sicher auf
## `ziel` bringt, wie in _offensiv_treffer, aber ohne die Serie weiterzuzählen.
## Bei Zufalls- und Wechselziel ist nur einer sicher, außer es ist das einzige.
func vorschau_treffer(actor: Combatant, skill: Skill, ziel: Combatant) -> float:
	var alle := skill.get_form() == Enums.SkillForm.AOE or _treffbare(actor).size() <= 1 \
		or not (skill.hat(Enums.SkillModifier.ZIEL_ZUFALL) or skill.hat(Enums.SkillModifier.ZIEL_WECHSEL))
	if not skill.hat(Enums.SkillModifier.SERIE):
		return skill.schaden_je_treffer() * (skill.treffer() if alle else 1)
	var stufe: float = _serie.get(_serien_schluessel(actor, ziel), SERIE_START)
	var summe := 0.0
	for i in (skill.treffer() + skill.staerke(Enums.SkillModifier.SERIE) if alle else 1):
		summe += stufe
		stufe = minf(SERIE_MAX, stufe + SERIE_SCHRITT)
	return summe


static func _serien_schluessel(actor: Combatant, ziel: Combatant) -> String:
	return "%d>%d" % [actor.get_instance_id(), ziel.get_instance_id()]


## Überschlag: was über die Rest-HP hinausging, trifft den nächsten Gegner.
func _ueberschlag(actor: Combatant, von: Combatant, menge: int) -> void:
	for anderer in _treffbare(actor):
		if anderer == von:
			continue
		var dealt := anderer.take_damage(_stand_schaden(anderer, menge))
		_fx(&"waffe", von, anderer, {"fern": false})
		log_line.emit(Loc.pick("Überschlag: %d Schaden an %s!", "Overflow: %d damage to %s!")
			% [dealt, anderer.display_name])
		if not anderer.is_alive():
			log_line.emit(Loc.pick("%s wurde besiegt!", "%s was defeated!") % anderer.display_name)
		return


## Effekte mit eigenem Ziel (Anwender, Party, alle Gegner) wirken einmal pro
## Skill — so kann auch ein Waffenangriff dich selbst oder die Party stärken.
func _gezielte_effekte(actor: Combatant, skill: Skill, nur_gegner := false) -> void:
	for effect in skill.get_effect_blocks():
		if nur_gegner and effect.ziel != EffectBlock.Ziel.ALLE_GEGNER:
			continue
		var empfaenger: Array[Combatant] = []
		match effect.ziel:
			EffectBlock.Ziel.ANWENDER:
				empfaenger = [actor]
			EffectBlock.Ziel.PARTY:
				empfaenger = _living(allies_of(actor))
			EffectBlock.Ziel.ALLE_GEGNER:
				empfaenger = _treffbare(actor)
			_:
				continue
		if rng.randi_range(1, 100) > effect.chance_percent:
			continue
		for empfaenger_einzeln in empfaenger:
			_effekt_anwenden(actor, effect, empfaenger_einzeln, 0, _skill_element(skill))


## Axt-Besonderheit: nach einem wuchtigen Angriff ist der Held erschöpft.
func _axt_erschoepfung(actor: Combatant) -> void:
	if _erschoepfen.has(actor):
		_erschoepfen.erase(actor)
		if actor.is_alive():
			actor.add_status(Enums.Status.EXHAUSTED, 1, 0)
			log_line.emit(Loc.pick("%s muss sich erholen.", "%s needs to recover.") % actor.display_name)


func _fx(art: StringName, von: Combatant, an: Combatant, extra := {}) -> void:
	var daten := {"art": art, "von": von, "an": an}
	daten.merge(extra)
	effekt.emit(daten)


## Geist-Bonus für Heilung und Prozent-Effekte (Schild, Regeneration,
## Mana-Fluss, Wappnen): aus dem UNskalierten Geist mit abnehmendem Ertrag,
## höchstens ×2 — der welt-skalierte Wert ließ beides im Endgame explodieren.
static func geist_prozent_faktor(actor: Combatant) -> float:
	var roh := float(maxi(0, actor.stat_roh(&"spirit")))
	return 1.0 + roh / (roh + GEIST_PROZENT_HALB)


## Körper-Skills: wie der Geist-Bonus, aber aus der unskalierten Vitalität.
static func vit_prozent_faktor(actor: Combatant) -> float:
	var roh := float(maxi(0, actor.stat_roh(&"vitality")))
	return 1.0 + roh / (roh + GEIST_PROZENT_HALB)


## Gespeicherte Stärke eines Effekts auf `target`: Geist-skaliert in Prozent;
## der Schild wird sofort in HP umgerechnet (Prozent der Max-HP des Ziels),
## Regeneration/Mana-Fluss/Wappnen bleiben Prozent und wirken relativ.
func _effekt_potenz(actor: Combatant, effect: EffectBlock, target: Combatant) -> int:
	var potenz := float(effect.potency)
	if effect.status in GEIST_SKALIERT:
		potenz *= vit_prozent_faktor(actor) if _skill_koerper else geist_prozent_faktor(actor)
	if effect.status == Enums.Status.SHIELD:
		return maxi(1, roundi(target.max_hp * potenz / 100.0))
	return roundi(potenz)


## Würfelt eine Kontroll-Chance (Betäuben/Einfrieren). Bosse: halbe Chance,
## geteilt durch ihre wachsende Kontroll-Resistenz.
func kontrolle_gelingt(target: Combatant, chance_percent: float) -> bool:
	var chance := chance_percent
	if target.is_boss:
		chance *= BOSS_KONTROLL_FAKTOR / (1.0 + target.kontroll_resistenz)
	if rng.randf() * 100.0 >= chance:
		return false
	if target.is_boss:
		target.kontroll_resistenz += BOSS_KONTROLL_ZUWACHS
	return true


## Negative Statuseffekte, die ein Gegenmittel entfernt.
const CURABLE_STATUSES: Array[Enums.Status] = [
	Enums.Status.BURN, Enums.Status.POISON_DOT, Enums.Status.STUN,
	Enums.Status.SLOW, Enums.Status.WEAKEN,
	Enums.Status.FROZEN, Enums.Status.CURSED,
	Enums.Status.BLEED, Enums.Status.MARKED, Enums.Status.ARMOR_BREAK,
	Enums.Status.DURCHNAESST,
]
## Reinigen (Zauber) nimmt zusätzlich die Magie-Debuffs — dafür gibt es
## keinen Kur-Trank, das ist Heiler-Arbeit.
const REINIGEN_STATUSES: Array[Enums.Status] = [
	Enums.Status.MAGIE_BRUCH, Enums.Status.ELEMENT_SCHWAECHE, Enums.Status.SCHWEIGEN,
]


## Verbrauchsgegenstand einsetzen (kostet den Zug). Die Bestandsverwaltung
## macht die UI-Schicht — Battle bleibt frei von GameState-Zugriffen.
## false, wenn das Ziel ungültig ist (z.B. Heiltrank auf Gefallene).
func use_consumable(actor: Combatant, item: ConsumableDef, target: Combatant) -> bool:
	if is_over:
		return false
	match item.effect:
		Enums.ConsumableEffect.HEAL_HP:
			if not target.is_alive():
				return false
			var heal := item.heal_amount(target)
			target.heal(heal)
			log_line.emit(Loc.pick("%s setzt %s ein: %s heilt %d HP.", "%s uses %s: %s heals %d HP.")
				% [actor.display_name, item.display_name, target.display_name, heal])
		Enums.ConsumableEffect.RESTORE_MP:
			if not target.is_alive():
				return false
			var mana := item.mana_amount(target)
			target.mp = mini(target.max_mp, target.mp + mana)
			log_line.emit(Loc.pick("%s setzt %s ein: %s erhält %d MP.", "%s uses %s: %s gains %d MP.")
				% [actor.display_name, item.display_name, target.display_name, mana])
		Enums.ConsumableEffect.CURE_AILMENTS:
			if not target.is_alive():
				return false
			for entry in target.statuses.duplicate():
				if entry["status"] in item.cures:
					target.statuses.erase(entry)
			log_line.emit(Loc.pick("%s setzt %s ein: %s ist kuriert.", "%s uses %s: %s is cured.")
				% [actor.display_name, item.display_name, target.display_name])
		Enums.ConsumableEffect.REVIVE:
			if target.is_alive():
				return false
			target.hp = maxi(1, roundi(target.max_hp * item.potency / 100.0))
			_frisch_belebt(target)
			log_line.emit(Loc.pick("%s setzt %s ein: %s kehrt mit %d HP zurück!", "%s uses %s: %s returns with %d HP!")
				% [actor.display_name, item.display_name, target.display_name, target.hp])
	return true


## Konzentrieren (DQ-Psyche-Up): opfert den Zug — der nächste Angriff macht
## +100% Schaden, stapelbar bis +200%. Wird beim nächsten Angriff mit direktem
## Treffer verbraucht (auch vom Direktteil eines Feuer- oder Gifttreffers;
## Brand-/Gift-Stacks verstärkt sie nicht, siehe _direkt_getroffen).
const FOCUS_STEP := 100
const FOCUS_MAX := 200

func concentrate(actor: Combatant) -> void:
	if is_over:
		return
	var focus := actor.get_status(Enums.Status.FOCUS)
	var potency := FOCUS_STEP
	if not focus.is_empty():
		potency = mini(FOCUS_MAX, int(focus["potency"]) + FOCUS_STEP)
		actor.statuses.erase(focus)
	actor.add_status(Enums.Status.FOCUS, 99, potency)
	if regel != null:
		regel.konzentriert(actor)
	log_line.emit(Loc.pick("%s konzentriert sich — nächster Angriff +%d%%!",
		"%s focuses — next attack +%d%%!") % [actor.display_name, potency])


## Regelzeile für die Tooltips von „Konzentrieren“ (Kampfszene, Koop-Gast).
static func fokus_regel() -> String:
	return Loc.pick("Gilt für direkte Treffer, auch für den Direktschaden von Feuer und Gift; Brand- und Gift-Stacks bleiben unverändert. Außer bei Bossen hebt der Treffer beim ersten getroffenen Gegner der Aktion außerdem eine Sache auf: seine Gruppen-Rolle, hat er keine, seine Eigenheit; weitere Ziele und Flächentreffer nicht.",
		"Applies to direct hits, including the direct damage of fire and poison; burn and poison stacks stay unchanged. Except against bosses, the hit also cancels one thing of the first enemy the action hits: its group role, or its trait if it has none; further targets and area hits do not.")


## Verbraucht die Konzentration nach einem Angriff mit direktem Treffer.
func _consume_focus(actor: Combatant) -> void:
	var focus := actor.get_status(Enums.Status.FOCUS)
	if not focus.is_empty():
		actor.statuses.erase(focus)


## Verteidigungshaltung: halbiert erlittenen Schaden bis zum eigenen nächsten Zug.
func defend(actor: Combatant) -> void:
	if is_over:
		return
	var bedacht := Wandel.aktiv(actor, Wandel.BEDACHT)  # Wandel „Bedachtheit“
	actor.add_status(Enums.Status.GUARD, 1, Wandel.BEDACHT_SCHUTZ if bedacht else 50)
	# Rückmeldung an der Figur (Schild-Zeichen, Klang) — sonst blieb der Befehl stumm.
	_fx(&"status", actor, actor, {"status": Enums.Status.GUARD})
	log_line.emit(Loc.pick("%s geht in Verteidigungshaltung.", "%s takes a defensive stance.") % actor.display_name)
	if bedacht:
		Wandel.verteidigen(self, actor)


## Anzeige-Label eines Status-EINTRAGS: Stack-Statuseffekte (Brand/Gift/
## Blutung) zeigen ihre Stack-Zahl, Konzentration ihre Prozente — man soll
## sehen, wie viel da tickt, nicht nur DASS es tickt. Buffs/Debuffs zeigen
## Stufe II und die Restrunden („Gestärkt II (2)“) — zum Planen, wann man
## auffrischen muss; die Elementschwäche ihr Element.
## traeger (optional): bei gedeckeltem Gift/Blutung (bzw. Brand an Helden)
## steht der echte Schaden pro Zug dabei — „Gift ×51 (34/Zug)“.
static func status_label(entry: Dictionary, traeger: Combatant = null) -> String:
	var text := status_display_name(entry["status"])
	var element := int(entry.get("element", -1))
	if element >= 0:
		var block := BlockLibrary.element_block(element)
		if block != null:
			text += " " + block.display_name
	if entry["status"] in Combatant.STACKING_STATUSES:
		text += " ×%d" % int(entry["potency"])
		var tick := dot_tick(entry, traeger)
		if tick >= 0 and tick < int(entry["potency"]):
			text += Loc.pick(" (%d/Zug)", " (%d/turn)") % tick
	elif entry["status"] == Enums.Status.FOCUS:
		text += " +%d%%" % int(entry["potency"])
	elif int(entry.get("stufe", 0)) >= 2:
		text += " II"
	var runden := int(entry.get("turns", -1))
	if runden > 0 and runden < 50 and not entry["status"] in Combatant.STACKING_STATUSES:
		text += " (%d)" % runden
	return text


## Blitzsieg: kein Boss, alle Gegner besiegt (oder entwischt) bis
## einschließlich Runde BLITZSIEG_RUNDE.
func blitzsieg() -> bool:
	return is_over and not has_boss() and round_number <= BLITZSIEG_RUNDE \
		and _living_real(enemies).is_empty()


## Zusätzliches Gold für die Beute `gold` durch den Blitzsieg (0 ohne).
func blitzsieg_gold(gold: int) -> int:
	return roundi(gold * BLITZSIEG_GOLD) if blitzsieg() else 0


## Kämpft hier ein Boss? (Vor Bossen gibt es kein Entkommen.)
func has_boss() -> bool:
	for foe in enemies:
		if foe.is_boss or foe.ist_bossgegner:
			return true
	return false


## Zielprüfung für von außen gewählte Pläne (Koop-Gast, KI-Brücke): "" =
## gültig, sonst der Grund. seite "gegner" (Angriff, Einzelziel-Skill) oder
## "verbuendeter" (ALLY-Skill); andere Formen brauchen kein Ziel.
func ziel_fehler(seite: String, ziel: Combatant, ziel_id: int) -> String:
	if seite != "gegner" and seite != "verbuendeter":
		return ""
	if ziel == null:
		if ziel_id < 0:
			return Loc.pick("Ziel fehlt (Kämpfer-#id angeben).", "Target missing (give a fighter #id).")
		return Loc.pick("Ziel #%d gibt es nicht.", "Target #%d does not exist.") % ziel_id
	if seite == "gegner":
		if not enemies.has(ziel):
			return Loc.pick("Ziel #%d (%s) ist kein Gegner.", "Target #%d (%s) is not an enemy.") \
				% [ziel_id, ziel.display_name]
		if not ziel.is_alive():
			return Loc.pick("Ziel #%d (%s) ist schon besiegt.", "Target #%d (%s) is already defeated.") \
				% [ziel_id, ziel.display_name]
	elif not players.has(ziel):
		return Loc.pick("Ziel #%d (%s) ist kein Verbündeter.", "Target #%d (%s) is not an ally.") \
			% [ziel_id, ziel.display_name]
	return ""


## Welche Seite ein Skill als Ziel braucht (für ziel_fehler).
static func ziel_seite(skill: Skill) -> String:
	match skill.get_form():
		Enums.SkillForm.SINGLE:
			return "gegner"
		Enums.SkillForm.ALLY:
			return "verbuendeter"
	return ""


const FLEE_BASE_CHANCE := 0.5
const FLEE_AGI_FACTOR := 0.03  ## pro Punkt Ø-Geschick-Vorsprung


## Fluchtversuch der Party (DQ-Stil): Chance aus dem Geschick-Vergleich.
## Misslingt er, ist der Zug verbraucht. Vor Bossen unmöglich.
func attempt_flee(actor: Combatant) -> bool:
	if is_over:
		return false
	if has_boss():
		log_line.emit(Loc.pick("Vor einem Boss gibt es kein Entkommen!",
			"There is no escape from a boss!"))
		return false
	var chance := clampf(FLEE_BASE_CHANCE
		+ (_average_agility(players) - _average_agility(enemies)) * FLEE_AGI_FACTOR,
		0.25, 0.95)
	if rng.randf() < chance:
		log_line.emit(Loc.pick("%s gibt das Zeichen — die Party entkommt!",
			"%s gives the signal — the party escapes!") % actor.display_name)
		is_over = true
		_kampfende_aufraeumen()
		battle_fled.emit()
		return true
	log_line.emit(Loc.pick("%s versucht zu fliehen — doch der Weg ist versperrt!",
		"%s tries to flee — but the path is blocked!") % actor.display_name)
	return false


func _average_agility(group: Array[Combatant]) -> float:
	var total := 0.0
	var count := 0
	for combatant in group:
		if combatant.is_alive() and not combatant.is_summon:
			total += combatant.stat(&"agility")
			count += 1
	return total / maxf(1.0, count)


## Die nächsten Kämpfer dieser Runde als Namen (Log/Kompaktanzeige);
## die Kampf-UI nutzt upcoming_turns() für die Sprite-Leiste.
func get_turn_preview(count := 5) -> Array[String]:
	var names: Array[String] = []
	for combatant in upcoming_turns(count):
		names.append(combatant.display_name)
	return names


## Simple Gegner-KI: bezahlbaren Skill oder Basisangriff auf zufälliges Ziel.
## Bosse haben eigene Mechaniken (Aufladung/Haltung/Wut), Schleime stapeln
## sich, Metallschleime flüchten, Rudeltiere rufen Verstärkung.
func ai_take_turn(actor: Combatant) -> void:
	if actor.is_boss and _boss_pre_turn(actor):
		return  # Aufladung/Entfesselung hat den Zug verbraucht
	if regel != null and not actor.is_boss and not actor.is_player and regel.gegner_zug(actor):
		return
	if _eigenheit_zug(actor):
		return
	if _try_flee(actor):
		return
	if _try_slime_merge(actor):
		return
	if _try_call_reinforcements(actor):
		return
	if hat_aufladung(actor):
		aufladung_ausloesen(actor)
		return
	var foes := _treffbare(actor)
	if foes.is_empty():
		return
	var heilen: Array[Skill] = []
	var helfen: Array[Skill] = []
	var angreifen: Array[Skill] = []
	for skill in actor.skills:
		if not (skill.is_valid(actor) and skill.usable_with_weapon(actor)) \
				or actor.mp < skill.get_mp_cost(actor) \
				or (actor.has_status(Enums.Status.SCHWEIGEN) and skill.has_source(Enums.SkillSource.SPELL)):
			continue
		match ki_rolle(skill):
			&"heilen": heilen.append(skill)
			&"helfen": helfen.append(skill)
			_: angreifen.append(skill)
	# 1. Heilen, wenn ein Verbündeter angeschlagen ist.
	var verwundet := _am_meisten_verwundet(actor)
	if not heilen.is_empty() and verwundet != null \
			and float(verwundet.hp) / verwundet.max_hp < KI_HEILEN_UNTER and rng.randf() < 0.8:
		var skill: Skill = heilen[rng.randi_range(0, heilen.size() - 1)]
		if skill.get_form() != Enums.SkillForm.SELF or verwundet == actor:
			use_skill(actor, skill, verwundet)
			return
	# 2. Stärken/Schützen/Beschwören — nur, was gerade fehlt.
	if not helfen.is_empty() and rng.randf() < 0.4:
		var skill: Skill = helfen[rng.randi_range(0, helfen.size() - 1)]
		var ziel := _ki_hilfsziel(actor, skill)
		if ziel != null:
			use_skill(actor, skill, ziel)
			return
	# 3. Angriff: Skill oder Grundangriff, Ziel passend zum Skill.
	# Provozieren: Einzelangriffe gehen auf den Provokateur.
	var provokateur: Combatant = null
	for foe in foes:
		if foe.has_status(Enums.Status.PROVOKATION):
			provokateur = foe
			break
	if provokateur == null and regel != null:
		provokateur = regel.bevorzugtes_ziel(actor, foes)
	if not angreifen.is_empty() and rng.randf() < 0.6:
		var skill: Skill = angreifen[rng.randi_range(0, angreifen.size() - 1)]
		var ziel := _ki_angriffsziel(actor, skill, foes)
		if _jaeger_waehlt(actor, skill):
			ziel = _jaeger_ziel(foes)
		if provokateur != null and skill.get_form() == Enums.SkillForm.SINGLE:
			ziel = provokateur
		use_skill(actor, skill, ziel)
	else:
		var ziel: Combatant = provokateur
		if ziel == null:
			ziel = _jaeger_ziel(foes) if actor.rolle == GruppenRollen.JAEGER \
				else foes[rng.randi_range(0, foes.size() - 1)]
		basic_attack(actor, ziel)


## Jäger (Gruppen-Rolle): wählt der Skill ein Ziel (Einzelform, kein Zufalls-
## ziel), geht er auf den Schwächsten. Flächen und Zufallsziele bleiben unberührt.
func _jaeger_waehlt(actor: Combatant, skill: Skill) -> bool:
	return actor.rolle == GruppenRollen.JAEGER and skill.get_form() == Enums.SkillForm.SINGLE \
		and not skill.hat(Enums.SkillModifier.ZIEL_ZUFALL)


## Ziel des Jägers: der lebende Held mit dem kleinsten HP-Anteil, bei Gleichstand
## zufällig. Beschwörungen zählen nicht als Helden. Provozieren, Deckung und
## Schutzwall greifen danach wie bei jedem Angriff (Provokation in ai_take_turn,
## Deckung/Schutz in _apply_protection).
func _jaeger_ziel(foes: Array[Combatant]) -> Combatant:
	var kandidaten: Array[Combatant] = []
	var kleinster := 2.0
	for foe in foes:
		if foe.is_summon:
			continue
		var anteil := float(foe.hp) / maxf(1.0, float(foe.max_hp))
		if anteil < kleinster - 0.000001:
			kleinster = anteil
			kandidaten.clear()
		if absf(anteil - kleinster) <= 0.000001:
			kandidaten.append(foe)
	if kandidaten.is_empty():
		return foes[rng.randi_range(0, foes.size() - 1)]
	return kandidaten[rng.randi_range(0, kandidaten.size() - 1)]


## Gegner-KI: wofür ein Skill gut ist — „heilen“ (Heilig auf Verbündete),
## „helfen“ (Buffs/Schutz/Beschwörung für die eigene Seite) oder „angreifen“.
static func ki_rolle(skill: Skill) -> StringName:
	var form := skill.get_form()
	if form == Enums.SkillForm.SUMMON:
		return &"helfen"
	if not _is_friendly_form(form):
		return &"angreifen"
	var element := skill.get_element()
	if element != null and element.element == Enums.Element.HOLY:
		return &"heilen"
	return &"helfen"


func _am_meisten_verwundet(actor: Combatant) -> Combatant:
	var bester: Combatant = null
	for ally in _living(allies_of(actor)):
		if ally.hp < ally.max_hp and (bester == null
				or float(ally.hp) / ally.max_hp < float(bester.hp) / bester.max_hp):
			bester = ally
	return bester


## Ziel für einen Hilfs-Skill — nur, wenn der Effekt dort noch fehlt
## (kein Dauer-Buffen). null = gerade nichts zu tun.
func _ki_hilfsziel(actor: Combatant, skill: Skill) -> Combatant:
	if skill.get_form() == Enums.SkillForm.SUMMON:
		for ally in allies_of(actor):
			if ally.is_summon and ally.summoner == actor and ally.is_alive():
				return null
		return actor
	var effekte := skill.get_effect_blocks()
	var kandidaten: Array[Combatant] = []
	match skill.get_form():
		Enums.SkillForm.SELF:
			kandidaten = [actor]
		_:
			kandidaten = _living(allies_of(actor))
	for kandidat in kandidaten:
		for effekt in effekte:
			if not kandidat.has_status(effekt.status):
				return kandidat
	return null


## Angriffsziel passend zum Skill: Hinrichtung jagt Angeschlagene, Ausnutzen
## Betäubte/Verlangsamte, Nachsetzen das schon getroffene Ziel — sonst Zufall.
func _ki_angriffsziel(actor: Combatant, skill: Skill, foes: Array[Combatant]) -> Combatant:
	if skill.hat(Enums.SkillModifier.EXECUTE):
		var schwaechster := foes[0]
		for foe in foes:
			if float(foe.hp) / foe.max_hp < float(schwaechster.hp) / schwaechster.max_hp:
				schwaechster = foe
		return schwaechster
	# Element-Skills suchen sich ein anfälliges Ziel (Schwäche ×1,5).
	var element := skill.get_element()
	if element != null:
		var anfaellig: Array[Combatant] = []
		for foe in foes:
			if foe.element_faktor(element.element) > 1.0:
				anfaellig.append(foe)
		if not anfaellig.is_empty():
			return anfaellig[rng.randi_range(0, anfaellig.size() - 1)]
	if skill.hat(Enums.SkillModifier.AUSNUTZEN):
		for foe in foes:
			if foe.has_status(Enums.Status.STUN) or foe.has_status(Enums.Status.FROZEN) \
					or foe.has_status(Enums.Status.SLOW):
				return foe
	if skill.hat(Enums.SkillModifier.NACHSETZEN):
		for foe in foes:
			for angreifer in _getroffen.get(foe, []):
				if angreifer != actor and angreifer.is_player == actor.is_player:
					return foe
	return foes[rng.randi_range(0, foes.size() - 1)]


# --- Boss-Mechaniken -----------------------------------------------------------

const BOSS_CHARGE_COOLDOWN := 4   ## eigene Züge zwischen zwei Aufladungen
const BOSS_CHARGE_MULT := 1.25    ## Wucht des entfesselten Flächenangriffs
## Frühe Bosse laden deutlich härter auf als ein gewöhnlicher Schlag: [Stufe des Bosses, Faktor],
## dazwischen linear. Der Aufschlag läuft so langsam aus, wie der Angriff der Bosse wächst: Keine
## Stufe lädt spürbar schwächer auf als die davor, auch nicht nach einem Echo (+2 Stufen).
## Große Bosse haben eigene Schadensfaktoren und behalten BOSS_CHARGE_MULT.
const BOSS_CHARGE_KURVE := [[7, 2.0], [8, 1.75], [9, 1.65], [10, 1.58], [12, 1.44], [15, BOSS_CHARGE_MULT]]
## Boss-Aufstieg „signatur“ (EnemyFactory.AUFSTIEGE): zweite Signatur-Stufe.
const WUT_STUFE2 := 80             ## Wut: +80 % statt +50 % bei 0 HP
const REGEN_BOSS := 0.08
const REGEN_BOSS_STUFE2 := 0.12
const PHASE4_SCHWELLE := 0.15      ## Boss-Aufstieg „phase“


## Lern-Treppe (Lutz 2026-12-22): Die Bosse der ersten Stufen beherrschen noch nicht
## alles. EnemyFactory schreibt den Umfang als Meta an den Boss; ohne Meta gilt BOSS_ALLES.
const BOSS_UMFANG := &"boss_umfang"
const BOSS_NUR_STAND := 1      ## nur Standfestigkeit
const BOSS_MIT_AUFLADUNG := 2  ## dazu die Aufladung
const BOSS_ALLES := 3          ## dazu Phasen und vernichtende Treffer (BOSS_KRIT_*)


static func boss_umfang(boss: Combatant) -> int:
	return int(boss.get_meta(BOSS_UMFANG, BOSS_ALLES))


## Hat der Kämpfer die vernichtenden Treffer eines Bosses?
static func _vernichtend(c: Combatant) -> bool:
	return c.is_boss and boss_umfang(c) >= BOSS_ALLES


static func aufladung_faktor(boss: Combatant) -> float:
	return BOSS_CHARGE_MULT if boss.grosser_boss != &"" \
		else EnemyFactory._stuetzen(BOSS_CHARGE_KURVE, boss.level, 1)


## Hat der Boss die zweite Signatur-Stufe (Boss-Aufstieg)?
static func _signatur2(boss: Combatant) -> bool:
	return &"signatur" in boss.boss_aufstiege

# --- Standfestigkeit („Brechen und entladen“, Lutz 2026-12-20) ----------------
## Jeder Boss hat eine Leiste. Direkte Treffer der Helden senken sie, Element-
## Schwächen doppelt. Steht er, nimmt er weniger Schaden. Ist sie leer, verfällt
## seine Aufladung und er taumelt die ganze NÄCHSTE Runde: er handelt nicht und
## nimmt ein Vielfaches an Schaden. Danach steht er wieder voll. Weil das Fenster
## erst mit der nächsten Runde beginnt, sieht man es vor den Befehlen und hat
## darin genau einen Zug je Held — dafür lohnt das Ansparen.
static var STAND_PUNKTE := 12
static var STAND_SCHADEN := 0.5   ## Schaden am stehenden Boss (ab Stufe 30)
static var TAUMEL_SCHADEN := 3.0  ## Schaden am taumelnden Boss
const STAND_AB := 10              ## bis hier nimmt ein stehender Boss vollen Schaden
const STAND_VOLL := 30


## Taumelt er in der laufenden Runde?
func taumelt(c: Combatant) -> bool:
	return c.stand_max > 0 and c.taumel_bis > 0 and c.taumel_bis == round_number


## Taumelt er in der Runde, für die gerade befohlen wird? Zwischen zwei Runden
## ist das die kommende.
func taumelt_geplant(c: Combatant) -> bool:
	if not _queue.is_empty():
		return taumelt(c)
	return c.stand_max > 0 and c.taumel_bis == round_number + 1


## `geplant`: für die Schadensvorschau beim Befehlen.
func stand_faktor(c: Combatant, geplant := false) -> float:
	if c.stand_max <= 0:
		return 1.0
	if taumelt_geplant(c) if geplant else taumelt(c):
		return TAUMEL_SCHADEN
	return lerpf(1.0, STAND_SCHADEN, clampf(float(c.level - STAND_AB) / (STAND_VOLL - STAND_AB), 0.0, 1.0))


## Für die Anzeige: Faktor, den ein direkter Treffer der Helden am taumelnden
## Boss samt Kampfregel bekommt. Gefragt wird mit einem unbeteiligten Helden:
## Was am Angreifer hängt (Irrlicht), gehört nicht an den Boss.
func taumel_faktor(c: Combatant, geplant := false) -> float:
	if regel == null:
		return TAUMEL_SCHADEN
	return TAUMEL_SCHADEN * regel.schaden_faktor(Combatant.create("", StatBlock.new(), true), c, geplant)


func _stand_schaden(target: Combatant, amount: int, geplant := false) -> int:
	if target.stand_max <= 0 or amount <= 0:
		return amount
	return maxi(1, roundi(amount * stand_faktor(target, geplant)))


## Ein direkter Treffer der Helden nimmt Standfestigkeit (Schwäche: 2).
func _stand_treffer(attacker: Combatant, target: Combatant) -> void:
	if target.stand <= 0 or not attacker.is_player or not target.is_alive():
		return
	var schwaeche := _treffer_element >= 0 and (target.element_faktor(_treffer_element) > 1.0
		or (_treffer_element == Enums.Element.HOLY and target.is_undead))
	var verlust := 2 if schwaeche else 1
	if regel != null:
		verlust = regel.stand_verlust(attacker, target, verlust)
	stand_senken(target, verlust, attacker)


## Nimmt einem stehenden Boss Standfestigkeit und bricht ihn bei 0.
func stand_senken(target: Combatant, menge: int, attacker: Combatant = null) -> void:
	if target.stand <= 0 or menge <= 0 or not target.is_alive():
		return
	target.stand = maxi(0, target.stand - menge)
	if target.stand > 0:
		return
	target.taumel_bis = round_number + 1
	bilanz["brueche"] += 1
	_aufladung_verfaellt(target)
	_fx(&"status", attacker, target, {"status": Enums.Status.STUN})
	if regel == null:
		log_line.emit(Loc.pick("%s ist gebrochen: in der nächsten Runde taumelt er, setzt aus und nimmt %s-fachen Schaden!",
			"%s is broken: next round it staggers, cannot act and takes %s times the damage!")
			% [target.display_name, Loc.zahl(TAUMEL_SCHADEN, 1).trim_suffix(",0").trim_suffix(".0")])
		return
	# Mit Kampfregel steht der Faktor oft erst am Rundenende fest (Hitze, Gezeiten,
	# Bruch von innen): Ihn nennen die Regel und die Leiste (taumel_faktor).
	log_line.emit(Loc.pick("%s ist gebrochen: in der nächsten Runde taumelt er, setzt aus und nimmt mehr Schaden!",
		"%s is broken: next round it staggers, cannot act and takes more damage!") % target.display_name)
	regel.gebrochen(target)


## Rundenbeginn: wer ausgetaumelt hat, steht wieder mit voller Leiste.
func _stand_erholen() -> void:
	for gegner in enemies:
		if gegner.is_alive() and gegner.stand_max > 0 and gegner.taumel_bis > 0 and round_number > gegner.taumel_bis:
			gegner.stand = gegner.stand_max
			gegner.taumel_bis = 0
			log_line.emit(Loc.pick("%s fängt sich wieder.", "%s recovers its footing.") % gegner.display_name)


## Boss-Zugbeginn: Entfesselung > neue Aufladung > Signature-Pflege.
## true = der Zug ist verbraucht.
func _boss_pre_turn(actor: Combatant) -> bool:
	actor.set_meta(&"wundfenster", false)  # das Fenster hält bis zum nächsten Zug des Bosses
	_boss_zielmarke(actor)
	if actor.charge_active:
		actor.charge_active = false
		_unleash_charge(actor)
		return true
	if regel != null and regel.gegner_zug(actor):
		return true
	if _bannwelle(actor):
		return true
	# Schleimgott: verschlingt einen lebenden Schleim — heilt sich um dessen
	# HP und wird dauerhaft stärker. Seine Phasen rufen Schleime nach …
	# Nach dem Fressen 3 eigene Züge Pause — sonst fraß er jeden Zug und zog
	# Kämpfe auf 20-25 Runden (Balance-Sim, BOSSDIAG).
	var fress_pause := int(actor.get_meta(&"fress_pause", 0))
	if fress_pause > 0:
		actor.set_meta(&"fress_pause", fress_pause - 1)
	if actor.boss_signature == &"verschlingen" and fress_pause <= 0:
		for ally in _living(allies_of(actor)):
			if ally != actor and not ally.is_boss and not ally.is_summon \
					and (ally.archetype_id == &"schleim" or SLIME_CHAIN.has(ally.archetype_id)):
				# Höchstens 8 % der Max-HP pro Schleim — sonst zog er Kämpfe auf 25+ Runden.
				actor.heal(mini(ally.hp, roundi(actor.max_hp * SCHLEIMGOTT_HEIL_MAX)))
				actor.set_meta(&"fress_pause", SCHLEIMGOTT_FRESS_PAUSE - (1 if _signatur2(actor) else 0))
				actor.add_status(Enums.Status.ATK_UP, 99, 10)
				allies_of(actor).erase(ally)
				_queue.erase(ally)
				combatant_removed.emit(ally)
				log_line.emit(Loc.pick("%s verschlingt %s und wächst!", "%s devours %s and grows!")
					% [actor.display_name, ally.display_name])
				return true
	# Haltungswechsel (Schattenbestie): pendelt alle 3 eigene Züge.
	if actor.boss_signature == &"haltung":
		actor.stance_counter += 1
		if actor.stance_counter % (2 if _signatur2(actor) else 3) == 0:
			_toggle_stance(actor)
	# Wut (Bär): je weniger HP, desto härter schlägt er zu.
	if actor.boss_signature == &"wut":
		var missing := 1.0 - float(actor.hp) / actor.max_hp
		var potency := roundi(missing * (WUT_STUFE2 if _signatur2(actor) else 50))
		if potency > 0:
			actor.add_status(Enums.Status.ATK_UP, 1, potency)
	if boss_umfang(actor) < BOSS_MIT_AUFLADUNG:
		return false
	actor.charge_cooldown -= 1
	if actor.charge_cooldown <= 0:
		actor.charge_cooldown = BOSS_CHARGE_COOLDOWN - (1 if &"aufladung" in actor.boss_aufstiege else 0)
		actor.charge_active = true
		bilanz["aufladungen"] += 1
		_fx(&"aufladung", actor, actor)
		log_line.emit(Loc.pick("⚡ %s holt zu einem verheerenden Angriff aus! (Betäuben, Einfrieren oder ein Bruch der Standfestigkeit beendet die Aufladung)",
			"⚡ %s charges a devastating attack! (Stunning, freezing or breaking its poise ends the charge)")
			% actor.display_name)
		return true
	return false


## Bannwelle (DQ9 „Disruptive Wave“, Lutz 2026-10-16): ab Kartenstufe 20 hebt
## der Boss alle Stärkungen der Helden auf und schüttelt seine eigenen
## Schwächungen ab — sobald sich das lohnt. Auf Stufe 2 aufbauen wird so zur
## Abwägung statt zur Pflicht: volle Buffs laden die Welle ein.
const BANNWELLE_AB_STUFE := 20
const BANNWELLE_STUFEN_JE_HELD := 2.0  ## Ø Buff-Stufen pro lebendem Helden
const BANNWELLE_BOSS_STUFEN := 3       ## oder so viele Debuff-Stufen auf dem Boss
const BANNWELLE_CHANCE := 0.6
const BANNWELLE_PAUSE := 5             ## eigene Züge bis zur nächsten Welle
const BANNWELLE_START := 3             ## nicht in den ersten Zügen
const HELDEN_BUFFS: Array[Enums.Status] = [Enums.Status.ATK_UP, Enums.Status.DEF_UP,
	Enums.Status.MAGIE_SCHUTZ, Enums.Status.ELEMENT_SCHUTZ, Enums.Status.SHIELD, Enums.Status.REGEN,
	Enums.Status.MANA_REGEN, Enums.Status.COUNTER, Enums.Status.THORNS, Enums.Status.FOCUS,
	Enums.Status.EILE, Enums.Status.ZAUBERSPIEGEL, Enums.Status.ZORN]
const BOSS_DEBUFFS: Array[Enums.Status] = [Enums.Status.WEAKEN, Enums.Status.ARMOR_BREAK,
	Enums.Status.SLOW, Enums.Status.MAGIE_BRUCH, Enums.Status.ELEMENT_SCHWAECHE,
	Enums.Status.MARKED, Enums.Status.CURSED, Enums.Status.SCHWEIGEN, Enums.Status.DURCHNAESST]
var _bannwelle_pause := {}


## Summe der Stufen (Stufen-Status zählen ihre Stufe, andere 1) aus `liste`.
static func _stufen_summe(c: Combatant, liste: Array[Enums.Status]) -> int:
	var summe := 0
	for entry in c.statuses:
		if entry["status"] in liste:
			summe += maxi(1, int(entry.get("stufe", 1)))
	return summe


func _bannwelle(actor: Combatant) -> bool:
	if actor.level < BANNWELLE_AB_STUFE:
		return false
	var pause: int = _bannwelle_pause.get(actor, BANNWELLE_START)
	if pause > 0:
		_bannwelle_pause[actor] = pause - 1
		return false
	var helden := _treffbare(actor)
	if helden.is_empty():
		return false
	var helden_stufen := 0
	for held in helden:
		# Konzentration lässt die Welle stehen: das Ansparen für das Taumeln
		# soll planbar bleiben (Lutz 2026-12-20).
		helden_stufen += _stufen_summe(held, HELDEN_BUFFS) - (1 if held.has_status(Enums.Status.FOCUS) else 0)
	var lohnt := float(helden_stufen) / helden.size() >= BANNWELLE_STUFEN_JE_HELD \
		or _stufen_summe(actor, BOSS_DEBUFFS) >= BANNWELLE_BOSS_STUFEN
	if not lohnt or rng.randf() >= BANNWELLE_CHANCE:
		return false
	_bannwelle_pause[actor] = BANNWELLE_PAUSE
	_fx(&"bannwelle", actor, actor)
	for held in helden:
		for entry in held.statuses.duplicate():
			if entry["status"] in HELDEN_BUFFS and entry["status"] != Enums.Status.FOCUS:
				held.statuses.erase(entry)
		_fx(&"status", actor, held, {"status": Enums.Status.CLEANSE})
	for entry in actor.statuses.duplicate():
		if entry["status"] in BOSS_DEBUFFS:
			actor.statuses.erase(entry)
	log_line.emit(Loc.pick("🌀 %s entfesselt eine Bannwelle! Die Stärkungen der Helden verfliegen — und seine Schwächungen auch. Konzentration bleibt.",
		"🌀 %s unleashes a disruptive wave! The heroes' buffs vanish — and its own debuffs too. Focus remains.")
		% actor.display_name)
	return true


const SCHLEIMGOTT_HEIL_MAX := 0.08
const SCHLEIMGOTT_FRESS_PAUSE := 3


## Der aufgeladene Flächenangriff: trifft die GANZE Party (Schutzwall fängt ab).
func _unleash_charge(actor: Combatant) -> void:
	log_line.emit(Loc.pick("💥 %s entfesselt den aufgeladenen Angriff!", "💥 %s unleashes the charged attack!") % actor.display_name)
	_fx(&"entfesselt", actor, actor)
	var physical := actor.innate_weapon_damage >= actor.innate_spell_damage
	var wucht := aufladung_faktor(actor)
	# Auf der Lern-Treppe trifft sie nie kritisch: Ein unverletzter Held übersteht sie dort auch unverteidigt.
	var krit := crit_enabled
	crit_enabled = krit and boss_umfang(actor) >= BOSS_ALLES
	aufladung_bricht_los = true
	for target in _treffbare(actor):
		var victim := _apply_protection(target)
		var dealt: int
		if physical:
			var raw := (actor.weapon_damage() + actor.stat(&"strength")) * wucht
			dealt = _deal_damage(actor, victim, raw, Enums.DamageAxis.PHYSICAL,
				actor.weapon_subtypes())
		else:
			var raw := (actor.spell_damage() + actor.stat(&"intelligence")) * wucht
			dealt = _deal_damage(actor, victim, raw, Enums.DamageAxis.MAGICAL)
		log_line.emit(Loc.pick("» %d Schaden an %s.", "» %d damage to %s.") % [dealt, victim.display_name])
		if not victim.is_alive():
			log_line.emit(Loc.pick("%s wurde besiegt!", "%s was defeated!") % victim.display_name)
	aufladung_bricht_los = false
	crit_enabled = krit
	if actor.boss_besonderheit == BossBesonderheiten.WUNDFENSTER and actor.is_alive():
		actor.set_meta(&"wundfenster", true)
		log_line.emit(Loc.pick("%s ist nach dem Ansturm angeschlagen!", "%s is shaken after the onslaught!")
			% actor.display_name)
	_check_battle_end()


## Schattenbestie: wechselt zwischen physischer und magischer Haltung —
## in der falschen Haltung ist sie verwundbar (Verteidigungs-Anzeige lesen!).
func _toggle_stance(actor: Combatant) -> void:
	if actor.stance_physical:
		actor.stance_physical = false
		actor.armor -= 11
		actor.magic_resist += 11
		log_line.emit(Loc.pick("%s wechselt in die MAGISCHE Haltung (physisch verwundbar)!", "%s shifts to the MAGICAL stance (physically vulnerable)!")
			% actor.display_name)
	else:
		actor.stance_physical = true
		actor.armor += 11
		actor.magic_resist -= 11
		log_line.emit(Loc.pick("%s wechselt in die PHYSISCHE Haltung (magisch verwundbar)!", "%s shifts to the PHYSICAL stance (magically vulnerable)!")
			% actor.display_name)


## Phasen bei 66%/33% HP: Verstärkung + Adds (Adds-Signature ruft doppelt).
func _update_boss_phases() -> void:
	for boss in enemies:
		if not boss.is_boss or not boss.is_alive() or boss_umfang(boss) < BOSS_ALLES:
			continue
		var ratio := float(boss.hp) / boss.max_hp
		# Höchstens eine Phase pro Runde (Lutz 2026-10-24: Phase 2 und 3
		# kamen am selben Rundenende) — Phase 3 folgt frühestens in der nächsten.
		if int(boss.get_meta(&"phase_runde", -1)) == round_number:
			continue
		if boss.boss_phase == 1 and ratio <= 0.66:
			_enter_boss_phase(boss, 2)
		elif boss.boss_phase == 2 and ratio <= 0.33:
			_enter_boss_phase(boss, 3)
		elif boss.boss_phase == 3 and ratio <= PHASE4_SCHWELLE and &"phase" in boss.boss_aufstiege:
			_enter_boss_phase(boss, 4)  # Boss-Aufstieg: eine Phase mehr


func _enter_boss_phase(boss: Combatant, phase: int) -> void:
	boss.boss_phase = phase
	boss.set_meta(&"phase_runde", round_number)
	log_line.emit(Loc.pick("— %s erreicht Phase %d! —", "— %s enters phase %d! —") % [boss.display_name, phase])
	# Auftritt auf der Bühne (Beben, Banner, Klang) — auch für Co-op-Gäste.
	_fx(&"phase", boss, boss, {"phase": phase})
	boss.add_status(Enums.Status.ATK_UP, 99, [0, 0, 10, 20, 30][mini(phase, 4)])
	if boss.boss_besonderheit == BossBesonderheiten.SCHILDPHASE and (phase == 2 or phase == 3):
		var schild := maxi(1, roundi(boss.max_hp
			* (BossBesonderheiten.SCHILD_PHASE2 if phase == 2 else BossBesonderheiten.SCHILD_PHASE3)))
		boss.add_status(Enums.Status.SHIELD, 99, schild)
		_fx(&"status", boss, boss, {"status": Enums.Status.SHIELD,
			"schild": int(boss.get_status(Enums.Status.SHIELD).get("potency", schild))})
		log_line.emit(Loc.pick("%s hüllt sich in einen Schild!", "%s wraps itself in a shield!")
			% boss.display_name)
	# Zweite Signatur-Stufe: der Steinpanzer wächst mit jeder Phase nach.
	if boss.boss_signature == &"steinpanzer" and _signatur2(boss) and not boss.signature_active:
		boss.signature_active = true
		boss.armor += EnemyFactory.STONE_ARMOR_BONUS
		log_line.emit(Loc.pick("Der Steinpanzer von %s wächst nach!", "%s's stone armor grows back!")
			% boss.display_name)
	var add_count := 1
	if boss.boss_signature == &"adds":
		add_count = 3 if _signatur2(boss) else 2
	elif boss.boss_signature == &"gefolge":
		add_count = (1 if phase <= 2 else 2) + (1 if _signatur2(boss) else 0)
	if phase >= 4:
		add_count = 1  # Aufstiegs-Phase: ein Begleiter, egal welche Signatur
	if regel != null:
		var eigene := regel.phase(boss, phase)
		if eigene >= 0:
			add_count = eigene
	# Eine Logzeile je gerufenem Begleiter (Lutz 2026-11-02: bei zwei
	# Begleitern stand nur eine Zeile da).
	for i in add_count:
		var add := _spawn_boss_add(boss)
		if add != null:
			log_line.emit(Loc.pick("%s ruft %s herbei!", "%s summons %s!") % [boss.display_name, add.display_name])


## Ruft einen Begleiter (echter Gegner: gibt XP und Beute — der Kampf wird
## härter, aber auch lohnender).
func _spawn_boss_add(boss: Combatant) -> Combatant:
	var archetype := EnemyLibrary.get_archetype(boss.boss_add_id)
	if archetype == null or _living(enemies).size() >= EnemyFactory.BOSS_RUF_MAX_GEGNER:
		return null
	var add := EnemyFactory.build(archetype, maxi(1, boss.level - 2), rng)
	enemies.append(add)
	# Handelt noch in dieser Runde (Lutz 2026-10-24: so bleibt die Boss-Balance;
	# später einsetzende Adds überlebten den Brand länger, Stufe 100: 83 » 67 %).
	_queue.append(add)
	combatant_added.emit(add)
	return add


## Schleim-Stapeln (DQ-Prinzip): Schleime opfern ihren Zug und türmen sich
## zur nächsten Evolutionsstufe — die Kette geht bis zum SCHLEIMGOTT.
## HP der Teile bleiben erhalten (gedeckelt), die Beute addiert sich.
const SLIME_MERGE_CHANCE := 0.35
const SLIME_CHAIN := {
	&"schleim": &"schleimstapel",
	&"schleimstapel": &"koenigschleim",
	&"koenigschleim": &"schleimgott",
}
## Wie viele Exemplare für die nächste Stufe zusammenkommen müssen.
const SLIME_MERGE_NEEDED := {
	&"schleim": 3,
	&"schleimstapel": 2,
	&"koenigschleim": 2,
}

func _try_slime_merge(actor: Combatant) -> bool:
	if actor.is_boss or actor.is_summon or not SLIME_CHAIN.has(actor.archetype_id):
		return false
	var needed: int = SLIME_MERGE_NEEDED[actor.archetype_id]
	var parts: Array[Combatant] = [actor]
	for ally in _living(allies_of(actor)):
		if parts.size() >= needed:
			break
		if ally != actor and ally.archetype_id == actor.archetype_id \
				and not ally.is_boss and not ally.is_summon:
			parts.append(ally)
	if parts.size() < needed or rng.randf() > SLIME_MERGE_CHANCE:
		return false
	var next_archetype := EnemyLibrary.get_archetype(SLIME_CHAIN[actor.archetype_id])
	if next_archetype == null:
		return false
	# Ohne Varianten-Roll: der Stapel ist immer die reine Form.
	var merged := EnemyFactory.build(next_archetype, actor.level, rng,
		[], -1, Enums.Element.NONE, false)
	var hp_sum := 0
	var loot_sum := 0.0
	var side := allies_of(actor)
	for part in parts:
		hp_sum += part.hp
		loot_sum += part.loot_mult
		side.erase(part)
		_queue.erase(part)
		combatant_removed.emit(part)
	_trommel_verstummt()
	if not has_boss():  # so zäh wie die übrigen Gegner
		merged.max_hp = maxi(1, roundi(merged.max_hp * EnemyFactory.zaeh_hp(merged.level)))
		EnemyFactory.daempfe_schaden(merged, EnemyFactory.zaeh_schaden(merged.level))
	merged.hp = mini(merged.max_hp, hp_sum)
	merged.loot_mult = loot_sum
	side.append(merged)
	combatant_added.emit(merged)
	log_line.emit(Loc.pick("👑 Die Schleime stapeln sich — %s entsteht!", "👑 The slimes stack up — %s emerges!") % merged.display_name)
	return true


## Metallschleim & Co.: entwischt gern — dann gibt es weder XP noch Beute.
func _try_flee(actor: Combatant) -> bool:
	if actor.flee_chance <= 0.0 or rng.randf() > actor.flee_chance:
		return false
	log_line.emit(Loc.pick("💨 %s entwischt!", "💨 %s escapes!") % actor.display_name)
	players.erase(actor)
	enemies.erase(actor)
	_queue.erase(actor)
	combatant_removed.emit(actor)
	_trommel_verstummt()
	_check_battle_end()
	return true


## Rudeltiere (Wolf, Kultist): rufen einmalig ein weiteres Exemplar der
## eigenen Art — wer trödelt, kämpft plötzlich gegen mehr.
const REINFORCEMENT_CHANCE := 0.25
const MAX_GROUP_SIZE := 5

func _try_call_reinforcements(actor: Combatant) -> bool:
	if not actor.can_call_reinforcements or actor.reinforcement_called \
			or actor.is_summon or actor.archetype_id == &"":
		return false
	# Sanfter Einstieg: auf den ersten Stufen bleibt das Rudel klein.
	if actor.level < 3:
		return false
	if _living(allies_of(actor)).size() >= MAX_GROUP_SIZE:
		return false
	# EIN Wurf pro Gegner-Leben — sonst ruft am Ende doch jeder.
	actor.reinforcement_called = true
	if rng.randf() > REINFORCEMENT_CHANCE:
		return false
	var archetype := EnemyLibrary.get_archetype(actor.archetype_id)
	if archetype == null:
		return false
	var mate := EnemyFactory.build(archetype, actor.level, rng)
	mate.reinforcement_called = true  # Gerufene rufen nicht weiter (Kettenschutz)
	if not has_boss():  # so zäh wie die Gruppe, sonst traf er doppelt so hart
		mate.max_hp = maxi(1, roundi(mate.max_hp * EnemyFactory.zaeh_hp(mate.level)))
		mate.hp = mate.max_hp
		EnemyFactory.daempfe_schaden(mate, EnemyFactory.zaeh_schaden(mate.level))
	allies_of(actor).append(mate)
	_queue.append(mate)
	combatant_added.emit(mate)
	log_line.emit(Loc.pick("%s ruft Verstärkung — %s erscheint!", "%s calls for reinforcements — %s appears!")
		% [actor.display_name, mate.display_name])
	return true


func allies_of(c: Combatant) -> Array[Combatant]:
	return players if c.is_player else enemies


func opponents_of(c: Combatant) -> Array[Combatant]:
	return enemies if c.is_player else players


func _living(list: Array[Combatant]) -> Array[Combatant]:
	var result: Array[Combatant] = []
	for c in list:
		if c.is_alive():
			result.append(c)
	return result


## Initiative = Tempo × Würfel (0.85–1.15), einmal pro Kämpfer und Runde:
## Wer deutlich schneller ist, handelt immer zuerst; bei knappem Vorsprung
## meistens — aber nicht garantiert (Lutz: „ein bisschen Unberechenbarkeit“).
## Der Wurf für die NÄCHSTE Runde steht schon fest, damit die Zugleiste in
## der Befehlsphase die echte Reihenfolge zeigt.
const INITIATIVE_STREUUNG := 0.15
var _initiative_wurf: Dictionary = {}


func initiative(combatant: Combatant) -> float:
	if not _initiative_wurf.has(combatant):
		_initiative_wurf[combatant] = rng.randf_range(1.0 - INITIATIVE_STREUUNG, 1.0 + INITIATIVE_STREUUNG)
	return combatant.effective_speed() * float(_initiative_wurf[combatant])


func _start_new_round() -> void:
	round_number += 1
	_stand_erholen()
	_zug_begonnen.clear()
	_rundenende_gemeldet = false
	if regel != null:
		regel.rundenbeginn()
	var all := _living(players)
	all.append_array(_living(enemies))
	# Überraschung (Dungeon: von hinten erwischt): in Runde 1 handelt nur
	# die überlegene Seite — Erstschlag der Party bzw. Hinterhalt der Gegner.
	if round_number == 1 and ueberraschung != KEINE_UEBERRASCHUNG:
		var seite := _living(players) if ueberraschung == ERSTSCHLAG else _living(enemies)
		all = seite
		log_line.emit(Loc.pick("Erstschlag! Die Gegner sind völlig überrumpelt.",
			"Preemptive strike! The enemies are caught completely off guard.")
			if ueberraschung == ERSTSCHLAG else
			Loc.pick("Hinterhalt! Die Gegner schlagen zuerst zu.", "Ambush! The enemies strike first."))
	# Flinkheit (+1) handelt vor allen, Wucht (−1) nach allen — sonst Initiative.
	all.sort_custom(func(a: Combatant, b: Combatant) -> bool:
		var va: int = vorrang.get(a, 0)
		var vb: int = vorrang.get(b, 0)
		if va != vb:
			return va > vb
		return initiative(a) > initiative(b))
	_initiative_wurf.clear()  # nächste Runde wird neu gewürfelt
	vorrang.clear()
	_getroffen.clear()
	# Erstschlag (Dolch-Zutat): handelt garantiert zuerst, wird verbraucht.
	var first: Array[Combatant] = []
	for combatant in all.duplicate():
		if combatant.has_status(Enums.Status.FIRST_STRIKE):
			combatant.statuses.erase(combatant.get_status(Enums.Status.FIRST_STRIKE))
			all.erase(combatant)
			first.append(combatant)
	_queue = first + all
	if regel != null and not (round_number == 1 and ueberraschung == ERSTSCHLAG):
		_queue.append_array(regel.zusatzzuege(false))
	_schutz_zum_rundenbeginn()  # braucht die Zugfolge: Schutz nur für Wirker mit Zug
	log_line.emit(Loc.pick("— Runde %d —", "— Round %d —") % round_number)


## Die nächsten Kämpfer in Zugreihenfolge (für die Zugleisten-UI):
## Rest der aktuellen Runde, dann (ohne nur_laufende_runde) Vorschau auf die
## nächste — wie der echte Rundenstart: Erstschlag zuerst, dann Vorrang der
## geplanten Skills (Flinkheit/Wucht, plan_vorrang), dann Tempo.
func upcoming_turns(count := 8, nur_laufende_runde := false, plan_vorrang := {}) -> Array[Combatant]:
	var result: Array[Combatant] = []
	if is_over:
		return result
	for actor in _queue:
		if actor.is_alive() and result.size() < count:
			result.append(actor)
	if result.size() < count and not nur_laufende_runde:
		var next_round := _living(players)
		next_round.append_array(_living(enemies))
		if round_number == 0 and ueberraschung != KEINE_UEBERRASCHUNG:
			next_round = _living(players) if ueberraschung == ERSTSCHLAG else _living(enemies)
		# Dieselben Würfe wie beim echten Rundenstart — die Vorschau stimmt.
		next_round.sort_custom(func(a: Combatant, b: Combatant) -> bool:
			var ea := a.has_status(Enums.Status.FIRST_STRIKE)
			var eb := b.has_status(Enums.Status.FIRST_STRIKE)
			if ea != eb:
				return ea
			var va: int = plan_vorrang.get(a, 0)
			var vb: int = plan_vorrang.get(b, 0)
			if va != vb:
				return va > vb
			return initiative(a) > initiative(b))
		if regel != null and not (round_number == 0 and ueberraschung == ERSTSCHLAG):
			next_round.append_array(regel.zusatzzuege(true))
		for actor in next_round:
			if result.size() >= count:
				break
			result.append(actor)
	return result


## true, wenn die aktuelle Runde abgearbeitet ist (das nächste next_turn()
## würde eine neue Runde beginnen) — die UI schaltet dann in die
## Kommandophase, in der ALLE Spieler erst ihre Aktion wählen (DQ-Stil).
func round_pending() -> bool:
	return not is_over and _queue.is_empty()


## Vorschau: Situations-Bonus (Hinrichtung, Kombos, Duell, Rache) gegen `target`.
func vorschau_situation(actor: Combatant, skill: Skill, target: Combatant) -> float:
	return _situations_faktor(actor, skill, target, true)


## Vorschau: Schadensfaktor und Durchschlag der Waffen-Besonderheit über alle
## Hiebe (_waffen_hiebe).
func vorschau_waffe(actor: Combatant, ohne_erschoepfung := false) -> Dictionary:
	var hiebe := _waffen_hiebe(actor, ohne_erschoepfung)
	return {"faktor": hiebe["faktor"] * hiebe["anzahl"], "pierce": hiebe["pierce"]}


## Waffen-Besonderheit für Treffer und Vorschau: "anzahl" der Hiebe, "faktor" je
## Hieb und "pierce", der Durchschlag samt Waffe (Axt ×2, Dolch 2 × 60 %, Bogen
## 2 Pfeile, Armbrust durchschlägt Rüstung), dazu die Meisterschaften
## „Schattentänzer“ (ein Hieb mehr) und „Belagerer“ (mehr Durchschlag).
func _waffen_hiebe(actor: Combatant, ohne_erschoepfung: bool) -> Dictionary:
	var familie := actor.weapon_family()
	var anzahl := actor.weapon_hit_count()
	var faktor := 1.0
	if familie == &"axt" and not ohne_erschoepfung:
		faktor *= Combatant.AXT_WUCHT
	if familie == &"dolch":
		anzahl *= 2
		faktor *= Combatant.DOLCH_TREFFER
	if actor.weapon_hit_count() > 1:
		faktor *= Combatant.BOGEN_PFEIL
	if actor.meister(&"dolch"):
		anzahl += 1
	var durchschlag := Combatant.ARMBRUST_DURCHSCHLAG if familie == &"armbrust" else 0.0
	if actor.meister(&"armbrust"):
		durchschlag += Combatant.MEISTER_DURCHSCHLAG
	return {"anzahl": anzahl, "faktor": faktor, "pierce": actor.weapon_armor_pierce() + durchschlag}


## Meisterschaft „Schlächter“ (Axt), für Treffer und Vorschau: härter gegen
## angeschlagene Ziele.
func _schlaechter(attacker: Combatant, target: Combatant, amount: int) -> int:
	if attacker.meister(&"axt") and target.hp < target.max_hp * 0.5:
		return roundi(amount * Combatant.MEISTER_SCHLAECHTER)
	return amount


## Erwarteter Schaden OHNE Anwendung (Vorschau bei der Zielwahl): dieselbe
## Mitigation wie _deal_damage samt Boss-Beute und „Schlächter“, aber ohne
## Krit, ohne Nebenwirkungen und ohne das Eis zu brechen.
func preview_mitigated(attacker: Combatant, target: Combatant, raw: float,
		axis: Enums.DamageAxis,
		subtypes: Array[Enums.PhysicalSubtype] = [], pierce := 0.0) -> int:
	# Vorschau: keine Parade würfeln (das tat früher echten Gegenschlag-Schaden).
	if regel != null:
		raw *= regel.schaden_faktor(attacker, target, true)
	var weaken := attacker.get_status(Enums.Status.WEAKEN)
	if not weaken.is_empty():
		raw *= 1.0 - weaken["potency"] / 100.0
	var atk_up := attacker.get_status(Enums.Status.ATK_UP)
	if not atk_up.is_empty():
		raw *= 1.0 + atk_up["potency"] / 100.0
	var focus := attacker.get_status(Enums.Status.FOCUS)
	if not focus.is_empty():
		raw *= 1.0 + focus["potency"] / 100.0
	if axis == Enums.DamageAxis.PHYSICAL and target.has_status(Enums.Status.FROZEN):
		raw *= ICE_SHATTER_BONUS
	var amount: int
	match axis:
		Enums.DamageAxis.PHYSICAL:
			var parts := subtypes
			if parts.is_empty():
				parts = [Enums.PhysicalSubtype.BLUNT]
			var per_part := raw / parts.size()
			var total := 0.0
			for subtype in parts:
				total += per_part * (1.0 - Combatant.minderung(
					target.armor_against(subtype) * (1.0 - pierce), angreifer_level(attacker)))
			amount = roundi(total)
		Enums.DamageAxis.MAGICAL:
			amount = roundi(raw * (1.0 - Combatant.minderung(
				target.total_magic_resist() * (1.0 - pierce), angreifer_level(attacker))))
			amount = roundi(amount * target.magie_schaden_faktor())
		_:
			amount = roundi(raw)
	var curse := target.get_status(Enums.Status.CURSED)
	if not curse.is_empty():
		amount = roundi(amount * (1.0 + curse["potency"] / 100.0))
	# Markiert (Bogen-Zutat): das Ziel nimmt von ALLEN mehr Schaden.
	var marked := target.get_status(Enums.Status.MARKED)
	if not marked.is_empty():
		amount = roundi(amount * (1.0 + marked["potency"] / 100.0))
	var tritt := target.get_status(Enums.Status.AUS_DEM_TRITT)
	if not tritt.is_empty():
		amount = roundi(amount * (1.0 + tritt["potency"] / 100.0))
	var guard := target.get_status(Enums.Status.GUARD)
	if not guard.is_empty():
		amount = roundi(amount * (1.0 - guard["potency"] / 100.0))
	var abwehr := target.get_status(Enums.Status.EISERNE_ABWEHR)
	if not abwehr.is_empty() and axis == Enums.DamageAxis.PHYSICAL:
		amount = roundi(amount * (1.0 - abwehr["potency"] / 100.0))
	amount = roundi(amount * BossBeute.schadens_faktor(attacker, target))
	return _stand_schaden(target, _schlaechter(attacker, target, maxi(1, amount)), true)


## Gift und Blutung bleiben bis zur Kur und stapeln sich mit jedem Treffer —
## ohne Deckel wuchsen sie in 10-Runden-Bosskämpfen lawinenartig (Waffen-
## Matrix: Bogen/Dolch legten einen Boss allein in 7 Runden, Schwert in 25).
## Ein Tick macht höchstens diesen Anteil der Max-HP; die Stacks bleiben.
const DOT_DECKEL_PROZENT := 3.0
## Brand auf HELDEN: höchstens 10 % ihrer Max-HP pro Tick — ein Feuer-
## Flächenzauber des Dämonenkönigs legte 56 000 Brand auf einen Tank mit
## 35 000 HP (Balance-Spur Stufe 100). Spieler-Brand bleibt ungedeckelt
## (gedeckelt fiel der Feuermagier gegen Begleiter-Bosse ab).
const BRAND_DECKEL_PROZENT := 10.0


func _dot_gedeckelt(ziel: Combatant, stacks: int) -> int:
	return mini(stacks, maxi(1, roundi(ziel.max_hp * DOT_DECKEL_PROZENT / 100.0)))


## Schaden des nächsten DoT-Ticks wie in _process_turn_start (−1 = kein DoT
## oder kein Träger bekannt).
static func dot_tick(entry: Dictionary, traeger: Combatant) -> int:
	if traeger == null:
		return -1
	var stacks := int(entry["potency"])
	match entry["status"]:
		Enums.Status.POISON_DOT, Enums.Status.BLEED:
			return mini(stacks, maxi(1, roundi(traeger.max_hp * DOT_DECKEL_PROZENT / 100.0)))
		Enums.Status.BURN:
			if traeger.is_player:
				return mini(stacks, maxi(1, roundi(traeger.max_hp * BRAND_DECKEL_PROZENT / 100.0)))
			return stacks
	return -1


## Rundenende: Schutzwall, Deckung und Eiserne Abwehr gelten nur in der
## Runde, in der sie gewirkt wurden. Schon jetzt abräumen, damit die
## Befehlsphase keinen Schutz anzeigt, der nicht mehr gilt (Spieltest
## 2026-10-23: „Beschützer“ stand da, der Tank griff aber an).
func runden_schutz_aufheben() -> void:
	_tritt_verfaellt()
	_schutz_offen.clear()
	for kaempfer in _living(players) + _living(enemies):
		for runden_status in RUNDENSCHUTZ:
			var alt := kaempfer.get_status(runden_status)
			if not alt.is_empty():
				kaempfer.statuses.erase(alt)


## Aus dem Tritt endet mit der Runde, die auf das Aufheben folgt. Läuft gerade
## eine Runde, ist die vorige die letzte beendete.
func _tritt_verfaellt() -> void:
	var beendet := round_number if _queue.is_empty() else round_number - 1
	for gegner in _living(enemies):
		var eintrag := gegner.get_status(Enums.Status.AUS_DEM_TRITT)
		if not eintrag.is_empty() and beendet >= int(eintrag.get("bis", 0)):
			gegner.statuses.erase(eintrag)


## Anführer-Affixe: der Träger stärkt an jedem eigenen Zugbeginn seine ganze
## Gruppe (Buff-Stufen — nach zwei Zügen Stufe 2). Kostet keinen Zug.
const AURA_RUNDEN := 3


func _anfuehrer_aura(actor: Combatant) -> void:
	if not actor.has_meta(&"auren") or not actor.is_alive():
		return
	for aura in actor.get_meta(&"auren"):
		var status := int(aura[0]) as Enums.Status
		for ally in _living(allies_of(actor)):
			if ally.is_summon:
				continue
			if status in Combatant.STUFEN_STATUS:
				ally.stufen_status_setzen(status, AURA_RUNDEN, int(aura[1]))
			else:
				ally.add_status(status, AURA_RUNDEN, int(aura[1]))
		_fx(&"status", actor, actor, {"status": status})
		log_line.emit(Loc.pick("%s (%s) stärkt die Gruppe: %s.", "%s (%s) empowers the group: %s.")
			% [actor.display_name, aura[2], status_display_name(status)])


## DoT-Ticks, Regeneration und Betäubung am Zugbeginn.
## Stack-Statuseffekte (Brand/Gift): Schaden = aktuelle Stacks.
##   Brand halbiert seine Stacks nach jedem Tick (hoher Burst, kurz),
##   Gift behält seine Stacks für immer (bis kuriert).
## Gibt true zurück, wenn der Zug ausgesetzt wird.
func _process_turn_start(actor: Combatant) -> bool:
	_fire_echoes(actor)
	_zug_serial += 1  # das Echo zählt als eigener Angriff (Parierer)
	_anfuehrer_aura(actor)
	var stunned := false
	var erschoepft := false
	# VOR der Verarbeitung erfassen: ein Brand, der diesen Tick erlischt,
	# blockiert die Troll-Regeneration trotzdem noch.
	var had_dot := actor.has_status(Enums.Status.BURN) \
		or actor.has_status(Enums.Status.POISON_DOT)
	var had_burn := actor.has_status(Enums.Status.BURN)
	if actor.eigenheit == &"gesteinskoerper":
		for entry in actor.statuses.duplicate():
			if entry["status"] == Enums.Status.POISON_DOT or entry["status"] == Enums.Status.BLEED:
				actor.statuses.erase(entry)
				_eigenheit_melden(actor, Loc.pick("Gift und Blutung perlen an %s ab.",
					"Poison and bleeding slide off %s.") % actor.display_name)
	for entry in actor.statuses.duplicate():
		match entry["status"]:
			Enums.Status.BURN:
				var burn_dmg: int = entry["potency"]
				if actor.is_player:  # Schutz der Helden — Gegner-Brand der Spieler bleibt Burst
					burn_dmg = mini(burn_dmg, maxi(1, roundi(actor.max_hp * BRAND_DECKEL_PROZENT / 100.0)))
				burn_dmg = _stand_schaden(actor, burn_dmg)
				_fx(&"dot", null, actor, {"element": Enums.Element.FIRE})
				actor.take_damage(burn_dmg)
				log_line.emit(Loc.pick("%s erleidet %d Brand-Schaden.", "%s takes %d burn damage.") % [actor.display_name, burn_dmg])
				entry["potency"] = int(entry["potency"] / 2.0)  # Stacks halbieren
				if entry["potency"] < 1:
					actor.statuses.erase(entry)
				continue
			Enums.Status.POISON_DOT:
				var poison_dmg := _stand_schaden(actor, _dot_gedeckelt(actor, int(entry["potency"])))
				_fx(&"dot", null, actor, {"element": Enums.Element.POISON})
				actor.take_damage(poison_dmg)
				log_line.emit(Loc.pick("%s erleidet %d Gift-Schaden.", "%s takes %d poison damage.") % [actor.display_name, poison_dmg])
				continue  # Gift läuft nie von selbst ab
			Enums.Status.BLEED:
				var bleed_dmg := _stand_schaden(actor, _dot_gedeckelt(actor, int(entry["potency"])))
				_fx(&"dot", null, actor, {"element": -1})
				actor.take_damage(bleed_dmg)
				log_line.emit(Loc.pick("%s erleidet %d Blutungs-Schaden.", "%s takes %d bleed damage.") % [actor.display_name, bleed_dmg])
				continue  # Blutung bleibt bis zur Kur
			Enums.Status.REGEN:
				# Brand/Gift blockieren jede Regeneration — wie beim Troll (Lutz 2026-10-23).
				if had_dot:
					log_line.emit(Loc.pick("%s kann nicht regenerieren (Brand/Gift)!",
						"%s cannot regenerate (burn/poison)!") % actor.display_name)
					continue
				# Prozent der Max-HP — bleibt auf jeder Stufe relevant.
				var hp_plus := maxi(1, roundi(actor.max_hp * int(entry["potency"]) / 100.0))
				if entry.has("fest"):  # Wandel „Aufschub“: fester Betrag je Zug
					hp_plus = maxi(1, int(entry["fest"]))
				actor.heal(hp_plus)
				_fx(&"heilung", null, actor)
				log_line.emit(Loc.pick("%s regeneriert %d HP.", "%s regenerates %d HP.") % [actor.display_name, hp_plus])
			Enums.Status.MANA_REGEN:
				var mp_plus := maxi(1, roundi(actor.max_mp * int(entry["potency"]) / 100.0))
				actor.mp = mini(actor.max_mp, actor.mp + mp_plus)
				log_line.emit(Loc.pick("%s regeneriert %d MP.", "%s regenerates %d MP.") % [actor.display_name, mp_plus])
			Enums.Status.STUN:
				stunned = true
				log_line.emit(Loc.pick("%s ist betäubt und setzt aus!", "%s is stunned and skips the turn!") % actor.display_name)
			Enums.Status.FROZEN:
				stunned = true
				log_line.emit(Loc.pick("%s ist eingefroren und setzt aus!", "%s is frozen and skips the turn!") % actor.display_name)
			Enums.Status.EXHAUSTED:
				erschoepft = true
				log_line.emit(Loc.pick("%s erholt sich von der Wucht.", "%s recovers from the heft.") % actor.display_name)
		entry["turns"] -= 1
	for entry in actor.statuses.duplicate():
		if entry["turns"] <= 0 and entry["status"] not in Combatant.STACKING_STATUSES:
			actor.statuses.erase(entry)
	if taumelt(actor):
		stunned = true
		log_line.emit(Loc.pick("%s taumelt und setzt aus!", "%s staggers and skips the turn!") % actor.display_name)
	if stunned:
		_aufladung_brechen(actor)
	# Troll-Signature: regeneriert jede Runde — außer Brand oder Gift nagen.
	if actor.is_boss and actor.boss_signature == &"regeneration" and actor.is_alive():
		if had_dot:
			log_line.emit(Loc.pick("%s kann nicht regenerieren (Brand/Gift)!", "%s cannot regenerate (burn/poison)!") % actor.display_name)
		else:
			var regen := maxi(1, roundi(actor.max_hp * (REGEN_BOSS_STUFE2 if _signatur2(actor) else REGEN_BOSS)))
			actor.heal(regen)
			log_line.emit(Loc.pick("%s regeneriert %d HP — Brand oder Gift würden das stoppen.", "%s regenerates %d HP — burn or poison would stop it.")
				% [actor.display_name, regen])
	if actor.is_alive():
		actor.set_meta(&"setzt_aus", stunned or erschoepft)
		_eigenheit_zugbeginn(actor, had_dot, had_burn)
	BossBeute.zugbeginn(self, actor, had_dot)  # Boss-Beute (Helden)
	if regel != null and actor.is_alive():
		regel.zug_beginn(actor)
	if not actor.is_alive():
		log_line.emit(Loc.pick("%s geht zu Boden!", "%s goes down!") % actor.display_name)
	return stunned or erschoepft  # Erschöpfung setzt aus, bricht aber keine Boss-Aufladung


## Wiederbelebt: ohne die LEIDEN und die Aufladung von vor dem Tod
## (Betäubung, Gift, Fluch …). Dauerhafte Kampf-Zustände (Passiven,
## Meisterschafts-/Training-Boni) bleiben — sie alle zu löschen, warf die
## Balance-Sim um ~20 Punkte zurück.
func _frisch_belebt(kaempfer: Combatant) -> void:
	for entry in kaempfer.statuses.duplicate():
		if entry["status"] in CURABLE_STATUSES or entry["status"] in REINIGEN_STATUSES:
			kaempfer.statuses.erase(entry)
	_aufladungen.erase(kaempfer)


## Steht der Kämpfer noch im Kampf? (Geflohene, verschmolzene, gefressene
## oder entfernte Kämpfer haben oft noch HP, sind aber weg — Prüfung 2026-11-09.)
func _im_kampf(kaempfer: Combatant) -> bool:
	return players.has(kaempfer) or enemies.has(kaempfer)


func _resolve_targets(actor: Combatant, form: Enums.SkillForm, primary: Combatant) -> Array[Combatant]:
	match form:
		Enums.SkillForm.SINGLE, Enums.SkillForm.ALLY:
			var single: Array[Combatant] = []
			if primary != null and primary.is_alive() and _im_kampf(primary):
				single.append(primary)
			return single
		Enums.SkillForm.AOE:
			return _treffbare(actor)
		Enums.SkillForm.AURA:
			return _living(allies_of(actor))
		Enums.SkillForm.SELF:
			return [actor]
	return []


## Erschafft eine Beschwörung auf der Seite des Anwenders. Die Variante
## ergibt sich aus den Bausteinen: ohne Element ein Wolf (physisch),
## mit Element ein Elementar (zaubert mit diesem Element). Effekt-Bausteine
## des Skills wirken auf die Beschwörung (z.B. Schutzwall » Wächter-Tank).
func _summon(actor: Combatant, skill: Skill) -> void:
	# Pro Beschwörer nur eine Beschwörung: die alte weicht der neuen.
	for ally in allies_of(actor).duplicate():
		if ally.is_summon and ally.summoner == actor:
			_remove_summon(ally, Loc.pick("weicht einer neuen Beschwörung", "makes way for a new summon"))

	var element_block := skill.get_element()
	var power := (actor.spell_damage() + actor.stat(&"intelligence")) * SUMMON_POWER_FACTOR

	var stats := StatBlock.new()
	stats.vitality = 0
	stats.agility = actor.stat(&"agility")
	var summon_name := Loc.pick("Beschworener Wolf", "Summoned Wolf")
	if element_block != null:
		summon_name = Loc.pick("%s-Elementar", "%s Elemental") % element_block.display_name
	var summon := Combatant.create(summon_name, stats, actor.is_player)
	summon.is_summon = true
	summon.summoner = actor
	summon.summon_turns_left = SUMMON_DURATION
	summon.level = actor.level
	# Beschwörungs-HP folgen der Welt-Wachstumskurve genau einmal: Der Geist
	# ist schon welt-skaliert (Spieler über stat(), Gegner über die Factory),
	# nur der Sockel braucht den Faktor noch. Mit dem Faktor auf beidem stand
	# auf Level 100 eine Beschwörung mit dem 17-fachen der Helden-HP.
	summon.max_hp = roundi(15 * Scaling.factor(actor.level)
		+ actor.stat(&"spirit") * SUMMON_HP_PER_SPIRIT)
	summon.hp = summon.max_hp
	summon.max_mp = 999
	summon.mp = 999

	if element_block == null:
		# Wolf: physischer Angreifer (Biss über Waffennutzungs-Innenwerte).
		summon.innate_weapon_damage = maxi(1, roundi(power))
		summon.innate_weapon_subtypes = [Enums.PhysicalSubtype.PIERCE, Enums.PhysicalSubtype.SLASH] \
			as Array[Enums.PhysicalSubtype]
		summon.sprite = SpriteLib.enemy(&"wolf")
		summon.set_meta(&"figur", &"wolf")  # 3D-Figur (archetype_id bleibt leer!)
	else:
		# Elementar: zaubert mit dem Element des Skills (geteilte Bausteine).
		summon.innate_spell_damage = maxi(1, roundi(power))
		var elemental_skill := Skill.new()
		elemental_skill.display_name = Loc.pick("%s-Entladung", "%s Discharge") % element_block.display_name
		elemental_skill.blocks.append(BlockLibrary.get_block(&"src_spell"))
		elemental_skill.blocks.append(element_block)
		summon.skills = [elemental_skill]
		summon.sprite = SpriteLib.enemy(&"schleim")
		summon.set_meta(&"figur", &"schleim")

	# Effekt-Bausteine wirken auf die Beschwörung (Schutzwall, Regeneration, …).
	for effect in skill.get_effect_blocks():
		if effect.status in [Enums.Status.LIFESTEAL, Enums.Status.CLEANSE, Enums.Status.REVIVE] \
				or effect.ziel == EffectBlock.Ziel.ALLE_GEGNER:
			continue
		summon.add_status(effect.status, maxi(effect.duration_turns, SUMMON_DURATION),
			_effekt_potenz(actor, effect, summon))

	Wandel.beschwoerung(actor, skill, summon)  # Wandel „Verglühen“: 1 Zug kürzer, weniger HP
	allies_of(actor).append(summon)
	_queue.append(summon)  # handelt noch in dieser Runde
	combatant_added.emit(summon)
	log_line.emit(Loc.pick("%s erscheint (%d HP, %s)!", "%s appears (%d HP, %s)!")
		% [summon.display_name, summon.max_hp,
		Loc.anzahl(summon.summon_turns_left, "Zug", "Züge", "turn", "turns")])


func _remove_summon(summon: Combatant, reason: String) -> void:
	log_line.emit("%s %s." % [summon.display_name, reason])
	players.erase(summon)
	enemies.erase(summon)
	_queue.erase(summon)
	combatant_removed.emit(summon)


## Ob eine Form auf Verbündete zielt (Heilung/Buffs statt Schaden).
static func _is_friendly_form(form: Enums.SkillForm) -> bool:
	return form == Enums.SkillForm.ALLY or form == Enums.SkillForm.AURA \
		or form == Enums.SkillForm.SELF


## Elemente, die neben dem Soforttreffer Stacks für Schaden über Zeit legen.
static func _is_dot_element(element: Enums.Element) -> bool:
	return element == Enums.Element.FIRE or element == Enums.Element.POISON


## Rundenschutz — Schutzwall (Lutz 2026-10-16), Deckung und Eiserne Abwehr:
## hält nur die Runde, in der er eingesetzt wird, keine Abklingzeit — und
## steht ab RUNDENBEGINN, auch wenn der Beschützer langsam ist (sonst zahlt
## ein Schildträger, der nach den Gegnern zieht, MP und Zug für nichts). Wer
## ihn für die Runde plant, meldet das über schutz_vormerken (Befehlsphase /
## Sim); _start_new_round stellt den Schutz vor allen Zügen. Bezahlt wird
## weiter im eigenen Zug: _schutz_offen hält je Wirker, was vorab steht und
## noch nicht bezahlt ist — fällt sein Zug aus, fällt der Schutz wieder weg.
const RUNDENSCHUTZ: Array[Enums.Status] = [Enums.Status.PROTECT, Enums.Status.DECKUNG,
	Enums.Status.EISERNE_ABWEHR]
## Vormerkungen für die nächste Runde: {"wirker", "skill", "ziel"}.
var geplanter_schutz: Array[Dictionary] = []
## Wirker » {"skill", "gestellt": [[Träger, Status], …]}.
var _schutz_offen: Dictionary = {}
## Wessen Zug gerade läuft (seit dem letzten next_turn).
var _am_zug: Combatant = null


## Einen für die kommende Runde geplanten Skill melden: Trägt er Rundenschutz,
## steht der ab Rundenbeginn. Aufgeladene Skills wirken erst im Folgezug —
## ihr Schutz entsteht dort im eigenen Zug.
func schutz_vormerken(wirker: Combatant, skill: Skill, ziel: Combatant) -> void:
	if skill == null or skill.hat(Enums.SkillModifier.AUFLADEN):
		return
	for runden_status in RUNDENSCHUTZ:
		if skill.hat_effekt(runden_status):
			geplanter_schutz.append({"wirker": wirker, "skill": skill, "ziel": ziel})
			return


func _schutz_zum_rundenbeginn() -> void:
	runden_schutz_aufheben()
	for plan in geplanter_schutz:
		var wirker: Combatant = plan["wirker"]
		var skill: Skill = plan["skill"]
		if not _schutz_bezahlbar(wirker, skill):
			continue
		var gestellt: Array = []
		for effect in skill.get_effect_blocks():
			if not effect.status in RUNDENSCHUTZ:
				continue
			for empfaenger in _schutz_empfaenger(wirker, skill, effect, plan["ziel"]):
				_effekt_anwenden(wirker, effect, empfaenger, 0)
				gestellt.append([empfaenger, effect.status])
		_schutz_offen[wirker] = {"skill": skill, "gestellt": gestellt}
	geplanter_schutz.clear()


## Kann der Wirker den geplanten Schutz-Skill nach dem Stand am Rundenbeginn
## in dieser Runde wirken? Sonst wird nichts vorab gestellt — kein Schutz ohne
## Kosten. (Kommt er doch zum Zug, etwa nach einer Reinigung, entsteht der
## Schutz dort wie bei jedem ungeplanten Einsatz.)
func _schutz_bezahlbar(wirker: Combatant, skill: Skill) -> bool:
	if not wirker.is_alive() or not _queue.has(wirker):
		return false
	for aussetzer in [Enums.Status.STUN, Enums.Status.FROZEN, Enums.Status.EXHAUSTED]:
		if wirker.has_status(aussetzer):
			return false
	if not skill.is_valid(wirker) or not skill.usable_with_weapon(wirker):
		return false
	if wirker.has_status(Enums.Status.SCHWEIGEN) and skill.has_source(Enums.SkillSource.SPELL):
		return false
	var kosten := skill.get_mp_cost(wirker)
	if skill.hat(Enums.SkillModifier.BLUTPREIS):
		return wirker.hp > maxi(1, roundi(kosten * BLUTPREIS_FAKTOR))
	return wirker.mp >= kosten


## Wen ein Rundenschutz-Effekt des geplanten Skills trifft — dieselbe Zielwahl
## wie beim Wirken (_gezielte_effekte, _resolve_targets), aber nur Verbündete.
func _schutz_empfaenger(wirker: Combatant, skill: Skill, effect: EffectBlock, ziel: Combatant) -> Array[Combatant]:
	var kandidaten: Array[Combatant] = []
	match effect.ziel:
		EffectBlock.Ziel.ANWENDER:
			kandidaten = [wirker]
		EffectBlock.Ziel.PARTY:
			kandidaten = _living(allies_of(wirker))
		EffectBlock.Ziel.ZIEL:
			if _is_friendly_form(skill.get_form()):
				kandidaten = _resolve_targets(wirker, skill.get_form(), ziel)
	var empfaenger: Array[Combatant] = []
	for kandidat in kandidaten:
		if allies_of(wirker).has(kandidat):
			empfaenger.append(kandidat)
	return empfaenger


## Vorab gestellten Schutz wieder abbauen, den sein Wirker nicht bezahlt hat:
## Zug ausgefallen (gefallen, betäubt), Skill gescheitert (zu wenig MP,
## verstummt) oder etwas anderes getan.
func _schutz_verfaellt(wirker: Combatant) -> void:
	if not _schutz_offen.has(wirker):
		return
	var weg := false
	for paar in _schutz_offen[wirker]["gestellt"]:
		var traeger: Combatant = paar[0]
		var eintrag := traeger.get_status(paar[1])
		# Deckung kann inzwischen von einem anderen Beschützer stammen.
		if eintrag.is_empty() or (paar[1] == Enums.Status.DECKUNG and eintrag.get("beschuetzer") != wirker):
			continue
		traeger.statuses.erase(eintrag)
		weg = true
	_schutz_offen.erase(wirker)
	if weg:
		log_line.emit(Loc.pick("Der Schutz von %s endet vorzeitig.", "%s's protection ends early.")
			% wirker.display_name)


## Beschützer: Einzelziel-Angriffe treffen stattdessen den Verbündeten
## mit PROTECT-Status (Flächenangriffe treffen weiterhin alle).
func _apply_protection(target: Combatant) -> Combatant:
	if target == null or not target.is_alive() or target.has_status(Enums.Status.PROTECT):
		return target
	var deckung := target.get_status(Enums.Status.DECKUNG)
	if not deckung.is_empty():
		var beschuetzer: Combatant = deckung.get("beschuetzer")
		if beschuetzer != null and is_instance_valid(beschuetzer) and beschuetzer.is_alive() \
				and (regel == null or regel.angreifbar(beschuetzer)):
			log_line.emit(Loc.pick("%s fängt den Angriff für %s ab!", "%s takes the hit for %s!")
				% [beschuetzer.display_name, target.display_name])
			return beschuetzer
	for ally in _living(allies_of(target)):
		if ally != target and ally.has_status(Enums.Status.PROTECT) and (regel == null or regel.angreifbar(ally)):
			log_line.emit(Loc.pick("%s wirft sich schützend vor %s!", "%s leaps in front of %s!")
				% [ally.display_name, target.display_name])
			return ally
	return target


func basic_attack(actor: Combatant, target: Combatant) -> void:
	if is_over:
		return
	target = _apply_protection(target)
	log_line.emit(Loc.pick("%s greift %s an.", "%s attacks %s.") % [actor.display_name, target.display_name])
	var wache := _rolle_umlenken(actor, target)
	var raw := float(BASIC_ATTACK_BASE + actor.stat(&"strength") + actor.weapon_damage()) \
		* actor.training_weapon_mult()
	if wache != target:
		raw *= GruppenRollen.LEIBWACHE_FAKTOR
		target = wache
	_fokus_zuruecksetzen()
	_waffen_treffer(actor, target, raw, 0.0, false)
	if not target.is_alive():
		log_line.emit(Loc.pick("%s wurde besiegt!", "%s was defeated!") % target.display_name)
	_axt_erschoepfung(actor)
	_consume_focus(actor)
	_check_battle_end()


## Ein Waffentreffer mit allen Waffen-Besonderheiten (Angriff UND Skills):
## Dolch doppelt (je 60 %), Axt ×2 (danach erschöpft), Armbrust durchschlägt
## Rüstung (Feld der Waffe + Combatant.ARMBRUST_DURCHSCHLAG) und trifft einen
## zweiten Gegner, Bogen mit 2 Pfeilen.
## Gibt den verursachten Schaden am Ziel zurück.
func _waffen_treffer(actor: Combatant, target: Combatant, raw: float, pierce: float,
		ohne_erschoepfung: bool) -> int:
	_treffer_element = -1
	var familie := actor.weapon_family()
	if familie == &"axt" and not ohne_erschoepfung:
		_erschoepfen[actor] = true
	var hiebe := _waffen_hiebe(actor, ohne_erschoepfung)
	raw *= hiebe["faktor"]
	var weapon_pierce := clampf(pierce + float(hiebe["pierce"]), 0.0, 0.9)
	var gesamt := 0
	for hit in int(hiebe["anzahl"]):
		if not target.is_alive() or not actor.is_alive():
			break
		_fx(&"waffe", actor, target, {"fern": actor.fernkampf()})
		var dealt := _deal_damage(actor, target, raw, Enums.DamageAxis.PHYSICAL,
			actor.weapon_subtypes(), weapon_pierce)
		gesamt += dealt
		log_line.emit(Loc.pick("» %d Schaden an %s.", "» %d damage to %s.") % [dealt, target.display_name])
	# Überschlag rechnet mit dem Überschuss des HAUPTziels — der Durchschuss
	# unten darf ihn nicht überschreiben (Prüfung 2026-11-09).
	var ueberschuss_haupt := _ueberschuss
	# Armbrust: der Bolzen schlägt durch und trifft dahinter noch einen Gegner.
	if familie == &"armbrust" and actor.is_alive():
		for anderer in _treffbare(actor):
			if anderer == target:
				continue
			_fx(&"waffe", actor, anderer, {"fern": true})
			var durch := _deal_damage(actor, anderer, raw * Combatant.ARMBRUST_NACHTREFFER,
				Enums.DamageAxis.PHYSICAL, actor.weapon_subtypes(), weapon_pierce)
			log_line.emit(Loc.pick("Der Bolzen schlägt durch: %d Schaden an %s.", "The bolt punches through: %d damage to %s.")
				% [durch, anderer.display_name])
			if not anderer.is_alive():
				log_line.emit(Loc.pick("%s wurde besiegt!", "%s was defeated!") % anderer.display_name)
			break
	_ueberschuss = ueberschuss_haupt
	actor.duel_target = target
	return gesamt


## Situations-Bonus eines Skills gegen dieses Ziel: Hinrichtung, Kombo-
## Klötze (Entzünden, Ausnutzen, Nachsetzen, Zermalmen), Duell, Rache.
func _situations_faktor(actor: Combatant, skill: Skill, target: Combatant, nur_vorschau := false) -> float:
	var faktor := 1.0
	for mod in skill.get_modifier_blocks():
		var bonus := 1.0 + mod.magnitude / 100.0
		match mod.modifier:
			Enums.SkillModifier.EXECUTE:
				if target.hp <= target.max_hp * EXECUTE_HP_THRESHOLD:
					faktor *= bonus
			Enums.SkillModifier.RAGE:
				# Rache: bei vollen HP −30 %, je mehr fehlt, desto härter.
				var fehlt := 1.0 - float(actor.hp) / maxi(1, actor.max_hp)
				faktor *= 0.7 + (mod.magnitude / 100.0 + 0.3) * fehlt
			Enums.SkillModifier.ENTZUENDEN:
				var brand := target.get_status(Enums.Status.BURN)
				if not brand.is_empty():
					faktor *= bonus
					if nur_vorschau:
						continue
					target.statuses.erase(brand)
					log_line.emit(Loc.pick("Entzündet! Der Brand an %s lodert auf.", "Ignited! The burn on %s flares up.")
						% target.display_name)
			Enums.SkillModifier.AUSNUTZEN:
				if target.has_status(Enums.Status.STUN) or target.has_status(Enums.Status.FROZEN) \
						or target.has_status(Enums.Status.SLOW):
					faktor *= bonus
			Enums.SkillModifier.NACHSETZEN:
				for angreifer in _getroffen.get(target, []):
					if angreifer != actor and angreifer.is_player == actor.is_player:
						faktor *= bonus
						break
			Enums.SkillModifier.ZERMALMEN:
				if target.has_status(Enums.Status.ARMOR_BREAK):
					faktor *= bonus
			Enums.SkillModifier.DUELL:
				if actor.duel_target == target:
					faktor *= bonus
	return faktor


func _apply_skill_hit(actor: Combatant, skill: Skill, target: Combatant, power_mult: float) -> void:
	var total_dealt := 0
	if _schirm != null:
		power_mult *= GruppenRollen.SCHIRM_FAKTOR
	var friendly := _is_friendly_form(skill.get_form())
	var element_block := skill.get_element()
	_ueberschuss = 0
	# Trefferkontext für _deal_damage: Krit-Bonus/-Multiplikator, Alles oder
	# nichts, Schwachstellen-Chance, Volltreffer-Multiplikator.
	_kontext = {
		"krit_bonus": skill.staerke(Enums.SkillModifier.KRIT_BONUS) + roundi(actor.skill_bonus(skill, &"krit")),
		"krit_mult": skill.staerke(Enums.SkillModifier.KRIT_MULT) / 100.0,
		"aon": skill.hat(Enums.SkillModifier.ALLES_ODER_NICHTS),
		"schwach": skill.staerke(Enums.SkillModifier.SCHWACHSTELLE),
		"voll": skill.staerke(Enums.SkillModifier.VOLLTREFFER_MULT) / 100.0,
		"flaeche": skill.get_form() == Enums.SkillForm.AOE,
	}
	_treffer_element = -1
	var gespiegelt := false

	var pierce := 0.0
	for mod in skill.get_modifier_blocks():
		if mod.modifier == Enums.SkillModifier.PIERCE_ARMOR:
			pierce = maxf(pierce, mod.magnitude / 100.0)
	var situation := 1.0 if friendly else _situations_faktor(actor, skill, target)
	# Signatur-Boni ADDIEREN sich (Stab +50 %, Erzmagier +50 %, Element-Fokus
	# +100 % = ×3). Multipliziert ergaben sie ×4,5 auf Brand-Stacks, die die
	# Magieresistenz ignorieren — der Magier lief allen davon (Balance-Sim).
	var signatur := 1.0
	if actor.weapon_family() == &"offensivstab":
		signatur += Combatant.STAB_SIGNATUR - 1.0
	if actor.meister(&"offensivstab"):
		signatur += Combatant.STAB_SIGNATUR - 1.0  # Meisterschaft „Erzmagier“
	if skill.hat(Enums.SkillModifier.ELEMENT_FOKUS):
		signatur += 1.0

	for source in skill.get_sources():
		if source.source == Enums.SkillSource.WEAPON:
			# Waffenangriff: physisch, nur gegen Gegner.
			if friendly:
				continue
			var raw := (BASIC_ATTACK_BASE + actor.weapon_damage() \
					+ actor.stat(&"strength") * source.scaling_per_point) \
				* power_mult * source.power_multiplier * situation * actor.training_weapon_mult()
			total_dealt += _waffen_treffer(actor, target, raw, pierce,
				skill.hat(Enums.SkillModifier.KEIN_ERSCHOEPFT))
			# Element-Rider (Loot-Affixe): Zusatz-Elementschaden mit voller Signatur.
			var riders := actor.element_riders()
			for rider_element in riders:
				if not target.is_alive():
					break
				var rider_block := BlockLibrary.element_block(rider_element)
				if rider_block == null:
					continue
				total_dealt += _apply_elemental_hit(actor, target,
					riders[rider_element] * power_mult, rider_block, pierce, signatur)
			# Element-BAUSTEIN am Waffenangriff: halber Zusatztreffer mit Signatur.
			if element_block != null and target.is_alive():
				total_dealt += _apply_elemental_hit(actor, target,
					raw * 0.5, element_block, pierce, signatur)
		elif source.source == Enums.SkillSource.KOERPER:
			# Körper: ohne Gegner-Ziel nur Effekte; sonst stumpfer Körpertreffer
			# aus Max-HP und Rüstung (Rammstoß, Schildschlag).
			if friendly:
				continue
			var raw := (BASIC_ATTACK_BASE + actor.koerper_kraft() * source.scaling_per_point) \
				* power_mult * source.power_multiplier * situation
			_treffer_element = -1
			_fx(&"waffe", actor, target, {"fern": false})
			var koerper_schaden := _deal_damage(actor, target, raw, Enums.DamageAxis.PHYSICAL,
				[Enums.PhysicalSubtype.BLUNT], pierce)
			total_dealt += koerper_schaden
			log_line.emit(Loc.pick("» %d Schaden an %s.", "» %d damage to %s.") % [koerper_schaden, target.display_name])
		else:
			# Zauber: Schaden aus Zauberschaden der Waffe + INT.
			var raw := (actor.spell_damage() + actor.stat(&"intelligence") * source.scaling_per_point) \
				* power_mult * source.power_multiplier * situation * actor.training_spell_mult()
			# Zauberspiegel: gegnerische Zauber prallen auf den Zaubernden zurück.
			var spell_ziel := target
			if not friendly and target.is_player != actor.is_player \
					and target.has_status(Enums.Status.ZAUBERSPIEGEL):
				spell_ziel = actor
				gespiegelt = true
				_fx(&"block", actor, target)
				log_line.emit(Loc.pick("Der Zauberspiegel von %s wirft den Zauber zurück!", "%s's magic mirror reflects the spell!")
					% target.display_name)
			if friendly:
				# Heilig-Zauber auf Verbündete » Heilung (heiliger Schaden wird umgewandelt).
				if element_block != null and element_block.element == Enums.Element.HOLY:
					# Geist-Bonus gedeckelt (wie bei den Prozent-Effekten): der welt-skalierte
					# Geist ließ Heilung sonst doppelt wachsen (Lv 50: Vollheilung je Zauber).
					var heal := raw * geist_prozent_faktor(actor)
					heal *= actor.heil_faktor()
					# Der Vollheil-Plan gilt nur für den Vollheilung-Skill selbst —
					# ein anderer Heilzauber dazwischen heilt seine normale Menge.
					if skill.hat(Enums.SkillModifier.VOLLHEILUNG) and _vollheil_plan.has(target):
						heal = _vollheil_plan[target]
						_vollheil_plan.erase(target)
					_heilen(actor, skill, target, roundi(heal))
				# Ohne Heilig: reiner Support-Zauber, kein Schaden an Verbündeten.
			elif element_block != null:
				var element_schaden := _apply_elemental_hit(actor, spell_ziel, raw, element_block, pierce, signatur)
				if spell_ziel == target:
					total_dealt += element_schaden
			else:
				_fx(&"magie", actor, spell_ziel)
				var dealt := _deal_damage(actor, spell_ziel, raw, Enums.DamageAxis.MAGICAL, [], pierce)
				if spell_ziel == target:
					total_dealt += dealt
				log_line.emit(Loc.pick("» %d Schaden an %s.", "» %d damage to %s.") % [dealt, spell_ziel.display_name])

	for effect in skill.get_effect_blocks():
		if effect.ziel != EffectBlock.Ziel.ZIEL or gespiegelt:
			continue  # Anwender/Party/alle Gegner: einmal pro Skill (_gezielte_effekte)
		if rng.randi_range(1, 100) > effect.chance_percent:
			continue
		_effekt_anwenden(actor, effect, target, total_dealt, _skill_element(skill))
	_kontext = {}
	_skill_summe += total_dealt

	if not target.is_alive():
		log_line.emit(Loc.pick("%s wurde besiegt!", "%s was defeated!") % target.display_name)


const UEBERHEIL_DECKEL_PROZENT := 50.0


## Heilung mit Überheilung (Überschuss wird zu Schild-HP, wenn der Skill sie hat).
func _heilen(actor: Combatant, skill: Skill, target: Combatant, heal: int) -> void:
	# Wandel „Aufschub“: die Heilung kommt als Regeneration statt sofort.
	if Wandel.aufschub(self, actor, skill, target, heal):
		return
	_fx(&"heilung", actor, target)
	var missing := target.max_hp - target.hp
	target.heal(heal)
	log_line.emit(Loc.pick("%s heilt %d HP.", "%s heals %d HP.") % [target.display_name, heal])
	if heal > missing:
		for mod in skill.get_modifier_blocks():
			if mod.modifier != Enums.SkillModifier.OVERHEAL_SHIELD:
				continue
			var overshield := roundi((heal - missing) * mod.magnitude / 100.0)
			# Deckel wie beim Schild-Klotz (höchstens die Hälfte der Max-HP):
			# Spieltest 2026-10-22 — 372 Heilung auf 100 Max-HP gab 272 Schild.
			overshield = mini(overshield, roundi(target.max_hp * UEBERHEIL_DECKEL_PROZENT / 100.0))
			if overshield > 0:
				target.add_status(Enums.Status.SHIELD, 3, overshield)
				_fx(&"status", actor, target, {"status": Enums.Status.SHIELD,
					"schild": int(target.get_status(Enums.Status.SHIELD).get("potency", overshield))})
				log_line.emit(Loc.pick("Überheilung: %s erhält einen Schild (%d HP).",
					"Overheal: %s gains a shield (%d HP).") % [target.display_name, overshield])
			break


## Einen Effekt-Klotz auf ein Ziel anwenden (Chance schon gewürfelt).
## Gift/Brand/Blutung mit Dauer −1 = Stacks aus % des verursachten Schadens.
## Element des Skills als Zahl (−1 = keins) — für die Elementschwäche.
static func _skill_element(skill: Skill) -> int:
	var element := skill.get_element()
	return int(element.element) if element != null else -1


func _effekt_anwenden(actor: Combatant, effect: EffectBlock, target: Combatant, total_dealt: int,
		element := -1) -> void:
	if not target.is_alive() and effect.status != Enums.Status.REVIVE:
		return
	# Skill-Affix „+1 Runde“: verlängert Effekte mit fester Dauer.
	# Mindestens 1 Runde (Preis der Weitergabe: −1 Runde).
	var dauer := maxi(1, effect.duration_turns + _bonus_dauer) if effect.duration_turns > 0 else effect.duration_turns
	match effect.status:
		Enums.Status.LIFESTEAL:
			var healed := roundi(total_dealt * effect.potency / 100.0)
			if healed > 0 and actor.is_alive():
				actor.heal(healed)
				log_line.emit(Loc.pick("%s raubt %d HP.", "%s drains %d HP.") % [actor.display_name, healed])
		Enums.Status.REVIVE:
			pass  # Wird in _skill_wirken auf Gefallene angewendet, nicht auf Zielliste.
		Enums.Status.MANARAUB:
			var mana := roundi(total_dealt * effect.potency / 100.0)
			if mana > 0 and actor.is_alive():
				actor.mp = mini(actor.max_mp, actor.mp + mana)
				log_line.emit(Loc.pick("%s zieht %d MP.", "%s drains %d MP.") % [actor.display_name, mana])
		Enums.Status.LEBENSGABE:
			if target == actor:
				return
			var faktor := vit_prozent_faktor(actor) if _skill_koerper else 1.0
			var menge := mini(roundi(actor.max_hp * effect.potency / 100.0 * faktor), actor.hp - 1)
			if menge <= 0:
				return
			actor.hp -= menge
			target.heal(menge)
			_fx(&"heilung", actor, target)
			log_line.emit(Loc.pick("%s gibt %s %d HP.", "%s gives %s %d HP.") % [actor.display_name, target.display_name, menge])
		Enums.Status.INNERE_RUHE:
			var faktor := vit_prozent_faktor(actor) if _skill_koerper else 1.0
			var heil := maxi(1, roundi(target.max_hp * effect.potency / 100.0 * faktor))
			target.heal(heil)
			for entry in target.statuses.duplicate():
				if entry["status"] in CURABLE_STATUSES:
					target.statuses.erase(entry)
			_fx(&"heilung", actor, target)
			log_line.emit(Loc.pick("%s sammelt sich: +%d HP, Leiden fallen ab.", "%s centers themself: +%d HP, ailments fade.")
				% [target.display_name, heil])
		Enums.Status.DECKUNG:
			if target == actor:
				return
			var alt := target.get_status(Enums.Status.DECKUNG)
			if not alt.is_empty():
				if alt.get("beschuetzer") == actor:
					return  # steht schon seit Rundenbeginn (schutz_vormerken)
				target.statuses.erase(alt)
			target.add_status(Enums.Status.DECKUNG, 99, 0)
			target.get_status(Enums.Status.DECKUNG)["beschuetzer"] = actor
			_fx(&"status", actor, target, {"status": Enums.Status.PROTECT})
			log_line.emit(Loc.pick("%s deckt %s.", "%s covers %s.") % [actor.display_name, target.display_name])
		Enums.Status.EISERNE_ABWEHR:
			var alt := target.get_status(Enums.Status.EISERNE_ABWEHR)
			if not alt.is_empty():
				if int(alt["potency"]) == effect.potency:
					return  # steht schon seit Rundenbeginn (schutz_vormerken)
				target.statuses.erase(alt)
			target.add_status(Enums.Status.EISERNE_ABWEHR, 99, effect.potency)
			_fx(&"status", actor, target, {"status": Enums.Status.EISERNE_ABWEHR})
			log_line.emit(Loc.pick("%s geht in Eiserne Abwehr.", "%s takes up an iron guard.") % target.display_name)
		Enums.Status.ENTZAUBERN:
			var weg := 0
			for entry in target.statuses.duplicate():
				if entry["status"] in HELDEN_BUFFS:
					target.statuses.erase(entry)
					weg += 1
			_fx(&"status", actor, target, {"status": Enums.Status.CLEANSE})
			log_line.emit(Loc.pick("%s wird entzaubert (%d Stärkungen verfliegen).", "%s is dispelled (%d buffs vanish).")
				% [target.display_name, weg])
		Enums.Status.CLEANSE:
			_fx(&"status", actor, target, {"status": Enums.Status.CLEANSE})
			for entry in target.statuses.duplicate():
				if entry["status"] in CURABLE_STATUSES or entry["status"] in REINIGEN_STATUSES:
					target.statuses.erase(entry)
			log_line.emit(Loc.pick("%s wird von allen Leiden gereinigt.", "%s is cleansed of all ailments.") % target.display_name)
		Enums.Status.BLEED, Enums.Status.POISON_DOT, Enums.Status.BURN:
			# Gesteinskörper: Gift und Blutung haften gar nicht erst (sonst stand
			# bis zum Zugbeginn ein wirkungsloser Status an der Leiste).
			if effect.status != Enums.Status.BURN and target.eigenheit == &"gesteinskoerper":
				_eigenheit_melden(target, Loc.pick("Gift und Blutung perlen an %s ab.",
					"Poison and bleeding slide off %s.") % target.display_name, true)
				return
			if dauer >= 0:
				target.add_status(effect.status, dauer, effect.potency)
				return
			# Stacks aus dem Trefferschaden (Blutung, Giftklinge, Brandbolzen).
			if total_dealt > 0:
				var stacks := maxi(1, roundi(total_dealt * effect.potency / 100.0 * (1.0 + _bonus_stacks / 100.0)))
				target.add_status(effect.status, -1, stacks)
				_fx(&"dot", actor, target, {"element": Enums.Element.POISON if effect.status == Enums.Status.POISON_DOT
					else (Enums.Element.FIRE if effect.status == Enums.Status.BURN else -1)})
				log_line.emit(Loc.pick("%s: +%d %s-Stacks.", "%s: +%d %s stacks.")
					% [target.display_name, stacks, status_display_name(effect.status)])
		_:
			if effect.status in KONTROLL_STATUS and not kontrolle_gelingt(target, 100):
				_fx(&"widerstand", actor, target, {"status": effect.status})
				log_line.emit(Loc.pick("%s widersteht!", "%s resists!") % target.display_name)
				return
			if effect.status == Enums.Status.PROTECT:
				# Hält bis Rundenende (runden_schutz_aufheben räumt ihn ab).
				if not target.has_status(Enums.Status.PROTECT):
					target.add_status(Enums.Status.PROTECT, 99, 0)
					_fx(&"status", actor, target, {"status": effect.status})
					log_line.emit(Loc.pick("%s stellt sich schützend vor die Gruppe.", "%s stands guard before the group.")
						% target.display_name)
				return
			if effect.status in Combatant.STUFEN_STATUS:
				var stufe := target.stufen_status_setzen(effect.status, dauer,
					_effekt_potenz(actor, effect, target),
					element if effect.status == Enums.Status.ELEMENT_SCHWAECHE else -1)
				if _weitergabe and effect.status == Enums.Status.SLOW and not target.is_player:
					target.get_status(Enums.Status.SLOW)["weitergabe"] = true  # Wandel „Weitergabe“
				_fx(&"status", actor, target, {"status": effect.status})
				log_line.emit(Loc.pick("%s: %s Stufe %d/%d (%s).", "%s: %s stage %d/%d (%s).")
					% [target.display_name, status_display_name(effect.status), stufe,
					Combatant.STUFEN_MAX, _runden(dauer)])
				return
			target.add_status(effect.status, dauer, _effekt_potenz(actor, effect, target))
			var extra := {"status": effect.status}
			if effect.status == Enums.Status.SHIELD:
				extra["schild"] = int(target.get_status(Enums.Status.SHIELD).get("potency", 0))
			_fx(&"status", actor, target, extra)
			log_line.emit(Loc.pick("%s: %s (%s).", "%s: %s (%s).")
				% [target.display_name, status_display_name(effect.status), _runden(dauer)])


## „1 Runde“ / „3 Runden“ für die Logzeilen.
static func _runden(n: int) -> String:
	return Loc.anzahl(n, "Runde", "Runden", "round", "rounds")


## Anteil der Element-Signatur, der bei Eis/Blitz auf den Direktschaden wirkt.
static func _signatur_schaden(signatur: float) -> float:
	return 1.0 + maxf(0.0, signatur - 1.0) * SIGNATUR_SCHADEN_ANTEIL


## Level, gegen das Rüstung/Resistenz rechnen: Beschwörungen kämpfen auf
## dem Level ihres Beschwörers.
static func angreifer_level(attacker: Combatant) -> int:
	if attacker.is_summon and attacker.summoner != null:
		return attacker.summoner.level
	return attacker.level


## Element-Signaturen (Phase 3): Jedes Element spielt sich eigen.
##   Feuer » Direktschaden + Brand-Stacks (halbieren sich)
##   Gift » kleiner Direktschaden + permanente Stacks
##   Eis » Einfrieren/Verlangsamen · Blitz » Kette + Betäubungs-Chance
##   Heilig » Bonus vs. Untote · Dunkel » Lebensraub + Fluch
##   Wasser » Durchnässt (Vorlage für Blitz/Eis/Erde), löscht halben Brand
##   Erde » rechnet gegen Rüstung (Stumpf) und zertrümmert sie
## Gibt den direkt verursachten Schaden zurück (für Lebensraub-Effekte).
func _apply_elemental_hit(actor: Combatant, target: Combatant, raw: float,
		element_block: ElementBlock, pierce := 0.0, signatur := 1.0) -> int:
	# signatur: Stärke der Element-Signatur (Offensivstab ×1,5, Element-Fokus ×2).
	_treffer_element = element_block.element
	var element_art: StringName = Eigenheiten.ELEMENT_ART.get(element_block.element, &"")
	_eigenheit_konter(actor, target, [element_art] as Array[StringName])
	if element_block.element == Enums.Element.FIRE and target.eigenheit == &"feuerseele":
		var heil := mini(roundi(raw), roundi(target.max_hp * 0.25))
		target.heal(heil)
		_fx(&"heilung", actor, target)
		_eigenheit_melden(target, Loc.pick("%s saugt das Feuer auf und heilt %d HP!",
			"%s absorbs the fire and heals %d HP!") % [target.display_name, heil])
		return 0
	if element_block.element == Enums.Element.POISON and target.eigenheit == &"gesteinskoerper":
		_eigenheit_melden(target, Loc.pick("Gift wirkt nicht auf %s.", "Poison has no effect on %s.")
			% target.display_name)
		return 0
	# Element-Resistenz (Loot-Affixe): prozentuale Minderung VOR der Signatur —
	# senkt bei Brand/Gift auch die aufgebauten Stacks. Durchschlag hebelt sie aus.
	var resist := target.element_resist(element_block.element)
	if resist > 0:
		raw = maxf(1.0, raw * (1.0 - resist / 100.0 * (1.0 - pierce)))
	# Schwäche/Resistenz des Grundtyps (gilt auch für Brand-/Gift-Stacks).
	var faktor := target.element_faktor(element_block.element)
	if not is_equal_approx(faktor, 1.0):
		raw *= faktor
		if faktor > 1.0:
			log_line.emit(Loc.pick("%s ist anfällig für %s — sehr effektiv!", "%s is weak to %s — super effective!")
				% [target.display_name, element_block.display_name])
		else:
			log_line.emit(Loc.pick("%s widersteht %s — halbe Wirkung.", "%s resists %s — half effect.")
				% [target.display_name, element_block.display_name])
		element_reaktion.emit(target, element_block.element, faktor)
	# Elementschutz/-schwäche (Buff-Stufen) — gilt auch für Brand-/Gift-Stacks.
	raw *= target.element_status_faktor(element_block.element)
	_fx(&"element", actor, target, {"element": element_block.element, "faktor": faktor})
	var nass := target.has_status(Enums.Status.DURCHNAESST)
	match element_block.element:
		Enums.Element.FIRE, Enums.Element.POISON:
			# Direktteil magisch durch die Resistenz (Signatur wie bei Eis/Blitz),
			# der Stack-Teil aus der Stack-Zahl — beide aus demselben Rohwert.
			var brennt := element_block.element == Enums.Element.FIRE
			var dealt := _deal_damage(actor, target, element_treffer_roh(raw, element_block, signatur),
				Enums.DamageAxis.MAGICAL, [], pierce)
			if brennt:
				log_line.emit(Loc.pick("» %d Feuerschaden an %s.", "» %d fire damage to %s.") % [dealt, target.display_name])
			else:
				log_line.emit(Loc.pick("» %d Giftschaden an %s.", "» %d poison damage to %s.") % [dealt, target.display_name])
			if target.is_alive():
				_element_stacks(target, Enums.Status.BURN if brennt else Enums.Status.POISON_DOT,
					element_stack_zahl(raw, element_block, signatur, _bonus_stacks, nass))
			return dealt
		Enums.Element.ICE:
			var dealt := _deal_damage(actor, target, raw * EIS_SCHADEN * _signatur_schaden(signatur),
				Enums.DamageAxis.MAGICAL, [], pierce)
			log_line.emit(Loc.pick("» %d Eisschaden an %s.", "» %d ice damage to %s.") % [dealt, target.display_name])
			if target.is_alive():
				if kontrolle_gelingt(target, eis_einfrier_chance(signatur, nass)):
					target.add_status(Enums.Status.FROZEN, 1, 0)
					_fx(&"zustand", actor, target, {"status": Enums.Status.FROZEN})
					log_line.emit(Loc.pick("%s friert ein!", "%s freezes solid!") % target.display_name)
				else:
					target.add_status(Enums.Status.SLOW, 2, 30)
					log_line.emit(Loc.pick("%s ist unterkühlt (verlangsamt).", "%s is chilled (slowed).") % target.display_name)
			return dealt
		Enums.Element.LIGHTNING:
			raw *= BLITZ_SCHADEN * _signatur_schaden(signatur)
			var dealt := _deal_damage(actor, target, raw * nass_faktor(Enums.Element.LIGHTNING, target),
				Enums.DamageAxis.MAGICAL, [], pierce)
			log_line.emit(Loc.pick("» %d Blitzschaden an %s.", "» %d lightning damage to %s.") % [dealt, target.display_name])
			if target.is_alive() and kontrolle_gelingt(target, minf(100.0, LIGHTNING_STUN_CHANCE * signatur)):
				target.add_status(Enums.Status.STUN, 1, 0)
				_fx(&"zustand", actor, target, {"status": Enums.Status.STUN})
				log_line.emit(Loc.pick("%s ist vom Blitz betäubt!", "%s is stunned by the lightning!") % target.display_name)
			# Kette: springt auf ein weiteres lebendes Ziel über (der Überschuss
			# fürs Überschlagen bleibt der des Hauptziels).
			var ueberschuss_haupt := _ueberschuss
			var others: Array[Combatant] = []
			for foe in _treffbare(actor):
				if foe != target:
					others.append(foe)
			if not others.is_empty():
				var jump_target: Combatant = others[rng.randi_range(0, others.size() - 1)]
				var jump_dealt := _deal_damage(actor, jump_target,
					raw * minf(1.0, LIGHTNING_CHAIN_FACTOR * signatur) * nass_faktor(Enums.Element.LIGHTNING, jump_target),
					Enums.DamageAxis.MAGICAL, [], pierce)
				log_line.emit(Loc.pick("Der Blitz springt über: %d Schaden an %s.", "The lightning chains: %d damage to %s.")
					% [jump_dealt, jump_target.display_name])
				if not jump_target.is_alive():
					log_line.emit(Loc.pick("%s wurde besiegt!", "%s was defeated!") % jump_target.display_name)
			_ueberschuss = ueberschuss_haupt
			return dealt
		Enums.Element.HOLY:
			var holy_raw := raw
			if target.is_undead:
				holy_raw *= HOLY_UNDEAD_BONUS
			var dealt := _deal_damage(actor, target, holy_raw, Enums.DamageAxis.MAGICAL, [], pierce)
			if target.is_undead:
				log_line.emit(Loc.pick("» %d heiliger Schaden an %s (sehr effektiv gegen Untote!).", "» %d holy damage to %s (super effective vs undead!).")
					% [dealt, target.display_name])
			else:
				log_line.emit(Loc.pick("» %d heiliger Schaden an %s.", "» %d holy damage to %s.") % [dealt, target.display_name])
			return dealt
		Enums.Element.DARK:
			var dealt := _deal_damage(actor, target, raw, Enums.DamageAxis.MAGICAL, [], pierce)
			log_line.emit(Loc.pick("» %d Dunkelschaden an %s.", "» %d dark damage to %s.") % [dealt, target.display_name])
			var healed := roundi(dealt * DARK_LIFESTEAL * signatur)
			if healed > 0 and actor.is_alive():
				actor.heal(healed)
				log_line.emit(Loc.pick("%s raubt %d HP.", "%s drains %d HP.") % [actor.display_name, healed])
			if target.is_alive():
				var fluch := roundi(CURSE_POTENCY * signatur)
				# Jeder Dunkeltreffer erneuert den Fluch; gemeldet wird nur das Anlegen.
				if not target.has_status(Enums.Status.CURSED):
					_fx(&"zustand", actor, target, {"status": Enums.Status.CURSED})
				target.add_status(Enums.Status.CURSED, CURSE_TURNS, fluch)
				log_line.emit(Loc.pick("%s ist verflucht (+%d%% erlittener Schaden).", "%s is cursed (+%d%% damage taken).")
					% [target.display_name, fluch])
			return dealt
		Enums.Element.WATER:
			var dealt := _deal_damage(actor, target, raw * WASSER_SCHADEN * _signatur_schaden(signatur),
				Enums.DamageAxis.MAGICAL, [], pierce)
			log_line.emit(Loc.pick("» %d Wasserschaden an %s.", "» %d water damage to %s.") % [dealt, target.display_name])
			if target.is_alive():
				var brand := target.get_status(Enums.Status.BURN)
				if not brand.is_empty():
					brand["potency"] = int(brand["potency"] * WASSER_LOESCHT)
					if brand["potency"] < 1:
						target.statuses.erase(brand)
					log_line.emit(Loc.pick("Das Wasser löscht den Brand an %s zur Hälfte (jetzt %d).",
						"The water puts out half the burn on %s (now %d).") % [target.display_name, int(brand["potency"])])
				# Jeder Wassertreffer erneuert die Nässe; gemeldet wird nur das Anlegen.
				if not nass:
					_fx(&"zustand", actor, target, {"status": Enums.Status.DURCHNAESST})
					log_line.emit(Loc.pick("%s ist durchnässt.", "%s is soaked.") % target.display_name)
				target.add_status(Enums.Status.DURCHNAESST, DURCHNAESST_ZUEGE, 0)
			return dealt
		Enums.Element.EARTH:
			# Fels trifft wie ein stumpfer Schlag: gegen Rüstung, nicht gegen
			# Magieresistenz (Regeln siehe ERDE_SCHADEN).
			_erdzauber = true
			var dealt := _deal_damage(actor, target, raw * ERDE_SCHADEN,
				Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.BLUNT], pierce)
			_erdzauber = false
			log_line.emit(Loc.pick("» %d Erdschaden an %s.", "» %d earth damage to %s.") % [dealt, target.display_name])
			if target.is_alive():
				var vorher := target.armor_shred
				target.armor_shred = mini(Combatant.ZERTRUEMMERN_MAX, vorher + erde_zertruemmern(signatur))
				if target.armor_shred > vorher:
					log_line.emit(Loc.pick("Die Rüstung von %s ist zertrümmert (jetzt −%d%%).",
						"%s's armor is shattered (now −%d%%).") % [target.display_name, target.armor_shred])
				if nass:
					target.add_status(Enums.Status.SLOW, SCHLAMM_ZUEGE, SCHLAMM_TEMPO)
					log_line.emit(Loc.pick("%s steckt im Schlamm (verlangsamt).", "%s is stuck in the mud (slowed).")
						% target.display_name)
			return dealt
	# Unbekanntes Element: roher Magieschaden.
	return _deal_damage(actor, target, raw, Enums.DamageAxis.MAGICAL, [], pierce)


## Rohschaden des Direktteils eines Feuer- oder Gifttreffers (vor Resistenz
## und Buffs) — eine Formel für Kampf und Vorschau. raw: Rohwert nach
## Element-Resistenz, Schwäche und Elementschutz. Der Faktor des Klotzes
## (Gift ×0,5) gilt für beide Teile, sonst träfe Gift direkt härter, als
## seine Stacks je wert waren.
static func element_treffer_roh(raw: float, element_block: ElementBlock, signatur: float) -> float:
	var anteil := FEUER_TREFFER_ANTEIL if element_block.element == Enums.Element.FIRE else GIFT_TREFFER_ANTEIL
	return raw * element_block.status_scale * anteil * _signatur_schaden(signatur)


## Stacks, die ein Feuer- oder Gifttreffer legt — eine Formel für Kampf und
## Vorschau. bonus_prozent: Skill-Affix „+% Stacks“, wirkt nur hier.
## durchnaesst: das Ziel ist nass, Feuer legt dann nur halben Brand.
static func element_stack_zahl(raw: float, element_block: ElementBlock, signatur: float,
		bonus_prozent := 0.0, durchnaesst := false) -> int:
	var brennt := element_block.element == Enums.Element.FIRE
	var anteil := FEUER_BRAND_ANTEIL if brennt else GIFT_STACK_ANTEIL
	if brennt and durchnaesst:
		anteil *= NASS_BRAND_FAKTOR
	return maxi(1, roundi(raw * element_block.status_scale * signatur
		* (1.0 + bonus_prozent / 100.0) * anteil))


## Faktor auf den Direktschaden eines Elements gegen ein durchnässtes Ziel
## (nur Blitz) — eine Formel für Kampf und Vorschau.
static func nass_faktor(element: Enums.Element, target: Combatant) -> float:
	if element == Enums.Element.LIGHTNING and target.has_status(Enums.Status.DURCHNAESST):
		return NASS_BLITZ_FAKTOR
	return 1.0


## Einfrier-Chance eines Eistreffers in Prozent (vor dem Boss-Abzug in
## kontrolle_gelingt): auf Durchnässte doppelt.
static func eis_einfrier_chance(signatur: float, durchnaesst: bool) -> float:
	return minf(100.0, ICE_FREEZE_CHANCE * signatur * (NASS_EIS_FAKTOR if durchnaesst else 1.0))


## Prozent Rüstung, die ein Erdtreffer zertrümmert (vor dem gemeinsamen Deckel).
static func erde_zertruemmern(signatur: float) -> int:
	return roundi(ERDE_ZERTRUEMMERN * signatur)


## Legt Brand-/Gift-Stacks eines Elementtreffers auf (sie addieren sich).
func _element_stacks(target: Combatant, status: Enums.Status, stacks: int) -> void:
	target.add_status(status, -1, stacks)
	var total: int = target.get_status(status)["potency"]
	log_line.emit(Loc.pick("%s: +%d %s-Stacks (jetzt %d).", "%s: +%d %s stacks (now %d).")
		% [target.display_name, stacks, status_display_name(status), total])


## Rechnet Rohschaden gegen Mitigation, Buffs/Debuffs und Krit, wendet ihn an.
## Physischer Schaden verteilt sich auf seine Schadensarten (Stich/Schnitt/
## Stumpf) und wird pro Anteil gegen die passende Rüstung gemindert.
## pierce (Durchdringung): ignoriert diesen Anteil der Rüstung/Resistenz.
func _deal_damage(attacker: Combatant, target: Combatant, raw: float,
		axis: Enums.DamageAxis,
		subtypes: Array[Enums.PhysicalSubtype] = [], pierce := 0.0) -> int:
	_direkt_getroffen = true
	# Schwert-Besonderheit Parade (+ Meisterschaft „Klingenmeister“): Nahkampf-
	# treffer abwehren und zurückschlagen.
	var parade := target.parade_chance()
	# Ein Erdzauber rechnet gegen Rüstung, bleibt aber ein Zauber: für Parade,
	# Konter und Gegner-Eigenheiten zählt er nicht als Waffenhieb.
	var treffer_achse := Enums.DamageAxis.MAGICAL if _erdzauber else axis
	if treffer_achse == Enums.DamageAxis.PHYSICAL and not _retaliating and parade > 0 \
			and not attacker.fernkampf() and rng.randi_range(1, 100) <= parade:
		log_line.emit(Loc.pick("%s pariert!", "%s parries!") % target.display_name)
		_fx(&"block", attacker, target)
		_retaliating = true
		var gegen := attacker.take_damage(_stand_schaden(attacker,
			maxi(1, roundi(target.weapon_damage() * Combatant.SCHWERT_RIPOSTE))))
		log_line.emit(Loc.pick("Gegenschlag: %d Schaden an %s.", "Riposte: %d damage to %s.") % [gegen, attacker.display_name])
		_retaliating = false
		_ueberschuss = 0
		return 0
	# Gegenweg zuerst: der Treffer, der eine Eigenheit aufhebt, wirkt schon
	# ohne sie (stumpfer Hieb auf die Katze, Schnitt gegen den Schildwall).
	_eigenheit_konter(attacker, target, _treffer_arten(attacker, treffer_achse, subtypes))
	var eingang := _eigenheit_vorher(attacker, target, treffer_achse)
	if eingang <= 0.0:
		_ueberschuss = 0
		return 0
	raw *= eingang
	if regel != null:
		raw *= regel.schaden_faktor(attacker, target, false)
	var stumpfer_treffer := treffer_achse == Enums.DamageAxis.PHYSICAL \
		and (subtypes.is_empty() or Enums.PhysicalSubtype.BLUNT in subtypes)
	var weaken := attacker.get_status(Enums.Status.WEAKEN)
	if not weaken.is_empty():
		raw *= 1.0 - weaken["potency"] / 100.0
	var atk_up := attacker.get_status(Enums.Status.ATK_UP)
	if not atk_up.is_empty():
		raw *= 1.0 + atk_up["potency"] / 100.0
	var focus := attacker.get_status(Enums.Status.FOCUS)
	if not focus.is_empty():
		raw *= 1.0 + focus["potency"] / 100.0
	# Eingefrorene Ziele zerschmettern bei physischen Treffern: Bonusschaden,
	# aber das Eis (und damit die Handlungsunfähigkeit) bricht sofort.
	if axis == Enums.DamageAxis.PHYSICAL and target.has_status(Enums.Status.FROZEN):
		raw *= ICE_SHATTER_BONUS
		target.statuses.erase(target.get_status(Enums.Status.FROZEN))
		log_line.emit(Loc.pick("Das Eis um %s zerschmettert!", "The ice around %s shatters!") % target.display_name)
	var amount: int
	match axis:
		Enums.DamageAxis.PHYSICAL:
			var parts := subtypes
			if parts.is_empty():
				parts = [Enums.PhysicalSubtype.BLUNT]
			# Golem-Steinpanzer: der erste STUMPFE Treffer sprengt die Panzerung.
			if target.is_boss and target.boss_signature == &"steinpanzer" and not _erdzauber \
					and target.signature_active and Enums.PhysicalSubtype.BLUNT in parts:
				target.signature_active = false
				target.armor = maxi(0, target.armor - EnemyFactory.STONE_ARMOR_BONUS)
				log_line.emit(Loc.pick("Der Steinpanzer von %s zerbirst unter dem stumpfen Schlag!", "%s's stone armor shatters under the blunt blow!")
					% target.display_name)
			var per_part := raw / parts.size()
			var total := 0.0
			for subtype in parts:
				total += per_part * (1.0 - Combatant.minderung(
					target.armor_against(subtype) * (1.0 - pierce), angreifer_level(attacker)))
			amount = roundi(total)
			# Rückmeldung wie bei einer Element-Schwäche: Der ganze Hieb ging
			# durch die Lücke in der Rüstung.
			if attacker.is_player and not target.is_player:
				var luecke := target.ruestungs_luecke(angreifer_level(attacker))
				if not luecke.is_empty() and parts.all(func(art: int) -> bool: return art in luecke):
					_fx(&"luecke", attacker, target)
		Enums.DamageAxis.MAGICAL:
			amount = roundi(raw * (1.0 - Combatant.minderung(
				target.total_magic_resist() * (1.0 - pierce), angreifer_level(attacker))))
			amount = roundi(amount * target.magie_schaden_faktor())  # Magieschild/-bruch
		_:
			amount = roundi(raw)
	# Fluch (Dunkel): das Ziel nimmt prozentual mehr Schaden.
	var curse := target.get_status(Enums.Status.CURSED)
	if not curse.is_empty():
		amount = roundi(amount * (1.0 + curse["potency"] / 100.0))
	# Markiert (Bogen-Zutat): das Ziel nimmt von ALLEN mehr Schaden.
	var marked := target.get_status(Enums.Status.MARKED)
	if not marked.is_empty():
		amount = roundi(amount * (1.0 + marked["potency"] / 100.0))
	# Aus dem Tritt: erst ab der Aktion nach der, die die Eigenheit aufhob.
	var tritt := target.get_status(Enums.Status.AUS_DEM_TRITT)
	if not tritt.is_empty() and int(tritt.get("seit", -1)) != _zug_serial:
		amount = roundi(amount * (1.0 + tritt["potency"] / 100.0))
	var guard := target.get_status(Enums.Status.GUARD)
	if not guard.is_empty():
		amount = roundi(amount * (1.0 - guard["potency"] / 100.0))
	var abwehr := target.get_status(Enums.Status.EISERNE_ABWEHR)
	if not abwehr.is_empty() and axis == Enums.DamageAxis.PHYSICAL:
		amount = roundi(amount * (1.0 - abwehr["potency"] / 100.0))
	# Schild-Eigenheiten: Blocken (Einhand-Schild) / Bollwerk (Turmschild).
	if axis == Enums.DamageAxis.PHYSICAL and target.block_chance() > 0 \
			and rng.randi_range(1, 100) <= target.block_chance():
		amount = roundi(amount * 0.5)
		log_line.emit(Loc.pick("%s blockt mit dem Schild!", "%s blocks with the shield!")
			% target.display_name)
		_fx(&"block", attacker, target)
	if target.wields_tower_shield():
		amount = roundi(amount * 0.85)
	amount = roundi(amount * BossBeute.schadens_faktor(attacker, target))  # Boss-Beute (Helden)
	amount = maxi(1, amount)
	# Treffer-Arten: Krit (×1,5 bzw. Skill-Multiplikator), Schwachstelle (×2),
	# beides zugleich = VOLLTREFFER (×4). Glück wirkt mit abnehmendem Ertrag.
	var krit := crit_enabled and rng.randi_range(1, 100) <= CRIT_BASE_PERCENT \
		+ Combatant.luck_crit_bonus(attacker.stat(&"luck")) \
		+ attacker.training_crit_bonus() + int(_kontext.get("krit_bonus", 0)) \
		+ (BOSS_KRIT_BONUS if _vernichtend(attacker) and not target.is_boss else 0) \
		+ (Eigenheiten.SCHNAPPEN_KRIT if attacker.eigenheit == &"zuschnappen" else 0)
	var schwach_chance: int = attacker.schwachstellen_chance() + int(_kontext.get("schwach", 0))
	var schwach := crit_enabled and schwach_chance > 0 and rng.randi_range(1, 100) <= schwach_chance
	if _kontext.get("aon", false) and not krit:
		log_line.emit(Loc.pick("Alles oder nichts — verfehlt!", "All or nothing — missed!"))
		_ueberschuss = 0
		return 0
	var mult := 1.0
	if krit:
		mult = float(_kontext.get("krit_mult", 0.0))
		if mult <= 0.0:
			mult = 3.0 if _kontext.get("aon", false) else CRIT_MULTIPLIER
			if _vernichtend(attacker) and not attacker.is_player:
				mult = maxf(mult, BOSS_KRIT_MULT)
			if attacker.meister(&"bogen"):
				mult = maxf(mult, Combatant.MEISTER_KRIT)  # Meisterschaft „Adlerauge“
	if schwach:
		mult *= SCHWACHSTELLE_MULT
	if krit and schwach:
		var voll := float(_kontext.get("voll", 0.0))
		mult = maxf(mult, voll if voll > 0.0 else VOLLTREFFER)
		log_line.emit(Loc.pick("VOLLTREFFER!", "FULL HIT!"))
		_fx(&"krit", attacker, target, {"voll": true})
	elif krit:
		if _vernichtend(attacker) and not attacker.is_player:
			log_line.emit(Loc.pick("VERNICHTENDER TREFFER!", "DEVASTATING BLOW!"))
			_fx(&"krit", attacker, target, {"vernichtend": true})
		else:
			log_line.emit(Loc.pick("Kritischer Treffer!", "Critical hit!"))
			_fx(&"krit", attacker, target)
	elif schwach:
		log_line.emit(Loc.pick("Schwachstelle getroffen!", "Weak spot hit!"))
		_fx(&"krit", attacker, target, {"schwach": true})
	amount = roundi(amount * mult)
	treffer_mult = mult
	amount = _schlaechter(attacker, target, amount)
	# Erschütterung (Stumpf): jeder Treffer −5% Rüstung und Betäubungs-Chance.
	var stumpf := treffer_achse == Enums.DamageAxis.PHYSICAL \
		and (attacker.weapon_family() == &"stumpf" or attacker.meister(&"stumpf"))
	if stumpf:
		target.armor_shred = mini(Combatant.ZERTRUEMMERN_MAX, target.armor_shred + STUMPF_ZERTRUEMMERN)
	amount = _stand_schaden(target, amount)
	if target.eigenheit == &"plattenpanzer" and amount > 1 \
			and amount < _platten_schwelle(target):
		amount = 1
		_eigenheit_melden(target, Loc.pick("Der Treffer prallt am Plattenpanzer von %s ab.",
			"The hit glances off %s's plate armor.") % target.display_name, true)
	if target.eigenheit == &"neun_leben" and not target.eigenheit_verbraucht \
			and amount >= target.hp and target.hp > 1:
		target.eigenheit_verbraucht = true
		amount = target.hp - 1
		_eigenheit_melden(target, Loc.pick("%s übersteht den Treffer mit 1 HP!",
			"%s survives the hit with 1 HP!") % target.display_name)
	if Merkmale.frei(target, Merkmale.ZAEH) and amount >= target.hp and target.hp > 1:
		target.merkmal_verbraucht[Merkmale.ZAEH] = true
		amount = target.hp - 1
		log_line.emit(Loc.pick("%s ist zäh und übersteht den Treffer mit 1 HP!",
			"%s is tough and survives the hit with 1 HP!") % target.display_name)
	_ueberschuss = maxi(0, amount - target.hp)
	var dealt_final := target.take_damage(amount)
	if dealt_final > 0:
		_stand_treffer(attacker, target)
	if not target.is_alive():
		_letzter_treffer[target] = {"heilig": _treffer_element == Enums.Element.HOLY,
			"stumpf": stumpfer_treffer}
	# Schadenszahl je Treffer (Kampf-Effekte zeigen sie einzeln + Gesamt).
	_fx(&"zahl", attacker, target, {"wert": dealt_final})
	var zorn := target.get_status(Enums.Status.ZORN)
	if not zorn.is_empty() and dealt_final > 0 and target.is_alive():
		var stufe := target.stufen_status_setzen(Enums.Status.ATK_UP, 3, int(zorn["potency"]))
		log_line.emit(Loc.pick("Zorn: %s wird stärker (Stufe %d).", "Wrath: %s grows stronger (stage %d).")
			% [target.display_name, stufe])
	_eigenheit_nachher(attacker, target, dealt_final, treffer_achse)
	BossBeute.nach_treffer(self, attacker, target, dealt_final)  # Boss-Beute (Helden)
	if regel != null:
		regel.nach_treffer(attacker, target, dealt_final)
	if dealt_final > 0:
		var liste: Array = _getroffen.get(target, [])
		liste.append(attacker)
		_getroffen[target] = liste
	if stumpf and target.is_alive() and not target.has_status(Enums.Status.STUN) \
			and kontrolle_gelingt(target, attacker.betaeubungs_chance()):
		target.add_status(Enums.Status.STUN, 1, 0)
		_fx(&"zustand", attacker, target, {"status": Enums.Status.STUN})
		log_line.emit(Loc.pick("%s ist von der Wucht benommen!", "%s is dazed by the blow!") % target.display_name)
	_gnade_melden(target)
	_retaliate(attacker, target, dealt_final, treffer_achse)
	return dealt_final


func _gnade_melden(ziel: Combatant) -> void:
	if not ziel.mercy_just:
		return
	ziel.mercy_just = false
	log_line.emit(Loc.pick("Gnade! Der Heiligstab hält %s mit 1 HP am Leben.",
		"Mercy! The holy staff keeps %s alive at 1 HP.") % ziel.display_name)


## Konter-Haltung (% Waffenschaden, nur gegen physische Treffer) und
## Vergeltung (% des erlittenen Schadens) — nie kaskadierend.
func _retaliate(attacker: Combatant, target: Combatant, dealt: int,
		axis: Enums.DamageAxis) -> void:
	if _retaliating or is_over or attacker == target:
		return
	if not attacker.is_alive() or not target.is_alive():
		return
	_retaliating = true
	var counter := target.get_status(Enums.Status.COUNTER)
	if not counter.is_empty() and axis == Enums.DamageAxis.PHYSICAL:
		var back := attacker.take_damage(_stand_schaden(attacker, maxi(1,
			roundi(target.weapon_damage() * counter["potency"] / 100.0))))
		log_line.emit(Loc.pick("%s kontert: %d Schaden an %s!",
			"%s counters: %d damage to %s!")
			% [target.display_name, back, attacker.display_name])
	var thorns := target.get_status(Enums.Status.THORNS)
	if not thorns.is_empty():
		var reflected := attacker.take_damage(_stand_schaden(attacker, maxi(1,
			roundi(dealt * thorns["potency"] / 100.0))))
		log_line.emit(Loc.pick("Vergeltung! %s erleidet %d Schaden.",
			"Retribution! %s suffers %d damage.")
			% [attacker.display_name, reflected])
	# Spieltest 2026-10-23: Tod durch Konter/Vergeltung fehlte im Log.
	if not attacker.is_alive():
		log_line.emit(Loc.pick("%s wurde besiegt!", "%s was defeated!") % attacker.display_name)
	_retaliating = false
	# Kein _check_battle_end() hier: der Aufrufer (Angriff, Skill, Entfesseln)
	# prüft nach seiner Trefferzeile — sonst stand „Sieg!“ VOR dem letzten
	# Treffer im Log (Spieltest 2026-10-23).


func _check_battle_end() -> bool:
	if is_over:
		return true
	_eigenheit_tode()
	_update_boss_phases()
	# Beschwörungen zählen nicht: der Kampf endet, wenn alle ECHTEN
	# Kämpfer einer Seite fallen (ein übriger Wolf rettet niemanden).
	if _living_real(enemies).is_empty():
		is_over = true
		if enemies.is_empty():
			# Alle entwischt (z. B. Metallschleim): niemand besiegt, keine XP.
			log_line.emit(Loc.pick("Alle Gegner sind entkommen.", "All enemies escaped."))
		else:
			log_line.emit(Loc.pick("Sieg! Alle Gegner wurden besiegt.", "Victory! All enemies defeated."))
		_kampfende_aufraeumen()
		battle_ended.emit(true)
	elif _living_real(players).is_empty():
		is_over = true
		log_line.emit(Loc.pick("Niederlage … Die Party wurde besiegt.", "Defeat … the party has fallen."))
		_kampfende_aufraeumen()
		battle_ended.emit(false)
	return is_over


## Nach Sieg, Niederlage oder Flucht: Buffs, Schwächen, Vergeltung … enden;
## Brand, Gift und Blutung bleiben an lebenden Helden und ticken beim Laufen
## im Dungeon weiter (Lutz 2026-11-09). Gefallene verlieren alles.
func _kampfende_aufraeumen() -> void:
	for held in players:
		held.wandel_letzter = null  # Abwechslung gilt nur im Kampf
		if held.is_alive():
			for e in held.statuses.duplicate():
				if not e["status"] in Combatant.BLEIBENDE_DOTS:
					held.statuses.erase(e)
		else:
			held.statuses.clear()

## Ein Tick der bleibenden Schadens-Zustände außerhalb des Kampfs (Laufen im
## Dungeon): gleiche Werte wie im Kampf (Brand halbiert sich, Gift/Blutung
## gedeckelt), aber nie tödlich — höchstens bis 1 HP. Gibt den Schaden zurück.
static func feld_tick(held: Combatant) -> int:
	if not held.is_alive():
		return 0
	var gesamt := 0
	for entry in held.statuses.duplicate():
		var schaden := dot_tick(entry, held)
		if schaden < 0:
			continue
		if entry["status"] == Enums.Status.BURN:
			entry["potency"] = int(entry["potency"] / 2.0)
			if entry["potency"] < 1:
				held.statuses.erase(entry)
		schaden = mini(schaden, held.hp - 1)
		if schaden > 0:
			held.hp -= schaden
			gesamt += schaden
	return gesamt


## Lebende Kämpfer ohne Beschwörungen (für Sieg/Niederlage-Prüfung).
func _living_real(list: Array[Combatant]) -> Array[Combatant]:
	var result: Array[Combatant] = []
	for combatant in list:
		if combatant.is_alive() and not combatant.is_summon:
			result.append(combatant)
	return result


## Präzise Wirkungs-Beschreibung eines Status-Effekts mit eingesetzter
## Stärke — exakt das, was der Kampf-Code tut (Werkstatt + Tooltips).
static func status_effect_text(status: Enums.Status, potency: int) -> String:
	var text := _status_wirkung(status, potency)
	if status in Combatant.STUFEN_STATUS:
		text += Loc.pick(" — nochmal wirken: Stufe 2 (doppelt), danach nur Auffrischen",
			" — cast again: stage 2 (double), after that it only refreshes")
	return text


static func _status_wirkung(status: Enums.Status, potency: int) -> String:
	match status:
		Enums.Status.WEAKEN:
			return Loc.pick("Ziel verursacht −%d%% Schaden", "target deals −%d%% damage") % potency
		Enums.Status.SLOW:
			return Loc.pick("Ziel ist −%d%% langsamer (handelt später)", "target is −%d%% slower (acts later)") % potency
		Enums.Status.STUN:
			return Loc.pick("Ziel setzt aus (bricht Boss-Aufladungen)", "target skips its turn (breaks boss charge-ups)")
		Enums.Status.LIFESTEAL:
			return Loc.pick("heilt dich um %d%% des verursachten Schadens", "heals you for %d%% of damage dealt") % potency
		Enums.Status.SHIELD:
			return Loc.pick("Schild absorbiert %d%% der Max-HP des Trägers", "shield absorbs %d%% of the bearer's max HP") % potency
		Enums.Status.REGEN:
			return Loc.pick("heilt %d%% der Max-HP am Zugbeginn (nicht bei Brand oder Gift)",
				"heals %d%% of max HP at turn start (not while burning or poisoned)") % potency
		Enums.Status.DEF_UP:
			return Loc.pick("+%d%% Rüstung (gegen physische Treffer)", "+%d%% armor (vs physical hits)") % potency
		Enums.Status.ATK_UP:
			return Loc.pick("+%d%% verursachter Schaden", "+%d%% damage dealt") % potency
		Enums.Status.MANA_REGEN:
			return Loc.pick("+%d%% der Max-MP am Zugbeginn", "+%d%% of max MP at turn start") % potency
		Enums.Status.PROTECT:
			return Loc.pick("fängt alle Angriffe auf Verbündete ab und bekommt den Schaden selbst (Flächen: jeder Treffer einzeln) — gilt vom Beginn der Einsatzrunde bis zu ihrem Ende",
				"intercepts all attacks on allies and takes the damage itself (AoE: every hit separately) — lasts from the start of the round it is used in until that round ends")
		Enums.Status.CLEANSE:
			return Loc.pick("entfernt sofort alle Leiden vom Ziel (Buffs bleiben)", "instantly removes all ailments from the target (buffs stay)")
		Enums.Status.REVIVE:
			return Loc.pick("belebt Gefallene mit %d%% Max-HP wieder", "revives the fallen with %d%% max HP") % potency
		Enums.Status.BLEED:
			return Loc.pick("Blutung: Stacks = %d%% des Trefferschadens, ticken jede Runde bis zur Kur", "bleed: stacks = %d%% of hit damage, tick every round until cured") % potency
		Enums.Status.COUNTER:
			return Loc.pick("physische Angreifer kassieren %d%% deines Waffenschadens", "physical attackers take %d%% of your weapon damage") % potency
		Enums.Status.THORNS:
			return Loc.pick("reflektiert %d%% des erlittenen Schadens", "reflects %d%% of damage taken") % potency
		Enums.Status.MARKED:
			return Loc.pick("Ziel nimmt +%d%% Schaden aus direkten Treffern, egal von wem (nicht auf Brand-/Gift-Stacks und Schaden über Zeit)",
				"target takes +%d%% damage from direct hits, no matter by whom (not on burn/poison stacks and damage over time)") % potency
		Enums.Status.ARMOR_BREAK:
			return Loc.pick("−%d%% Rüstung des Ziels", "−%d%% of the target's armor") % potency
		Enums.Status.FIRST_STRIKE:
			return Loc.pick("du handelst nächste Runde garantiert zuerst", "you are guaranteed to act first next round")
		Enums.Status.MAGIE_SCHUTZ:
			return Loc.pick("−%d%% erlittener Magieschaden", "−%d%% magic damage taken") % potency
		Enums.Status.ELEMENT_SCHUTZ:
			return Loc.pick("−%d%% erlittener Elementschaden (alle Elemente, auch Brand/Gift)", "−%d%% elemental damage taken (all elements, incl. burn/poison)") % potency
		Enums.Status.MAGIE_BRUCH:
			return Loc.pick("Ziel nimmt +%d%% Magieschaden", "target takes +%d%% magic damage") % potency
		Enums.Status.ENTZAUBERN:
			return Loc.pick("entfernt alle Stärkungen vom Ziel (Anführer-Auren, Schilde, Regeneration …)",
				"removes all buffs from the target (leader auras, shields, regeneration …)")
		Enums.Status.ELEMENT_SCHWAECHE:
			return Loc.pick("Ziel nimmt +%d%% Schaden vom Element des Zaubers (ohne Element: alle, halb so stark)", "target takes +%d%% damage from the spell's element (no element: all, half as strong)") % potency
		Enums.Status.DECKUNG:
			return Loc.pick("du fängst alle Angriffe auf den gewählten Verbündeten ab — gilt vom Beginn der Einsatzrunde bis zu ihrem Ende",
				"you take every attack aimed at the chosen ally — lasts from the start of the round it is used in until that round ends")
		Enums.Status.PROVOKATION:
			return Loc.pick("Gegner richten ihre Einzelangriffe auf dich", "enemies aim their single-target attacks at you")
		Enums.Status.EISERNE_ABWEHR:
			return Loc.pick("−%d%% erlittener physischer Schaden — gilt vom Beginn der Einsatzrunde bis zu ihrem Ende",
				"−%d%% physical damage taken — lasts from the start of the round it is used in until that round ends") % potency
		Enums.Status.ZORN:
			return Loc.pick("jeder erlittene Treffer gibt eine Stufe Stärken (+%d%%)", "every hit taken grants a stage of strengthen (+%d%%)") % potency
		Enums.Status.SCHWEIGEN:
			return Loc.pick("Ziel kann keine Zauber-Skills einsetzen", "target cannot use spell skills")
		Enums.Status.EILE:
			return Loc.pick("+%d%% Tempo (handelt früher)", "+%d%% speed (acts earlier)") % potency
		Enums.Status.ZAUBERSPIEGEL:
			return Loc.pick("gegnerische Zauber prallen auf den Zaubernden zurück", "enemy spells bounce back to the caster")
		Enums.Status.LEBENSGABE:
			return Loc.pick("gibt dem Verbündeten %d%% deiner Max-HP (du behältst mindestens 1 HP)",
				"gives the ally %d%% of your max HP (you keep at least 1 HP)") % potency
		Enums.Status.INNERE_RUHE:
			return Loc.pick("heilt %d%% der Max-HP und entfernt Leiden", "heals %d%% of max HP and removes ailments") % potency
		Enums.Status.MANARAUB:
			return Loc.pick("%d%% des verursachten Schadens kommen als MP zurück", "%d%% of damage dealt returns as MP") % potency
		Enums.Status.DURCHNAESST:
			return durchnaesst_text()
		Enums.Status.AUS_DEM_TRITT:
			return Loc.pick("Ziel nimmt +%d%% Schaden aus direkten Treffern, bis zum Ende der nächsten Runde",
				"target takes +%d%% damage from direct hits until the end of the next round") % potency
	return status_display_name(status)


## Was „Durchnässt“ bewirkt — ein Satz für Statustext, Klotz und Lexikon,
## die Zahlen aus den Konstanten.
static func durchnaesst_text() -> String:
	return Loc.pick("Blitz trifft ×%s, Eis friert mit %s-facher Chance ein, Erde verlangsamt um %d%%, Feuer legt nur %d%% Brand",
		"lightning hits ×%s, ice freezes with %s× the chance, earth slows by %d%%, fire applies only %d%% burn") \
		% [Loc.zahl(NASS_BLITZ_FAKTOR), Loc.zahl(NASS_EIS_FAKTOR, 0), SCHLAMM_TEMPO, roundi(NASS_BRAND_FAKTOR * 100)]


static func status_display_name(status: Enums.Status) -> String:
	match status:
		Enums.Status.STUN: return Loc.pick("Betäubt", "Stunned")
		Enums.Status.BURN: return Loc.pick("Brand", "Burn")
		Enums.Status.POISON_DOT: return Loc.pick("Gift", "Poison")
		Enums.Status.SLOW: return Loc.pick("Verlangsamt", "Slowed")
		Enums.Status.WEAKEN: return Loc.pick("Geschwächt", "Weakened")
		Enums.Status.LIFESTEAL: return Loc.pick("Lebensraub", "Lifesteal")
		Enums.Status.SHIELD: return Loc.pick("Schild", "Shield")
		Enums.Status.REGEN: return Loc.pick("Regeneration", "Regeneration")
		Enums.Status.GUARD: return Loc.pick("Verteidigt", "Guarding")
		Enums.Status.ATK_UP: return Loc.pick("Gestärkt", "Strengthened")
		Enums.Status.DEF_UP: return Loc.pick("Gewappnet", "Braced")
		Enums.Status.MANA_REGEN: return Loc.pick("Mana-Fluss", "Mana flow")
		Enums.Status.PROTECT: return Loc.pick("Beschützer", "Protector")
		Enums.Status.CLEANSE: return Loc.pick("Reinigung", "Cleanse")
		Enums.Status.REVIVE: return Loc.pick("Wiederbelebung", "Revive")
		Enums.Status.FROZEN: return Loc.pick("Eingefroren", "Frozen")
		Enums.Status.CURSED: return Loc.pick("Verflucht", "Cursed")
		Enums.Status.BLEED: return Loc.pick("Blutung", "Bleeding")
		Enums.Status.COUNTER: return Loc.pick("Konter-Haltung", "Counter stance")
		Enums.Status.THORNS: return Loc.pick("Vergeltung", "Retribution")
		Enums.Status.MARKED: return Loc.pick("Markiert", "Marked")
		Enums.Status.ARMOR_BREAK: return Loc.pick("Rüstungsriss", "Armor break")
		Enums.Status.MAGIE_SCHUTZ: return Loc.pick("Magieschild", "Magic barrier")
		Enums.Status.ELEMENT_SCHUTZ: return Loc.pick("Elementschutz", "Element ward")
		Enums.Status.MAGIE_BRUCH: return Loc.pick("Magiebruch", "Magic break")
		Enums.Status.ELEMENT_SCHWAECHE: return Loc.pick("Elementschwäche", "Element weakness")
		Enums.Status.ENTZAUBERN: return Loc.pick("Entzaubern", "Dispel")
		Enums.Status.FIRST_STRIKE: return Loc.pick("Erstschlag", "First strike")
		Enums.Status.FOCUS: return Loc.pick("Konzentriert", "Focused")
		Enums.Status.EXHAUSTED: return Loc.pick("Erschöpft", "Exhausted")
		Enums.Status.DECKUNG: return Loc.pick("Gedeckt", "Covered")
		Enums.Status.PROVOKATION: return Loc.pick("Provoziert", "Provoking")
		Enums.Status.EISERNE_ABWEHR: return Loc.pick("Eiserne Abwehr", "Iron guard")
		Enums.Status.ZORN: return Loc.pick("Zorn", "Wrath")
		Enums.Status.SCHWEIGEN: return Loc.pick("Verstummt", "Silenced")
		Enums.Status.EILE: return Loc.pick("Eile", "Haste")
		Enums.Status.ZAUBERSPIEGEL: return Loc.pick("Zauberspiegel", "Magic mirror")
		Enums.Status.LEBENSGABE: return Loc.pick("Lebensgabe", "Life gift")
		Enums.Status.INNERE_RUHE: return Loc.pick("Innere Ruhe", "Inner calm")
		Enums.Status.MANARAUB: return Loc.pick("Manaraub", "Mana drain")
		Enums.Status.DURCHNAESST: return Loc.pick("Durchnässt", "Soaked")
		Enums.Status.AUS_DEM_TRITT: return Loc.pick("Aus dem Tritt", "Off balance")
	return "?"


## Echo-Zutat: geplante Wiederholungen dieses Kämpfers zünden (halbe Kraft,
## keine MP-Kosten). Totes Ziel » ein lebender Gegner rückt nach.
func _fire_echoes(actor: Combatant) -> void:
	for entry in _pending_echoes.duplicate():
		if entry["actor"] != actor:
			continue
		_pending_echoes.erase(entry)
		if is_over or not actor.is_alive():
			continue
		var target: Combatant = entry["target"]
		if target == null or not target.is_alive() or not _im_kampf(target):
			var pool := _treffbare(actor)
			if pool.is_empty():
				continue
			target = pool[rng.randi_range(0, pool.size() - 1)]
		var skill: Skill = entry["skill"]
		log_line.emit(Loc.pick("Das Echo von %s hallt nach!", "The echo of %s resounds!")
			% skill.display_name)
		var staerke: float = entry["power"]
		_fokus_zuruecksetzen()
		if skill.get_form() != Enums.SkillForm.AOE:
			var wache := _rolle_umlenken(actor, target)
			if wache != target:
				staerke *= GruppenRollen.LEIBWACHE_FAKTOR
				target = wache
		_skill_boni_setzen(actor, skill, false)  # das Echo bekommt keine Wandel
		_schirm_setzen(actor, skill)
		_apply_skill_hit(actor, skill, target, staerke)
		_schirm = null
		_skill_boni_setzen(null, null)
		_check_battle_end()


# --- Gegner-Eigenheiten (Eigenheiten.gd) -------------------------------------------

## einmal: Dauer-Eigenheiten (Rudel, Körperlos …) nur beim ersten Mal ins Log.
func _eigenheit_melden(gegner: Combatant, text: String, einmal := false) -> void:
	if not einmal or not _einmal_gemeldet.has(gegner):
		log_line.emit(text)
	if einmal:
		_einmal_gemeldet[gegner] = true
	eigenheit_ausgeloest.emit(gegner, gegner.eigenheit)


## Treffer-Arten eines Treffers für die Gegenwege (Eigenheiten.KONTER):
## Schadensarten, Fernkampf, Element des laufenden Treffers.
func _treffer_arten(attacker: Combatant, axis: Enums.DamageAxis,
		subtypes: Array[Enums.PhysicalSubtype]) -> Array[StringName]:
	var arten: Array[StringName] = []
	if axis == Enums.DamageAxis.PHYSICAL:
		var teile: Array[Enums.PhysicalSubtype] = [Enums.PhysicalSubtype.BLUNT]
		if not subtypes.is_empty():
			teile = subtypes
		if Enums.PhysicalSubtype.BLUNT in teile:
			arten.append(&"stumpf")
		if Enums.PhysicalSubtype.PIERCE in teile:
			arten.append(&"stich")
		if Enums.PhysicalSubtype.SLASH in teile:
			arten.append(&"schnitt")
		if attacker.fernkampf():
			arten.append(&"fern")
	elif _treffer_element >= 0:
		var art: StringName = Eigenheiten.ELEMENT_ART.get(_treffer_element, &"")
		if art != &"":
			arten.append(art)
	return arten


## Gegenweg: trifft ein Held einen Gegner mit der Treffer-Art aus
## Eigenheiten.KONTER, ist dessen Eigenheit für den Rest des Kampfes
## aufgehoben und der Gegner aus dem Tritt. Ein konzentrierter Treffer hebt bei
## Nicht-Bossen mit jeder Treffer-Art EINE Sache auf: die Gruppen-Rolle, hat das
## Ziel keine, die Eigenheit (dann auch aus dem Tritt); ein Flächentreffer hebt
## nichts auf. Schon verbrauchte Einmal-Eigenheiten bleiben, wie sie sind.
func _eigenheit_konter(attacker: Combatant, target: Combatant, arten: Array[StringName]) -> void:
	if target.is_player or attacker == null or not attacker.is_player:
		return
	# Der konzentrierte Treffer hebt nur beim Hauptziel der Aktion EINE Sache auf: die
	# Gruppen-Rolle, hat es keine, die Eigenheit. Eine Fläche wählt kein Ziel und hebt
	# nichts auf; wer sonst noch getroffen wird (Sprung, Durchschuss, weitere Zufallsziele),
	# behält alles. Die Wucht der Konzentration gilt für jeden Treffer.
	var fokus: bool = attacker.has_status(Enums.Status.FOCUS) and not _kontext.get("flaeche", false)
	if fokus and _fokus_ziel == null:
		_fokus_ziel = target
	fokus = fokus and target == _fokus_ziel and not target.is_boss and not _fokus_getan
	if fokus and target.rolle != &"":
		_fokus_getan = true
		_rolle_brechen(target)
		fokus = false
	if target.eigenheit == &"" or target.eigenheit_verbraucht:
		return
	var art := Eigenheiten.konter_treffer(target.eigenheit, arten)
	if art == &"" and not fokus:
		return
	var alt := target.eigenheit
	target.eigenheit = &""
	target.eigenheit_aufgehoben = alt
	if art == &"":
		_fokus_getan = true
	var womit := Loc.pick("Der konzentrierte Treffer", "The focused hit") if art == &"" \
		else Eigenheiten.treffer_name(art)
	log_line.emit(Loc.pick("%s hebt die Eigenheit „%s“ von %s auf.", "%s cancels the trait “%s” of %s.")
		% [womit, Eigenheiten.name_von(alt), target.display_name])
	# Die Meldung nennt die Eigenheit: damit ist sie auch entdeckt.
	eigenheit_gekontert.emit(target, alt)
	if alt == &"taschendieb" and _diebe.has(target):
		_diebe.erase(target)
		log_line.emit(Loc.pick("%s lässt das Gold fallen — es ist zurück.", "%s drops the gold — it is back.")
			% target.display_name)
	_aus_dem_tritt(attacker, target)


func _fokus_zuruecksetzen() -> void:
	_fokus_ziel = null
	_fokus_getan = false


func _aus_dem_tritt(attacker: Combatant, target: Combatant) -> void:
	if target.is_boss:
		return
	target.add_status(Enums.Status.AUS_DEM_TRITT, 99, TRITT_PROZENT)
	target.get_status(Enums.Status.AUS_DEM_TRITT)["bis"] = round_number + 1
	target.get_status(Enums.Status.AUS_DEM_TRITT)["seit"] = _zug_serial
	_fx(&"zustand", attacker, target, {"status": Enums.Status.AUS_DEM_TRITT})
	log_line.emit(Loc.pick("%s ist aus dem Tritt: +%d %% erlittener Schaden bis zum Ende der nächsten Runde.",
		"%s is off balance: +%d%% damage taken until the end of the next round.")
		% [target.display_name, TRITT_PROZENT])


## Hebt die Gruppen-Rolle auf; der Name verliert den Rollen-Vorsatz (die
## Beute des Trägers bleibt erhöht).
func _rolle_brechen(target: Combatant) -> void:
	if target.rolle == &"":
		return
	var rolle_name := GruppenRollen.name_von(target.rolle)
	log_line.emit(Loc.pick("Der konzentrierte Treffer hebt die Rolle „%s“ von %s auf.",
		"The focused hit cancels the role “%s” of %s.") % [rolle_name, target.display_name])
	target.rolle = &""
	target.display_name = target.display_name.replace(rolle_name + ": ", "")
	_trommel_verstummt()


## Faktor auf den Rohschaden eines Treffers (0 = ausgewichen).
func _eigenheit_vorher(attacker: Combatant, target: Combatant, axis: Enums.DamageAxis) -> float:
	var faktor := 1.0
	var physisch := axis == Enums.DamageAxis.PHYSICAL
	match target.eigenheit:
		&"flatterhaft":
			if physisch and not attacker.fernkampf() and not _kontext.get("flaeche", false) \
					and rng.randi_range(1, 100) <= Eigenheiten.FLATTERHAFT_CHANCE:
				_fx(&"ausweichen", attacker, target)
				_eigenheit_melden(target, Loc.pick("%s flattert dem Hieb davon!", "%s flutters away from the blow!")
					% target.display_name)
				return 0.0
		&"kristallpanzer":
			if axis == Enums.DamageAxis.MAGICAL:
				faktor *= Eigenheiten.KRISTALL_FAKTOR
				_eigenheit_melden(target, Loc.pick("Der Zauber bricht sich am Kristallpanzer von %s.",
					"The spell breaks on %s's crystal shell.") % target.display_name, true)
		&"koerperlos":
			if physisch:
				faktor *= Eigenheiten.KOERPERLOS_FAKTOR
				_eigenheit_melden(target, Loc.pick("Die Waffe gleitet halb durch %s hindurch.",
					"The weapon half passes through %s.") % target.display_name, true)
		&"schildwall":
			if physisch and rng.randi_range(1, 100) <= Eigenheiten.SCHILDWALL_CHANCE:
				faktor *= 0.5
				_fx(&"block", attacker, target)
				_eigenheit_melden(target, Loc.pick("%s fängt den Hieb mit dem Schild ab!",
					"%s catches the blow with the shield!") % target.display_name)
		&"eingegraben":
			if physisch and attacker.fernkampf():
				faktor *= Eigenheiten.EINGRABEN_FAKTOR
				_eigenheit_melden(target, Loc.pick("%s sitzt tief im Boden — der Fernkampf trifft kaum.",
					"%s sits deep in the ground — ranged hits barely land.") % target.display_name, true)
		&"hoellenpakt":
			for verbuendeter in _living(allies_of(target)):
				if verbuendeter.is_summon:
					faktor *= Eigenheiten.HOELLENPAKT_FAKTOR
					_eigenheit_melden(target, Loc.pick("Der Höllenpakt schützt %s.", "The hell pact shields %s.")
						% target.display_name, true)
					break
	# Königliche Hoheit: schützt die ANDEREN Schleime.
	if SLIME_CHAIN.has(target.archetype_id) or target.archetype_id == &"koenigschleim":
		for verbuendeter in _living(allies_of(target)):
			if verbuendeter != target and verbuendeter.eigenheit == &"hoheit":
				faktor *= Eigenheiten.KOENIG_SCHUTZ
				_eigenheit_melden(verbuendeter, Loc.pick("%s schützt seine Untertanen.",
					"%s protects its subjects.") % verbuendeter.display_name, true)
				break
	match attacker.eigenheit:
		&"rudel":
			var andere := 0
			for verbuendeter in _living(allies_of(attacker)):
				if verbuendeter != attacker and verbuendeter.archetype_id == attacker.archetype_id:
					andere += 1
			if andere > 0:
				faktor *= 1.0 + Eigenheiten.RUDEL_BONUS * andere
				_eigenheit_melden(attacker, Loc.pick("Das Rudel treibt %s an (+%d %%).",
					"The pack drives %s on (+%d%%).") % [attacker.display_name, roundi(Eigenheiten.RUDEL_BONUS * andere * 100)], true)
		&"raserei":
			if attacker.hp < attacker.max_hp * Eigenheiten.RASEREI_SCHWELLE:
				faktor *= 1.0 + Eigenheiten.RASEREI_BONUS
				_eigenheit_melden(attacker, Loc.pick("%s rast vor Wut!", "%s is in a frenzy!") % attacker.display_name, true)
		&"nachtjaeger":
			if target.hp < target.max_hp * 0.5:
				faktor *= 1.0 + Eigenheiten.NACHTJAEGER_BONUS
				_eigenheit_melden(attacker, Loc.pick("%s wittert Schwäche!", "%s senses weakness!") % attacker.display_name, true)
		&"sturmangriff":
			if not attacker.eigenheit_verbraucht:
				attacker.eigenheit_verbraucht = true
				faktor *= 2.0
				_eigenheit_melden(attacker, Loc.pick("%s stürmt mit voller Wucht heran!",
					"%s charges in at full force!") % attacker.display_name)
	return faktor * _rolle_parieren(attacker, target, axis) * _boss_besonderheit_vorher(attacker, target)


## Reaktionen nach einem Treffer (Angreifer- und Ziel-Eigenheiten).
func _eigenheit_nachher(attacker: Combatant, target: Combatant, dealt: int, axis: Enums.DamageAxis) -> void:
	if dealt <= 0 or attacker == target:
		return
	match attacker.eigenheit:
		&"netz":
			if target.is_alive():
				target.add_status(Enums.Status.SLOW, Eigenheiten.NETZ_ZUEGE, Eigenheiten.NETZ_TEMPO)
				_eigenheit_melden(attacker, Loc.pick("%s klebt im Netz fest (verlangsamt).",
					"%s is stuck in the web (slowed).") % target.display_name)
		&"seuchenbiss":
			var gebissen: Array = attacker.get_meta(&"seuche_gebissen", [])
			if target.is_alive() and target.is_player and target not in gebissen:
				gebissen.append(target)
				attacker.set_meta(&"seuche_gebissen", gebissen)
				target.add_status(Enums.Status.POISON_DOT, -1, maxi(1, roundi(target.max_hp * Eigenheiten.SEUCHE_PROZENT)))
				_fx(&"dot", attacker, target, {"element": Enums.Element.POISON})
				_eigenheit_melden(attacker, Loc.pick("Der Biss von %s vergiftet %s.", "%s's bite poisons %s.")
					% [attacker.display_name, target.display_name])
		&"bannklaue":
			if target.is_alive():
				for entry in target.statuses:
					if entry["status"] in HELDEN_BUFFS:
						target.statuses.erase(entry)
						_fx(&"status", attacker, target, {"status": Enums.Status.ENTZAUBERN})
						_eigenheit_melden(attacker, Loc.pick("%s reißt %s eine Stärkung herunter.",
							"%s tears a buff off %s.") % [attacker.display_name, target.display_name])
						break
		&"lebensraub":
			if attacker.is_alive() and attacker.hp < attacker.max_hp:
				var geraubt := maxi(1, roundi(dealt * Eigenheiten.LEBENSRAUB_ANTEIL))
				attacker.heal(geraubt)
				_fx(&"heilung", null, attacker)
				_eigenheit_melden(attacker, Loc.pick("%s saugt Leben ab (+%d HP).", "%s drains life (+%d HP).")
					% [attacker.display_name, geraubt])
		&"taschendieb":
			if target.is_player and not _diebe.has(attacker):
				_diebe[attacker] = attacker.level
				_eigenheit_melden(attacker, Loc.pick("%s greift in die Goldbörse!", "%s grabs at the gold pouch!")
					% attacker.display_name)
	_merkmal_nachher(attacker, target, dealt, axis)
	match target.eigenheit:
		&"stachelpanzer":
			if axis == Enums.DamageAxis.PHYSICAL and not attacker.fernkampf() and attacker.is_alive():
				var zurueck := attacker.take_damage(maxi(1, roundi(dealt * Eigenheiten.STACHEL_ANTEIL)))
				_eigenheit_melden(target, Loc.pick("Stacheln! %s erleidet %d Schaden.", "Spikes! %s takes %d damage.")
					% [attacker.display_name, zurueck])
		&"reizbar":
			if axis == Enums.DamageAxis.PHYSICAL and not attacker.fernkampf() and target.is_alive():
				target.stufen_status_setzen(Enums.Status.ATK_UP, 3, Eigenheiten.REIZ_STAERKE)
				_eigenheit_melden(target, Loc.pick("%s wird wütender.", "%s grows angrier.") % target.display_name, true)
		&"glutfell":
			if axis == Enums.DamageAxis.PHYSICAL and not attacker.fernkampf() and attacker.is_alive():
				attacker.add_status(Enums.Status.BURN, -1, maxi(1, roundi(attacker.max_hp * Eigenheiten.GLUT_PROZENT)))
				_fx(&"dot", target, attacker, {"element": Enums.Element.FIRE})
				_eigenheit_melden(target, Loc.pick("Das Glutfell setzt %s in Brand.", "The ember fur sets %s ablaze.")
					% attacker.display_name)
		&"fluchspiegel":
			if axis == Enums.DamageAxis.MAGICAL and attacker.is_alive():
				var zurueck := attacker.take_damage(maxi(1, roundi(dealt * Eigenheiten.SPIEGEL_ANTEIL)))
				_eigenheit_melden(target, Loc.pick("Der Fluchspiegel wirft %d Schaden auf %s zurück.",
					"The curse mirror reflects %d damage to %s.") % [zurueck, attacker.display_name])
		&"teilung":
			if target.is_alive() and not target.eigenheit_verbraucht and _kontext.get("flaeche", false):
				target.eigenheit_verbraucht = true
				var neu := _eigenheit_spawn(target, &"schleim")
				if neu != null:
					_eigenheit_melden(target, Loc.pick("%s spaltet sich — %s entsteht!", "%s splits — %s appears!")
						% [target.display_name, neu.display_name])


## Zielmarke: zu Beginn jeder Phase markiert der Boss den Helden mit den
## meisten HP; der erleidet bis zum Phasenende mehr Schaden vom Boss.
func _boss_zielmarke(boss: Combatant) -> void:
	if boss.boss_besonderheit != BossBesonderheiten.ZIELMARKE \
			or int(boss.get_meta(&"marke_phase", 0)) == boss.boss_phase:
		return
	boss.set_meta(&"marke_phase", boss.boss_phase)
	var ziel: Combatant = null
	for held in _living(opponents_of(boss)):
		if ziel == null or held.hp > ziel.hp:
			ziel = held
	boss.set_meta(&"zielmarke", ziel)
	if ziel != null:
		_fx(&"status", boss, ziel, {"status": Enums.Status.MARKED})
		log_line.emit(Loc.pick("%s hat %s ins Visier genommen!", "%s has set its sights on %s!")
			% [boss.display_name, ziel.display_name])


## Faktor der Boss-Besonderheiten auf einen Treffer: Zielmarke (Boss trifft den
## Gemarkten härter) und Wundfenster (der Boss nimmt mehr Schaden).
func _boss_besonderheit_vorher(attacker: Combatant, target: Combatant) -> float:
	var faktor := 1.0
	if attacker.is_boss and attacker.boss_besonderheit == BossBesonderheiten.ZIELMARKE \
			and attacker.get_meta(&"zielmarke", null) == target:
		faktor *= BossBesonderheiten.MARKE_FAKTOR
	if target.is_boss and bool(target.get_meta(&"wundfenster", false)):
		faktor *= BossBesonderheiten.FENSTER_FAKTOR
	return faktor


## Leibwache: ein Einzeltreffer eines Helden auf einen ihrer Verbündeten trifft
## mit etwas Chance stattdessen die Leibwache, abgefangen nur mit
## LEIBWACHE_FAKTOR. Aufgerufen bei der Zielwahl (Angriff, Einzeltreffer-Skills,
## Echo), nicht für Flächen.
func _rolle_umlenken(attacker: Combatant, target: Combatant) -> Combatant:
	if not attacker.is_player or target == null or target.is_player or not target.is_alive() \
			or target.rolle == GruppenRollen.LEIBWACHE:
		return target
	for wache in _living(enemies):
		if wache.rolle == GruppenRollen.LEIBWACHE \
				and rng.randi_range(1, 100) <= GruppenRollen.LEIBWACHE_CHANCE:
			log_line.emit(Loc.pick("%s fängt den Treffer für %s ab!", "%s takes the hit for %s!")
				% [wache.display_name, target.display_name])
			return wache
	return target


## Der Schirmträger, der diesen Skill eines Helden dämpft (null = keiner):
## solange er lebt, richtet Flächenschaden gegen seine Gruppe nur die Hälfte an.
func flaechen_schirm(actor: Combatant, skill: Skill) -> Combatant:
	if not actor.is_player or skill.get_form() != Enums.SkillForm.AOE:
		return null
	for gegner in _living(enemies):
		if gegner.rolle == GruppenRollen.SCHIRM:
			return gegner
	return null


## Zu Beginn eines Flächen-Skills: dämpft ihn ein Schirmträger? Gilt für alle
## Treffer dieses Skills, auch wenn der Träger dabei fällt.
func _schirm_setzen(actor: Combatant, skill: Skill) -> void:
	_schirm = flaechen_schirm(actor, skill)
	if _schirm != null:
		_fx(&"block", actor, _schirm)
		log_line.emit(Loc.pick("%s hält die Fläche ab: nur halber Schaden.",
			"%s screens the area attack: only half damage.") % _schirm.display_name)


## Parierer: trifft ihn dieselbe Angriffsart (Waffe oder Zauber) zweimal
## hintereinander, richtet der Folgetreffer deutlich weniger an.
func _rolle_parieren(attacker: Combatant, target: Combatant, axis: Enums.DamageAxis) -> float:
	if target.rolle != GruppenRollen.PARIERER or not attacker.is_player or attacker.is_summon:
		return 1.0
	# [Angriffsart, Zug, Faktor]: die Treffer EINER Aktion (Mehrfachhiebe,
	# Element-Zusatz) zählen als ein Angriff, der erste legt die Art fest.
	var zuletzt: Array = target.get_meta(&"pariert", [-1, -1, 1.0])
	if int(zuletzt[1]) == _zug_serial:
		return float(zuletzt[2])
	var faktor := GruppenRollen.PARIER_FAKTOR if int(zuletzt[0]) == int(axis) else 1.0
	target.set_meta(&"pariert", [int(axis), _zug_serial, faktor])
	if faktor < 1.0:
		_fx(&"block", attacker, target)
		log_line.emit((Loc.pick("%s pariert — zweimal hintereinander die Waffe.", "%s parries — a weapon twice in a row.")
			if axis == Enums.DamageAxis.PHYSICAL
			else Loc.pick("%s pariert — zweimal hintereinander Zauber.", "%s parries — a spell twice in a row."))
			% target.display_name)
	return faktor


## Rufer: lebt er ab Runde 2 noch, holt er alle zwei Runden einen weiteren
## seiner Art (halbe Beute und XP), so zäh wie die Gruppe, höchstens
## RUFER_MAX_RUFE-mal (sonst ließen sich XP und Beute endlos holen).
func _rolle_rufen(actor: Combatant) -> void:
	var rufe := int(actor.get_meta(&"rufe", 0))
	if round_number < GruppenRollen.RUFER_AB_RUNDE or rufe >= GruppenRollen.RUFER_MAX_RUFE \
			or round_number < int(actor.get_meta(&"ruf_runde", -99)) + GruppenRollen.RUFER_ABSTAND \
			or actor.get_meta(&"setzt_aus", false) \
			or _living(enemies).size() >= GruppenRollen.RUFER_MAX_GEGNER:
		return
	var neu := _eigenheit_spawn(actor, actor.archetype_id)
	if neu == null:
		return
	actor.set_meta(&"ruf_runde", round_number)
	actor.set_meta(&"rufe", rufe + 1)
	neu.eigenheit_verbraucht = false  # sonst griffe ihr Gegenweg nie
	EnemyFactory._normale_gruppe_daempfen([neu] as Array[Combatant])
	neu.max_hp = maxi(1, roundi(neu.max_hp * EnemyFactory.zaeh_hp(neu.level)))
	neu.hp = neu.max_hp
	log_line.emit(Loc.pick("%s ruft Verstärkung: %s!", "%s calls for help: %s!")
		% [actor.display_name, neu.display_name])


## Trommler: stärkt zu Zugbeginn die ganze Gruppe (Stärken, höchstens Stufe 2),
## solange er lebt. Wer aussetzt, trommelt nicht.
func _rolle_trommeln(actor: Combatant) -> void:
	if actor.get_meta(&"setzt_aus", false) or not actor.is_alive():
		return
	var stufe := 0
	for kamerad in _living(enemies):
		# "trommel" trägt nur eine Stärkung, die allein von der Trommel stammt:
		# Jede andere Quelle nimmt das Merkmal (Combatant), sonst verlöre der
		# Gegner beim Tod des Trommlers auch fremde Stärkungen.
		var vorher := kamerad.get_status(Enums.Status.ATK_UP)
		var eigen: bool = vorher.is_empty() or vorher.get("trommel", false)
		stufe = maxi(stufe, kamerad.stufen_status_setzen(Enums.Status.ATK_UP,
			GruppenRollen.TROMMLER_DAUER, GruppenRollen.TROMMLER_STAERKE))
		if eigen:
			kamerad.get_status(Enums.Status.ATK_UP)["trommel"] = true
	_fx(&"status", actor, actor, {"status": Enums.Status.ATK_UP})
	log_line.emit(Loc.pick("%s trommelt: die Gruppe schlägt härter zu (Stufe %d).",
		"%s drums: the group hits harder (stage %d).") % [actor.display_name, stufe])


## Fällt oder verschwindet der letzte Trommler (oder verliert er die Rolle),
## endet seine Stärkung.
func _trommel_verstummt() -> void:
	for gegner in _living(enemies):
		if gegner.rolle == GruppenRollen.TROMMLER:
			return
	var still := false
	for gegner in _living(enemies):
		var eintrag := gegner.get_status(Enums.Status.ATK_UP)
		if eintrag.get("trommel", false):
			gegner.statuses.erase(eintrag)
			still = true
	if still:
		log_line.emit(Loc.pick("Die Trommel verstummt, die Stärkung endet.",
			"The drum falls silent, the boost ends."))


## Zugbeginn der Rollen: der Rufer ruft, der Trommler stärkt, der Feldscher
## heilt den am schwersten verletzten Verbündeten.
func _rolle_zugbeginn(actor: Combatant) -> void:
	if actor.rolle == GruppenRollen.RUFER:
		_rolle_rufen(actor)
		return
	if actor.rolle == GruppenRollen.TROMMLER:
		_rolle_trommeln(actor)
		return
	if actor.rolle != GruppenRollen.FELDSCHER:
		return
	var ziel: Combatant = null
	var anteil := GruppenRollen.FELDSCHER_SCHWELLE
	for kandidat in _living(enemies):
		var a := float(kandidat.hp) / maxf(1.0, float(kandidat.max_hp))
		if a < anteil:
			anteil = a
			ziel = kandidat
	if ziel == null:
		return
	var plus := maxi(1, roundi(ziel.max_hp * GruppenRollen.FELDSCHER_HEIL))
	ziel.heal(plus)
	_fx(&"heilung", actor, ziel)
	log_line.emit(Loc.pick("%s verarztet %s (+%d HP).", "%s patches up %s (+%d HP).")
		% [actor.display_name, ziel.display_name, plus])


## Elite-Merkmale nach einem Treffer: Blutrünstig legt dem getroffenen Helden
## einen Blutungs-Stapel auf, Reflektierend wirft Zauberschaden zurück.
func _merkmal_nachher(attacker: Combatant, target: Combatant, dealt: int, axis: Enums.DamageAxis) -> void:
	if Merkmale.hat(attacker, Merkmale.BLUTRUENSTIG) and target.is_player and target.is_alive():
		target.add_status(Enums.Status.BLEED, -1, maxi(1, roundi(target.max_hp * Merkmale.BLUT_PROZENT)))
		_fx(&"dot", attacker, target, {"element": -1})
		log_line.emit(Loc.pick("%s reißt %s auf — die Blutung wird stärker.",
			"%s tears %s open — the bleeding worsens.") % [attacker.display_name, target.display_name])
	if Merkmale.hat(target, Merkmale.REFLEKTIEREND) and axis == Enums.DamageAxis.MAGICAL \
			and attacker.is_player and attacker.is_alive():
		var zurueck := attacker.take_damage(maxi(1, roundi(dealt * Merkmale.REFLEXION_ANTEIL)))
		log_line.emit(Loc.pick("%s wirft %d Zauberschaden auf %s zurück.",
			"%s reflects %d spell damage back at %s.") % [target.display_name, zurueck, attacker.display_name])


## Leiden, die die Häutung zusätzlich zu den Schwächungen abstreift.
const HAEUTUNG_LEIDEN: Array[Enums.Status] = [Enums.Status.BURN, Enums.Status.POISON_DOT,
	Enums.Status.BLEED, Enums.Status.FROZEN]


## Zugbeginn eines Gegners: Regeneration, Wurzelwerk, Häutung, Dickfellig.
func _eigenheit_zugbeginn(actor: Combatant, had_dot: bool, had_burn: bool) -> void:
	_rolle_zugbeginn(actor)
	match actor.eigenheit:
		&"regeneration":
			if not had_dot and actor.hp < actor.max_hp:
				var plus := maxi(1, roundi(actor.max_hp * Eigenheiten.REGEN_TROLL))
				actor.heal(plus)
				_fx(&"heilung", null, actor)
				_eigenheit_melden(actor, Loc.pick("%s regeneriert %d HP.", "%s regenerates %d HP.") % [actor.display_name, plus])
		&"wurzelwerk":
			if not had_burn and actor.hp < actor.max_hp:
				var plus := maxi(1, roundi(actor.max_hp * Eigenheiten.REGEN_PILZ))
				actor.heal(plus)
				_fx(&"heilung", null, actor)
				_eigenheit_melden(actor, Loc.pick("%s zieht Kraft aus den Wurzeln (+%d HP).",
					"%s draws strength from its roots (+%d HP).") % [actor.display_name, plus])
		&"haeutung":
			if not actor.eigenheit_verbraucht and actor.hp < actor.max_hp * Eigenheiten.HAEUTUNG_SCHWELLE:
				actor.eigenheit_verbraucht = true
				for entry in actor.statuses.duplicate():
					if entry["status"] in BOSS_DEBUFFS or entry["status"] in HAEUTUNG_LEIDEN:
						actor.statuses.erase(entry)
				var plus := maxi(1, roundi(actor.max_hp * Eigenheiten.HAEUTUNG_HEIL))
				actor.heal(plus)
				_fx(&"heilung", null, actor)
				_eigenheit_melden(actor, Loc.pick("%s häutet sich, streift alle Leiden ab und heilt %d HP.",
					"%s molts, sheds all ailments and heals %d HP.") % [actor.display_name, plus])
		&"dickfellig":
			actor.eigenheit_zaehler += 1
			if actor.eigenheit_zaehler % 2 == 0:
				var weg := false
				for entry in actor.statuses.duplicate():
					if entry["status"] in BOSS_DEBUFFS:
						actor.statuses.erase(entry)
						weg = true
				if weg:
					_eigenheit_melden(actor, Loc.pick("%s schüttelt alle Schwächungen ab.",
						"%s shakes off all debuffs.") % actor.display_name)


## Eigenheiten, die einen ganzen Zug kosten: Totenruf, Flucht des Diebs.
func _eigenheit_zug(actor: Combatant) -> bool:
	if actor.eigenheit == &"taschendieb" and _diebe.has(actor) and rng.randf() < Eigenheiten.DIEB_FLUCHT:
		_eigenheit_melden(actor, Loc.pick("💨 %s flieht mit dem Gold!", "💨 %s runs off with the gold!")
			% actor.display_name)
		enemies.erase(actor)
		_queue.erase(actor)
		combatant_removed.emit(actor)
		_trommel_verstummt()
		_check_battle_end()
		return true
	if actor.eigenheit == &"totenruf" and not actor.eigenheit_verbraucht:
		for verbuendeter in allies_of(actor):
			if verbuendeter.is_alive() or verbuendeter.is_summon or verbuendeter.is_boss or verbuendeter == actor:
				continue
			actor.eigenheit_verbraucht = true
			verbuendeter.hp = maxi(1, roundi(verbuendeter.max_hp * Eigenheiten.TOTENRUF_HP))
			verbuendeter.statuses.clear()
			_tot_gemeldet.erase(verbuendeter)
			_fx(&"beschwoerung", actor, verbuendeter)
			_eigenheit_melden(actor, Loc.pick("%s ruft %s aus dem Tod zurück!", "%s calls %s back from death!")
				% [actor.display_name, verbuendeter.display_name])
			return true
	return false


## Neu gefallene Kämpfer: Wiederkehr, Leichenschmaus, Opfer, Zerfall,
## Sporenwolke, Diebesgold zurück.
func _eigenheit_tode() -> void:
	for c in _tot_gemeldet.keys():
		if c.is_alive():
			_tot_gemeldet.erase(c)
	var alle: Array[Combatant] = []
	alle.append_array(players)
	alle.append_array(enemies)
	for c in alle:
		if c.is_alive() or _tot_gemeldet.has(c):
			continue
		_tot_gemeldet[c] = true
		var vom_wandel := _wandel_opfer.has(c)  # vom Zusatzschaden eines Wandels gefallen
		_wandel_opfer.erase(c)
		if c.eigenheit == &"wiederkehr" and not c.eigenheit_verbraucht:
			var letzter: Dictionary = _letzter_treffer.get(c, {})
			c.eigenheit_verbraucht = true
			if not letzter.get("heilig", false) and not letzter.get("stumpf", false):
				c.hp = maxi(1, roundi(c.max_hp * Eigenheiten.WIEDERKEHR_HP))
				c.statuses.clear()
				_tot_gemeldet.erase(c)
				_fx(&"beschwoerung", null, c)
				_eigenheit_melden(c, Loc.pick("Die Knochen von %s fügen sich wieder zusammen!",
					"%s's bones snap back together!") % c.display_name)
				continue
		for fresser in _living(enemies):
			if fresser.eigenheit == &"leichenschmaus" and fresser.hp < fresser.max_hp:
				var plus := maxi(1, roundi(fresser.max_hp * Eigenheiten.LEICHENSCHMAUS))
				fresser.heal(plus)
				_fx(&"heilung", null, fresser)
				_eigenheit_melden(fresser, Loc.pick("%s labt sich am Gefallenen (+%d HP).",
					"%s feasts on the fallen (+%d HP).") % [fresser.display_name, plus])
		if c.is_boss and c.boss_besonderheit == BossBesonderheiten.LETZTE_KRAFT \
				and not c.merkmal_verbraucht.has(BossBesonderheiten.LETZTE_KRAFT):
			c.merkmal_verbraucht[BossBesonderheiten.LETZTE_KRAFT] = true
			c.hp = maxi(1, roundi(c.max_hp * BossBesonderheiten.KRAFT_HP))
			c.statuses.clear()
			_aufladung_verfaellt(c)
			c.add_status(Enums.Status.ATK_UP, 99, BossBesonderheiten.KRAFT_ANGRIFF)
			_tot_gemeldet.erase(c)
			_fx(&"beschwoerung", null, c)
			log_line.emit(Loc.pick("%s steht mit letzter Kraft wieder auf!", "%s rises again with its last strength!")
				% c.display_name)
			continue
		if regel != null:
			# Auch die Regel kann eine Aufladung beenden (Schlagarm, gefallener Zwilling).
			var ladende := enemies.filter(func(g: Combatant) -> bool: return g.charge_active)
			var zurueck := regel.tod(c)
			for gegner: Combatant in ladende:
				bilanz["verhindert"] += 0 if gegner.charge_active else 1
			if zurueck:
				_tot_gemeldet.erase(c)
				continue
		Wandel.tod(self, c, vom_wandel)  # Weitergabe (Gegner) und Verglühen (Beschwörung), einmal je Tod
		if c.rolle == GruppenRollen.TROMMLER:
			_trommel_verstummt()
		if Merkmale.hat(c, Merkmale.RACHSUECHTIG) and not c.is_player:
			var racheziele := _living(allies_of(c))
			for ziel in racheziele:
				ziel.stufen_status_setzen(Enums.Status.ATK_UP, 3, Merkmale.RACHE_STAERKE)
				_fx(&"status", c, ziel, {"status": Enums.Status.ATK_UP})
			if not racheziele.is_empty():
				log_line.emit(Loc.pick("%s fällt — die Gruppe giert nach Rache und wird stärker!",
					"%s falls — the group thirsts for revenge and grows stronger!") % c.display_name)
		match c.eigenheit:
			&"opfer":
				var andere := _living(allies_of(c))
				if not andere.is_empty():
					var ziel: Combatant = andere[rng.randi_range(0, andere.size() - 1)]
					ziel.stufen_status_setzen(Enums.Status.ATK_UP, 3, Eigenheiten.OPFER_STAERKE)
					_fx(&"status", c, ziel, {"status": Enums.Status.ATK_UP})
					_eigenheit_melden(c, Loc.pick("%s opfert sich — %s wird stärker!", "%s sacrifices itself — %s grows stronger!")
						% [c.display_name, ziel.display_name])
			&"zerfall":
				var neu := _eigenheit_spawn(c, &"schleim")
				if neu != null:
					_eigenheit_melden(c, Loc.pick("%s zerfällt — %s bleibt übrig!", "%s falls apart — %s remains!")
						% [c.display_name, neu.display_name])
			&"sporenwolke":
				for held in _living(players):
					held.add_status(Enums.Status.POISON_DOT, -1, maxi(1, roundi(held.max_hp * Eigenheiten.SPOREN_PROZENT)))
					_fx(&"dot", c, held, {"element": Enums.Element.POISON})
				_eigenheit_melden(c, Loc.pick("%s zerplatzt in einer Sporenwolke — alle Helden sind vergiftet!",
					"%s bursts into a spore cloud — all heroes are poisoned!") % c.display_name)
		if _diebe.has(c):
			_diebe.erase(c)
			log_line.emit(Loc.pick("Das gestohlene Gold ist zurück.", "The stolen gold is back."))


## Ohne den Zäh-Faktor: sonst verdoppelte sich mit dem Leben auch die Grenze.
func _platten_schwelle(target: Combatant) -> float:
	var schwelle := target.max_hp * Eigenheiten.PLATTE_SCHWELLE
	if has_boss() or target.get_meta(&"feste_hp", false):
		return schwelle
	return schwelle / EnemyFactory.zaeh_hp(target.level)


## Neuer Gegner aus einer Eigenheit (Teilung, Zerfall) — halbe Beute/XP,
## teilt sich nicht weiter. null, wenn die Gruppe schon voll ist.
func _eigenheit_spawn(vorlage: Combatant, archetype_id: StringName) -> Combatant:
	if _living(enemies).size() >= Eigenheiten.MAX_GEGNER:
		return null
	var archetype := EnemyLibrary.get_archetype(archetype_id)
	if archetype == null:
		return null
	var neu := EnemyFactory.build(archetype, vorlage.level, rng, [], -1, Enums.Element.NONE, false)
	neu.eigenheit_verbraucht = true
	neu.reinforcement_called = true
	neu.loot_mult *= 0.5
	neu.xp_mult *= 0.5
	if not has_boss():  # sonst träfe die Verstärkung doppelt so hart wie ihre Gruppe
		EnemyFactory.daempfe_schaden(neu, EnemyFactory.zaeh_schaden(vorlage.level))
	enemies.append(neu)
	combatant_added.emit(neu)
	return neu


## Gold, das Diebe am Kampfende noch haben (geflohen oder Party unterlegen).
func gestohlenes_gold(gold: int) -> int:
	var summe := 0
	for dieb in _diebe:
		summe += mini(roundi(gold * Eigenheiten.DIEB_ANTEIL), Eigenheiten.DIEB_MAX_JE_STUFE * int(_diebe[dieb]))
	return mini(summe, gold)
