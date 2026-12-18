class_name Daemmerung
extends RefCounted
## Bildstimmung „Dämmerung“ für Dungeon, Stadt und Menü-Kulisse (Lutz 2026-12-18): dunkler,
## gedämpftere Farben, Licht kommt aus Laterne, Fackeln, Feuer und Fenstern.
## Reine Anzeige. Der Kampfraum liest den Biom-Stil unverändert (BiomStil) —
## er bleibt, wie er ist; nur die Dungeon-Welt arbeitet mit einer abgedunkelten
## Kopie (dungeon()).
##
## Die Einstellung „Helligkeit“ (Settings.helligkeit) skaliert die Belichtung
## aller drei: Dunkler / Normal / Heller.

## Dungeon. flaeche_* wirkt auf Boden, Wand, Deckel und Moos (nicht auf Fugen,
## Laterne und Fackeln: die leuchten weiter), die Faktoren auf die Licht-Werte
## des Biom-Stils.
const DUNGEON := {
	"flaeche_hell": 0.72, "flaeche_farbe": 0.8,
	"ambient": 0.62, "sonne": 0.7, "belichtung": 0.94,
	"vignette_plus": 0.14, "laterne": 1.25,
	"dunst": 0.011, "saettigung": 0.9,
}
## Untergrenzen: Karten mit eigener Verdunkelung („der Finsternis“) rutschen
## durch die Dämmerung nicht ins Schwarz — Gegner und Truhen bleiben lesbar.
const MIN_BELICHTUNG := 0.7
const MIN_AMBIENT := 0.24
## Biome, deren Farbe bleibt (die Hölle glüht rot, sie wird nur dunkler).
const FARBE_BLEIBT := [Enums.Biome.INFERNAL]

## Stadt: Werte statt Faktoren (die Stadt hat keinen Biom-Stil).
const STADT := {
	"ambient": 0.2, "mond": 0.2, "aufheller": 0.1, "belichtung": 0.8,
	"saettigung": 0.8, "licht": 1.35,
}

## Menü-Kulisse (Titelbild und Hintergründe der Menü-Bildschirme): wie die
## Stadt, nur der Aufheller bleibt etwas kräftiger — die Party am Feuer
## bleibt gut zu erkennen.
const MENUE := {
	"ambient": 0.12, "mond": 0.12, "aufheller": 0.09, "belichtung": 0.58,
	"saettigung": 0.78, "licht": 1.3,
}


## Kopie des Biom-Stils in Dämmerung (das Original bleibt unverändert).
static func dungeon(stil: Dictionary, faktor := -1.0) -> Dictionary:
	var d := stil.duplicate()
	var hell := float(DUNGEON["flaeche_hell"])
	var farbe := float(DUNGEON["flaeche_farbe"])
	if int(stil.get("biom", -1)) in FARBE_BLEIBT:
		farbe = 1.0
	for schluessel in ["boden", "wand", "deckel", "moos"]:
		var c: Color = stil[schluessel]
		d[schluessel] = Color.from_hsv(c.h, clampf(c.s * farbe, 0.0, 1.0), clampf(c.v * hell, 0.0, 1.0), c.a)
	d["ambient_energie"] = minf(float(stil["ambient_energie"]),
		maxf(MIN_AMBIENT, float(stil["ambient_energie"]) * float(DUNGEON["ambient"])))
	d["licht_energie"] = float(stil["licht_energie"]) * float(DUNGEON["sonne"])
	d["laterne_energie"] = float(stil["laterne_energie"]) * float(DUNGEON["laterne"])
	d["belichtung"] = minf(float(stil["belichtung"]), maxf(MIN_BELICHTUNG,
		float(stil["belichtung"]) * float(DUNGEON["belichtung"]))) * _helligkeit(faktor)
	d["vignette_plus"] = float(stil["vignette_plus"]) + float(DUNGEON["vignette_plus"])
	return d


## Dunst und gedämpfte Farben der Dungeon-Umgebung. Die Kamera ist
## orthogonal: der Dunst wächst mit der Tiefe — oben im Bild (fern) stärker.
static func dungeon_umgebung(env: Environment, stil: Dictionary) -> void:
	env.adjustment_saturation *= float(DUNGEON["saettigung"])
	env.fog_enabled = true
	env.fog_light_color = (stil["tief"] as Color).lerp(stil["nebel"] as Color, 0.35)
	env.fog_density = float(DUNGEON["dunst"])
	env.fog_sky_affect = 0.0


## Umgebung der Stadt (nach Stil3D.umgebung): Belichtung, Farben.
static func stadt_umgebung(env: Environment, faktor := -1.0) -> void:
	_ort_umgebung(env, STADT, faktor)


## Umgebung der Menü-Kulisse (nach Stil3D.umgebung).
static func menue_umgebung(env: Environment, faktor := -1.0) -> void:
	_ort_umgebung(env, MENUE, faktor)


static func _ort_umgebung(env: Environment, werte: Dictionary, faktor: float) -> void:
	env.tonemap_exposure *= float(werte["belichtung"]) * _helligkeit(faktor)
	env.adjustment_saturation *= float(werte["saettigung"])


## Faktor aus der Einstellung — zur Laufzeit über den Baum gelesen, damit die
## Klasse auch ohne registrierten Autoload (Selbsttests im -s-Lauf) kompiliert.
static func _helligkeit(faktor: float) -> float:
	if faktor > 0.0:
		return faktor
	var baum := Engine.get_main_loop() as SceneTree
	var einstellungen: Node = baum.root.get_node_or_null("Settings") if baum != null else null
	return float(einstellungen.call("helligkeit_faktor")) if einstellungen != null else 1.0
