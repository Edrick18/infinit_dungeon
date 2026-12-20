extends Node
## Autoload "Music": prozedural erzeugte Musik — wie die SFX komplett ohne
## Audio-Assets. Jedes Stück ist eine ausgeschriebene Partitur: Akkorde und eine
## eigene Melodie je Teil, dazu je Durchgang ein "Satz" (wer spielt Melodie,
## Gegenstimme, Flächen, Begleitfigur, Bass und Schlagwerk). Die Instrumente
## (Streicher, Chor, Orgel, Blech, Holz, gezupfte Saiten, Glocken, Pauken,
## Trommeln) entstehen aus Wellentabellen, Saitenmodell und Rauschen; danach
## Gewölbe-Hall, Echo, Aussteuern nach Lautheit und ein Begrenzer. Stereo-Loop.
##
## Die Tracks werden beim Start in einem Hintergrund-Thread gerendert —
## jeder ist sofort spielbar, sobald er fertig ist (Menü zuerst).
##
## Nutzung: Music.play(&"menu"|&"stadt"|&"wald"|&"hoehle"|&"ruinen"|
## &"krypta"|&"hoelle"|&"kampf"|&"kampf_hoehle"|&"kampf_ruinen"|&"kampf_krypta"|&"kampf_hoelle"|
## &"boss_ebene"|&"boss"|&"sieg"|&"niederlage").
## Kampf je Biom: Music.kampf_track(biome) · Dungeon-Ebene: Music.ebenen_track().
## Kurz leiser für einen wichtigen Effekt: Music.ducken(db, dauer).
## Derselbe Track läuft über Szenenwechsel einfach weiter (Autoload).
## Erkundungsstücke (FORTSETZEN) setzen nach einer Unterbrechung dort fort,
## wo sie ausgeblendet wurden; Kampf, Boss, Sieg und Niederlage beginnen
## immer von vorn.

const MIX_RATE := 22050
const FADE_TIME := 0.9
const SILENT_DB := -50.0
const BUS := &"Musik"
## Ducken läuft über einen eigenen Verstärker auf dem Musik-Bus: Er rührt weder
## die Blenden der Player noch den Lautstärkeregler (Bus-Lautstärke) an.
const DUCK_NAME := "Ducken"
const DUCK_ANSATZ := 0.05
## Länge der Wellentabellen (Zweierpotenz, TABELLE - 1 ist die Maske).
const TABELLE := 4096
## Zwischenspeicher für schon erzeugte Töne (Elemente zu 16 Byte: 16 MB).
const CACHE_GRENZE := 1000000
## Block beim Wandeln in 16 Bit (Elemente = 2 Frames, rund 5 s).
const WAV_BLOCK := 55000
## Höchste Spitze nach dem Begrenzer (-1,5 dBFS).
const SPITZE := 0.84
## Stücke, die man lange und mit vielen Unterbrechungen hört: Nach jedem
## Kampf wieder bei Takt 1 zu beginnen hieße, ihre B-Teile kaum je zu hören.
const FORTSETZEN: Array[StringName] = [&"menu", &"stadt", &"wald", &"hoehle", &"ruinen",
	&"krypta", &"hoelle", &"boss_ebene"]

## Modi als Halbtonschritte ab Grundton.
const MODI := {
	"dur": [0, 2, 4, 5, 7, 9, 11],
	"moll": [0, 2, 3, 5, 7, 8, 10],
	"harmonisch": [0, 2, 3, 5, 7, 8, 11],
	"dorisch": [0, 2, 3, 5, 7, 9, 10],
	"phrygisch": [0, 1, 3, 5, 7, 8, 10],
	"lydisch": [0, 2, 4, 6, 7, 9, 11],
}

## Akkordarten: "8M" = Dur auf dem 8. Halbton über dem Grundton, "0m" = Moll
## auf dem Grundton, D = Dominantseptime, s = Quartvorhalt, o = vermindert.
const AKKORD_ARTEN := {"M": [0, 4, 7], "m": [0, 3, 7], "D": [0, 4, 7, 10], "s": [0, 5, 7],
	"o": [0, 3, 6]}

## Partituren. "akkorde": je Takt ein Akkord ("0M+7M": zwei halbe Takte).
## "melodie": Takte mit "|" getrennt, je Note "Stufe:Dauer" in Sechzehnteln
## (Stufe der Tonleiter ab Grundton, "+"/"-" = Halbton höher/tiefer, r =
## Pause). "satz": ein Eintrag je Teil der Form; Stimmen als
## "name[+-Halbtöne][*Lautstärke]", mehrere durch Leerzeichen. "pause": Takte, in
## denen eine Stimme schweigt, "verziert": Vorschläge in der Melodie, "bewegt":
## Gegenstimme in Vierteln. Wiederholte Teile sind anders besetzt, damit man die
## Schleife nicht sofort wiedererkennt.
## "lufs": Lautheit nach dem Mastern (Kampf lauter als Ort und Menü).
const PARTITUREN := {
	# Hauptmenü: das Leitthema — ruhige Moll-Ballade, Flöte über Harfe, im
	# B-Teil Violine, Horn und Chor.
	&"menu": {"bpm": 72, "grund": 57, "modus": "moll", "seed": 11, "form": "ABAB",
		"hall": 0.42, "rt": 3.0, "lufs": -17.5,
		"akkorde": {"A": "0m 8M 3M 10M 0m 8M 5m 7M", "B": "8M 10M 0m 3M 5m 0m 7s 7M"},
		"melodie": {
			"A": "0:6 2:2 4:8 | 5:6 4:2 2:8 | 4:4 3:4 2:4 1:4 | 1:8 -1:4 1:4 | 0:6 2:2 4:4 7:4 | 7:6 6:2 5:8 | 3:4 4:2 5:2 7:4 5:4 | 4:8 1:4 -1+:4",
			"B": "9:8 7:4 5:4 | 8:6 7:2 6:8 | 7:6 6:2 4:8 | 6:4 7:4 4:8 | 5:6 4:2 3:4 5:4 | 4:8 2:4 0:4 | 3:6 4:2 3:4 1:4 | 1:8 r:4 -1+:4"},
		"satz": [
			{"lead": "floete", "flaeche": "streicher", "figur": "harfe_wogen", "bass": "lang"},
			{"lead": "violine floete+12*0.3", "gegen": "horn*0.7", "flaeche": "streicher chor_o*0.7",
				"figur": "harfe_wogen", "bass": "halb", "pauke": "x...............", "pauke_takte": [0, 4],
				"dyn": 1.08},
			{"lead": "oboe", "flaeche": "chor_o*0.7 tiefstreicher*0.45", "figur": "harfe_weit*0.9",
				"bass": "lang", "verziert": true, "pause": {"figur": [0, 1], "bass": [0, 1]}, "dyn": 0.95},
			{"lead": "violine", "gegen": "floete*0.4 horn*0.35", "bewegt": true, "flaeche": "streicher",
				"figur": "harfe_bruch", "bass": "halb", "pauke": "x...............", "pauke_takte": [4], "dyn": 1.05},
		]},
	# Stadt: warmes Dur, Laute und gezupfter Bass, Rahmentrommel.
	&"stadt": {"bpm": 108, "grund": 60, "modus": "dur", "seed": 23, "form": "AABABA",
		"hall": 0.26, "rt": 1.8, "lufs": -17.0,
		"akkorde": {"A": "0M 5M 7M 0M 9m 5M 7D 0M", "B": "5M 5M 0M 9m 2m 7M 7s 7D"},
		"melodie": {
			"A": "4:4 2:2 3:2 4:4 7:4 | 5:6 4:2 3:4 5:4 | 4:4 3:2 2:2 1:4 4:4 | 2:6 1:2 0:8 | 5:4 7:2 6:2 5:4 2:4 | 3:4 5:2 4:2 3:4 0:4 | 1:4 2:2 3:2 4:4 -1:4 | 0:12 r:4",
			"B": "5:8 7:4 5:4 | 3:4 4:2 5:2 3:8 | 4:6 2:2 4:4 7:4 | 5:8 2:4 5:4 | 1:4 3:2 5:2 3:4 1:4 | 4:6 3:2 1:8 | 4:4 5:4 3:4 1:4 | 4:8 -1:4 1:4"},
		"satz": [
			{"lead": "floete-12", "flaeche": "streicher*0.45", "figur": "laute_tanz", "bass": "wandernd",
				"schlag": "markt"},
			{"lead": "oboe-12", "gegen": "horn*0.55", "flaeche": "streicher*0.55", "figur": "laute_tanz",
				"bass": "wandernd", "schlag": "markt"},
			{"lead": "violine-12", "gegen": "floete*0.35", "flaeche": "streicher chor_o*0.4",
				"figur": "harfe_wogen*0.8", "bass": "halb", "schlag": "markt_b"},
			{"lead": "oboe-12 floete*0.3", "gegen": "horn*0.7", "flaeche": "streicher*0.6",
				"figur": "laute_tanz", "bass": "wandernd", "schlag": "markt", "dyn": 1.05},
			{"lead": "floete-12", "gegen": "oboe*0.3", "flaeche": "streicher*0.5",
				"figur": "laute_zupf2 harfe_ruhig*0.5", "bass": "wandernd", "schlag": "markt", "verziert": true,
				"pause": {"schlag": [0, 1, 2, 3], "bass": [0, 1], "gegen": [0, 1, 2, 3]}, "dyn": 0.95},
			{"lead": "violine-12 floete*0.25", "gegen": "horn*0.6", "bewegt": true,
				"flaeche": "streicher*0.55 chor_o*0.3", "figur": "laute_tanz2", "bass": "wandernd",
				"schlag": "markt_b", "verziert": true, "dyn": 1.04},
		]},
	# Wald: dorisch — hell und verhalten, Abenteuer am Anfang.
	&"wald": {"bpm": 84, "grund": 55, "modus": "dorisch", "seed": 31, "form": "ABAB",
		"hall": 0.36, "rt": 2.4, "lufs": -17.5,
		"akkorde": {"A": "0m 5M 0m 10M 0m 5M 7m 0m", "B": "3M 10M 0m 5M 3M 10M 7m 7M"},
		"melodie": {
			"A": "0:4 2:2 4:6 3:2 4:2 | 5:8 3:4 4:4 | 4:4 2:2 3:2 4:4 7:4 | 6:6 4:2 3:8 | 0:4 2:2 4:6 5:2 6:2 | 7:6 6:2 5:8 | 4:4 6:4 4:4 1:4 | 0:12 r:4",
			"B": "4:8 6:4 4:4 | 3:6 1:2 -1:8 | 0:4 2:4 4:4 7:4 | 5:6 4:2 3:8 | 9:8 7:4 6:4 | 8:6 6:2 3:8 | 4:4 5:2 6:2 8:4 6:4 | 4:8 1:4 -1+:4"},
		"satz": [
			{"lead": "floete", "flaeche": "streicher*0.55", "figur": "harfe_ruhig", "bass": "halb",
				"schlag": "hand"},
			{"lead": "oboe floete+12*0.2", "gegen": "horn*0.6", "flaeche": "streicher chor_o*0.45",
				"figur": "harfe_wogen*0.8", "bass": "halb", "schlag": "hand", "dyn": 1.06},
			{"lead": "oboe", "flaeche": "streicher*0.4 chor_o*0.35", "figur": "laute_zupf2", "bass": "halb",
				"schlag": "hand", "verziert": true, "pause": {"schlag": [0, 1, 2, 3], "figur": [0]}, "dyn": 0.95},
			{"lead": "floete violine*0.45", "gegen": "horn*0.5", "bewegt": true, "flaeche": "streicher*0.6",
				"figur": "harfe_weit*0.8", "bass": "halb", "schlag": "hand", "dyn": 1.05},
		]},
	# Höhle: tief, viel Hall und Echo, fallende Tropfen, ferne Glocken; das
	# Thema erst im B-Teil (Horn).
	&"hoehle": {"bpm": 64, "grund": 50, "modus": "moll", "seed": 47, "form": "ABAB",
		"hall": 0.44, "rt": 4.0, "echo": 3, "lufs": -18.0,
		"akkorde": {"A": "0m 0m 8M 8M 5m 5m 7m 7M", "B": "0m 10M 8M 7M 0m 10M 8M 7M"},
		"melodie": {
			"A": "r:8 4:8 | 2:6 0:2 r:8 | r:8 5:8 | 2:12 r:4 | r:8 7:8 | 3:12 r:4 | r:4 4:4 1:8 | 4:16",
			"B": "0:6 2:2 4:8 | 6:8 3:4 1:4 | 5:8 7:4 5:4 | 4:12 6+:4 | 7:8 4:8 | 8:6 7:2 6:8 | 5:6 4:2 2:8 | 1:8 r:8"},
		"satz": [
			{"lead": "glocke+12*0.6", "flaeche": "chor_o*0.75 tiefstreicher*0.5", "figur": "tropfen",
				"bass": "lang", "pauke": "x...............", "pauke_takte": [0]},
			{"lead": "horn glocke+12*0.25", "flaeche": "chor_o streicher*0.5", "figur": "tropfen",
				"bass": "lang", "pauke": "x.......o.......", "pauke_takte": [0, 4], "dyn": 1.08},
			{"lead": "chor*0.55", "flaeche": "tiefstreicher*0.6 chor_o*0.5", "figur": "tropfen", "bass": "lang",
				"pause": {"bass": [0, 1]}, "pauke": "x...............", "pauke_takte": [4], "dyn": 0.95},
			{"lead": "violine*0.75", "gegen": "horn*0.55", "flaeche": "chor_o streicher*0.4",
				"figur": "tropfen harfe_bruch*0.3", "bass": "lang", "pauke": "x.......o.......", "pauke_takte": [0, 4],
				"dyn": 1.05},
		]},
	# Ruinen: phrygisch, geheimnisvoll, gemessener Trommelschlag.
	&"ruinen": {"bpm": 76, "grund": 52, "modus": "phrygisch", "seed": 59, "form": "ABAB",
		"hall": 0.42, "rt": 3.0, "lufs": -17.5,
		"akkorde": {"A": "0m 1M 0m 10m 0m 1M 8M 10m", "B": "5m 1M 0m 0m 8M 10m 1M 0m"},
		"melodie": {
			"A": "0:4 1:2 0:2 2:4 4:4 | 5:8 3:4 1:4 | 4:6 5:2 4:4 2:4 | 3:8 1:4 -1:4 | 0:4 1:2 0:2 2:4 7:4 | 8:6 7:2 5:8 | 7:4 5:4 4:4 5:4 | 3:4 5:4 3:4 1:4",
			"B": "7:12 5:4 | 8:8 5:4 3:4 | 4:6 2:2 0:8 | r:4 -3:4 0:4 1:4 | 5:8 2:8 | 6:8 3:4 6:4 | 8:6 7:2 8:4 10:4 | 7:16"},
		"satz": [
			{"lead": "oboe", "flaeche": "tiefstreicher*0.65 streicher*0.3", "figur": "zupf_ruinen",
				"bass": "halb", "schlag": "ritual"},
			{"lead": "violine", "gegen": "horn*0.65", "flaeche": "streicher*0.75 chor_o*0.55",
				"figur": "zupf_ruinen", "bass": "halb", "schlag": "ritual", "dyn": 1.08},
			{"lead": "floete-12", "flaeche": "tiefstreicher*0.6", "figur": "zupf_ruinen2", "bass": "halb",
				"schlag": "ritual", "verziert": true, "pause": {"schlag": [0, 1, 2, 3]}, "dyn": 0.95},
			{"lead": "oboe violine*0.4", "gegen": "tiefstreicher*0.6", "bewegt": true,
				"flaeche": "streicher*0.6 chor_o*0.5", "figur": "zupf_ruinen", "bass": "halb", "schlag": "ritual_b",
				"dyn": 1.05},
		]},
	# Krypta: harmonisches Moll, Orgel und Chor, Totenglocke, langsam und schwer.
	&"krypta": {"bpm": 60, "grund": 50, "modus": "harmonisch", "seed": 67, "form": "ABAB",
		"hall": 0.46, "rt": 4.5, "lufs": -17.5,
		"akkorde": {"A": "0m 8M 5m 7D 0m 8M 2o 7D", "B": "8M 5m 0m 7M 8M 2o 7D 0m"},
		"melodie": {
			"A": "4:12 3:4 | 2:12 0:4 | 3:8 5:8 | 4:12 -1:4 | 7:8 4:8 | 5:8 4:4 2:4 | 3:8 1:8 | 4:8 6:8",
			"B": "9:8 7:4 5:4 | 7:6 5:2 3:8 | 4:8 2:4 0:4 | 1:8 4:8 | 5:6 4:2 7:8 | 8:6 7:2 5:8 | 6:8 4:4 1:4 | 0:16"},
		"satz": [
			{"lead": "chor*1.5", "flaeche": "orgel*0.85", "bass": "lang", "toll": [0, 4]},
			{"lead": "glocke+12*0.7 chor*1.45", "gegen": "tiefstreicher*0.7", "flaeche": "orgel chor_o*0.6",
				"bass": "lang", "toll": [0], "pauke": "x...............", "pauke_takte": [0, 4, 7],
				"dyn": 1.08},
			{"lead": "horn*0.9", "flaeche": "orgel*0.6 chor_o*0.5", "bass": "lang", "toll": [4],
				"pause": {"bass": [0]}, "dyn": 0.95},
			{"lead": "violine chor*0.7", "gegen": "orgel_hoch*0.22", "flaeche": "orgel", "bass": "lang",
				"toll": [0], "pauke": "x...............", "pauke_takte": [0, 4, 7], "dyn": 1.05},
		]},
	# Höllenschlund: tiefes Phrygisch, Orgel, Halbton-Pendel über dem Grundton,
	# Ritualtrommel; im B-Teil Blech.
	&"hoelle": {"bpm": 70, "grund": 45, "modus": "phrygisch", "seed": 113, "form": "ABAB",
		"hall": 0.48, "rt": 3.5, "lufs": -17.5,
		"akkorde": {"A": "0m 1M 0m 1M 10m 8M 1M 0m", "B": "5m 1M 10m 8M 0m 1M 7o 0m"},
		"melodie": {
			"A": "0:6 1:2 0:8 | 1:6 0:2 -2:8 | 4:12 2:4 | 3:6 1:10 | 6:8 3:8 | 5:6 4:2 2:8 | 1:4 3:4 5:4 3:4 | 0:16",
			"B": "3:6 5:2 7:8 | 8:8 5:8 | 6:6 8:2 10:8 | 9:12 7:4 | 7:6 4:2 7:8 | 8:6 10:2 8:8 | 11:6 8:2 6:4 4:4 | 7:12 r:4"},
		"satz": [
			{"lead": "horn", "flaeche": "orgel chor_o*0.6", "figur": "pendel", "bass": "grund",
				"schlag": "ritual"},
			{"lead": "blech horn-12*0.6", "gegen": "tiefstreicher*0.6", "flaeche": "orgel chor*0.6",
				"figur": "pendel", "bass": "grund", "schlag": "ritual_b", "dyn": 1.08},
			{"lead": "chor", "flaeche": "orgel tiefstreicher*0.4", "figur": "pendel", "bass": "grund",
				"schlag": "ritual", "pause": {"schlag": [0, 1], "figur": [4, 5]}, "dyn": 0.95},
			{"lead": "violine blech-12*0.5", "gegen": "horn*0.6", "flaeche": "orgel chor*0.5", "figur": "pendel",
				"bass": "grund", "schlag": "ritual_b", "dyn": 1.08},
		]},
	# Kampf: treibendes Moll mit Dur-Dominante, Blechthema, Streicher-Ostinato.
	&"kampf": {"bpm": 138, "grund": 57, "modus": "harmonisch", "seed": 79, "form": "AABABA",
		"hall": 0.28, "rt": 1.8, "lufs": -16.0,
		"akkorde": {"A": "0m 0m 8M 8M 5m 5m 7D 7D", "B": "8M 10M 0m 0m 5m 8M 7s 7D"},
		"melodie": {
			"A": "0:2 2:2 4:2 7:6 6:2 4:2 | 7:3 6:3 4:2 2:4 4:4 | 0:2 2:2 5:2 9:6 8:2 7:2 | 5:4 4:4 2:4 0:4 | 3:2 5:2 7:2 10:6 8:2 7:2 | 7:3 8:3 7:2 5:4 3:4 | 4:4 4:2 6:2 8:4 10:4 | 8:4 6:2 4:2 1:4 r:4",
			"B": "5:12 4:4 | 6-:8 8:4 6-:4 | 7:12 4:4 | 2:4 4:4 7:4 9:4 | 10:8 7:4 5:4 | 9:8 7:4 5:4 | 7:4 8:4 7:4 4:4 | 6:8 8:4 6:4"},
		"satz": [
			{"lead": "blech", "flaeche": "streicher*0.4", "figur": "ost_galopp", "bass": "galopp",
				"schlag": "kampf", "pauke": "x...............", "becken": true, "dyn": 0.95},
			{"lead": "blech violine+12*0.3", "gegen": "horn*0.5", "flaeche": "streicher*0.5",
				"figur": "ost_galopp2", "bass": "galopp", "schlag": "kampf", "pauke": "x...............",
				"schwellen": true},
			{"lead": "violine floete*0.35", "gegen": "horn*0.65", "flaeche": "streicher chor*0.45",
				"figur": "ost_welle*0.8", "bass": "puls", "schlag": "kampf_halb", "becken": true, "pause": {"schlag": [0, 1]}},
			{"lead": "blech violine+12*0.35", "gegen": "horn*0.65", "flaeche": "streicher chor*0.55",
				"figur": "ost_galopp", "bass": "galopp", "schlag": "kampf", "pauke": "x.......x.x.....",
				"becken": true, "dyn": 1.06},
			{"lead": "floete violine*0.5", "gegen": "horn*0.6", "bewegt": true, "flaeche": "streicher chor*0.4",
				"figur": "ost_gegen harfe_bruch*0.6", "bass": "halb", "schlag": "kampf_halb",
				"pause": {"schlag": [0, 1, 2, 3], "bass": [0, 1]}, "schwellen": true, "dyn": 0.96},
			{"lead": "blech violine*0.45", "gegen": "horn*0.65", "bewegt": true, "flaeche": "streicher chor*0.5",
				"figur": "ost_galopp2", "bass": "galopp", "schlag": "kampf", "pauke": "x.....x.x.......",
				"becken": true, "verziert": true, "dyn": 1.08},
		]},
	# Boss: schneller, tiefer, Halbton-Spannung, Chor, tiefes Blech, Doppeltrommel.
	&"boss": {"bpm": 150, "grund": 50, "modus": "harmonisch", "seed": 97, "form": "AABA",
		"hall": 0.33, "rt": 2.4, "lufs": -15.5,
		"akkorde": {"A": "0m 1M 0m 1M 8M 7M 0m 7D", "B": "8M 8M 3M 1M 5m 5m 7s 7D"},
		"melodie": {
			"A": "0:3 0:3 0:2 4:8 | 5:6 3:2 1-:8 | 0:3 0:3 0:2 7:8 | 8-:4 7:4 5:4 3:4 | 9:6 7:2 5:8 | 8:4 6:4 4:4 6:4 | 7:2 6:2 7:4 9:4 11:4 | 11:6 10:2 8:4 6:4",
			"B": "7:12 5:4 | 9:12 7:4 | 9:8 11:4 9:4 | 8-:12 10:4 | 10:8 9:4 7:4 | 12:8 10:8 | 11:12 10:4 | 8:4 6:4 8:4 10:4"},
		"satz": [
			{"lead": "blech-12 blech*0.35", "flaeche": "tiefstreicher*0.7 chor_o*0.35", "figur": "ost_galopp",
				"bass": "oktave", "schlag": "boss", "pauke": "x.......o.o.....", "becken": true,
				"toll": [0], "dyn": 0.95},
			{"lead": "blech blech-12*0.55", "gegen": "chor*0.55", "flaeche": "tiefstreicher*0.7 chor_o*0.4",
				"figur": "ost_galopp2", "bass": "oktave", "schlag": "boss", "pauke": "x.......o.o.....",
				"schwellen": true},
			{"lead": "chor blech*0.4", "gegen": "horn*0.7", "flaeche": "orgel*0.7 streicher*0.4",
				"figur": "ost_welle*0.8", "bass": "puls", "schlag": "boss_halb", "pauke": "x...............",
				"becken": true, "schwellen": true, "pause": {"schlag": [0, 1], "figur": [0]}},
			{"lead": "blech violine+12*0.3 blech-12*0.5", "gegen": "chor*0.6", "bewegt": true,
				"flaeche": "chor*0.35 tiefstreicher*0.65", "figur": "ost_galopp", "bass": "oktave",
				"schlag": "boss", "pauke": "x.....o.o.o.....", "becken": true, "toll": [0, 4], "dyn": 1.06},
		]},
	# Kampf-Varianten je Biom (Wald = &"kampf"): gleiches Format, eigener
	# Modus, Seed und Klang des Bioms.
	# Höhle: Moll, tief, Tropfen, Echo und Horn.
	&"kampf_hoehle": {"bpm": 132, "grund": 52, "modus": "moll", "seed": 83, "form": "AABA",
		"hall": 0.36, "rt": 2.6, "echo": 3, "lufs": -16.0,
		"akkorde": {"A": "0m 0m 10M 10M 8M 8M 7m 7M", "B": "5m 5m 0m 10M 8M 8M 7s 7D"},
		"melodie": {
			"A": "4:3 7:3 4:2 2:4 4:4 | 4:3 7:3 8:2 9:8 | 8:3 6:3 8:2 10:4 8:4 | 6:4 8:4 10:8 | 9:3 7:3 9:2 11:4 9:4 | 7:6 5:2 7:4 9:4 | 8:6 6:2 4:8 | 4:4 8:4 6+:4 8:4",
			"B": "10:8 7:8 | 9:6 8:2 7:4 5:4 | 7:12 4:4 | 6:6 8:2 10:8 | 9:8 7:4 5:4 | 9:12 11:4 | 11:6 10:2 11:4 8:4 | 8:4 6+:4 4:8"},
		"satz": [
			{"lead": "horn oboe*0.45", "flaeche": "streicher*0.35", "figur": "tropfen_dicht ost_tief*0.8",
				"bass": "puls", "schlag": "kampf_tief", "becken": true, "dyn": 0.95},
			{"lead": "oboe horn*0.6 glocke+12*0.15", "flaeche": "streicher*0.45",
				"figur": "tropfen_dicht ost_gegen", "bass": "puls", "schlag": "kampf_tief",
				"schwellen": true, "verziert": true},
			{"lead": "violine", "gegen": "horn*0.65", "flaeche": "chor_o streicher*0.45",
				"figur": "tropfen ost_welle*0.6", "bass": "halb", "schlag": "kampf_halb", "becken": true, "pause": {"schlag": [0, 1]}},
			{"lead": "blech*0.75 oboe*0.45", "gegen": "horn*0.55", "bewegt": true, "flaeche": "streicher chor*0.45",
				"figur": "tropfen_dicht ost_tief", "bass": "puls", "schlag": "kampf_tief",
				"pauke": "x...............", "becken": true, "dyn": 1.06},
		]},
	# Ruinen: phrygisch mit Halbton-Reibung, Rohrblatt-Thema.
	&"kampf_ruinen": {"bpm": 136, "grund": 52, "modus": "phrygisch", "seed": 89, "form": "AABA",
		"hall": 0.28, "rt": 2.2, "lufs": -16.0,
		"akkorde": {"A": "0m 1M 0m 1M 10m 8M 1M 0m", "B": "5m 1M 10m 0m 8M 10m 1M 1M"},
		"melodie": {
			"A": "4:2 5:2 4:4 2:2 4:2 7:4 | 8:6 7:2 5:4 3:4 | 4:2 5:2 4:4 2:2 4:2 9:4 | 8:4 10:4 8:4 5:4 | 10:6 8:2 6:8 | 9:6 7:2 5:8 | 8:3 7:3 5:2 8:4 10:4 | 7:8 r:4 4:2 5:2",
			"B": "7:12 10:4 | 8:8 5:4 8:4 | 10:8 8:4 6:4 | 7:6 4:2 2:4 4:4 | 5:8 9:8 | 6:6 8:2 10:8 | 12:8 10:4 8:4 | 8:4 7:4 5:4 3:4"},
		"satz": [
			{"lead": "oboe", "flaeche": "streicher*0.35", "figur": "ost_ruinen", "bass": "galopp",
				"schlag": "kampf_ruinen", "becken": true, "dyn": 0.95},
			{"lead": "oboe violine+12*0.25", "gegen": "horn*0.55", "flaeche": "streicher*0.45",
				"figur": "ost_galopp2", "bass": "galopp", "schlag": "kampf_ruinen", "schwellen": true, "verziert": true},
			{"lead": "violine", "gegen": "horn*0.65", "flaeche": "streicher chor_o*0.8",
				"figur": "ost_welle*0.7", "bass": "halb", "schlag": "kampf_halb", "becken": true, "pause": {"schlag": [0, 1]}},
			{"lead": "oboe blech*0.45", "gegen": "horn*0.65", "bewegt": true, "flaeche": "streicher chor*0.45",
				"figur": "ost_ruinen", "bass": "galopp", "schlag": "kampf_ruinen",
				"pauke": "x.......x.......", "becken": true, "dyn": 1.06},
		]},
	# Krypta: harmonisches Moll, Orgelthema mit Glocken, Oktav-Bass, etwas langsamer.
	&"kampf_krypta": {"bpm": 128, "grund": 50, "modus": "harmonisch", "seed": 101, "form": "AABA",
		"hall": 0.36, "rt": 2.8, "lufs": -16.0,
		"akkorde": {"A": "0m 8M 0m 8M 5m 2o 7D 7D", "B": "8M 5m 2o 7D 0m 8M 7D 0m"},
		"melodie": {
			"A": "7:2 6:2 7:4 4:4 2:4 | 5:2 4:2 5:4 9:8 | 7:2 6:2 7:4 9:4 11:4 | 12:6 11:2 9:8 | 10:2 9:2 10:4 7:4 5:4 | 8:2 7:2 8:4 10:4 5:4 | 11:2 10:2 8:2 6:2 4:4 6:4 | 8:8 r:4 6:4",
			"B": "9:12 7:4 | 10:8 7:8 | 8:12 10:4 | 11:8 8:8 | 7:8 9:4 11:4 | 12:8 9:8 | 11:4 10:4 8:4 6:4 | 7:16"},
		"satz": [
			{"lead": "orgel_hoch glocke+12*0.2", "flaeche": "orgel*0.45", "figur": "ost_welle_tief",
				"bass": "oktave", "schlag": "kampf", "toll": [0, 4], "becken": true, "dyn": 0.95},
			{"lead": "orgel_hoch violine*0.5", "gegen": "horn*0.55", "flaeche": "orgel*0.55",
				"figur": "ost_gegen ost_tief*0.8", "bass": "oktave", "schlag": "kampf", "schwellen": true},
			{"lead": "chor blech*0.3", "gegen": "tiefstreicher*0.7", "flaeche": "orgel chor_o*0.55",
				"figur": "harfe_wogen*0.7", "bass": "halb", "schlag": "kampf_halb", "becken": true, "pause": {"schlag": [0, 1]}},
			{"lead": "orgel_hoch blech*0.6", "gegen": "chor*0.6", "bewegt": true, "flaeche": "orgel streicher*0.4",
				"figur": "ost_welle_tief", "bass": "oktave", "schlag": "kampf", "pauke": "x.......x.......",
				"toll": [0], "becken": true, "dyn": 1.06},
		]},
	# Höllenschlund: harmonisches Moll mit Halbton-Reibung, tiefes Blech,
	# Oktav-Bass, schwere Trommeln.
	&"kampf_hoelle": {"bpm": 142, "grund": 45, "modus": "harmonisch", "seed": 127, "form": "AABA",
		"hall": 0.24, "rt": 2.2, "lufs": -16.0,
		"akkorde": {"A": "0m 1M 0m 1M 8M 11o 7D 7D", "B": "8M 1M 5m 1M 0m 8M 7D 0m"},
		"melodie": {
			"A": "7:3 7:3 8-:2 7:4 4:4 | 8-:6 10:2 8-:4 5:4 | 7:3 7:3 8-:2 9:4 11:4 | 12:6 10:2 8-:8 | 9:4 12:4 9:4 7:4 | 13:6 10:2 8:4 6:4 | 11:4 10:2 8:2 11:4 13:4 | 11:8 r:4 4:2 6:2",
			"B": "9:12 7:4 | 8-:8 10:8 | 10:8 12:4 10:4 | 12:12 10:4 | 11:8 9:4 7:4 | 12:8 9:8 | 11:4 13:4 11:4 8:4 | 7:16"},
		"satz": [
			{"lead": "blech tiefstreicher*0.6", "flaeche": "tiefstreicher*0.5", "figur": "ost_galopp",
				"bass": "oktave", "schlag": "boss", "pauke": "x.......x.......", "becken": true,
				"dyn": 0.95},
			{"lead": "blech blech-12*0.5", "gegen": "horn*0.55", "flaeche": "tiefstreicher*0.65 chor_o*0.45",
				"figur": "ost_galopp2", "bass": "oktave", "schlag": "boss", "schwellen": true},
			{"lead": "chor violine*0.45", "gegen": "horn*0.65", "flaeche": "orgel",
				"figur": "ost_welle*0.8", "bass": "puls", "schlag": "kampf_halb", "becken": true, "pause": {"schlag": [0, 1], "bass": [0, 1]}},
			{"lead": "blech violine+12*0.35", "gegen": "horn*0.65", "bewegt": true, "flaeche": "chor*0.5 orgel*0.55",
				"figur": "ost_galopp", "bass": "oktave", "schlag": "boss", "pauke": "x.......x.x.....",
				"becken": true, "dyn": 1.06},
		]},
	# Boss-Ebene: der lange Gang zum Boss — Herzschlag-Trommel, Orgel und Chor,
	# erst abgerissene Horntöne, im B-Teil die Melodie.
	&"boss_ebene": {"bpm": 66, "grund": 45, "modus": "phrygisch", "seed": 109, "form": "ABAB",
		"hall": 0.46, "rt": 4.2, "lufs": -17.5,
		"akkorde": {"A": "0m 1M 0m 1M 8M 1M 0m 0m", "B": "8M 10m 1M 0m 5m 1M 7o 7o"},
		"melodie": {
			"A": "r:8 0:8 | 1:12 r:4 | r:8 4:8 | 3:4 1:12 | r:8 5:8 | 5:4 3:4 1:8 | 0:16 | r:16",
			"B": "9:8 7:8 | 6:6 8:2 10:8 | 8:12 10:4 | 11:6 9:2 7:8 | 10:8 12:4 10:4 | 8:6 10:2 12:8 | 11:8 13:4 11:4 | 8:4 11:12"},
		"satz": [
			{"lead": "horn*0.9", "flaeche": "orgel chor_o*0.55", "bass": "grund", "schlag": "herz"},
			{"lead": "oboe horn*0.5", "gegen": "tiefstreicher*0.65", "flaeche": "orgel chor_o*0.7",
				"bass": "grund", "schlag": "herz_b", "toll": [0, 4], "dyn": 1.08},
			{"lead": "oboe*0.6", "flaeche": "orgel*0.7 chor_o*0.6", "bass": "grund", "schlag": "herz",
				"toll": [4], "pause": {"schlag": [0, 1]}, "dyn": 0.95},
			{"lead": "horn violine*0.45", "gegen": "chor*0.3", "flaeche": "orgel tiefstreicher*0.5",
				"bass": "grund", "schlag": "herz_b", "toll": [0], "dyn": 1.08},
		]},
}

## Sieg: eigene Fanfare (einmal) und eine ruhige Dur-Schleife für den
## Ergebnis-Bildschirm. "vorspann": so viele Teile der Form laufen nur einmal.
const SIEG := {"bpm": 112, "grund": 60, "modus": "dur", "seed": 131, "form": "IS", "vorspann": 1,
	"hall": 0.34, "rt": 2.4, "lufs": -16.5,
	"akkorde": {"I": "0M 5M+7M 0M", "S": "0M 5M 7M 0M 9m 5M 7D 0M"},
	"melodie": {
		"I": "0:3 -3:1 0:4 2:4 4:4 | 5:6 4:2 3:4 6:4 | 7:12 r:4",
		"S": "2:8 4:4 2:4 | 5:6 3:2 0:8 | 1:4 2:4 4:4 1:4 | 2:12 r:4 | 0:8 2:8 | 3:8 5:4 3:4 | 4:6 3:2 1:8 | 0:12 r:4"},
	"satz": [
		{"lead": "blech*1.4 blech-12*0.7", "flaeche": "streicher chor*0.7", "bass": "halb",
			"schlag": "fanfare", "schlag_takte": [0, 1], "pauke": "x.......x.......",
			"pauke_takte": [0, 1], "becken": true},
		{"lead": "floete*0.95", "flaeche": "streicher*0.55", "figur": "harfe_wogen*0.85", "bass": "lang",
			"dyn": 0.85},
	]}

## Niederlage: absteigende Klage (einmal), danach ein leiser Teppich.
const NIEDERLAGE := {"bpm": 66, "grund": 50, "modus": "harmonisch", "seed": 137, "form": "IS",
	"vorspann": 1, "hall": 0.5, "rt": 3.6, "lufs": -17.5,
	"akkorde": {"I": "0m 5m+7M 0m", "S": "0m 8M 5m 7M"},
	"melodie": {
		"I": "4:6 3:2 2:4 1:4 | 3:4 2:4 1:4 -1:4 | 0:12 r:4",
		"S": "r:8 2:8 | 2:8 0:8 | 3:8 5:8 | 4:12 r:4"},
	"satz": [
		{"lead": "violine oboe*0.3", "flaeche": "streicher chor_o*0.7", "bass": "lang",
			"pauke": "x...............", "pauke_takte": [0], "dyn": 1.1},
		{"lead": "glocke*0.35 tiefstreicher-12*0.5", "flaeche": "streicher*0.7 chor_o*0.6",
			"bass": "lang", "dyn": 0.85},
	]}

## Instrumente. "art": tab (Wellentabellen), blech, zupf (Saite), glocke,
## tropfen. an/ab/aus: Ansatz, Abklingen (Zeitkonstante) und Ausklang in
## Sekunden, halt: Pegel nach dem Abklingen. tab/hell: dunkle und helle Tabelle
## ("+" = aufgehellt), vokal: der Klang wandert zwischen beiden (Chor). verst:
## Verstimmung der Seitenspieler in Cent, vib/tiefe/vib_ab: Vibrato (Hz, Anteil,
## Beginn), schwell: An- und Abschwellen, ansatz: Geräusch beim Ansetzen, atem:
## Anblasrauschen. spaet/streu: wie weit hinter dem Schlag und wie ungenau (s).
## legato: bindet Melodietöne. fassungen: so viele verschiedene Takes je Ton.
## halb: mit halber Abtastrate erzeugt (dunkle Klänge).
## "nah": fast trocken (Bass), sonst mit vollem Hallanteil.
const KLAENGE := {
	"streicher": {"art": "tab", "tab": "streicher", "hell": "streicher+", "an": 0.3, "aus": 0.6,
		"verst": 7.5, "vib": 4.9, "tiefe": 0.0038, "vib_ab": 0.25, "schwell": 0.22, "ansatz": 0.035,
		"spaet": 0.012, "streu": 0.014, "fassungen": 1, "halb": true, "gain": 0.050, "pan": 0.0},
	"chor": {"art": "tab", "tab": "chor_a", "hell": "chor_o", "vokal": true, "an": 0.22, "aus": 0.7,
		"verst": 9.0, "vib": 5.1, "tiefe": 0.0055, "vib_ab": 0.28, "schwell": 0.24, "ansatz": 0.04,
		"spaet": 0.02, "streu": 0.022, "legato": true, "fassungen": 3, "halb": true, "gain": 0.070, "pan": 0.0},
	"chor_o": {"art": "tab", "tab": "chor_o", "hell": "chor_a", "vokal": true, "an": 0.6, "aus": 0.9,
		"verst": 10.0, "vib": 4.4, "tiefe": 0.0045, "vib_ab": 0.4, "schwell": 0.26, "spaet": 0.025,
		"streu": 0.025, "fassungen": 1, "halb": true, "gain": 0.070, "pan": 0.0},
	"orgel": {"art": "tab", "tab": "orgel", "an": 0.14, "aus": 0.5, "verst": 5.0, "vib": 5.8,
		"tiefe": 0.0007, "vib_ab": 0.0, "schwell": 0.06, "spaet": 0.006, "streu": 0.008,
		"fassungen": 1, "halb": true, "gain": 0.046, "pan": 0.0},
	"orgel_hoch": {"art": "tab", "tab": "orgel", "hell": "orgel+", "an": 0.025, "aus": 0.25,
		"verst": 4.0, "vib": 5.8, "tiefe": 0.001, "vib_ab": 0.0, "schwell": 0.05, "streu": 0.008,
		"fassungen": 3, "gain": 0.110, "pan": -0.1},
	"horn": {"art": "tab", "tab": "horn", "hell": "horn+", "an": 0.08, "ab": 1.2, "halt": 0.75,
		"aus": 0.28, "verst": 4.0, "vib": 4.8, "tiefe": 0.0042, "vib_ab": 0.45, "schwell": 0.18,
		"ansatz": 0.03, "spaet": 0.014, "streu": 0.008, "legato": true, "fassungen": 3, "halb": true, "gain": 0.155,
		"pan": 0.32},
	"violine": {"art": "tab", "tab": "violine", "hell": "violine+", "an": 0.085, "aus": 0.3,
		"verst": 5.0, "vib": 5.6, "tiefe": 0.0075, "vib_ab": 0.24, "schwell": 0.22, "ansatz": 0.08,
		"spaet": 0.004, "streu": 0.007, "legato": true, "fassungen": 3, "gain": 0.125, "pan": -0.25},
	"floete": {"art": "tab", "tab": "floete", "hell": "floete+", "an": 0.06, "ab": 0.6, "halt": 0.8,
		"aus": 0.18, "verst": 2.0, "vib": 5.1, "tiefe": 0.0065, "vib_ab": 0.32, "schwell": 0.2,
		"ansatz": 0.09, "atem": 0.05, "streu": 0.008, "legato": true, "fassungen": 3, "halb": true, "gain": 0.135,
		"pan": -0.15},
	"oboe": {"art": "tab", "tab": "oboe", "hell": "oboe+", "an": 0.045, "aus": 0.16, "verst": 2.5,
		"vib": 5.4, "tiefe": 0.0062, "vib_ab": 0.3, "schwell": 0.16, "ansatz": 0.04, "streu": 0.008,
		"legato": true, "fassungen": 3, "halb": true, "gain": 0.115, "pan": 0.15},
	"tiefstreicher": {"art": "tab", "tab": "tief", "hell": "streicher", "an": 0.15, "aus": 0.4,
		"verst": 8.0, "vib": 4.3, "tiefe": 0.0032, "vib_ab": 0.3, "schwell": 0.2, "ansatz": 0.05,
		"spaet": 0.016, "streu": 0.012, "fassungen": 1, "halb": true, "gain": 0.105, "pan": 0.2},
	"ostinato": {"art": "tab", "tab": "streicher_hell", "hell": "streicher_hell+", "an": 0.012,
		"ab": 0.09, "halt": 0.3, "aus": 0.09, "verst": 9.0, "ansatz": 0.09, "streu": 0.007,
		"fassungen": 3, "gain": 0.125, "pan": -0.3},
	"bass": {"art": "tab", "tab": "bass", "hell": "bass+", "an": 0.03, "ab": 1.4, "halt": 0.65,
		"aus": 0.22, "verst": 0.0, "schwell": 0.1, "ansatz": 0.02, "spaet": -0.002, "streu": 0.005,
		"halb": true, "gain": 0.165, "pan": 0.0, "nah": true},
	"bass_puls": {"art": "tab", "tab": "bass", "hell": "bass+", "an": 0.006, "ab": 0.16, "halt": 0.3,
		"aus": 0.07, "verst": 2.0, "streu": 0.004, "fassungen": 3, "gain": 0.195, "pan": 0.0, "nah": true},
	"blech": {"art": "blech", "an": 0.05, "aus": 0.16, "verst": 6.0, "vib": 5.2, "tiefe": 0.0055,
		"ansatz": 0.05, "spaet": 0.004, "streu": 0.008, "fassungen": 3, "gain": 0.140, "pan": 0.08},
	"harfe": {"art": "zupf", "hell": 0.55, "t60": 2.4, "pos": 0.18, "aus": 0.45, "streu": 0.008,
		"fassungen": 2, "gain": 0.240, "pan": 0.0},
	"laute": {"art": "zupf", "hell": 0.42, "t60": 1.3, "pos": 0.12, "aus": 0.22, "streu": 0.008,
		"fassungen": 2, "gain": 0.235, "pan": 0.0},
	"zupfbass": {"art": "zupf", "hell": 0.24, "t60": 1.4, "pos": 0.28, "aus": 0.14, "streu": 0.007,
		"fassungen": 2, "gain": 0.500, "pan": 0.0, "nah": true},
	"glocke": {"art": "glocke", "streu": 0.012, "gain": 0.095, "pan": 0.25, "teile": [[1.0, 1.0, 2.4],
		[2.76, 0.3, 0.9], [5.4, 0.1, 0.4], [0.5, 0.12, 1.8]]},
	"toll": {"art": "glocke", "gain": 0.075, "pan": -0.35, "teile": [[1.0, 1.0, 4.5],
		[2.0, 0.55, 3.2], [2.4, 0.4, 2.6], [3.0, 0.25, 2.0], [4.5, 0.15, 1.1], [0.5, 0.5, 4.5]]},
	"tropfen": {"art": "tropfen", "fassungen": 3, "gain": 0.120, "pan": 0.0},
}

## Schlagwerk: Lautstärke, Lage im Stereobild, "nah" wie oben.
const TROMMELN := {
	"kick": {"gain": 0.40, "pan": 0.0, "nah": true},
	"boom": {"gain": 0.36, "pan": 0.0, "nah": true},
	"snare": {"gain": 0.27, "pan": 0.08},
	"hut": {"gain": 0.050, "pan": 0.4, "nah": true},
	"tamburin": {"gain": 0.060, "pan": -0.45},
	"rahmen": {"gain": 0.23, "pan": -0.25},
	"tom": {"gain": 0.30, "pan": 0.2},
	"pauke": {"gain": 0.27, "pan": 0.28, "fassungen": 2},
	"becken": {"gain": 0.085, "pan": -0.2, "fassungen": 2},
	"schwellen": {"gain": 0.075, "pan": 0.1},
}

## Begleitfiguren: [Start, Dauer, Akkordton] in Sechzehnteln. Akkordton 0 bis 2
## = Dreiklang, 3 bis 5 dieselben eine Oktave höher, -1 = Halbton über dem
## Grundton, eine Liste = zusammen angeschlagen. "zufall": gestreute Tropfen.
const FIGUREN := {
	"harfe_wogen": {"klang": "harfe", "noten": [[0, 2, 0], [2, 2, 1], [4, 2, 2], [6, 2, 3],
		[8, 2, 4], [10, 2, 3], [12, 2, 2], [14, 2, 1]]},
	"harfe_ruhig": {"klang": "harfe", "noten": [[0, 4, 0], [4, 4, 2], [8, 4, 3], [12, 4, 4]]},
	"laute_tanz": {"klang": "laute", "noten": [[0, 2, 0], [4, 2, [3, 4]], [6, 2, 2], [8, 2, 1],
		[10, 2, 2], [12, 2, [3, 4]], [14, 2, 5]]},
	"zupf_ruinen": {"klang": "laute", "noten": [[0, 3, 0], [3, 3, 2], [6, 4, 3], [10, 2, 2],
		[12, 4, 1]]},
	"ost_galopp": {"klang": "ostinato", "noten": [[0, 2, 0], [2, 1, 0], [3, 1, 0], [4, 2, 2],
		[6, 2, 0], [8, 2, 1], [10, 1, 0], [11, 1, 0], [12, 2, 2], [14, 2, 1]]},
	"ost_ruinen": {"klang": "ostinato", "noten": [[0, 2, 0], [2, 2, 3], [4, 1, 0], [5, 1, 0],
		[6, 2, 2], [8, 2, 0], [10, 2, 3], [12, 1, 0], [13, 1, 0], [14, 2, 2]]},
	"ost_welle": {"klang": "ostinato", "noten": [[0, 1, 0], [1, 1, 2], [2, 1, 3], [3, 1, 2],
		[4, 1, 0], [5, 1, 2], [6, 1, 3], [7, 1, 2], [8, 1, 0], [9, 1, 2], [10, 1, 3], [11, 1, 2],
		[12, 1, 0], [13, 1, 2], [14, 1, 4], [15, 1, 2]]},
	"ost_welle_tief": {"klang": "ostinato", "lage": -12, "noten": [[0, 2, 0], [2, 2, 2], [4, 2, 3],
		[6, 2, 2], [8, 2, 4], [10, 2, 2], [12, 2, 3], [14, 2, 2]]},
	"ost_tief": {"klang": "ostinato", "lage": -12, "noten": [[0, 3, 0], [3, 3, 0], [6, 2, 2],
		[8, 3, 0], [11, 3, 0], [14, 2, 1]]},
	"harfe_weit": {"klang": "harfe", "noten": [[0, 2, 0], [2, 2, 2], [4, 2, 4], [6, 2, 5],
		[8, 4, 4], [12, 4, 2]]},
	"harfe_bruch": {"klang": "harfe", "noten": [[0, 3, 0], [3, 3, 2], [6, 2, 3], [8, 3, 1],
		[11, 3, 3], [14, 2, 2]]},
	"laute_tanz2": {"klang": "laute", "noten": [[0, 3, 0], [3, 1, 2], [4, 2, [1, 2]], [8, 3, 0],
		[11, 1, 3], [12, 2, [1, 2]], [14, 2, 4]]},
	"laute_zupf2": {"klang": "laute", "noten": [[0, 4, 0], [4, 2, 2], [6, 2, 3], [8, 4, 1],
		[12, 2, 3], [14, 2, 2]]},
	"zupf_ruinen2": {"klang": "laute", "noten": [[0, 2, 0], [4, 2, 3], [6, 3, 2], [10, 3, 1],
		[13, 3, 2]]},
	"ost_galopp2": {"klang": "ostinato", "noten": [[0, 1, 0], [1, 1, 0], [2, 2, 2], [4, 1, 0],
		[5, 1, 0], [6, 2, 1], [8, 1, 0], [9, 1, 0], [10, 2, 2], [12, 2, 3], [14, 2, 2]]},
	"ost_gegen": {"klang": "ostinato", "noten": [[2, 2, 1], [6, 2, 2], [10, 2, 1], [13, 1, 2],
		[14, 2, 3]]},
	"pendel": {"klang": "tiefstreicher", "lage": -12, "noten": [[0, 6, 0], [6, 2, -1], [8, 8, 0]]},
	"tropfen": {"klang": "tropfen", "lage": 12, "zufall": 0.34},
	"tropfen_dicht": {"klang": "tropfen", "lage": 12, "zufall": 0.6},
}

## Bassfiguren: [Start, Dauer, Ton] mit 0 = Grundton, 1 = Terz, 2 = Quinte,
## 3 = Oktave.
const BAESSE := {
	"lang": {"klang": "bass", "noten": [[0, 16, 0]]},
	"grund": {"klang": "bass", "noten": [[0, 10, 0], [10, 6, 0]]},
	"halb": {"klang": "bass", "noten": [[0, 8, 0], [8, 8, 2]]},
	"wandernd": {"klang": "zupfbass", "noten": [[0, 4, 0], [4, 4, 1], [8, 4, 2], [12, 4, 3]]},
	"puls": {"klang": "bass_puls", "noten": [[0, 2, 0], [2, 2, 0], [4, 2, 0], [6, 2, 3], [8, 2, 0],
		[10, 2, 0], [12, 2, 0], [14, 2, 2]]},
	"oktave": {"klang": "bass_puls", "noten": [[0, 2, 0], [2, 2, 3], [4, 2, 0], [6, 2, 3],
		[8, 2, 0], [10, 2, 3], [12, 2, 0], [14, 2, 3]]},
	"galopp": {"klang": "bass_puls", "noten": [[0, 3, 0], [3, 1, 0], [4, 2, 0], [6, 2, 0],
		[8, 3, 0], [11, 1, 0], [12, 2, 2], [14, 2, 3]]},
}

## Schlagmuster je Takt (16 Zeichen: X betont, x normal, o leise). "fuellung"
## ersetzt im 8. Takt die genannten Stimmen.
const SCHLAEGE := {
	"markt": {"rahmen": "x.......o.x.....", "tamburin": "....x.......x..o"},
	"markt_b": {"rahmen": "x.........o.....", "tamburin": "..o...o...o...o."},
	"hand": {"rahmen": "x.....o...x.....", "tom": "..............o.", "tamburin": "....o.......o..."},
	"ritual": {"boom": "x...............", "rahmen": "......o.x.....o.",
		"fuellung": {"tom": "............x.x."}},
	"ritual_b": {"boom": "x.......o.......", "rahmen": "..o...o.x.o...o.",
		"fuellung": {"tom": "........x.x.x.xx"}},
	"herz": {"boom": "x..o............"},
	"herz_b": {"boom": "x..o....x..o....", "fuellung": {"tom": "........o.o.x.x."}},
	"fanfare": {"snare": "o.o.....o.o.oooo", "boom": "x..............."},
	"kampf": {"kick": "x.....x.x.x.....", "snare": "....X.......X...", "hut": "x.o.x.o.x.o.x.o.",
		"fuellung": {"snare": "....X...x.x.xxXX", "tom": "........x.x.x..."}},
	"kampf_halb": {"kick": "x.........x.....", "snare": "........X.......", "hut": "x.x.x.x.x.x.x.x.",
		"fuellung": {"tom": "........x.xxx.xX"}},
	"kampf_tief": {"kick": "x.....x.x.......", "snare": "....X.......X...", "tom": "..o.......o...o.",
		"hut": "o...o...o...o...", "fuellung": {"tom": "........x.x.xxXX"}},
	"kampf_ruinen": {"kick": "x.....x...x.....", "snare": "....x.......x...",
		"rahmen": "..o.o...o.o...oo", "tamburin": "x.o.x.o.x.o.x.o.",
		"fuellung": {"snare": "....x...o.o.xxxx"}},
	"boss": {"kick": "x.o...x.x.o...o.", "snare": "....x.......x...", "boom": "x.......o.......",
		"hut": "x.o.x.o.x.o.x.o.", "fuellung": {"tom": "........x.x.xxXX", "snare": "....X...o.o.oooo"}},
	"boss_halb": {"kick": "x...o...x...o...", "snare": "........x.......", "boom": "x...............",
		"tom": "..............oo", "fuellung": {"tom": "........x.xxxxXX"}},
}

## Lautstärke-Bogen über eine Achttakt-Phrase.
const PHRASE: Array[float] = [0.92, 0.95, 0.98, 1.0, 0.94, 0.97, 1.04, 1.0]

var enabled := true

var _tracks: Dictionary = {}
var _current: StringName = &""
var _thread: Thread
var _player_a: AudioStreamPlayer
var _player_b: AudioStreamPlayer
var _use_a := true
var _fade_a: Tween
var _fade_b: Tween
var _abbrechen := false
## Für diesen Track läuft gerade sein Ersatz (ERSATZ), weil er noch rendert.
var _ersatz_fuer: StringName = &""
## Gemerkte Stelle je Stück (Sekunden) — unter dem Namen des Stücks, das
## wirklich lief (bei einem Ersatz also dessen Name).
var _positionen: Dictionary = {}
## Welches Stück jeder der beiden Player gerade spielt.
var _spielt_a: StringName = &""
var _spielt_b: StringName = &""
## Ducken: laufende Blende, ihr Ziel und bis wann es gilt.
var _duck_tween: Tween
var _duck_ziel := 0.0
var _duck_bis_ms := 0
var _duck_halten_ms := 0

# Arbeitsdaten des laufenden Renderns (nur ein Stück zur Zeit). Die Puffer
# halten je Element zwei Stereo-Frames: (L0, R0, L1, R1).
var _nah := PackedVector4Array()
var _fern := PackedVector4Array()
var _cache: Dictionary = {}
var _cache_groesse := 0
## Zufall des Spiels (Betonung, Einsatz) und der Klangerzeugung (Phasen,
## Rauschen; je Note neu gesetzt, also unabhängig von der Reihenfolge).
var _rng := RandomNumberGenerator.new()
var _rng_klang := RandomNumberGenerator.new()
## Beim Rendern: Frame, an dem der Loop neu beginnt (ein Vorspann davor wird
## beim Überlauf am Ende übersprungen).
var _loop_anfang := 0
var _gegen_ton := 64
## Frame je Sechzehntel (Tempo mit Freiheit am Phrasenende).
var _zeit := PackedFloat64Array()
## Reihum-Zähler der Fassungen und rohe Schläge des laufenden Stücks.
var _zaehler: Dictionary = {}
var _roh: Dictionary = {}
## Wellentabellen (über alle Stücke hinweg wiederverwendet).
var _tabellen: Dictionary = {}
var _sinus := PackedFloat32Array()
var _atem := PackedFloat32Array()


func _ready() -> void:
	# Eigener Bus "Musik" (Lautstärke in den Optionen), an den Master geroutet.
	if AudioServer.get_bus_index(BUS) == -1:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, BUS)
	var settings := get_node_or_null(^"/root/Settings")
	if settings != null:
		settings.apply_music_volume()
	_duck_effekt()
	_player_a = _make_player()
	_player_b = _make_player()
	_thread = Thread.new()
	_thread.start(_render_all)


func _exit_tree() -> void:
	_abbrechen = true
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()


func _make_player() -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = BUS
	player.volume_db = SILENT_DB
	add_child(player)
	return player


## Track wechseln (weicher Crossfade). Gleicher Track = weiterlaufen lassen.
## Noch nicht gerenderte Tracks starten automatisch, sobald sie fertig sind.
func play(track: StringName, fade := FADE_TIME) -> void:
	if not enabled or track == _current:
		return
	_current = track
	_ersatz_fuer = &""
	if not _tracks.has(track):
		# Später gerenderte Varianten: bis dahin der Grund-Track (kein
		# Wechsel mitten im Kampf, der echte Track kommt beim nächsten Mal).
		var ersatz: StringName = ERSATZ.get(track, &"")
		if _tracks.has(ersatz):
			_ersatz_fuer = track
			_starten(ersatz, fade)
			return
		_fade_out(_aktiver_player(), fade)
		return
	_starten(track, fade)


## `name` = das Stück, das wirklich erklingt (Schlüssel in _tracks).
func _starten(name: StringName, fade: float) -> void:
	var incoming := _player_b if _use_a else _player_a
	var outgoing := _player_a if _use_a else _player_b
	_use_a = not _use_a
	# Blendet der einlaufende Player selbst noch aus (schnelle Rückkehr), zählt
	# seine jetzige Stelle: play() überschreibt sie gleich.
	_position_merken(incoming)
	incoming.stream = _tracks[name]
	incoming.volume_db = SILENT_DB
	incoming.play(start_position(name))
	if incoming == _player_a:
		_spielt_a = name
	else:
		_spielt_b = name
	_tween_setzen(incoming, create_tween().set_ignore_time_scale(true))
	_tween_von(incoming).tween_property(incoming, "volume_db", 0.0, fade) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_fade_out(outgoing, fade)


## Startstelle eines Stücks in Sekunden: Erkundungsstücke an der gemerkten
## Stelle (auf die Länge begrenzt), alle anderen bei 0. Stücke mit Vorspann
## (loop_begin > 0, die Fanfare) setzen nie fort — sonst fiele er weg.
func start_position(name: StringName) -> float:
	var stream: AudioStreamWAV = _tracks.get(name)
	if stream == null or name not in FORTSETZEN or stream.loop_begin > 0:
		return 0.0
	var laenge := stream.get_length()
	if laenge <= 0.0:
		return 0.0
	return fposmod(float(_positionen.get(name, 0.0)), laenge)


## Stelle des Stücks merken, das `player` gerade spielt (vor dem Ausblenden
## bzw. bevor er ein neues Stück bekommt).
func _position_merken(player: AudioStreamPlayer) -> void:
	var name := _spielt_a if player == _player_a else _spielt_b
	if player.playing and name != &"":
		_positionen[name] = player.get_playback_position()


func stop() -> void:
	_current = &""
	_ersatz_fuer = &""
	_fade_out(_player_a)
	_fade_out(_player_b)


func current() -> StringName:
	return _current


## Musik kurz um `db` absenken und nach etwa `dauer` Sekunden weich wieder
## anheben, damit ein wichtiger Effekt darüber zu hören ist. Überlappende
## Aufrufe: die tiefere Absenkung und das spätere Ende gelten.
func ducken(db: float = -6.0, dauer: float = 0.6) -> void:
	if db >= 0.0 or dauer <= 0.0 or not is_inside_tree():
		return
	var effekt := _duck_effekt()
	if effekt == null:
		return
	var jetzt := Time.get_ticks_msec()
	if _duck_tween != null and _duck_tween.is_valid():
		# Nur solange die Absenkung noch gehalten wird, gilt ihre volle Tiefe;
		# beim Zurückkehren zählt der Stand, an dem die Musik gerade ist.
		db = minf(db, _duck_ziel if jetzt < _duck_halten_ms else effekt.volume_db)
		if jetzt < _duck_bis_ms:
			dauer = maxf(dauer, (_duck_bis_ms - jetzt) / 1000.0)
		_duck_tween.kill()
	_duck_ziel = maxf(db, -40.0)
	_duck_bis_ms = jetzt + int(dauer * 1000.0)
	_duck_halten_ms = jetzt + int((DUCK_ANSATZ + dauer * 0.4) * 1000.0)
	_duck_tween = create_tween()
	# Läuft auch hinter pausierenden Fenstern und unabhängig vom Kampftempo,
	# sonst bliebe die Musik unten hängen bzw. käme zu früh zurück.
	_duck_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	_duck_tween.tween_property(effekt, "volume_db", _duck_ziel, DUCK_ANSATZ)
	_duck_tween.tween_interval(dauer * 0.4)
	_duck_tween.tween_property(effekt, "volume_db", 0.0, dauer * 0.6) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Der Verstärker fürs Ducken auf dem Musik-Bus (einmal angelegt).
func _duck_effekt() -> AudioEffectAmplify:
	var bus := AudioServer.get_bus_index(BUS)
	if bus < 0:
		return null
	for i in AudioServer.get_bus_effect_count(bus):
		var effekt := AudioServer.get_bus_effect(bus, i)
		if effekt is AudioEffectAmplify and effekt.resource_name == DUCK_NAME:
			return effekt
	var neu := AudioEffectAmplify.new()
	neu.resource_name = DUCK_NAME
	AudioServer.add_bus_effect(bus, neu)
	return neu


## Track für ein Biom (Enums.Biome) — fällt auf "wald" zurück.
static func biom_track(biome: int) -> StringName:
	match biome:
		Enums.Biome.CAVE:
			return &"hoehle"
		Enums.Biome.RUINS:
			return &"ruinen"
		Enums.Biome.CRYPT:
			return &"krypta"
		Enums.Biome.INFERNAL:
			return &"hoelle"
	return &"wald"


## Kampf-Track für ein Biom (Wald: der Grund-Kampftrack).
static func kampf_track(biome: int) -> StringName:
	match biome:
		Enums.Biome.CAVE:
			return &"kampf_hoehle"
		Enums.Biome.RUINS:
			return &"kampf_ruinen"
		Enums.Biome.CRYPT:
			return &"kampf_krypta"
		Enums.Biome.INFERNAL:
			return &"kampf_hoelle"
	return &"kampf"


## Musik einer Dungeon-Ebene: Biom-Track; Boss-Ebene eigene Stimmung,
## nach dem Bosssieg läuft dort der Sieg-Track weiter.
static func ebenen_track(biome: int, boss_ebene: bool, boss_besiegt: bool) -> StringName:
	if boss_ebene:
		return &"sieg" if boss_besiegt else &"boss_ebene"
	return biom_track(biome)


## Der gerade spielende Player: _starten nimmt bei _use_a == true Player B
## und kippt _use_a danach — B läuft also, wenn _use_a false ist.
func _aktiver_player() -> AudioStreamPlayer:
	return _player_b if not _use_a else _player_a


func _tween_setzen(player: AudioStreamPlayer, tween: Tween) -> void:
	var alt := _fade_a if player == _player_a else _fade_b
	if alt != null and alt.is_valid():
		alt.kill()
	if player == _player_a:
		_fade_a = tween
	else:
		_fade_b = tween


func _tween_von(player: AudioStreamPlayer) -> Tween:
	return _fade_a if player == _player_a else _fade_b


func _fade_out(player: AudioStreamPlayer, fade := FADE_TIME) -> void:
	if not player.playing:
		return
	# Die Stelle vom Beginn des Ausblendens: beim Fortsetzen erklingt der
	# ausgeblendete Rest noch einmal in voller Lautstärke.
	_position_merken(player)
	_tween_setzen(player, create_tween().set_ignore_time_scale(true))
	var tween := _tween_von(player)
	tween.tween_property(player, "volume_db", SILENT_DB, fade)
	tween.tween_callback(player.stop)


# --- Rendern (Hintergrund-Thread) ---------------------------------------------

## Ersatz, solange eine spät gerenderte Variante noch nicht fertig ist.
const ERSATZ := {&"kampf_hoehle": &"kampf", &"kampf_ruinen": &"kampf", &"kampf_krypta": &"kampf",
	&"boss_ebene": &"krypta", &"kampf_hoelle": &"kampf", &"hoelle": &"krypta"}

## Reihenfolge = Wichtigkeit: was beim Start zuerst gebraucht wird, zuerst.
const RENDER_REIHENFOLGE: Array[StringName] = [&"menu", &"stadt", &"wald", &"kampf",
	&"sieg", &"niederlage", &"hoehle", &"ruinen", &"krypta", &"boss", &"boss_ebene",
	&"kampf_hoehle", &"kampf_ruinen", &"kampf_krypta", &"hoelle", &"kampf_hoelle"]


func _render_all() -> void:
	for name in RENDER_REIHENFOLGE:
		if _abbrechen:
			return
		var stream: AudioStreamWAV
		if name == &"sieg":
			stream = render_sieg()
		elif name == &"niederlage":
			stream = render_niederlage()
		elif name == RENDER_REIHENFOLGE[0]:
			# Das erste Stück soll schnell erklingen: zunächst nur seine ersten
			# beiden Teile, die lange Fassung folgt am Schluss.
			stream = render_partitur(kurzfassung(PARTITUREN[name]))
		else:
			stream = render_partitur(PARTITUREN[name])
		if stream != null:
			call_deferred("_on_rendered", name, stream)
	var lang: AudioStreamWAV = null
	if not _abbrechen:
		lang = render_partitur(PARTITUREN[RENDER_REIHENFOLGE[0]])
	if lang != null:
		call_deferred("_on_rendered", RENDER_REIHENFOLGE[0], lang)


## Die ersten beiden Teile einer Partitur.
static func kurzfassung(p: Dictionary) -> Dictionary:
	var kurz := p.duplicate()
	kurz["form"] = String(p["form"]).left(2)
	kurz["satz"] = (p["satz"] as Array).slice(0, 2)
	return kurz


func _on_rendered(name: StringName, stream: AudioStreamWAV) -> void:
	# Die lange Fassung ersetzt die kurze erst beim nächsten Wechsel: Läuft die
	# kurze gerade, spielt sie ungestört weiter.
	var neu := not _tracks.has(name)
	_tracks[name] = stream
	if neu and _current == name and _ersatz_fuer != name:
		_current = &""  # play() soll den Wechsel wirklich ausführen
		play(name)
	elif neu and _ersatz_fuer != _current and not _tracks.has(_current) \
			and ERSATZ.get(_current, &"") == name:
		# Verlangt war eine Variante, die noch rendert: jetzt ist ihr Ersatz da.
		_ersatz_fuer = _current
		_starten(name, FADE_TIME)


func render_sieg() -> AudioStreamWAV:
	return render_partitur(SIEG)


func render_niederlage() -> AudioStreamWAV:
	return render_partitur(NIEDERLAGE)


# --- Komposition ----------------------------------------------------------------

## Rendert eine komplette Partitur zu einem nahtlosen Stereo-Loop. Liefert
## null, wenn das Rendern beim Beenden abgebrochen wurde.
func render_partitur(p: Dictionary) -> AudioStreamWAV:
	var sechzehntel := 60.0 / float(p["bpm"]) / 4.0
	var form := String(p["form"])
	var vorspann := int(p.get("vorspann", 0))
	# Mit Vorspann steht die Schleife zweimal im Puffer und wiederholt wird die
	# zweite: Ihr Anfang trägt den Ausklang ihres eigenen Endes (der erste
	# Durchgang den der Fanfare), so gibt es an der Naht keinen Sprung.
	var folge := range(form.length())
	if vorspann > 0:
		folge.append_array(range(vorspann, form.length()))
	var loop_takt := 0
	var teile: Array = []  # Takte je Teil
	var takte := 0
	for k in folge.size():
		if vorspann > 0 and k == form.length():
			loop_takt = takte
		teile.append(String(p["akkorde"][form[folge[k]]]).split(" ", false).size())
		takte += teile[k]
	var bpm := float(p["bpm"])
	_tempo_bauen(teile, sechzehntel, float(p.get("freiheit", 0.045 if bpm < 100.0 else 0.012)))
	# Vielfache von 8 Frames: der Hall rechnet in Blöcken dieser Länge.
	var n := _t(takte * 16)
	n -= n % 8
	_loop_anfang = _t(loop_takt * 16)
	_loop_anfang -= _loop_anfang % 8
	_nah = PackedVector4Array()
	_nah.resize(n >> 1)
	_fern = PackedVector4Array()
	_fern.resize(n >> 1)
	_cache = {}
	_cache_groesse = 0
	_roh = {}
	_zaehler = {}
	_rng.seed = int(p["seed"])
	_gegen_ton = 64
	var takt := 0
	for pos: int in folge:
		# Beide Durchgänge der Schleife sollen Ton für Ton gleich sein.
		if vorspann > 0 and pos == vorspann:
			_rng.seed = int(p["seed"]) + 1
			_gegen_ton = 64
			_zaehler = {}
		var teil := form[pos]
		var akkorde := String(p["akkorde"][teil]).split(" ", false)
		_abschnitt(p, p["satz"][pos], akkorde, takte_lesen(p["melodie"][teil]), takt, sechzehntel)
		takt += akkorde.size()
		if _abbrechen:
			break
	_cache = {}
	_roh = {}
	var stream: AudioStreamWAV = null
	if not _abbrechen:
		stream = _mastern(p, sechzehntel)
	_nah = PackedVector4Array()
	_fern = PackedVector4Array()
	return stream


## Melodietext » je Takt {"noten": [[Start, Dauer, Stufe, Halbton]], "laenge"}.
static func takte_lesen(text: String) -> Array:
	var takte: Array = []
	for takt in text.split("|"):
		var noten: Array = []
		var start := 0
		for wort in takt.split(" ", false):
			var teile := wort.split(":")
			var stufe := teile[0]
			var dauer := int(teile[1])
			if stufe != "r":
				var halbton := 0
				if stufe.ends_with("+"):
					halbton = 1
					stufe = stufe.left(-1)
				elif stufe.ends_with("-"):
					halbton = -1
					stufe = stufe.left(-1)
				noten.append([start, dauer, int(stufe), halbton])
			start += dauer
		takte.append({"noten": noten, "laenge": start})
	return takte


## "name[+-Halbtöne][*Lautstärke] …" » [[name, lage, laut], …]
static func stimmen_lesen(text: String) -> Array:
	var stimmen: Array = []
	for wort in text.split(" ", false):
		var laut := 1.0
		var stern := wort.find("*")
		if stern >= 0:
			laut = float(wort.substr(stern + 1))
			wort = wort.left(stern)
		var lage := 0
		var zeichen := maxi(wort.find("+"), wort.find("-"))
		if zeichen >= 0:
			lage = int(wort.substr(zeichen))
			wort = wort.left(zeichen)
		stimmen.append([wort, lage, laut])
	return stimmen


## "8M" » {"ton": 8, "toene": [0, 4, 7]}
static func akkord_lesen(text: String) -> Dictionary:
	return {"ton": int(text.left(-1)), "toene": AKKORD_ARTEN[text.right(1)]}


## Ton in die Oktave ab `unten` legen.
static func _falten(ton: int, unten: int) -> int:
	return unten + posmod(ton - unten, 12)


## Ton einer Tonleiterstufe (darf negativ/über 6 sein — Oktaven werden umgerechnet).
static func _stufe(grund: int, leiter: Array, stufe: int) -> int:
	var oktave := floori(stufe / 7.0)
	return grund + leiter[posmod(stufe, 7)] + 12 * oktave


## Ein Teil der Form (meist acht Takte) in der Besetzung `satz`.
func _abschnitt(p: Dictionary, satz: Dictionary, akkorde: PackedStringArray, melodie: Array,
		erster_takt: int, s: float) -> void:
	var grund := int(p["grund"])
	var leiter: Array = MODI[p["modus"]]
	var dyn := float(satz.get("dyn", 1.0))
	var gegen := stimmen_lesen(satz.get("gegen", ""))
	var figuren := stimmen_lesen(satz.get("figur", ""))
	# "pause": je Stimme die Takte, in denen sie schweigt (Luft holen, Aufbau).
	var pause: Dictionary = satz.get("pause", {})
	var je_takt: Array = []
	for akkord in akkorde:
		var teile := akkord.split("+")
		je_takt.append([akkord_lesen(teile[0]), akkord_lesen(teile[teile.size() - 1])])
	_flaechen(stimmen_lesen(satz.get("flaeche", "")), je_takt, grund, erster_takt, dyn,
		pause.get("flaeche", []))
	_melodie(stimmen_lesen(satz.get("lead", "")), melodie, grund, leiter, erster_takt, dyn,
		satz.get("verziert", false))
	for b in akkorde.size():
		if _abbrechen:
			return
		var takt := erster_takt + b
		var halbe: Array = je_takt[b]
		var laut := dyn * PHRASE[b % PHRASE.size()]
		if not gegen.is_empty() and b not in pause.get("gegen", []):
			_gegenstimme(gegen, halbe, melodie[b]["noten"], grund, leiter, takt, laut,
				satz.get("bewegt", false))
		if b not in pause.get("figur", []):
			for figur in figuren:
				_figur(FIGUREN[figur[0]], halbe, grund, takt, float(figur[2]) * laut)
		if satz.has("bass") and b not in pause.get("bass", []):
			_bass(BAESSE[satz["bass"]], halbe, grund, takt, laut)
		if satz.has("schlag") and b in satz.get("schlag_takte", [0, 1, 2, 3, 4, 5, 6, 7]) \
				and b not in pause.get("schlag", []):
			_schlagwerk(SCHLAEGE[satz["schlag"]], takt, b % 8 == 7, laut)
		if satz.has("pauke") and b in satz.get("pauke_takte", [0, 1, 2, 3, 4, 5, 6, 7]):
			var muster := String(satz["pauke"])
			for schritt in 16:
				var zeichen := muster[schritt]
				if zeichen != ".":
					var a: Dictionary = halbe[0 if schritt < 8 else 1]
					_trommel("pauke", _falten(grund + int(a["ton"]), 38),
						_t(takt * 16 + schritt), _anschlag(zeichen) * laut * _rng.randf_range(0.9, 1.08))
		if b in satz.get("toll", []):
			_note("toll", _falten(grund + int(halbe[0]["ton"]), 57), _t(takt * 16), 4.5, laut)
	if satz.get("becken", false):
		_trommel("becken", 0, _t(erster_takt * 16), dyn)
	if satz.get("schwellen", false):
		var letzter := (erster_takt + akkorde.size() - 1) * 16
		_legen(_cache_holen("schwellen|%d" % int(16.0 * s * 1000.0),
			func() -> PackedVector4Array: return _stereo(_schlag("schwellen", 0, 16.0 * s),
				TROMMELN["schwellen"]["pan"])), _t(letzter), TROMMELN["schwellen"]["gain"] * dyn, false)


## Flächen: Töne, die der nächste Akkord auch hat, werden übergebunden statt neu
## angesetzt (höchstens zwei Takte, dann neuer Bogen). Jeder Spieler
## setzt für sich ein — nie alle auf denselben Schlag.
func _flaechen(stimmen: Array, je_takt: Array, grund: int, erster_takt: int, dyn: float,
		stumm: Array) -> void:
	for stimme in stimmen:
		if _abbrechen:
			return
		var unten := 55 if String(stimme[0]).begins_with("chor") else 50
		var offen := {}  # Ton » Halbtakt, in dem er begann
		var halbtakte := je_takt.size() * 2
		for h in halbtakte + 1:
			var toene := {}
			if h < halbtakte and (h / 2) not in stumm:
				var a: Dictionary = je_takt[h / 2][h % 2]
				for intervall in a["toene"]:
					toene[_falten(grund + int(a["ton"]) + intervall, unten) + int(stimme[1])] = true
			for ton: int in offen.keys():
				var start: int = offen[ton]
				if not toene.has(ton) or h % 4 == 0:
					offen.erase(ton)
					var schritt := (erster_takt * 2 + start) * 8
					var frame := _einsatz(KLAENGE[stimme[0]], schritt, start == 0)
					var dauer := (_t((erster_takt * 2 + h) * 8) - _t(schritt)) / float(MIX_RATE) + 0.06
					var laut := float(stimme[2]) * dyn * PHRASE[(start / 2) % PHRASE.size()] \
						* _rng.randf_range(0.9, 1.08)
					_note(stimme[0], ton, frame, dauer, laut,
						clampf((ton - int(stimme[1]) - unten - 5.0) / 9.0, -0.6, 0.6))
			for ton: int in toene:
				if not offen.has(ton):
					offen[ton] = h


## Einsatz eines Spielers: leicht vor oder nach dem Schlag, je Instrument.
## `anfang`: nie vor dem Schlag (sonst fehlte am Loop-Anfang der Ansatz).
func _einsatz(k: Dictionary, schritt: int, anfang: bool) -> int:
	var versatz := float(k.get("spaet", 0.0)) + _rng.randf_range(-1.0, 1.0) * float(k.get("streu", 0.006))
	var frame := _t(schritt)
	if anfang:
		versatz = maxf(versatz, 0.0)
	return maxi(0, frame + int(versatz * MIX_RATE))


## Melodie "von Hand": Phrasen schwellen an und ab, hohe Töne tragen etwas mehr,
## Bläser atmen am Phrasenende, gebundene Töne gleiten vom vorigen herüber, in
## Wiederholungen kommen Vorschläge dazu.
func _melodie(stimmen: Array, melodie: Array, grund: int, leiter: Array, erster_takt: int,
		dyn: float, verziert: bool) -> void:
	if stimmen.is_empty():
		return
	var noten: Array = []  # [Schritt, Länge, Ton, Stufe]
	for b in melodie.size():
		for n: Array in melodie[b]["noten"]:
			noten.append([b * 16 + int(n[0]), int(n[1]), _stufe(grund + 12, leiter, n[2]) + int(n[3]),
				int(n[2])])
	for i in noten.size():
		var start: int = noten[i][0]
		var laenge: int = noten[i][1]
		var ton: int = noten[i][2]
		var ende := start + laenge
		var betont := 1.0 if start % 8 == 0 else (0.95 if start % 4 == 0 else 0.9)
		var bogen: float = [0.92, 1.0, 1.08, 0.95][(start / 16) % 4]
		var hoehe := clampf((ton - grund - 19) / 24.0, -0.5, 0.5)
		var vel := dyn * betont * bogen * (1.0 + 0.14 * hoehe) * _rng.randf_range(0.9, 1.1)
		var anschlag := 0 if vel < 0.93 else (1 if vel < 1.07 else 2)
		# Gebunden: schließt an, kleiner Schritt, keine neue Halbphrase.
		var von := 0
		if i > 0 and start % 64 != 0 and int(noten[i - 1][0]) + int(noten[i - 1][1]) == start \
				and absi(int(noten[i - 1][2]) - ton) <= 4:
			von = int(noten[i - 1][2]) - ton
		var atmen := ende % 64 == 0 or i == noten.size() - 1
		var vorschlag := verziert and laenge >= 4 and von == 0 and start % 64 != 0 and _rng.randf() < 0.45
		var oben := _stufe(grund + 12, leiter, int(noten[i][3]) + 1)
		var schritt := erster_takt * 16 + start
		if _abbrechen:
			return
		for stimme in stimmen:
			var k: Dictionary = KLAENGE[stimme[0]]
			var bindet: bool = k.get("legato", false)
			var frame := _einsatz(k, schritt, start % 16 == 0)
			var dauer := (_t(erster_takt * 16 + ende) - _t(schritt)) / float(MIX_RATE)
			dauer *= (0.86 if bindet else 0.92) if atmen else 0.99
			var laut := float(stimme[2]) * vel
			var gleit := von if bindet else 0
			if vorschlag and bindet:
				_note(stimme[0], oben + int(stimme[1]), frame - int(0.075 * MIX_RATE), 0.08, laut * 0.6, 99.0,
					anschlag)
				gleit = oben - ton
			_note(stimme[0], ton + int(stimme[1]), frame, dauer, laut, 99.0, anschlag, gleit)


## Gegenstimme: Akkordtöne in Mittellage, möglichst nah am vorigen Ton, unter
## der Melodie und nicht mit ihr in Oktaven. `bewegt`: Viertel mit
## Durchgangstönen statt halber Noten.
func _gegenstimme(stimmen: Array, halbe: Array, noten: Array, grund: int, leiter: Array,
		takt: int, laut: float, bewegt: bool) -> void:
	for h in 2:
		var melodie := -1
		for note in noten:
			if int(note[0]) <= h * 8 and h * 8 < int(note[0]) + int(note[1]):
				melodie = _stufe(grund + 12, leiter, note[2]) + int(note[3])
		var a: Dictionary = halbe[h]
		var bester := _gegen_ton
		var beste_kosten := INF
		for intervall in a["toene"]:
			var tief: int = _falten(grund + int(a["ton"]) + intervall, 55)
			for ton: int in [tief, tief + 12]:
				var kosten := float(absi(ton - _gegen_ton)) + (2.0 if ton == _gegen_ton else 0.0) \
					+ maxf(0.0, ton - 69.0)
				if melodie >= 0:
					kosten += 6.0 if posmod(ton - melodie, 12) == 0 else 0.0
					kosten += 4.0 if ton >= melodie else 0.0
				if kosten < beste_kosten:
					beste_kosten = kosten
					bester = ton
		_gegen_ton = bester
		var folge: Array = [bester]
		if bewegt:
			var richtung := 1 if _rng.randf() < 0.5 else -1
			var nachbar := bester
			for weite in [1, 2, 3]:
				if posmod(bester + richtung * weite - grund, 12) in leiter:
					nachbar = bester + richtung * weite
					break
			folge = [bester, nachbar]
		var laenge := 8 / folge.size()
		for i in folge.size():
			var schritt := takt * 16 + h * 8 + i * laenge
			var dauer := (_t(schritt + laenge) - _t(schritt)) / float(MIX_RATE) * 0.99
			var staerke := laut * _rng.randf_range(0.9, 1.08) * (1.0 if i == 0 else 0.85)
			for stimme in stimmen:
				_note(stimme[0], int(folge[i]) + int(stimme[1]),
					_einsatz(KLAENGE[stimme[0]], schritt, h == 0 and i == 0), dauer, float(stimme[2]) * staerke,
					99.0, 1, int(folge[0]) - int(folge[i]) if i > 0 else 0)


func _figur(figur: Dictionary, halbe: Array, grund: int, takt: int, laut: float) -> void:
	var klang := String(figur["klang"])
	var k: Dictionary = KLAENGE[klang]
	var lage := int(figur.get("lage", 0))
	if figur.has("zufall"):
		for schritt in 8:
			var a: Dictionary = halbe[0 if schritt < 4 else 1]
			var wahl := _rng.randi_range(0, a["toene"].size() - 1)
			var seite := _rng.randi_range(0, 3)
			if _rng.randf() < float(figur["zufall"]):
				var ton: int = _falten(grund + int(a["ton"]) + a["toene"][wahl], 60) + lage
				_note(klang, ton, _t(takt * 16 + schritt * 2 + _rng.randf_range(0.0, 0.7)), 0.5,
					laut * _rng.randf_range(0.5, 1.0), [-0.7, -0.3, 0.35, 0.75][seite])
		return
	for note in figur["noten"]:
		var schritt: int = note[0]
		var schwach := schritt % 8 != 0
		# Ab und zu lässt der Spieler einen leichten Ton aus.
		if _rng.randf() < 0.05 and schwach:
			continue
		var a: Dictionary = halbe[0 if schritt < 8 else 1]
		var wurzel := _falten(grund + int(a["ton"]), 53) + lage
		var indizes: Array = note[2] if note[2] is Array else [note[2]]
		var global := takt * 16 + schritt
		var frame := _einsatz(k, global, schritt == 0)
		var staerke := laut * _betonung(schritt) * _rng.randf_range(0.82, 1.14)
		var anschlag := 0 if staerke < 0.75 else (1 if staerke < 0.95 else 2)
		var dauer := (_t(global + int(note[1])) - _t(global)) / float(MIX_RATE) * 0.94
		for j in indizes.size():
			var i: int = indizes[j]
			var ton := wurzel + 1
			if i >= 0:
				ton = wurzel + int(a["toene"][i % 3]) + 12 * (i / 3)
			var pan := float(k["pan"])
			if String(k["art"]) == "zupf":
				pan = -0.55 + 0.22 * clampi(i, 0, 5)
			# Zusammen angeschlagene Saiten erklingen kurz nacheinander.
			_note(klang, ton, frame + j * _rng.randi_range(180, 380), dauer, staerke, pan, anschlag)


func _bass(figur: Dictionary, halbe: Array, grund: int, takt: int, laut: float) -> void:
	var k: Dictionary = KLAENGE[figur["klang"]]
	for note in figur["noten"]:
		var schritt: int = note[0]
		var a: Dictionary = halbe[0 if schritt < 8 else 1]
		var wurzel := _falten(grund + int(a["ton"]), 33)
		var ton: int = wurzel + [0, a["toene"][1], a["toene"][2], 12][note[2]]
		var global := takt * 16 + schritt
		var staerke := laut * _betonung(schritt) * _rng.randf_range(0.9, 1.08)
		_note(figur["klang"], ton, _einsatz(k, global, schritt == 0),
			(_t(global + int(note[1])) - _t(global)) / float(MIX_RATE) * 0.94, staerke, 99.0,
			0 if staerke < 0.75 else (1 if staerke < 0.95 else 2))


func _schlagwerk(muster: Dictionary, takt: int, fuellung: bool, laut: float) -> void:
	var stimmen := muster.duplicate()
	stimmen.erase("fuellung")
	if fuellung:
		stimmen.merge(muster.get("fuellung", {}), true)
	for name: String in stimmen:
		var zeile := String(stimmen[name])
		# Leise Zwischenschläge, wie sie ein Trommler nebenbei spielt.
		var geister := name == "snare" or name == "rahmen" or name == "tom"
		for schritt in 16:
			var zeichen := zeile[schritt]
			var staerke := 0.0
			if zeichen != ".":
				staerke = _anschlag(zeichen) * _rng.randf_range(0.8, 1.15)
				if zeichen == "o" and name == "hut" and _rng.randf() < 0.12:
					continue
			elif geister and schritt % 4 != 0 and _rng.randf() < 0.04:
				staerke = _rng.randf_range(0.15, 0.28)
			else:
				continue
			# Toms laufen in der Füllung abwärts.
			var ton := 50 - (schritt - 8) / 2 if name == "tom" else 0
			var frame := _t(takt * 16 + schritt) + _rng.randi_range(-110, 110)
			_trommel(name, ton, maxi(_t(takt * 16), frame), staerke * laut)


static func _anschlag(zeichen: String) -> float:
	return 1.0 if zeichen == "X" else (0.75 if zeichen == "x" else 0.4)


static func _betonung(schritt: int) -> float:
	if schritt % 8 == 0:
		return 1.0
	if schritt % 4 == 0:
		return 0.9
	return 0.8 if schritt % 2 == 0 else 0.7


# --- Tempo ----------------------------------------------------------------------

## Frame je Sechzehntel des ganzen Stücks. Nicht vom Metronom: Am Ende einer
## Phrase wird breiter (ruhige Stücke deutlich, Kampf kaum), danach setzt es
## wieder an, und von Takt zu Takt atmet das Tempo ein wenig. `teile`: Takte je
## Formteil.
func _tempo_bauen(teile: Array, sechzehntel: float, freiheit: float) -> void:
	_zeit = PackedFloat64Array([0.0])
	var frames := sechzehntel * MIX_RATE
	var jetzt := 0.0
	for takte: int in teile:
		for b in takte:
			for schritt in 16:
				var x := schritt / 16.0
				var faktor := 1.0 + freiheit * 0.22 * sin(b * 1.7 + 0.5)
				if b % 8 == 7:
					faktor += freiheit * 2.2 * x * x
				elif b % 8 == 3:
					faktor += freiheit * 0.8 * x * x
				elif b % 8 == 0 and schritt < 4:
					faktor += freiheit * 0.5 * (1.0 - schritt / 4.0)
				jetzt += frames * faktor
				_zeit.append(jetzt)


## Frame der Stelle `schritt` (Sechzehntel ab Stückbeginn, auch gebrochen).
func _t(schritt: float) -> int:
	var i := clampi(int(schritt), 0, _zeit.size() - 2)
	return int(_zeit[i] + (_zeit[i + 1] - _zeit[i]) * (schritt - i))


# --- Noten setzen -----------------------------------------------------------------

## Eine Note in den Puffer legen. Gleiche Noten gibt es in mehreren "Fassungen"
## (andere Phasen, Vibrato, Anschlag), reihum gespielt — kein Ton klingt zweimal
## hintereinander gleich. `anschlag` 0 … 2 färbt heller, `gleit`: Halbtöne,
## von denen der Ton gebunden herübergleitet.
func _note(klang: String, midi: int, frame: int, dauer: float, gain: float, pan := 99.0,
		anschlag := 1, gleit := 0) -> void:
	var k: Dictionary = KLAENGE[klang]
	var lage := roundi((float(k["pan"]) if pan > 1.0 else pan) * 8.0)
	# Längen runden, damit sich Fassungen wiederverwenden lassen.
	var raster := 0.02 if dauer < 0.6 else (0.06 if dauer < 1.5 else 0.25)
	dauer = ceilf(dauer / raster) * raster
	var zaehler := "%s|%d" % [klang, midi]
	var anzahl := int(k.get("fassungen", 2))
	var fassung: int = _zaehler.get(zaehler, _rng.randi_range(0, anzahl - 1))
	_zaehler[zaehler] = (fassung + 1) % anzahl
	var schluessel := "%s|%d|%d|%d|%d|%d|%d" % [klang, midi, int(dauer * 1000.0), lage, anschlag, gleit, fassung]
	var ton: PackedVector4Array = _cache_holen(schluessel, func() -> PackedVector4Array:
		_rng_klang.seed = hash(schluessel)
		return _instrument(k, _midi(midi), dauer, lage / 8.0, anschlag, gleit))
	_legen(ton, frame, gain * float(k["gain"]), k.get("nah", false))


## Ein Schlag: nie zweimal hintereinander dieselbe Fassung; leise Schläge klingen
## dumpfer als harte.
func _trommel(name: String, midi: int, frame: int, gain: float) -> void:
	var t: Dictionary = TROMMELN[name]
	var anzahl := int(t.get("fassungen", 4))
	var zaehler := "%s|%d" % [name, midi]
	var fassung: int = (int(_zaehler.get(zaehler, 0)) + 1 + _rng.randi_range(0, anzahl - 2)) % anzahl
	_zaehler[zaehler] = fassung
	var haerte := 0 if gain < 0.55 else (1 if gain < 0.85 else 2)
	var schluessel := "%s|%d|%d|%d" % [name, midi, fassung, haerte]
	var ton: PackedVector4Array = _cache_holen(schluessel, func() -> PackedVector4Array:
		var roh_schluessel := "%s|%d|%d" % [name, midi, fassung]
		if not _roh.has(roh_schluessel):
			_roh[roh_schluessel] = _schlag(name, midi, 0.0, fassung)
		var mono: PackedFloat32Array = _roh[roh_schluessel].duplicate()
		if haerte < 2:
			var offen := 0.35 if haerte == 0 else 0.62
			var y := 0.0
			for i in mono.size():
				y += offen * (mono[i] - y)
				mono[i] = y * (1.35 if haerte == 0 else 1.12)
		return _stereo(mono, t["pan"]))
	_legen(ton, frame, gain * float(t["gain"]), t.get("nah", false))


func _cache_holen(schluessel: String, erzeugen: Callable) -> PackedVector4Array:
	var ton: PackedVector4Array = _cache.get(schluessel, PackedVector4Array())
	if ton.is_empty():
		ton = erzeugen.call()
		if _cache_groesse > CACHE_GRENZE:
			_cache.clear()
			_cache_groesse = 0
		_cache[schluessel] = ton
		_cache_groesse += ton.size()
	return ton


## Additiv einmischen. Was über das Ende hinaus klingt, läuft am Anfang weiter —
## so bleibt die Schleife nahtlos. Mit Vorspann wird es abgeschnitten: den
## Ausklang trägt dort schon der zweite Durchgang (siehe render_partitur).
func _legen(ton: PackedVector4Array, frame: int, gain: float, nah: bool) -> void:
	var bus := _nah if nah else _fern
	var m := bus.size()
	var k := maxi(0, frame) >> 1
	var bis := clampi(m - k, 0, ton.size())
	for i in bis:
		bus[k + i] += ton[i] * gain
	if _loop_anfang > 0:
		return
	var j := (k + bis) % m
	for i in range(bis, ton.size()):
		bus[j] += ton[i] * gain
		j += 1
		if j == m:
			j = 0


# --- Instrumente ----------------------------------------------------------------

static func _midi(note: float) -> float:
	return 440.0 * pow(2.0, (note - 69.0) / 12.0)


## Gleiche Leistung links und rechts: Lage -1 … 1.
static func _lage(pan: float) -> Vector4:
	var w := (clampf(pan, -1.0, 1.0) + 1.0) * PI * 0.25
	return Vector4(cos(w), sin(w), cos(w), sin(w))


func _stereo(mono: PackedFloat32Array, pan: float) -> PackedVector4Array:
	var out := PackedVector4Array()
	out.resize(mono.size() >> 1)
	var lage := _lage(pan)
	for i in out.size():
		var a := mono[i * 2]
		var b := mono[i * 2 + 1]
		out[i] = Vector4(a, a, b, b) * lage
	return out


func _instrument(k: Dictionary, f: float, dauer: float, pan: float, anschlag := 1,
		gleit := 0) -> PackedVector4Array:
	match String(k["art"]):
		"blech":
			return _ton_blech(k, f, dauer, pan, anschlag)
		"zupf":
			return _stereo(_ton_saite(k, f, dauer, anschlag), pan)
		"glocke":
			return _stereo(_ton_glocke(k, f, anschlag), pan)
		"tropfen":
			return _stereo(_ton_tropfen(f * _rng_klang.randf_range(0.994, 1.006)), pan)
	return _ton_spieler(k, f, dauer, pan, anschlag, gleit)


## Gehaltener Ton, gespielt von drei Leuten (Mitte, links, rechts): jeder leicht
## anders gestimmt, mit eigenem, unregelmäßigem und erst nach einer Weile
## einsetzendem Vibrato; die Seitenspieler kommen etwas später dazu. Lautstärke
## schwillt an und ab, die Klangfarbe blendet zwischen zwei Tabellen: heller mit
## Anschlag und Schwellen, beim Chor wandert der Vokal.
func _ton_spieler(k: Dictionary, f: float, dauer: float, pan: float, anschlag: int,
		gleit: int) -> PackedVector4Array:
	# "halb": dunkle Klänge mit halber Abtastrate erzeugen (ein Element steht
	# dann für vier Frames), am Ende auf die volle Rate bringen.
	var teiler := 2 if k.get("halb", false) else 1
	var grenze := 5000.0 if teiler == 2 else 8500.0
	var dunkel := _tabelle(k["tab"], f, grenze)
	var hell := _tabelle(k["hell"], f, grenze) if k.has("hell") else dunkel
	var vokal: bool = k.get("vokal", false)
	var an: float = float(k.get("an", 0.05)) * [1.25, 1.0, 0.8][anschlag]
	var ab := float(k.get("ab", 0.0))
	var halt := float(k.get("halt", 1.0))
	var aus := float(k.get("aus", 0.3))
	var schwell := float(k.get("schwell", 0.0))
	var rate := float(k.get("vib", 0.0))
	var tiefe := float(k.get("tiefe", 0.0))
	var vib_ab := float(k.get("vib_ab", 0.0))
	var cent := float(k.get("verst", 0.0))
	var r := _rng_klang
	var st0 := pow(2.0, r.randf_range(-0.2, 0.2) * cent / 1200.0)
	var st1 := pow(2.0, -cent * r.randf_range(0.6, 1.35) / 1200.0)
	var st2 := pow(2.0, cent * r.randf_range(0.6, 1.35) / 1200.0)
	var rate0 := TAU * rate * r.randf_range(0.93, 1.07)
	var rate1 := TAU * rate * r.randf_range(0.86, 1.14)
	var rate2 := TAU * rate * r.randf_range(0.86, 1.14)
	var tiefe0 := tiefe * r.randf_range(0.8, 1.2)
	var tiefe1 := tiefe * r.randf_range(0.6, 1.35)
	var tiefe2 := tiefe * r.randf_range(0.6, 1.35)
	var ab0 := vib_ab * r.randf_range(0.8, 1.3)
	var ab1 := vib_ab * r.randf_range(0.7, 1.8)
	var ab2 := vib_ab * r.randf_range(0.7, 1.8)
	var w0 := r.randf() * TAU
	var w1 := r.randf() * TAU
	var w2 := r.randf() * TAU
	var vorne := [0.0, 0.3, 0.65][anschlag] as float
	var rate_hz := MIX_RATE / float(teiler)
	var n := int((dauer + aus) * rate_hz) >> 1
	var halte := mini(n, int(dauer * rate_hz) >> 1)
	var dt := 2.0 / rate_hz
	var an_schritt := dt / (an * 0.5 if gleit != 0 else an)
	var ab_k := exp(-dt / ab) if ab > 0.0 else 1.0
	var aus_k := exp(-6.9 * dt / aus)
	var basis := f * TABELLE / rate_hz
	var p := r.randf() * TABELLE
	var pl := r.randf() * TABELLE
	var pr := r.randf() * TABELLE
	var dp := basis
	var dl := basis
	var dr := basis
	# Gebundene Töne setzen rascher an; der Ausklang des vorigen trägt sie.
	var env := 0.0
	var steigt := true
	var farbe := 0.0
	var seite := 0.0
	var welle := 1.0
	var lage := _lage(pan)
	var mischung := lage
	var out := PackedVector4Array()
	out.resize(n)
	for i in n:
		if i & 31 == 0:
			var t := i * dt
			var zug := pow(2.0, gleit / 12.0 * exp(-t / 0.03)) if gleit != 0 else 1.0
			# Unruhe: nichts daran ist ganz regelmäßig.
			var u := sin(3.9 * t + w0)
			var v := sin(2.3 * t + w1)
			dp = basis * st0 * zug * (1.0 + tiefe0 * clampf((t - ab0) * 2.5, 0.0, 1.0) * (1.0 + 0.35 * v)
				* sin(w0 + rate0 * t + 0.7 * u) + 0.0009 * v)
			dl = basis * st1 * zug * (1.0 + tiefe1 * clampf((t - ab1) * 2.5, 0.0, 1.0) * (1.0 + 0.35 * u)
				* sin(w1 + rate1 * t + 0.7 * v) + 0.0012 * u)
			dr = basis * st2 * zug * (1.0 + tiefe2 * clampf((t - ab2) * 2.5, 0.0, 1.0) * (1.0 - 0.35 * v)
				* sin(w2 + rate2 * t - 0.7 * u) - 0.0012 * v)
			# An- und Abschwellen über die Note, dazu leichtes Schwanken.
			welle = 1.0 + schwell * (sin(PI * minf(1.0, t / maxf(dauer, 0.05))) - 0.55) + 0.03 * u * v
			if vokal:
				farbe = clampf(0.3 + 0.3 * sin(1.1 * t + w1) + 0.25 * sin(2.6 * t + w2), 0.0, 1.0)
			else:
				farbe = clampf(vorne * (0.35 + 0.65 * exp(-t / 0.5)) + 2.2 * (welle - 1.0 + schwell * 0.3), 0.0, 1.0)
			seite = 0.2 + 0.55 * minf(1.0, t / 0.16)
			mischung = lage * welle
		if i >= halte:
			env *= aus_k
		elif steigt:
			env += an_schritt
			if env >= 1.0:
				env = 1.0
				steigt = false
		else:
			env = halt + (env - halt) * ab_k
		var j := int(p) & 4095
		var a := dunkel[j]
		a += (hell[j] - a) * farbe
		j = int(pl) & 4095
		var b := dunkel[j]
		b += (hell[j] - b) * farbe
		j = int(pr) & 4095
		var c := dunkel[j]
		c += (hell[j] - c) * farbe
		p += dp
		pl += dl
		pr += dr
		j = int(p) & 4095
		var a2 := dunkel[j]
		a2 += (hell[j] - a2) * farbe
		j = int(pl) & 4095
		var b2 := dunkel[j]
		b2 += (hell[j] - b2) * farbe
		j = int(pr) & 4095
		var c2 := dunkel[j]
		c2 += (hell[j] - c2) * farbe
		p += dp
		pl += dl
		pr += dr
		out[i] = (Vector4(a, a, a2, a2) * 1.15 + Vector4(b, c, b2, c2) * seite) * (mischung * env)
	if teiler == 2:
		out = _verdoppeln(out)
		halte *= 2
	_ende_glaetten(out)
	# Ansatzgeräusch: Bogenstrich, Zungenstoß oder Anblasen.
	var ansatz := float(k.get("ansatz", 0.0))
	if ansatz > 0.0 and gleit == 0:
		_ansatz_dazu(out, ansatz * [0.6, 1.0, 1.5][anschlag], lage)
	var atem := float(k.get("atem", 0.0))
	if atem > 0.0:
		_atem_dazu(out, atem, lage, halte)
	return out


## Halbe Abtastrate auf die volle bringen (dazwischen gemittelt).
static func _verdoppeln(halb: PackedVector4Array) -> PackedVector4Array:
	var out := PackedVector4Array()
	out.resize(halb.size() * 2)
	var vor := Vector2.ZERO
	for i in halb.size():
		var e := halb[i]
		var a := Vector2(e.x, e.y)
		var b := Vector2(e.z, e.w)
		var m := (vor + a) * 0.5
		out[i * 2] = Vector4(m.x, m.y, a.x, a.y)
		m = (a + b) * 0.5
		out[i * 2 + 1] = Vector4(m.x, m.y, b.x, b.y)
		vor = b
	return out


## Kurzes Geräusch am Anfang eines Tons.
func _ansatz_dazu(out: PackedVector4Array, staerke: float, lage: Vector4) -> void:
	var versatz := _rng_klang.randi_range(0, 8191)
	var steigen := 0.0
	var fallen := _rng_klang.randf_range(0.99, 0.993)
	var rest := 1.0
	for i in mini(out.size(), 700):
		steigen = minf(1.0, steigen + 0.02)
		rest *= fallen
		var r := _atem[(versatz + i * 2) & 8191]
		var r2 := _atem[(versatz + i * 2 + 1) & 8191]
		out[i] += Vector4(r, r, r2, r2) * (lage * (steigen * rest * staerke))


## Anblasrauschen (Flöte): folgt dem Ton, am Ansatz am stärksten.
func _atem_dazu(out: PackedVector4Array, staerke: float, lage: Vector4, halte: int) -> void:
	var versatz := _rng_klang.randi_range(0, 8191)
	var env := 0.0
	for i in out.size():
		if i < halte:
			env += ((1.6 if i < 700 else 0.8) - env) * 0.008
		else:
			env *= 0.996
		var r := _atem[(versatz + i * 2) & 8191]
		var r2 := _atem[(versatz + i * 2 + 1) & 8191]
		out[i] += Vector4(r, r, r2, r2) * (lage * (env * staerke))


## Die letzten Frames auf null ziehen, damit keine Note knackt.
static func _ende_glaetten(out: PackedVector4Array) -> void:
	var n := out.size()
	for i in mini(64, n):
		out[n - 1 - i] *= i / 64.0


## Blech: Überblenden von dunkler zu heller Tabelle mit dem Ansatz (der Ton
## "geht auf", harte Stöße schmettern), Anschleifen von unten, zwei Bläser mit
## eigenem, verzögertem Vibrato.
func _ton_blech(k: Dictionary, f: float, dauer: float, pan: float, anschlag: int) -> PackedVector4Array:
	var dunkel := _tabelle("blech_dunkel", f)
	var hell := _tabelle("blech_hell", f)
	var r := _rng_klang
	var an: float = float(k["an"]) * [1.3, 1.0, 0.75][anschlag]
	var aus := float(k["aus"])
	var rate := TAU * float(k["vib"]) * r.randf_range(0.92, 1.08)
	var rate2 := TAU * float(k["vib"]) * r.randf_range(0.85, 1.15)
	var tiefe := float(k["tiefe"]) * r.randf_range(0.7, 1.3)
	# Die beiden Bläser liegen gleich weit über und unter dem Ton.
	var verstimmung := pow(2.0, float(k["verst"]) * r.randf_range(0.5, 1.4) / 2400.0)
	var zug_tiefe := r.randf_range(0.008, 0.028)
	var oeffnet := r.randf_range(0.06, 0.11)
	var glanz_ziel := [0.6, 0.82, 1.0][anschlag] as float
	var w := r.randf() * TAU
	var vib_ab := r.randf_range(0.2, 0.4)
	var n := int((dauer + aus) * MIX_RATE) >> 1
	var halte := mini(n, int(dauer * MIX_RATE) >> 1)
	var dt := 2.0 / MIX_RATE
	var an_schritt := dt / an
	var aus_k := exp(-6.9 * dt / aus)
	var basis := f * TABELLE / MIX_RATE
	var p := r.randf() * TABELLE
	var q := r.randf() * TABELLE
	var dp := basis / verstimmung
	var dq := basis * verstimmung
	var env := 0.0
	var glanz := 0.0
	var welle := 1.0
	var lage := _lage(pan)
	var mischung := lage
	var out := PackedVector4Array()
	out.resize(n)
	for i in n:
		if i & 31 == 0:
			var t := i * dt
			var u := sin(3.7 * t + w)
			var v := tiefe * clampf((t - vib_ab) * 2.5, 0.0, 1.0)
			var zug := 1.0 - zug_tiefe * exp(-t / 0.035)
			dp = basis * zug / verstimmung * (1.0 + v * sin(rate * t + 0.6 * u) + 0.001 * u)
			dq = basis * zug * verstimmung * (1.0 + v * sin(w + rate2 * t) - 0.001 * u)
			welle = 1.0 + 0.16 * (sin(PI * minf(1.0, t / maxf(dauer, 0.05))) - 0.55) + 0.025 * u
			glanz = minf(1.0, t / oeffnet) * glanz_ziel * (0.55 + 0.45 * exp(-maxf(0.0, t - oeffnet) / 0.4)) \
				* welle * (env if i >= halte else 1.0)
			mischung = lage * welle
		if i < halte:
			env = minf(1.0, env + an_schritt)
		else:
			env *= aus_k
		var ip := int(p) & 4095
		var iq := int(q) & 4095
		var a := dunkel[ip]
		var b := dunkel[iq]
		a += (hell[ip] - a) * glanz
		b += (hell[iq] - b) * glanz
		p += dp
		q += dq
		ip = int(p) & 4095
		iq = int(q) & 4095
		var a2 := dunkel[ip]
		var b2 := dunkel[iq]
		a2 += (hell[ip] - a2) * glanz
		b2 += (hell[iq] - b2) * glanz
		p += dp
		q += dq
		out[i] = Vector4(a * 1.3 + b * 0.7, a * 0.7 + b * 1.3, a2 * 1.3 + b2 * 0.7,
			a2 * 0.7 + b2 * 1.3) * (mischung * env)
	_ende_glaetten(out)
	_ansatz_dazu(out, float(k.get("ansatz", 0.0)) * [0.5, 1.0, 1.5][anschlag], lage)
	return out


## Gezupfte Saite (Karplus-Strong): Rauschimpuls in einer Verzögerungsschleife;
## ein Allpass stimmt die Bruchteile der Periode. Fester Anschlag klingt heller,
## die Anschlagstelle wandert, davor ein leises Fingergeräusch.
func _ton_saite(k: Dictionary, f: float, dauer: float, anschlag: int) -> PackedFloat32Array:
	var periode := MIX_RATE / f
	var laenge := int(periode - 0.5)
	var rest := periode - 0.5 - laenge
	if rest < 0.15:
		laenge -= 1
		rest += 1.0
	var c := (1.0 - rest) / (1.0 + rest)
	var hell := minf(0.95, float(k["hell"]) * [0.6, 0.95, 1.4][anschlag] * _rng_klang.randf_range(0.85, 1.18))
	var roh := PackedFloat32Array()
	roh.resize(laenge)
	var tief := 0.0
	for i in laenge:
		tief += hell * (_rng_klang.randf_range(-1.0, 1.0) - tief)
		roh[i] = tief
	# Anschlagstelle: löscht jeden n-ten Oberton, wie beim Zupfen neben der Mitte.
	var stelle := maxi(1, int(laenge * float(k["pos"]) * _rng_klang.randf_range(0.75, 1.5)))
	var ring := PackedFloat32Array()
	ring.resize(laenge)
	var mittel := 0.0
	for i in laenge:
		ring[i] = roh[i] - roh[(i + laenge - stelle) % laenge]
		mittel += ring[i]
	mittel /= laenge
	var spitze := 0.001
	for i in laenge:
		ring[i] -= mittel
		spitze = maxf(spitze, absf(ring[i]))
	for i in laenge:
		ring[i] *= 0.9 / spitze
	var aus := float(k["aus"])
	var t60 := float(k["t60"]) * _rng_klang.randf_range(0.85, 1.12)
	var verlust := pow(0.001, periode / (t60 * MIX_RATE))
	var n := int((dauer + aus) * MIX_RATE)
	n -= n % 2
	var halte := int(dauer * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var p := 0
	var vor := 0.0
	var ax := 0.0
	var ay := 0.0
	for i in n:
		var y := ring[p]
		var m := (y + vor) * 0.5 * verlust
		vor = y
		ay = c * (m - ay) + ax
		ax = m
		ring[p] = ay
		p += 1
		if p == laenge:
			p = 0
		out[i] = y
	# Nach der Notenlänge abdämpfen (Finger auf der Saite).
	var daempfen := exp(-6.9 / (aus * MIX_RATE))
	var env := 1.0
	for i in range(halte, n):
		env *= daempfen
		out[i] *= env
	for i in mini(22, n):
		out[i] *= i / 22.0
	# Fingerkuppe auf der Saite.
	var versatz := _rng_klang.randi_range(0, 8191)
	for i in mini(260, n):
		out[i] += _atem[(versatz + i) & 8191] * (0.05 + 0.05 * anschlag) * (1.0 - i / 260.0) * minf(1.0, i / 40.0)
	for i in mini(32, n):
		out[n - 1 - i] *= i / 32.0
	return out


## Glocke: einzelne Teiltöne mit eigenem Ausklang; der Grundton schwebt gegen
## einen Zwilling, harte Schläge bringen mehr Obertöne.
func _ton_glocke(k: Dictionary, f: float, anschlag: int) -> PackedFloat32Array:
	_sinus_bauen()
	var teile: Array = k["teile"].duplicate()
	teile.append([1.0 + _rng_klang.randf_range(0.0015, 0.004), 0.3, teile[0][2] * 0.8])
	var laenge := 0.0
	for teil in teile:
		laenge = maxf(laenge, teil[2])
	var n := int(laenge * MIX_RATE)
	n -= n % 2
	var out := PackedFloat32Array()
	out.resize(n)
	for teil in teile:
		var hz := f * float(teil[0])
		if hz > MIX_RATE * 0.45:
			continue
		var dp := hz * TABELLE / MIX_RATE
		var p := _rng_klang.randf() * TABELLE
		var amp := float(teil[1]) * 0.55 * _rng_klang.randf_range(0.85, 1.15)
		if float(teil[0]) > 1.5:
			amp *= [0.6, 1.0, 1.4][anschlag]
		var abkling := exp(-6.9 / (float(teil[2]) * MIX_RATE))
		for i in mini(n, int(float(teil[2]) * MIX_RATE)):
			out[i] += _sinus[int(p) & 4095] * amp
			p += dp
			amp *= abkling
	for i in mini(60, n):
		out[i] *= i / 60.0
	for i in mini(200, n):
		out[n - 1 - i] *= i / 200.0
	return out


## Wassertropfen: kurzer Sinus, dessen Tonhöhe von oben einrastet.
func _ton_tropfen(f: float) -> PackedFloat32Array:
	var n := int(0.6 * MIX_RATE)
	n -= n % 2
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / MIX_RATE
		phase += f * (1.0 + 0.45 * exp(-t * 45.0)) / MIX_RATE
		out[i] = sin(TAU * phase) * minf(1.0, t * 500.0) * exp(-t * 8.0) * (1.0 - float(i) / n)
	return out


## Ein Schlag des Schlagwerks als Mono-Signal (Spitze etwa 1).
func _schlag(name: String, midi: int, dauer: float, fassung := 0) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name) + midi * 31 + fassung * 977
	var sekunden: float = {"kick": 0.3, "boom": 0.9, "snare": 0.26, "hut": 0.07, "tamburin": 0.2,
		"rahmen": 0.45, "tom": 0.6, "pauke": 1.6, "becken": 2.2, "schwellen": dauer}[name]
	var n := int(sekunden * MIX_RATE)
	n -= n % 2
	var out := PackedFloat32Array()
	out.resize(n)
	var verstimmt := 1.0 + (fassung - 1) * 0.018
	var phase := 0.0
	var tief := 0.0
	var tief2 := 0.0
	var vorher := 0.0
	match name:
		"kick":
			for i in n:
				var t := float(i) / MIX_RATE
				phase += (46.0 + 110.0 * exp(-t / 0.028)) * verstimmt / MIX_RATE
				var v := sin(TAU * phase) * exp(-t / 0.1)
				v += rng.randf_range(-1.0, 1.0) * 0.35 * exp(-t / 0.003)
				out[i] = v / (1.0 + 0.25 * absf(v))
		"boom":
			for i in n:
				var t := float(i) / MIX_RATE
				phase += (43.0 + 55.0 * exp(-t / 0.055)) * verstimmt / MIX_RATE
				tief += 0.06 * (rng.randf_range(-1.0, 1.0) - tief)
				var v := (sin(TAU * phase) + 0.25 * sin(TAU * phase * 1.62) * exp(-t / 0.1)) \
					* exp(-t / 0.26) + tief * 3.5 * exp(-t / 0.05)
				out[i] = v / (1.0 + 0.3 * absf(v))
		"snare":
			for i in n:
				var t := float(i) / MIX_RATE
				tief += 0.65 * (rng.randf_range(-1.0, 1.0) - tief)
				tief2 += 0.11 * (tief - tief2)
				phase += 182.0 * verstimmt / MIX_RATE
				var v := (tief - tief2) * 1.25 * exp(-t / 0.065) + sin(TAU * phase) * 0.6 * exp(-t / 0.045)
				out[i] = v / (1.0 + 0.3 * absf(v))
		"hut":
			for i in n:
				var r := rng.randf_range(-1.0, 1.0)
				out[i] = (r - vorher) * 0.6 * exp(-float(i) / (0.012 * MIX_RATE))
				vorher = r
		"tamburin":
			for i in n:
				var t := float(i) / MIX_RATE
				var r := rng.randf_range(-1.0, 1.0)
				tief += 0.7 * ((r - vorher) - tief)
				vorher = r
				out[i] = tief * exp(-t / 0.045) * (0.65 + 0.35 * sin(TAU * 41.0 * t)) \
					* minf(1.0, t * 300.0)
		"rahmen":
			for i in n:
				var t := float(i) / MIX_RATE
				phase += 96.0 * verstimmt * (1.0 + 0.35 * exp(-t / 0.03)) / MIX_RATE
				tief += 0.28 * (rng.randf_range(-1.0, 1.0) - tief)
				out[i] = (sin(TAU * phase) + 0.35 * sin(TAU * phase * 1.59) * exp(-t / 0.05)) \
					* exp(-t / 0.11) * 0.8 + tief * 0.9 * exp(-t / 0.018)
		"tom":
			var f := _midi(midi) * verstimmt
			for i in n:
				var t := float(i) / MIX_RATE
				phase += f * (0.85 + 0.5 * exp(-t / 0.045)) / MIX_RATE
				tief += 0.2 * (rng.randf_range(-1.0, 1.0) - tief)
				var v := (sin(TAU * phase) + 0.3 * sin(TAU * phase * 1.5) * exp(-t / 0.07)) \
					* exp(-t / 0.17) + tief * 1.2 * exp(-t / 0.03)
				out[i] = v / (1.0 + 0.3 * absf(v))
		"pauke":
			var f := _midi(midi) * verstimmt
			for i in n:
				var t := float(i) / MIX_RATE
				phase += f * (1.0 + 0.04 * exp(-t / 0.08)) / MIX_RATE
				var w := TAU * phase
				tief += 0.12 * (rng.randf_range(-1.0, 1.0) - tief)
				var v := sin(w) * exp(-t / 0.55) + 0.55 * sin(w * 1.5) * exp(-t / 0.33) \
					+ 0.3 * sin(w * 1.98) * exp(-t / 0.25) + 0.18 * sin(w * 2.44) * exp(-t / 0.18) \
					+ tief * 2.0 * exp(-t / 0.025)
				out[i] = v * 0.6 * minf(1.0, t * 400.0) * (1.0 - float(i) / n)
		"becken", "schwellen":
			for i in n:
				var t := float(i) / MIX_RATE
				var r := rng.randf_range(-1.0, 1.0)
				tief += 0.75 * (r - tief)
				var v := (tief - vorher) * 0.9 + (r - tief) * 0.25
				vorher = tief
				v += (sin(TAU * 3140.0 * t) * sin(TAU * 4730.0 * t) + sin(TAU * 5870.0 * t) * 0.6) * 0.09
				var h: float
				if name == "becken":
					h = exp(-t / 0.55) * (1.0 - float(i) / n)
				else:
					var x := float(i) / n
					h = x * x * x * minf(1.0, (1.0 - x) * 25.0)
				out[i] = v * h
	return out


# --- Wellentabellen ---------------------------------------------------------------

func _sinus_bauen() -> void:
	if not _sinus.is_empty():
		return
	_sinus.resize(TABELLE)
	for i in TABELLE:
		_sinus[i] = sin(TAU * i / TABELLE)
	# Gefiltertes Rauschen für den Atem der Flöte.
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	_atem.resize(8192)
	var a := 0.0
	var b := 0.0
	for i in 8192:
		a += 0.32 * (rng.randf_range(-1.0, 1.0) - a)
		b += 0.12 * (a - b)
		_atem[i] = a - b


static func _buckel(hz: float, mitte: float, breite: float) -> float:
	var x := (hz - mitte) / breite
	return 1.0 / (1.0 + x * x)


## Obertonspektrum eines Instruments: Stärke des h-ten Teiltons bei `hz`.
static func _oberton(name: String, h: int, hz: float) -> float:
	if name.ends_with("+"):
		return _oberton(name.left(-1), h, hz) * sqrt(1.0 + pow(hz / 900.0, 2.0))
	match name:
		"streicher":
			return 1.0 / h / (1.0 + pow(hz / 2300.0, 2.0)) * (1.0 + 0.7 * _buckel(hz, 420.0, 250.0))
		"streicher_hell":
			return 1.0 / h / (1.0 + pow(hz / 3600.0, 2.0)) * (1.0 + 0.8 * _buckel(hz, 1400.0, 600.0))
		"chor_a":
			return 1.0 / sqrt(h) * (0.06 + _buckel(hz, 680.0, 130.0) + 0.55 * _buckel(hz, 1100.0, 140.0)
				+ 0.14 * _buckel(hz, 2700.0, 220.0)) / (1.0 + pow(hz / 3200.0, 4.0))
		"chor_o":
			return 1.0 / sqrt(h) * (0.05 + _buckel(hz, 420.0, 110.0) + 0.4 * _buckel(hz, 800.0, 120.0)
				+ 0.05 * _buckel(hz, 2600.0, 220.0)) / (1.0 + pow(hz / 2900.0, 4.0))
		"horn":
			return 1.0 / h / (1.0 + pow(hz / 950.0, 2.0)) * (1.0 + 0.7 * _buckel(hz, 450.0, 200.0))
		"blech_dunkel":
			return 1.0 / h / (1.0 + pow(hz / 750.0, 2.0))
		"blech_hell":
			return pow(h, -0.7) / (1.0 + pow(hz / 2900.0, 4.0))
		"floete":
			return [1.0, 0.24, 0.09, 0.03][h - 1] if h <= 4 else 0.0
		"oboe":
			return 1.0 / h * (0.25 + 1.7 * _buckel(hz, 1200.0, 420.0) + 0.6 * _buckel(hz, 2900.0, 600.0))
		"violine":
			return 1.0 / h * (0.6 + _buckel(hz, 480.0, 220.0) + 0.9 * _buckel(hz, 2400.0, 700.0)) \
				/ (1.0 + pow(hz / 5000.0, 2.0))
		"orgel":
			return {1: 1.0, 2: 0.55, 3: 0.38, 4: 0.26, 6: 0.13, 8: 0.09}.get(h, 0.0)
		"bass":
			return [1.0, 0.55, 0.32, 0.2, 0.12, 0.08, 0.05, 0.03][h - 1] if h <= 8 else 0.0
		"tief":
			return 1.0 / h / (1.0 + pow(hz / 850.0, 2.0))
	return 0.0


## Eine Periode des Klangs, nur mit Obertönen bis `grenze` Hz (unter der halben
## Abtastrate, je Terzband eine Tabelle). Effektivwert 0,35.
func _tabelle(name: String, f: float, grenze := 8500.0) -> PackedFloat32Array:
	_sinus_bauen()
	var band := roundi(log(f) / log(2.0) * 3.0)
	var schluessel := "%s|%d|%d" % [name, band, int(grenze)]
	if _tabellen.has(schluessel):
		return _tabellen[schluessel]
	var grundton := pow(2.0, band / 3.0)
	# Dunkle und helle Tabelle eines Klangs brauchen dieselben Phasen, sonst
	# löschten sich beim Überblenden Obertöne aus.
	var familie := name.trim_suffix("+")
	if familie in ["streicher", "streicher_hell", "tief"]:
		familie = "streich"
	elif familie.begins_with("chor"):
		familie = "chor"
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(familie)
	var tab := PackedFloat32Array()
	tab.resize(TABELLE)
	var leistung := 0.0
	for h in range(1, clampi(int(grenze / grundton), 1, 36) + 1):
		var amp := _oberton(name, h, h * grundton)
		var phase := rng.randi_range(0, TABELLE - 1)
		if amp < 0.004:
			continue
		leistung += amp * amp * 0.5
		for i in TABELLE:
			tab[i] += _sinus[phase] * amp
			phase = (phase + h) & 4095
	var faktor := 0.35 / sqrt(maxf(leistung, 0.000001))
	for i in TABELLE:
		tab[i] *= faktor
	_tabellen[schluessel] = tab
	return tab


# --- Mastering: Echo, Hall, Lautheit, Begrenzer ----------------------------------

func _mastern(p: Dictionary, sechzehntel: float) -> AudioStreamWAV:
	var m := _nah.size()
	var kreis := _loop_anfang == 0
	# Hall-Eingang: mono bei halber Abtastrate (der Hall ist ohnehin dunkel),
	# vier Werte je Element, Tiefbass herausgehalten.
	var eingang := PackedVector4Array()
	eingang.resize(m >> 2)
	var viertel := Vector4(0.25, 0.25, 0.25, 0.25)
	var tief := 0.0
	for i in eingang.size():
		var k := i * 4
		var v := Vector4((_fern[k] + _nah[k] * 0.12).dot(viertel),
			(_fern[k + 1] + _nah[k + 1] * 0.12).dot(viertel),
			(_fern[k + 2] + _nah[k + 2] * 0.12).dot(viertel),
			(_fern[k + 3] + _nah[k + 3] * 0.12).dot(viertel))
		tief += (v.dot(viertel) - tief) * 0.12
		eingang[i] = v - Vector4(tief, tief, tief, tief)
	var echo := int(p.get("echo", 0))
	if echo > 0:
		_echo(int(echo * sechzehntel * MIX_RATE) >> 1, 0.3, kreis)
	for k in m:
		_nah[k] += _fern[k]
	_fern = PackedVector4Array()
	if _abbrechen:
		return null
	_hall(eingang, float(p["rt"]), float(p["hall"]) * 0.36, kreis)
	if _abbrechen:
		return null
	var gain := db_to_linear(float(p["lufs"]) - _lautheit(_nah))
	if _abbrechen:
		return null
	_begrenzen(gain)
	if _abbrechen:
		return null
	return _wav()


## Echo im Wechsel links/rechts (Höhlen), aus dem Hallbus in die Summe.
func _echo(versatz: int, staerke: float, kreis: bool) -> void:
	var m := _fern.size()
	var puffer := PackedVector4Array()
	puffer.resize(versatz)
	var p := 0
	# Vorlauf vom Ende her: am Loop-Anfang klingt das Echo wie am Ende.
	var vorlauf := mini(m, versatz * 6) if kreis else 0
	for i in range(-vorlauf, m):
		var q := _fern[i if i >= 0 else i + m]
		var aus := puffer[p]
		puffer[p] = Vector4((q.x + q.y) * 0.5, 0.0, (q.z + q.w) * 0.5, 0.0) \
			+ Vector4(aus.y, aus.x, aus.w, aus.z) * 0.45
		p += 1
		if p == versatz:
			p = 0
		if i >= 0:
			_nah[i] += aus * staerke


## Gewölbe-Hall: Vorverzögerung, zwei Allpässe zum Verschmieren der Anschläge,
## danach ein Netz aus acht rückgekoppelten Verzögerungen (Höhen gedämpft) —
## dicht und weich statt des metallischen Klangs einzelner Kammfilter. Rechnet
## in Vierer-Blöcken bei halber Abtastrate und addiert auf _nah.
## `kreis`: erst das Ende einspielen, damit der Loop-Anfang den Ausklang trägt.
##
## Jede Leitung ist n Blöcke plus 0 bis 3 Werte lang (zusammengesetzt aus dem
## vorigen und diesem Block): Bei lauter Vielfachen von vier liefen vier
## getrennte, dünne Hallräume nebeneinander und es klänge nach Blech.
func _hall(x: PackedVector4Array, rt: float, nass: float, kreis: bool) -> void:
	var qn := x.size()
	var rate := MIX_RATE * 0.5
	var g := PackedFloat32Array()
	for laenge: int in [676, 789, 894, 983, 1085, 1199, 1342, 1444]:
		g.append(pow(10.0, -3.0 * laenge / (rt * rate)))
	var g0 := g[0]
	var g1 := g[1]
	var g2 := g[2]
	var g3 := g[3]
	var g4 := g[4]
	var g5 := g[5]
	var g6 := g[6]
	var g7 := g[7]
	# Alle acht Leitungen (169, 197, … 361 Blöcke) hintereinander in einem Puffer.
	var netz := PackedVector4Array()
	netz.resize(2100)
	var i0 := 0
	var i1 := 169
	var i2 := 366
	var i3 := 589
	var i4 := 834
	var i5 := 1105
	var i6 := 1404
	var i7 := 1739
	# Je Leitung der zuvor gelesene Block.
	var p0 := Vector4.ZERO
	var p1 := Vector4.ZERO
	var p2 := Vector4.ZERO
	var p3 := Vector4.ZERO
	var p4 := Vector4.ZERO
	var p5 := Vector4.ZERO
	var p6 := Vector4.ZERO
	var p7 := Vector4.ZERO
	var vor := PackedVector4Array()
	vor.resize(77)
	var ap0 := PackedVector4Array()
	ap0.resize(13)
	var ap1 := PackedVector4Array()
	ap1.resize(37)
	var ap2 := PackedVector4Array()
	ap2.resize(53)
	var iv := 0
	var i_kurz := 0
	var alt_kurz := Vector4.ZERO
	var ia := 0
	var ib := 0
	var alt_a := Vector4.ZERO
	var alt_b := Vector4.ZERO
	var links_alt := 0.0
	var rechts_alt := 0.0
	var vorlauf := mini(qn, int(rt * rate / 4.0)) if kreis else 0
	for schritt in range(-vorlauf, qn):
		var ein := x[schritt if schritt >= 0 else schritt + qn]
		var v := vor[iv]
		vor[iv] = ein
		iv += 1
		if iv == 77:
			iv = 0
		# Allpässe mit 53, 149 und 215 Werten.
		var r := ap0[i_kurz]
		var u := Vector4(alt_kurz.w, r.x, r.y, r.z) - v * 0.6
		alt_kurz = r
		ap0[i_kurz] = v + u * 0.6
		v = u
		i_kurz += 1
		if i_kurz == 13:
			i_kurz = 0
		r = ap1[ia]
		var y := Vector4(alt_a.w, r.x, r.y, r.z) - v * 0.6
		alt_a = r
		ap1[ia] = v + y * 0.6
		ia += 1
		if ia == 37:
			ia = 0
		r = ap2[ib]
		v = Vector4(alt_b.y, alt_b.z, alt_b.w, r.x) - y * 0.6
		alt_b = r
		ap2[ib] = y + v * 0.6
		ib += 1
		if ib == 53:
			ib = 0
		r = netz[i0]
		var d0 := r * 0.78 + Vector4(p0.w, r.x, r.y, r.z) * 0.22
		p0 = r
		r = netz[i1]
		var d1 := Vector4(p1.w, r.x, r.y, r.z) * 0.78 + Vector4(p1.z, p1.w, r.x, r.y) * 0.22
		p1 = r
		r = netz[i2]
		var d2 := Vector4(p2.z, p2.w, r.x, r.y) * 0.78 + Vector4(p2.y, p2.z, p2.w, r.x) * 0.22
		p2 = r
		r = netz[i3]
		var d3 := Vector4(p3.y, p3.z, p3.w, r.x) * 0.78 + p3 * 0.22
		p3 = r
		r = netz[i4]
		var d4 := Vector4(p4.w, r.x, r.y, r.z) * 0.78 + Vector4(p4.z, p4.w, r.x, r.y) * 0.22
		p4 = r
		r = netz[i5]
		var d5 := Vector4(p5.y, p5.z, p5.w, r.x) * 0.78 + p5 * 0.22
		p5 = r
		r = netz[i6]
		var d6 := Vector4(p6.z, p6.w, r.x, r.y) * 0.78 + Vector4(p6.y, p6.z, p6.w, r.x) * 0.22
		p6 = r
		r = netz[i7]
		var d7 := r * 0.78 + Vector4(p7.w, r.x, r.y, r.z) * 0.22
		p7 = r
		# Householder-Rückkopplung: jede Leitung speist alle anderen.
		var s := (d0 + d1 + d2 + d3 + d4 + d5 + d6 + d7) * 0.25
		netz[i0] = v + (d0 - s) * g0
		netz[i1] = (d1 - s) * g1 - v
		netz[i2] = v + (d2 - s) * g2
		netz[i3] = (d3 - s) * g3 - v
		netz[i4] = (d4 - s) * g4 - v
		netz[i5] = v + (d5 - s) * g5
		netz[i6] = (d6 - s) * g6 - v
		netz[i7] = v + (d7 - s) * g7
		i0 += 1
		if i0 == 169:
			i0 = 0
		i1 += 1
		if i1 == 366:
			i1 = 169
		i2 += 1
		if i2 == 589:
			i2 = 366
		i3 += 1
		if i3 == 834:
			i3 = 589
		i4 += 1
		if i4 == 1105:
			i4 = 834
		i5 += 1
		if i5 == 1404:
			i5 = 1105
		i6 += 1
		if i6 == 1739:
			i6 = 1404
		i7 += 1
		if i7 == 2100:
			i7 = 1739
		# Links und rechts aus verschiedenen Leitungen: breiter Raum.
		var l := d0 - d2 + d4 - d6
		var rr := d1 - d3 + d5 - d7
		if schritt >= 0:
			var k := schritt * 4
			_nah[k] += Vector4((links_alt + l.x) * 0.5, (rechts_alt + rr.x) * 0.5, l.x, rr.x) * nass
			_nah[k + 1] += Vector4((l.x + l.y) * 0.5, (rr.x + rr.y) * 0.5, l.y, rr.y) * nass
			_nah[k + 2] += Vector4((l.y + l.z) * 0.5, (rr.y + rr.z) * 0.5, l.z, rr.z) * nass
			_nah[k + 3] += Vector4((l.z + l.w) * 0.5, (rr.z + rr.w) * 0.5, l.w, rr.w) * nass
		links_alt = l.w
		rechts_alt = rr.w


## Lautheit in LUFS nach ITU-R BS.1770 (K-Bewertung, Tor bei -10 LU), aus
## jedem zweiten Frame und bei langen Stücken jedem zweiten 0,4-s-Block.
static func _lautheit(daten: PackedVector4Array) -> float:
	var rate := MIX_RATE * 0.5
	# Höhenschelf.
	var k := tan(PI * 1681.974450955533 / rate)
	var q := 0.7071752369554196
	var vh := pow(10.0, 3.999843853973347 / 20.0)
	var vb := pow(vh, 0.4996667741545416)
	var a0 := 1.0 + k / q + k * k
	var b0 := (vh + vb * k / q + k * k) / a0
	var b1 := 2.0 * (k * k - vh) / a0
	var b2 := (vh - vb * k / q + k * k) / a0
	var a1 := 2.0 * (k * k - 1.0) / a0
	var a2 := (1.0 - k / q + k * k) / a0
	# Hochpass.
	k = tan(PI * 38.13547087602444 / rate)
	q = 0.5003270373238773
	a0 = 1.0 + k / q + k * k
	var c1 := 2.0 * (k * k - 1.0) / a0
	var c2 := (1.0 - k / q + k * k) / a0
	var block := int(MIX_RATE * 0.2)  # Elemente = 0,4 s
	var weite := block * 2 if daten.size() > block * 60 else block
	var werte := PackedFloat32Array()
	var anfang := 0
	while anfang + block <= daten.size():
		var z1 := Vector2.ZERO
		var z2 := Vector2.ZERO
		var z3 := Vector2.ZERO
		var z4 := Vector2.ZERO
		var summe := Vector2.ZERO
		for i in range(maxi(0, anfang - 220), anfang + block):
			var e := daten[i]
			var x := Vector2(e.x, e.y)
			var y := x * b0 + z1
			z1 = x * b1 - y * a1 + z2
			z2 = x * b2 - y * a2
			var o := y + z3
			z3 = y * -2.0 - o * c1 + z4
			z4 = y - o * c2
			if i >= anfang:
				summe += o * o
		werte.append((summe.x + summe.y) / block)
		anfang += weite
	var tor := pow(10.0, (-70.0 + 0.691) / 10.0)
	var mittel := 0.0
	for runde in 2:
		var summe := 0.0
		var anzahl := 0
		for wert in werte:
			if wert > tor:
				summe += wert
				anzahl += 1
		mittel = summe / maxi(1, anzahl)
		tor = mittel * 0.1
	return -0.691 + 10.0 * log(maxf(mittel, 1e-12)) / log(10.0)


## Auf die Ziel-Lautheit verstärken; einzelne Spitzen (Trommeln) werden dabei
## weich heruntergeregelt statt abgeschnitten. Rechnet im Kreis, damit auch die
## Regelung an der Loop-Naht nahtlos ist.
func _begrenzen(gain: float) -> void:
	const BLOCK := 32  # Elemente = 2,9 ms
	var m := _nah.size()
	var bloecke := (m + BLOCK - 1) / BLOCK
	var noetig := PackedFloat32Array()
	noetig.resize(bloecke)
	for b in bloecke:
		var hoch := Vector4.ZERO
		for k in range(b * BLOCK, mini((b + 1) * BLOCK, m)):
			hoch = hoch.max(_nah[k].abs())
		var spitze := maxf(maxf(hoch.x, hoch.y), maxf(hoch.z, hoch.w)) * gain
		noetig[b] = minf(1.0, SPITZE / maxf(spitze, 0.000001))
	# Einen Block Vorgriff, dann über 120 ms loslassen.
	var regel := PackedFloat32Array()
	regel.resize(bloecke)
	var danach := (_loop_anfang >> 1) / BLOCK
	for b in bloecke:
		var naechster := b + 1 if b + 1 < bloecke else danach
		regel[b] = minf(noetig[b], minf(noetig[(b + bloecke - 1) % bloecke], noetig[naechster]))
	var los := BLOCK * 2.0 / MIX_RATE / 0.12
	var vor := regel[bloecke - 1]
	for runde in 2:
		for b in bloecke:
			regel[b] = minf(regel[b], vor + (1.0 - vor) * los)
			vor = regel[b]
	for b in bloecke:
		var schritt := (regel[b] - vor) / BLOCK
		for k in range(b * BLOCK, mini((b + 1) * BLOCK, m)):
			vor += schritt
			_nah[k] *= gain * vor
		vor = regel[b]


## _nah als 16-Bit-Stereo-Schleife. Die Wandlung übernimmt die Engine,
## blockweise, damit nie ein ganzes Stück mehrfach im Speicher liegt.
func _wav() -> AudioStreamWAV:
	var ende := _nah.size() * 2
	var daten := PackedByteArray()
	for von in range(0, _nah.size(), WAV_BLOCK):
		var teil := _wav_teil(_nah.slice(von, von + WAV_BLOCK))
		if teil == null:
			return null
		daten.append_array(teil.data)
	_nah = PackedVector4Array()
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.stereo = true
	wav.mix_rate = MIX_RATE
	wav.data = daten
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = _loop_anfang
	wav.loop_end = ende
	return wav


## Ein Block Gleitkomma-Frames als 16-Bit-Stream.
static func _wav_teil(block: PackedVector4Array) -> AudioStreamWAV:
	var daten := block.to_byte_array()
	var bytes := PackedByteArray()
	bytes.resize(44)
	bytes.encode_u32(0, 0x46464952)  # "RIFF"
	bytes.encode_u32(4, 36 + daten.size())
	bytes.encode_u32(8, 0x45564157)  # "WAVE"
	bytes.encode_u32(12, 0x20746d66)  # "fmt "
	bytes.encode_u32(16, 16)
	bytes.encode_u16(20, 3)  # Gleitkomma
	bytes.encode_u16(22, 2)
	bytes.encode_u32(24, MIX_RATE)
	bytes.encode_u32(28, MIX_RATE * 8)
	bytes.encode_u16(32, 8)
	bytes.encode_u16(34, 32)
	bytes.encode_u32(36, 0x61746164)  # "data"
	bytes.encode_u32(40, daten.size())
	bytes.append_array(daten)
	return AudioStreamWAV.load_from_buffer(bytes, {"compress/mode": 0})
