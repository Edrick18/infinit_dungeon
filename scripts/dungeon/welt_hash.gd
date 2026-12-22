class_name WeltHash
extends RefCounted
## Eigene Hash-Funktion für alles, was die Welt festlegt (Seeds der Ebenen,
## Bosse, Ereignisse). Der Haupt-Dungeon muss bei jedem Spieler gleich sein,
## und Godots hash() ist nur innerhalb einer Godot-Fassung verlässlich.
##
## Verfahren: FNV-1a (32 Bit) über die Bytes aller Teile, danach murmur3-fmix32,
## damit benachbarte Ebenen weit auseinander liegen. Jeder Teil beginnt mit
## einem Typ-Byte: int = 1 (8 Byte little-endian), String/StringName = 2
## (UTF-8 + Byte 0), bool = 3 (1 Byte).
##
## Jede Änderung hier verändert den Haupt-Dungeon: neue Prüfsumme
## (HauptDungeon.pruefsumme) und Net.PROTOCOL_VERSION + 1.

const FNV_START := 2166136261
const FNV_PRIM := 16777619
const MASKE := 0xFFFFFFFF


## Hash über mehrere Teile (int, bool, String, StringName), 0 bis 4294967295.
static func mische(teile: Array) -> int:
	var bytes := PackedByteArray()
	for teil: Variant in teile:
		match typeof(teil):
			TYPE_INT:
				bytes.append(1)
				# encode_s64 statt >>: Verschieben negativer Zahlen ist in Godot ein Fehler.
				var zahl := PackedByteArray()
				zahl.resize(8)
				zahl.encode_s64(0, teil)
				bytes.append_array(zahl)
			TYPE_BOOL:
				bytes.append(3)
				bytes.append(1 if teil else 0)
			TYPE_STRING, TYPE_STRING_NAME:
				bytes.append_array(_text_bytes(str(teil)))
			_:
				push_error("WeltHash: Typ %d ist nicht erlaubt" % typeof(teil))
				bytes.append_array(_text_bytes(str(teil)))
	return _fmix(_fnv(bytes))


## FNV-1a (32 Bit) über den Text in UTF-8.
static func text(s: String) -> int:
	return _fnv(s.to_utf8_buffer())


static func _text_bytes(s: String) -> PackedByteArray:
	var bytes := PackedByteArray([2])
	bytes.append_array(s.to_utf8_buffer())
	bytes.append(0)
	return bytes


static func _fnv(bytes: PackedByteArray) -> int:
	var h := FNV_START
	for b in bytes:
		h = ((h ^ b) * FNV_PRIM) & MASKE  # höchstens 57 Bit, läuft nicht über
	return h


static func _fmix(wert: int) -> int:
	var h := wert
	h = h ^ (h >> 16)
	h = _mal32(h, 0x85EBCA6B)
	h = h ^ (h >> 13)
	h = _mal32(h, 0xC2B2AE35)
	return h ^ (h >> 16)


## a * b modulo 2^32, in zwei Hälften: das volle Produkt passt nicht in 63 Bit.
static func _mal32(a: int, b: int) -> int:
	return ((a & 0xFFFF) * b + ((((a >> 16) * b) & 0xFFFF) << 16)) & MASKE
