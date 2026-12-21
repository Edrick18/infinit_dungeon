class_name Skill
extends Resource
## Ein vom Spieler zusammengebauter Skill aus Bausteinen ("Klötzen"):
## mindestens eine Quelle plus Element, Form, Effekte und Verstärker nach den
## Bauregeln von fehler(). Wird in der Werkstatt in die Sockel gesteckt
## (Sockelzahl nach Level, Combatant.block_sockets) und in einen der
## Skill-Slots gelegt (+1 Slot alle 5 Level, kein Cap).

## Anzeigename. Mit name_key (automatisch vergebener Name) folgt er der
## Sprache; wer einen Text zuweist (Umbenennen), setzt einen eigenen Namen.
@export var display_name: String = "Neuer Skill":
	get:
		if not name_key.is_empty():
			var paar: Array = namens_paare().get(name_key, [])
			if paar.size() == 2:
				return Loc.pick(paar[0], paar[1])
		return display_name
	set(wert):
		display_name = wert
		name_key = ""
## Schlüssel automatisch vergebener Namen: "neu", "kit:<Loadout>",
## "rezept:<Vorlage>" (siehe namens_paare); leer = eigener Name.
@export var name_key := ""
@export var blocks: Array[SkillBlock] = []

const NAME_NEU := "neu"
static var _namens_paare := {}


## Alle Schlüssel mit [Name DE, Name EN]: leerer Slot, Start-Skills der
## Loadouts, Werkstatt-Vorlagen (in dieser Reihenfolge — die Migration nimmt
## den ersten Treffer).
static func namens_paare() -> Dictionary:
	if _namens_paare.is_empty():
		var paare := {NAME_NEU: ["Neuer Skill", "New skill"]}
		for loadout_id in HeroLibrary.STARTER_LOADOUTS:
			var loadout: Dictionary = HeroLibrary.STARTER_LOADOUTS[loadout_id]
			paare["kit:%s" % loadout_id] = [loadout["skill_name"],
				loadout.get("skill_name_en", loadout["skill_name"])]
		for rezept in WerkstattLogik.REZEPTE:
			paare["rezept:%s" % rezept[3]] = [rezept[0], rezept[1]]
		_namens_paare = paare
	return _namens_paare


## Migration alter Spielstände: Schlüssel zu einem gespeicherten Namen, der
## einem automatischen Namen (DE oder EN) entspricht (erster Treffer); sonst "".
static func name_key_fuer(text: String) -> String:
	var paare := namens_paare()
	for key in paare:
		if text == paare[key][0] or text == paare[key][1]:
			return key
	return ""


func get_sources() -> Array[SourceBlock]:
	var result: Array[SourceBlock] = []
	for block in blocks:
		if block is SourceBlock:
			result.append(block)
	return result


func has_source(source: Enums.SkillSource) -> bool:
	for block in blocks:
		if block is SourceBlock and block.source == source:
			return true
	return false


func get_element() -> ElementBlock:
	for block in blocks:
		if block is ElementBlock:
			return block
	return null


## Form-Baustein oder null (= Einzelziel-Standard).
func get_form_block() -> FormBlock:
	for block in blocks:
		if block is FormBlock:
			return block
	return null


## Effektive Form: SINGLE, wenn kein Form-Baustein da ist.
func get_form() -> Enums.SkillForm:
	var fb := get_form_block()
	return fb.form if fb != null else Enums.SkillForm.SINGLE


func get_effect_blocks() -> Array[EffectBlock]:
	var result: Array[EffectBlock] = []
	for block in blocks:
		if block is EffectBlock:
			result.append(block)
	return result


func get_modifier_blocks() -> Array[ModifierBlock]:
	var result: Array[ModifierBlock] = []
	for block in blocks:
		if block is ModifierBlock:
			result.append(block)
	return result


## Gültig = keine Bauregel verletzt (siehe fehler()). Mit `user` zählt auch
## die Sockelzahl des Helden.
func is_valid(user: Combatant = null) -> bool:
	return fehler(user).is_empty()


## Anzeigenamen der automatischen Gruppen (Variantengruppen: Klotzname).
const GRUPPEN_NAMEN := {
	&"quelle_waffe": ["Waffennutzung", "weapon use"], &"quelle_zauber": ["Zauber", "spell"],
	&"quelle_koerper": ["Körper", "body"],
	&"form": ["Form", "form"], &"element": ["Element", "element"],
}


## Anzeigename einer nötigen Quelle (SkillBlock.quelle_noetig).
static func quellen_name(quelle: StringName) -> String:
	match quelle:
		&"koerper": return Loc.pick("Körper", "body")
		&"waffe": return Loc.pick("Waffenangriff", "weapon attack")
		&"zauber": return Loc.pick("Zauber", "spell")
	return str(quelle)


## Gruppe eines Klotzes: Quelle je Art, Form, Element — sonst die
## Variantengruppe aus der Bibliothek (leer = keine Gruppe).
static func gruppe_von(block: SkillBlock) -> StringName:
	if block is SourceBlock:
		match block.source:
			Enums.SkillSource.WEAPON: return &"quelle_waffe"
			Enums.SkillSource.KOERPER: return &"quelle_koerper"
		return &"quelle_zauber"
	if block is FormBlock:
		return &"form"
	if block is ElementBlock:
		return &"element"
	return block.gruppe


## Erster Bauregel-Verstoß als lesbarer Grund — leer = einsatzbereit.
## Regeln (Baukasten 2.0): mind. eine Quelle · Waffennutzung ohne Form ·
## kein Klotz doppelt · je Gruppe nur einer (Waffen-/Zauberquelle, Form,
## Element, Varianten wie Verstärken I/II) · höchstens ein Kern-Klotz ·
## Techniken nur einer Waffengattung · Helden: nicht mehr Klötze als Sockel.
func fehler(user: Combatant = null) -> String:
	if get_sources().is_empty():
		return Loc.pick("Braucht eine Quelle (Waffennutzung, Zauber oder Körper)",
			"Needs a source (weapon use, spell or body)")
	if has_source(Enums.SkillSource.WEAPON) and get_form_block() != null \
			and get_form() != Enums.SkillForm.AOE:
		return Loc.pick("Waffenangriffe treffen Gegner — Verbündeter/Aura/Selbst nur mit Zauber oder Körper",
			"Weapon attacks hit enemies — ally/aura/self need a spell or body")
	var koerper := has_source(Enums.SkillSource.KOERPER)
	if koerper and (has_source(Enums.SkillSource.WEAPON) or has_source(Enums.SkillSource.SPELL)):
		return Loc.pick("Körper lässt sich nicht mit Waffenangriff oder Zauber kombinieren",
			"Body cannot be combined with weapon attack or spell")
	if koerper and get_form() == Enums.SkillForm.SUMMON:
		return Loc.pick("Körper kann nicht beschwören", "Body cannot summon")
	for block in blocks:
		match block.quelle_noetig:
			&"koerper":
				if not koerper:
					return Loc.pick("%s geht nur mit Körper als Quelle", "%s only works with body as its source") \
						% block.display_name
				if not get_form() in [Enums.SkillForm.SELF, Enums.SkillForm.ALLY, Enums.SkillForm.AURA]:
					return Loc.pick("%s wirkt ohne Angriff — Form Selbst, Verbündeter oder Aura",
						"%s works without attacking — form self, ally or aura") % block.display_name
			&"waffe":
				if not has_source(Enums.SkillSource.WEAPON):
					return Loc.pick("%s geht nur mit Waffenangriff", "%s only works with a weapon attack") \
						% block.display_name
			&"zauber":
				if not has_source(Enums.SkillSource.SPELL):
					return Loc.pick("%s geht nur mit Zauber", "%s only works with a spell") % block.display_name
	var gesehen: Array[SkillBlock] = []
	var gruppen := {}
	var kern: SkillBlock = null
	var kern_zahl := 0
	var kern_max := 2 if user != null and user.is_player and user.regelbruch(&"doppelkern") else 1
	for block in blocks:
		for frueher in gesehen:
			if block.stapelbar:
				break
			if frueher == block or (block.id != &"" and frueher.id == block.id):
				return Loc.pick("%s ist doppelt — jeder Klotz nur einmal pro Skill",
					"%s appears twice — each block only once per skill") % block.display_name
		gesehen.append(block)
		var gruppe := gruppe_von(block)
		if gruppe != &"":
			if gruppen.has(gruppe):
				return Loc.pick("Nur ein Klotz der Gruppe \"%s\" (%s + %s)",
					"Only one block of group \"%s\" (%s + %s)") \
					% [gruppen_name(gruppe, block), gruppen[gruppe].display_name, block.display_name]
			gruppen[gruppe] = block
		if block.kern:
			kern_zahl += 1
			if kern_zahl > kern_max:
				if kern_max > 1:
					return Loc.pick("Höchstens zwei Kern-Klötze pro Skill", "At most two core blocks per skill")
				return Loc.pick("Nur ein Kern-Klotz pro Skill (%s + %s)",
					"Only one core block per skill (%s + %s)") % [kern.display_name, block.display_name]
			kern = block
	if hat(Enums.SkillModifier.VOLLHEILUNG):
		var element := get_element()
		var form := get_form()
		if element == null or element.element != Enums.Element.HOLY \
				or not form in [Enums.SkillForm.ALLY, Enums.SkillForm.SELF, Enums.SkillForm.AURA]:
			return Loc.pick("Vollheilung braucht einen Heilig-Zauber auf Verbündeten, dich selbst oder die Aura",
				"Full heal needs a holy spell on an ally, yourself or an aura")
	if has_technique() and required_weapon_families().is_empty() \
			and not (user != null and user.is_player and user.regelbruch(&"waffenfrei")):
		# Widersprüchliche Techniken (Schwert + Bogen) haben keine gemeinsame
		# Gattung — der Skill wäre nie einsetzbar.
		return Loc.pick("Techniken verschiedener Waffen passen nicht zusammen",
			"Techniques of different weapons don't fit together")
	if user != null and user.is_player and not user.is_summon \
			and blocks.size() > user.block_sockets():
		return Loc.pick("Zu viele Klötze: %d von %d Sockeln (mehr Sockel mit höherem Level)",
			"Too many blocks: %d of %d sockets (more sockets at higher level)") \
			% [blocks.size(), user.block_sockets()]
	# Die Reihenfolge der Klötze (Werkstatt-Kette) prüft KlotzKette.werkstatt_fehler —
	# im Kampf ändert sie nichts, ein alter Skill bleibt einsetzbar.
	return ""


## Rang eines Klotzes in der Kette: 0 Quelle, 1 Form, 2 Element, 3 Effekt,
## 4 Eigenschaft. Die Reihenfolge ändert die Wirkung nicht (Effekte und
## Eigenschaften behalten untereinander ihre Folge).
static func rang(block: SkillBlock) -> int:
	if block is SourceBlock:
		return 0
	if block is FormBlock:
		return 1
	if block is ElementBlock:
		return 2
	if block is EffectBlock:
		return 3
	return 4


## Name einer Kettenstufe (Rang) für Texte.
static func rang_name(r: int) -> String:
	match r:
		0: return Loc.pick("Quelle", "Source")
		1: return Loc.pick("Form", "Form")
		2: return Loc.pick("Element", "Element")
		3: return Loc.pick("Effekt", "Effect")
	return Loc.pick("Eigenschaft", "Trait")


## "" = Kette in Ordnung, sonst welcher Klotz vor welchen gehört.
func reihenfolge_fehler() -> String:
	for i in range(1, blocks.size()):
		if rang(blocks[i]) < rang(blocks[i - 1]):
			return Loc.pick("Falsche Reihenfolge: %s gehört vor %s",
				"Wrong order: %s belongs before %s") % [blocks[i].display_name, blocks[i - 1].display_name]
	return ""


## Klötze in Kettenfolge (stabil: gleiche Ränge behalten ihre Folge).
static func sortiert(liste: Array[SkillBlock]) -> Array[SkillBlock]:
	var result: Array[SkillBlock] = []
	for r in 5:
		for block in liste:
			if rang(block) == r:
				result.append(block)
	return result


static func gruppen_name(gruppe: StringName, beispiel: SkillBlock) -> String:
	if GRUPPEN_NAMEN.has(gruppe):
		return Loc.pick(GRUPPEN_NAMEN[gruppe][0], GRUPPEN_NAMEN[gruppe][1])
	if BlockLibrary.GRUPPEN.has(gruppe):
		return Loc.pick(BlockLibrary.GRUPPEN[gruppe][0], BlockLibrary.GRUPPEN[gruppe][1])
	# Variantengruppe: Name ohne Stufen-Ziffer ("Verstärken II" » "Verstärken").
	var name := beispiel.display_name
	for stufe in [" III", " II", " I"]:
		if name.ends_with(stufe):
			return name.left(name.length() - stufe.length())
	return name


## Wie oft steckt ein Verstärker dieser Art im Skill? (Zusatztreffer stapeln.)
func anzahl(art: Enums.SkillModifier) -> int:
	var n := 0
	for block in blocks:
		if block is ModifierBlock and block.modifier == art:
			n += 1
	return n


func hat(art: Enums.SkillModifier) -> bool:
	return anzahl(art) > 0


## Stärke des ersten Verstärkers dieser Art (0 = keiner).
func staerke(art: Enums.SkillModifier) -> int:
	for block in blocks:
		if block is ModifierBlock and block.modifier == art:
			return block.magnitude
	return 0


## Produkt aller Schadensfaktoren (Preis/Lohn der Eigenschaften).
func schaden_faktor() -> float:
	var faktor := 1.0
	for block in blocks:
		faktor *= block.schaden_faktor
	return faktor


## Anzahl Treffer: 1 + Zusatztreffer.
func treffer() -> int:
	return 1 + anzahl(Enums.SkillModifier.TREFFER)


## Schaden je Treffer: alle Treffer teilen sich 1 + 15 % je Zusatztreffer
## (mit Klingentanz verliert kein Treffer etwas).
func schaden_je_treffer() -> float:
	var n := treffer()
	if hat(Enums.SkillModifier.TREFFER_VOLL):
		return 1.0
	return (1.0 + 0.15 * (n - 1)) / n


## Zeitpunkt in der Runde: +1 = als Erster (Flinkheit), −1 = als Letzter (Wucht).
## Enthält der Skill einen Effekt-Klotz mit diesem Status?
func hat_effekt(status: Enums.Status) -> bool:
	for effekt in get_effect_blocks():
		if effekt.status == status:
			return true
	return false


func zeit_vorrang() -> int:
	if hat(Enums.SkillModifier.ZEIT_FLINK):
		return 1
	if hat(Enums.SkillModifier.ZEIT_WUCHT):
		return -1
	return 0


## Enthält der Skill mindestens eine Waffentechnik (gattungs-gebunden)?
func has_technique() -> bool:
	for block in blocks:
		if not block.weapon_families.is_empty():
			return true
	return false


## Schnittmenge der Gattungen aller Technik-Bausteine — mit einer Waffe
## aus dieser Liste ist der Skill einsetzbar. Leer + has_technique() =
## widersprüchlich (ungültig).
func required_weapon_families() -> Array[StringName]:
	var required: Array[StringName] = []
	var found := false
	for block in blocks:
		if block.weapon_families.is_empty():
			continue
		if not found:
			required = block.weapon_families.duplicate()
			found = true
			continue
		var merged: Array[StringName] = []
		for family in required:
			if family in block.weapon_families:
				merged.append(family)
		required = merged
	return required


## Kann `user` den Skill mit der GEFÜHRTEN Ausrüstung einsetzen? (Techniken
## verlangen die passende Gattung — Schild zählt über die Nebenhand.)
## Gegner tragen keine Items: ihre Techniken sind angeboren.
func usable_with_weapon(user: Combatant) -> bool:
	if not has_technique():
		return true
	if user == null:
		return false
	if not user.is_player or user.regelbruch(&"waffenfrei"):
		return true
	for family in required_weapon_families():
		if user.wields_family(family):
			return true
	return false


## Anteil des Skalierungs-Stats, der in die MP-Kosten fließt: Skills werden mit
## den Stats stärker UND teurer — dadurch bleiben MP-Kosten auf jedem Level
## relevant (kein Level-Cap!). Waffenskills zahlen weniger als Zauber: Zauber
## haben dafür Formen, Heilung, Support und die volle Element-Signatur.
## Zauber: 15 % der Intelligenz (vorher 25 % — der Magier hatte nur 5-7
## große Zauber pro Bosskampf, danach blieb der Stab).
const STAT_COST_SCALE := 0.15
## Waffen-Skills kosten einen Anteil der EIGENEN Max-MP (DQ9: Kämpfer-
## Techniken sind billig). Vorher 15 % der Stärke — genau der Wert, den
## Kämpfer hochziehen, während ihr Mana (Willenskraft) klein bleibt: auf
## Level 100 kostete ein Axt-Skill 30-38 % der MP, nach 3 Einsätzen blieb
## nur der Grundangriff. So reicht die Leiste auf jedem Level für ~25 Hiebe.
const WAFFE_MP_ANTEIL := 0.03


## MP-Kosten (Baukasten 2.0):
##   Basis  = Σ Klotz-Grundkosten + Stat-Anteil je Quelle (STR 15 % / INT 25 %)
##   Kosten = Basis × Form-Faktor × Π Kostenfaktoren der Klötze
## Verstärker MULTIPLIZIEREN (PoE-Prinzip) — Effekte addieren flach.
## Danach Stab-Training (−%) und Ausrüstungs-Affixe (−flach).
func get_mp_cost(user: Combatant = null) -> int:
	if get_sources().is_empty():
		return 0
	var base := 0.0
	for block in blocks:
		base += block.mp_cost
		if user != null and block is SourceBlock:
			if block.source == Enums.SkillSource.WEAPON or block.source == Enums.SkillSource.KOERPER:
				base += user.max_mp * block.scaling_per_point * WAFFE_MP_ANTEIL
			else:
				base += user.stat(&"intelligence") * block.scaling_per_point * STAT_COST_SCALE
	var form_block := get_form_block()
	var cost := base * (form_block.cost_multiplier if form_block != null else 1.0)
	cost *= kosten_faktor()
	if user != null:
		cost *= 1.0 - user.training_mp_percent() / 100.0
		cost *= 1.0 - user.mp_cost_reduction() / 100.0
		# Skill-Affixe; die Abwechslung (Wandel) zählt in denselben Deckel.
		cost *= 1.0 - minf(user.skill_bonus(self, &"mp") + Wandel.rabatt(user, self),
			float(Combatant.SKILL_BONUS_DECKEL[&"mp"])) / 100.0
		cost *= Wandel.kosten_faktor(user, self)
		cost *= user.kosten_mult
	return maxi(1, roundi(cost))


## Bezüge der Skill-Affixe (Affix.klotz_bezug) » Element/Form.
const BEZUG_ELEMENT := {"feuer": Enums.Element.FIRE, "eis": Enums.Element.ICE,
	"blitz": Enums.Element.LIGHTNING, "gift": Enums.Element.POISON,
	"heilig": Enums.Element.HOLY, "dunkel": Enums.Element.DARK,
	"wasser": Enums.Element.WATER, "erde": Enums.Element.EARTH}
const BEZUG_FORM := {"aoe": Enums.SkillForm.AOE, "ally": Enums.SkillForm.ALLY,
	"aura": Enums.SkillForm.AURA, "self": Enums.SkillForm.SELF, "summon": Enums.SkillForm.SUMMON}


## Erfüllt der Skill den Bezug eines Skill-Affixes? „klotz:<id>“ (Klotz
## steckt drin), „gruppe:<gruppe>“ (ein Klotz dieser Gruppe, Skill.gruppe_von),
## „gattung:<waffe>“ (eine Technik dieser Waffe — die Technik zählt, nicht
## die geführte Waffe), „element:<element>“, „form:<form>“. Ja/nein: mehrere
## passende Klötze ändern nichts (Wirkung höchstens einmal je Skill).
func passt_bezug(bezug: StringName) -> bool:
	var teile := String(bezug).split(":")
	if teile.size() != 2:
		return false
	var wert := teile[1]
	match teile[0]:
		"klotz":
			for block in blocks:
				if String(block.id) == wert:
					return true
		"gruppe":
			for block in blocks:
				if String(gruppe_von(block)) == wert:
					return true
		"gattung":
			for block in blocks:
				if StringName(wert) in block.weapon_families:
					return true
		"element":
			var element := get_element()
			return element != null and BEZUG_ELEMENT.has(wert) and element.element == BEZUG_ELEMENT[wert]
		"form":
			return get_form_block() != null and BEZUG_FORM.has(wert) and get_form() == BEZUG_FORM[wert]
		"wandel":
			return wandel_bezug(wert)
	return false


## Bezüge der Wandel-Affixe (Wandel): „alle“ = jeder Skill, „einzel“ = Angriff auf
## ein gewähltes Ziel (Form Einzelziel, kein Zufalls-/Wechselziel; keine Fläche,
## keine Beschwörung), „heilung“ = Heilig-Zauber auf Verbündete ohne
## Vollheilung. „bedacht“ gehört zu keinem Skill (Verteidigen).
func wandel_bezug(art: String) -> bool:
	match art:
		"alle":
			return true
		"einzel":
			return get_form() == Enums.SkillForm.SINGLE and not get_sources().is_empty() \
				and not hat(Enums.SkillModifier.ZIEL_ZUFALL) and not hat(Enums.SkillModifier.ZIEL_WECHSEL)
		"heilung":
			var element := get_element()
			return element != null and element.element == Enums.Element.HOLY \
				and get_form() in [Enums.SkillForm.ALLY, Enums.SkillForm.AURA, Enums.SkillForm.SELF] \
				and has_source(Enums.SkillSource.SPELL) and not hat(Enums.SkillModifier.VOLLHEILUNG)
	return false


## Produkt aller Kostenfaktoren (Verstärker, Effizienz, Überladung).
func kosten_faktor() -> float:
	var faktor := 1.0
	for block in blocks:
		faktor *= block.kosten_faktor
		if block is ModifierBlock:
			if block.modifier == Enums.SkillModifier.COST_REDUCTION:
				faktor *= 1.0 - block.magnitude / 100.0
			elif block.modifier == Enums.SkillModifier.OVERLOAD and block.kosten_faktor == 1.0:
				faktor *= 1.5  # Überladung ohne eigenen Faktor (Altbestand/Tests)
	return faktor


## Bausteine sind kanonische, geteilte Objekte aus der BlockLibrary (jeder
## mit eindeutiger ID) — für den Spielstand reicht es, ihre IDs zu speichern.
func to_dict() -> Dictionary:
	var block_ids: Array = []
	for block in blocks:
		block_ids.append(String(block.id))
	return {"name": display_name, "name_key": name_key, "block_ids": block_ids}


static func from_dict(data: Dictionary) -> Skill:
	var skill := Skill.new()
	skill.display_name = data.get("name", "")
	# Automatischer Name: Schlüssel laden; alte Stände ohne Feld über den Text.
	if data.has("name_key"):
		skill.name_key = String(data["name_key"])
	else:
		skill.name_key = name_key_fuer(skill.display_name)
	# Alte Klotz-IDs (vor Skillbau 3.0) auf ihren Ersatz umschreiben.
	for id in BlockLibrary.migriere_ids(data.get("block_ids", [])):
		var block := BlockLibrary.get_block(id)
		if block != null:
			skill.blocks.append(block)
	return skill
