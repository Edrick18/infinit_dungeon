class_name ConsumableDef
extends Resource
## Ein Verbrauchsgegenstand (Trank, Elixier, ...). Im Vorrat stapeln sie
## (GameState.consumables hält Anzahlen pro ID); im Inventar eines Helden
## belegt jedes Stück einen Platz (Combatant.items).
## Tränke droppen NICHT von Gegnern: einfache sind beim Händler kaufbar,
## alle sind aus Materialien craftbar (Design-Entscheidung 2026-07-02).

@export var id: StringName
@export var display_name: String
@export_multiline var description: String
@export var effect: Enums.ConsumableEffect = Enums.ConsumableEffect.HEAL_HP

## Flat-Wirkung (HP/MP-Menge; bei Revive: % Max-HP).
@export var potency: int = 0

## Prozentuale Wirkung relativ zum Max-Wert des Ziels. Es gilt immer der
## höhere von beiden Werten — so bleiben Tränke auch auf Level 100 relevant.
@export var potency_percent: int = 0

## Welche Statuseffekte dieser Trank entfernt (nur CURE_AILMENTS).
@export var cures: Array[Enums.Status] = []

## Kaufpreis beim Händler in Gold. 0 = nicht kaufbar (nur craftbar).
@export var price: int = 0

## Craft-Rezept: Material-ID » Anzahl.
@export var craft_materials: Dictionary = {}

## Craft-Rezept-Anteil aus anderen Tränken: Consumable-ID » Anzahl
## (z.B. Allheilmittel = 1× jeder Status-Trank).
@export var craft_consumables: Dictionary = {}


func heal_amount(target: Combatant) -> int:
	return maxi(potency, roundi(target.max_hp * potency_percent / 100.0))


func mana_amount(target: Combatant) -> int:
	return maxi(potency, roundi(target.max_mp * potency_percent / 100.0))


## Hat der Gegenstand außerhalb des Kampfs bei diesem Helden eine Wirkung?
## (volle HP/MP oder nichts zu kurieren » nein — dann wird nichts verbraucht,
## Prüfung 2026-11-09)
func wirkt_auf(target: Combatant) -> bool:
	match effect:
		Enums.ConsumableEffect.HEAL_HP:
			return target.is_alive() and target.hp < target.max_hp
		Enums.ConsumableEffect.RESTORE_MP:
			return target.is_alive() and target.mp < target.max_mp
		Enums.ConsumableEffect.CURE_AILMENTS:
			if not target.is_alive():
				return false
			for entry in target.statuses:
				if entry["status"] in cures:
					return true
			return false
		Enums.ConsumableEffect.REVIVE:
			return not target.is_alive()
	return true


## Wendet die Wirkung außerhalb des Kampfs an (das Stück nimmt der Aufrufer aus
## dem Inventar). Gibt zurück, was wirklich ankam („+120 HP“ — Heilung endet bei
## den Max-HP); "" = keine Wirkung, nichts geändert.
func im_feld_anwenden(target: Combatant) -> String:
	if not wirkt_auf(target):
		return ""
	match effect:
		Enums.ConsumableEffect.HEAL_HP:
			var hp_vorher := target.hp
			target.heal(heal_amount(target))
			return "+%d HP" % (target.hp - hp_vorher)
		Enums.ConsumableEffect.RESTORE_MP:
			var mp_vorher := target.mp
			target.mp = mini(target.max_mp, target.mp + mana_amount(target))
			return "+%d MP" % (target.mp - mp_vorher)
		Enums.ConsumableEffect.CURE_AILMENTS:
			for entry in target.statuses.duplicate():
				if entry["status"] in cures:
					target.statuses.erase(entry)
			return Loc.pick("kuriert", "cured")
		Enums.ConsumableEffect.REVIVE:
			target.hp = maxi(1, roundi(target.max_hp * potency / 100.0))
			return Loc.pick("steht auf", "gets up")
	return ""


func is_craftable() -> bool:
	return not craft_materials.is_empty() or not craft_consumables.is_empty()
