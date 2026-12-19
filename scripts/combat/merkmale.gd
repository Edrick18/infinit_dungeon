class_name Merkmale
extends RefCounted
## Kampfregeln der Elite-Merkmale (EnemyLibrary._build_modifiers), die mehr
## sind als Werte oder ein Zusatz-Skill. Das Merkmal steht im Namen des
## Gegners; seine Wirkung zeigt sich im Kampf (Log) und steht im Lexikon.
## Die Wirkung selbst steckt in Battle (_merkmal_*).

const ZAEH := &"zaeh"                    ## überlebt den ersten tödlichen Treffer mit 1 HP
const REFLEKTIEREND := &"reflektierend"  ## wirft Zauberschaden zurück
const BLUTRUENSTIG := &"blutruenstig"    ## jeder Treffer legt einen Blutungs-Stapel
const RACHSUECHTIG := &"rachsuechtig"    ## beim Fall werden die Verbündeten stärker

const REFLEXION_ANTEIL := 0.25  ## Anteil des Zauberschadens, der zurückkommt
const BLUT_PROZENT := 0.01      ## Blutungs-Stapel je Treffer, in Prozent der Max-HP des Helden
const RACHE_STAERKE := 20       ## Stärken-Prozent (ATK_UP) für jeden lebenden Verbündeten


## Trägt dieser Kämpfer das Merkmal?
static func hat(kaempfer: Combatant, id: StringName) -> bool:
	return kaempfer != null and id in kaempfer.merkmale


## Ein Einmal-Merkmal ist noch nicht verbraucht.
static func frei(kaempfer: Combatant, id: StringName) -> bool:
	return hat(kaempfer, id) and not kaempfer.merkmal_verbraucht.has(id)
