class_name Wandel
extends RefCounted
## Wandel-Affixe (Lutz 2026-12-21, „Funde, die Skills verändern“): zufällige Affixe
## auf beliebiger Ausrüstung, die die Skills des Trägers auf eine neue Art wirken
## lassen — jeder mit einem festen Preis. Sechs Stück: Weitergabe, Bedachtheit,
## Abwechslung, Aufschub, Verglühen, Streifschuss.
##
## Datenform: Skill-Affixe (Affix.klotz_*) mit einer Wandel-ID („wandel_…“) als
## klotz_wirkung; Katalog in ItemLibrary.WANDEL_AFFIXE. Pool, Konflikt (ein Skill-
## Affix je Bezug), Anzeige und Fund-Marken laufen so wie bei den Skill-Affixen;
## Preis fest (Affix.preis_art/preis_wert), nur der Wirkwert (klotz_wert) rollt.
##
## Regeln (für alle):
## • nur Helden — Gegner, Bosse und Beschwörungen lesen nichts davon
##   (wirksame_ids prüft is_player/is_summon);
## • höchstens ein Wandel je Item (Affix.konflikt), wirksam höchstens MAX_JE_HELD
##   Arten je Held (die ersten nach Platz-Reihenfolge, dieselbe Art zählt einmal);
## • ein Wandel löst keinen Wandel aus (wen Streifschuss oder Verglühen töten, den
##   markiert Battle._wandel_opfer: sein Tod gibt keine Weitergabe weiter);
## • Zusatzschaden nur über take_damage und Battle._stand_schaden (wie der
##   Überschlag): die Standfestigkeit der Bosse bleibt unberührt, keine
##   Treffer-Effekte, keine Eigenheiten;
## • Echo-Wiederholungen bekommen keine Wandel (Battle._skill_boni_setzen mit_wandel);
## • keine Abklingzeiten: Grenzen heißen „einmal je Tod/Aktion/Beschwörung“.
## Die Wirkung steckt in Battle-Haken, die hier nur je eine Funktion rufen.

const WEITERGABE := &"wandel_weitergabe"
const BEDACHT := &"wandel_bedacht"
const ABWECHSLUNG := &"wandel_abwechslung"
const AUFSCHUB := &"wandel_aufschub"
const VERGLUEHT := &"wandel_verglueht"
const STREIFSCHUSS := &"wandel_streifschuss"
const ALLE: Array[StringName] = [WEITERGABE, BEDACHT, ABWECHSLUNG, AUFSCHUB, VERGLUEHT, STREIFSCHUSS]

## So viele verschiedene Wandel-Arten wirken höchstens je Held.
const MAX_JE_HELD := 2

## Zahlen, die nicht im Katalog stehen (Preise und Wirkwerte: ItemLibrary.WANDEL_AFFIXE).
const BEDACHT_FOKUS := 100       ## Konzentration (Prozent) aus Verteidigen
const BEDACHT_FOKUS_ZUEGE := 2   ## bis zum nächsten eigenen Zug (und dem danach, falls nicht genutzt)
const BEDACHT_SCHUTZ := 35       ## Verteidigen mindert dann nur so viel (sonst 50)
const AUFSCHUB_BONUS_MAX := 40   ## Obergrenze der Mehrmenge (Prozent)

## Wirkung » [Wirkung DE, Wirkung EN, Preis DE, Preis EN]. Zahlen je Art:
## wert = Wirkwert nach Qualitätswurf, preis = fester Preis, siehe text().
const TEXTE := {
	WEITERGABE: [
		"Stirbt ein Gegner, den ein Skill mit Verlangsamen verlangsamt hat, geht die Verlangsamung auf einen lebenden Gegner über (keine Bosse).",
		"When an enemy slowed by a skill with Slow dies, the slow passes to a living enemy (no bosses).",
		"Skills mit Verlangsamen wirken %d Runde kürzer.",
		"Skills with Slow last %d round shorter."],
	BEDACHT: [
		"Verteidigen legt zusätzlich %d %% Konzentration für den nächsten eigenen Zug; wie beim Konzentrieren hebt der Treffer außer bei Bossen beim ersten getroffenen Gegner eine Rolle oder Eigenheit auf.",
		"Defending also grants %d%% focus for the next own turn; as with focusing, the hit cancels a role or trait of the first enemy it hits, except against bosses.",
		"Tempo −%d %% bis zum nächsten Zug; Verteidigen mindert nur %d %% statt 50 %%.",
		"Speed −%d%% until the next turn; defending reduces damage by only %d%% instead of 50%%."],
	ABWECHSLUNG: [
		"Ein Skill, der nicht der zuletzt gewirkte ist, kostet %d %% weniger MP.",
		"A skill other than the one cast last costs %d%% less MP.",
		"Derselbe Skill zweimal in Folge kostet %d %% mehr MP.",
		"The same skill twice in a row costs %d%% more MP."],
	AUFSCHUB: [
		"Heilzauber wirken als Regeneration über %d Runden mit %d %% mehr Gesamtmenge statt sofort.",
		"Healing spells work as regeneration over %d rounds with %d%% more total healing instead of at once.",
		"Keine Sofortheilung; Brand und Gift blockieren die Regeneration, eine stärkere laufende bleibt bestehen, Entzaubern und Bannwelle heben sie auf.",
		"No instant healing; burn and poison block the regeneration, a stronger running one stays, dispel and disruptive wave remove it."],
	VERGLUEHT: [
		"Läuft eine Beschwörung ab oder fällt, erleiden alle Gegner einmal %d %% ihres höheren Angriffswerts (Waffe oder Zauber) als Magieschaden, gegen Magieresistenz.",
		"When a summon expires or falls, all enemies take %d%% of its higher attack value (weapon or spell) as magic damage once, against magic resistance.",
		"Die Beschwörung hält 1 Zug weniger und hat %d %% weniger HP.",
		"The summon lasts 1 turn less and has %d%% less HP."],
	STREIFSCHUSS: [
		"Einzelziel-Skills treffen zusätzlich einen zweiten Gegner mit %d %% des Schadens, ohne Effekte.",
		"Single-target skills also hit a second enemy for %d%% of the damage, without effects.",
		"%d %% mehr MP-Kosten für diese Skills.",
		"%d%% more MP cost for these skills."],
}

## Kurzfassung (Werkstatt-Zeile „Item-Boni“, Kampf-Tooltip).
const KURZ := {
	BEDACHT: ["Verteidigen: +%d %% Konzentration, Tempo −%d %%, Haltung nur %d %%", "defending: +%d%% focus, speed −%d%%, stance only %d%%"],
	WEITERGABE: ["Verlangsamung geht beim Tod weiter, 1 Runde kürzer", "slow passes on at death, 1 round shorter"],
	ABWECHSLUNG: ["−%d %% MP bei Wechsel, +%d %% bei Wiederholung", "−%d%% MP on a change, +%d%% on a repeat"],
	AUFSCHUB: ["Heilung als Regeneration, +%d %% Menge, keine Sofortheilung", "healing as regeneration, +%d%% amount, no instant healing"],
	VERGLUEHT: ["Beschwörung verglüht mit %d %% ihres Angriffswerts, −%d %% HP, 1 Zug kürzer", "summon burns out for %d%% of its attack value, −%d%% HP, 1 turn shorter"],
	STREIFSCHUSS: ["zweites Ziel mit %d %%, +%d %% MP", "second target at %d%%, +%d%% MP"],
}


static func ist(id: StringName) -> bool:
	return id in ALLE


# --- Wirksame Wandel eines Helden -----------------------------------------------

## Die Wandel-Affixe, die beim Träger wirken: höchstens MAX_JE_HELD Arten, in der
## Reihenfolge der Plätze (Enums.EquipSlot); jede Art zählt einmal, auch wenn
## zwei Items sie tragen. Eintrag: {"item", "index", "affix", "id", "wert", "preis"}.
## Leer für Gegner, Beschwörungen und Helden ohne Wandel.
static func wirksame(c: Combatant) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if c == null or not c.is_player or c.is_summon or c.equipment.is_empty():
		return result
	var ids: Array[StringName] = []
	var plaetze: Array = c.equipment.keys()
	plaetze.sort()
	for slot in plaetze:
		var item: ItemInstance = c.equipment[slot]
		if item == null:
			continue
		for i in item.affixes.size():
			var affix: Affix = item.affixes[i]
			if not affix.ist_wandel():
				continue
			if not affix.klotz_wirkung in ids:
				if ids.size() >= MAX_JE_HELD:
					continue
				ids.append(affix.klotz_wirkung)
			result.append({"item": item, "index": i, "affix": affix, "id": affix.klotz_wirkung,
				"wert": item.affix_value(i, affix.klotz_wert), "preis": affix.preis_wert})
	return result


## Die wirksamen Arten (höchstens MAX_JE_HELD).
static func wirksame_ids(c: Combatant) -> Array[StringName]:
	var ids: Array[StringName] = []
	if c == null or not c.is_player or c.is_summon or c.equipment.is_empty():
		return ids
	for eintrag in wirksame(c):
		if not eintrag["id"] in ids:
			ids.append(eintrag["id"])
	return ids


## Wirkt diese Art beim Träger? (Ohne Blick auf einen Skill: Bedachtheit.)
static func aktiv(c: Combatant, id: StringName) -> bool:
	return not eintrag(c, id).is_empty()


## Der Eintrag dieser Art mit dem größten Wirkwert, leer = wirkt nicht.
static func eintrag(c: Combatant, id: StringName) -> Dictionary:
	var beste := {}
	for e in wirksame(c):
		if e["id"] == id and (beste.is_empty() or int(e["wert"]) > int(beste["wert"])):
			beste = e
	return beste


## Wie eintrag(), aber nur, wenn der Skill den Bezug des Affixes erfüllt.
static func eintrag_fuer(c: Combatant, id: StringName, skill: Skill) -> Dictionary:
	if skill == null:
		return {}
	var beste := {}
	for e in wirksame(c):
		if e["id"] != id or not skill.passt_bezug((e["affix"] as Affix).klotz_bezug):
			continue
		if beste.is_empty() or int(e["wert"]) > int(beste["wert"]):
			beste = e
	return beste


## Hätte der Held mit seinen jetzigen Skills etwas von diesem Wandel? Bedachtheit
## hängt an keinem Skill; Abwechslung braucht zwei, mit einem bliebe nur der Preis.
static func nutzbar(held: Combatant, affix: Affix) -> bool:
	if affix.klotz_wirkung == BEDACHT:
		return true
	if held == null:
		return false
	var passende := 0
	for skill in held.skills:
		if skill != null and not skill.blocks.is_empty() and skill.passt_bezug(affix.klotz_bezug) \
				and (affix.klotz_wirkung != STREIFSCHUSS or streif_gilt(held, skill)):
			passende += 1
	return passende >= (2 if affix.klotz_wirkung == ABWECHSLUNG else 1)


# --- Kosten (Skill.get_mp_cost) ---------------------------------------------------

## Streifschuss gilt nicht für Waffenangriffe mit der Armbrust (eigener Durchschuss).
static func streif_gilt(c: Combatant, skill: Skill) -> bool:
	return not (skill.has_source(Enums.SkillSource.WEAPON) and c.weapon_family() == &"armbrust")


## Abwechslung, Rabatt in Prozent: nur, wenn in diesem Kampf schon ein ANDERER
## Skill gewirkt wurde. Zählt im MP-Deckel der Skill-Affixe mit.
static func rabatt(user: Combatant, skill: Skill) -> float:
	if user == null or user.wandel_letzter == null or user.wandel_letzter == skill:
		return 0.0
	var e := eintrag_fuer(user, ABWECHSLUNG, skill)
	return float(e["wert"]) if not e.is_empty() else 0.0


## Kostenfaktor aus Preisen: Streifschuss +15 % auf seine Skills, Abwechslung
## +25 % bei demselben Skill zweimal in Folge. 1,0 ohne Wandel.
static func kosten_faktor(user: Combatant, skill: Skill) -> float:
	if user == null or skill == null or not user.is_player or user.equipment.is_empty():
		return 1.0
	var faktor := 1.0
	var streif := eintrag_fuer(user, STREIFSCHUSS, skill)
	if not streif.is_empty() and streif_gilt(user, skill):
		faktor *= 1.0 + float(streif["preis"]) / 100.0
	if user.wandel_letzter != null and user.wandel_letzter == skill:
		var abw := eintrag_fuer(user, ABWECHSLUNG, skill)
		if not abw.is_empty():
			faktor *= 1.0 + float(abw["preis"]) / 100.0
	return faktor


## Co-op: Index des zuletzt gewirkten Skills (Abwechslung) in der Skill-Liste des
## Helden, -1 = keiner. Der Host schickt ihn im Kampfstand; der Gast setzt ihn mit
## gedaechtnis_setzen auf seinen lokalen Helden und rechnet so dieselben Kosten.
static func gedaechtnis_index(c: Combatant) -> int:
	if c == null or c.wandel_letzter == null:
		return -1
	return c.skills.find(c.wandel_letzter)


static func gedaechtnis_setzen(c: Combatant, index: int) -> void:
	if c == null:
		return
	c.wandel_letzter = c.skills[index] if index >= 0 and index < c.skills.size() else null


# --- Haken in Battle --------------------------------------------------------------

## Weitergabe: gilt für diesen Skill (Skill mit Verlangsamen-Klotz, Träger trägt sie)?
static func weitergabe_gilt(c: Combatant, skill: Skill) -> bool:
	return not eintrag_fuer(c, WEITERGABE, skill).is_empty()


## Preis der Weitergabe: so viele Runden kürzer wirken die Effekte des Skills.
static func dauer_abzug(c: Combatant, skill: Skill) -> int:
	var e := eintrag_fuer(c, WEITERGABE, skill)
	return int(e["preis"]) if not e.is_empty() else 0


## Bedachtheit (Battle.defend, nach der schwächeren Haltung): Konzentration für den
## nächsten eigenen Zug und Tempo-Abzug bis zur nächsten Runde. `add_status` nimmt
## das Maximum: die Konzentration steigt aus dieser Quelle nie über +100 %, ein
## bestehendes Konzentrieren (bis +200 %) bleibt unberührt.
static func verteidigen(battle: Battle, actor: Combatant) -> void:
	var e := eintrag(actor, BEDACHT)
	if e.is_empty() or battle == null:
		return
	actor.add_status(Enums.Status.FOCUS, BEDACHT_FOKUS_ZUEGE, BEDACHT_FOKUS)
	actor.add_status(Enums.Status.SLOW, 1, int(e["preis"]))
	battle._fx(&"status", actor, actor, {"status": Enums.Status.FOCUS})
	battle.log_line.emit(Loc.pick("%s denkt beim Verteidigen nach: nächster Angriff +%d%%, Tempo −%d%%.",
		"%s thinks while defending: next attack +%d%%, speed −%d%%.")
		% [actor.display_name, BEDACHT_FOKUS, int(e["preis"])])


## Tod eines Kämpfers (Battle._eigenheit_tode, einmal je Tod): Weitergabe für
## Gegner, Verglühen für Beschwörungen.
static func tod(battle: Battle, c: Combatant, vom_wandel := false) -> void:
	if battle == null or c == null or vom_wandel:
		return
	if c.is_summon:
		verglueht(battle, c)
		return
	if c.is_player:
		return
	var slow := c.get_status(Enums.Status.SLOW)
	if slow.is_empty() or not bool(slow.get("weitergabe", false)):
		return
	var kandidaten: Array[Combatant] = []
	for gegner in battle._living(battle.enemies):
		if gegner != c and not gegner.is_boss and not gegner.ist_bossgegner and not gegner.is_summon \
				and not gegner.has_status(Enums.Status.SLOW):
			kandidaten.append(gegner)
	if kandidaten.is_empty():
		return
	var ziel: Combatant = kandidaten[battle.rng.randi_range(0, kandidaten.size() - 1)]
	# Stufe 1 mit der Grundstärke und der Restdauer (mindestens 1 Runde); die Übergabe
	# trägt keine Markierung, geht also nicht noch einmal weiter.
	var basis := int(slow.get("basis", slow.get("potency", 0)))
	ziel.stufen_status_setzen(Enums.Status.SLOW, maxi(1, int(slow.get("turns", 1))), basis)
	battle._fx(&"status", c, ziel, {"status": Enums.Status.SLOW})
	battle.log_line.emit(Loc.pick("Die Verlangsamung geht von %s auf %s über.",
		"The slow passes from %s to %s.") % [c.display_name, ziel.display_name])


## Aufschub (Battle._heilen): die Heilung wird zu einer Regeneration mit festem
## Betrag je Zug. true = der Wandel hat die Heilung übernommen (keine Sofortheilung).
static func aufschub(battle: Battle, actor: Combatant, skill: Skill, target: Combatant, heal: int) -> bool:
	var e := eintrag_fuer(actor, AUFSCHUB, skill)
	if e.is_empty() or battle == null or target == null or not target.is_alive() or heal <= 0:
		return false
	var runden := maxi(1, int(e["preis"]))
	var bonus := mini(int(e["wert"]), AUFSCHUB_BONUS_MAX)
	var gesamt := float(heal) * (1.0 + bonus / 100.0)
	var pro_zug := maxi(1, roundi(gesamt / runden))
	var gilt := regeneration_legen(target, pro_zug, runden)  # was jetzt wirklich läuft
	battle._fx(&"status", actor, target, {"status": Enums.Status.REGEN})
	if bool(gilt["neu"]):
		battle.log_line.emit(Loc.pick("%s regeneriert über %s: %d HP je Zug.", "%s regenerates over %s: %d HP per turn.")
			% [target.display_name, Loc.anzahl(int(gilt["runden"]), "Runde", "Runden", "round", "rounds"), int(gilt["pro_zug"])])
	else:
		battle.log_line.emit(Loc.pick("%s behält die stärkere Regeneration: %d HP je Zug, noch %s.",
			"%s keeps the stronger regeneration: %d HP per turn, %s left.")
			% [target.display_name, int(gilt["pro_zug"]), Loc.anzahl(int(gilt["runden"]), "Runde", "Runden", "round", "rounds")])
	return true


## Legt eine Regeneration mit festem Betrag je Zug. Sie stapelt nicht: Bei einer
## schon laufenden Regeneration gilt der größere Betrag und die längere Dauer.
## Gibt zurück, was danach läuft: {"pro_zug", "runden", "neu"} (neu = der gelegte
## Betrag gilt; false = die stärkere laufende Regeneration bleibt).
static func regeneration_legen(target: Combatant, pro_zug: int, runden: int) -> Dictionary:
	var prozent := maxi(1, ceili(100.0 * pro_zug / maxf(1.0, target.max_hp)))
	var alt := target.get_status(Enums.Status.REGEN)
	if alt.is_empty():
		target.statuses.append({"status": Enums.Status.REGEN, "turns": runden, "potency": prozent, "fest": pro_zug})
		return {"pro_zug": pro_zug, "runden": runden, "neu": true}
	var alt_zug := int(alt["fest"]) if alt.has("fest") \
		else maxi(1, roundi(target.max_hp * int(alt["potency"]) / 100.0))
	var neu := pro_zug > alt_zug
	if neu:
		alt["potency"] = prozent
		alt["fest"] = pro_zug
	alt["turns"] = maxi(int(alt["turns"]), runden)
	return {"pro_zug": maxi(pro_zug, alt_zug), "runden": int(alt["turns"]), "neu": neu}


## Verglühen, Beschwörung entsteht (Battle._summon): ein Zug kürzer, weniger HP,
## der Wirkwert wird an der Beschwörung gemerkt (sie trägt ihn bis zum Ende).
static func beschwoerung(actor: Combatant, skill: Skill, summon: Combatant) -> void:
	var e := eintrag_fuer(actor, VERGLUEHT, skill)
	if e.is_empty() or summon == null:
		return
	summon.summon_turns_left = maxi(0, summon.summon_turns_left - 1)
	summon.max_hp = maxi(1, roundi(summon.max_hp * (1.0 - float(e["preis"]) / 100.0)))
	summon.hp = summon.max_hp
	summon.set_meta(&"verglueht", int(e["wert"]))


## Verglühen: einmal je Beschwörung bei Ablauf oder Tod (nicht beim Ersetzen
## durch eine neue): alle Gegner erleiden Prozent eines Treffers der Beschwörung
## als Magieschaden gegen die Magieresistenz, ohne Effekte und ohne die
## Standfestigkeit der Bosse zu senken.
static func verglueht(battle: Battle, summon: Combatant) -> void:
	if battle == null or summon == null or not summon.is_summon:
		return
	var wert := int(summon.get_meta(&"verglueht", 0))
	if wert <= 0 or bool(summon.get_meta(&"verglueht_fertig", false)):
		return
	summon.set_meta(&"verglueht_fertig", true)
	var treffer := float(maxi(summon.innate_weapon_damage, summon.innate_spell_damage))
	var level := Battle.angreifer_level(summon)
	battle.log_line.emit(Loc.pick("%s verglüht!", "%s burns out!") % summon.display_name)
	for gegner in battle._living(battle.enemies):
		var roh := treffer * wert / 100.0
		var menge := roundi(roh * (1.0 - Combatant.minderung(gegner.total_magic_resist(), level)))
		menge = roundi(menge * gegner.magie_schaden_faktor())
		var echt := gegner.take_damage(battle._stand_schaden(gegner, maxi(1, menge)))
		battle._fx(&"zahl", summon, gegner, {"wert": echt})
		battle.log_line.emit(Loc.pick("» %d Schaden an %s.", "» %d damage to %s.") % [echt, gegner.display_name])
		if not gegner.is_alive():
			battle._wandel_opfer[gegner] = true  # sein Tod löst keine Weitergabe aus
			battle.log_line.emit(Loc.pick("%s wurde besiegt!", "%s was defeated!") % gegner.display_name)


## Streifschuss (Battle._offensiv_treffer, einmal je Aktion): ein zweiter, zufälliger
## Gegner (nicht das Hauptziel) erleidet Prozent des Schadens, den die Aktion dem
## Hauptziel zugefügt hat — ohne Effekte, ohne Standfestigkeit.
static func streifschuss(battle: Battle, actor: Combatant, skill: Skill, primary: Combatant,
		letzter: Combatant, verursacht: int) -> void:
	if battle == null or actor == null or verursacht <= 0 or not actor.is_alive():
		return
	var e := eintrag_fuer(actor, STREIFSCHUSS, skill)
	if e.is_empty() or not streif_gilt(actor, skill):
		return
	var kandidaten: Array[Combatant] = []
	for gegner in battle._living(battle.opponents_of(actor)):
		if gegner != primary and gegner != letzter:
			kandidaten.append(gegner)
	if kandidaten.is_empty():
		return
	var ziel: Combatant = kandidaten[battle.rng.randi_range(0, kandidaten.size() - 1)]
	var menge := maxi(1, roundi(verursacht * float(e["wert"]) / 100.0))
	var echt := ziel.take_damage(battle._stand_schaden(ziel, menge))
	if skill.has_source(Enums.SkillSource.WEAPON):
		battle._fx(&"waffe", actor, ziel, {"fern": actor.fernkampf()})
	else:
		battle._fx(&"magie", actor, ziel)
	battle._fx(&"zahl", actor, ziel, {"wert": echt})
	battle.log_line.emit(Loc.pick("Streifschuss: %d Schaden an %s.", "Graze: %d damage to %s.")
		% [echt, ziel.display_name])
	if not ziel.is_alive():
		battle._wandel_opfer[ziel] = true  # sein Tod löst keine Weitergabe aus
		battle.log_line.emit(Loc.pick("%s wurde besiegt!", "%s was defeated!") % ziel.display_name)


# --- Texte -------------------------------------------------------------------------

## Wirkung und Preis einer Art als Fließtext („Wirkung. Preis: …“) mit den Zahlen
## dieses Wurfs. wert = Wirkwert nach Qualitätswurf.
static func text_fuer(id: StringName, wert: int, preis: int) -> String:
	if not TEXTE.has(id):
		return ""
	var t: Array = TEXTE[id]
	var wirkung := Loc.pick(t[0], t[1])
	var kosten := Loc.pick(t[2], t[3])
	match id:
		BEDACHT:
			wirkung = wirkung % BEDACHT_FOKUS
			kosten = kosten % [preis, BEDACHT_SCHUTZ]
		AUFSCHUB:
			wirkung = wirkung % [preis, wert]
		WEITERGABE, ABWECHSLUNG, VERGLUEHT, STREIFSCHUSS:
			if "%d" in wirkung:
				wirkung = wirkung % wert
			if "%d" in kosten:
				kosten = kosten % preis
	return "%s %s %s" % [wirkung, Loc.pick("Preis:", "Price:"), kosten]


## Zeile einer Item-Karte (Wirkung und Preis) für das Affix an Stelle i.
static func text(item: ItemInstance, i: int) -> String:
	var affix: Affix = item.affixes[i]
	return text_fuer(affix.klotz_wirkung, item.affix_wert(i), affix.preis_wert)


## Kurzfassung ohne Item-Namen („zweites Ziel mit 30 %, +15 % MP“) für Listen,
## Kurzzeilen und Skill-Tooltips.
static func kurz(id: StringName, wert: int, preis: int) -> String:
	if not KURZ.has(id):
		return ""
	var t: Array = KURZ[id]
	var s := Loc.pick(t[0], t[1])
	match id:
		BEDACHT:
			return s % [BEDACHT_FOKUS, preis, BEDACHT_SCHUTZ]
		ABWECHSLUNG, STREIFSCHUSS, VERGLUEHT:
			return s % [wert, preis]
		AUFSCHUB:
			return s % wert
	return s


## Zeilen für den Tooltip eines Skills im Kampfmenü: die Wandel, die auf ihn wirken.
static func tooltip(held: Combatant, skill: Skill) -> String:
	var zeilen: Array[String] = []
	for e in wirksame(held):
		if skill != null and skill.passt_bezug((e["affix"] as Affix).klotz_bezug) and e["id"] != BEDACHT:
			if e["id"] == STREIFSCHUSS and not streif_gilt(held, skill):
				continue
			zeilen.append("· " + kurz(e["id"], int(e["wert"]), int(e["preis"])))
	if zeilen.is_empty():
		return ""
	return Loc.pick("Wandel:\n", "Transformation:\n") + "\n".join(zeilen)


## Zeile für den Tooltip von „Verteidigen“, wenn die Bedachtheit wirkt (sonst leer).
static func verteidigen_text(held: Combatant) -> String:
	var e := eintrag(held, BEDACHT)
	if e.is_empty():
		return ""
	return text_fuer(BEDACHT, 0, int(e["preis"]))
