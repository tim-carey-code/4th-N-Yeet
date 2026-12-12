# Reads the two CSV shapes the feel-diff tool takes (issue #618): our drill
# CSVs and a reference CSV. Undoes DrillCsv.escape() (quoted fields, doubled
# quotes), and ignores '#' comment lines, blank lines, CRLF and a BOM.
class_name CsvTableReader
extends RefCounted


## Splits text into records of fields. Comment and blank lines are dropped.
static func parse(text: String) -> Array[PackedStringArray]:
	var records: Array[PackedStringArray] = []
	if text.begins_with("﻿"):
		text = text.substr(1)
	var record := PackedStringArray()
	var field := ""
	var in_quotes := false
	var quoted := false
	var at_line_start := true
	var i := 0
	var n := text.length()
	while i < n:
		var c := text[i]
		if in_quotes:
			if c == "\"":
				if i + 1 < n and text[i + 1] == "\"":
					field += "\""
					i += 1
				else:
					in_quotes = false
			else:
				field += c
		elif at_line_start and c == "#":
			while i < n and text[i] != "\n":
				i += 1
			continue
		elif c == "\"" and field.is_empty():
			in_quotes = true
			quoted = true
			at_line_start = false
		elif c == ",":
			record.append(field)
			field = ""
			quoted = false
			at_line_start = false
		elif c == "\n" or c == "\r":
			if c == "\r" and i + 1 < n and text[i + 1] == "\n":
				i += 1
			_finish_record(records, record, field, quoted)
			record = PackedStringArray()
			field = ""
			quoted = false
			at_line_start = true
		else:
			field += c
			at_line_start = false
		i += 1
	_finish_record(records, record, field, quoted)
	return records


static func _finish_record(records: Array[PackedStringArray], record: PackedStringArray,
		field: String, quoted: bool) -> void:
	if record.is_empty() and field.is_empty() and not quoted:
		return
	record.append(field)
	records.append(record)


## Turns records into one Dictionary per row, keyed by the header. Returns
## {"header": PackedStringArray, "rows": Array[Dictionary], "errors": PackedStringArray}.
## `required` columns missing from the header are an error and no rows are read.
static func to_table(records: Array[PackedStringArray], required: PackedStringArray) -> Dictionary:
	var out := {"header": PackedStringArray(), "rows": [] as Array[Dictionary], "errors": PackedStringArray()}
	if records.is_empty():
		out["errors"].append("the file is empty")
		return out
	var header := PackedStringArray()
	for h in records[0]:
		header.append(h.strip_edges())
	out["header"] = header
	for col in required:
		if not header.has(col):
			out["errors"].append("missing column '%s'" % col)
	if not out["errors"].is_empty():
		return out
	for r in range(1, records.size()):
		var rec := records[r]
		if rec.size() != header.size():
			out["errors"].append("row %d has %d fields, the header has %d" % [r + 1, rec.size(), header.size()])
			continue
		var row := {"_line": r + 1}
		for c in header.size():
			row[header[c]] = rec[c].strip_edges()
		out["rows"].append(row)
	return out


static func read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"text": "", "error": "cannot read %s" % path}
	return {"text": FileAccess.get_file_as_string(path), "error": ""}
