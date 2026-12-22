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
