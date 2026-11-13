class_name LexiconLibrary
extends RefCounted
## Das Spiel-Lexikon: JEDE Mechanik nachlesbar, ordentlich kategorisiert,
## zweisprachig (DE/EN). Inhalte leben hier als Daten — die Lexikon-Szene
## rendert sie nur. Neue Mechanik eingebaut? Hier den Eintrag ergänzen!
## Der data_selftest gleicht Bosse, Modifikatoren, Gegner-Schichten, Legacy-
## Werte und die Gliederung beider Sprachen mit dem Code ab.


static func categories() -> Array[Dictionary]:
	return [
		{"id": &"kampf", "title": Loc.pick("Kampf", "Combat")},
		{"id": &"gegner", "title": Loc.pick("Gegner & Bosse", "Enemies & Bosses")},
		{"id": &"dungeon", "title": Loc.pick("Dungeons & Karten", "Dungeons & Maps")},
		{"id": &"items", "title": Loc.pick("Items & Loot", "Items & Loot")},
		{"id": &"helden", "title": Loc.pick("Helden & Skills", "Heroes & Skills")},
		{"id": &"hub", "title": Loc.pick("Hub & Wirtschaft", "Hub & Economy")},
		{"id": &"bestiarium", "title": Loc.pick("Bestiarium", "Bestiary")},
		{"id": &"chronik", "title": Loc.pick("Chronik", "Chronicle")},
	]


static func entries(category: StringName) -> Array[Dictionary]:
	if category == &"bestiarium":
		return _bestiary_entries()
	if category == &"chronik":
		return chronik_entries(_game_state())
	var result: Array[Dictionary] = []
	for entry in _ALL:
		if entry["cat"] == category:
			result.append({
				"title": Loc.pick(entry["t_de"], entry["t_en"]),
				"body": _werte_einsetzen(Loc.pick(entry["b_de"], entry["b_en"])),
			})
	return result


## Platzhalter im Fließtext durch den Wert ersetzen, mit dem das Spiel rechnet
## — fest eingetippte Zahlen liefen auseinander (Armbrust: 50 % im Text bei
## gerechneten 70 %).
static func _werte_einsetzen(text: String) -> String:
	return text.replace("{armbrust_durchschlag}",
		str(ItemLibrary.durchschlag_prozent(ItemLibrary.get_base(&"armbrust"))))


static func _game_state() -> Node:
	if Engine.get_main_loop() is SceneTree:
		return (Engine.get_main_loop() as SceneTree).root.get_node_or_null("GameState")
	return null


## Chronik: Zahlen über den ganzen Spielstand (ohne Belohnung). state =
## GameState (null: alles 0). Nur Zahlen, keine Bewertung.
static func chronik_entries(state: Node) -> Array[Dictionary]:
	var wert := func(schluessel: String) -> int:
		return state.chronik_wert(schluessel) if state != null else 0
	var kills := 0
	var hoechstes_level := 0
	var spielzeit := 0.0
	var medaillen := 0
	var entdeckt := 0
	if state != null:
		for id in state.bestiary:
			kills += int(state.bestiary[id])
		for member in state.party + state.reserve:
			if not member.has_meta(&"guest_peer"):
				hoechstes_level = maxi(hoechstes_level, maxi(member.level, member.peak_level))
		spielzeit = state.spielzeit_s
		medaillen = state.medaillen_gesamt
		entdeckt = state.entdeckte_grundtypen()
	var stunden := floori(spielzeit / 3600.0)
	var minuten := floori(fmod(spielzeit, 3600.0) / 60.0)
	return [
		{"title": Loc.pick("Dungeons & Bosse", "Dungeons & bosses"),
		"body": "\n".join([
			Loc.pick("[b]Abgeschlossene Dungeons:[/b] %d", "[b]Dungeons completed:[/b] %d") % wert.call("dungeons"),
			Loc.pick("[b]Besiegte Bosse:[/b] %d", "[b]Bosses defeated:[/b] %d") % wert.call("bosse"),
			Loc.pick("[b]Höchste abgeschlossene Kartenstufe:[/b] %d", "[b]Highest map tier completed:[/b] %d")
				% wert.call("hoechste_stufe")])},
		{"title": Loc.pick("Kämpfe", "Battles"),
		"body": "\n".join([
			Loc.pick("[b]Gewonnene Kämpfe:[/b] %d", "[b]Battles won:[/b] %d") % wert.call("kaempfe"),
			Loc.pick("[b]Besiegte Gegner:[/b] %d", "[b]Enemies defeated:[/b] %d") % kills,
			Loc.pick("[b]Entdeckte Grundtypen:[/b] %d/%d", "[b]Base types discovered:[/b] %d/%d")
				% [entdeckt, BestiariumStufen.grundtypen()],
			Loc.pick("[b]Gefallene Helden:[/b] %d", "[b]Heroes fallen:[/b] %d") % wert.call("helden_gefallen")])},
		{"title": Loc.pick("Helden", "Heroes"),
		"body": "\n".join([
			Loc.pick("[b]Höchstes Level:[/b] %d", "[b]Highest level:[/b] %d") % hoechstes_level,
			Loc.pick("[b]Wiedergeburten:[/b] %d", "[b]Rebirths:[/b] %d") % wert.call("wiedergeburten")])},
		{"title": Loc.pick("Beute & Zeit", "Loot & time"),
		"body": "\n".join([
			Loc.pick("[b]Gold erbeutet:[/b] %d", "[b]Gold looted:[/b] %d") % wert.call("gold"),
			Loc.pick("[b]Mini-Medaillen gesammelt:[/b] %d", "[b]Mini medals collected:[/b] %d") % medaillen,
			Loc.pick("[b]Spielzeit:[/b] %d h %d min", "[b]Playtime:[/b] %d h %d min") % [stunden, minuten]])},
	]


## Bestiarium: dynamisch aus den Kills des Spielstands — besiegte Grundtypen
## zeigen ihre Daten, unbekannte bleiben „???" (Entdecker-Meta).
static func _bestiary_entries() -> Array[Dictionary]:
	var state: Node = null
	if Engine.get_main_loop() is SceneTree:
		state = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("GameState")
	var archetypes := EnemyLibrary.all_archetypes()
	archetypes.sort_custom(func(a: EnemyArchetype, b: EnemyArchetype) -> bool:
		return a.unlock_tier < b.unlock_tier)
	var discovered := 0
	var result: Array[Dictionary] = []
	for archetype in archetypes:
		var kills: int = state.kills_of(archetype.id) if state != null else 0
		if kills > 0:
			discovered += 1
			result.append({
				"title": "%s  (×%d)" % [archetype.display_name, kills],
				"body": _bestiary_body(archetype, kills, state),
			})
		else:
			result.append({
				"title": "???",
				"body": Loc.pick(
					"Noch nicht entdeckt.\nBesiege diesen Gegner, um seinen Eintrag freizuschalten. (Erster Fundort: ab Kartenstufe %d)",
					"Not yet discovered.\nDefeat this enemy to unlock its entry. (First found: from map tier %d)")
					% archetype.unlock_tier,
			})
	result.push_front({
		"title": Loc.pick("Fortschritt: %d/%d entdeckt", "Progress: %d/%d discovered")
			% [discovered, archetypes.size()],
		"body": Loc.pick(
			"Jeder besiegte Grundtyp schaltet seinen Eintrag frei. Regionen, Elemente, Klassen und Raritäten zählen zum selben Grundtyp — die Vielfalt entdeckst du im Kampf.",
			"Every defeated base type unlocks its entry. Regions, elements, classes and rarities count toward the same base type — you discover the variety in battle."),
	})
	return result


static func _bestiary_body(archetype: EnemyArchetype, kills: int, state: Node = null) -> String:
	var biome_names: Array[String] = []
	for biome in archetype.biomes:
		biome_names.append(CardFactory.biome_name(biome))
	var temperament := ""
	match archetype.temperament:
		Enums.Temperament.AGGRESSIVE:
			temperament = Loc.pick("Aggressiv (jagt dich immer)", "Aggressive (always hunts you)")
		Enums.Temperament.TERRITORIAL:
			temperament = Loc.pick("Territorial (verteidigt sein Gebiet)", "Territorial (defends its ground)")
		Enums.Temperament.SKITTISH:
			temperament = Loc.pick("Scheu (hält Abstand, flieht vor Stärkeren)", "Skittish (keeps distance, flees the strong)")
	var lines: Array[String] = [
		Loc.pick("[b]Besiegt:[/b] %d", "[b]Defeated:[/b] %d") % kills,
		Loc.pick("[b]Biome:[/b] %s", "[b]Biomes:[/b] %s")
			% (", ".join(biome_names) if not biome_names.is_empty()
				else Loc.pick("nur besondere Orte", "special places only")),
		Loc.pick("[b]Ab Kartenstufe:[/b] %d", "[b]From map tier:[/b] %d") % archetype.unlock_tier,
		Loc.pick("[b]Verhalten:[/b] %s", "[b]Behavior:[/b] %s") % temperament,
	]
	if archetype.undead:
		lines.append(Loc.pick("[b]Untot[/b] — Heilig trifft ×1,5!", "[b]Undead[/b] — holy hits ×1.5!"))
	lines.append(_element_zeile(archetype, state))
	var eigenheit := Eigenheiten.fuer(archetype.id)
	if eigenheit != &"":
		if state != null and state.kennt_eigenheit(String(archetype.id)):
			lines.append(Loc.pick("[b]Eigenheit — %s:[/b] %s", "[b]Trait — %s:[/b] %s")
				% [Eigenheiten.name_von(eigenheit), Eigenheiten.text_von(eigenheit)])
		else:
			lines.append(Loc.pick("[b]Eigenheit:[/b] ? (unentdeckt)", "[b]Trait:[/b] ? (undiscovered)"))
	if archetype.is_boss_capable:
		lines.append(Loc.pick("[b]Boss-fähig[/b] — kann als Kartenboss auftreten.",
			"[b]Boss-capable[/b] — can appear as a map boss."))
	if archetype.calls_reinforcements:
		lines.append(Loc.pick("Ruft Verstärkung der eigenen Art!", "Calls reinforcements of its kind!"))
	if archetype.variant_group != &"":
		lines.append(Loc.pick("Tritt in mehreren Klassen/Sorten auf.",
			"Appears in multiple classes/kinds."))
	return "\n".join(lines)


## Element-Wissen im Bestiarium: entdeckte Schwächen (▲) und Resistenzen (▼),
## der Rest bleibt ? — man lernt sie nur im Kampf.
static func _element_zeile(archetype: EnemyArchetype, state: Node) -> String:
	if archetype.element_faktoren.is_empty():
		return Loc.pick("[b]Elemente:[/b] keine besonderen Schwächen oder Resistenzen",
			"[b]Elements:[/b] no particular weaknesses or resistances")
	var teile: Array[String] = []
	var offen := 0
	for element in archetype.element_faktoren:
		if state == null or not state.kennt_element(String(archetype.id), int(element)):
			offen += 1
			continue
		var name := BlockLibrary.element_block(int(element)).display_name
		teile.append(("▲ " if archetype.element_faktoren[element] > 1.0 else "▼ ") + name)
	if offen > 0:
		teile.append(Loc.pick("? (%d unentdeckt)", "? (%d undiscovered)") % offen)
	return Loc.pick("[b]Elemente:[/b] %s", "[b]Elements:[/b] %s") % "  ·  ".join(teile)


static func all_entries() -> Array[Dictionary]:
	return _ALL


# Format: cat, t_de/t_en (Titel), b_de/b_en (BBCode-Fließtext).
static var _ALL: Array[Dictionary] = [
	# ============================== KAMPF ==================================
	{"cat": &"kampf", "t_de": "Schadensberechnung", "t_en": "Damage calculation",
	"b_de": "[b]Physisch:[/b] (Waffenschaden + Stärke × Skalierung) − Rüstung. Der Schaden verteilt sich gleichmäßig auf die Schadensarten der Waffe (z.B. Schwert: halb Stich, halb Schnitt), und jede Portion wird einzeln gegen die passende Rüstung gemindert.\n[b]Magisch:[/b] (Zauberkraft + Intelligenz × Skalierung) − Magieresistenz.\nJeder Treffer macht mindestens 1 Schaden.\n[b]Kritische Treffer:[/b] 5% + Glücksbonus (wächst mit Glück, flacht ab, höchstens +45%), Schaden ×1,5.\n[b]Durchdringung[/b] (Armbrust, Durchdringungs-Baustein) ignoriert einen Prozentsatz der Rüstung/Resistenz.\nDie Schadensvorschau bei der Zielwahl nutzt exakt diese Formeln (ohne Krit).",
	"b_en": "[b]Physical:[/b] (weapon damage + strength × scaling) − armor. Damage is split evenly across the weapon's damage types (e.g. sword: half pierce, half slash), and each portion is mitigated by the matching armor separately.\n[b]Magical:[/b] (spell power + intelligence × scaling) − magic resist.\nEvery hit deals at least 1 damage.\n[b]Critical hits:[/b] 5% + luck bonus (grows with luck, levels off, at most +45%), damage ×1.5.\n[b]Piercing[/b] (crossbow, pierce block) ignores a percentage of armor/resist.\nThe damage preview during targeting uses exactly these formulas (without crits)."},

	{"cat": &"kampf", "t_de": "Schadensarten & Rüstungsklassen", "t_en": "Damage types & armor classes",
	"b_de": "Drei physische Schadensarten: [b]Stich, Schnitt, Stumpf[/b]. Die Waffe bestimmt das Profil (Schwert = Stich+Schnitt, Axt = Schnitt, Hammer = Stumpf, Bogen/Dolch = Stich).\nRüstungsklassen wirken unterschiedlich:\n• [b]Leder:[/b] neutral gegen alles\n• [b]Kette:[/b] stark gegen Schnitt (×1,5), schwach gegen Stich/Stumpf (×0,75)\n• [b]Platte:[/b] stark gegen Schnitt (×1,5) und Stich (×1,25), aber Stumpf halbiert den Schutz (×0,5) — [b]Hämmer knacken Platte![/b]\n• [b]Roben:[/b] kaum Rüstung, dafür Zauberkraft.\n[b]Gegner tragen auch Klassen:[/b] [b]Fell[/b] (Wolf, Bär, Troll …: Stich geht durch, ×0,6), [b]Knochen[/b] (Skelette: Stumpf zertrümmert ×0,5, Stich rutscht ab ×1,5), [b]Kette[/b] (Schattenkrieger, Todesmeister …), [b]Platte[/b] (Golem, Spinne, Dämonenkönig …). Die Anzeige unter dem Gegner nennt die Schadensart, die am besten durchgeht (▲).\n[b]Rüstung mindert prozentual:[/b] Minderung = Rüstung ÷ (Rüstung + K), K wächst mit dem Level des Angreifers, höchstens 90 %. Ein schwer gerüsteter Tank mindert auf gleichem Level etwa die Hälfte — nie alles.\n[b]Magieschutz:[/b] Rüstungsteile schützen auch vor Zaubern — Roben am meisten (×4 ihrer Rüstung), Leder ×1,2, Kette ×0,6, Platte am wenigsten (×0,4).\n[b]Erde:[/b] Der Erdzauber ist die Ausnahme unter den Zaubern: Sein Schaden kommt aus der Zauberkraft, rechnet aber gegen die Rüstung als Stumpf. Die Rüstungsklasse zählt wie bei einem Hammer, der Magieschutz gar nicht.",
	"b_en": "Three physical damage types: [b]pierce, slash, blunt[/b]. The weapon sets the profile (sword = pierce+slash, axe = slash, hammer = blunt, bow/dagger = pierce).\nArmor classes react differently:\n• [b]Leather:[/b] neutral against everything\n• [b]Chain:[/b] strong vs slash (×1.5), weak vs pierce/blunt (×0.75)\n• [b]Plate:[/b] strong vs slash (×1.5) and pierce (×1.25), but blunt halves its protection (×0.5) — [b]hammers crack plate![/b]\n• [b]Robes:[/b] barely any armor, but grant spell power.\n[b]Enemies wear classes too:[/b] [b]hide[/b] (wolf, bear, troll …: pierce gets through, ×0.6), [b]bone[/b] (skeletons: blunt shatters ×0.5, pierce glances off ×1.5), [b]chain[/b] (shadow warriors, death masters …), [b]plate[/b] (golem, spider, demon king …). The line under each enemy names the damage type that gets through best (▲).\n[b]Armor reduces by percent:[/b] reduction = armor ÷ (armor + K), K grows with the attacker's level, at most 90%. A heavily armored tank reduces about half at equal level — never everything.\n[b]Magic ward:[/b] armor pieces also protect against spells — robes the most (×4 their armor), leather ×1.2, chain ×0.6, plate the least (×0.4).\n[b]Earth:[/b] the earth spell is the exception among spells: its damage comes from spell power, but it is reduced by armor as blunt. The armor class counts as against a hammer, the magic ward not at all."},

	{"cat": &"kampf", "t_de": "Elemente & ihre Signaturen", "t_en": "Elements & their signatures",
	"b_de": "Jedes Element spielt sich eigen:\n• [b]Feuer:[/b] 70 % der Wirkung treffen sofort als magischer Direktschaden (Magieresistenz mindert ihn), 30 % werden Brand-Stacks. Brand macht am Zugbeginn Schaden in Höhe der Stacks, danach halbieren sie sich.\n• [b]Gift:[/b] halb so stark wie Feuer; 30 % der Wirkung treffen sofort als magischer Direktschaden, 70 % werden Gift-Stacks — sie bleiben PERMANENT bis zur Heilung (Gegengift/Allheilmittel), ein Tick macht höchstens 3 % der Max-HP.\n• [b]Eis:[/b] friert ein (Ziel setzt aus; der nächste physische Treffer zerschmettert das Eis: ×1,5 Schaden) oder verlangsamt.\n• [b]Blitz:[/b] springt auf ein weiteres Ziel über (50% Schaden), Chance auf Betäubung.\n• [b]Heilig:[/b] ×1,5 gegen Untote; auf Verbündete gewirkt wird der Schaden zu HEILUNG.\n• [b]Dunkel:[/b] raubt 30% des Schadens als Leben und verflucht (Ziel erleidet mehr Schaden).\n• [b]Wasser:[/b] magischer Direktschaden ×0,8, das Ziel ist 2 Züge [b]durchnässt[/b]. Auf durchnässte Ziele trifft Blitz ×1,5, Eis friert mit doppelter Chance ein, Erde verlangsamt um 30 % (Schlamm), Feuer legt nur 50 % Brand. Jeder Wassertreffer löscht außerdem 50 % des Brands am Ziel. Trockentuch, Allheilmittel und Reinigen entfernen die Nässe.\n• [b]Erde:[/b] der einzige Zauber, dessen Schaden gegen [b]Rüstung[/b] rechnet statt gegen Magieresistenz, als Schadensart Stumpf (Platte und Knochen ×0,5). Jeder Treffer zertrümmert 10 % der Rüstung des Ziels, zusammen mit Stumpf-Waffen höchstens 50 %; davon profitieren danach Schnitt, Stich und Stumpf. Durchschlag, Wappnen, Rüstungsriss, Schild-Block und Eiserne Abwehr wirken, Magieschild und Magiebruch nicht. Parade, Konter-Haltung und Ausweichen greifen nicht, Zauberspiegel und Schweigen schon: es bleibt ein Zauber.\n[b]Element-Resistenz[/b] (aus Loot-Affixen) mindert den Schaden ihres Elements in Prozent, über die ganze Ausrüstung höchstens 60 % — und reduziert dadurch auch den Stack-Aufbau. Durchdringung hebt sie anteilig auf.",
	"b_en": "Every element plays differently:\n• [b]Fire:[/b] 70% of its effect hits at once as direct magic damage (reduced by magic resistance), 30% become burn stacks. Burn deals damage equal to its stacks at turn start, then they halve.\n• [b]Poison:[/b] half as strong as fire; 30% of its effect hits at once as direct magic damage, 70% become poison stacks — they stay PERMANENT until cured (antidote/panacea), one tick deals at most 3% of max HP.\n• [b]Ice:[/b] freezes (target skips turns; the next physical hit shatters the ice for ×1.5 damage) or slows.\n• [b]Lightning:[/b] chains to another target (50% damage), chance to stun.\n• [b]Holy:[/b] ×1.5 vs undead; cast on allies, the damage becomes HEALING.\n• [b]Dark:[/b] steals 30% of damage dealt as life and curses (target takes increased damage).\n• [b]Water:[/b] direct magic damage ×0.8, the target is [b]soaked[/b] for 2 turns. Against soaked targets lightning hits ×1.5, ice freezes with double the chance, earth slows by 30% (mud), fire applies only 50% burn. Every water hit also puts out 50% of the burn on the target. Drying cloth, panacea and cleanse remove the soaking.\n• [b]Earth:[/b] the only spell whose damage is reduced by [b]armor[/b] instead of magic resistance, as damage type blunt (plate and bone ×0.5). Every hit shatters 10% of the target's armor, at most 50% together with blunt weapons; slash, pierce and blunt all profit afterwards. Armor pierce, brace, armor break, shield block and iron guard apply, magic barrier and magic break do not. Parry, counter stance and dodging do not trigger, magic mirror and silence do: it remains a spell.\n[b]Elemental resistance[/b] (from loot affixes) reduces the damage of its element by a percentage, at most 60% across all equipment — which also reduces stack build-up. Piercing cancels it proportionally."},

	{"cat": &"kampf", "t_de": "Buffs & Debuffs (alle Statuseffekte)", "t_en": "Buffs & debuffs (all status effects)",
	"b_de": "[b]Buffs:[/b]\n• Gestärkt (ATK_UP): +% Schaden\n• Gewappnet (DEF_UP): +% Rüstung\n• Magieschild: −25 % Magieschaden • Elementschutz: −25 % Elementschaden (auch Brand/Gift)\n• Regeneration: heilt % der Max-HP am Zugbeginn\n• Mana-Fluss: % der Max-MP am Zugbeginn\n• Eile: +% Tempo (handelt früher)\n• Schild: absorbiert Schaden in Höhe von % der Max-HP, bis er aufgebraucht ist\n• Verteidigt (GUARD): −50% Schaden bis zum nächsten Zug\n• Beschützer (PROTECT/Schutzwall): fängt alle Angriffe auf Verbündete ab und bekommt den Schaden selbst — auch Flächenangriffe, jeder Treffer einzeln. Wirkt ab Beginn der Runde, in der er eingesetzt wird, bis zu ihrem Ende.\n• Gedeckt (Deckung): der Beschützer fängt alle Angriffe auf EINEN Verbündeten ab • Eiserne Abwehr: −% erlittener physischer Schaden — beide wirken wie der Schutzwall ab Beginn der Runde, in der sie eingesetzt werden, bis zu ihrem Ende.\n• Wiederbelebung: stellt einen Gefallenen wieder her\n[b]Debuffs:[/b]\n• Geschwächt: −% Schaden • Verlangsamt: −Tempo\n• Betäubt/Eingefroren: setzt aus — [b]bricht auch Boss-Aufladungen![/b]\n• Verflucht: +% erlittener Schaden • Brand/Gift/Durchnässt: siehe Elemente\n• Rüstung schwächen/Rüstungsriss: −% Rüstung • Magiebruch: +25 % Magieschaden\n• Elementschwäche: +25 % Schaden vom Element des Zaubers (Eis-Zauber » Eis-Schwäche)\n[b]Stufen (wie DQ9):[/b] Stärken, Wappnen, Magieschild, Elementschutz, Eile, Schwächen, Rüstungsriss, Verlangsamen, Magiebruch und Elementschwäche lassen sich [b]zweimal[/b] stapeln — der zweite Zauber verdoppelt die Wirkung (Anzeige „II“) und frischt die Dauer auf, jeder weitere frischt nur noch auf. Obergrenzen: Stärken, Schwächen, Verlangsamen, Magiebruch und Elementschwäche 60 %, Wappnen 100 %, Rüstungsriss 75 %, Magieschild, Elementschutz und Eile 50 %.\nStatuseffekte ticken am Zugbeginn und laufen (außer Gift) nach ihrer Dauer ab. Kur-Tränke entfernen je ein Leiden, das Allheilmittel alle.",
	"b_en": "[b]Buffs:[/b]\n• Strengthened (ATK_UP): +% damage\n• Braced (DEF_UP): +% armor\n• Magic barrier: −25% magic damage • Element ward: −25% elemental damage (burn/poison too)\n• Regeneration: heals % of max HP at turn start\n• Mana flow: % of max MP at turn start\n• Haste: +% speed (acts earlier)\n• Shield: absorbs damage worth % of max HP until depleted\n• Guarding: −50% damage until your next turn\n• Protector (guardian wall): intercepts all attacks on allies and takes the damage itself — AoE included, every hit separately. Active from the start of the round it is used in until that round ends.\n• Covered (cover): the protector takes every attack aimed at ONE ally • Iron guard: −% physical damage taken — both are active, like the guardian wall, from the start of the round they are used in until that round ends.\n• Revive: restores a fallen ally\n[b]Debuffs:[/b]\n• Weakened: −% damage • Slowed: −speed\n• Stunned/Frozen: skip turn — [b]also breaks boss charge-ups![/b]\n• Cursed: +% damage taken • Burn/Poison/Soaked: see Elements\n• Sap/armor break: −% armor • Magic break: +25% magic damage\n• Element weakness: +25% damage from the spell's element (ice spell » ice weakness)\n[b]Stages (like DQ9):[/b] strengthen, brace, magic barrier, element ward, haste, weaken, armor break, slow, magic break and element weakness can be stacked [b]twice[/b] — the second cast doubles the effect (shown as \"II\") and refreshes the duration, every further cast only refreshes it. Caps: strengthen, weaken, slow, magic break and element weakness 60%, brace 100%, armor break 75%, magic barrier, element ward and haste 50%.\nStatus effects tick at turn start and expire after their duration (except poison). Cure potions remove one ailment each, the panacea removes all."},

	{"cat": &"kampf", "t_de": "Konzentrieren (Fokus)", "t_en": "Focus (psyche up)",
	"b_de": "Die Aktion [b]Konzentrieren[/b] opfert den Zug: dein nächster Angriff macht +50% Schaden. Mehrfach konzentrieren stapelt bis +200% — ein riesiger Burst, aber jeder Aufbau-Zug ist ein Zug ohne Schaden und Heilung.\nDie Konzentration wird beim nächsten Angriff mit direktem Treffer verbraucht. Bei Feuer und Gift verstärkt sie den Direktschaden und wird verbraucht; Brand- und Gift-Stacks verstärkt sie nicht. Heil-/Support-Skills verbrauchen sie nicht.\nPerfektes Timing: Während der Boss seinen Spezialangriff auflädt, lädst du mit — oder du brichst seine Aufladung per Betäubung.",
	"b_en": "The [b]Focus[/b] action sacrifices your turn: your next attack deals +50% damage. Focusing repeatedly stacks up to +200% — a huge burst, but every build-up turn is a turn without damage or healing.\nFocus is consumed by your next attack that deals a direct hit. With fire and poison it boosts the direct damage and is consumed; burn and poison stacks are not boosted. Healing/support skills do not consume it.\nPerfect timing: while the boss charges its special attack, you charge too — or you break its charge with a stun."},

	{"cat": &"kampf", "t_de": "Zugreihenfolge & Tempo", "t_en": "Turn order & speed",
	"b_de": "Pro Runde handeln alle Kämpfer nach ihrer [b]Initiative[/b]: Tempo (= Geschick, Verlangsamung reduziert es) × ein Würfel von 0,85 bis 1,15. Wer deutlich schneller ist, handelt immer zuerst — bei knappem Vorsprung meistens, aber nicht garantiert. Die Leiste oben zeigt schon in der Befehlsphase die gewürfelte Reihenfolge: den aktuellen Kämpfer (gelber Rahmen) und die nächsten Züge — auch über das Rundenende hinaus. Grün = Party, Rot = Gegner. Tooltip zeigt Name und Tempowert.",
	"b_en": "Each round, all combatants act by [b]initiative[/b]: speed (= agility; slow reduces it) × a roll from 0.85 to 1.15. Whoever is clearly faster always goes first — with a narrow lead usually, but not guaranteed. The bar at the top already shows the rolled order during the command phase: the current combatant (yellow frame) and the upcoming turns — even beyond the end of the round. Green = party, red = enemies. The tooltip shows name and speed."},

	{"cat": &"kampf", "t_de": "Beschwörungen", "t_en": "Summons",
	"b_de": "Der Beschwörungs-Baustein erschafft einen temporären Verbündeten:\n• Zauber + Beschwörung » Wolf (physischer Angreifer)\n• Zauber + Element + Beschwörung » Elementar, der mit genau diesem Element zaubert\n• Effekt-Bausteine wirken auf die Kreatur (z.B. + Wappnen = zäher Wolf)\nWerte: HP = 15 × 1,03^(Level − 1) + Geist × 5 (Level und Geist des Beschwörers), Schaden = 60% deiner Zauberkraft. Hält 4 eigene Züge, handelt sofort, nur EINE pro Beschwörer. Beschwörungen zählen nicht für Sieg/Niederlage und geben weder XP noch Beute.",
	"b_en": "The summon block creates a temporary ally:\n• Spell + summon » wolf (physical attacker)\n• Spell + element + summon » an elemental casting exactly that element\n• Effect blocks apply to the creature (e.g. + harden = tougher wolf)\nStats: HP = 15 × 1.03^(level − 1) + spirit × 5 (the summoner's level and spirit), damage = 60% of your spell power. Lasts 4 of its own turns, acts immediately, only ONE per summoner. Summons don't count for victory/defeat and grant no XP or loot."},

	# ============================== GEGNER =================================
	{"cat": &"kampf", "t_de": "Schwächen & Resistenzen", "t_en": "Weaknesses & resistances",
	"b_de": "Jeder Grundtyp reagiert anders auf Elemente: [b]schwach[/b] = ×1,5 Schaden (\"sehr effektiv!\"), [b]resistent[/b] = ×0,5 (\"halbe Wirkung\"). Das gilt für jeden Elementtreffer — Zauber, Element an der Waffe, Waffen-Affixe, auch für Brand- und Gift-Stacks.\nDu [b]entdeckst[/b] sie im Kampf: Sobald ein Element eine Schwäche oder Resistenz trifft, erscheint am Gegner ein Chip (▲ schwach · ▼ resistent) — ab dann für immer bei diesem Gegnertyp und im Bestiarium.\n[b]Element-Gegner[/b] (Feuer-Wolf …) widerstehen ihrem eigenen Element und sind gegen das Gegenteil schwach: Feuer↔Eis, Blitz↔Gift, Heilig↔Dunkel. Untote nehmen Heilig ohnehin ×1,5.",
	"b_en": "Every base type reacts differently to elements: [b]weak[/b] = ×1.5 damage (\"super effective!\"), [b]resistant[/b] = ×0.5 (\"half effect\"). This applies to every elemental hit — spells, elements on weapons, weapon affixes, even burn and poison stacks.\nYou [b]discover[/b] them in battle: as soon as an element hits a weakness or resistance, a chip appears on the enemy (▲ weak · ▼ resistant) — from then on forever for that enemy type and in the bestiary.\n[b]Elemental enemies[/b] (fire wolf …) resist their own element and are weak to its opposite: fire↔ice, lightning↔poison, holy↔dark. Undead take holy ×1.5 anyway."},

	{"cat": &"kampf", "t_de": "Erstschlag & Hinterhalt", "t_en": "Preemptive strike & ambush",
	"b_de": "Im Dungeon zählt, wer wem den Rücken zeigt:\n• [b]Erstschlag:[/b] Du berührst einen Gegner von HINTEN » in Runde 1 handelt nur deine Party.\n• [b]Hinterhalt:[/b] Ein Verfolger erwischt dich von hinten (du läufst weg) » in Runde 1 handeln nur die Gegner, du wählst keine Befehle.\n• Mimics schnappen immer aus dem Hinterhalt zu.\nRuhende Gegner sehen nur nach vorn — schleich dich an! Fliehende schwache Gegner (ab 8 Level Vorsprung) ergeben sich bei Berührung sofort.",
	"b_en": "In the dungeon it matters who shows whom their back:\n• [b]Preemptive strike:[/b] you touch an enemy from BEHIND » in round 1 only your party acts.\n• [b]Ambush:[/b] a pursuer catches you from behind (you're running away) » in round 1 only the enemies act and you pick no commands.\n• Mimics always ambush.\nResting enemies only look ahead — sneak up on them! Weak fleeing enemies (8-level lead) surrender instantly on touch."},

	{"cat": &"gegner", "t_de": "Geschichtete Gegner-Generierung", "t_en": "Layered enemy generation",
	"b_de": "Jeder Gegner entsteht aus sechs Schichten:
• [b]Grundtyp[/b] (Wolf, Skelett, Schleim … — der Pool wächst mit der Kartenstufe).
• [b]Region[/b] nach dem Biom der Karte: Wald- (Tempo ×1,1), Höhlen- (HP ×1,12), Ruinen- (+2 Rüstung), Krypta- (Intelligenz und Geist ×1,15), Höllen- (HP ×1,08, Intelligenz und Geist ×1,08).
• [b]Element[/b] (ab Stufe 2): Chance 15 % + 2 % je Stufe, höchstens 50 %. Feuer ab Stufe 2, Gift ab 3, Eis ab 5, Blitz ab 7, Dunkel ab 9. Ein Element-Gegner hat einen Elementangriff, +3 Magieresistenz und gibt ×1,15 Beute.
• [b]Klasse oder Sorte[/b] (ab Stufe 2, 75 % Chance), je nach Gruppe des Grundtyps:
Humanoide (Bandit, Skelett, Kultist …): Krieger, Bogenschütze, Magier, Beschwörer.
Bestien (Wolf, Bär, Fledermaus, Riesenspinne …): Alpha (ab Stufe 3), Gift, Blut, Ur (ab 6).
Geister (Ruhelose Seele): Zorn, Frost (ab 3), Polter.
Konstrukte (Golem): Rost, Kristall (ab 4), Obsidian (ab 6).
Schleime: Metall (ab 4), Gift, Heil (ab 3).
Eine Klasse oder Sorte verschiebt Werte, bringt einen eigenen Skill mit oder beides.
• [b]Kombo-Skill:[/b] Jeder Grundtyp hat eigene Kombo-Skills, die mit der Kartenstufe dazukommen (Wolf: Rudelbiss, ab Stufe 4 auch Kehlbiss). Ein normaler Gegner bekommt mit 70 % Chance einen davon, ein Boss alle.
• [b]Rarität:[/b] Normal » Elite mit einem Karten-Modifikator » Champion ab Stufe 5 mit zwei Modifikatoren, ×1,5 HP und doppelter Beute (siehe „Elite-Modifikatoren“).
Beispiel: „Champion: Krypta-Skelett-Bogenschütze (Feuer) [Gepanzert, Schnell]“.
• [b]Gruppen-Deckel:[/b] In einer normalen Gruppe zählt jeder Gegner 1, mal die HP-Faktoren seiner Modifikatoren, als Champion mal 1,5. Liegt die Summe über 3, sinken die HP aller Mitglieder im Verhältnis 3 zur Summe (vier gewöhnliche Gegner: je ×0,75, fünf: je ×0,6). Schaden, Größe und Modifikatoren bleiben. Ausgenommen sind Bosse mit ihren Begleitern und Metallschleime.
Dank Karten-Seed sind die Gegner derselben Karte bei jedem Besuch identisch.",
	"b_en": "Every enemy is built from six layers:
• [b]Base type[/b] (wolf, skeleton, slime … — the pool grows with map tier).
• [b]Region[/b] by the map's biome: Forest (speed ×1.1), Cave (HP ×1.12), Ruin (+2 armor), Crypt (intelligence and spirit ×1.15), Infernal (HP ×1.08, intelligence and spirit ×1.08).
• [b]Element[/b] (from tier 2): chance 15% + 2% per tier, at most 50%. Fire from tier 2, poison from 3, ice from 5, lightning from 7, dark from 9. An elemental enemy has an elemental attack, +3 magic resist and grants ×1.15 loot.
• [b]Class or kind[/b] (from tier 2, 75% chance), depending on the base type's group:
Humanoids (bandit, skeleton, cultist …): Warrior, Archer, Mage, Summoner.
Beasts (wolf, bear, bat, giant spider …): Alpha (from tier 3), Venom, Blood, Primal (from 6).
Ghosts (restless soul): Wrath, Frost (from 3), Polter.
Constructs (golem): Rust, Crystal (from 4), Obsidian (from 6).
Slimes: Metal (from 4), Venom, Healing (from 3).
A class or kind shifts stats, brings a skill of its own, or both.
• [b]Combo skill:[/b] every base type has combo skills of its own that are added with map tier (wolf: Pack bite, from tier 4 also Throat bite). A normal enemy gets one of them with a 70% chance, a boss gets all of them.
• [b]Rarity:[/b] normal » elite with one map modifier » champion from tier 5 with two modifiers, ×1.5 HP and double loot (see \"Elite modifiers\").
Example: \"Champion: Crypt Archer Skeleton (Fire) [Armored, Swift]\".
• [b]Group cap:[/b] in a normal group every enemy counts 1, times the HP factors of its modifiers, times 1.5 as a champion. If the sum is above 3, the HP of all members drop by the ratio 3 to the sum (four ordinary enemies: ×0.75 each, five: ×0.6 each). Damage, size and modifiers stay. Bosses with their escorts and metal slimes are exempt.
Thanks to the map seed, the same map spawns identical enemies on every visit."},

	{"cat": &"gegner", "t_de": "Boss-Mechaniken", "t_en": "Boss mechanics",
	"b_de": "Ab Kartenstufe 3 haben Bosse echte Mechaniken:\n• [b]Vernichtende Treffer:[/b] Bosse haben +10 % Krit-Chance, ihre Krits machen ×2.\n• [b]Bannwelle[/b] (ab Stufe 20): Hat die Party viele Stärkungen aufgebaut (Ø 2 Stufen pro Held) oder trägt der Boss 3 Schwächungs-Stufen, kann er alle Buffs der Helden aufheben und seine Schwächungen abschütteln — danach 5 Züge Pause.\n• [b]Phasen[/b] bei 66% und 33% HP: der Boss wird stärker und ruft Begleiter (echte Gegner — geben XP und Beute).\n• [b]Aufladung:[/b] alle 4 Züge kündigt der Boss einen verheerenden Flächenangriff an („⚡ LÄDT AUF\"). Nächster Zug: Volltreffer auf die ganze Party. Betäuben oder Einfrieren bricht die Aufladung ab.\n• [b]Kontroll-Resistenz:[/b] Betäuben und Einfrieren gelingen gegen Bosse nur mit halber Chance, und jeder Erfolg macht den Boss für den Rest des Kampfes widerstandsfähiger (+50%).\n• [b]Signatures:[/b] Bär = Wut (mehr Schaden je verwundeter) · Golem = Steinpanzer (+8 Rüstung, bis ein STUMPFER Treffer ihn sprengt) · Troll = Regeneration (8%/Runde — Brand oder Gift stoppt sie) · Kultist/Nekromant = doppelte Adds · Hexenmeisterin/Verfluchter Bock/Kristallkönigin/Aschekoloss = Gefolge (Phase 2 ein, Phase 3 zwei Begleiter) · Schattenbestie = Haltungswechsel (physisch↔magisch gepanzert, alle 3 Züge) · Schleimgott = verschlingt Schleime und wächst. Todesmeister und Dämonen-König haben keine Signatur.\n• [b]Begleiter:[/b] Jeder Boss ruft passende Gegner aus dem Biom der Karte (Bär: Wölfe, Todesmeister: Toddiener …), höchstens 8 Gegner gleichzeitig. Jeder Ruf steht im Kampflog.\n• [b]Boss-Aufstieg[/b] (ab Kartenstufe 50): Je erreichter Schwelle (50, 100, 150, 200, danach alle 50 Stufen) bekommt der Boss eine Stärke dazu — eine vierte Phase bei 15 % HP (+30 % Schaden, ein Begleiter), einen Kombo-Skill eines Gegners aus seinem Biom, die zweite Signatur-Stufe (Wut bis +80 %, Steinpanzer wächst je Phase nach, Regeneration 12 %, ein Begleiter mehr je Phase, Haltungswechsel alle 2 Züge, kürzere Fresspause) oder eine Aufladung alle 3 statt 4 Züge. Welche, legt die Karte fest.",
	"b_en": "From map tier 3, bosses have real mechanics:\n• [b]Devastating blows:[/b] bosses have +10% crit chance, their crits deal ×2.\n• [b]Disruptive wave[/b] (from tier 20): if the party has built up many buffs (avg. 2 stages per hero) or the boss carries 3 debuff stages, it can dispel all heroes' buffs and shake off its debuffs — then 5 turns of rest.\n• [b]Phases[/b] at 66% and 33% HP: the boss grows stronger and calls adds (real enemies — they grant XP and loot).\n• [b]Charge-up:[/b] every 4 turns the boss telegraphs a devastating AoE (\"⚡ CHARGING\"). Next turn: full hit on the whole party. Stun or freeze cancels the charge.\n• [b]Control resistance:[/b] stun and freeze land on bosses with only half the chance, and every success makes the boss more resistant for the rest of the fight (+50%).\n• [b]Signatures:[/b] bear = rage (more damage the more wounded) · golem = stone armor (+8 armor until a BLUNT hit shatters it) · troll = regeneration (8%/round — burn or poison stops it) · cultist/necromancer = double adds · witch mistress/cursed buck/crystal queen/ash colossus = retinue (phase 2 one, phase 3 two adds) · shadow beast = stance shift (physically↔magically armored, every 3 turns) · slime god = devours slimes and grows. Master of death and demon king have no signature.\n• [b]Adds:[/b] every boss calls fitting enemies from the map's biome (bear: wolves, master of death: undead servants …), at most 8 enemies at once. Every call appears in the battle log.\n• [b]Boss ascension[/b] (from map tier 50): for each threshold reached (50, 100, 150, 200, then every 50 tiers) the boss gains a strength — a fourth phase at 15% HP (+30% damage, one add), a combo skill of an enemy from its biome, the second signature stage (rage up to +80%, stone armor regrows each phase, 12% regeneration, one more add per phase, stance shift every 2 turns, shorter devour pause) or a charge-up every 3 instead of 4 turns. The map decides which."},

	{"cat": &"gegner", "t_de": "Die Schleim-Familie", "t_en": "The slime family",
	"b_de": "Schleime stapeln sich (DQ-Prinzip): [b]3 Schleime » Schleimstapel » (2×) König-Schleim » (2×) SCHLEIMGOTT[/b]. Verschmolzene behalten die HP der Teile und tragen die gesamte Beute. Stapel, König und Gott spawnen auf hohen Stufen auch natürlich; der Schleimgott nur als Boss.\n[b]Metallschleim:[/b] fast unverwundbar (Treffer machen ~1 Schaden), nur 8 HP, flieht schnell — aber gibt die [b]8-fache Erfahrung[/b]. Ab Stufe 4.\nDazu: Giftschleim (permanente Gift-Stacks) und Heilschleim (heilt seine Gruppe).",
	"b_en": "Slimes stack (DQ style): [b]3 slimes » slime stack » (2×) king slime » (2×) SLIME GOD[/b]. Merged forms keep the parts' HP and carry all their loot. Stack, king and god also spawn naturally at high tiers; the slime god only as a boss.\n[b]Metal slime:[/b] nearly invulnerable (hits deal ~1 damage), only 8 HP, flees fast — but grants [b]8× experience[/b]. From tier 4.\nAlso: poison slime (permanent poison stacks) and heal slime (heals its group)."},

	{"cat": &"gegner", "t_de": "Sondergegner & Anführer", "t_en": "Special enemies & leaders",
	"b_de": "Manche Gegner sind besonders — erkennbar an Name und Glanz:\n• [b]Güldener[/b] (golden): Gold-Jackpot — ×6 Beute (Gold und Item-Chance), flüchtet gern.\n• [b]Strahlender[/b] (hellblau): XP-Jackpot — ×8 Erfahrung, gut gepanzert, flüchtet gern.\n• [b]Kartenhüter[/b] (Schriftrolle, ab Stufe 4): trägt eine seltene [b]Schatzkarte[/b] — episch oder legendär, 1-5 Stufen über der aktuellen Karte. Flieht nicht, ist aber zäher.\n[b]Anführer-Affixe[/b] (Elite-Eigenschaften der Karte): [b]Bannerträger[/b] (Stärken), [b]Schutzherr[/b] (Wappnen), [b]Bannwirker[/b] (Magieschild), [b]Lebensquell[/b] (Regeneration). Der Träger stärkt an jedem eigenen Zug seine ganze Gruppe — nach zwei Zügen auf Stufe 2. Nur Elite-Gegner tragen sie, Bosse nicht. Sie geben ×1,5 Beute und Erfahrung. [b]Entzaubern[/b] (Klotz ab Level 19) entfernt alle Stärkungen vom Ziel.",
	"b_en": "Some enemies are special — recognizable by name and glow:\n• [b]Gilded[/b] (golden): gold jackpot — ×6 loot (gold and item chance), likes to flee.\n• [b]Radiant[/b] (pale blue): XP jackpot — ×8 experience, well armored, likes to flee.\n• [b]Map keeper[/b] (scroll, from tier 4): carries a rare [b]treasure map[/b] — epic or legendary, 1-5 tiers above the current map. Never flees, but is tougher.\n[b]Leader affixes[/b] (elite traits of the map): [b]standard-bearer[/b] (strengthen), [b]warden[/b] (brace), [b]spellwarden[/b] (magic barrier), [b]wellspring[/b] (regeneration). The bearer empowers its whole group on each of its turns — stage 2 after two turns. Only elites carry them, never bosses. They grant ×1.5 loot and experience. [b]Dispel[/b] (block from level 19) removes all buffs from the target."},

	{"cat": &"gegner", "t_de": "Elite-Modifikatoren", "t_en": "Elite modifiers",
	"b_de": "Jede Karte ab Stufe 3 legt bei ihrer Erstellung 1 bis 4 [b]Modifikatoren[/b] fest (unter Stufe 5 einen, unter Stufe 10 bis zu zwei, unter Stufe 15 bis zu drei); Karten unter Stufe 3 haben keine. Das Kartenlager zeigt sie unter „Eliten“, im Namen eines Gegners stehen sie in eckigen Klammern.
[b]Wer sie trägt:[/b] Ein [b]Elite[/b]-Gegner (25 % Chance je Gegner, mit dem Karten-Affix „Elitär“ 50 %) trägt einen davon. Ein [b]Champion[/b] (ab Stufe 5, 8 % Chance, nur auf Karten mit mindestens zwei Modifikatoren) trägt die ersten beiden. Der [b]Boss[/b] trägt alle außer den Anführer-Affixen; ein großer Boss bekommt zwei weitere dazu.
[b]Die Modifikatoren:[/b]
• [b]Brennend:[/b] zusätzlicher Skill Feuerhauch (Feuerzauber), Beute ×1,3
• [b]Gepanzert:[/b] HP ×1,2, Rüstung +4, Beute ×1,3
• [b]Schnell:[/b] Tempo ×1,5, Schaden ×1,1, Beute ×1,2
• [b]Wütend:[/b] Schaden ×1,4, HP ×0,9, Beute ×1,4
• [b]Vampirisch:[/b] zusätzlicher Skill Vampirbiss (Waffenangriff mit 30 % Lebensraub), Beute ×1,5
• [b]Kolossal:[/b] HP ×1,8, Tempo ×0,8, Beute ×1,6
[b]Anführer-Affixe[/b] (HP ×1,1, Beute ×1,5, Erfahrung ×1,5; Wirkung siehe „Sondergegner & Anführer“):
• [b]Bannerträger[/b] (ab Stufe 5): Stärken 20 %
• [b]Schutzherr[/b] (ab Stufe 8): Wappnen 30 %
• [b]Bannwirker[/b] (ab Stufe 12): Magieschild 25 %
• [b]Lebensquell[/b] (ab Stufe 15): Regeneration 4 %
Trägt ein Gegner mehrere Modifikatoren, multiplizieren sich ihre Faktoren.",
	"b_en": "Every map from tier 3 fixes 1 to 4 [b]modifiers[/b] when it is created (one below tier 5, up to two below tier 10, up to three below tier 15); maps below tier 3 have none. Map storage lists them under \"Elites\"; in an enemy's name they appear in square brackets.
[b]Who carries them:[/b] an [b]elite[/b] enemy (25% chance per enemy, 50% with the map affix \"Elitist\") carries one of them. A [b]champion[/b] (from tier 5, 8% chance, only on maps with at least two modifiers) carries the first two. The [b]boss[/b] carries all of them except the leader affixes; a great boss gets two more.
[b]The modifiers:[/b]
• [b]Burning:[/b] extra skill Ember Breath (fire spell), loot ×1.3
• [b]Armored:[/b] HP ×1.2, armor +4, loot ×1.3
• [b]Swift:[/b] speed ×1.5, damage ×1.1, loot ×1.2
• [b]Raging:[/b] damage ×1.4, HP ×0.9, loot ×1.4
• [b]Vampiric:[/b] extra skill Vampire Bite (weapon attack with 30% life steal), loot ×1.5
• [b]Colossal:[/b] HP ×1.8, speed ×0.8, loot ×1.6
[b]Leader affixes[/b] (HP ×1.1, loot ×1.5, experience ×1.5; for their effect see \"Special enemies & leaders\"):
• [b]Standard-bearer[/b] (from tier 5): strengthen 20%
• [b]Warden[/b] (from tier 8): brace 30%
• [b]Spellwarden[/b] (from tier 12): magic barrier 25%
• [b]Wellspring[/b] (from tier 15): regeneration 4%
If an enemy carries several modifiers, their factors multiply."},

	{"cat": &"gegner", "t_de": "Temperamente & Verstärkung", "t_en": "Temperaments & reinforcements",
	"b_de": "Im Dungeon verhalten sich Gegner nach Temperament: [b]Aggressiv[/b] jagt dich immer, [b]Territorial[/b] verteidigt sein Gebiet, [b]Scheu[/b] hält Abstand. Ist deine Party deutlich stärker als die Karte, ergreifen Scheue und Territoriale die Flucht. Ab [b]8 Level Vorsprung[/b] flieht JEDER normale Gegner — wer einen erwischt, gewinnt sofort ohne Kampf (halbe XP und halbes Gold, keine Items).\nRuhende Gegner sehen nur [b]nach vorn[/b] (plus ein kleiner Hörradius), Wände blockieren die Sicht — Anschleichen von hinten funktioniert und gibt einen [b]Erstschlag[/b]. Wer einmal jagt, verfolgt dich rundum.\nIm Kampf rufen [b]Rudeltiere[/b] (Wölfe, Kultisten) einmalig Verstärkung der eigenen Art (25% Chance, ab Stufe 3).",
	"b_en": "In the dungeon, enemies act by temperament: [b]aggressive[/b] always hunts you, [b]territorial[/b] defends its ground, [b]skittish[/b] keeps distance. If your party clearly outlevels the map, skittish and territorial enemies flee. From an [b]8-level lead[/b], EVERY normal enemy flees — catching one wins instantly without a battle (half XP and half gold, no items).\nResting enemies only look [b]ahead[/b] (plus a small hearing radius), walls block line of sight — sneaking up from behind works and grants a [b]preemptive strike[/b]. Once hunting, they track you all around.\nIn combat, [b]pack creatures[/b] (wolves, cultists) call reinforcements of their own kind once (25% chance, from tier 3)."},

	{"cat": &"gegner", "t_de": "Eigenheiten", "t_en": "Traits",
	"b_de": "Jeder normale Grundtyp hat eine [b]Eigenheit[/b] — eine eigene Regel im Kampf, z. B. [b]Körperlos[/b] (Waffentreffer machen halben Schaden), [b]Wiederkehr[/b] (steht einmal mit 30 % HP wieder auf, außer der letzte Treffer war Heilig oder stumpf) oder [b]Taschendieb[/b] (stiehlt Gold, das zurückkommt, wenn er besiegt wird).
Jede Eigenheit hat einen [b]Gegenweg[/b] über Schadensart, Waffe oder Element: Ein Treffer der passenden Art hebt sie für den Rest des Kampfes auf, z. B. Feuer gegen Rudel und Netz, Stumpf (Hammer, Knüppel, Turmschild) gegen Gesteinskörper und Fluchspiegel, Schnitt (Axt, Schwert) gegen Schildwall, Stich (Dolch, Schwert, Bogen, Armbrust) gegen Totenruf, Fernkampf (Bogen, Armbrust) gegen Taschendieb und Sturmangriff, Heilig gegen Körperlos. Einige tragen den Gegenweg in der Regel selbst (Flatterhaft, Regeneration, Wiederkehr, Stachelpanzer). Eine schon verbrauchte Einmal-Eigenheit bleibt verbraucht.
Eine Eigenheit wird erst angezeigt, wenn sie einmal gewirkt hat: Dann steht sie samt Gegenweg im Kampflog, im Gegner-Tooltip und im Bestiarium.
Bosse haben keine Eigenheit, sondern ihre Signatur.",
	"b_en": "Every normal base type has a [b]trait[/b] — a rule of its own in battle, e.g. [b]Incorporeal[/b] (weapon hits deal half damage), [b]Reassemble[/b] (gets back up once with 30% HP unless the final hit was holy or blunt) or [b]Pickpocket[/b] (steals gold, which returns when he is defeated).
Every trait has a [b]counter[/b] through damage type, weapon or element: a hit of the matching kind cancels it for the rest of the battle, e.g. fire against Pack and Web, blunt (hammer, club, tower shield) against Stone body and Curse mirror, slash (axe, sword) against Shield wall, pierce (dagger, sword, bow, crossbow) against Call of the dead, ranged (bow, crossbow) against Pickpocket and Charge, holy against Incorporeal. Some carry the counter in the rule itself (Flighty, Regeneration, Reassemble, Spiked hide). A one-time trait that is already used stays used.
A trait is only shown once it has taken effect: then it appears with its counter in the battle log, the enemy tooltip and the bestiary.
Bosses have no trait; they have their signature instead."},

	# ============================== DUNGEON ================================
	{"cat": &"dungeon", "t_de": "Besondere Dungeons & Tresore", "t_en": "Special dungeons & vaults",
	"b_de": "Ab Stufe 3 trägt manche Karte eine [b]Sonderregel[/b] (seltene Karten öfter). Sie steht im Kartenlager und oben im Dungeon:
• [b]Elementarsturm:[/b] alle Gegner tragen ein Element, +25 % Beute.
• [b]Totenreich:[/b] alle Gegner untot, +15 % HP, +30 % Erfahrung.
• [b]Jagdgebiet:[/b] jede Gruppe hat einen Elite-Anführer, Champions doppelt so häufig, +40 % Beute.
• [b]Riesenwuchs:[/b] höchstens 2 Gegner pro Gruppe, jeder mit +80 % HP, +25 % Schaden, +80 % Erfahrung und Beute.
• [b]Manaflut:[/b] alle Skills kosten die Hälfte an MP — für Helden und Gegner.
• [b]Schatzfieber:[/b] doppelt so viele Truhen, jede ist beim Öffnen mit 25 % Chance ein Mimic.
[b]Kampfregeln[/b] (auf höheren Stufen):
• [b]Ausweglos[/b] (ab Stufe 15): Fliehen ist in keinem Kampf möglich, +20 % Beute.
• [b]Wachsamkeit[/b] (ab 20): Gegner bemerken die Party auch von hinten, kein Erstschlag, +15 % Erfahrung.
• [b]Polarität[/b] (ab 25): Element-Schwächen der Gegner ×2 statt ×1,5, Resistenzen ×0,25 statt ×0,5, +15 % Beute, +10 % Erfahrung.
• [b]Kampfrausch[/b] (ab 30): kein Verteidigen, Konzentrieren +100 % je Zug (höchstens +300 %), +20 % Erfahrung.
• [b]Versiegelte Taschen[/b] (ab 35): keine Gegenstände im Kampf, +25 % Erfahrung, +15 % Beute.
• [b]Nachschub[/b] (ab 40): fällt ein Gegner, rückt zu Beginn der nächsten Runde mit 40 % Chance ein neuer Gegner der Karte nach (höchstens 2 je Kampf, nicht im Bosskampf), +15 % Erfahrung.
[b]Häufigkeit:[/b] Grundchance je Karten-Seltenheit 8–25 %; ab Stufe 50 zusätzlich +15 % (+0,2 % je weitere Stufe, höchstens +30 %). Ab Stufe 50 kann eine Karte eine [b]zweite Regel[/b] tragen (immer eine Kampfregel): 25 % der Karten mit Regel, +0,3 % je Stufe, höchstens 45 %. Beute- und Erfahrungs-Boni beider Regeln multiplizieren sich.
[b]Tresor:[/b] Ab Gegnerstufe 2 der Ebene steht auf manchen Ebenen ein Tresor (in besonderen Dungeons öfter). Einer der Gegner der Ebene trägt den Schlüssel (goldener Schlüssel über dem Kopf) und zieht nicht weiter. Mit dem Schlüssel öffnet der Tresor: ein episches oder legendäres Item, viel Gold und eine Mini-Medaille.",
	"b_en": "From tier 3 some maps carry a [b]special rule[/b] (rarer maps more often). It is shown in map storage and at the top of the dungeon:
• [b]Elemental storm:[/b] all enemies carry one element, +25% loot.
• [b]Realm of the dead:[/b] all enemies undead, +15% HP, +30% experience.
• [b]Hunting ground:[/b] every group has an elite leader, champions twice as common, +40% loot.
• [b]Giant growth:[/b] at most 2 enemies per group, each with +80% HP, +25% damage, +80% experience and loot.
• [b]Mana flood:[/b] all skills cost half the MP — for heroes and enemies.
• [b]Treasure fever:[/b] twice as many chests, each has a 25% chance to be a mimic when opened.
[b]Battle rules[/b] (on higher tiers):
• [b]No way out[/b] (from tier 15): fleeing is impossible in every battle, +20% loot.
• [b]Vigilance[/b] (from 20): enemies notice the party from behind as well, no preemptive strikes, +15% experience.
• [b]Polarity[/b] (from 25): enemy element weaknesses ×2 instead of ×1.5, resistances ×0.25 instead of ×0.5, +15% loot, +10% experience.
• [b]Battle frenzy[/b] (from 30): no defending, focus +100% per turn (at most +300%), +20% experience.
• [b]Sealed bags[/b] (from 35): no items in battle, +25% experience, +15% loot.
• [b]Reinforcements[/b] (from 40): when an enemy falls, a new enemy of the map joins at the start of the next round with a 40% chance (at most 2 per battle, not in boss battles), +15% experience.
[b]Frequency:[/b] base chance by map rarity 8–25%; from tier 50 an extra +15% (+0.2% per further tier, at most +30%). From tier 50 a map can carry a [b]second rule[/b] (always a battle rule): 25% of maps with a rule, +0.3% per tier, at most 45%. Loot and experience bonuses of both rules multiply.
[b]Vault:[/b] from tier 2 some floors have a vault (more often in special dungeons). One enemy on the floor carries the key (golden key above its head) and never wanders off. The key opens the vault: an epic or legendary item, lots of gold and a mini medal."},

	{"cat": &"dungeon", "t_de": "Karten & Seeds (das Kartensystem)", "t_en": "Maps & seeds (the map system)",
	"b_de": "Dungeons existieren als [b]Karten[/b] (wie PoE-Maps/DQ9-Grotten): Jede Karte hat einen Seed — Layout, Gegner, Truhen und Events sind bei jedem Besuch IDENTISCH. Nur die Beute wird neu gewürfelt: perfekt zum Farmen.\nKartenstufe = Gegnerlevel. Nach jedem Boss-Kill gibt es eine neue Karte auf Stufe −2 bis +5 (Mindeststufe 1). [b]Karten-Modifikatoren[/b] (Eliten-Eigenschaften) sind fix bei Erstellung; [b]Karten-Affixe[/b] verändern die ganze Karte: Reich (+60% Gold), Bevölkert (+3 Gegnergruppen pro Ebene), Schatzkammer (+2 Truhen pro Ebene), Elitär (doppelte Elite-Chance), Uralt (+25% XP), Gefährlich (Gegner +15% stärker, +30% Beute).\nEs gibt KEIN Stufen-Cap — Karten und Helden wachsen endlos.",
	"b_en": "Dungeons exist as [b]maps[/b] (like PoE maps/DQ9 grottoes): every map has a seed — layout, enemies, chests and events are IDENTICAL on every visit. Only loot is rerolled: perfect for farming.\nMap tier = enemy level. After every boss kill you receive a new map at tier −2 to +5 (at least tier 1). [b]Map modifiers[/b] (elite traits) are fixed at creation; [b]map affixes[/b] change the whole map: Rich (+60% gold), Crowded (+3 enemy groups per floor), Treasury (+2 chests per floor), Elitist (double elite chance), Ancient (+25% XP), Dangerous (enemies +15% stronger, +30% loot).\nThere is NO tier cap — maps and heroes grow endlessly."},

	{"cat": &"dungeon", "t_de": "Legacy-Karten", "t_en": "Legacy maps",
	"b_de": "Eine [b]legendäre Karte[/b] trägt einen [b]Legacy-Boss[/b]; im Kartenlager steht [LEGACY] vor ihrem Namen.
[b]Herkunft:[/b] Ab Kartenstufe 4 sind etwa 4 % der neu gewürfelten Karten legendär. Die Schatzkarte eines Kartenhüters oder einer Medaillen-Stufe ist ab Kartenstufe 4 mit 30 % Chance legendär, sonst episch.
[b]Wirkung:[/b] Mit jedem auf dieser Karte besiegten Boss steigen ihre Bosse um +2 Stufen — samt den Begleitern, die sie mitbringen; die übrigen Gegner behalten ihre Stufe. Dazu gibt der Boss je besiegtem Boss +20 % Beute und +15 % Erfahrung, und seine Items tragen mit 20 % statt 12 % Chance einen Boss-Affix.
[b]Deckel:[/b] Der Stufenbonus endet bei +40 (nach 20 besiegten Bossen). Der Beute- und Erfahrungsbonus wächst weiter.
Als legendäre Karte hat sie außerdem die Boni ihrer Seltenheit: +2 Gegnerstufen, ×2 Beute und ×1,5 Erfahrung auf allen Gegnern.
Das Kartenlager zeigt das Level des ersten Bosses („erster Boss Lv …“) und die Zahl der besiegten Bosse.",
	"b_en": "A [b]legendary map[/b] carries a [b]legacy boss[/b]; map storage shows [LEGACY] in front of its name.
[b]Source:[/b] from map tier 4, about 4% of newly rolled maps are legendary. The treasure map of a map keeper or of a medal tier is legendary with a 30% chance from map tier 4, otherwise epic.
[b]Effect:[/b] with every boss defeated on this map, its bosses rise by +2 tiers — together with the adds they bring along; the other enemies keep their tier. In addition the boss grants +20% loot and +15% experience per boss defeated, and its items carry a boss affix with a 20% chance instead of 12%.
[b]Cap:[/b] the tier bonus ends at +40 (after 20 bosses defeated). The loot and experience bonus keeps growing.
As a legendary map it also has the bonuses of its rarity: +2 enemy tiers, ×2 loot and ×1.5 experience on all enemies.
Map storage shows the level of the first boss (\"first boss Lv …\") and the number of bosses defeated."},

	{"cat": &"dungeon", "t_de": "Biome & Einstiegsstufen", "t_en": "Biomes & entry tiers",
	"b_de": "Fünf Biome mit eigenen Gegnern, Optik und Region-Bonus:\n• [b]Wald[/b] (ab Stufe 1): flinke Gegner (+Tempo)\n• [b]Höhle[/b] (ab 3): zähe Gegner (+HP)\n• [b]Ruinen[/b] (ab 5): gepanzerte Gegner (+Rüstung)\n• [b]Krypta[/b] (ab 7): magische Gegner (+INT), viele Untote\n• [b]Höllenschlund[/b] (ab 20): Dämonen (+HP, +INT), Glutrisse und Obsidian.\nFreigeschaltete Biome bleiben im Pool: Auch auf hohen Karten kommen alle fünf vor. Wunsch-Karten aus Händler-Aufträgen können ein Biom auch unterhalb seiner Einstiegsstufe liefern.\nJede Karte sieht anders aus: Der Name bestimmt die Stimmung (z. B. Moosiger = Bewuchs, Blutiger = rote Fugen, der Finsternis = dunkler, der Glut = Funken), der Ort die Bauweise (Stollen eher Gänge, Hain eher Räume).",
	"b_en": "Five biomes with their own enemies, looks and region bonus:\n• [b]Forest[/b] (from tier 1): nimble enemies (+speed)\n• [b]Cave[/b] (from 3): tough enemies (+HP)\n• [b]Ruins[/b] (from 5): armored enemies (+armor)\n• [b]Crypt[/b] (from 7): magical enemies (+INT), many undead\n• [b]Infernal Rift[/b] (from 20): demons (+HP, +INT), ember cracks and obsidian.\nUnlocked biomes stay in the pool: all five appear on high maps too. Wish maps from merchant orders can grant a biome below its entry tier.\nEvery map looks different: its name sets the mood (e.g. Mossy = overgrowth, Bloody = red joints, of Darkness = darker, of Embers = sparks), its place sets the layout (Shaft more tunnels, Grove more rooms)."},

	{"cat": &"dungeon", "t_de": "Ebenen, Tiefe & Kartengröße", "t_en": "Floors, depth & map size",
	"b_de": "Jede Karte hat [b]unendlich viele Ebenen[/b], verbunden über Treppen. [b]Jede dritte Ebene ist eine Boss-Ebene[/b] (Ebene 3, 6, 9 …): ein breiter Gang, der nach rechts oben in einen Raum mit dem Boss führt — sonst nichts. Jeder fünfte Boss (Ebene 15, 30, 45 …) ist ein [b]großer Boss[/b] mit zwei zusätzlichen Merkmalen und doppelter Beute.\n[b]Rastlager:[/b] Nach jedem Boss gibt es eine Belohnungskarte und die Wahl: weiter hinab (nächste Ebene, ohne Heilung) oder zurück in die Stadt (der Lauf endet, die Party wird geheilt). Der Fortschritt ist gesichert — im Kartenlager steigt man mit „Ab Ebene …“ direkt nach dem tiefsten besiegten Boss wieder ein. Eine Niederlage beendet nur den laufenden Besuch.\n[b]Serie:[/b] Jeder Boss, nach dem die Party im Rastlager weiter hinabsteigt, erhöht die Serie um 1. Je Stufe der Serie gibt es +10 % XP und Beute (Gold, Item- und Material-Chance besiegter Gegner, Gold aus Truhen, Tresor, Risiko-Truhe und Opferstein), höchstens +50 % ab Serie 5. Bei den Belohnungskarten fällt je Stufe der Serie die schlechteste Kartenstufe weg (ohne Serie −2 bis +5 um die Kartenstufe, ab Serie 5 +3 bis +5); mit Serie wird ab der Gegnerstufe der besiegten Boss-Ebene gerechnet statt ab der Kartenstufe. Ein Boss zählt nicht, wenn der stärkste Held im Kampf den Gegnern seiner Ebene 8 oder mehr Level voraus ist; die Serie bleibt dann stehen. Sie endet mit dem Lauf (Rückkehr in die Stadt, Niederlage, Dungeon verlassen). Im Co-op ruht sie.\nTiefere Ebenen: Gegner +1 Stufe alle drei Ebenen (der Boss hat die Stufe seiner Ebenen). Truhen, Tresor und Kampfbeute würfeln auf dieser Gegnerstufe; Truhen haben zusätzlich bis Ebene 5 je Ebene 35% Chance auf +1 Rarität.\n[b]Tiefe:[/b] Alle zehn Ebenen beginnt eine neue Tiefe (Ebene 11 = Tiefe 1): das Licht wird dunkler, und es gilt eine Kampfregel, die mit jeder Tiefe wechselt (nur Regeln, deren Mindeststufe die Gegnerstufe erreicht).\nDie Kartengröße wächst alle 5 Stufen um +10 in Breite und Höhe (48×36 bis 88×76) — mit entsprechend mehr Gegnern, Truhen und Events.\nDie Minimap oben rechts zeigt Erkundetes, Spieler, Treppe, Boss und Truhen (in Raritäts-Farbe). Die Boss-Ebene hat nur Gang und Boss-Raum.",
	"b_en": "Every map has [b]endless floors[/b], connected by stairs. [b]Every third floor is a boss floor[/b] (floor 3, 6, 9 …): a wide corridor climbing to the upper right into a room with the boss — nothing else. Every fifth boss (floor 15, 30, 45 …) is a [b]great boss[/b] with two extra traits and double loot.\n[b]Rest camp:[/b] after every boss you get a reward map and a choice: descend further (next floor, no healing) or return to town (the run ends, the party is healed). Progress is saved — in map storage, \"From floor …\" starts right after the deepest boss defeated. A defeat only ends the current visit.\n[b]Streak:[/b] every boss after which the party descends further at the rest camp raises the streak by 1. Each streak level gives +10% XP and loot (gold, item and material chance of defeated enemies, gold from chests, vaults, risk chests and the sacrifice stone), at most +50% from streak 5. For reward maps, each streak level removes the lowest possible map tier (no streak: −2 to +5 around the map tier, from streak 5: +3 to +5); with a streak the range starts from the enemy tier of the defeated boss floor instead of the map tier. A boss does not count if the strongest hero in the fight is 8 or more levels above the enemies of its floor; the streak then stays as it is. It ends with the run (return to town, defeat, leaving the dungeon). It is suspended in co-op.\nDeeper floors: enemies +1 tier every three floors (the boss has the tier of its floors). Chests, vaults and battle loot roll at that enemy tier; chests also get a 35% chance of +1 rarity per floor up to floor 5.\n[b]Depth:[/b] every ten floors a new depth begins (floor 11 = depth 1): the light gets darker and a battle rule applies that changes with each depth (only rules whose minimum tier the enemy tier reaches).\nMap size grows every 5 tiers by +10 in width and height (48×36 up to 88×76) — with more enemies, chests and events to match.\nThe minimap (top right) shows explored areas, player, stairs, boss and chests (in rarity colors)."},

	{"cat": &"dungeon", "t_de": "Dungeon-Events", "t_en": "Dungeon events",
	"b_de": "2–3 Events pro Ebene (mehr auf großen Karten), fest pro Karte:\n• [b]Heilschrein/Manaschrein:[/b] per [E]: 40% Max-HP/MP für die Party (nur wenn jemandem HP bzw. MP fehlen)\n• [b]Kraftschrein/Schutzschrein:[/b] per [E]: segnen den NÄCHSTEN Kampf (Angriff +25% bzw. Rüstung +30%, 3 Runden)\n• [b]Opferstein:[/b] per [E] — jeder Held opfert 15% Max-HP (niemand stirbt daran) für Gold und Materialien (nach Gegnerstufe der Ebene)\n• [b]Risiko-Truhe (Juwelen-Truhe):[/b] 50% dicke Beute (doppeltes Gold, garantiertes Item) — 50% MIMIC-Kampf (Tier+1, Beute ×2,5)\n• [b]Fahrender Händler[/b] (selten, ab Gegnerstufe 3 der Ebene, etwa jede 6. Ebene): per [E] ein Fenster mit 3–4 Angeboten — Werkstoff gegen den Werkstoff des Bioms (3 gegen 2), Veredeln (4 der Stufe darunter gegen 1 der Stufe der Ebene), Kräuter gegen Tränke, ab Gegnerstufe 10 manchmal ein Belebungselixier. Jedes Angebot gilt einmal; sind alle getauscht, zieht er weiter. Tränke gehen in die freien Plätze der Helden-Inventare (Reihenfolge der Party); passt ein Trank-Angebot nicht ganz hinein, ist es gesperrt.\n• [b]Gefangener Held[/b] (sehr selten, ab Gegnerstufe 5 der Ebene, etwa jede 16. Ebene): per [E] greifen seine Wächter an (eine Gruppe der Ebene). Nach dem Sieg ist er befreit und wartet in der Taverne auf der Bank: Name, Startwerte und Ausrüstung (Magisch bis Episch) sind zufällig, Level = Gegnerstufe der Ebene (höchstens das höchste Party-Level). Bei 10 Helden wartet er im Dungeon, bis ein Platz frei ist. Händler und Gefangener gibt es nur im eigenen Spielstand, nicht im Koop.\nEs gibt bewusst KEINE Fallen — Events sind Chancen mit transparentem Risiko.",
	"b_en": "2–3 events per floor (more on large maps), fixed per map:\n• [b]Healing/mana shrine:[/b] with [E]: restores 40% max HP/MP for the party (only when someone is missing HP or MP)\n• [b]Power/ward shrine:[/b] with [E]: blesses the NEXT battle (attack +25% or armor +30%, 3 rounds)\n• [b]Sacrifice stone:[/b] with [E] — every hero sacrifices 15% max HP (nobody can die from it) for gold and materials (by the floor's enemy tier)\n• [b]Risk chest (jeweled chest):[/b] 50% fat loot (double gold, guaranteed item) — 50% MIMIC fight (tier+1, loot ×2.5)\n• [b]Travelling merchant[/b] (rare, from tier 3, about every 6th floor): with [E] a window with 3–4 offers — a material for the biome's material (3 for 2), refining (4 of the tier below for 1 of the floor's tier), herbs for potions, from tier 10 sometimes a revival elixir. Each offer can be taken once; once all are taken he moves on. Potions go into the free slots of the hero inventories (in party order); if a potion offer does not fit completely, it is locked.\n• [b]Captive hero[/b] (very rare, from tier 5, about every 16th floor): with [E] his guards attack (a group of the floor). Once they are defeated he is freed and waits on the tavern bench: name, starting stats and equipment (magic to epic) are random, level = enemy tier of the floor (at most the highest party level). With 10 heroes he waits in the dungeon until there is room. Merchant and captive only appear in your own save, not in co-op.\nThere are deliberately NO traps — events are opportunities with transparent risk."},

	{"cat": &"dungeon", "t_de": "Truhen, Sicht & Steuerung", "t_en": "Chests, visibility & controls",
	"b_de": "[b]Truhen[/b] würfeln bei der Generierung eine Rarität (am Tint erkennbar!), die die Rarität des enthaltenen Items bestimmt — jede Truhe enthält genau ein Item plus Gold und oft Materialien. Tiefere Ebenen und [b]seltene Karten[/b] haben bessere Truhen. Ab Stufe 3 ist jede Truhe beim Öffnen mit 5 % Chance ein [b]Mimic[/b] (Stufe +1, Beute ×2,5).
[b]Gegner kommen und gehen:[/b] Jede Ebene hat eine Höchstzahl gleichzeitiger Gegner. Nach einer Weile ziehen Gegner weiter (nie, solange sie dich jagen oder du sie siehst); wird ein Platz frei, taucht bald irgendwo weit weg ein neuer auf.\n[b]Sicht:[/b] Kein Fog of War — alles auf dem Bildschirm ist sichtbar. Wände blockieren nur die Sicht der GEGNER; Wände vor deinem Helden senken sich ab und werden dunkler. Die Minimap merkt sich, was schon im Bild war.\n[b]Steuerung:[/b] WASD/Pfeile laufen (bildschirmbezogen) · Mausrad zoomt · [I] Inventar (Ausrüstung, Tränke der Helden, Feldzauber) · [E] Opferstein & Schreine · [Esc] Dungeon verlassen: Nach einer Rückfrage endet der Lauf (XP und Beute bleiben, die Party wird geheilt, eine Serie endet). Zurück in denselben Lauf geht es danach nicht; die Karte beginnt im Kartenlager neu, auf Wunsch ab dem gesicherten Fortschritt. Inventar und Werkstatt führen zurück in den Dungeon. Wird das Spiel im Dungeon beendet, geht es beim nächsten Start dort weiter.",
	"b_en": "[b]Chests[/b] roll a rarity at generation (visible by their tint!) which sets the rarity of the item inside — every chest holds exactly one item plus gold and often materials. Deeper floors and [b]rare maps[/b] have better chests. From tier 3, every chest has a 5% chance to be a [b]mimic[/b] when opened (tier +1, loot ×2.5).
[b]Enemies come and go:[/b] every floor has a cap of simultaneous enemies. After a while enemies wander off (never while they chase you or you can see them); when a slot frees up, a new one soon appears somewhere far away.\n[b]Visibility:[/b] no fog of war — everything on screen is visible. Walls only block the ENEMIES' sight; walls in front of your hero sink down and darken. The minimap remembers what has been on screen.\n[b]Controls:[/b] WASD/arrows to move (screen-relative) · mouse wheel zooms · [I] inventory (equipment, hero potions, field spells) · [E] sacrifice stone · [Esc] leave the dungeon: after a confirmation the run ends (XP and loot are kept, the party is healed, a streak ends). There is no way back into the same run; the map starts anew from map storage, optionally from the saved progress. Inventory and workshop lead back into the dungeon. If the game is closed inside a dungeon, it continues there on the next start."},

	# ============================== ITEMS ==================================
	{"cat": &"items", "t_de": "Raritäten & Affixe", "t_en": "Rarities & affixes",
	"b_de": "Items = Basis-Item + zufällige Affixe (Diablo-Prinzip). Die Rarität bestimmt die Affix-Anzahl: Gewöhnlich 0 · Magisch 1 · Selten 2 · Episch 3 · Legendär 4.\n[b]Ein-Basis-Katalog:[/b] „Dolch ist Dolch\" — pro Kategorie existiert genau EIN Basis-Item; die ganze Vielfalt kommt aus Affixen, deren Qualität und dem Item-Level.\n[b]Affix-Qualität:[/b] Jeder Affix rollt ×1,0–1,6 („+3 Schaden\" wird zu „+3 bis +5\").\n[b]Affix-Raritäten:[/b] Häufige Affixe (Stats) fallen oft, seltene (Element-Rider, MP-Ersparnis) sind der Jackpot — „des Erzmagiers\" (−12 % MP-Kosten) ist legendär. Die drei Affix-Arten (fest, prozentual, Skill-Affix) erklärt der Eintrag „Affix-Arten, Spanne & Güte“.\nAffixe sind Slot-gebunden: Element-Rider nur auf Waffen, Resistenzen nur auf Rüstung/Schmuck. Resistenzen und MP-Ersparnis wirken in [b]Prozent[/b] (gedeckelt bei 60 % bzw. 50 %) und bleiben so auf jeder Stufe gleich viel wert.",
	"b_en": "Items = base item + random affixes (Diablo style). Rarity sets the affix count: Common 0 · Magic 1 · Rare 2 · Epic 3 · Legendary 4.\n[b]One-base catalog:[/b] \"a dagger is a dagger\" — each category has exactly ONE base item; all variety comes from affixes, their quality and item level.\n[b]Affix quality:[/b] every affix rolls ×1.0–1.6 (\"+3 damage\" becomes \"+3 to +5\").\n[b]Affix rarities:[/b] common affixes (stats) drop often, rare ones (element riders, MP savings) are the jackpot — \"of the Archmage\" (−12% MP cost) is legendary. The three affix kinds (flat, percent, skill affix) are explained in \"Affix kinds, range & quality\".\nAffixes are slot-bound: element riders only on weapons, resistances only on armor/jewelry. Resistances and MP savings work in [b]percent[/b] (capped at 60% and 50%) and stay just as valuable at every level."},

	{"cat": &"items", "t_de": "Affix-Arten, Spanne & Güte", "t_en": "Affix kinds, range & quality",
	"b_de": "Affixe gibt es in drei Arten:
• [b]Fest:[/b] ein fester Wert, z. B. „+52 Rüstung“. Schaden, Rüstung, Zauberkraft und Element-Rider wachsen mit dem Item-Level.
• [b]Prozentual[/b] (ab Kartenstufe 10): z. B. „+14 % Rüstung“ — für Rüstung, Waffenschaden, Zauberkraft, Stärke, Intelligenz, Vitalität und Geist; drei Stufen (ab Kartenstufe 10, 50 und 120). Alle Prozente derselben Größe aus der ganzen Ausrüstung werden addiert — zusammen mit den Prozenten aus dem Waffen-Training — und wirken einmal auf die Summe der festen Werte. Attribut-Prozente wirken auf Grundwert plus Ausrüstung. Stärkungen und Schwächungen im Kampf (Wappnen, Rüstungsriss …) rechnen danach.
• [b]Skill-Affix:[/b] wirkt auf selbst gebaute Skills, die einen bestimmten Klotz, eine Klotz-Gruppe, eine Waffen-Technik, ein Element oder eine Form enthalten, z. B. „+18 % Schaden für Skills mit Zusatztreffer“, „−8 % MP-Kosten für Skills mit Form „Alle Gegner““, „+1 Runde Effektdauer für Skills mit Form „Aura““. Etwa jeder dritte Affix-Platz wird ein Skill-Affix. Die Werkstatt zeigt unter jedem Skill, welche Item-Boni gerade wirken.
[b]Gruppen:[/b] Pro Item entweder ein fester oder ein prozentualer Affix derselben Größe („+x Rüstung“ oder „+x % Rüstung“), und je Bezug nur ein Skill-Affix.
[b]Spanne & Güte:[/b] Die Item-Karte zeigt je Affix den gewürfelten Wert, in eckigen Klammern die mögliche Spanne (×1,0–1,6 des Grundwerts, bei festen Werten auf dem Item-Level des Gegenstands) und dahinter die Güte des Wurfs: 0 % = kleinster, 100 % = größter möglicher Wert. Regelbrecher und „+1 Runde“ haben einen festen Wert ohne Spanne. Boss-Affixe zeigen die Spanne ihres Boss-Werts.",
	"b_en": "Affixes come in three kinds:
• [b]Flat:[/b] a fixed value, e.g. \"+52 armor\". Damage, armor, spell power and element riders grow with item level.
• [b]Percent[/b] (from map tier 10): e.g. \"+14% armor\" — for armor, weapon damage, spell power, strength, intelligence, vitality and spirit; three tiers (from map tier 10, 50 and 120). All percentages of the same stat across your equipment are added up — together with the percentages from weapon training — and apply once to the sum of the flat values. Attribute percentages apply to base value plus equipment. Buffs and debuffs in battle (brace, armor break …) apply afterwards.
• [b]Skill affix:[/b] affects your own skills that contain a specific block, block group, weapon technique, element or form, e.g. \"+18% damage for skills with Extra hit\", \"−8% MP cost for skills with form “All enemies”\", \"+1 round effect duration for skills with form “Aura”\". Roughly every third affix slot becomes a skill affix. The workshop shows under each skill which item bonuses currently apply.
[b]Groups:[/b] per item either a flat or a percent affix of the same stat (\"+x armor\" or \"+x% armor\"), and only one skill affix per reference.
[b]Range & quality:[/b] the item card shows the rolled value of each affix, the possible range in square brackets (×1.0–1.6 of the base value, for flat values at the item's level) and then the quality of the roll: 0% = lowest, 100% = highest possible value. Rule breakers and \"+1 round\" have a fixed value without a range. Boss affixes show the range of their boss value."},

	{"cat": &"items", "t_de": "Regelbrecher", "t_en": "Rule breakers",
	"b_de": "Sehr seltene Affixe auf legendären Items, die eine Bauregel für ihren Träger ändern:
• [b]des Baumeisters:[/b] +1 Sockel für alle Skills.
• [b]des Doppelkerns:[/b] zwei Kern-Klötze pro Skill.
• [b]der Waffenfreiheit:[/b] Waffen-Techniken funktionieren mit jeder Waffe.
Sie rollen nie im normalen Affix-Pool: 3 % der legendären Items tragen einen. Die [b]Rune der Regelbrecher[/b] (Medaillen-Stufen, selten von Bossen) garantiert beim Schmieden ein legendäres Item mit einem Regelbrecher.
[b]Zusammenspiel mit Skill-Affixen:[/b] Ein Skill-Affix wirkt höchstens einmal je Skill — auch wenn durch einen zusätzlichen Sockel oder zwei Kern-Klötze mehrere passende Klötze im Skill stecken. Mehrere Items mit demselben Skill-Affix addieren ihre Werte. Mit der Waffenfreiheit zählt für Technik-Boni die Technik im Skill, nicht die geführte Waffe.",
	"b_en": "Very rare affixes on legendary items that change a building rule for their wearer:
• [b]of the Builder:[/b] +1 socket for all skills.
• [b]of the Twin Core:[/b] two core blocks per skill.
• [b]of Free Arms:[/b] weapon techniques work with any weapon.
They never roll in the normal affix pool: 3% of legendary items carry one. The [b]Rule-breaker Rune[/b] (medal tiers, rarely from bosses) guarantees a legendary item with a rule breaker when smithing.
[b]Interplay with skill affixes:[/b] a skill affix applies at most once per skill — even if an extra socket or two core blocks put several matching blocks into the skill. Several items with the same skill affix add up their values. With Free Arms, technique bonuses count the technique in the skill, not the weapon you wield."},

	{"cat": &"items", "t_de": "Boss-Beute", "t_en": "Boss loot",
	"b_de": "Jedes Item aus einem Bosskampf trägt mit 12 % Chance (Legacy-Bosse 20 %) einen [b]Boss-Affix[/b] zusätzlich zu seinen normalen Affixen — auf beliebiger Basis, mit Qualitäts-Roll ×1,0–1,6. Der Name nennt den Boss („… des Schleimgotts“). Höchstens ein Boss-Affix je Item; beim Neuwürfeln in der Schmiede bleibt er erhalten.
Je Boss zwei mögliche Boss-Affixe (Grundwerte):
• [b]Bär:[/b] +10 % Schaden unter 50 % eigener HP · +4 Stärke
• [b]Schleimgott:[/b] heilt 4 % Max-HP beim Besiegen eines Gegners · Gift-Schaden (Waffe)
• [b]Golem:[/b] 6 % weniger erlittener Schaden · +5 Rüstung
• [b]Troll:[/b] heilt 2 % Max-HP zu Zugbeginn (nicht bei Brand/Gift) · +4 Vitalität
• [b]Kultist:[/b] 4 % Max-MP beim Besiegen eines Gegners · 5 % MP-Ersparnis
• [b]Nekromant:[/b] heilt um 4 % des Schadens · Dunkel-Schaden (Waffe)
• [b]Schattenbestie:[/b] +10 % Schaden gegen Ziele unter 50 % HP · heilt um 3 % des Schadens
• [b]Todesmeister:[/b] +12 % Schaden gegen Ziele unter 50 % HP · heilt 3 % Max-HP beim Besiegen
• [b]Verfluchter Bock:[/b] +12 % Schaden unter 50 % eigener HP · 4 % weniger erlittener Schaden
• [b]Hexenmeisterin:[/b] wirft 8 % des erlittenen Schadens zurück · 3 % Max-MP beim Besiegen
• [b]Dämonen-König:[/b] wirft 10 % des erlittenen Schadens zurück · Feuer-Schaden (Waffe)
• [b]Kristallkönigin:[/b] wirft 6 % des erlittenen Schadens zurück · 5 % MP-Ersparnis
• [b]Aschekoloss:[/b] 5 % weniger erlittener Schaden · Feuer-Schaden (Waffe)
Obergrenzen über die ganze Ausrüstung: Schaden je Art +40 %, weniger Schaden 25 %, Heilung beim Besiegen, Lebensraub und MP beim Besiegen je 15 %, Regeneration 6 %, Rückwurf 30 %.",
	"b_en": "Every item from a boss battle has a 12% chance (legacy bosses 20%) to carry a [b]boss affix[/b] on top of its normal affixes — on any base, with a quality roll of ×1.0–1.6. The name names the boss ('… of the Slime God'). At most one boss affix per item; rerolling at the smithy keeps it.
Two possible boss affixes per boss (base values):
• [b]Bear:[/b] +10% damage below 50% own HP · +4 strength
• [b]Slime God:[/b] heals 4% max HP when defeating an enemy · poison damage (weapon)
• [b]Golem:[/b] 6% less damage taken · +5 armor
• [b]Troll:[/b] heals 2% max HP at turn start (not while burning/poisoned) · +4 vitality
• [b]Cultist:[/b] 4% max MP when defeating an enemy · 5% MP saving
• [b]Necromancer:[/b] heals for 4% of damage dealt · dark damage (weapon)
• [b]Shadow Beast:[/b] +10% damage against targets below 50% HP · heals for 3% of damage dealt
• [b]Master of Death:[/b] +12% damage against targets below 50% HP · heals 3% max HP when defeating an enemy
• [b]Cursed Buck:[/b] +12% damage below 50% own HP · 4% less damage taken
• [b]Witch Mistress:[/b] reflects 8% of damage taken · 3% max MP when defeating an enemy
• [b]Demon King:[/b] reflects 10% of damage taken · fire damage (weapon)
• [b]Crystal Queen:[/b] reflects 6% of damage taken · 5% MP saving
• [b]Ash Colossus:[/b] 5% less damage taken · fire damage (weapon)
Caps across all equipment: damage per kind +40%, less damage taken 25%, healing on defeat, life steal and MP on defeat 15% each, regeneration 6%, reflection 30%."},

	{"cat": &"items", "t_de": "Waffenarten & Besonderheiten", "t_en": "Weapon types & traits",
	"b_de": "Jede Waffe hat eine [b]Besonderheit[/b], die bei JEDEM Waffenangriff wirkt (auch in deinen Skills):\n• [b]Schwert:[/b] 20% Parade — der Treffer wird abgewehrt, die Hälfte geht zurück\n• [b]Dolch:[/b] trifft immer [b]doppelt[/b] (je 60%) — ideal für Gift, Blutung und Krits; ein zweiter Dolch wandert in die Nebenhand\n• [b]Axt:[/b] höchster Grundschaden und [b]doppelter Schaden[/b], danach erschöpft — der nächste eigene Zug fällt aus (Unermüdlich hebt das auf)\n• [b]Knüppel/Hammer:[/b] 15% Betäubung bei jedem Treffer; Stumpf knackt Platte\n• [b]Bogen:[/b] 15% Schwachstellen-Chance (+Glück/3) — Schwachstelle ×2, mit Krit [b]VOLLTREFFER ×4[/b]\n• [b]Armbrust:[/b] Bolzen durchschlägt {armbrust_durchschlag}% Rüstung und trifft einen zweiten Gegner mit 40%\n• [b]Offensivstab:[/b] Element-Signaturen (Brand, Frost, Gift …) +50%\n• [b]Heiligstab:[/b] Heilung +50%\n• [b]Schild (Nebenhand):[/b] 25% Block\n• [b]Köcher:[/b] Nebenhand zu Bogen/Armbrust (+Schaden)\n[b]Element-Rider-Affixe[/b] („Loderndes …\"): jeder Waffenhieb trägt zusätzlich Elementschaden mit voller Signatur.",
	"b_en": "Every weapon has a [b]trait[/b] that applies to EVERY weapon attack (in your skills too):\n• [b]Sword:[/b] 20% parry — the hit is deflected, half of it goes back\n• [b]Dagger:[/b] always hits [b]twice[/b] (60% each) — great for poison, bleed and crits; a second dagger goes to the off-hand\n• [b]Axe:[/b] highest base damage and [b]double damage[/b], then exhausted — your next turn is skipped (Tireless removes this)\n• [b]Club/hammer:[/b] 15% stun on every hit; blunt cracks plate\n• [b]Bow:[/b] 15% weak spot chance (+luck/3) — weak spot ×2, with a crit [b]FULL HIT ×4[/b]\n• [b]Crossbow:[/b] bolts pierce {armbrust_durchschlag}% armor and hit a second enemy for 40%\n• [b]Offensive staff:[/b] element signatures (burn, frost, poison …) +50%\n• [b]Holy staff:[/b] healing +50%\n• [b]Shield (off-hand):[/b] 25% block\n• [b]Quiver:[/b] off-hand companion for bow/crossbow (+damage)\n[b]Element rider affixes[/b] (\"Blazing …\"): every weapon hit carries extra elemental damage with full signature."},

	{"cat": &"items", "t_de": "Rüstung, Roben & Item-Level", "t_en": "Armor, robes & item level",
	"b_de": "Brustrüstung nach Gewicht und Zweck: [b]Leicht[/b] (Leder, +Tempo) · [b]Mittel[/b] (Kette) · [b]Schwer[/b] (Platte, +VIT) · [b]Schadensrobe[/b] (+INT, +Zauberkraft) · [b]Heilrobe[/b] (+SPI) · [b]Kampfrobe[/b] (dazwischen). Helm/Handschuhe/Stiefel je leicht oder schwer. Zauberkraft zählt aus der GESAMTEN Ausrüstung (Stab + Robe + Fokus stapeln).\n[b]Item-Level = Gegnerstufe der Ebene, auf der es fällt:[/b] Kampfwerte wachsen +13% pro Level — endlos. Ein Stufe-15-Schwert schlägt ein Stufe-2-Schwert deutlich; Gear bleibt auf jeder Stufe relevant.\nDas Inventar zeigt zu jedem Item den direkten Vergleich mit dem Ausgerüsteten.\n[b]Taschen:[/b] höchstens 300 Teile, angelegte Ausrüstung zählt nicht mit. Passt neue Beute nicht mehr hinein, wartet sie, bis wieder Platz ist — oder sie bleibt liegen. Gold und Materialien kommen immer an.",
	"b_en": "Body armor by weight and purpose: [b]light[/b] (leather, +speed) · [b]medium[/b] (chain) · [b]heavy[/b] (plate, +VIT) · [b]damage robe[/b] (+INT, +spell power) · [b]healing robe[/b] (+SPI) · [b]battle robe[/b] (in between). Helmet/gloves/boots come in light or heavy. Spell power counts from your ENTIRE equipment (staff + robe + focus stack).\n[b]Item level = enemy tier of the floor it drops on:[/b] combat values grow +13% per level — endlessly. A tier-15 sword clearly beats a tier-2 sword; gear stays relevant at every tier.\nThe inventory shows a direct comparison with your equipped item.\n[b]Bags:[/b] at most 300 items; equipped gear does not count. If new loot no longer fits, it waits until there is room again — or it is left behind. Gold and materials always arrive."},

	# ============================== HELDEN =================================
	{"cat": &"helden", "t_de": "Attribute & abgeleitete Werte", "t_en": "Attributes & derived stats",
	"b_de": "• [b]Stärke:[/b] physischer Schaden (Waffennutzung)\n• [b]Intelligenz:[/b] Zauberschaden\n• [b]Vitalität:[/b] HP = 20 + VIT×8\n• [b]Geist:[/b] MP = 10 + SPI×5, Beschwörungs-HP, stärkere Support-Effekte (Schild, Regeneration, Mana-Fluss, Wappnen — alle in Prozent: bis ×2, abnehmender Ertrag) und Heilung (bis ×2, abnehmender Ertrag)\n• [b]Geschick:[/b] Tempo (Zugreihenfolge)\n• [b]Glück:[/b] Krit-Chance (flacht ab) und mehr Beute\nAlle Helden starten identisch: Level 1, überall 5 Punkte. [b]Es gibt keine Klassen[/b] — die Rolle entsteht aus Statuspunkten, Skill-Bausteinen und Ausrüstung.",
	"b_en": "• [b]Strength:[/b] physical damage (weapon use)\n• [b]Intelligence:[/b] spell damage\n• [b]Vitality:[/b] HP = 20 + VIT×8\n• [b]Spirit:[/b] MP = 10 + SPI×5, summon HP, stronger support effects (shield, regen, mana flow, brace — all percentages: up to ×2, diminishing returns) and healing (up to ×2, diminishing returns)\n• [b]Agility:[/b] speed (turn order)\n• [b]Luck:[/b] crit chance (levels off) and more loot\nAll heroes start identical: level 1, 5 points everywhere. [b]There are no classes[/b] — your role emerges from stat points, skill blocks and equipment."},

	{"cat": &"helden", "t_de": "Level, XP & Party", "t_en": "Levels, XP & party",
	"b_de": "XP gibt es für Kampfsiege — sie wird [b]auf die Helden im Kampf geteilt[/b] (Gefallene bekommen ihren Anteil trotzdem). [b]Nachzügler-Bonus:[/b] Haben die Helden unterschiedliche Level, bekommt der niedrigste die Hälfte, die anderen teilen sich den Rest. [b]Bank-Helden[/b] trainieren mit (10 % der Kampf-XP) bis 5 Level unter den Schwächsten der Party — oder in der Taverne sofort gegen Gold. Für wiedergeborene Helden kostet dieses Training für jedes Level unter 100 je Wiedergeburt das Zehnfache; ab Level 100 gilt der Grundpreis. Helden auf der Bank bekommen keinen Kampf-Anteil. Gegner unter deinem Level geben weniger XP (−8 % je Level, min. 10 %), stärkere mehr (+5 % je Level, max. +50 %). Kein Level-Cap! Jeder Level-Up: [b]5 freie Statuspunkte[/b], [b]2 Waffen-Skillpunkte[/b] (+1 auf Level 50 und 100, siehe Waffentechniken) + volle Heilung. Skill-Slots: 1 + Level/5.\nDie Party wächst in der [b]Taverne[/b] — dort erstellst du bis zu 10 eigene Helden (Name, Porträt, Startwaffe), kostenlos. Maximal 4 sind aktiv; der Rest wartet auf der [b]Bank[/b] und ist jederzeit tauschbar (abgelegte Helden machen Platz für Co-op-Gäste). Jeder Held startet identisch — nur die gewählte Startwaffe (Schwert & Schild, Dolche, Bogen, Stäbe …) und ihr Start-Skill geben eine Richtung; die Werte stehen bei der Auswahl dabei.\n[b]Nach dem Kampf:[/b] HP und MP bleiben, wie sie am Kampfende sind; Gefallene bleiben gefallen, bis sie wiederbelebt werden (Belebungstrank, Wiederbeleben — auch als Feldzauber im Inventar). Brand, Gift und Blutung bleiben und ticken beim Laufen im Dungeon etwa alle 2 Sekunden weiter, außerhalb des Kampfs aber nie bis unter 1 HP. [b]Feldzauber[/b] (Inventar » Tränke & Feldzauber): Skills mit Form Verbündeter, Aura oder Selbst, die heilen oder kurieren — Heilig-Heilung (Vollheilung mit MP nach Bedarf), Reinigen, Wiederbeleben, Lebensgabe, Innere Ruhe — wirken auch außerhalb des Kampfs, zu den normalen MP-Kosten; ohne Wirkung (volle HP, nichts zu kurieren) lassen sie sich nicht wirken. Voll geheilt wird beim Start eines Laufs, beim Ende eines Laufs (Rückkehr aus dem Rastlager, Niederlage, Dungeon verlassen) und bei jedem Level-Up. Heil- und Manaschreine geben 40 %. Kein Permadeath: Eine Niederlage beendet den Lauf — XP und Beute bleiben, Karten aus dem Lager ebenfalls (die Karte eines Streifzugs nicht); es geht zurück in die Stadt.",
	"b_en": "XP is earned from won battles — it is [b]split among the heroes in the fight[/b] (the fallen still get their share). [b]Catch-up bonus:[/b] if levels differ, the lowest hero gets half and the others share the rest. [b]Benched heroes[/b] train along (10% of battle XP) up to 5 levels below the party's weakest — or instantly for gold at the tavern. For reborn heroes, this training costs ten times as much per rebirth for each level below 100; from level 100 the base price applies. Benched heroes get no share of battle XP. Enemies below your level give less XP (−8% per level, min. 10%), stronger ones more (+5% per level, max. +50%). No level cap! Every level-up: [b]5 free stat points[/b], [b]2 weapon skill points[/b] (+1 at levels 50 and 100, see weapon techniques) + full heal. Skill slots: 1 + level/5.\nYour party grows at the [b]tavern[/b] — create up to 10 heroes of your own there (name, portrait, starting weapon), free of charge. Up to 4 are active; the rest waits on the [b]bench[/b], swappable anytime (benched heroes make room for co-op guests). Every hero starts identical — only the chosen starting weapon (sword & shield, daggers, bow, staves …) and its starter skill set a direction; stats are shown during selection.\n[b]After battle:[/b] HP and MP stay as they are at the end of the fight; fallen heroes stay down until revived (revival potion, revive — also as a field spell in the inventory). Burn, poison and bleeding remain and keep ticking about every 2 seconds while you walk in the dungeon, but outside of battle never below 1 HP. [b]Field spells[/b] (inventory » potions & field spells): skills with form ally, aura or self that heal or cure — holy healing (full heal with MP as needed), cleanse, revive, life gift, inner calm — also work outside of battle, at their normal MP cost; without an effect (full HP, nothing to cure) they cannot be cast. The party is fully healed when a run starts, when a run ends (return from the rest camp, defeat, leaving the dungeon) and on every level-up. Healing and mana shrines restore 40%. No permadeath: a defeat ends the run — XP and loot are kept, and so are maps from storage (a Foray's map is not); you return to town."},

	{"cat": &"helden", "t_de": "Skill-Bausteine (die Werkstatt)", "t_en": "Skill blocks (the workshop)",
	"b_de": "Statt fertiger Skills baust du deine eigenen aus Klötzen. Es gibt [b]keine fertigen Muster[/b] wie Hagel, Salve oder Kettenblitz — die baust du selbst:\n• [b]Quelle[/b] (Pflicht): [b]Waffenangriff[/b] (1 MP + 3% deiner Max-MP — auf jedem Level ~25 Hiebe pro Leiste, nutzt die Besonderheit deiner Waffe) oder [b]Zauber[/b] (3 MP + 15% INT, Heilung, Support, volle Element-Signatur). Beide = Hybrid. [b]Körper[/b] (ab Level 3, MP wie Waffenangriff): gegen Gegner ein stumpfer Treffer aus Max-HP + Rüstung, mit Selbst/Verbündeter/Aura nur Effekte, die mit VIT statt SPI skalieren. Körper lässt sich mit keiner anderen Quelle kombinieren.\n• [b]Nur mit Quelle:[/b] Schutzwall, Deckung, Provozieren, Eiserne Abwehr, Lebensgabe, Innere Ruhe und Zorn gehen nur mit Körper · Manaraub und Rückschlag nur mit Waffenangriff · Wiederbeleben, Schweigen und Zauberspiegel nur mit Zauber.\n• [b]Element[/b], [b]Form[/b] (Alle Gegner, Verbündeter, Aura, Selbst, Beschwörung), [b]Effekte[/b] (wirken aufs Ziel — oder mit Figuren-Marke auf dich, die Party bzw. alle Gegner)\n• [b]Zusatztreffer[/b] (stapelbar): +1 Treffer, alle Treffer teilen sich den Schaden (+15% je Zusatztreffer). Mit [b]Zufallsziel[/b] = Hagel, mit [b]Wechselziel[/b] = Fächer/Kette, mit [b]Überschlag[/b] trifft überschüssiger Schaden den Nächsten.\n• [b]Eigenschaften mit Preis:[/b] Präzision (+30% Krit, −10% Schaden), Wucht (×1,5, handelt zuletzt), Flinkheit (handelt zuerst, −25%), Aufladen (nächster Zug, ×2), Sparsam, Blutpreis (HP statt MP), Alles oder nichts (Krit ×3, sonst nichts), [b]Vollheilung[/b] (heilt bis voll und kostet so viel MP wie nötig — Heil-Boni zählen; reicht das Mana nicht, gehen alle MP drauf und es wird so viel geheilt wie möglich)\n• [b]Kombos:[/b] Ausnutzen (gegen Betäubte/Verlangsamte), Entzünden (gegen Brennende, löscht den Brand), Nachsetzen (wenn ein Verbündeter es schon traf), Hinrichtung, Rache …\n[b]Treffer-Arten:[/b] Krit ×1,5 · Schwachstelle ×2 · beides = [b]VOLLTREFFER ×4[/b].\n[b]Bauregeln:[/b] Sockel — 3 zu Beginn, +1 auf Level 8, 18, 30, 50 und nach der ersten Wiedergeburt (max. 8). Jeder Klotz nur einmal (außer Zusatztreffer); [b]◆[/b] = nur einer seiner Gruppe (z.B. eine Krit-Chance, ein Zeitpunkt); [b]★ Kern[/b] = höchstens einer pro Skill. Verstärker [b]multiplizieren[/b] die MP-Kosten.\n[b]Kette:[/b] Die Klötze liegen in fester Reihenfolge — Quelle, Form, Element, Effekte, Eigenschaften. Die Quelle ist das Startstück; ihre Nase (Waffe eckig oben, Zauber rund in der Mitte, Körper spitz unten) läuft durch die ganze Kette. Die Kerben links an einem Klotz zeigen, an welchen Quellen er geht. Klick oder E setzt einen Klotz an seine Stelle, Ziehen legt ihn auf einen bestimmten Sockel. In der Bibliothek sind passende Klötze hell, unpassende abgedunkelt. Skills in alter Reihenfolge sind markiert; „Reparieren“ sortiert sie, die Wirkung ändert sich dadurch nicht.\n[b]Freischaltung:[/b] Universelle Klötze kommen übers [b]Charakter-Level[/b] — bis Level 20 jedes Level einer, danach seltener. Waffen-Klötze kommen übers Waffen-Training. Die Vorlagen in der Werkstatt zeigen Beispiel-Bauten.
[b]Rezeptbuch:[/b] Speichere beliebig viele Bauten („Ins Buch“) und tausche sie jederzeit in einen Slot — in den Kampf gehen nur die Slot-Skills. Umbauen geht überall außer im Kampf, auch mitten im Dungeon (Taste K).",
	"b_en": "Instead of ready-made skills you build your own from blocks. There are [b]no ready-made patterns[/b] like hail, volley or chain lightning — you build them yourself:\n• [b]Source[/b] (required): [b]weapon attack[/b] (1 MP + 3% of your max MP — ~25 strikes per bar at any level, uses your weapon's trait) or [b]spell[/b] (3 MP + 15% INT, healing, support, full element signature). Both = hybrid. [b]Body[/b] (from level 3, MP like a weapon attack): against enemies a blunt blow from max HP + armor, with self/ally/aura effects only, scaling with VIT instead of SPI. Body cannot be combined with another source.\n• [b]Source-bound:[/b] bulwark, cover, taunt, iron guard, life gift, inner calm and wrath only work with body · mana drain and recoil only with a weapon attack · revive, silence and magic mirror only with a spell.\n• [b]Element[/b], [b]form[/b] (all enemies, ally, aura, self, summon), [b]effects[/b] (hit the target — or, with a figure badge, you, the party or all enemies)\n• [b]Extra hit[/b] (stackable): +1 hit, all hits share the damage (+15% per extra hit). With [b]random target[/b] = hail, with [b]switching target[/b] = fan/chain, with [b]overflow[/b] excess damage hits the next enemy.\n• [b]Traits with a price:[/b] precision (+30% crit, −10% damage), heft (×1.5, acts last), swiftness (acts first, −25%), charge up (next turn, ×2), frugal, blood price (HP instead of MP), all or nothing (crit ×3, otherwise nothing), [b]full heal[/b] (heals to full and costs as much MP as needed — healing bonuses count; if MP runs short, all MP is spent and it heals as much as possible)\n• [b]Combos:[/b] exploit (vs stunned/slowed), ignite (vs burning, consumes the burn), follow-up (if an ally already hit it), execution, vengeance …\n[b]Hit types:[/b] crit ×1.5 · weak spot ×2 · both = [b]FULL HIT ×4[/b].\n[b]Build rules:[/b] sockets — 3 at first, +1 at level 8, 18, 30, 50 and after the first rebirth (max 8). Each block once (except extra hit); [b]◆[/b] = only one of its group (e.g. one crit chance, one timing); [b]★ core[/b] = at most one per skill. Modifiers [b]multiply[/b] the MP cost.\n[b]Chain:[/b] blocks sit in a fixed order — source, form, element, effects, traits. The source is the starting piece; its tab (weapon square at the top, spell round in the middle, body pointed at the bottom) runs through the whole chain. The notches on a block's left side show which sources it works with. Click or E puts a block in its place, dragging drops it onto a specific socket. In the library, fitting blocks are bright, the others dimmed. Skills in the old order are marked; \"Repair\" sorts them without changing what they do.\n[b]Unlocks:[/b] universal blocks come from [b]character level[/b] — one per level up to 20, rarer after that. Weapon blocks come from weapon training. The workshop templates show example builds.
[b]Recipe book:[/b] save as many builds as you like (\"To book\") and swap them into a slot at any time — only slotted skills go into battle. Rebuild anywhere except in battle, even mid-dungeon (key K)."},

	# ============================== HUB ====================================
	{"cat": &"hub", "t_de": "Die Stadt", "t_en": "The town",
	"b_de": "Die Stadt ist das Zentrum zwischen den Dungeons. Der erste Held läuft mit WASD oder per Mausklick über den Platz; vor einem Ort öffnet [E] (oder ein Klick aufs Schild), was dahinter liegt:\n• [b]Portal:[/b] das Kartenlager; davor zeigt es den letzten Lauf mit Ausgang und Bilanz. Einen laufenden Dungeon gibt es in der Stadt nicht: Den Dungeon zu verlassen beendet den Lauf.\n• [b]Lagerfeuer:[/b] Skill-Werkstatt oder Ausrüstung & Inventar.\n• [b]Taverne, Händler & Alchemist, Schmiede:[/b] ihre Menüs.\n[b]Esc[/b] öffnet das Stadt-Menü: Lexikon, Speichern, Hauptmenü (Titelbildschirm mit Spielständen, Co-op, Optionen und Beenden). Zurück aus einem Menü steht der Held vor dem Ort, aus dem er kam; aus dem Dungeon kommt er am Portal an. Ein neues Spiel beginnt in der Taverne mit dem ersten Helden.
Im [b]Co-op[/b] laufen alle Spieler gemeinsam über den Platz des Hosts; wer ein Gebäude betritt, steht für die anderen mit dessen Namen vor der Tür. Händler, Schmiede, Taverne und Lagerfeuer nutzen jeweils den eigenen Spielstand. Die Karten öffnet der Host — Gäste treten am Portal seinem Dungeon bei.",
	"b_en": "The town is the hub between dungeons. Your first hero walks across the square with WASD or by mouse click; in front of a place, [E] (or a click on the sign) opens what lies behind it:\n• [b]Portal:[/b] map storage; before that it shows the last run with its outcome and summary. There is no dungeon in progress while in town: leaving the dungeon ends the run.\n• [b]Campfire:[/b] skill workshop or equipment & inventory.\n• [b]Tavern, merchant & alchemist, smithy:[/b] their menus.\n[b]Esc[/b] opens the town menu: encyclopedia, save, main menu (title screen with save slots, co-op, options and quit). Back from a menu, you stand in front of the place you left; coming from a dungeon, you arrive at the portal. A new game starts at the tavern with the first hero.
In [b]co-op[/b] all players walk the host's square together; whoever enters a building stands at its door with its name for the others. Merchant, smithy, tavern and campfire each use your own save. The host opens the maps — guests join the host's dungeon at the portal."},
	{"cat": &"hub", "t_de": "Materialien, Alchemist & Schmiede", "t_en": "Materials, alchemist & smithy",
	"b_de": "Gegner und Truhen droppen [b]Materialien[/b]:
• [b]Kräuter & Salze[/b] (Heilkraut, Manablüte, Reinigungssalz) » [b]Alchemist:[/b] Tränke brauen. Tränke heilen % ODER flach — der höhere Wert zählt.
• [b]Werkstoffe[/b] Erz, Leder, Kristall in 5 Stufen — [b]Eisen, Stahl, Mithril, Adamant, Sternen[/b]. Welche Stufe droppt, bestimmt die Kartenstufe (Stahl ab 8, Mithril ab 18, Adamant ab 32, Sternen ab 50); Bosse liefern manchmal schon die nächste.
• [b]Runen[/b] (selten von Bossen): garantieren beim Schmieden mindestens Selten, Episch oder Legendär.
[b]Schmiede:[/b] Reiter je Art (Nahkampf, Fernkampf, Stäbe, Nebenhand, Rüstung, Schmuck). Du wählst nur [b]Werkstoff, Item-Level und optional eine Rune[/b] — welche Basis, Rarität und Affixe herauskommen, ist Zufall. Höheres Level kostet mehr Gold (eine Stufe tiefer schmieden spart). Edlere Werkstoffe erlauben höhere Level und erhöhen die CHANCE auf seltene Stücke, garantieren aber nichts. Dazu [b]Affixe neu würfeln[/b].
[b]Händler:[/b] Tränke, Kräuter und Werkstoffe der Eisen-Stufe; [b]Ausrüstung[/b] gegen Gold: Art wählen, Level ≈ Party-Schnitt, sonst Zufall — teurer als die Schmiede. Gekaufte und gebraute Tränke liegen im Vorrat (siehe „Tränke: Vorrat & Inventar der Helden“).",
	"b_en": "Enemies and chests drop [b]materials[/b]:
• [b]Herbs & salts[/b] (healing herb, mana blossom, purifying salt) » [b]alchemist:[/b] brew potions. Potions heal % OR flat — the higher value counts.
• [b]Materials[/b] ore, leather, crystal in 5 tiers — [b]iron, steel, mithril, adamant, star[/b]. The map tier decides which drops (steel from 8, mithril from 18, adamant from 32, star from 50); bosses sometimes drop the next one.
• [b]Runes[/b] (rare boss drops): guarantee at least rare, epic or legendary when forging.
[b]Smithy:[/b] tabs per kind (melee, ranged, staves, off-hand, armor, jewelry). You only choose [b]material, item level and optionally a rune[/b] — base, rarity and affixes are luck. Higher levels cost more gold (forging a level lower saves). Finer materials allow higher levels and raise the CHANCE of rare pieces but guarantee nothing. Plus [b]reroll affixes[/b].
[b]Merchant:[/b] potions, herbs and iron-tier materials; [b]equipment[/b] for gold: pick the kind, level ≈ party average, the rest is luck — pricier than the smithy. Bought and brewed potions go to the stock (see \"Potions: stock & hero inventory\")."},

	{"cat": &"hub", "t_de": "Tränke: Vorrat & Inventar der Helden", "t_en": "Potions: stock & hero inventory",
	"b_de": "[b]Vorrat:[/b] Händler und Alchemist füllen den Vorrat. Er ist unbegrenzt und liegt in der Stadt.\n[b]Inventar:[/b] Jeder Held hat ein eigenes Inventar mit 10 Plätzen. Ein Platz fasst einen Trank; hinein passen nur Verbrauchsgüter (Tränke, Elixiere, Kuren), keine Ausrüstung und keine Materialien. Die Startausstattung (3 Heiltränke, 1 Manatrank) trägt der erste Held. Auf der Bank und bei der Wiedergeburt behält ein Held sein Inventar.\n[b]Umpacken[/b] (Inventar » Tränke & Feldzauber): Zwischen Vorrat und Inventaren nur in der Stadt — „In Inventar legen“ steckt einen Trank beim in der Heldenleiste gewählten Helden ein, „Zurück in den Vorrat“ legt ihn ab. Zwischen den Helden lassen sich Tränke überall geben, auch im Dungeon und auch von und an Gefallene.\n[b]Im Dungeon[/b] zählen nur die Inventare; der Vorrat ist dort nicht erreichbar. Außerhalb des Kampfs wirkt ein Trank aus dem Inventar eines beliebigen Helden auf den gewählten Helden; ohne Wirkung (volle HP, nichts zu kurieren) lässt er sich nicht benutzen.\n[b]Im Kampf[/b] nutzt ein Held im eigenen Zug nur Items aus dem eigenen Inventar, auf sich oder einen Verbündeten. Ist sein Inventar leer, ist der Befehl „Item“ gesperrt. Gefallene nutzen nichts.\n[b]Co-op:[/b] Der Held eines Gasts bringt sein Inventar mit; der Vorrat bleibt im eigenen Spielstand.",
	"b_en": "[b]Stock:[/b] merchant and alchemist fill the stock. It is unlimited and stays in town.\n[b]Inventory:[/b] every hero has an inventory of their own with 10 slots. One slot holds one potion; only consumables fit (potions, elixirs, cures), no equipment and no materials. The starting supplies (3 healing potions, 1 mana potion) are carried by the first hero. On the bench and through rebirth a hero keeps their inventory.\n[b]Repacking[/b] (inventory » potions & field spells): between stock and inventories only in town — \"Put in inventory\" gives a potion to the hero selected in the hero bar, \"Back to stock\" puts it away. Between heroes, potions can be handed over anywhere, in the dungeon too, and from and to fallen heroes.\n[b]In the dungeon[/b] only the inventories count; the stock is out of reach there. Outside of battle, a potion from any hero's inventory works on the selected hero; without an effect (full HP, nothing to cure) it cannot be used.\n[b]In battle[/b] a hero uses only items from their own inventory on their own turn, on themselves or an ally. If the inventory is empty, the \"Item\" command is locked. Fallen heroes use nothing.\n[b]Co-op:[/b] a guest's hero brings their inventory along; the stock stays in the guest's own save."},

	{"cat": &"hub", "t_de": "Mini-Medaillen", "t_en": "Mini medals",
	"b_de": "Seltene Sammelmünzen: 12% Chance in jeder Truhe, GARANTIERT in Risiko-Truhen und Tresoren, 30% bei Boss-Siegen.
Beim Händler eintauschbar:
• 3 Medaillen » Schmiede-Paket (je 3× Erz, Leder, Kristall)
• 5 Medaillen » Wunsch-Karte auf Party-Schnitt
• 8 Medaillen » garantiert EPISCHES Item
Jede Truhe ist damit eine zweite Lotterie.
[b]Medaillen-Stufen:[/b] Für insgesamt GESAMMELTE Medaillen (Ausgeben zählt nicht dagegen) gibt es beim Händler je Stufe eine feste Belohnung: 5 » +5 Kartenlager-Plätze, 10 » Rune der Pracht, 20 » Schatzkarte, 30 » Rune der Regelbrecher, 50 » Rune der Legenden, 75 » +5 Plätze, 100 » Rune der Regelbrecher, danach alle 50 eine Rune der Regelbrecher.",
	"b_en": "Rare collectible coins: 12% chance in every chest, GUARANTEED in risk chests and vaults, 30% on boss victories.
Exchange at the merchant:
• 3 medals » smithing bundle (3× ore, leather, crystal each)
• 5 medals » wish map at party average
• 8 medals » guaranteed EPIC item
Every chest becomes a second lottery.
[b]Medal tiers:[/b] medals COLLECTED in total (spending does not count against it) unlock one fixed reward per tier at the merchant: 5 » +5 map storage slots, 10 » Rune of Splendor, 20 » treasure map, 30 » Rule-breaker Rune, 50 » Rune of Legends, 75 » +5 slots, 100 » Rule-breaker Rune, then one Rule-breaker Rune every 50."},

	{"cat": &"hub", "t_de": "Co-op (mit Freunden spielen)", "t_en": "Co-op (play with friends)",
	"b_de": "Im Hauptmenü unter [b]Co-op[/b] öffnest du deine Welt (Host) oder trittst per IP bei (LAN oder Internet; der Host versucht die Portfreigabe automatisch per UPnP — klappt das nicht, Port 7777/UDP manuell freigeben).
[b]Der Gast bringt seinen eigenen Helden mit[/b] (aus dem eigenen Spielstand) — er belegt beim Host einen freien Party-Slot, pro Gast einer. Der Held wird NIE im Spielstand des Hosts gespeichert.
[b]Karten:[/b] Öffnet der Host eine Karte, erscheint bei allen Gästen „Karte von (Name) — joinen“. Gäste laufen frei durch den Dungeon (gleiches Layout), Mitspieler sind mit Namen sichtbar.
[b]Truhen, Schreine, Opfersteine, Risiko-Truhen und Tresore gibt es für jeden Spieler einzeln:[/b] Jeder öffnet und benutzt sie selbst und bekommt eigene Beute, ohne sie den anderen wegzunehmen. Ein Mimic startet einen gemeinsamen Kampf.
[b]Kämpfe:[/b] Berührt ein Spieler einen Gegner, wird jeder auf DERSELBEN Ebene mit hineingezogen; jeder wählt die Befehle seines Helden selbst, auch Tränke aus dem Inventar seines Helden. Wer woanders ist, bleibt außen vor.
[b]Flucht:[/b] Geflohen wird nur, wenn ALLE Spieler im selben Zug Fliehen wählen — dann gilt die normale Fluchtchance.
[b]Abstimmung:[/b] Treppe nach unten und Bossangriff entscheiden alle Spieler auf der Ebene gemeinsam, das Verlassen des Dungeons durch den Host alle Spieler im Dungeon. Ein „Nicht bereit“ beendet die Abstimmung. Wer allein auf der Ebene ist, entscheidet allein.
[b]Beute:[/b] Mitkämpfende Gäste nehmen XP, Gold, Items und Materialien mit nach Hause, dazu eigene Schatzkarten, nach dem Boss eine eigene Belohnungskarte und eigene Boss-Medaillen.",
	"b_en": "In the main menu under [b]Co-op[/b] you open your world (host) or join via IP (LAN or internet; the host tries UPnP port forwarding automatically — if that fails, forward port 7777/UDP manually).
[b]The guest brings their own hero[/b] (from their own save) — it takes a free party slot on the host's side, one per guest. The hero is NEVER saved into the host's save file.
[b]Maps:[/b] When the host opens a map, every guest sees \"Map from (name) — join\". Guests roam the dungeon freely (same layout), teammates are visible with names.
[b]Chests, shrines, sacrifice stones, risk chests and vaults exist for every player separately:[/b] everyone opens and uses them on their own and gets their own loot without taking it from the others. A mimic starts a shared battle.
[b]Battles:[/b] when a player touches an enemy, everyone on the SAME floor is pulled in; each player picks the commands for their own hero, including potions from that hero's inventory. Anyone elsewhere stays out.
[b]Fleeing:[/b] the party only flees if ALL players choose Flee in the same turn — then the normal flee chance applies.
[b]Votes:[/b] taking the stairs down and attacking the boss are decided by all players on the floor; the host leaving the dungeon by all players in the dungeon. One 'Not ready' ends the vote. A player alone on a floor decides alone.
[b]Loot:[/b] Fighting guests take XP, gold, items and materials home, plus their own treasure maps, their own reward map after the boss and their own boss medals."},

	{"cat": &"hub", "t_de": "Händler-Aufträge & Kartenlager", "t_en": "Merchant orders & map storage",
	"b_de": "Der Händler bietet [b]3 rotierende Aufträge:[/b] Materialien liefern, N Gegner besiegen, eine Biom-Karte (Mindeststufe) abschließen, N Gegner eines [b]Grundtyps[/b] besiegen, Elite-Gegner mit einem bestimmten [b]Merkmal[/b] besiegen (ab Party-Schnitt 3, Champions zählen mit), eine [b]Eigenheit[/b] auslösen (je Gegner einmal pro Kampf; nur bekannte Eigenheiten oder solche aus Biomen um den Party-Schnitt) und einen bestimmten [b]Boss[/b] eines Bioms ab einer Mindeststufe besiegen (ab Party-Schnitt 3). Ziele kommen aus den Biomen, deren Karten es um den Party-Schnitt gibt. Der Fortschritt zählt automatisch, nur gewonnene Kämpfe im Dungeon zählen. Belohnungen: Gold, Material-Pakete oder eine [b]Wunsch-Karte[/b] mit garantiertem Biom (Stufe = Party-Schnitt) — auch außerhalb des Biom-Fensters!\n[b]Karten-Raritäten:[/b] Magisch/Selten/Episch/Legendär = +1 bis +2 Gegnerstufen, bis ×2 Beute und ×1,5 XP auf ALLEN Gegnern der Karte (farbig im Lager).
Das [b]Kartenlager[/b] fasst 25 Karten (gegen Gold erweiterbar, +5 pro Ausbau). Ist es voll, verfallen neue Belohnungskarten — Lager-Management gehört zum Spiel. Karten sind löschbar. [b]★ Favoriten[/b] stehen oben und sind vor dem Löschen geschützt; das [b]Archiv[/b] (15 Plätze) bewahrt besondere Farm-Karten auf, ohne Lagerplatz zu belegen — betreten geht auch von dort.
Ganz oben steht immer der [b]Streifzug[/b]: Jedes Betreten würfelt eine neue Karte auf dem Party-Durchschnitt; er belegt keinen Lagerplatz und lässt sich nicht löschen. [b]Alle löschen[/b] entfernt alle Lagerkarten außer Favoriten, das Archiv bleibt.",
	"b_en": "The merchant offers [b]3 rotating orders:[/b] deliver materials, defeat N enemies, complete a biome map (minimum tier), defeat N enemies of a [b]base type[/b], defeat elite enemies with a specific [b]trait[/b] (from party average 3, champions count too), trigger an enemy [b]trait[/b] (once per enemy per battle; only known traits or those from biomes around the party average) and defeat a specific [b]boss[/b] of a biome from a minimum tier (from party average 3). Targets come from the biomes whose maps exist around the party average. Progress counts automatically; only battles won in a dungeon count. Rewards: gold, material bundles or a [b]wish map[/b] with a guaranteed biome (tier = party average) — even outside its biome window!\n[b]Map rarities:[/b] magic/rare/epic/legendary = +1 to +2 enemy tiers, up to ×2 loot and ×1.5 XP on ALL enemies of the map (colored in storage).
The [b]map storage[/b] holds 25 maps (expandable for gold, +5 per upgrade). When full, new reward maps are lost — storage management is part of the game. Maps can be deleted. [b]★ Favorites[/b] are listed first and protected from deletion; the [b]archive[/b] (15 slots) keeps special farming maps without using storage — you can enter them from there too.
The [b]Foray[/b] always sits at the top: every entry rolls a new map at the party's average level; it uses no slot and can't be deleted. [b]Delete all[/b] removes every stored map except favorites; the archive stays."},

	{"cat": &"kampf", "t_de": "Fliehen", "t_en": "Fleeing",
	"b_de": "Die Aktion [b]Fliehen[/b] beendet den Kampf ohne Sieg oder Niederlage: keine XP, keine Beute, der Gegner bleibt im Dungeon stehen (mit kurzer Schonfrist, bis die Party auf Abstand ist). Mimics verschwinden samt Truhe.
Die Fluchtchance kommt aus dem [b]Geschick-Vergleich[/b] (Ø Party vs. Ø Gegner): 50% Basis, ±3% pro Punkt Unterschied, begrenzt auf 25–95%.
Misslingt die Flucht, ist der Zug verbraucht — die Gegner schlagen zu.
[b]Vor Bossen gibt es kein Entkommen[/b] — der Fliehen-Knopf fehlt dort komplett.",
	"b_en": "The [b]flee[/b] action ends the battle without victory or defeat: no XP, no loot, the enemy stays in the dungeon (with a short grace period until the party gains distance). Mimics vanish along with their chest.
The escape chance comes from the [b]agility comparison[/b] (party avg. vs. enemy avg.): 50% base, ±3% per point of difference, clamped to 25–95%.
If the attempt fails, the turn is spent — the enemies strike.
[b]There is no escape from bosses[/b] — the flee button is absent there."},

	{"cat": &"helden", "t_de": "Waffentechniken", "t_en": "Weapon techniques",
	"b_de": "Das [b]Waffen-Training[/b] (Skill-Werkstatt » Waffen-Training) schaltet Klötze frei, die zu einer Waffe passen und [b]nur mit ihr[/b] nutzbar sind (Schild über die Nebenhand): +2 Skillpunkte pro Level-Up (auf Level 50 und 100 je einer mehr — genau zwei volle Bäume bis Level 100), investiert pro Gattung (unumkehrbar, wie DQ9). Sie schreiben kein Angriffsmuster vor — du baust sie in deine Skills ein. ★ = Kern-Klotz.\n• [b]Schwert:[/b] Klingenwall, Duellstoß, Entwaffnen, Kampfruf (Party), Wachsamkeit, Schwertkunst, Riposte, Schutzhieb, Heldenmut, Duellmeister, ★ Klingentanz (Zusatztreffer ohne Verlust), ★ Meisterklinge (Krit ×2,5)\n• [b]Dolch:[/b] Giftklinge, Schattenschritt, Blutung, Meucheln (Krit ×2,5), Lähmgift, Schwachpunkt, Serienschlag (viele Treffer, jeder aufs selbe Ziel stärker: 10 % » 100 %, über Züge), Hinterhalt, Schattenmantel, ★ Todesstoß, Rauchbombe (alle Gegner), ★ Elementklinge\n• [b]Axt:[/b] Kopfspalter, Kampfrausch, Rüstungsspalter, Blutrausch, Unermüdlich (keine Erschöpfung), Klaffende Wunde, Kriegsschrei, Berserkerwut, Zorn, ★ Raserei\n• [b]Knüppel/Hammer:[/b] Betäuben, Rüstungsriss, Erschüttern, Benommenheit, Zermalmen, Betäuben II, Eisenhaut, Erdstoß (alle Gegner), ★ Rüstungsriss II\n• [b]Bogen:[/b] Markieren, Zielen, Lähmpfeil, Giftpfeil, Rückzug, Adlerauge, Manaraub, Sperrfeuer, Scharfschütze, ★ Meisterschuss (Volltreffer ×6)\n• [b]Armbrust:[/b] Netzbolzen, Panzerbrecher, Widerhaken, Kniender Schuss, Brandbolzen, Schwerer Bolzen, Markierbolzen, ★ Bolzenmeister\n• [b]Offensivstab:[/b] Effizienz, Arkanschild, Arkane Fessel, Fokussierung, Element-Fokus (Signatur ×2), Arkane Flut, Zauberspiegel, ★ Echo, ★ Arkane Entladung\n• [b]Heiligstab:[/b] Überheilung, Mana-Fluss, Schutzgebet, Vergebung, Segensaura, Heiliger Eifer, ★ Wiederbeleben\n• [b]Schild:[/b] Schutzwall, Deckung, Vergeltung, Schildstoß, Bastion, Standhaft, Eiserne Abwehr, Gegenwehr, ★ Schutzkuppel\n[b]Meisterschaft:[/b] Ein Baum auf 100 schaltet seine Rolle frei — sie kommt in den Meisterschafts-Slot und wirkt mit JEDER Waffe: Klingenmeister (+20 % Parade), Schattentänzer (ein Hieb mehr), Schlächter (×1,5 unter 50 % HP), Erdbrecher (+15 % Betäubung), Falkenauge (Krit ×2,5), Belagerer (+30 % Durchschlag), Erzmagier (Signaturen +50 %), Heiliger (Heilung +50 %), Festung (+25 % Block).\nDazu [b]%-Passive[/b] an den Zwischen-Schwellen (Waffenschaden, Krit, Zauberkraft, MP-Kosten, Rüstung) — aktiv, solange die Gattung geführt wird.",
	"b_en": "[b]Weapon training[/b] (skill workshop » weapon training) unlocks blocks that fit a weapon and can [b]only be used with it[/b] (shield via the off-hand): +2 skill points per level-up (one extra at levels 50 and 100 — exactly two full trees by level 100), invested per family (permanent, like DQ9). They don't dictate an attack pattern — you build them into your skills. ★ = core block.\n• [b]Sword:[/b] blade wall, duel thrust, disarm, rallying cry (party), vigilance, swordsmanship, riposte, guarding cut, valor, duel master, ★ blade dance (extra hits lose nothing), ★ master blade (crit ×2.5)\n• [b]Dagger:[/b] venom blade, shadow step, bleed, assassinate (crit ×2.5), paralytic venom, weak point, flurry (many hits, each on the same target stronger: 10% » 100%, across turns), ambush, shadow cloak, ★ death blow, smoke bomb (all enemies), ★ infused blade\n• [b]Axe:[/b] headsplitter, battle frenzy, armor splitter, bloodlust, tireless (no exhaustion), gaping wound, war shout, berserk rage, wrath, ★ frenzy\n• [b]Club/hammer:[/b] stun, armor break, rattle, daze, crush, stun II, iron skin, ground slam (all enemies), ★ armor break II\n• [b]Bow:[/b] mark, aim, crippling arrow, poison arrow, fall back, eagle eye, mana drain, covering fire, sharpshooter, ★ master shot (full hit ×6)\n• [b]Crossbow:[/b] net bolt, armor breaker, barbed bolt, kneeling shot, fire bolt, heavy bolt, marking bolt, ★ bolt master\n• [b]Offense staff:[/b] efficiency, arcane shield, arcane bind, concentration, element focus (signature ×2), arcane surge, magic mirror, ★ echo, ★ arcane discharge\n• [b]Holy staff:[/b] overheal, mana flow, prayer of shielding, absolution, aura of blessing, holy zeal, ★ revive\n• [b]Shield:[/b] bulwark, cover, retribution, shield bash, bastion, steadfast, iron guard, pushback, ★ shield dome\n[b]Mastery:[/b] a tree at 100 unlocks its role — it goes into the mastery slot and works with ANY weapon: blade master (+20% parry), shadow dancer (one more strike), butcher (×1.5 below 50% HP), earthbreaker (+15% stun), falcon eye (crit ×2.5), besieger (+30% pierce), archmage (signatures +50%), saint (healing +50%), fortress (+25% block).\nPlus [b]%-passives[/b] at the in-between thresholds (weapon damage, crit, spell power, MP cost, armor) — active while the family is wielded."},

	{"cat": &"helden", "t_de": "Wiedergeburt (ab Level 100)", "t_en": "Rebirth (from level 100)",
	"b_de": "Ab [b]Level 100[/b] steht im Waffen-Training die [b]Wiedergeburt[/b] bereit: Level, XP und Statuspunkte gehen zurück auf Level 1. [b]Waffen-Training, Meisterschaft, freie Skillpunkte, Skills, freigeschaltete Klötze und Ausrüstung bleiben[/b].\nJe Wiedergeburt: [b]+10 % auf alle Werte[/b] (Grundwerte und Ausrüstungs-Boni); nach der ersten Wiedergeburt +1 Sockel pro Skill.\nEin Leben bis Level 100 bringt 200 Skillpunkte (zwei volle Bäume); es gibt 9 Bäume.\nDie Anzahl der Wiedergeburten wird angezeigt (Wiedergeburt ×N).\n[b]Taverne-Training nach der Wiedergeburt:[/b] Jedes Level unter 100 kostet je Wiedergeburt das Zehnfache des Grundpreises (Wiedergeburt ×1: ×10 · ×2: ×100 · ×3: ×1.000, höchstens ×1.000.000.000). Level ab 100 kosten den Grundpreis. Bei einem Preis mit Aufpreis kauft erst der zweite Druck auf den Knopf. Das Mittraining auf der Bank (10 % der Kampf-XP) bleibt unverändert.",
	"b_en": "From [b]level 100[/b], weapon training offers [b]rebirth[/b]: level, XP and stat points return to level 1. [b]Weapon training, mastery, free skill points, skills, unlocked blocks and equipment remain[/b].\nPer rebirth: [b]+10% to all stats[/b] (base stats and equipment bonuses); after the first rebirth +1 socket per skill.\nOne life up to level 100 grants 200 skill points (two full trees); there are 9 trees.\nThe number of rebirths is shown (rebirth ×N).\n[b]Tavern training after rebirth:[/b] each level below 100 costs ten times the base price per rebirth (rebirth ×1: ×10 · ×2: ×100 · ×3: ×1,000, at most ×1,000,000,000). Levels from 100 on cost the base price. With a surcharge in the price, only the second press of the button buys. Bench training (10% of battle XP) is unchanged."},
]
