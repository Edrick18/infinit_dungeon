class_name TestContent
extends RefCounted
## Handgebauter Platzhalter-Content für Tests und Simulationen: Helden, Karten
## und Lauf-Dictionaries.
## Skills entstehen aus den kanonischen Bausteinen der BlockLibrary (per ID
## geteilt » speicherbar). Der Schaden kommt aus der Startwaffe (Phase-3-Rework).


static func make_party() -> Array[Combatant]:
	# Volle 4er-Party für Tests und Simulationen — im echten Spiel startet man
	# mit EINEM Helden und füllt die Party in der Taverne (HeroLibrary).
	return [
		HeroLibrary.create_hero("Aldric", &"krieger"),
		HeroLibrary.create_hero("Mira", &"feuermagier"),
		HeroLibrary.create_hero("Talin", &"heiler"),
		HeroLibrary.create_hero("Runa", &"giftmischer"),
	]


# --- Karten und Läufe -------------------------------------------------------

## Karte einer Ebene des Haupt-Dungeons (Index ab 0), ohne Echo.
static func haupt_karte(ebene := 0) -> DungeonCard:
	return HauptDungeon.karte_fuer(ebene)


## Portal-Karte mit genau dieser Stufe, fest aus karten_seed gewürfelt (Biom,
## Rarität, Affixe und Sonderregel gehören dazu).
static func portal_karte(stufe := 5, karten_seed := 1, portal_ebenen := 2) -> DungeonCard:
	var rng := RandomNumberGenerator.new()
	rng.seed = karten_seed
	var ergebnis := CardFactory.make_card(stufe, rng)
	ergebnis.legendary = false
	ergebnis.times_completed = 0
	ergebnis.portal_ebenen = maxi(1, portal_ebenen)
	return ergebnis


## Schlichte Karte ohne Affixe, Merkmale und Sonderregel. Die Gegner steigen
## alle drei Ebenen um eine Stufe (stufe_fest aus).
static func karte(seed := 1, stufe := 1, biom := Enums.Biome.FOREST) -> DungeonCard:
	var ergebnis := DungeonCard.new()
	ergebnis.display_name = "Testkarte"
	ergebnis.seed = seed
	ergebnis.tier = maxi(1, stufe)
	ergebnis.biome = biom
	return ergebnis


## Frischer Haupt-Lauf im Format von GameState.lauf_dict_neu, ohne Autoloads.
static func lauf_dict(ebene := 0, run_seed := 1) -> Dictionary:
	return {
		"card": haupt_karte(ebene),
		"floor": maxi(0, ebene),
		"run_seed": run_seed,
		"defeated": [],
		"opened": [],
		"events_used": [],
		"tresore": [],
		"hinweise": [],
		"schluessel": [],
		"explored_by_floor": {},
		"player_pos": Vector2.ZERO,
		"boss_defeated": false,
		"serie": 0,
		"bilanz": {"gold": 0, "xp": 0, "items": {}, "medaillen": 0, "materialien": 0,
			"kaempfe": 0, "level_auf": 0, "start_s": 0.0, "teilweise": false},
	}


static func _hero(name: String, weapon_id: StringName, skills: Array[Skill]) -> Combatant:
	var hero := Combatant.create(name, _stats(5, 5, 5, 5, 5, 5), true)
	hero.skills = skills
	hero.sprite = SpriteLib.hero(name)
	var weapon := ItemLibrary.make_item(weapon_id)
	if weapon != null:
		hero.equip(weapon)
	return hero


# --- Baustein-Helfer --------------------------------------------------------

static func _stats(strength: int, intelligence: int, vitality: int,
		spirit: int, agility: int, luck: int) -> StatBlock:
	var s := StatBlock.new()
	s.strength = strength
	s.intelligence = intelligence
	s.vitality = vitality
	s.spirit = spirit
	s.agility = agility
	s.luck = luck
	return s


## Baut einen Skill aus kanonischen BlockLibrary-Bausteinen (per ID).
static func _skill(name: String, block_ids: Array) -> Skill:
	var skill := Skill.new()
	skill.display_name = name
	for id in block_ids:
		var block := BlockLibrary.get_block(id)
		assert(block != null, "Unbekannter Baustein: %s" % id)
		skill.blocks.append(block)
	return skill
