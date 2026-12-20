extends Node
## Autoload "GameState": persistenter Spielzustand über Szenenwechsel hinweg —
## Party, Gold, Karten, Inventar, Wissen — gespeichert über SaveManager.

var gold := 150
## Altbestand: Klötze, die in alten Spielständen am (gestrichenen)
## Forschungstisch freigeschaltet wurden — bleiben frei.
var researched: Array[StringName] = []
var party: Array[Combatant] = []
## Taverne-Bank: angeheuerte Helden, die gerade NICHT in der Party sind.
## Sie kämpfen nicht, bekommen kein XP und machen Platz für Co-op-Gäste.
var reserve: Array[Combatant] = []
var inventory: Array[ItemInstance] = []
## Taschenlimit (Lutz 2026-10-31): so viele Teile passen in die Taschen,
## angelegte Ausrüstung zählt nicht mit. Ältere Stände darüber behalten
## alles — es kommt nur keine neue Beute dazu, bis wieder Platz ist.
const TASCHEN_LIMIT := 300
## Beute, die bei vollen Taschen nicht mehr hineinpasste: wird gespeichert
## und aufgenommen, sobald Platz ist (oder per „Liegen lassen“ verworfen).
var beute_warteliste: Array[ItemInstance] = []
## Gegenstände aus dem Spielstand, deren Basis dieses Spiel nicht kennt (andere
## Spielversion, umbenannt): Rohdaten aus Lager, Warteliste und angelegter
## Ausrüstung. Im Spiel gibt es sie nicht; to_save_dict schreibt sie
## unverändert ins Lager zurück, damit sie beim Speichern nicht verloren gehen.
var unbekannte_items: Array[Dictionary] = []
## Alles je Gefundene (Marke „Neu“): BeuteMarken-Schlüssel » true.
var funde := {}

## Verbrauchsgegenstände stacken: ID » Anzahl.
var consumables: Dictionary = {}
## Beim Laden: was nicht in die Inventare der Helden passt (mehr als
## Combatant.ITEM_PLAETZE Einträge, unbekannte IDs) — kommt in den Vorrat.
var _inventar_rest: Array[StringName] = []

## Crafting-Materialien (droppen von Gegnern/Truhen): ID » Anzahl.
var materials: Dictionary = {}

## Kartenlager: begrenzt, aber gegen Gold erweiterbar (siehe Design).
var cards: Array[DungeonCard] = []
var card_capacity := 25
## Archiv: aufbewahrte Lieblings-/Farmkarten außerhalb des Lagers (eigene Plätze).
var card_archive: Array[DungeonCard] = []
const ARCHIV_PLAETZE := 15
var storage_expansions := 0

## Händler-Aufträge: 3 rotierende Aufgaben (siehe MerchantOrders).
var merchant_orders: Array[Dictionary] = []

## Bestiarium: Grundtyp-ID » Anzahl Kills (fürs Monster-Lexikon).
var bestiary: Dictionary = {}

## Mini-Medaillen (DQ-Sammelschiene): selten aus Truhen/Bossen, beim
## Händler gegen Spezial-Belohnungen eintauschbar.
var medals := 0
## Insgesamt gesammelte Mini-Medaillen (Ausgeben zählt nicht dagegen) und
## Zahl der abgeholten Medaillen-Stufen (MedaillenStufen).
var medaillen_gesamt := 0
var medaillen_stufen := 0


## Mini-Medaillen erhalten — zählt auch für die Medaillen-Stufen.
func medaille(anzahl := 1) -> void:
	medals += anzahl
	medaillen_gesamt += anzahl
	bilanz_add("medaillen", anzahl)

## Bestiarium-Stufen (BestiariumStufen): Zahl der abgeholten Stufen und die
## dadurch freigeschalteten Rüstungsfarben (FigurenBau.SONDER_FARBEN-IDs).
var bestiarium_stufen := 0
var farben_frei: Array[StringName] = []

## Chronik (Lexikon „Chronik“, keine Belohnung): Zähler über den ganzen
## Spielstand — "dungeons", "bosse", "hoechste_stufe", "kaempfe",
## "helden_gefallen", "wiedergeburten", "gold" (verdient). Alte Stände
## starten aus den vorhandenen Daten (_chronik_aus_altbestand).
var chronik: Dictionary = {}


func chronik_add(schluessel: String, wert := 1) -> void:
	chronik[schluessel] = chronik_wert(schluessel) + wert


func chronik_wert(schluessel: String) -> int:
	return int(chronik.get(schluessel, 0))


## Eigener Dungeon abgeschlossen (Boss der Karte besiegt).
func chronik_dungeon(card: DungeonCard) -> void:
	chronik_add("dungeons")
	chronik_add("bosse")
	chronik["hoechste_stufe"] = maxi(chronik_wert("hoechste_stufe"), card.tier)


## Alte Spielstände ohne Chronik: was sich aus Karten und Helden ablesen
## lässt (Abschlüsse der noch vorhandenen Karten, Wiedergeburten), sonst 0.
func _chronik_aus_altbestand() -> Dictionary:
	var abschluesse := 0
	var hoechste := 0
	for card in cards + card_archive:
		abschluesse += card.times_completed
		if card.times_completed > 0:
			hoechste = maxi(hoechste, card.tier)
	var wiedergeburten := 0
	for member in party + reserve:
		wiedergeburten += member.rebirths
	return {"dungeons": abschluesse, "bosse": abschluesse, "hoechste_stufe": hoechste,
		"wiedergeburten": wiedergeburten}


## Grundtypen, die mindestens einmal besiegt wurden (Bestiarium-Fortschritt).
func entdeckte_grundtypen() -> int:
	var anzahl := 0
	for archetype in EnemyLibrary.all_archetypes():
		if kills_of(archetype.id) > 0:
			anzahl += 1
	return anzahl


## Was beim Händler abholbar ist: erfüllte Aufträge, erreichte Medaillen-
## und Bestiarium-Stufen (Zahl am Stadt-Knopf im Hub).
func abholbar_anzahl() -> int:
	var anzahl := 0
	for order in merchant_orders:
		if MerchantOrders.is_complete(order, self):
			anzahl += 1
	var stufe := medaillen_stufen
	while MedaillenStufen.abholbar(medaillen_gesamt, stufe):
		anzahl += 1
		stufe += 1
	var entdeckt := entdeckte_grundtypen()
	stufe = bestiarium_stufen
	while BestiariumStufen.abholbar(entdeckt, stufe):
		anzahl += 1
		stufe += 1
	return anzahl


## Text des Stadt-Knopfs im Hub: sachliche Zahl, wenn beim Händler etwas
## abholbar ist (abholbar_anzahl). Hier statt im Hauptmenü, damit der
## Selbsttest ihn ohne die Menü-Szene prüfen kann.
static func stadt_text(abholbar: int) -> String:
	var haendler := Loc.pick("Händler", "merchant")
	if abholbar > 0:
		haendler += Loc.pick(" (%d abgebbar)", " (%d to claim)") % abholbar
	return Loc.pick("Stadt  —  Taverne · %s · Schmiede", "Town  —  tavern · %s · smithy") % haendler

## Onboarding: IDs der schon gezeigten Einmal-Hinweise — wird gespeichert.
var hints_seen: Array = []


## true genau EINMAL pro Spielstand — markiert den Hinweis als gesehen.
func first_time(hint_id: String) -> bool:
	if hint_id in hints_seen:
		return false
	hints_seen.append(hint_id)
	return true


func record_kill(archetype_id: StringName) -> void:
	if archetype_id == &"":
		return
	bestiary[archetype_id] = int(bestiary.get(archetype_id, 0)) + 1


func kills_of(archetype_id: StringName) -> int:
	return int(bestiary.get(archetype_id, 0))


## Element-Wissen (Bestiarium): Schlüssel (Combatant.wissens_schluessel)
## » entdeckte Elemente, deren Schwäche/Resistenz man im Kampf erlebt hat.
var element_wissen: Dictionary = {}


## Merkt sich eine Entdeckung — true, wenn sie neu war.
func entdecke_element(schluessel: String, element: int) -> bool:
	if schluessel.is_empty():
		return false
	var bekannt: Array = element_wissen.get(schluessel, [])
	if element in bekannt:
		return false
	bekannt.append(element)
	element_wissen[schluessel] = bekannt
	return true


func kennt_element(schluessel: String, element: int) -> bool:
	return element in element_wissen.get(schluessel, [])


## Gegner-Eigenheiten, die man im Kampf erlebt hat (Grundtyp-IDs).
var eigenheit_wissen: Array = []


## Merkt sich eine Eigenheit — true, wenn sie neu war.
func entdecke_eigenheit(archetype_id: String) -> bool:
	if archetype_id.is_empty() or archetype_id in eigenheit_wissen:
		return false
	eigenheit_wissen.append(archetype_id)
	return true


func kennt_eigenheit(archetype_id: String) -> bool:
	return archetype_id in eigenheit_wissen


## Sprache ("de"/"en", später mehr) — gespiegelt nach Loc, wird gespeichert.
var language := "de":
	set(value):
		language = value
		Loc.set_language(value)

## Laufender Dungeon-Besuch: {"card": DungeonCard, "defeated": Array[int],
## "opened": Array[int], "player_pos": Vector2, "boss_defeated": bool,
## "explored_by_floor": {floor_index: Dictionary[Vector2i, bool]}}.
## Leer = kein aktiver Run. Nur die Karte + Fortschritt werden gehalten,
## das Layout selbst kommt deterministisch aus dem Karten-Seed.
## explored_by_floor hält den Fog-of-War-Fortschritt über Szenenwechsel
## (z.B. Kämpfe) hinweg am Leben — er wird nur bei einer neuen Ebene oder
## einem neuen Dungeon-Run zurückgesetzt, nicht nach jedem Kampf.
var current_run: Dictionary = {}

## Der zuletzt beendete eigene Lauf (leer = noch keiner), gespeichert. Das
## Stadt-Portal zeigt ihn: Niederlage und vorzeitiges Ende verwerfen den Lauf
## samt Bilanz, bevor der Spieler sie gesehen hat. Format wie lauf_stand().
var letzter_lauf: Dictionary = {}

## Übergabe an die Kampfszene: {"enemy_id": int, "is_boss": bool,
## "enemies": Array[Combatant]}. Leer = normaler Testkampf aus dem Menü.
var pending_battle: Dictionary = {}

## Wohin "Zurück" in UI-Szenen führt (z.B. Inventar aus dem Dungeon heraus
## geöffnet » zurück in den Dungeon statt ins Menü). Leer = Hauptmenü.
var ui_return_scene := ""

## Co-op-Gast: current_run gehört gerade der Welt des HOSTS (per Netz
## übernommen) — er wird nie gespeichert und beim Verlassen verworfen.
var coop_guest_run := false
## Co-op-Gast: der EIGENE laufende Dungeon, solange current_run dem Host
## gehört — wird statt des Gast-Runs gespeichert und beim Verlassen
## zurückgeholt (vorher ging er beim Beitritt verloren, Prüfung 2026-11-09).
var eigener_run: Dictionary = {}


## Gast tritt der Karte des Hosts bei: den eigenen Run beiseitelegen.
func koop_lauf_beginnen(run: Dictionary) -> void:
	if not coop_guest_run and not current_run.is_empty():
		eigener_run = current_run
	current_run = run
	coop_guest_run = true


## Gast verlässt die Karte des Hosts (Esc, Karte zu, Session weg): der
## eigene Run (falls einer lief) ist wieder da.
func koop_lauf_beenden() -> void:
	current_run = eigener_run
	eigener_run = {}
	coop_guest_run = false

## Co-op-Gast: Info-Paket des laufenden Host-Kampfes ("host", "fighters",
## "is_boss") — Übergabe der Dungeon-Szene an die Co-op-Kampfansicht.
var coop_battle: Dictionary = {}

## Nach einer Flucht: dieser Dungeon-Gegner (globale ID) schnappt nicht
## sofort wieder zu, bis die Party auf Abstand ist. Nicht gespeichert.
var flee_grace_enemy := -1
## Die Schonfrist endet spätestens dann (Spieltest 9: ein jagender Gegner
## blieb endlos neben dem Helden stehen, ohne zu kämpfen).
const FLUCHT_SCHONFRIST_MS := 4000
var flee_grace_bis_ms := 0
## Ab diesem Vielfachen der Kontaktweite gilt die Party als „auf Abstand“.
const FLUCHT_ABSTAND_FAKTOR := 2.5


## Schützt die Schonfrist den Gegner noch? Endet, sobald die Party auf
## Abstand war ODER die Zeit abgelaufen ist. (Reine Funktion, nicht static:
## der Aufruf über das Autoload bliebe sonst eine Editor-Warnung.)
func schonfrist_aktiv(abstand: float, kontakt_dist: float, jetzt_ms: int,
		bis_ms: int) -> bool:
	return abstand <= kontakt_dist * FLUCHT_ABSTAND_FAKTOR and jetzt_ms <= bis_ms


## Gesamte Spielzeit dieses Spielstands in Sekunden (pro Slot gespeichert).
var spielzeit_s := 0.0

## Ergebnis des letzten Ladens, falls es etwas zu melden gibt: {"slot",
## "zustand"} (SaveManager-Zustand oder LADEN_ABGEBROCHEN), dazu je nach Fall
## "zeit" (geladene Sicherung), "grund" (falsch geformtes Feld),
## "unbekannte_items" und "unbekannte_affixe" (Anzahl). Das Hauptmenü zeigt es
## einmal an und leert es.
var lade_hinweis := {}
## Der aktive Slot wird nicht überschrieben: Seine Datei ist nicht ladbar und
## hat keine Sicherung, sie stammt aus einer neueren Spielversion, oder die
## Übernahme brach ab. save_game() schreibt dann nichts, bis der Slot gelöscht
## oder ausdrücklich überschrieben wird.
var slot_gesperrt := false
## lade_hinweis-Zustand: apply_save_dict lief nicht bis zum Ende.
const LADEN_ABGEBROCHEN := "abgebrochen"
## Setzt apply_save_dict als Letztes. Ein Skriptfehler beendet in GDScript nur
## die laufende Funktion — ohne dieses Zeichen gälte ein halb übernommener
## Stand als geladen und ersetzte beim nächsten Speichern die Datei.
var _stand_uebernommen := false
## Inhalt des zuletzt geladenen/gespeicherten Stands (ohne Zeitstempel und
## Spielzeit) als Hash: autosave() schreibt nur, wenn sich daran etwas änderte.
var _stand_hash := 0
## Stand beim Betreten eines Kampfs (to_save_dict, tief kopiert). Wird das
## Fenster im Kampf geschlossen, gilt dieser Stand.
var stand_vor_kampf := {}
## Kampf entschieden (Ergebnisbildschirm): was „Weiter“ bzw. „Zurück“ noch
## erledigt (Belohnung abschließen / Lauf beenden). Fenster-X führt es aus
## und speichert den AKTUELLEN Stand — Sieg und Beute bleiben, eine
## Niederlage lässt sich nicht wegklicken (Prüfung 2026-11-09).
var kampf_abschluss := Callable()

## Was das Schließen per Fenster-X speichert (beenden_modus()).
enum Beenden { NICHTS, AKTUELL, VOR_KAMPF }
const KAMPF_SZENEN := ["res://scenes/battle/battle_scene.tscn",
	"res://scenes/battle/coop_battle_scene.tscn"]


## Zählt echte Sekunden: Godot skaliert delta mit Engine.time_scale, das
## Kampftempo (bis 3×) ließe die Spielzeit sonst entsprechend schneller laufen.
func _process(delta: float) -> void:
	spielzeit_s += delta / maxf(Engine.time_scale, 0.001)


func _ready() -> void:
	# Fenster-X selbst behandeln, damit vorher gespeichert wird.
	get_tree().set_auto_accept_quit(false)
	_ki_bruecke_einhaengen()
	if load_game():
		return
	# Kein (nutzbarer) Spielstand vorhanden — frischer Start. Die Party bleibt
	# LEER: Das Hauptmenü führt durch die Erstellung des ersten Helden, weitere
	# werden kostenlos in der Taverne angeheuert.
	sprache_ohne_spielstand(start_locale())
	_provision_fresh_start()


## In den Optionen oder am Titel selbst gewählte Sprache ("" = nie gewählt).
func _gewaehlte_sprache() -> String:
	var settings := get_node_or_null(^"/root/Settings") if is_inside_tree() else null
	return String(settings.language) if settings != null else ""


## Start ohne Spielstand: Die gewählte Sprache gilt, sonst die des Systems
## (`locale`). Die abgeleitete Sprache steht nicht in den Optionen — dort
## landet erst die eigene Wahl des Spielers (sprache_wechseln).
func sprache_ohne_spielstand(locale: String) -> void:
	language = Loc.sprache_waehlen(_gewaehlte_sprache(), "", locale)


## Locale des Systems für den Start ohne Spielstand. Selbsttests und
## Dev-Werkzeuge laufen als eigenes Hauptschleifen-Skript (godot -s …) und
## bekommen "": Ihre Texte bleiben in der Quellsprache, egal auf welchem
## Rechner sie laufen.
func start_locale() -> String:
	return "" if get_tree().get_script() != null else OS.get_locale_language()


## Sprache umschalten (Titelbildschirm und Optionen). Die Wahl steht dauerhaft
## in den Optionen (settings.json) und gilt für jeden Slot.
func sprache_wechseln() -> void:
	language = "en" if language == "de" else "de"
	var settings := get_node_or_null(^"/root/Settings") if is_inside_tree() else null
	if settings != null:
		settings.language = language
		settings.save_settings()
	# Bestehende Instanzen (Inventar-Items) tragen gebackene Namen — ein
	# Lade-Roundtrip benennt sie in die neue Sprache um. Ohne Helden gibt es
	# nichts umzubenennen, und das Speichern legte einen leeren Spielstand an.
	if party.is_empty():
		return
	# Nur wenn das Speichern geklappt hat (sonst lüde er einen älteren Stand)
	# und nicht im Co-op (die laufende Session-Party darf nicht ersetzt werden).
	var net := _net()
	if save_game() and not (net != null and net.is_online()):
		load_game()


## KI-Brücke (Claude-Spieltests, autoload/ki_bruecke.gd) ist KEIN Autoload:
## Die Release-EXE enthält das Skript nicht (exclude_filter im Export-Preset),
## ein fehlendes Autoload-Skript bräche dort den Start. Eingehängt wird sie
## nur aus dem Quelltext (Editor-Build der Engine) mit Startschalter `--ki`
## (`godot --path . -- --ki`) als /root/KiBruecke.
const KI_BRUECKE_PFAD := "res://autoload/ki_bruecke.gd"


static func ki_bruecke_gewuenscht(args: PackedStringArray, editor_build: bool) -> bool:
	return editor_build and "--ki" in args


func _ki_bruecke_einhaengen() -> void:
	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	if not ki_bruecke_gewuenscht(args, OS.has_feature("editor")):
		return
	if not ResourceLoader.exists(KI_BRUECKE_PFAD):
		return
	var bruecke: Node = load(KI_BRUECKE_PFAD).new()
	bruecke.name = "KiBruecke"
	# Die Wurzel baut gerade die Autoloads auf: erst danach einhängen.
	get_tree().root.add_child.call_deferred(bruecke)


## Startausstattung eines neuen Spielstands (auch beim Slot-Neustart).
func _provision_fresh_start() -> void:
	if cards.is_empty():
		# Zwei Startkarten, damit es direkt losgehen kann.
		cards.append(CardFactory.make_starter_card())
		cards.append(CardFactory.make_starter_card())
	if materials.is_empty():
		add_material(&"heilkraut", 2)


## Alles auf Anfang (für einen leeren Spielstand-Slot). Sprache bleibt.
func reset_to_new_game() -> void:
	gold = 150
	spielzeit_s = 0.0
	researched.clear()
	party.clear()
	reserve.clear()
	inventory.clear()
	beute_warteliste.clear()
	unbekannte_items.clear()
	funde.clear()
	consumables.clear()
	materials.clear()
	cards.clear()
	card_capacity = 25
	card_archive.clear()
	storage_expansions = 0
	merchant_orders.clear()
	bestiary.clear()
	element_wissen.clear()
	eigenheit_wissen.clear()
	medals = 0
	medaillen_gesamt = 0
	medaillen_stufen = 0
	bestiarium_stufen = 0
	farben_frei.clear()
	chronik.clear()
	hints_seen.clear()
	current_run = {}
	eigener_run = {}
	letzter_lauf = {}
	pending_battle = {}
	coop_guest_run = false
	_provision_fresh_start()


## Spielstand-Slot wechseln: aktuellen Stand sichern, dann den Ziel-Slot
## laden — oder frisch starten, wenn er leer ist. Der gewählte Slot wird
## in den Einstellungen gemerkt (überlebt den Neustart). Ein Slot, dessen
## Datei nicht ladbar ist (ohne Sicherung) oder aus einer neueren Spielversion
## stammt, wird nicht betreten (false).
func switch_to_slot(slot: int) -> bool:
	if SaveManager.lesen(SaveManager.path_for_slot(slot))["zustand"] in SaveManager.GESPERRT:
		return false
	autosave()
	SaveManager.active_slot = slot
	if is_inside_tree():
		var settings := get_node_or_null(^"/root/Settings")
		if settings != null:
			settings.save_slot = slot
			settings.save_settings()
	if not load_game():
		reset_to_new_game()
		save_game()  # den neuen Slot direkt anlegen
	return true


## Aktuellen Stand in einen anderen Slot legen und diesen aktiv machen
## ("Hierher speichern") — lädt nichts, kopiert nur.
func switch_to_active_copy(slot: int) -> void:
	SaveManager.active_slot = slot
	# Ausdrücklich bestätigt: eine unlesbare Datei dort wird nach .defekt
	# verschoben (SaveManager.save) und darf überschrieben werden.
	slot_gesperrt = false
	if is_inside_tree():
		var settings := get_node_or_null(^"/root/Settings")
		if settings != null:
			settings.save_slot = slot
			settings.save_settings()
	save_game()


## EINE Einlass-Stelle für neue Gegenstände (Kampfbeute, Truhen, Tresor,
## Schmiede, Händler, Koop-Gewinne). true = in den Taschen; false = die
## Taschen sind voll, der Gegenstand wartet in der Warteliste.
func item_aufnehmen(item: ItemInstance) -> bool:
	if item == null:
		return false
	_fund_merken(item)
	warteliste_nachruecken()
	# Wartet schon etwas, stellt sich Neues hinten an (Reihenfolge bleibt).
	if beute_warteliste.is_empty() and inventory.size() < TASCHEN_LIMIT:
		inventory.append(item)
		return true
	beute_warteliste.append(item)
	return false


## Jedes Teil im Besitz: Taschen, Warteliste und was die eigenen Helden (Party
## und Bank) angelegt haben, samt Zweitwaffen.
func besitz() -> Array[ItemInstance]:
	var teile: Array[ItemInstance] = []
	teile.append_array(inventory)
	teile.append_array(beute_warteliste)
	var helden := eigene_helden()
	helden.append_array(reserve)
	for held in helden:
		for satz: Dictionary in [held.equipment, held.weapon_set_b]:
			for slot in satz:
				if satz[slot] != null:
					teile.append(satz[slot])
	return teile


## Alles je Gefundene: das Gemerkte und was gerade im Besitz ist (Ausrüstung
## neuer Helden kommt ohne item_aufnehmen dazu).
func gefundenes() -> Dictionary:
	var alle := funde.duplicate()
	for item in besitz():
		for schluessel in BeuteMarken.schluessel(item):
			alle[schluessel] = true
	return alle


## Erstmals Gefundenes bekommt die Marke „Neu“ und bleibt gemerkt.
func _fund_merken(item: ItemInstance) -> void:
	if BeuteMarken.ist_neu(item, funde) and BeuteMarken.ist_neu(item, gefundenes()):
		item.set_meta(BeuteMarken.META_NEU, true)
	for schluessel in BeuteMarken.schluessel(item):
		funde[schluessel] = true


## Deckelt die Beute eines Kampfs (LootGenerator.funde_deckeln) mit dem eigenen
## Filter: Was der Auto-Verkauf ohnehin nimmt, zählt nicht zum Deckel; was seine
## Behalten-Liste schützt, wird nie zu Gold. Das Gold für den Rest schreibt der
## Aufrufer gut.
func beute_deckeln(items: Array[ItemInstance], deckel: int) -> Dictionary:
	var filter := beute_filter()
	var stufe := schwaechste_stufe()
	var verkauft := func(item: ItemInstance) -> bool:
		return bool(filter["an"]) and BeuteFilter.trifft(item, filter, stufe)
	var geschuetzt := func(item: ItemInstance) -> bool:
		return BeuteFilter.behaelt(item, filter)
	return LootGenerator.funde_deckeln(items, deckel, verkauft, geschuetzt)


## Wohin Beute gekommen ist (beute_aufnehmen).
enum BeuteWeg { TASCHEN, WARTET, VERKAUFT }


## Einlass für BEUTE (Kampf, Truhen, Ereignisse, Tresor, Koop): Erst prüft der
## Auto-Verkauf-Filter (Settings.beute_filter, wenn „an“) — ein Treffer wird
## sofort zu Gold. Sonst wie item_aufnehmen. Händler-Käufe und Schmiede-
## Ergebnisse gehen NICHT hierüber: Was man kauft oder baut, bleibt.
func beute_aufnehmen(item: ItemInstance) -> BeuteWeg:
	if item != null:
		var filter := beute_filter()
		if bool(filter["an"]) and BeuteFilter.trifft(item, filter, schwaechste_stufe()):
			gold += LootGenerator.sell_price(item)
			return BeuteWeg.VERKAUFT
	return BeuteWeg.TASCHEN if item_aufnehmen(item) else BeuteWeg.WARTET


## Der Beute-Filter aus den Einstellungen (zur Laufzeit gelesen: Settings ist
## kein Bezeichner, wenn Tests dieses Skript früh laden).
func beute_filter() -> Dictionary:
	var einstellungen := get_node_or_null(^"/root/Settings")
	if einstellungen != null and einstellungen.get(&"beute_filter") is Dictionary:
		return einstellungen.get(&"beute_filter")
	return BeuteFilter.standard()


## Stufe des schwächsten aktiven Helden (1, wenn keine Party da ist).
func schwaechste_stufe() -> int:
	var stufe := 0
	for held in party:
		stufe = held.level if stufe == 0 else mini(stufe, held.level)
	return maxi(stufe, 1)


## Was der Filter gerade in den Taschen träfe (nicht Angelegtes): {"anzahl", "gold"}.
## Unabhängig vom Schalter „an“ — für die Vorschau und „Jetzt verkaufen“.
func beute_filter_wert() -> Dictionary:
	var filter := beute_filter()
	var stufe := schwaechste_stufe()
	var anzahl := 0
	var wert := 0
	for item in inventory:
		if BeuteFilter.trifft(item, filter, stufe):
			anzahl += 1
			wert += LootGenerator.sell_price(item)
	return {"anzahl": anzahl, "gold": wert}


## Verkauft alle Teile, die der Filter trifft: {"anzahl", "gold"}.
func beute_filter_verkaufen() -> Dictionary:
	var filter := beute_filter()
	var stufe := schwaechste_stufe()
	var behalten: Array[ItemInstance] = []
	var ergebnis := {"anzahl": 0, "gold": 0}
	for item in inventory:
		if BeuteFilter.trifft(item, filter, stufe):
			ergebnis["anzahl"] = int(ergebnis["anzahl"]) + 1
			ergebnis["gold"] = int(ergebnis["gold"]) + LootGenerator.sell_price(item)
		else:
			behalten.append(item)
	inventory.clear()
	inventory.append_array(behalten)
	gold += int(ergebnis["gold"])
	return ergebnis


## Freie Plätze in den Taschen (0, wenn voll oder überfüllt).
func taschen_frei() -> int:
	return maxi(0, TASCHEN_LIMIT - inventory.size())


## Wartende Beute in die Taschen, soweit Platz ist. Gibt die Anzahl zurück.
func warteliste_nachruecken() -> int:
	var aufgenommen := 0
	while not beute_warteliste.is_empty() and inventory.size() < TASCHEN_LIMIT:
		inventory.append(beute_warteliste.pop_front())
		aufgenommen += 1
	return aufgenommen


## „Liegen lassen“: die wartende Beute verfällt. Gibt die Anzahl zurück.
func warteliste_verwerfen() -> int:
	var anzahl := beute_warteliste.size()
	beute_warteliste.clear()
	return anzahl


## Gewöhnliche Teile in den Taschen (nicht angelegt): {"anzahl", "gold"}.
func gewoehnliche_wert() -> Dictionary:
	var anzahl := 0
	var wert := 0
	for item in inventory:
		if item.rarity == Enums.Rarity.COMMON:
			anzahl += 1
			wert += LootGenerator.sell_price(item)
	return {"anzahl": anzahl, "gold": wert}


## Verkauft alle gewöhnlichen Teile aus den Taschen: {"anzahl", "gold"}.
func gewoehnliche_verkaufen() -> Dictionary:
	var ergebnis := gewoehnliche_wert()
	var behalten: Array[ItemInstance] = []
	for item in inventory:
		if item.rarity != Enums.Rarity.COMMON:
			behalten.append(item)
	inventory.clear()
	inventory.append_array(behalten)
	gold += int(ergebnis["gold"])
	return ergebnis


## Vorrat an Verbrauchsgütern (Händler, Alchemist): unbegrenzt, liegt in der
## Stadt. Mit in den Dungeon kommt nur, was die Helden im Inventar tragen
## (Combatant.items).
func add_consumable(id: StringName, amount := 1) -> void:
	consumables[id] = consumable_count(id) + amount


func consumable_count(id: StringName) -> int:
	return consumables.get(id, 0)


## Verbraucht ein Exemplar. false, wenn keins da ist.
func consume(id: StringName) -> bool:
	if consumable_count(id) <= 0:
		return false
	consumables[id] -= 1
	if consumables[id] <= 0:
		consumables.erase(id)
	return true


## Umpacken zwischen Vorrat und Helden-Inventaren geht nur in der Stadt: ohne
## laufenden Dungeon — auch nicht mit einem eigenen Lauf, der nach einer
## Co-op-Sitzung als Gast noch wartet.
func vorrat_erreichbar() -> bool:
	return current_run.is_empty() and eigener_run.is_empty()


## Ein Exemplar aus dem Vorrat ins Inventar des Helden (von Hand: gehört zum
## gepackten Stand). false: nicht in der Stadt, keins im Vorrat, kein Platz oder
## kein Verbrauchsgut.
func in_inventar_legen(held: Combatant, id: StringName) -> bool:
	if not vorrat_erreichbar() or consumable_count(id) <= 0 or not held.item_einstecken(id):
		return false
	consume(id)
	held.gepackt_dazu(id)
	return true


## Den Trank auf Platz `platz` des Helden zurück in den Vorrat.
func in_vorrat_legen(held: Combatant, platz: int) -> bool:
	if not vorrat_erreichbar() or platz < 0 or platz >= held.items.size():
		return false
	var id := held.items[platz]
	add_consumable(id)
	held.items.remove_at(platz)
	held.gepackt_weg(id)
	return true


## Den Trank auf Platz `platz` von einem Helden an einen anderen geben (geht
## auch im Dungeon, auch von und an Gefallene). false: kein Trank dort oder
## beim Empfänger kein Platz.
func trank_geben(von: Combatant, platz: int, an: Combatant) -> bool:
	if von == an or platz < 0 or platz >= von.items.size() or an.items_frei() <= 0:
		return false
	var id := von.items[platz]
	an.items.append(id)
	von.items.remove_at(platz)
	# Nur in der Stadt ist das Umpacken: Unterwegs bleibt der gepackte Stand.
	if vorrat_erreichbar():
		von.gepackt_weg(id)
		an.gepackt_dazu(id)
	return true


## Was zum gepackten Stand fehlt und was der Vorrat davon hergibt, je eigenem
## Helden der Party (der Vorrat wird in dieser Reihenfolge geteilt): {"held",
## "nehmen": Array[StringName], "vorrat_fehlt": {id: n}, "platz_fehlt": {id: n}}.
## Ändert nichts.
func auffuell_plan() -> Array[Dictionary]:
	var rest := consumables.duplicate()
	var plan: Array[Dictionary] = []
	for held in eigene_helden():
		var nehmen: Array[StringName] = []
		var vorrat_fehlt := {}
		var platz_fehlt := {}
		var frei := held.items_frei()
		for id in held.gepackt_fehlt():
			if int(rest.get(id, 0)) <= 0:
				vorrat_fehlt[id] = int(vorrat_fehlt.get(id, 0)) + 1
			elif frei <= 0:
				platz_fehlt[id] = int(platz_fehlt.get(id, 0)) + 1
			else:
				rest[id] -= 1
				frei -= 1
				nehmen.append(id)
		plan.append({"held": held, "nehmen": nehmen, "vorrat_fehlt": vorrat_fehlt,
			"platz_fehlt": platz_fehlt})
	return plan


## Füllt die Inventare aus dem Vorrat zum gepackten Stand auf (nur in der Stadt,
## nur auf Knopfdruck; nimmt nichts heraus). Gibt die Zahl der Stücke zurück.
func auffuellen() -> int:
	if not vorrat_erreichbar():
		return 0
	var anzahl := 0
	for eintrag in auffuell_plan():
		var held: Combatant = eintrag["held"]
		for id: StringName in eintrag["nehmen"]:
			if held.item_einstecken(id):
				consume(id)
				anzahl += 1
	return anzahl


## Freie Inventar-Plätze aller eigenen Helden der Party.
func inventar_frei() -> int:
	var frei := 0
	for held in eigene_helden():
		frei += held.items_frei()
	return frei


## Ein Trank, den die Party unterwegs bekommt (fahrender Händler): in den
## ersten freien Platz, Helden in der Reihenfolge der Party. false = alles voll.
func trank_einstecken(id: StringName) -> bool:
	for held in eigene_helden():
		if held.item_einstecken(id):
			return true
	return false


func add_material(id: StringName, amount := 1) -> void:
	materials[id] = material_count(id) + amount


func material_count(id: StringName) -> int:
	return materials.get(id, 0)


## Kosten-Helfer für Schmiede & Co.: {"gold": int, "materials": {id: Anzahl}}.
func can_pay(cost: Dictionary) -> bool:
	if gold < cost.get("gold", 0):
		return false
	var mats: Dictionary = cost.get("materials", {})
	for id in mats:
		if material_count(id) < mats[id]:
			return false
	return true


func pay(cost: Dictionary) -> bool:
	if not can_pay(cost):
		return false
	gold -= cost.get("gold", 0)
	var mats: Dictionary = cost.get("materials", {})
	for id in mats:
		materials[id] -= mats[id]
		if materials[id] <= 0:
			materials.erase(id)
	return true


## Höchstes (je erreichtes) Level der Party — Obergrenze fürs Schmieden.
func highest_party_level() -> int:
	var best := 1
	for member in party:
		best = maxi(best, maxi(member.level, member.peak_level))
	return best


## Bank-Training (Lutz 2026-10-16, Variante C): Bank-Helden fallen nie ganz
## zurück, überholen aber niemanden.
##  • Mittraining: nach jedem Sieg 10 % der Kampf-XP — bis 5 Level unter dem
##    schwächsten aktiven Helden.
##  • Taverne-Training: gegen Gold sofort auf dieselbe Grenze (Goldsenke;
##    ein Level kostet das Gold von 10 Gegnern dieser Stufe, ohne den
##    Dichte-Ausgleich der Kampfbeute).
##  • Nach einer Wiedergeburt (Lutz 2026-11-12) kostet jedes Level unter
##    Combatant.REBIRTH_LEVEL je Wiedergeburt das Zehnfache. Sonst ließe sich
##    Wiedergeburt » Bank » Training » Wiedergeburt für das Gold weniger
##    Kämpfe beliebig wiederholen. Level ab 100 kosten den Grundpreis: Das
##    Nachholen im Endspiel bleibt normales Bank-Training. Der Deckel hält den
##    höchsten Preis unter 2^53, er bleibt im JSON-Spielstand exakt. Das
##    kostenlose Mittraining ist davon nicht berührt.
const BANK_MITTRAINING := 0.1
const BANK_ABSTAND := 5
const TRAINING_KAEMPFE_JE_LEVEL := 10
const TRAINING_WIEDERGEBURT_FAKTOR := 10
const TRAINING_WIEDERGEBURT_DECKEL := 9  ## höchstens ×10^9


## Level, bis zu dem Bank-Helden mittrainieren (0 = keine Party).
func bank_ziel_level() -> int:
	var tiefst := 0
	for member in party:
		if member.has_meta(&"guest_peer"):
			continue
		tiefst = member.level if tiefst == 0 else mini(tiefst, member.level)
	return maxi(1, tiefst - BANK_ABSTAND) if tiefst > 0 else 0


## XP, die `held` bis Level `ziel` noch fehlen (vor dem Wiedergeburts-Bonus).
static func xp_bis_level(held: Combatant, ziel: int) -> int:
	if held.level >= ziel:
		return 0
	var noetig := Combatant.xp_bedarf(held.level) - held.xp
	for stufe in range(held.level + 1, ziel):
		noetig += Combatant.xp_bedarf(stufe)
	return maxi(1, noetig)


## Mittraining nach einem Sieg. Gibt die Aufstiege zurück („Edda Lv 12“).
func bank_mittraining(xp_kampf: int) -> Array[String]:
	var aufstiege: Array[String] = []
	var ziel := bank_ziel_level()
	if ziel <= 0 or xp_kampf <= 0:
		return aufstiege
	for held in reserve:
		var fehlt := xp_bis_level(held, ziel)
		if fehlt <= 0:
			continue
		var vorher := held.level
		held.gain_xp(mini(fehlt, maxi(1, roundi(xp_kampf * BANK_MITTRAINING))))
		if held.level > vorher:
			aufstiege.append("%s Lv %d" % [held.display_name, held.level])
	return aufstiege


## Faktor auf den Trainingspreis der Level unter Combatant.REBIRTH_LEVEL:
## 10^Wiedergeburten, gedeckelt (ganzzahlig gerechnet, ohne Rundung).
static func training_aufpreis(rebirths: int) -> int:
	var faktor := 1
	for i in clampi(rebirths, 0, TRAINING_WIEDERGEBURT_DECKEL):
		faktor *= TRAINING_WIEDERGEBURT_FAKTOR
	return faktor


## Preis für den Schritt von `stufe` auf die nächste. Ohne Wiedergeburt und
## ab Combatant.REBIRTH_LEVEL der Grundpreis.
static func training_preis_je_level(stufe: int, rebirths := 0) -> int:
	var grund := roundi(TRAINING_KAEMPFE_JE_LEVEL * (8 + stufe * 4) * Scaling.factor(stufe))
	return grund * training_aufpreis(rebirths) if stufe < Combatant.REBIRTH_LEVEL else grund


## Goldpreis, um `held` in der Taverne auf das Bank-Ziel zu bringen. Es zählen
## seine Wiedergeburten im Moment des Kaufs.
func training_kosten(held: Combatant) -> int:
	var kosten := 0
	for stufe in range(held.level, bank_ziel_level()):
		kosten += training_preis_je_level(stufe, held.rebirths)
	return kosten


## Steckt im Trainingspreis dieses Helden ein Wiedergeburts-Aufpreis? Dann
## zeigt die Taverne ihn als eigene Zeile und fragt vor dem Kauf nach.
static func training_hat_aufpreis(held: Combatant) -> bool:
	return held.rebirths > 0 and held.level < Combatant.REBIRTH_LEVEL


## Sichtbare Zeile der Taverne zum Aufpreis (leer ohne). Hier statt in der
## Taverne, damit der Selbsttest sie ohne die Szene prüfen kann.
static func training_aufpreis_zeile(held: Combatant) -> String:
	if not training_hat_aufpreis(held):
		return ""
	return Loc.pick("Wiedergeburt ×%d: Level unter %d kosten ×%s.", "Rebirth ×%d: levels below %d cost ×%s.") \
		% [held.rebirths, Combatant.REBIRTH_LEVEL, Loc.ganzzahl(training_aufpreis(held.rebirths))]


## Text des Trainingsknopfs; frage = Rückfrage vor einem Kauf mit Aufpreis.
static func training_knopf_text(ziel: int, kosten: int, frage := false) -> String:
	if frage:
		return Loc.pick("Wirklich trainieren?\n%s Gold", "Really train?\n%s gold") % Loc.ganzzahl(kosten)
	return Loc.pick("Training » Lv %d\n%s Gold", "Train » lv %d\n%s gold") % [ziel, Loc.ganzzahl(kosten)]


func bank_trainieren(held: Combatant) -> bool:
	var ziel := bank_ziel_level()
	var kosten := training_kosten(held)
	if held not in reserve or held.level >= ziel or gold < kosten:
		return false
	gold -= kosten
	held.gain_xp(xp_bis_level(held, ziel))
	return true


## Durchschnittliches Party-Level (Basis für Händler-Ware).
func average_party_level() -> int:
	if party.is_empty():
		return 1
	var total := 0
	for member in party:
		total += member.level
	return maxi(1, roundi(float(total) / party.size()))


## Stufe, nach der die Preise im Dorf wachsen: Schnitt der Gruppe.
func preisstufe() -> int:
	return average_party_level()


## Preis eines Tranks beim Händler auf der aktuellen Preisstufe (0 = nicht käuflich).
func trank_preis(def: ConsumableDef) -> int:
	if def.price <= 0:
		return 0
	return Scaling.gold_preis(def.price, preisstufe())


## Umskillen kostet mehr, je mehr Punkte verteilt sind — und wächst mit der Welt.
func umskill_kosten(punkte: int) -> int:
	return roundi((100 + 20 * punkte) * Scaling.factor(preisstufe()))


## Einfache Tränke beim Händler kaufen.
func buy(def: ConsumableDef) -> bool:
	var preis := trank_preis(def)
	if preis <= 0 or gold < preis:
		return false
	gold -= preis
	add_consumable(def.id)
	return true


## Prüft, ob Materialien + Zutaten-Tränke fürs Rezept reichen.
func can_craft(def: ConsumableDef) -> bool:
	if not def.is_craftable():
		return false
	for id in def.craft_materials:
		if material_count(id) < def.craft_materials[id]:
			return false
	for id in def.craft_consumables:
		if consumable_count(id) < def.craft_consumables[id]:
			return false
	return true


## Craftet einen Trank beim Alchemisten (verbraucht das Rezept).
func craft(def: ConsumableDef) -> bool:
	if not can_craft(def):
		return false
	for id in def.craft_materials:
		materials[id] -= def.craft_materials[id]
		if materials[id] <= 0:
			materials.erase(id)
	for id in def.craft_consumables:
		for i in def.craft_consumables[id]:
			consume(id)
	add_consumable(def.id)
	return true


## Karte ins Lager legen. false, wenn das Lager voll ist (Karte verfällt —
## bewusste Design-Konsequenz des begrenzten Lagers).
func add_card(card: DungeonCard) -> bool:
	if cards.size() >= card_capacity:
		return false
	cards.append(card)
	return true


func delete_card(card: DungeonCard) -> void:
	cards.erase(card)
	card_archive.erase(card)


## „Alle löschen“ im Kartenlager: alle Lagerkarten außer Favoriten. Das
## Archiv bleibt unberührt (es bewahrt Karten bewusst auf). Gibt die Anzahl
## gelöschter Karten zurück.
func delete_all_cards() -> int:
	var behalten: Array[DungeonCard] = []
	for card in cards:
		if card.favorit:
			behalten.append(card)
	var geloescht := cards.size() - behalten.size()
	cards = behalten
	return geloescht


## Karte ins Archiv legen (false: Archiv voll).
func archive_card(card: DungeonCard) -> bool:
	if card_archive.size() >= ARCHIV_PLAETZE or not cards.has(card):
		return false
	cards.erase(card)
	card_archive.append(card)
	return true


## Karte aus dem Archiv zurück ins Lager (false: Lager voll).
func unarchive_card(card: DungeonCard) -> bool:
	if cards.size() >= card_capacity or not card_archive.has(card):
		return false
	card_archive.erase(card)
	cards.append(card)
	return true


func storage_expansion_cost() -> int:
	return roundi((100 + storage_expansions * 50) * Scaling.factor(preisstufe()))


func can_expand_storage() -> bool:
	return gold >= storage_expansion_cost()


## Lager gegen Gold um 5 Slots erweitern.
func expand_storage() -> bool:
	if not can_expand_storage():
		return false
	gold -= storage_expansion_cost()
	card_capacity += 5
	storage_expansions += 1
	return true


# --- Händler-Aufträge ----------------------------------------------------------

## Freie Auftrags-Slots nachfüllen (beim Betreten des Händlers und beim
## Start eines Laufs).
func ensure_orders() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	while merchant_orders.size() < MerchantOrders.ORDER_SLOTS:
		merchant_orders.append(MerchantOrders.make_order(average_party_level(), rng, self))


## Erfüllten Auftrag abgeben: zieht bei Lieferaufträgen die Materialien ein,
## gewährt die Belohnung und rückt einen neuen Auftrag nach.
func claim_order(order: Dictionary) -> bool:
	if order not in merchant_orders or not MerchantOrders.is_complete(order, self):
		return false
	var reward: Dictionary = order["reward"]
	# Wunsch-Karte braucht Platz im Lager — sonst bleibt der Auftrag offen.
	if reward["kind"] == "card" and cards.size() >= card_capacity:
		return false
	if order["type"] == "deliver":
		if not pay({"materials": {order["material"]: order["count"]}}):
			return false
	match reward["kind"]:
		"gold":
			gold += reward["gold"]
		"materials":
			for id in reward["materials"]:
				add_material(id, reward["materials"][id])
		"card":
			var rng := RandomNumberGenerator.new()
			rng.randomize()
			add_card(CardFactory.make_card(average_party_level(), rng, reward["biome"]))
	merchant_orders.erase(order)
	ensure_orders()
	return true


## Kampf gewonnen » Jagd-Aufträge zählen mit.
func note_kills(count: int) -> void:
	for order in merchant_orders:
		if order["type"] == "hunt":
			order["progress"] = mini(int(order["count"]), int(order["progress"]) + count)


## Kampf gewonnen » Grundtyp-, Elite- und Boss-Aufträge zählen mit
## (besiegte = gefallene Gegner ohne Beschwörungen).
func note_kampf_auftraege(besiegte: Array, is_boss: bool, card: DungeonCard) -> void:
	MerchantOrders.kampf_zaehlen(merchant_orders, besiegte, is_boss, card)


## Eine Gegner-Eigenheit hat im Kampf gewirkt » Eigenheits-Aufträge zählen mit.
func note_eigenheit(eigenheit: StringName) -> void:
	MerchantOrders.eigenheit_zaehlen(merchant_orders, eigenheit)


## Karte abgeschlossen (Boss besiegt) » passende Abschluss-Aufträge erfüllen.
func note_card_cleared(card: DungeonCard) -> void:
	for order in merchant_orders:
		if order["type"] == "clear" and int(order["progress"]) < 1 \
				and card.biome == int(order["biome"]) and card.tier >= int(order["min_tier"]):
			order["progress"] = 1


# --- Bilanz eines Laufs ----------------------------------------------------------

## Bilanz für „Dungeon abgeschlossen“: Summen über den Lauf. items =
## Rarität (int) » Anzahl; start_s = Spielzeit beim Start; teilweise = der
## Lauf begann in einem älteren Stand ohne Bilanz.
func neue_bilanz(teilweise := false) -> Dictionary:
	return {"gold": 0, "xp": 0, "items": {}, "medaillen": 0, "materialien": 0,
		"kaempfe": 0, "level_auf": 0, "start_s": spielzeit_s, "teilweise": teilweise}


## Zählt in der Bilanz des laufenden Laufs mit (ohne Lauf: nichts).
## Verdientes Gold zählt zusätzlich in der Chronik.
func bilanz_add(schluessel: String, wert := 1) -> void:
	if wert == 0:
		return
	if schluessel == "gold":
		chronik_add("gold", wert)
	if current_run.is_empty():
		return
	var bilanz := _bilanz()
	bilanz[schluessel] = int(bilanz.get(schluessel, 0)) + wert


func bilanz_item(rarity: int) -> void:
	if current_run.is_empty():
		return
	var items: Dictionary = _bilanz()["items"]
	items[rarity] = int(items.get(rarity, 0)) + 1


func _bilanz() -> Dictionary:
	if not current_run.has("bilanz"):
		current_run["bilanz"] = neue_bilanz(true)
	var bilanz: Dictionary = current_run["bilanz"]
	if not bilanz.has("items"):
		bilanz["items"] = {}
	return bilanz


## Sachliche Zeilen der Bilanz (leer, wenn es keine gibt). spielzeit = die
## aktuelle Gesamt-Spielzeit (für die Dauer).
static func bilanz_zeilen(bilanz: Dictionary, spielzeit: float) -> Array[String]:
	var zeilen: Array[String] = []
	if bilanz.is_empty():
		return zeilen
	zeilen.append(Loc.pick("Kämpfe %d  ·  +%d XP  ·  +%d Gold", "Battles %d  ·  +%d XP  ·  +%d gold")
		% [int(bilanz.get("kaempfe", 0)), int(bilanz.get("xp", 0)), int(bilanz.get("gold", 0))])
	var items: Dictionary = bilanz.get("items", {})
	var teile: Array[String] = []
	for rarity in [Enums.Rarity.LEGENDARY, Enums.Rarity.EPIC, Enums.Rarity.RARE,
			Enums.Rarity.MAGIC, Enums.Rarity.COMMON]:
		var anzahl := int(items.get(rarity, items.get(str(rarity), 0)))
		if anzahl > 0:
			teile.append("%d %s" % [anzahl, LootGenerator.rarity_name(rarity)])
	zeilen.append(Loc.pick("Items: %s", "Items: %s") % (", ".join(teile) if not teile.is_empty()
		else Loc.pick("keine", "none")))
	var minuten := maxi(0, roundi((spielzeit - float(bilanz.get("start_s", spielzeit))) / 60.0))
	zeilen.append(Loc.pick("+%d Mini-Medaillen  ·  +%d Materialien  ·  %d Level-Aufstiege  ·  %d Min.",
		"+%d mini medals  ·  +%d materials  ·  %d level-ups  ·  %d min") % [int(bilanz.get("medaillen", 0)),
		int(bilanz.get("materialien", 0)), int(bilanz.get("level_auf", 0)), minuten])
	if bilanz.get("teilweise", false):
		zeilen.append(Loc.pick("(Bilanz unvollständig: der Lauf begann vor dieser Version)",
			"(Summary incomplete: the run started before this version)"))
	return zeilen


# --- Stand eines Laufs (Niederlage, Stadt-Portal, letzter Lauf) ------------------

## Wie ein Lauf endete: nach einem Bosssieg zurück in die Stadt, durch eine
## Niederlage, oder vorher (den Dungeon verlassen).
const AUSGANG_SIEG := "sieg"
const AUSGANG_NIEDERLAGE := "niederlage"
const AUSGANG_ABBRUCH := "abbruch"


## Momentaufnahme des laufenden eigenen Laufs: {"karte": Namensdaten der
## Karte, "stufe", "ebene" (erreichte Ebene, ab 1), "ausgang" (AUSGANG_*, leer
## = läuft noch), "serie" (gespeicherte Serie), "bilanz", "ende_s" (Spielzeit
## der Aufnahme)}. Leer ohne Lauf und als Co-op-Gast — dessen Lauf gehört der
## Welt des Hosts.
func lauf_stand(ausgang := "") -> Dictionary:
	var karte: Variant = current_run.get("card")
	if coop_guest_run or not karte is DungeonCard:
		return {}
	var card: DungeonCard = karte
	return {
		# Namens-Bausteine statt des fertigen Texts: der Name folgt der Sprache.
		"karte": {"display_name": card.display_name, "biome": card.biome,
			"name_teile": card.name_teile.duplicate(), "name_key": card.name_key},
		"stufe": card.tier,
		"ebene": int(current_run.get("floor", 0)) + 1,
		"ausgang": ausgang,
		"serie": serie_gespeichert(),
		"bilanz": (current_run.get("bilanz", {}) as Dictionary).duplicate(true),
		"ende_s": spielzeit_s,
	}


## „Alter Forst (Stufe 3)“ zu einem Lauf-Stand.
static func lauf_name(lauf: Dictionary) -> String:
	var namen: Dictionary = lauf.get("karte", {})
	return Loc.pick("%s (Stufe %d)", "%s (tier %d)") % [DungeonCard.from_dict(namen).display_name,
		int(lauf.get("stufe", 1))]


static func ausgang_text(ausgang: String) -> String:
	match ausgang:
		AUSGANG_SIEG:
			return Loc.pick("Boss besiegt", "boss defeated")
		AUSGANG_NIEDERLAGE:
			return Loc.pick("Niederlage", "defeat")
		AUSGANG_ABBRUCH:
			return Loc.pick("beendet", "ended")
	return ""


## Sachliche Zeilen zu einem Lauf-Stand (leer ohne Stand): Karte mit Stufe,
## erreichte Ebene — bei einem beendeten Lauf mit Ausgang, mit Serie auch
## sie —, dann die Bilanz.
## Die Dauer zählt bis zur Aufnahme, nicht bis jetzt.
static func lauf_zeilen(lauf: Dictionary) -> Array[String]:
	var zeilen: Array[String] = []
	if lauf.is_empty():
		return zeilen
	zeilen.append(lauf_name(lauf))
	var erreicht := Loc.pick("Erreicht: Ebene %d", "Reached: floor %d") % int(lauf.get("ebene", 1))
	var ausgang := ausgang_text(String(lauf.get("ausgang", "")))
	if not ausgang.is_empty():
		erreicht += "  ·  " + ausgang
	var serie_stand := int(lauf.get("serie", 0))
	if serie_stand > 0:
		erreicht += "  ·  " + Loc.pick("Serie %d", "streak %d") % serie_stand
	zeilen.append(erreicht)
	zeilen.append_array(bilanz_zeilen(lauf.get("bilanz", {}), float(lauf.get("ende_s", 0.0))))
	return zeilen


## Was das Ende des laufenden Laufs bedeutet (Niederlage, Dungeon verlassen):
## was bleibt, wo die Karte wieder beginnt, dass eine Serie endet und dass das
## Ende heilt.
## Nur eine Lagerkarte bleibt und merkt sich den Fortschritt: Die Karte eines
## Streifzugs wird nie gespeichert, die eines Co-op-Hosts liegt nicht im
## eigenen Lager, und eine Lagerkarte kann während des Laufs gelöscht sein.
func lauf_ende_zeilen() -> Array[String]:
	var karte: Variant = current_run.get("card")
	var im_lager: DungeonCard = lager_karte(karte) if karte is DungeonCard and not coop_guest_run else null
	var zeilen: Array[String] = []
	if im_lager != null:
		zeilen.append(Loc.pick("Der Lauf endet. XP, Beute und die Karte bleiben.",
			"The run ends. XP, loot and the map are kept."))
		if im_lager.fortschritt_ebene > 0:
			zeilen.append(Loc.pick("Wiedereinstieg ab Ebene %d.", "Re-entry from floor %d.")
				% (im_lager.fortschritt_ebene + 1))
	else:
		zeilen.append(Loc.pick("Der Lauf endet. XP und Beute bleiben.", "The run ends. XP and loot are kept."))
	# Die gespeicherte Serie, nicht die wirksame: Auch der Lauf eines
	# Co-op-Hosts verliert sie, obwohl sie online ruht.
	var serie_ende := DungeonGenerator.serie_endet_zeile(serie_gespeichert())
	if not serie_ende.is_empty():
		zeilen.append(serie_ende)
	zeilen.append(Loc.pick("Die Party wird geheilt.", "The party is healed."))
	return zeilen


## Zeilen des Niederlage-Bildschirms (vor clear_run aufrufen): was das Ende
## bedeutet, danach Stand und Bilanz des Laufs.
func niederlage_zeilen() -> Array[String]:
	var zeilen := lauf_ende_zeilen()
	zeilen.append_array(lauf_zeilen(lauf_stand()))
	return zeilen


## Hält den endenden eigenen Lauf als letzter_lauf fest. Ohne Angabe zählt,
## ob der Boss der Ebene besiegt ist (Rastlager » Stadt) oder nicht.
func _lauf_merken(ausgang := "") -> void:
	if ausgang.is_empty():
		ausgang = AUSGANG_SIEG if current_run.get("boss_defeated", false) else AUSGANG_ABBRUCH
	var stand := lauf_stand(ausgang)
	if not stand.is_empty():
		letzter_lauf = stand


## Endlose Ebenen (2026-11-09): Läufe mit dieser Version kennen die neue
## Ebenen-Zählung (jede dritte Ebene Boss); ältere werden beim Laden beendet.
const EBENEN_VERSION := 2


## Läuft gerade ein eigener Dungeon (nicht der eines Co-op-Hosts)? Verlassen
## ist verlassen (Lutz 2026-11-12): Einen eigenen Lauf gibt es nur IM Dungeon.
## In der Stadt steht man damit nur, bis die Weiche (main_menu.gd) oder das
## Portal zurück in den Dungeon führt — nach dem Laden eines Stands, der im
## Dungeon endete, oder nach einer Co-op-Sitzung als Gast.
func eigener_lauf_aktiv() -> bool:
	return not current_run.is_empty() and not coop_guest_run


## ab_ebene: Einstieg (0 = Ebene 1, sonst der gesicherte Fortschritt der Karte).
func start_run(card: DungeonCard, ab_ebene := 0) -> void:
	# Liefe noch ein Dungeon, verwürfe ihn die neue Karte: als letzten Lauf merken.
	_lauf_merken()
	# Der Start eines Laufs heilt: frische Party (HP und MP voll).
	heal_party()
	# Aufträge zählen ab dem ersten Lauf mit, auch ohne Händlerbesuch davor.
	ensure_orders()
	card.tiefen_regel = &""
	current_run = {
		"card": card,
		"floor": maxi(0, ab_ebene),
		"defeated": [],
		"opened": [],
		"events_used": [],
		"player_pos": Vector2.ZERO,
		"boss_defeated": false,
		"serie": 0,
		"bilanz": neue_bilanz(),
	}
	coop_guest_run = false
	# Co-op: „Karte von (Spielername) — joinen“ an alle Gäste.
	var net := _net()
	if net != null:
		net.notify_map_opened()


## Beendet den Lauf (Rastlager » Stadt, Niederlage, Dungeon verlassen) und
## heilt die Party. ausgang: AUSGANG_NIEDERLAGE nach einem Wipe, AUSGANG_ABBRUCH
## beim Verlassen, sonst leer (siehe _lauf_merken).
func clear_run(ausgang := "") -> void:
	_lauf_merken(ausgang)
	var karte: Variant = current_run.get("card")
	if karte is DungeonCard:
		karte.tiefen_regel = &""  # gehört nur zum laufenden Besuch
	# Co-op-Gast: der eigene Run (falls einer lief) kommt zurück.
	current_run = eigener_run if coop_guest_run else {}
	eigener_run = {}
	pending_battle = {}
	coop_guest_run = false
	coop_battle = {}
	# Der Lauf ist zu Ende: volle Heilung für HP und MP.
	heal_party()
	var net := _net()
	if net != null:
		net.notify_map_closed()


## Zur nächsten Ebene: Es geht nie zurück nach oben, deshalb fallen alle
## Daten der alten Ebene weg (besiegte Gegner, Truhen, Events, erkundete
## Felder, Tresor …) — so wächst der Spielstand bei endlosen Ebenen nicht mit.
## Bilanz und Belohnung des Laufs bleiben bis zur Rückkehr in die Stadt.
const EBENEN_DATEN := ["defeated", "opened", "events_used", "tresore", "hinweise", "schluessel"]


func ebene_wechseln(neue_ebene: int) -> void:
	if current_run.is_empty():
		return
	# Vor dem Zurücksetzen: „Weiter hinab“ nach einem Boss, der zählt, erhöht
	# die Serie. Der Lauf eines Co-op-Hosts gehört nicht diesem Spielstand.
	if not coop_guest_run:
		current_run["serie"] = serie_nach_abstieg()
	current_run.erase("boss_zaehlt")
	current_run["floor"] = maxi(0, neue_ebene)
	_boss_ebene_merken(maxi(0, neue_ebene))
	current_run["player_pos"] = Vector2.ZERO
	current_run["boss_defeated"] = false
	for liste in EBENEN_DATEN:
		current_run[liste] = []
	current_run["explored_by_floor"] = {}
	current_run.erase("gegner_by_floor")
	current_run.erase("haendler_genutzt")
	current_run.erase("reward")
	current_run.erase("reward_added")


# --- Serie: Bosse in Folge ohne Rückkehr in die Stadt -----------------------------

## Gespeicherte Serie des eigenen Laufs: Zahl der Bosse, nach denen die Party
## im Rastlager „Weiter hinab“ gewählt hat (Zahlen: DungeonGenerator.SERIE_*).
## Für den Lauf-Stand und alle Zeilen zum Ende der Serie. Als Co-op-Gast 0 —
## der eigene Lauf liegt beiseite und endet nicht mit dem des Hosts.
func serie_gespeichert() -> int:
	return 0 if coop_guest_run else _serie_lesen(current_run.get("serie", 0))


## Die Serie ruht im Co-op: Online gibt es kein „Weiter hinab“, und Gäste
## bekämen den Bonus des Hosts geschenkt.
func _serie_ruht() -> bool:
	var net := _net()
	return coop_guest_run or (net != null and net.is_online())


## Wirksame Serie für Bonus, HUD-Chip und Belohnungskarte.
func serie() -> int:
	return 0 if _serie_ruht() else serie_gespeichert()


## Beim Bosssieg entscheiden, ob er für die Serie zählt, und im Lauf merken
## (helden = wer gekämpft hat, mit dem Level vor den Sieg-XP). Erst im
## Rastlager zu prüfen ließe Platz, die Party vorher umzustellen; ein online
## besiegter Boss zählt auch dann nicht, wenn es offline weitergeht.
func serien_boss_merken(helden: Array) -> void:
	var karte: Variant = current_run.get("card")
	if coop_guest_run or not karte is DungeonCard:
		return
	var stufe := DungeonGenerator.gegner_stufe(karte, int(current_run.get("floor", 0)))
	current_run["boss_zaehlt"] = not _serie_ruht() and serien_boss_zaehlt(helden, stufe)


## Ein Boss zählt nicht, wenn die Party überlegen war: höchstes Level der
## Helden im Kampf minus Gegnerstufe der Boss-Ebene ab UEBERLEGEN_AB. Das
## höchste statt des mittleren, damit ein mitgenommener Level-1-Held die
## Grenze nicht aushebelt.
static func serien_boss_zaehlt(helden: Array, gegner_stufe: int) -> bool:
	var hoechstes := 0
	for held: Combatant in helden:
		if not held.is_summon:
			hoechstes = maxi(hoechstes, held.level)
	return hoechstes - gegner_stufe < DungeonGenerator.UEBERLEGEN_AB


## Serie nach „Weiter hinab“ von der aktuellen Ebene: +1 nach einem besiegten
## Boss, der zählt. Stände, die vor dem Merkfeld am Rastlager endeten: zählt.
func serie_nach_abstieg() -> int:
	var zaehlt: bool = current_run.get("boss_defeated", false) \
		and current_run.get("boss_zaehlt", true) and not _serie_ruht()
	return serie_gespeichert() + (1 if zaehlt else 0)


## Serie aus dem Spielstand: alles außer einer Zahl ab 0 liest 0.
static func _serie_lesen(wert: Variant) -> int:
	return maxi(0, int(wert)) if wert is int or wert is float else 0


## Boss der Ebene besiegt: zählt als Abschluss der Karte und sichert den
## Fortschritt (Einstieg direkt nach diesem Boss). Gilt auch für die Karte im
## Lager, falls der Lauf eine Kopie trägt (nach dem Laden eines Spielstands).
func boss_besiegt(run_card: DungeonCard, ebene: int) -> void:
	var karten: Array[DungeonCard] = [run_card]
	var im_lager := lager_karte(run_card)
	if im_lager != null and im_lager != run_card:
		karten.append(im_lager)
	for karte in karten:
		karte.times_completed += 1
		karte.fortschritt_ebene = maxi(karte.fortschritt_ebene, ebene + 1)


## Wer eine Boss-Ebene erreicht hat, steigt nach einer Niederlage dort wieder
## ein (Lutz 2026-12-11: Härte ja, Zeitverlust nein). Gilt nur für Karten im
## eigenen Lager; der Streifzug und der Lauf eines Co-op-Hosts merken nichts.
func _boss_ebene_merken(ebene: int) -> void:
	var karte: Variant = current_run.get("card")
	if coop_guest_run or not karte is DungeonCard or not DungeonGenerator.ist_boss_ebene(karte, ebene):
		return
	var im_lager := lager_karte(karte)
	for eintrag: DungeonCard in [karte, im_lager]:
		if eintrag != null:
			eintrag.fortschritt_ebene = maxi(eintrag.fortschritt_ebene, ebene)


## Dieselbe Karte in Lager oder Archiv (gleicher Seed), sonst null — z.B.
## beim Streifzug, dessen Karte nie gespeichert wird.
func lager_karte(card: DungeonCard) -> DungeonCard:
	for liste in [cards, card_archive]:
		for karte: DungeonCard in liste:
			if karte == card or karte.seed == card.seed:
				return karte
	return null


## Das Net-Autoload, falls vorhanden (Selbsttests laufen ohne Autoloads).
func _net() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null(^"/root/Net")


func heal_party() -> void:
	for member in party:
		member.reset_for_battle(true)
	# Die Bank sitzt in der Taverne — immer ausgeruht.
	for member in reserve:
		member.reset_for_battle(true)


## Held in der Taverne ERSTELLEN — kostenlos, freier Name + Porträt + Kit,
## bis zu 10 Helden. Ist die Party voll (4), wartet der Neue auf der Bank.
## Kein Permadeath im Spiel: Gefallene stehen nach dem Kampf wieder auf,
## die Taverne dient dem AUFBAU.
## Die eigenen Helden der Party — ohne Co-op-Gast-Helden (Meta guest_peer).
## Die Gast-Helden beim Host sind Kopien: Ausrüstung, Skills und Punkte
## gehören dem Gast, der Host darf sie nicht bearbeiten (sonst Item-Duplikat
## bzw. Verlust beim Trennen, Prüfung 2026-11-09).
func eigene_helden() -> Array[Combatant]:
	var result: Array[Combatant] = []
	for member in party:
		if not member.has_meta(&"guest_peer"):
			result.append(member)
	return result


## Startausstattung eines neuen Spielstands: Der erste Held trägt sie im Inventar.
const START_ITEMS: Array[StringName] = [&"heiltrank", &"heiltrank", &"heiltrank", &"manatrank"]


func recruit(hero_name: String, kit_id: StringName, portrait_tile := -1) -> bool:
	var trimmed := hero_name.strip_edges()
	if trimmed.is_empty():
		return false
	if hero_count() >= HeroLibrary.MAX_HEROES:
		return false
	# Namen müssen eindeutig sein (Co-op und Speicherstände hängen daran).
	for member in party + reserve:
		if member.display_name == trimmed:
			return false
	var hero := HeroLibrary.create_hero(trimmed, kit_id, portrait_tile)
	if hero_count() == 0:
		# Startausstattung eines neuen Spielstands: Puffer gegen die Attrition
		# im ersten Dungeon. Später rekrutierte Helden starten leer.
		for id in START_ITEMS:
			hero.item_einstecken(id)
		hero.gepackt = hero.items.duplicate()
	if party.size() < HeroLibrary.MAX_PARTY_SIZE:
		party.append(hero)
	else:
		reserve.append(hero)
	return true


## Party-Held auf die Taverne-Bank legen (macht z.B. Platz für Co-op-
## Gäste). Der letzte eigene Held bleibt immer aktiv; Gast-Helden gehören
## ihrem Spieler und sind nicht ablegbar.
func bench_hero(hero: Combatant) -> bool:
	if hero not in party or hero.has_meta(&"guest_peer"):
		return false
	var own_count := 0
	for member in party:
		if not member.has_meta(&"guest_peer"):
			own_count += 1
	if own_count <= 1:
		return false
	hero.set_meta(&"party_platz", party.find(hero))
	party.erase(hero)
	reserve.append(hero)
	return true


## Eigene Helden (Party + Bank, ohne Co-op-Gäste) — fürs 10er-Limit.
func hero_count() -> int:
	var count := reserve.size()
	for member in party:
		if not member.has_meta(&"guest_peer"):
			count += 1
	return count


## Bank-Held zurück in die Party holen (wenn ein Slot frei ist).
func activate_hero(hero: Combatant) -> bool:
	if hero not in reserve or party.size() >= HeroLibrary.MAX_PARTY_SIZE:
		return false
	reserve.erase(hero)
	# Alter Platz in der Party (Spieltest 2026-10-24: Reihenfolge änderte sich).
	var platz := int(hero.get_meta(&"party_platz", party.size()))
	party.insert(clampi(platz, 0, party.size()), hero)
	hero.remove_meta(&"party_platz")
	return true


## Level-Klötze gelten ab dem HÖCHSTEN je erreichten Level als frei — nach
## einer Wiedergeburt bleiben alle Klötze in der Werkstatt nutzbar.
func is_block_unlocked(block: SkillBlock, char_level: int,
		hero: Combatant = null) -> bool:
	if hero != null:
		char_level = maxi(char_level, hero.peak_level)
	return BlockLibrary.is_unlocked(block, char_level, researched, hero)


# --- Speichersystem ----------------------------------------------------------
# Reine Serialisierung (to_save_dict/apply_save_dict) ist von der Datei-I/O
# (SaveManager) getrennt, damit sich der Rundweg ohne Festplattenzugriff
# testen lässt.

## pfad nur für Selbsttests (eigener Testpfad); sonst der aktive Slot.
func save_game(pfad := "") -> bool:
	if slot_gesperrt:
		return false
	var data := to_save_dict()
	var ok := SaveManager.save(data, pfad if not pfad.is_empty() else SaveManager.active_path())
	if ok and pfad.is_empty():
		_stand_hash = inhalt_hash(data)
	return ok


## Automatisches Sichern (Hub, Slot-Wechsel): schreibt nur, wenn sich der
## Inhalt seit dem letzten Laden/Speichern geändert hat. Spielstart und Laden
## allein ändern so weder Datei noch „zuletzt gespielt“ (Spieltest 11, Fund 6).
func autosave() -> bool:
	if slot_gesperrt or inhalt_hash(to_save_dict()) == _stand_hash:
		return false
	if party.is_empty() and not has_save_file():
		return false  # noch kein Spiel begonnen: keinen leeren Slot anlegen
	return save_game()


## Hash des Spielstand-Inhalts ohne Zeitstempel und Spielzeit.
static func inhalt_hash(data: Dictionary) -> int:
	var inhalt := data.duplicate()
	inhalt.erase("saved_at")
	inhalt.erase("playtime_s")
	return inhalt.hash()


## true, wenn ein nutzbarer Spielstand geladen und übernommen wurde (auch
## aus der Sicherung). Setzt lade_hinweis und slot_gesperrt.
func load_game(pfad := "") -> bool:
	var ergebnis := SaveManager.lesen(pfad if not pfad.is_empty() else SaveManager.active_path())
	var zustand: String = ergebnis["zustand"]
	slot_gesperrt = zustand in SaveManager.GESPERRT
	lade_hinweis = {}
	if zustand != SaveManager.LESBAR and zustand != SaveManager.LEER:
		lade_hinweis = {"slot": SaveManager.active_slot, "zustand": zustand,
			"zeit": ergebnis["sicherung_von"], "grund": ergebnis["grund"]}
	var data: Dictionary = ergebnis["daten"]
	if data.is_empty():
		_stand_hash = 0
		return false
	_stand_uebernommen = false
	apply_save_dict(data)
	if not _stand_uebernommen:
		# Verschachtelte Daten in einer Form, die SaveManager.form_fehler nicht
		# prüft: Der halb übernommene Zustand wird verworfen, die Datei bleibt.
		slot_gesperrt = true
		lade_hinweis = {"slot": SaveManager.active_slot, "zustand": LADEN_ABGEBROCHEN}
		reset_to_new_game()
		_stand_hash = 0
		return false
	var affixe := _unbekannte_affixe()
	if not unbekannte_items.is_empty() or affixe > 0:
		if lade_hinweis.is_empty():
			lade_hinweis = {"slot": SaveManager.active_slot, "zustand": zustand}
		lade_hinweis["unbekannte_items"] = unbekannte_items.size()
		lade_hinweis["unbekannte_affixe"] = affixe
	if pfad.is_empty():
		_stand_hash = inhalt_hash(to_save_dict())
	return true


## Text zum lade_hinweis (leer = nichts zu melden).
func lade_hinweis_text() -> String:
	if lade_hinweis.is_empty():
		return ""
	var slot := int(lade_hinweis["slot"])
	var grund := String(lade_hinweis.get("grund", ""))
	var ursache := Loc.pick("Spielstand-Datei nicht lesbar", "save file unreadable")
	if not grund.is_empty():
		ursache = Loc.pick("Spielstand-Datei hat nicht die erwartete Form (Feld „%s“)",
			"save file does not have the expected structure (field '%s')") % grund
	var gesperrt := Loc.pick(" In diesen Slot wird nicht gespeichert, bis er unter „Spielstände“ gelöscht oder überschrieben wird.",
		" Nothing is saved to this slot until it is deleted or overwritten under 'Save games'.")
	var text := ""
	match String(lade_hinweis["zustand"]):
		SaveManager.SICHERUNG:
			text = Loc.pick("Slot %d: %s. Sicherung von %s geladen.",
				"Slot %d: %s. Backup from %s loaded.") % [slot, ursache,
				String(lade_hinweis["zeit"]).replace("T", " ")]
		SaveManager.DEFEKT:
			text = Loc.pick("Slot %d: %s, keine Sicherung vorhanden.",
				"Slot %d: %s, no backup available.") % [slot, ursache] + gesperrt
		SaveManager.ZU_NEU:
			text = Loc.pick("Slot %d: Spielstand stammt aus einer neueren Spielversion und wird nicht geladen.",
				"Slot %d: save file was written by a newer game version and is not loaded.") % slot + gesperrt
		LADEN_ABGEBROCHEN:
			text = Loc.pick("Slot %d: Spielstand konnte nicht vollständig geladen werden.",
				"Slot %d: save file could not be loaded completely.") % slot + gesperrt
	var unbekannt: Array[String] = []
	if int(lade_hinweis.get("unbekannte_items", 0)) > 0:
		unbekannt.append(Loc.pick("Unbekannte Gegenstände: %d.", "Unknown items: %d.")
			% int(lade_hinweis["unbekannte_items"]))
	if int(lade_hinweis.get("unbekannte_affixe", 0)) > 0:
		unbekannt.append(Loc.pick("Unbekannte Affixe: %d.", "Unknown affixes: %d.")
			% int(lade_hinweis["unbekannte_affixe"]))
	if unbekannt.is_empty():
		return text
	unbekannt.append(Loc.pick("Sie bleiben im Spielstand erhalten und sind in dieser Spielversion nicht verfügbar.",
		"They are kept in the save file and are not available in this game version."))
	return (text if not text.is_empty() else "Slot %d:" % slot) + " " + " ".join(unbekannt)


## Affixe an den Gegenständen im Spiel, die dieses Spiel nicht kennt (Lager,
## Warteliste, Ausrüstung aller Helden) — siehe ItemInstance.unbekannte_affixe.
func _unbekannte_affixe() -> int:
	var items: Array = []
	items.append_array(inventory)
	items.append_array(beute_warteliste)
	for member in party + reserve:
		items.append_array(member.equipment.values())
		items.append_array(member.weapon_set_b.values())
	var anzahl := 0
	for item in items:
		anzahl += (item as ItemInstance).unbekannte_affixe.size()
	return anzahl


## Fenster-X: je nach Szene speichern, Co-op trennen, beenden.
func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST:
		return
	# Zuerst: quit() beendet erst nach diesem Bild. Bricht das Speichern mit
	# einem Skriptfehler ab, schließt das Fenster trotzdem (auto_accept_quit
	# ist aus — sonst ginge es gar nicht mehr zu).
	get_tree().quit()
	var szene := ""
	if get_tree().current_scene != null:
		szene = get_tree().current_scene.scene_file_path
	var net := _net()
	var gast: bool = coop_guest_run or (net != null and net.is_guest())
	match beenden_modus(szene, gast):
		Beenden.AKTUELL:
			if not party.is_empty() or has_save_file():  # leerer Slot bleibt leer
				save_game()
		Beenden.VOR_KAMPF:
			vor_kampf_beenden()
	if net != null and net.is_online():
		net.stop()


## Was beim Schließen gespeichert wird: nichts in Dev-Szenen und als
## Co-op-Gast, im Kampf der Stand vor dem Kampf, sonst der aktuelle Stand.
static func beenden_modus(szene: String, gast: bool) -> Beenden:
	if szene.is_empty() or szene.begins_with("res://scripts/dev/") or gast:
		return Beenden.NICHTS
	if szene in KAMPF_SZENEN:
		return Beenden.VOR_KAMPF
	return Beenden.AKTUELL


## Fenster-X im Kampf: läuft der Kampf noch, gilt der Stand davor; ist er
## entschieden (kampf_abschluss gesetzt), wird abgeschlossen und gespeichert.
func vor_kampf_beenden() -> void:
	if kampf_abschluss.is_valid():
		var abschluss := kampf_abschluss
		kampf_abschluss = Callable()
		abschluss.call()
		save_game()
		return
	if not stand_vor_kampf.is_empty() and not slot_gesperrt:
		SaveManager.save(stand_vor_kampf, SaveManager.active_path())


## Beim Betreten eines Kampfs: den Stand davor merken (tief kopiert — der
## Run teilt sonst Listen wie "defeated" mit dem laufenden Zustand).
func stand_vor_kampf_merken() -> void:
	stand_vor_kampf = to_save_dict().duplicate(true)


func has_save_file() -> bool:
	return SaveManager.has_save(SaveManager.active_path())


func to_save_dict() -> Dictionary:
	var researched_list: Array = []
	for id in researched:
		researched_list.append(String(id))

	var party_list: Array = []
	for member in party:
		# Co-op-Gast-Helden gehören dem Gast, nicht diesem Spielstand.
		if member.has_meta(&"guest_peer"):
			continue
		party_list.append(member.to_dict())

	var reserve_list: Array = []
	for member in reserve:
		reserve_list.append(member.to_dict())

	var inventory_list: Array = []
	for item in inventory:
		inventory_list.append(item.to_dict())
	inventory_list.append_array(unbekannte_items.duplicate(true))
	var warteliste_list: Array = []
	for item in beute_warteliste:
		warteliste_list.append(item.to_dict())

	var consumables_dict := {}
	for id in consumables:
		consumables_dict[String(id)] = consumables[id]

	var materials_dict := {}
	for id in materials:
		materials_dict[String(id)] = materials[id]

	var cards_list: Array = []
	for card in cards:
		cards_list.append(card.to_dict())
	var archiv_list: Array = []
	for card in card_archive:
		archiv_list.append(card.to_dict())

	var orders_list: Array = []
	for order in merchant_orders:
		orders_list.append(MerchantOrders.to_dict(order))

	var bestiary_dict := {}
	for id in bestiary:
		bestiary_dict[String(id)] = bestiary[id]

	var data := {
		"version": SaveManager.VERSION,
		"gold": gold,
		"researched": researched_list,
		"party": party_list,
		"inventory": inventory_list,
		"beute_warteliste": warteliste_list,
		"funde": gefundenes().keys(),
		"consumables": consumables_dict,
		"materials": materials_dict,
		"cards": cards_list,
		"card_capacity": card_capacity,
		"card_archive": archiv_list,
		"storage_expansions": storage_expansions,
		"merchant_orders": orders_list,
		"language": language,
		"bestiary": bestiary_dict,
		"element_wissen": element_wissen.duplicate(true),
		"eigenheit_wissen": eigenheit_wissen.duplicate(),
		"medals": medals,
		"medaillen_gesamt": medaillen_gesamt,
		"medaillen_stufen": medaillen_stufen,
		"bestiarium_stufen": bestiarium_stufen,
		"farben_frei": farben_frei.map(func(id: StringName) -> String: return String(id)),
		"chronik": chronik.duplicate(),
		"hints_seen": hints_seen,
		"reserve": reserve_list,
		# Für die Spielstand-Übersicht (Slot-Auswahl).
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"playtime_s": spielzeit_s,
	}
	# Der Run eines Co-op-Gasts gehört der Welt des Hosts — nie speichern;
	# stattdessen der eigene, beiseitegelegte Run (falls einer lief).
	var zu_speichern: Dictionary = eigener_run if coop_guest_run else current_run
	if not zu_speichern.is_empty():
		data["current_run"] = _run_to_dict(zu_speichern)
	if not letzter_lauf.is_empty():
		var lauf := letzter_lauf.duplicate(true)
		lauf["bilanz"] = _bilanz_to_dict(lauf.get("bilanz", {}))
		data["letzter_lauf"] = lauf
	return data


## Hebt einen Stand aus einer älteren Speicherversion auf die aktuelle Form
## (SaveManager.VERSION), bevor apply_save_dict ihn übernimmt. Ändert sich das
## Dateiformat, kommt hier je Version ein Schritt dazu, in aufsteigender
## Folge. Version 1 » 2 (Helden-Inventare, Feld "items" je Held): nichts
## umzuformen — die Tränke bleiben im Vorrat, die Inventare beginnen leer.
## Was Ständen aus früheren Fassungen sonst fehlt, füllt apply_save_dict an Ort
## und Stelle (Medaillen-Summe, Chronik, Ebenen-Zählung des Laufs, Standardwerte).
static func stand_migrieren(data: Dictionary) -> Dictionary:
	return data


func apply_save_dict(data: Dictionary) -> void:
	data = stand_migrieren(data)
	gold = int(data.get("gold", 150))
	spielzeit_s = float(data.get("playtime_s", 0.0))

	researched.clear()
	for id_str in data.get("researched", []):
		researched.append(StringName(id_str))

	unbekannte_items.clear()
	_inventar_rest.clear()
	party.clear()
	for member_data in data.get("party", []):
		party.append(_held_laden(member_data))

	reserve.clear()
	for member_data in data.get("reserve", []):
		reserve.append(_held_laden(member_data))

	inventory.clear()
	for item_data in data.get("inventory", []):
		var item := ItemInstance.from_dict(item_data)
		if item != null:
			inventory.append(item)
		else:
			unbekannte_items.append((item_data as Dictionary).duplicate(true))
	beute_warteliste.clear()
	for item_data in data.get("beute_warteliste", []):
		var item := ItemInstance.from_dict(item_data)
		if item != null:
			beute_warteliste.append(item)
		else:
			unbekannte_items.append((item_data as Dictionary).duplicate(true))

	# „Neu“-Gedächtnis; Stände ohne das Feld kennen nur ihren jetzigen Besitz.
	funde.clear()
	for schluessel in data.get("funde", []):
		funde[String(schluessel)] = true
	for item in besitz():
		for schluessel in BeuteMarken.schluessel(item):
			funde[schluessel] = true

	consumables.clear()
	for id_str in data.get("consumables", {}).keys():
		consumables[StringName(id_str)] = int(data["consumables"][id_str])
	for id in _inventar_rest:
		add_consumable(id)
	_inventar_rest.clear()

	materials.clear()
	for id_str in data.get("materials", {}).keys():
		materials[StringName(id_str)] = int(data["materials"][id_str])

	cards.clear()
	for card_data in data.get("cards", []):
		cards.append(DungeonCard.from_dict(card_data))
	card_archive.clear()
	for card_data in data.get("card_archive", []):
		card_archive.append(DungeonCard.from_dict(card_data))

	card_capacity = int(data.get("card_capacity", 25))
	storage_expansions = int(data.get("storage_expansions", 0))

	merchant_orders.clear()
	for order_data in data.get("merchant_orders", []):
		merchant_orders.append(MerchantOrders.from_dict(order_data))

	# Die Sprache gehört zu den Optionen (settings.json): ist sie dort gesetzt,
	# gilt sie für jeden Slot; alte Stände ohne Wahl nehmen den Slot-Wert. Die
	# Systemsprache zählt hier nie — ein Stand ohne Sprachfeld ist deutsch.
	language = Loc.sprache_waehlen(_gewaehlte_sprache(), String(data.get("language", "de")), "")

	bestiary.clear()
	for id_str in data.get("bestiary", {}).keys():
		bestiary[StringName(id_str)] = int(data["bestiary"][id_str])

	element_wissen.clear()
	var wissen: Dictionary = data.get("element_wissen", {})
	for schluessel in wissen:
		var elemente: Array = []
		for element in wissen[schluessel]:
			elemente.append(int(element))
		element_wissen[String(schluessel)] = elemente
	eigenheit_wissen.clear()
	for id in data.get("eigenheit_wissen", []):
		eigenheit_wissen.append(String(id))

	medals = int(data.get("medals", 0))
	# Alte Spielstände: mindestens die vorhandenen Medaillen zählen als gesammelt.
	medaillen_gesamt = maxi(int(data.get("medaillen_gesamt", 0)), medals)
	medaillen_stufen = int(data.get("medaillen_stufen", 0))
	bestiarium_stufen = int(data.get("bestiarium_stufen", 0))
	farben_frei.clear()
	for id in data.get("farben_frei", []):
		if StringName(id) not in farben_frei:
			farben_frei.append(StringName(id))
	chronik.clear()
	var chronik_daten: Dictionary = data.get("chronik", _chronik_aus_altbestand())
	for schluessel in chronik_daten:
		chronik[String(schluessel)] = int(chronik_daten[schluessel])
	hints_seen = data.get("hints_seen", [])

	current_run = {}
	eigener_run = {}
	coop_guest_run = false
	# Läufe aus der Zeit vor den endlosen Ebenen werden einmal beendet (die
	# Ebenen-Zählung hat sich geändert); Karten und Helden bleiben.
	if data.has("current_run") and int(data["current_run"].get("ebenen_version", 1)) >= EBENEN_VERSION:
		current_run = _run_from_dict(data["current_run"])
	letzter_lauf = _letzter_lauf_from_dict(data.get("letzter_lauf"))
	pending_battle = {}
	_stand_uebernommen = true


## Held aus dem Spielstand. Angelegte Teile, die dieses Spiel nicht kennt,
## lässt Combatant.from_dict weg: Ihre Rohdaten kommen zu unbekannte_items.
## Ebenso das Inventar: Was nicht hineinpasst oder unbekannt ist, geht in den
## Vorrat (dort bleiben auch unbekannte IDs als Anzahl erhalten).
func _held_laden(member_data: Dictionary) -> Combatant:
	_inventar_rest.append_array(Combatant.items_aufteilen(member_data.get("items", []))["rest"])
	for liste in ["equipment", "weapon_set_b"]:
		for eintrag in member_data.get(liste, []):
			var roh: Variant = eintrag.get("item") if eintrag is Dictionary else null
			if roh is Dictionary and not ItemInstance.ist_bekannt(roh):
				unbekannte_items.append((roh as Dictionary).duplicate(true))
	return Combatant.from_dict(member_data)


## Letzter Lauf aus dem Spielstand; Stände ohne den Schlüssel: keiner.
func _letzter_lauf_from_dict(data: Variant) -> Dictionary:
	if not data is Dictionary or (data as Dictionary).is_empty():
		return {}
	var namen: Variant = data.get("karte")
	var bilanz: Variant = data.get("bilanz")
	return {
		"karte": (namen as Dictionary).duplicate(true) if namen is Dictionary else {},
		"stufe": int(data.get("stufe", 1)),
		"ebene": int(data.get("ebene", 1)),
		"ausgang": String(data.get("ausgang", "")),
		"serie": _serie_lesen(data.get("serie", 0)),
		"bilanz": _bilanz_from_dict(bilanz, true) if bilanz is Dictionary and not (bilanz as Dictionary).is_empty() else {},
		"ende_s": float(data.get("ende_s", 0.0)),
	}


func _run_to_dict(run: Dictionary) -> Dictionary:
	var explored_out := {}
	var explored_by_floor: Dictionary = run.get("explored_by_floor", {})
	for floor_idx in explored_by_floor:
		var cells: Array = []
		for cell in explored_by_floor[floor_idx]:
			cells.append([cell.x, cell.y])
		explored_out[str(floor_idx)] = cells
	var pos: Vector2 = run.get("player_pos", Vector2.ZERO)
	var out := {
		"ebenen_version": EBENEN_VERSION,
		"card": run["card"].to_dict(),
		"floor": run.get("floor", 0),
		"defeated": run.get("defeated", []),
		"opened": run.get("opened", []),
		"events_used": run.get("events_used", []),
		"player_pos": [pos.x, pos.y],
		"boss_defeated": run.get("boss_defeated", false),
		"serie": _serie_lesen(run.get("serie", 0)),
		"explored_by_floor": explored_out,
	}
	# Rastlager: ob der besiegte Boss für die Serie zählt.
	if run.has("boss_zaehlt"):
		out["boss_zaehlt"] = bool(run["boss_zaehlt"])
	if run.has("gegner_by_floor"):
		out["gegner_by_floor"] = run["gegner_by_floor"]
	if run.has("blessing"):
		out["blessing"] = String(run["blessing"])
	# Rastlager: Belohnungskarte und ob sie ins Lager passte.
	if run.get("reward") is DungeonCard:
		out["reward"] = (run["reward"] as DungeonCard).to_dict()
		out["reward_added"] = bool(run.get("reward_added", false))
	# Geöffnete Tresore und schon gezeigte Ebenen-Hinweise (je Ebene).
	for liste in ["tresore", "hinweise", "schluessel"]:
		if run.has(liste):
			out[liste] = run[liste]
	# Fahrende Händler: getauschte Angebote je Ereignis (Ebenen-ID » Indizes).
	if run.has("haendler_genutzt"):
		out["haendler_genutzt"] = (run["haendler_genutzt"] as Dictionary).duplicate(true)
	if run.has("bilanz"):
		out["bilanz"] = _bilanz_to_dict(run["bilanz"])
	return out


## Bilanz fürs Speichern: die Seltenheiten der Items als Text-Schlüssel (JSON).
## Eine leere Bilanz (Lauf aus einem alten Stand) bleibt leer.
static func _bilanz_to_dict(bilanz: Dictionary) -> Dictionary:
	if bilanz.is_empty():
		return {}
	var out := bilanz.duplicate(true)
	var items := {}
	for rarity in bilanz.get("items", {}):
		items[str(rarity)] = int(bilanz["items"][rarity])
	out["items"] = items
	return out


## Bilanz aus dem Spielstand. vorhanden = false: der Lauf stammt aus einem
## älteren Stand ohne Bilanz und bekommt eine Teil-Bilanz ab jetzt.
func _bilanz_from_dict(gespeichert: Dictionary, vorhanden: bool) -> Dictionary:
	var bilanz := neue_bilanz(not vorhanden)
	for schluessel in ["gold", "xp", "medaillen", "materialien", "kaempfe", "level_auf"]:
		bilanz[schluessel] = int(gespeichert.get(schluessel, 0))
	bilanz["start_s"] = float(gespeichert.get("start_s", spielzeit_s))
	bilanz["teilweise"] = bool(gespeichert.get("teilweise", bilanz["teilweise"]))
	var items_in: Dictionary = gespeichert.get("items", {})
	for rarity_str in items_in:
		bilanz["items"][int(rarity_str)] = int(items_in[rarity_str])
	return bilanz


func _run_from_dict(data: Dictionary) -> Dictionary:
	var explored_by_floor := {}
	var explored_in: Dictionary = data.get("explored_by_floor", {})
	for floor_str in explored_in.keys():
		var cells := {}
		for pair in explored_in[floor_str]:
			cells[Vector2i(int(pair[0]), int(pair[1]))] = true
		explored_by_floor[int(floor_str)] = cells
	var pos: Array = data.get("player_pos", [0, 0])
	var defeated: Array = []
	for id in data.get("defeated", []):
		defeated.append(int(id))
	var opened: Array = []
	for id in data.get("opened", []):
		opened.append(int(id))
	var events_used: Array = []
	for id in data.get("events_used", []):
		events_used.append(int(id))
	var run := {
		"card": DungeonCard.from_dict(data.get("card", {})),
		"floor": int(data.get("floor", 0)),
		"defeated": defeated,
		"opened": opened,
		"events_used": events_used,
		"player_pos": Vector2(float(pos[0]), float(pos[1])),
		"boss_defeated": bool(data.get("boss_defeated", false)),
		"serie": _serie_lesen(data.get("serie", 0)),
		"explored_by_floor": explored_by_floor,
	}
	if data.has("boss_zaehlt"):
		run["boss_zaehlt"] = bool(data["boss_zaehlt"])
	if data.has("gegner_by_floor"):
		run["gegner_by_floor"] = (data["gegner_by_floor"] as Dictionary).duplicate(true)
	if data.has("blessing"):
		run["blessing"] = StringName(data["blessing"])
	if data.get("reward") is Dictionary:
		run["reward"] = DungeonCard.from_dict(data["reward"])
		run["reward_added"] = bool(data.get("reward_added", false))
	for liste in ["tresore", "hinweise", "schluessel"]:
		if data.has(liste):
			run[liste] = (data[liste] as Array).map(func(e: Variant) -> int: return int(e))
	if data.has("haendler_genutzt"):
		var genutzt := {}
		for schluessel in (data["haendler_genutzt"] as Dictionary):
			genutzt[str(schluessel)] = (data["haendler_genutzt"][schluessel] as Array).map(
				func(e: Variant) -> int: return int(e))
		run["haendler_genutzt"] = genutzt
	run["bilanz"] = _bilanz_from_dict(data.get("bilanz", {}), data.has("bilanz"))
	return run
