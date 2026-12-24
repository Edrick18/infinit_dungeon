extends Node
## Autoload "GameState": persistenter Spielzustand über Szenenwechsel hinweg —
## Party, Gold, Inventar, Wissen, Dungeon-Fortschritt — gespeichert über SaveManager.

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

## Fortschritt im Haupt-Dungeon: Ebenen-Index (ab 0) direkt nach dem tiefsten
## besiegten Boss, immer ein Vielfaches von 3; 0 = noch keiner besiegt. Bis
## dorthin geht der Einstieg (einstiegs_ebenen). Wächst nur.
var tiefste_ebene := 0
## Echo: Boss-Nummer (int, ab 1) » Siege, die zählen (partei_ueberlegen). Jeder
## macht diesen Boss stärker und seine Beute besser (DungeonCard.LEGACY_*).
var echo: Dictionary = {}
## Erste Siege über die großen Bosse mit Namen: Boss-ID (GrosseBosse) »
## {"zeit": Unix-Zeit, "level": Party-Level im Kampf}. Fehlt einer, ist er offen.
var grosse_bosse: Dictionary = {}
## Verbrauchte Boss-Essenzen: Boss-ID (GrosseBosse) » Zahl. Die verdienten stehen
## nirgends, sie folgen aus grosse_bosse und echo (essenzen_verdient).
var essenzen_verbraucht: Dictionary = {}
## Offene Wahlen nach ersten Siegen über Bosse des Haupt-Dungeons (BossWahl),
## älteste zuerst. Jede bleibt mit ihren Angeboten hier, bis gewählt ist.
var boss_wahlen: Array[Dictionary] = []
## Rohdaten der Karten aus Ständen vor dem Haupt-Dungeon (Lager und Archiv).
## Das Spiel liest sie nicht; to_save_dict schreibt sie unverändert zurück.
var karten_alt: Array = []
var karten_alt_archiv: Array = []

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
## Spielstand — "bosse" (Haupt-Dungeon und Portale), "hoechste_stufe" (eines
## besiegten Bosses), "hoechste_ebene" (betreten, ab 1), "portale"
## (abgeschlossene Portal-Karten), "kaempfe", "helden_gefallen",
## "wiedergeburten", "gold" (verdient). "dungeons" ist ein Altwert aus der Zeit
## der Karten: bleibt im Stand, zählt nicht weiter. Ständen ohne Chronik füllt
## sie StandMigration.
var chronik: Dictionary = {}


func chronik_add(schluessel: String, wert := 1) -> void:
	chronik[schluessel] = chronik_wert(schluessel) + wert


func chronik_wert(schluessel: String) -> int:
	return int(chronik.get(schluessel, 0))


## Eigenen Haupt-Lauf auf dieser Ebene (Index) begonnen oder fortgesetzt.
func _chronik_ebene(ebene: int) -> void:
	chronik["hoechste_ebene"] = maxi(chronik_wert("hoechste_ebene"), ebene + 1)


## Stände ohne Chronik: was sich aus den Helden ablesen lässt, sonst 0.
func _chronik_aus_altbestand() -> Dictionary:
	var wiedergeburten := 0
	for member in party + reserve:
		wiedergeburten += member.rebirths
	return {"wiedergeburten": wiedergeburten}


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

## Laufender Dungeon-Besuch, leer = keiner. Schlüssel (lauf_dict_neu):
##  "card" DungeonCard der Ebene (Haupt-Dungeon: ebenen_karte_bauen, wird nie
##  gespeichert; im Portal die Portal-Karte), "floor" Ebenen-Index ab 0 (im
##  Portal der lokale Index 0..portal_ebenen), "run_seed" (bestimmt die Portale
##  des Laufs), "einstieg" (Ebenen-Index beim Start), "defeated", "opened",
##  "events_used", "player_pos", "boss_defeated", "serie", "boss_zaehlt",
##  "neuer_rekord" (der Boss dieser Ebene hob tiefste_ebene), "bilanz",
##  "explored_by_floor" {Ebene: {Vector2i: true}}, "gegner_by_floor",
##  "blessing", "tresore", "hinweise", "schluessel", "haendler_genutzt".
## Nur im Portal: "portal" {"ebene", "event_id", "ort_id", "bilanz_start"} und
## "stapel" [der beiseitegelegte Haupt-Lauf, lebend]. Das Layout kommt
## deterministisch aus Karte und Ebene.
## explored_by_floor hält den Fog-of-War-Fortschritt über Szenenwechsel
## (z.B. Kämpfe) hinweg am Leben — er wird nur bei einer neuen Ebene oder
## einem neuen Lauf zurückgesetzt, nicht nach jedem Kampf.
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


## Gast tritt dem Dungeon des Hosts bei: den eigenen Run beiseitelegen.
func koop_lauf_beginnen(run: Dictionary) -> void:
	if not coop_guest_run and not current_run.is_empty():
		eigener_run = current_run
	current_run = run
	coop_guest_run = true
	# lauf_dict_neu lief noch als eigener Lauf: die Karte ohne das eigene Echo.
	var karte: Variant = run.get("card")
	if karte is DungeonCard and karte.haupt_ebene >= 0 and not _ist_portal_lauf(run):
		run["card"] = ebenen_karte_bauen(int(run.get("floor", 0)))


## Gast verlässt den Dungeon des Hosts (Esc, Dungeon zu, Session weg): der
## eigene Run (falls einer lief) ist wieder da. Der Lauf des Hosts verfällt
## ganz, auch mit einem Portal (Stapel und Portal-Karte liegen in ihm).
func koop_lauf_beenden() -> void:
	if not coop_guest_run:
		return  # der laufende Run ist schon der eigene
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
## "unbekannte_items" und "unbekannte_affixe" (Anzahl), "umbau" (Bericht von
## StandMigration), "lauf_verworfen" und "portal_verworfen" (true). Das
## Hauptmenü zeigt es einmal an und leert es.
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
	tiefste_ebene = 0
	echo.clear()
	grosse_bosse = {}
	essenzen_verbraucht = {}
	boss_wahlen.clear()
	_erstsieg_teil = null
	karten_alt = []
	karten_alt_archiv = []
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
## Aufrufer gut. Das Teil eines ersten Siegs (_erstsieg_buchen) kommt danach dazu
## und steht vorn: Es zählt nicht zum Deckel.
func beute_deckeln(items: Array[ItemInstance], deckel: int) -> Dictionary:
	var filter := beute_filter()
	var stufe := schwaechste_stufe()
	var verkauft := func(item: ItemInstance) -> bool:
		return bool(filter["an"]) and BeuteFilter.trifft(item, filter, stufe)
	var geschuetzt := func(item: ItemInstance) -> bool:
		return BeuteFilter.behaelt(item, filter)
	var ergebnis := LootGenerator.funde_deckeln(items, deckel, verkauft, geschuetzt)
	if _erstsieg_teil != null:
		(ergebnis["items"] as Array).push_front(_erstsieg_teil)
		_erstsieg_teil = null
	return ergebnis


## Wohin Beute gekommen ist (beute_aufnehmen).
enum BeuteWeg { TASCHEN, WARTET, VERKAUFT }


## Einlass für BEUTE (Kampf, Truhen, Ereignisse, Tresor, Koop): Erst prüft der
## Auto-Verkauf-Filter (Settings.beute_filter, wenn „an“) — ein Treffer wird
## sofort zu Gold. Sonst wie item_aufnehmen. Händler-Käufe und Schmiede-
## Ergebnisse gehen NICHT hierüber: Was man kauft oder baut, bleibt. Das Teil
## eines ersten Siegs (META_ERSTSIEG) verkauft der Filter nie.
func beute_aufnehmen(item: ItemInstance) -> BeuteWeg:
	if item != null:
		var filter := beute_filter()
		if bool(filter["an"]) and not item.has_meta(META_ERSTSIEG) \
				and BeuteFilter.trifft(item, filter, schwaechste_stufe()):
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


## Schnitt der eigenen Helden, ohne die der Co-op-Gäste (Liste der großen Bosse).
func eigenes_party_level() -> int:
	var helden := eigene_helden()
	if helden.is_empty():
		return 1
	var summe := 0
	for held in helden:
		summe += held.level
	return maxi(1, roundi(float(summe) / helden.size()))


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


# --- Händler-Aufträge ----------------------------------------------------------

## Freie Auftrags-Slots nachfüllen (beim Betreten des Händlers und beim
## Start eines Laufs). Aufträge ohne Fortschritt, deren Ziel es auf den
## erreichbaren Ebenen nicht gibt, weichen dabei neuen.
func ensure_orders() -> void:
	var schnitt := average_party_level()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in merchant_orders.size():
		if MerchantOrders.ist_hinfaellig(merchant_orders[i], schnitt, self):
			merchant_orders[i] = MerchantOrders.make_order(schnitt, rng, self)
	while merchant_orders.size() < MerchantOrders.ORDER_SLOTS:
		merchant_orders.append(MerchantOrders.make_order(schnitt, rng, self))


## Erfüllten Auftrag abgeben: zieht bei Lieferaufträgen die Materialien ein,
## gewährt die Belohnung und rückt einen neuen Auftrag nach.
func claim_order(order: Dictionary) -> bool:
	if order not in merchant_orders or not MerchantOrders.is_complete(order, self):
		return false
	var reward: Dictionary = order.get("reward", {})
	var art := String(reward.get("kind", ""))
	# Vor dem Abbuchen: Für eine unbekannte Belohnung wird nichts eingezogen.
	if art not in ["gold", "materials"]:
		push_warning("Auftrag mit unbekannter Belohnung „%s“ bleibt offen" % art)
		return false
	if order["type"] == "deliver":
		if not pay({"materials": {order["material"]: order["count"]}}):
			return false
	match art:
		"gold":
			gold += int(reward.get("gold", 0))
		"materials":
			var mats: Dictionary = reward.get("materials", {})
			for id in mats:
				add_material(id, mats[id])
	merchant_orders.erase(order)
	ensure_orders()
	return true


## Kampf gewonnen » Jagd-Aufträge zählen mit.
func note_kills(count: int) -> void:
	for order in merchant_orders:
		if order["type"] == "hunt":
			order["progress"] = mini(int(order["count"]), int(order["progress"]) + count)


## Eine Gegner-Eigenheit hat im Kampf gewirkt » Eigenheits-Aufträge zählen mit.
func note_eigenheit(eigenheit: StringName) -> void:
	MerchantOrders.eigenheit_zaehlen(merchant_orders, eigenheit)


## Boss besiegt (Haupt-Dungeon oder Portal) » passende Boss-Aufträge
## „clear“ (Biom ab Stufe) erfüllen.
func note_boss_cleared(biome: int, stufe: int) -> void:
	for order in merchant_orders:
		if order["type"] == "clear" and int(order["progress"]) < 1 \
				and biome == int(order["biome"]) and stufe >= int(order["min_tier"]):
			order["progress"] = 1


# --- Bilanz eines Laufs ----------------------------------------------------------

## Bilanz für „Dungeon abgeschlossen“: Summen über den Lauf. items =
## Rarität (int) » Anzahl; portale = abgeschlossene Portal-Karten; start_s =
## Spielzeit beim Start; teilweise = der Lauf begann in einem älteren Stand
## ohne Bilanz.
func neue_bilanz(teilweise := false) -> Dictionary:
	return {"gold": 0, "xp": 0, "items": {}, "medaillen": 0, "materialien": 0,
		"kaempfe": 0, "level_auf": 0, "portale": 0, "start_s": spielzeit_s, "teilweise": teilweise}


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
	zeilen.append(Loc.pick("+%d Mini-Medaillen  ·  +%d Materialien  ·  %d Levelaufstiege  ·  %d Min.",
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


## Momentaufnahme des laufenden eigenen Laufs: {"einstieg" (Ebene, ab 1),
## "ebene" (erreichte Ebene des Haupt-Dungeons, ab 1), "ausgang" (AUSGANG_*,
## leer = läuft noch), "serie" (gespeicherte Serie), "bilanz", "ende_s"
## (Spielzeit der Aufnahme), "portale" (abgeschlossene Portal-Karten)}. Leer
## ohne Lauf und als Co-op-Gast — dessen Lauf gehört der Welt des Hosts.
func lauf_stand(ausgang := "") -> Dictionary:
	if coop_guest_run or not current_run.get("card") is DungeonCard:
		return {}
	var bilanz: Dictionary = current_run.get("bilanz", {})
	return {
		"einstieg": int(_haupt_lauf().get("einstieg", 0)) + 1,
		"ebene": haupt_ebene() + 1,
		"ausgang": ausgang,
		"serie": serie_gespeichert(),
		"bilanz": bilanz.duplicate(true),
		"ende_s": spielzeit_s,
		"portale": int(bilanz.get("portale", 0)),
	}


## „Einstieg ab Ebene 4“ zu einem Lauf-Stand; leer bei Läufen aus der Zeit der
## Karten (ohne "einstieg").
static func einstieg_text(lauf: Dictionary) -> String:
	var einstieg := int(lauf.get("einstieg", 0))
	if einstieg <= 0:
		return ""
	return Loc.pick("Einstieg ab Ebene %d", "Entered at floor %d") % einstieg


static func ausgang_text(ausgang: String) -> String:
	match ausgang:
		AUSGANG_SIEG:
			return Loc.pick("Boss besiegt", "boss defeated")
		AUSGANG_NIEDERLAGE:
			return Loc.pick("Niederlage", "defeat")
		AUSGANG_ABBRUCH:
			return Loc.pick("beendet", "ended")
	return ""


## Sachliche Zeilen zu einem Lauf-Stand (leer ohne Stand): Einstieg,
## erreichte Ebene — bei einem beendeten Lauf mit Ausgang, mit Serie auch
## sie —, abgeschlossene Portal-Karten, dann die Bilanz.
## Die Dauer zählt bis zur Aufnahme, nicht bis jetzt.
static func lauf_zeilen(lauf: Dictionary) -> Array[String]:
	var zeilen: Array[String] = []
	if lauf.is_empty():
		return zeilen
	var einstieg := einstieg_text(lauf)
	if not einstieg.is_empty():
		zeilen.append(einstieg)
	var erreicht := Loc.pick("Erreicht: Ebene %d", "Reached: floor %d") % int(lauf.get("ebene", 1))
	var ausgang := ausgang_text(String(lauf.get("ausgang", "")))
	if not ausgang.is_empty():
		erreicht += "  ·  " + ausgang
	var serie_stand := int(lauf.get("serie", 0))
	if serie_stand > 0:
		erreicht += "  ·  " + Loc.pick("Serie %d", "streak %d") % serie_stand
	zeilen.append(erreicht)
	if int(lauf.get("portale", 0)) > 0:
		zeilen.append(Loc.pick("Portal-Karten: %d", "Portal maps: %d") % int(lauf["portale"]))
	zeilen.append_array(bilanz_zeilen(lauf.get("bilanz", {}), float(lauf.get("ende_s", 0.0))))
	return zeilen


## Was das Ende des laufenden Laufs bedeutet (Niederlage, Dungeon verlassen):
## was bleibt, bis zu welcher Ebene der Einstieg geht, dass eine Serie endet,
## dass das Ende heilt und dass eine Portal-Karte mit dem Lauf endet.
## Der Lauf eines Co-op-Gasts gehört dem Host: ohne Zeile zum Einstieg.
func lauf_ende_zeilen() -> Array[String]:
	var zeilen: Array[String] = [
		Loc.pick("Der Lauf endet. XP und Beute bleiben.", "The run ends. XP and loot are kept.")]
	if tiefste_ebene > 0 and not coop_guest_run:
		zeilen.append(Loc.pick("Wiedereinstieg bis Ebene %d.", "Re-entry up to floor %d.") % (tiefste_ebene + 1))
	# Die gespeicherte Serie, nicht die wirksame: Auch der Lauf eines
	# Co-op-Hosts verliert sie, obwohl sie online ruht.
	var serie_ende := DungeonGenerator.serie_endet_zeile(serie_gespeichert())
	if not serie_ende.is_empty():
		zeilen.append(serie_ende)
	zeilen.append(Loc.pick("Die Party wird geheilt.", "The party is healed."))
	if im_portal():
		zeilen.append(Loc.pick("Die Portal-Karte endet mit dem Lauf.", "The portal map ends with the run."))
	return zeilen


## Zeilen des Niederlage-Bildschirms (vor clear_run aufrufen): was das Ende
## bedeutet, danach Stand und Bilanz des Laufs.
func niederlage_zeilen() -> Array[String]:
	var zeilen := lauf_ende_zeilen()
	zeilen.append_array(lauf_zeilen(lauf_stand()))
	return zeilen


## Hält den endenden eigenen Lauf als letzter_lauf fest. Ohne Angabe zählt,
## ob der Boss der Haupt-Ebene besiegt ist (Rastlager » Stadt) oder nicht.
func _lauf_merken(ausgang := "") -> void:
	if ausgang.is_empty():
		ausgang = AUSGANG_SIEG if _haupt_lauf().get("boss_defeated", false) else AUSGANG_ABBRUCH
	var stand := lauf_stand(ausgang)
	if not stand.is_empty():
		letzter_lauf = stand


## Form der gespeicherten Läufe. 3 (StandMigration.LAUF_HAUPT): ein
## Haupt-Dungeon, die Ebene folgt aus "floor", Portale mit Stapel. Ältere Läufe
## gehören zu Karten, die es nicht mehr gibt: StandMigration beendet sie, das
## Laden verwirft Reste. 4: Ebene 5 und 14 haben eine feste Art und damit einen
## anderen Grundriss (HauptDungeon.VORGABEN, _ebene_veraltet).
const EBENEN_VERSION := 4
## So viele Läufe liegen höchstens auf dem Stapel (kein Portal im Portal).
const STAPEL_TIEFE_MAX := 1
## Ort-ID eines Portals = PORTAL_ORT_BASIS + laufende Nummer. Gleicher Wert wie
## Net.PORTAL_ORT_BASIS; hier eigens, weil Net erst nach GameState entsteht.
const PORTAL_ORT_BASIS := 1000000


## Läuft gerade ein eigener Dungeon (nicht der eines Co-op-Hosts)? Verlassen
## ist verlassen (Lutz 2026-11-12): Einen eigenen Lauf gibt es nur IM Dungeon.
## In der Stadt steht man damit nur, bis die Weiche (main_menu.gd) oder das
## Portal zurück in den Dungeon führt — nach dem Laden eines Stands, der im
## Dungeon endete, oder nach einer Co-op-Sitzung als Gast.
func eigener_lauf_aktiv() -> bool:
	return not current_run.is_empty() and not coop_guest_run


## Frischer Haupt-Lauf ab Ebenen-Index ab_ebene. run_seed 0 = würfeln (immer
## 1 bis 2^32 - 1).
func lauf_dict_neu(ab_ebene: int, run_seed := 0) -> Dictionary:
	var ebene := maxi(0, ab_ebene)
	return {
		"card": ebenen_karte_bauen(ebene),
		"floor": ebene,
		"einstieg": ebene,
		"run_seed": _run_seed_gueltig(run_seed),
		"defeated": [],
		"opened": [],
		"events_used": [],
		"player_pos": Vector2.ZERO,
		"boss_defeated": false,
		"serie": 0,
		"explored_by_floor": {},
		"bilanz": neue_bilanz(),
	}


## 32 Bit (geht so exakt durch JSON) und nie 0; 0 heißt „würfeln“.
static func _run_seed_gueltig(run_seed: int) -> int:
	var wert := run_seed & 0xFFFFFFFF
	return wert if wert != 0 else maxi(1, randi())


## EINZIGE Quelle der Karte einer Haupt-Ebene (Start, Ebenenwechsel, Laden,
## Co-op-Beitritt): die Welt-Karte, auf Boss-Ebenen mit dem eigenen Echo. Im
## Lauf eines Co-op-Hosts zählt das Echo des Gasts nicht.
func ebenen_karte_bauen(ebene: int) -> DungeonCard:
	var karte := HauptDungeon.karte_fuer(maxi(0, ebene))
	var siege := 0 if coop_guest_run else echo_wirksam(maxi(0, ebene))
	if siege > 0 and karte != null:
		karte.legendary = true
		karte.times_completed = siege
	return karte


## Startet einen Lauf im Haupt-Dungeon. ab_ebene: Ebenen-Index des Einstiegs,
## begrenzt auf den nächsten erlaubten darunter (einstiegs_ebenen).
func start_run(ab_ebene := 0, run_seed := 0) -> void:
	# Liefe noch ein Dungeon, verwürfe ihn der neue: als letzten Lauf merken.
	_lauf_merken()
	# Der Start eines Laufs heilt: frische Party (HP und MP voll).
	heal_party()
	# Aufträge zählen ab dem ersten Lauf mit, auch ohne Händlerbesuch davor.
	ensure_orders()
	var einstieg := 0
	for ebene in einstiegs_ebenen():
		if ebene <= ab_ebene:
			einstieg = maxi(einstieg, ebene)
	# Vor dem Bau der Karte: Im eigenen Lauf gilt das eigene Echo.
	coop_guest_run = false
	current_run = lauf_dict_neu(einstieg, run_seed)
	_chronik_ebene(einstieg)
	# Co-op: „Dungeon von (Spielername) — joinen“ an alle Gäste.
	var net := _net()
	if net != null:
		net.notify_dungeon_opened()


## Alle Einstiege (Ebenen-Index): Ebene 1 und jeder Abschnitt nach einem
## besiegten Boss.
func einstiegs_ebenen() -> Array[int]:
	return HauptDungeon.einstiegsebenen(tiefste_ebene)


## Vorgewählter Einstieg: der tiefste, dessen Gegnerstufe höchstens dem
## Party-Schnitt entspricht (mindestens Ebene 1).
func einstieg_vorgabe() -> int:
	var schnitt := average_party_level()
	var vorgabe := 0
	for ebene in einstiegs_ebenen():
		if HauptDungeon.stufe(ebene) <= schnitt:
			vorgabe = maxi(vorgabe, ebene)
	return vorgabe


# --- Portale: der Haupt-Lauf liegt solange auf dem Stapel --------------------------

static func _ist_portal_lauf(run: Dictionary) -> bool:
	var stapel: Variant = run.get("stapel")
	return run.get("portal") is Dictionary and stapel is Array \
		and not (stapel as Array).is_empty() and stapel[0] is Dictionary


## Ist die Party gerade in einer Portal-Karte?
func im_portal() -> bool:
	return _ist_portal_lauf(current_run)


## Der Lauf im Haupt-Dungeon, auch während eines Portals.
func _haupt_lauf() -> Dictionary:
	return current_run["stapel"][0] if im_portal() else current_run


## Ebenen-Index im Haupt-Dungeon; im Portal der Ebene, auf der es steht. Ohne
## Lauf 0.
func haupt_ebene() -> int:
	return int(_haupt_lauf().get("floor", 0))


## Wo die Party steht, eindeutig fürs Netz: Haupt-Ebene = ihr Index, Portal =
## PORTAL_ORT_BASIS + Nummer, ohne Lauf -1.
func ort_id_aktuell() -> int:
	if current_run.is_empty():
		return -1
	if im_portal():
		return PORTAL_ORT_BASIS + int(current_run["portal"].get("ort_id", 0))
	return haupt_ebene()


## Betritt eine Portal-Karte: Der Haupt-Lauf kommt unverändert auf den Stapel,
## der Portal-Lauf beginnt auf seiner Ebene 0 und teilt mit ihm Bilanz, Serie
## und Lauf-Seed. Ein Segen gilt für den nächsten Kampf und geht deshalb mit,
## auf dem Rückweg ebenso. event_id: ID des Portals, wie
## sie in "events_used" steht (Ebenen-ID). false (nichts geändert): kein Lauf,
## schon im Portal, Portal verbraucht oder keine Portal-Karte. Heilt nicht und ruft Net nicht.
func portal_betreten(karte: DungeonCard, event_id: int, ort_id := 0) -> bool:
	if karte == null or karte.portal_ebenen <= 0 or current_run.is_empty() \
			or (current_run.get("stapel", []) as Array).size() >= STAPEL_TIEFE_MAX \
			or event_id in (current_run.get("events_used", []) as Array):
		return false
	var haupt := current_run
	var bilanz := _bilanz()
	current_run = {
		"card": karte,
		"floor": 0,
		"run_seed": int(haupt.get("run_seed", 0)),
		"defeated": [],
		"opened": [],
		"events_used": [],
		"player_pos": Vector2.ZERO,
		"boss_defeated": false,
		"serie": _serie_lesen(haupt.get("serie", 0)),
		"explored_by_floor": {},
		"bilanz": bilanz,
		"portal": {"ebene": int(haupt.get("floor", 0)), "event_id": event_id, "ort_id": ort_id,
			"bilanz_start": bilanz.duplicate(true)},
		"stapel": [haupt],
	}
	_segen_mitnehmen(haupt, current_run)
	flee_grace_enemy = -1  # gehört zu einem Gegner der Haupt-Ebene
	return true


func _segen_mitnehmen(von: Dictionary, nach: Dictionary) -> void:
	if von.has("blessing"):
		nach["blessing"] = von["blessing"]
		von.erase("blessing")


const PORTAL_GOLD_BASIS := 20  ## Grundwert für Scaling.gold_preis
const PORTAL_MATERIAL_MENGE := 2


## Zurück in den Haupt-Dungeon, genau an die Stelle vor dem Portal; das Portal
## ist verbraucht. erfolg = Portal-Boss besiegt: Abschlussprämie und Chronik.
## Rückgabe: {"erfolg", "gold", "material_id", "material_menge", "ebene"
## (Index der Haupt-Ebene)}. Außerhalb eines Portals passiert nichts (erfolg
## false). Heilt nicht und ruft Net nicht.
func portal_verlassen(erfolg: bool) -> Dictionary:
	var ergebnis := {"erfolg": false, "gold": 0, "material_id": &"", "material_menge": 0,
		"ebene": haupt_ebene()}
	if not im_portal():
		return ergebnis
	var karte: Variant = current_run.get("card")
	var haupt := _haupt_lauf()
	haupt["bilanz"] = _bilanz()
	haupt["serie"] = _serie_lesen(current_run.get("serie", 0))
	_segen_mitnehmen(current_run, haupt)
	var event_id := int(current_run["portal"].get("event_id", -1))
	if not haupt.has("events_used"):
		haupt["events_used"] = []
	if event_id >= 0 and event_id not in haupt["events_used"]:
		haupt["events_used"].append(event_id)
	current_run = haupt
	flee_grace_enemy = -1
	if not erfolg or not karte is DungeonCard:
		return ergebnis
	var praemie := portal_praemie(karte)
	ergebnis.merge(praemie, true)
	ergebnis["erfolg"] = true
	gold += int(praemie["gold"])
	add_material(praemie["material_id"], int(praemie["material_menge"]))
	# Nach dem Rücksprung: Die Prämie steht in der Bilanz des Haupt-Laufs.
	bilanz_add("gold", int(praemie["gold"]))
	bilanz_add("materialien", int(praemie["material_menge"]))
	bilanz_add("portale")
	chronik_add("portale")
	return ergebnis


## Prämie einer abgeschlossenen Portal-Karte (ohne Zufall): Gold nach Stufe und
## Seltenheit, dazu der Werkstoff ihrer Stufe, den die Gegner ihres Bioms am
## häufigsten tragen.
static func portal_praemie(karte: DungeonCard) -> Dictionary:
	var anzahl := {&"erz": 0, &"leder": 0, &"kristall": 0}
	for archetype in EnemyLibrary.archetypes_for_biome(karte.biome, false, maxi(1, karte.tier)):
		var art: StringName = LootGenerator.ARCHETYPE_MATERIALS.get(archetype.id, &"")
		if anzahl.has(art):
			anzahl[art] += 1
	var haeufigste := &"erz"
	for art: StringName in anzahl:
		if anzahl[art] > anzahl[haeufigste]:
			haeufigste = art
	return {
		"gold": roundi(Scaling.gold_preis(PORTAL_GOLD_BASIS, karte.tier) * karte.rarity_loot_mult()),
		"material_id": MaterialLibrary.werkstoff(haeufigste, MaterialLibrary.stufe_fuer_karte(karte.tier)),
		"material_menge": PORTAL_MATERIAL_MENGE,
	}


## Beendet den Lauf (Rastlager » Stadt, Niederlage, Dungeon verlassen) und
## heilt die Party. ausgang: AUSGANG_NIEDERLAGE nach einem Wipe, AUSGANG_ABBRUCH
## beim Verlassen, sonst leer (siehe _lauf_merken). Gilt auch im Portal: Der
## Haupt-Lauf auf dem Stapel endet mit.
func clear_run(ausgang := "") -> void:
	_lauf_merken(ausgang)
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
		net.notify_dungeon_closed()


## Zur nächsten Ebene: Es geht nie zurück nach oben, deshalb fallen alle
## Daten der alten Ebene weg (besiegte Gegner, Truhen, Events, erkundete
## Felder, Tresor …) — so wächst der Spielstand bei endlosen Ebenen nicht mit.
## Die Bilanz des Laufs bleibt bis zur Rückkehr in die Stadt.
const EBENEN_DATEN := ["defeated", "opened", "events_used", "tresore", "hinweise", "schluessel"]


## neue_ebene: Ebenen-Index; im Portal der lokale Index der Portal-Karte. Dort
## bleiben Karte, Serie und Fortschritt, wie sie sind.
func ebene_wechseln(neue_ebene: int) -> void:
	if current_run.is_empty():
		return
	var ziel := maxi(0, neue_ebene)
	if not im_portal():
		if not coop_guest_run:
			# Vor dem Zurücksetzen: „Weiter hinab“ nach einem Boss, der zählt, erhöht
			# die Serie. Der Lauf eines Co-op-Hosts gehört nicht diesem Spielstand.
			current_run["serie"] = serie_nach_abstieg()
			var alt := int(current_run.get("floor", 0))
			if current_run.get("boss_defeated", false) and DungeonGenerator.boss_nummer(alt) > 0:
				tiefste_ebene = maxi(tiefste_ebene, alt + 1)
			_chronik_ebene(ziel)
		current_run["card"] = ebenen_karte_bauen(ziel)
	current_run["floor"] = ziel
	_ebene_frisch(current_run)


## Die Ebene eines Laufs beginnt von vorn: Party am Eingang, alles unberührt.
## Bilanz, Serie, Segen, Einstieg und Lauf-Seed bleiben.
static func _ebene_frisch(run: Dictionary) -> void:
	run["player_pos"] = Vector2.ZERO
	run["boss_defeated"] = false
	for liste in EBENEN_DATEN:
		run[liste] = []
	run["explored_by_floor"] = {}
	for schluessel in ["boss_zaehlt", "neuer_rekord", "gegner_by_floor", "haendler_genutzt"]:
		run.erase(schluessel)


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


## Wirksame Serie für Bonus und HUD-Chip. In einer Portal-Karte gilt sie nicht.
func serie() -> int:
	return 0 if im_portal() or _serie_ruht() else serie_gespeichert()


## Beim Bosssieg entscheiden, ob er für die Serie zählt, und im Lauf merken
## (helden = wer gekämpft hat, mit dem Level vor den Sieg-XP). Erst im
## Rastlager zu prüfen ließe Platz, die Party vorher umzustellen; ein online
## besiegter Boss zählt auch dann nicht, wenn es offline weitergeht. Der Boss
## einer Portal-Karte zählt nie.
func serien_boss_merken(helden: Array) -> void:
	var karte: Variant = current_run.get("card")
	if coop_guest_run or not karte is DungeonCard:
		return
	if im_portal():
		current_run["boss_zaehlt"] = false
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


## Boss der Ebene (current_run["floor"]) besiegt. Zählt in der Chronik; im
## Haupt-Dungeon geht der Einstieg danach bis hinter diesen Boss, sein Echo
## wächst, wenn die Party nicht überlegen war, und ein großer Boss mit Namen
## gibt beim ersten Mal seine Belohnung (auch einer überlegenen Party). Kommt die
## Party damit tiefer als je zuvor, liegt danach eine Wahl bereit (boss_wahlen). Im
## Lauf eines Co-op-Hosts passiert nichts (Gäste: tiefste_ebene_gutschreiben,
## boss_wahl_als_gast, erstsieg_als_gast, Chronik über Net).
## Liefert immer {"erstsieg": …}: {} oder {"id", "gold", "rune"} (_erstsieg_buchen).
func boss_besiegt(ebene: int) -> Dictionary:
	if coop_guest_run:
		return {"erstsieg": {}}
	var karte: Variant = current_run.get("card")
	chronik_add("bosse")
	if karte is DungeonCard:
		chronik["hoechste_stufe"] = maxi(chronik_wert("hoechste_stufe"), EnemyFactory.boss_stufe(karte, ebene))
	var nummer := DungeonGenerator.boss_nummer(ebene)
	if im_portal() or nummer <= 0:
		return {"erstsieg": {}}
	if ebene + 1 > tiefste_ebene:
		tiefste_ebene = ebene + 1
		current_run["neuer_rekord"] = true
		_boss_wahl_anlegen(ebene)
	var stufe := DungeonGenerator.gegner_stufe(karte, ebene) if karte is DungeonCard \
		else HauptDungeon.stufe(ebene)
	if not partei_ueberlegen(stufe):
		echo[nummer] = echo_siege(nummer) + 1
	var gross := GrosseBosse.auf_karte(karte as DungeonCard, ebene) if karte is DungeonCard else &""
	return {"erstsieg": _erstsieg_buchen(gross, eigenes_party_level())}


## Große Bosse, deren erster Sieg zusätzlich ein seltenes Teil mit sicherem
## Wandel-Affix gibt (Lutz 2026-12-22, LootGenerator.wandel_teil).
const ERSTSIEG_WANDEL: Array[StringName] = [&"ahnin"]
const META_ERSTSIEG := &"erstsieg"
## Dieses Teil zwischen Buchung und Beute desselben Siegs: beute_deckeln legt es zu
## den Funden, so zeigt es das Sieg-Fenster von Host und Gast wie jeden Fund.
var _erstsieg_teil: ItemInstance = null


## Erster Sieg über einen großen Boss: hält ihn fest und schreibt Gold (nach der
## Boss-Stufe ohne Echo) und gegebenenfalls die Rune gut; das Teil aus
## ERSTSIEG_WANDEL liegt in den Funden des Siegs. {} ohne großen Boss
## oder wenn er schon besiegt war, sonst {"id": StringName, "gold": int,
## "rune": StringName (&"" = keine)}. level: Party-Level vor den Sieg-XP.
func _erstsieg_buchen(id: StringName, level: int) -> Dictionary:
	if not GrosseBosse.gibt_es(id) or grosse_bosse.has(id):
		return {}
	var daten: Dictionary = GrosseBosse.BOSSE[id]
	var rune: StringName = daten["rune"]
	var betrag := Scaling.gold_preis(GrosseBosse.GOLD_BASIS, HauptDungeon.stufe(int(daten["ebene"])))
	grosse_bosse[id] = {"zeit": maxi(1, int(Time.get_unix_time_from_system())), "level": maxi(1, level)}
	gold += betrag
	bilanz_add("gold", betrag)
	if rune != &"":
		add_material(rune)
		bilanz_add("materialien")
	if id in ERSTSIEG_WANDEL:
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		_erstsieg_teil = LootGenerator.wandel_teil(HauptDungeon.stufe(int(daten["ebene"])), eigene_helden(), rng)
		_erstsieg_teil.set_meta(META_ERSTSIEG, true)
	return {"id": id, "gold": betrag, "rune": rune}


## Co-op-Gast hat den Boss auf boss_ebene (Index, nie im Portal) mitbesiegt: Der
## Erstsieg zählt im eigenen Stand nur, wenn der Boss nach
## tiefste_ebene_gutschreiben im eigenen Einstieg liegt. Rückgabe wie
## _erstsieg_buchen.
func erstsieg_als_gast(boss_ebene: int, level: int) -> Dictionary:
	if boss_ebene + 1 > tiefste_ebene:
		return {}
	return _erstsieg_buchen(GrosseBosse.auf_ebene(boss_ebene), level)


## Würfelt die drei Angebote für den Boss dieser Ebene (Index); ab hier stehen sie fest.
## nur_einstieg: siehe BossWahl.
func _boss_wahl_anlegen(ebene: int, nur_einstieg := false) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var wahl := BossWahl.angebote(ebene, eigene_helden(), rng)
	wahl["nur_einstieg"] = nur_einstieg
	boss_wahlen.append(wahl)


## Co-op-Gast hat den Boss auf boss_ebene (Index, nie im Portal) mitbesiegt. Ist sein
## eigener Einstieg dadurch gewachsen (einstieg_vorher: Stand vor
## tiefste_ebene_gutschreiben), bekommt er die Wahl des Bosses, über den er gewachsen
## ist: beim Boss der Ebene 18 und Einstieg ab Ebene 1 die der Ebene 3. So gibt es zu
## jeder Boss-Ebene genau eine.
func boss_wahl_als_gast(boss_ebene: int, einstieg_vorher: int) -> void:
	for ebene in range(einstieg_vorher, tiefste_ebene):
		if DungeonGenerator.boss_nummer(ebene) > 0:
			_boss_wahl_anlegen(ebene, ebene != boss_ebene)


## Nimmt aus der offenen Wahl mit dieser Nummer (Stelle in boss_wahlen) ein Angebot
## (BossWahl.ANGEBOTE); die anderen beiden verfallen. false = die Wahl oder das
## Angebot gibt es nicht, dann ändert sich nichts. Danach speichert der Aufrufer.
func boss_wahl_nehmen(nummer: int, was: StringName) -> bool:
	if nummer < 0 or nummer >= boss_wahlen.size() or not BossWahl.hat(boss_wahlen[nummer], was):
		return false
	var wahl: Dictionary = boss_wahlen.pop_at(nummer)
	if was == BossWahl.TEIL:
		var teil: ItemInstance = wahl["teil"]
		item_aufnehmen(teil)
		bilanz_item(teil.rarity)
		return true
	var materialien: Dictionary = {wahl["rune"]: 1} if was == BossWahl.RUNE else wahl["buendel"]
	for id in materialien:
		add_material(id, int(materialien[id]))
		bilanz_add("materialien", int(materialien[id]))
	return true


## Zeilen zu einem Erstsieg fürs Ergebnisfenster (Host und Gast): Titel, Gold,
## gegebenenfalls Rune, Trophäe. Leer bei {}.
static func erstsieg_texte(erstsieg: Dictionary) -> Array[String]:
	var zeilen: Array[String] = []
	if erstsieg.is_empty():
		return zeilen
	zeilen.append(Loc.pick("Erster Sieg: %s", "First victory: %s")
		% GrosseBosse.anzeige_name(StringName(erstsieg.get("id", &""))))
	zeilen.append(Loc.pick("+%s Gold", "+%s gold") % Loc.ganzzahl(int(erstsieg.get("gold", 0))))
	var rune := StringName(erstsieg.get("rune", &""))
	if rune != &"":
		zeilen.append("+1 %s" % MaterialLibrary.display_name(rune))
	zeilen.append(Loc.pick("Trophäe am Dungeon-Tor", "Trophy at the Dungeon Gate"))
	return zeilen


## Der nächste große Boss: der flachste offene hinter dem tiefsten Einstieg,
## sonst der tiefste offene davor. &"" = alle zehn besiegt.
func naechster_grosser_boss() -> StringName:
	var davor: StringName = &""
	for id in GrosseBosse.REIHE:
		if grosse_bosse.has(id):
			continue
		if int(GrosseBosse.BOSSE[id]["ebene"]) >= tiefste_ebene:
			return id
		davor = id
	return davor


## Ebenen (ab 1 gezählt) der offenen großen Bosse vor dem tiefsten Einstieg,
## ohne den nächsten (naechster_grosser_boss).
func offene_grosse_bosse_davor() -> Array[int]:
	var naechster := naechster_grosser_boss()
	var ebenen: Array[int] = []
	for id in GrosseBosse.REIHE:
		var ebene := int(GrosseBosse.BOSSE[id]["ebene"])
		if id != naechster and ebene < tiefste_ebene and not grosse_bosse.has(id):
			ebenen.append(ebene + 1)
	return ebenen


## Co-op-Gast hat als Kämpfer den Boss auf boss_ebene (Index) mitbesiegt: Der
## eigene Einstieg wächst mit, aber höchstens um einen Abschnitt.
func tiefste_ebene_gutschreiben(boss_ebene: int) -> void:
	if DungeonGenerator.boss_nummer(boss_ebene) <= 0:
		return
	tiefste_ebene = maxi(tiefste_ebene, mini(boss_ebene + 1, tiefste_ebene + DungeonGenerator.BOSS_ALLE))


## Siege, die für das Echo dieses Bosses (Nummer ab 1) zählen.
func echo_siege(boss_nr: int) -> int:
	return int(echo.get(boss_nr, 0))


## Echo, das auf dieser Haupt-Ebene (Index) wirkt. Bei einem großen Boss mit
## Namen erst nach dem ersten Sieg über ihn: Was ein Stand von vorher
## mitbringt, galt einem anderen Boss. Der gespeicherte Wert bleibt.
func echo_wirksam(ebene: int) -> int:
	var gross := GrosseBosse.auf_ebene(ebene)
	if gross != &"" and not grosse_bosse.has(gross):
		return 0
	return echo_siege(DungeonGenerator.boss_nummer(ebene))


## Boss-Essenzen, die dieser Stand von einem großen Boss mit Namen verdient hat:
## eine für den ersten Sieg, je eine beim zweiten, dritten und fünften gezählten
## (GrosseBosse.ESSENZ_ECHO_SIEGE), also höchstens vier. Der erste Sieg zählt mit, außer
## die Party war überlegen (boss_besiegt). Gerechnet aus grosse_bosse und echo, darum
## haben auch ältere Stände sie. Ohne ersten Sieg 0.
func essenzen_verdient(id: StringName) -> int:
	if not GrosseBosse.gibt_es(id) or not grosse_bosse.has(id):
		return 0
	var siege := echo_siege(DungeonGenerator.boss_nummer(int(GrosseBosse.BOSSE[id]["ebene"])))
	var anzahl := 1
	for zaehlstand in GrosseBosse.ESSENZ_ECHO_SIEGE:
		if siege >= zaehlstand:
			anzahl += 1
	return anzahl


## Verdiente Essenzen dieses Bosses, die noch nicht verbraucht sind.
func essenzen_frei(id: StringName) -> int:
	return maxi(0, essenzen_verdient(id) - int(essenzen_verbraucht.get(id, 0)))


## Verbraucht eine Essenz dieses Bosses (Smith.praegen). false = keine frei.
func essenz_verbrauchen(id: StringName) -> bool:
	if essenzen_frei(id) <= 0:
		return false
	essenzen_verbraucht[id] = int(essenzen_verbraucht.get(id, 0)) + 1
	return true


## Liegt das höchste Level der Party mindestens UEBERLEGEN_AB über der Stufe?
## Dann zählt ein Sieg weder für das Echo noch für Mini-Medaillen.
func partei_ueberlegen(ebenenstufe: int) -> bool:
	var hoechstes := 0
	for held in party:
		hoechstes = maxi(hoechstes, held.level)
	return hoechstes - ebenenstufe >= DungeonGenerator.UEBERLEGEN_AB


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
	# Ein Sieg ohne Funde-Liste (beute_deckeln) darf das Teil nicht verlieren.
	if _erstsieg_teil != null:
		item_aufnehmen(_erstsieg_teil)
		_erstsieg_teil = null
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
	var zusatz: Array[String] = []
	if lade_hinweis.get("umbau") is Dictionary:
		zusatz.append(_umbau_text(lade_hinweis["umbau"]))
	if lade_hinweis.has("lauf_verworfen"):
		zusatz.append(Loc.pick("Der laufende Dungeon war nicht lesbar und ist beendet.",
			"The current dungeon run was unreadable and has ended."))
	if lade_hinweis.has("portal_verworfen"):
		zusatz.append(Loc.pick("Die Portal-Karte war nicht lesbar. Der Lauf geht vor dem Portal weiter.",
			"The portal map was unreadable. The run continues in front of the portal."))
	var unbekannt: Array[String] = []
	if int(lade_hinweis.get("unbekannte_items", 0)) > 0:
		unbekannt.append(Loc.pick("Unbekannte Gegenstände: %d.", "Unknown items: %d.")
			% int(lade_hinweis["unbekannte_items"]))
	if int(lade_hinweis.get("unbekannte_affixe", 0)) > 0:
		unbekannt.append(Loc.pick("Unbekannte Affixe: %d.", "Unknown affixes: %d.")
			% int(lade_hinweis["unbekannte_affixe"]))
	if not unbekannt.is_empty():
		unbekannt.append(Loc.pick("Sie bleiben im Spielstand erhalten und sind in dieser Spielversion nicht verfügbar.",
			"They are kept in the save file and are not available in this game version."))
	zusatz.append_array(unbekannt)
	if zusatz.is_empty():
		return text
	return (text if not text.is_empty() else "Slot %d:" % slot) + " " + " ".join(zusatz)


## Was StandMigration aus den Karten gemacht hat (Bericht "_migration").
static func _umbau_text(bericht: Dictionary) -> String:
	var saetze: Array[String] = [Loc.pick("Das Karten-System ist durch einen Haupt-Dungeon ersetzt.",
		"The map system has been replaced by one main dungeon.")]
	var karten := int(bericht.get("karten", 0))
	if karten > 0:
		saetze.append(Loc.pick("%s umgewandelt: +%s Gold, +%d Mini-Medaillen.",
			"%s converted: +%s gold, +%d mini medals.") % [
			Loc.anzahl(karten, "Karte", "Karten", "map", "maps"),
			Loc.ganzzahl(int(bericht.get("gold", 0))), int(bericht.get("medaillen", 0))])
	var erstattung := int(bericht.get("erstattung", 0))
	if erstattung > 0:
		saetze.append(Loc.pick("Lager-Erweiterungen erstattet: +%s Gold.", "Storage expansions refunded: +%s gold.")
			% Loc.ganzzahl(erstattung))
	var auftraege := int(bericht.get("auftraege_gewandelt", 0))
	if auftraege > 0:
		saetze.append(Loc.pick("Aufträge mit Gold statt Karte als Belohnung: %d.",
			"Orders now paying gold instead of a map: %d.") % auftraege)
	if bericht.get("lauf_beendet", false):
		saetze.append(Loc.pick("Der laufende Dungeon ist beendet, die Party ist geheilt.",
			"The current dungeon run has ended, the party is healed."))
	saetze.append(Loc.pick("Einstieg bis Ebene %d.", "Entry up to floor %d.")
		% (int(bericht.get("tiefste_ebene", 0)) + 1))
	return " ".join(saetze)


## Ergänzt lade_hinweis beim Übernehmen eines Stands.
func _lade_vermerk(schluessel: String, wert: Variant) -> void:
	if not lade_hinweis.has("slot"):
		lade_hinweis["slot"] = SaveManager.active_slot
	if not lade_hinweis.has("zustand"):
		lade_hinweis["zustand"] = SaveManager.LESBAR
	lade_hinweis[schluessel] = wert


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

	var echo_dict := {}
	for nummer in echo:
		echo_dict[str(nummer)] = int(echo[nummer])

	var grosse_dict := {}
	for id in grosse_bosse:
		grosse_dict[String(id)] = (grosse_bosse[id] as Dictionary).duplicate()

	var essenzen_dict := {}
	for id in essenzen_verbraucht:
		essenzen_dict[String(id)] = int(essenzen_verbraucht[id])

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
		"tiefste_ebene": tiefste_ebene,
		"echo": echo_dict,
		"grosse_bosse": grosse_dict,
		"essenzen_verbraucht": essenzen_dict,
		"boss_wahlen": BossWahl.liste_schreiben(boss_wahlen),
		"karten_alt": karten_alt,
		"karten_alt_archiv": karten_alt_archiv,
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
## (SaveManager.VERSION), bevor apply_save_dict ihn übernimmt. Version 1 » 2
## (Helden-Inventare, Feld "items" je Held): nichts umzuformen — die Tränke
## bleiben im Vorrat, die Inventare beginnen leer. Version 2 » 3 (ein
## Haupt-Dungeon statt Karten): StandMigration, der Bericht geht nach
## lade_hinweis["umbau"]. Die Datei ändert sich erst beim nächsten Speichern
## (SaveManager.save hebt sie vorher auf). Was Ständen aus früheren Fassungen
## sonst fehlt, füllt apply_save_dict (Medaillen-Summe, Standardwerte).
func stand_migrieren(data: Dictionary) -> Dictionary:
	if not StandMigration.braucht_migration(data):
		return data
	var neu := StandMigration.migrieren(data)
	var bericht: Variant = neu.get("_migration")
	neu.erase("_migration")
	if bericht is Dictionary:
		_lade_vermerk("umbau", bericht)
	return neu


## Läuft beim Spielstart in _ready, vor Sfx, Net und Blende: hier keine anderen
## Autoloads aufrufen (auch nicht start_run und clear_run).
func apply_save_dict(data: Dictionary) -> void:
	for vermerk in ["umbau", "lauf_verworfen", "portal_verworfen"]:
		lade_hinweis.erase(vermerk)
	data = stand_migrieren(data)
	# Brach die Migration ab, fehlt ihr die neue Version. Nichts übernehmen:
	# load_game sperrt dann den Slot, statt einen leeren Stand zu speichern.
	if _zahl_lesen(data.get("version")) < SaveManager.VERSION:
		return
	_erstsieg_teil = null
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

	tiefste_ebene = maxi(0, _zahl_lesen(data.get("tiefste_ebene")))
	tiefste_ebene -= tiefste_ebene % DungeonGenerator.BOSS_ALLE
	echo.clear()
	var echo_daten: Variant = data.get("echo")
	if echo_daten is Dictionary:
		for schluessel in echo_daten:
			var siege := _zahl_lesen(echo_daten[schluessel])
			if str(schluessel).is_valid_int() and int(str(schluessel)) > 0 and siege > 0:
				echo[int(str(schluessel))] = siege
	# Vor dem Lauf: Das Echo seiner Ebene hängt davon ab (echo_wirksam).
	grosse_bosse = _grosse_bosse_lesen(data.get("grosse_bosse"))
	essenzen_verbraucht = _essenzen_lesen(data.get("essenzen_verbraucht"))
	boss_wahlen = BossWahl.liste_lesen(data.get("boss_wahlen"))
	karten_alt = _liste_lesen(data.get("karten_alt")).duplicate(true)
	karten_alt_archiv = _liste_lesen(data.get("karten_alt_archiv")).duplicate(true)

	merchant_orders.clear()
	for order_data in data.get("merchant_orders", []):
		merchant_orders.append(MerchantOrders.from_dict(order_data, average_party_level()))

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
	var lauf_daten: Variant = data.get("current_run")
	if lauf_daten is Dictionary and not (lauf_daten as Dictionary).is_empty():
		if _zahl_lesen(lauf_daten.get("ebenen_version")) >= StandMigration.LAUF_HAUPT:
			current_run = _run_from_dict(lauf_daten)
		if current_run.is_empty():
			_lade_vermerk("lauf_verworfen", true)
			heal_party()  # wie bei jedem Ende eines Laufs
		elif lauf_daten.has("portal") and not im_portal():
			_lade_vermerk("portal_verworfen", true)
	# Die Migration hat einen Lauf aus der Zeit der Karten beendet.
	var umbau: Variant = lade_hinweis.get("umbau")
	if umbau is Dictionary and (_wahr(umbau.get("heilen")) or _wahr(umbau.get("lauf_beendet"))):
		heal_party()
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


## Letzter Lauf aus dem Spielstand; Stände ohne den Schlüssel: keiner. Läufe
## aus der Zeit der Karten ("karte", "stufe") behalten Ebene, Ausgang, Serie
## und Bilanz, "einstieg" ist dann 0.
func _letzter_lauf_from_dict(data: Variant) -> Dictionary:
	if not data is Dictionary or (data as Dictionary).is_empty():
		return {}
	var bilanz: Variant = data.get("bilanz")
	var ende: Variant = data.get("ende_s")
	return {
		"einstieg": maxi(0, _zahl_lesen(data.get("einstieg"))),
		"ebene": maxi(1, _zahl_lesen(data.get("ebene"), 1)),
		"ausgang": str(data.get("ausgang", "")),
		"serie": _serie_lesen(data.get("serie", 0)),
		"bilanz": _bilanz_from_dict(bilanz, true) if bilanz is Dictionary and not (bilanz as Dictionary).is_empty() else {},
		"ende_s": float(ende) if ende is int or ende is float else 0.0,
		"portale": maxi(0, _zahl_lesen(data.get("portale"))),
	}


# Werte aus der Datei: Ein falscher Typ wird zum Ersatzwert, nie zum Fehler.

static func _zahl_lesen(wert: Variant, ersatz := 0) -> int:
	return int(wert) if wert is int or wert is float else ersatz


static func _wahr(wert: Variant) -> bool:
	return wert is bool and wert


## Erste Siege über die großen Bosse; Stände ohne das Feld: keine. Unbekannte
## Bosse und Einträge ohne brauchbare Zeit oder Level fallen weg.
static func _grosse_bosse_lesen(wert: Variant) -> Dictionary:
	var siege := {}
	if not wert is Dictionary:
		return siege
	for schluessel in wert:
		var id := StringName(str(schluessel))
		var eintrag: Variant = wert[schluessel]
		if not GrosseBosse.gibt_es(id) or not eintrag is Dictionary:
			continue
		# Obergrenze Jahr 9999: Die Chronik rechnet die Zeit in ein Datum um.
		var zeit := mini(_zahl_lesen(eintrag.get("zeit")), 253402300799)
		var level := _zahl_lesen(eintrag.get("level"))
		if zeit > 0 and level > 0:
			siege[id] = {"zeit": zeit, "level": level}
	return siege


## Verbrauchte Boss-Essenzen; Stände ohne das Feld: keine.
static func _essenzen_lesen(wert: Variant) -> Dictionary:
	var verbraucht := {}
	if wert is Dictionary:
		for schluessel in wert:
			var id := StringName(str(schluessel))
			var anzahl := mini(_zahl_lesen(wert[schluessel]), GrosseBosse.essenzen_max())
			if GrosseBosse.gibt_es(id) and anzahl > 0:
				verbraucht[id] = anzahl
	return verbraucht


static func _liste_lesen(wert: Variant) -> Array:
	return wert if wert is Array else []


## Liste ganzer Zahlen (IDs, Ebenen); anderes darin fällt weg.
static func _ids_lesen(wert: Variant) -> Array:
	var ids: Array = []
	for eintrag in _liste_lesen(wert):
		if eintrag is int or eintrag is float:
			ids.append(int(eintrag))
	return ids


## Lauf fürs Speichern (JSON-tauglich: Vektoren als Zahlenpaare, Schlüssel als
## Text). Die Karte einer Haupt-Ebene folgt aus "floor" und steht nicht drin;
## im Portal kommen die Portal-Karte und der Stapel dazu.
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
		"run_seed": int(run.get("run_seed", 0)),
		"floor": run.get("floor", 0),
		"defeated": run.get("defeated", []),
		"opened": run.get("opened", []),
		"events_used": run.get("events_used", []),
		"player_pos": [pos.x, pos.y],
		"boss_defeated": run.get("boss_defeated", false),
		"serie": _serie_lesen(run.get("serie", 0)),
		"explored_by_floor": explored_out,
	}
	if run.has("einstieg"):
		out["einstieg"] = int(run["einstieg"])
	# Rastlager: ob der besiegte Boss für die Serie zählt und ein Rekord war.
	for merkfeld in ["boss_zaehlt", "neuer_rekord"]:
		if run.has(merkfeld):
			out[merkfeld] = bool(run[merkfeld])
	if run.has("gegner_by_floor"):
		out["gegner_by_floor"] = run["gegner_by_floor"]
	if run.has("blessing"):
		out["blessing"] = String(run["blessing"])
	# Geöffnete Tresore und schon gezeigte Ebenen-Hinweise (je Ebene).
	for liste in ["tresore", "hinweise", "schluessel"]:
		if run.has(liste):
			out[liste] = run[liste]
	# Fahrende Händler: getauschte Angebote je Ereignis (Ebenen-ID » Indizes).
	if run.has("haendler_genutzt"):
		out["haendler_genutzt"] = (run["haendler_genutzt"] as Dictionary).duplicate(true)
	if run.has("bilanz"):
		out["bilanz"] = _bilanz_to_dict(run["bilanz"])
	if _ist_portal_lauf(run):
		var portal: Dictionary = run["portal"]
		var karte: Variant = run.get("card")
		out["portal"] = {
			"ebene": int(portal.get("ebene", 0)),
			"event_id": int(portal.get("event_id", -1)),
			"ort_id": int(portal.get("ort_id", 0)),
			"bilanz_start": _bilanz_to_dict(portal.get("bilanz_start", {})),
			"karte": (karte as DungeonCard).to_dict() if karte is DungeonCard else {},
		}
		out["stapel"] = [_run_to_dict(run["stapel"][0])]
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
	for schluessel in ["gold", "xp", "medaillen", "materialien", "kaempfe", "level_auf", "portale"]:
		bilanz[schluessel] = _zahl_lesen(gespeichert.get(schluessel))
	var start: Variant = gespeichert.get("start_s")
	if start is int or start is float:
		bilanz["start_s"] = float(start)
	if gespeichert.get("teilweise") is bool:
		bilanz["teilweise"] = gespeichert["teilweise"]
	var items_in: Variant = gespeichert.get("items")
	if items_in is Dictionary:
		for rarity_str in items_in:
			if str(rarity_str).is_valid_int():
				bilanz["items"][int(str(rarity_str))] = _zahl_lesen(items_in[rarity_str])
	return bilanz


## Lauf aus dem Spielstand. Leer, wenn er sich nicht herstellen lässt (keine
## brauchbare Ebene, Stapel ohne Portal oder umgekehrt). Ist nur das Portal
## unbrauchbar, geht der Haupt-Lauf vom Stapel weiter.
func _run_from_dict(data: Dictionary) -> Dictionary:
	if data.has("portal") or data.has("stapel"):
		return _portal_lauf_from_dict(data)
	var ebene := _zahl_lesen(data.get("floor"), -1)
	if ebene < 0:
		return {}
	var run := _lauf_daten_from_dict(data)
	run["card"] = ebenen_karte_bauen(ebene)
	run["floor"] = ebene
	run["einstieg"] = clampi(_zahl_lesen(data.get("einstieg"), ebene), 0, ebene)
	if _ebene_veraltet(data):
		_ebene_frisch(run)
	return run


## Stammt dieser Haupt-Lauf aus der Zeit, als seine Ebene noch einen anderen
## Grundriss hatte (Version 3 auf Ebene 5 oder 14)? Held, Gegner und benutzte
## Truhen stünden dort an Orten, die es nicht mehr gibt.
static func _ebene_veraltet(data: Dictionary) -> bool:
	return _zahl_lesen(data.get("ebenen_version")) < EBENEN_VERSION \
		and HauptDungeon.vorgabe_art(_zahl_lesen(data.get("floor"), -1)) >= 0


func _portal_lauf_from_dict(data: Dictionary) -> Dictionary:
	var portal: Variant = data.get("portal")
	var stapel := _liste_lesen(data.get("stapel"))
	if not portal is Dictionary or stapel.size() != STAPEL_TIEFE_MAX or not stapel[0] is Dictionary:
		return {}
	var haupt_daten: Dictionary = stapel[0]
	if haupt_daten.has("portal") or haupt_daten.has("stapel"):
		return {}
	var haupt := _run_from_dict(haupt_daten)
	if haupt.is_empty():
		return {}
	var run := _lauf_daten_from_dict(data)
	# Portal und Haupt-Lauf teilen sich EINE Bilanz (portal_betreten).
	if data.get("bilanz") is Dictionary:
		haupt["bilanz"] = run["bilanz"]
	else:
		run["bilanz"] = haupt["bilanz"]
	run["run_seed"] = haupt["run_seed"]
	var karte := _portal_karte_from_dict(portal.get("karte"))
	var ebene := _zahl_lesen(data.get("floor"), -1)
	if karte == null or ebene < 0 or ebene > karte.portal_ebenen:
		return haupt
	run["card"] = karte
	run["floor"] = ebene
	var bilanz_start: Variant = portal.get("bilanz_start")
	run["portal"] = {
		"ebene": int(haupt["floor"]),
		# Auf einer neuen Ebene gehört die Nummer des alten Portals zu etwas anderem.
		"event_id": -1 if _ebene_veraltet(haupt_daten) else _zahl_lesen(portal.get("event_id"), -1),
		"ort_id": _zahl_lesen(portal.get("ort_id")),
		"bilanz_start": _bilanz_from_dict(bilanz_start if bilanz_start is Dictionary else {}, true),
	}
	run["stapel"] = [haupt]
	return run


## Portal-Karte aus dem Spielstand, null bei unbrauchbaren Daten.
func _portal_karte_from_dict(daten: Variant) -> DungeonCard:
	if not daten is Dictionary:
		return null
	for feld in ["seed", "tier", "biome", "portal_ebenen"]:
		if not (daten.get(feld) is int or daten.get(feld) is float):
			return null
	if int(daten["tier"]) < 1 or int(daten["portal_ebenen"]) < 1 \
			or int(daten["biome"]) not in Enums.Biome.values():
		return null
	return DungeonCard.from_dict(daten)


## Die Felder, die Haupt- und Portal-Läufe gemeinsam haben (ohne Karte und Ebene).
func _lauf_daten_from_dict(data: Dictionary) -> Dictionary:
	var explored_by_floor := {}
	var explored_in: Variant = data.get("explored_by_floor")
	if explored_in is Dictionary:
		for floor_str in explored_in:
			if not str(floor_str).is_valid_int():
				continue
			var cells := {}
			for paar in _liste_lesen(explored_in[floor_str]):
				var zelle := _ids_lesen(paar)
				if zelle.size() == 2:
					cells[Vector2i(zelle[0], zelle[1])] = true
			explored_by_floor[int(str(floor_str))] = cells
	var pos := Vector2.ZERO
	var pos_in := _liste_lesen(data.get("player_pos"))
	if pos_in.size() == 2 and _ids_lesen(pos_in).size() == 2:
		pos = Vector2(float(pos_in[0]), float(pos_in[1]))
	var run := {
		"run_seed": _run_seed_gueltig(_zahl_lesen(data.get("run_seed"))),
		"defeated": _ids_lesen(data.get("defeated")),
		"opened": _ids_lesen(data.get("opened")),
		"events_used": _ids_lesen(data.get("events_used")),
		"player_pos": pos,
		"boss_defeated": _wahr(data.get("boss_defeated")),
		"serie": _serie_lesen(data.get("serie", 0)),
		"explored_by_floor": explored_by_floor,
	}
	for merkfeld in ["boss_zaehlt", "neuer_rekord"]:
		if data.get(merkfeld) is bool:
			run[merkfeld] = data[merkfeld]
	# Bestand je Ebene: [[id, x, y], …] (GegnerNachschub).
	var gegner_in: Variant = data.get("gegner_by_floor")
	if gegner_in is Dictionary:
		var gegner := {}
		for schluessel in gegner_in:
			if not gegner_in[schluessel] is Array:
				continue
			var liste: Array = []
			for eintrag in gegner_in[schluessel]:
				var werte := _ids_lesen(eintrag)
				if werte.size() == 3:
					liste.append(werte)
			gegner[str(schluessel)] = liste
		run["gegner_by_floor"] = gegner
	if data.get("blessing") is String or data.get("blessing") is StringName:
		run["blessing"] = StringName(data["blessing"])
	for liste in ["tresore", "hinweise", "schluessel"]:
		if data.get(liste) is Array:
			run[liste] = _ids_lesen(data[liste])
	var genutzt_in: Variant = data.get("haendler_genutzt")
	if genutzt_in is Dictionary:
		var genutzt := {}
		for schluessel in genutzt_in:
			genutzt[str(schluessel)] = _ids_lesen(genutzt_in[schluessel])
		run["haendler_genutzt"] = genutzt
	var bilanz: Variant = data.get("bilanz")
	run["bilanz"] = _bilanz_from_dict(bilanz if bilanz is Dictionary else {}, bilanz is Dictionary)
	return run
