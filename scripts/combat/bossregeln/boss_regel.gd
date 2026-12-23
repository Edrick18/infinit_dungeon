class_name BossRegel
extends RefCounted
## Grundklasse der Kampfregel eines großen Bosses (GrosseBosse). Je Kampf eine
## Instanz; battle.gd ruft die Haken an festen Stellen auf. Ohne Überschreiben
## tut jeder Haken nichts.
##
## Regeln für alle Unterklassen:
## - Befehle werden vor dem Rundenbeginn gewählt. Worauf die Party reagieren
##   soll, muss schon in der Vorrunde feststehen und angezeigt sein.
## - Zustand gehört in Variablen dieser Klasse, nie als Meta an Helden.
## - Zufall nur über kampf.rng.

var _kampf: WeakRef
var boss: Combatant   ## der (erste) Boss

## Der laufende Kampf (schwacher Verweis, sonst hielten sich beide am Leben).
var kampf: Battle:
	get:
		return _kampf.get_ref() as Battle if _kampf != null else null


func verbinden(neuer_kampf: Battle, neuer_boss: Combatant) -> void:
	_kampf = weakref(neuer_kampf)
	boss = neuer_boss


## Eigene Skills des Bosses auf dieser Stufe; leer = Skills des Grundtyps.
func skills(_stufe: int) -> Array[Skill]:
	return []


## Weitere Gegner zu Kampfbeginn (Diener, zweiter Zwilling, Arme), beim Bau der
## Gegnergruppe: der Kampf läuft noch nicht. Teile, deren Tod nichts zählt (Arm,
## Kokon), tragen is_summon mit hoher summon_turns_left: Der Kampf endet dann
## mit dem Boss, und sie geben weder XP noch Beute.
func mitkaempfer(_boss: Combatant, _stufe: int, _rng: RandomNumberGenerator) -> Array[Combatant]:
	return []


func kampfstart() -> void:
	pass


## Nach dem Hochzählen der Runde, vor der Zugfolge.
func rundenbeginn() -> void:
	pass


## Zusätzliche Züge in dieser bzw. (geplant) der nächsten Runde. Gilt für die
## echte Zugfolge und die Vorschau gleich.
func zusatzzuege(_geplant: bool) -> Array[Combatant]:
	return []


## Zugbeginn jedes Kämpfers, auch betäubt oder taumelnd, einmal je Runde.
func zug_beginn(_kaempfer: Combatant) -> void:
	pass


## Eigener Zug eines Gegners (Boss, Arm, Kokon, Begleiter) vor der üblichen
## Gegner-KI; beim Boss nach einer Entfesselung. true = Zug verbraucht. Kommt
## nicht, wenn er betäubt ist oder taumelt.
func gegner_zug(_handelnder: Combatant) -> bool:
	return false


## Faktor auf direkten Schaden. Auch die Schadensvorschau ruft ihn (geplant).
func schaden_faktor(_angreifer: Combatant, _ziel: Combatant, _geplant: bool) -> float:
	return 1.0


## Nach einem direkten Treffer mit dem wirklich angerichteten Schaden.
func nach_treffer(_angreifer: Combatant, _ziel: Combatant, _schaden: int) -> void:
	pass


## Nach einer ganzen Aktion (alle Treffer eines Zugs).
func nach_aktion(_handelnder: Combatant) -> void:
	pass


## Wie viel Standfestigkeit ein Treffer nimmt (0 = keine).
func stand_verlust(_angreifer: Combatant, _ziel: Combatant, menge: int) -> int:
	return menge


## Ein Boss wurde gerade gebrochen.
func gebrochen(_wer: Combatant) -> void:
	pass


## Phasenwechsel. Rückgabe: Zahl der gerufenen Begleiter, -1 = wie üblich.
func phase(_wer: Combatant, _nummer: int) -> int:
	return -1


## Jemand ist gefallen. true = die Regel hat ihn zurückgeholt.
func tod(_wer: Combatant) -> bool:
	return false


## Letzter Haken der Runde, wenn alle gehandelt haben.
func rundenende() -> void:
	pass


## Ein Kämpfer hat sich gerade konzentriert.
func konzentriert(_wer: Combatant) -> void:
	pass


## Auf wen dieser Gegner mit Einzelangriffen losgeht, null = wie üblich.
## Provozieren geht vor, Flächen treffen weiter alle.
func bevorzugtes_ziel(_angreifer: Combatant, _ziele: Array[Combatant]) -> Combatant:
	return null


## Darf der Gegner diesen Helden angreifen (verschluckt)?
func angreifbar(_held: Combatant) -> bool:
	return true


## Zustand für die Anzeige an diesem Kämpfer: {"art", "wert", "max", "runden",
## "warnung"} mit einer Art aus GrosseBosse.ANZEIGEN; {} = nichts.
func anzeige(_kaempfer: Combatant) -> Dictionary:
	return {}


## Für den Balance-Sim, wenn die Party die Regel kennt: bevorzugtes Ziel, null
## = freie Wahl.
func sim_ziel(_held: Combatant) -> Combatant:
	return null


## Für den Balance-Sim: Soll dieser Held jetzt auf Schaden verzichten
## (heilen, konzentrieren, verteidigen)?
func sim_zurueckhalten(_held: Combatant) -> bool:
	return false


## Für den Balance-Sim: Soll dieser Held sich gerade nicht konzentrieren, auch
## wenn die Party sonst für das Taumeln sammelt?
func sim_nicht_konzentrieren(_held: Combatant) -> bool:
	return false


## Für den Balance-Sim: Soll dieser Held jetzt angreifen, auch wenn er sonst
## heilen, stärken, trinken oder verteidigen würde?
func sim_zuschlagen(_held: Combatant) -> bool:
	return false


## Für den Balance-Sim: Soll dieser Held auch keine Schwächung auf den Boss
## legen, weil ihr Treffer Standfestigkeit nimmt?
func sim_schonen(_held: Combatant) -> bool:
	return false


## Für den Balance-Sim: Jetzt alles auf den Bruch, statt zu stärken?
func sim_brechen(_held: Combatant) -> bool:
	return false


## Für den Balance-Sim: Was stand_verlust ergäbe, nur gezählt. Eine Regel, die dort
## etwas mitschreibt oder meldet, braucht hier eine eigene Fassung ohne das.
func sim_stand(angreifer: Combatant, ziel: Combatant, menge: int) -> int:
	return stand_verlust(angreifer, ziel, menge)


## Für den Balance-Sim: Nehmen Treffer dem Boss gerade keine Standfestigkeit?
func sim_leiste_fest() -> bool:
	return false


## Für den Balance-Sim: Der Boss lädt auf. true = dieser Held handelt normal
## weiter (die Regel weiß einen Weg, die Aufladung zu beenden), false = verteidigen.
func sim_gegen_aufladung(_held: Combatant) -> bool:
	return false


## Für den Balance-Sim: sim_ziel geht jetzt vor Konzentrieren.
func sim_dringend(_held: Combatant) -> bool:
	return false


## Für den Balance-Sim: Soll dieser Held jetzt keinen Flächen-Skill nehmen?
func sim_ohne_flaeche(_held: Combatant) -> bool:
	return false


## Skills eines Grundtyps wie im Gegner-Lexikon, einzelne davon schwächer:
## {Name (fx_id): Faktor auf den Schaden}. Immer eigene Kopien, die Vorlagen
## teilen sich alle Kämpfe.
static func grund_skills(basis: StringName, stufe: int, schwaecher: Dictionary) -> Array[Skill]:
	var eigene: Array[Skill] = []
	var archetyp := EnemyLibrary.get_archetype(basis)
	if archetyp != null:
		eigene.append_array(archetyp.skill_pool)
	eigene.append_array(EnemyLibrary.kombos_fuer(basis, stufe))
	for i in eigene.size():
		var name := String(eigene[i].get_meta(&"fx_id", ""))
		if schwaecher.has(name):
			eigene[i] = _abgeschwaecht(eigene[i], float(schwaecher[name]))
	return eigene


static func _abgeschwaecht(vorlage: Skill, faktor: float) -> Skill:
	var skill := Skill.new()
	skill.display_name = vorlage.display_name
	skill.set_meta(&"fx_id", vorlage.get_meta(&"fx_id", ""))
	skill.blocks.assign(vorlage.blocks)
	var quelle: SkillBlock = vorlage.blocks[0].duplicate()
	quelle.schaden_faktor *= faktor
	skill.blocks[0] = quelle
	return skill
