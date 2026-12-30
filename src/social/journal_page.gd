class_name JournalPage
extends RefCounted
## One page of the journal, ready to be laid out. A block is {"style": StringName, "text": String} and for some styles more
## (Journal.pages).

var kind: StringName
var title_key: StringName
var blocks: Array[Dictionary] = []


func _init(p_kind: StringName = &"", p_title_key: StringName = &"") -> void:
	kind = p_kind
	title_key = p_title_key


func add(style: StringName, text: String, more: Dictionary = {}) -> void:
	var block: Dictionary = {"style": style, "text": text}
	block.merge(more)
	blocks.append(block)
