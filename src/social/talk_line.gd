class_name TalkLine
extends RefCounted
## What a talk has on screen: a line of the person and what the player may answer (studio/talk/plan.md).

var npc_id: StringName = &""
var name_key: StringName = &""
var text_key: StringName = &""
var choice_keys: Array[StringName] = []              # empty = press to go on
var cede_sin: int = -1                               # Enums.Sin; -1 = no temptation here
var whisper_key: StringName = &""                    # Satan's line beside the red prompt
var counter: bool = false                            # the answers are a shop's rows (choice_keys: names, then the way out)
var counts: Array[int] = []                          # of the rows that are goods, in the order of choice_keys
var prices: Array[int] = []                          # pennies today, likewise
var standing: int = 0                                # how many rows at the end are "Say nothing..." and "Leave..."
var paused: bool = false                             # a silence: the answers are dimmed and nothing counts


## The words of an answer, or of a row of a counter with its count and price.
func row_text(index: int) -> String:
	if index >= prices.size():
		return tr(choice_keys[index])
	var what: String = tr(choice_keys[index])
	if counts[index] > 1:
		what = tr(&"SHOP_ROW_COUNT").format({"name": what, "count": counts[index]})
	return tr(&"SHOP_ROW_ONE" if prices[index] == 1 else &"SHOP_ROW").format({"name": what, "price": prices[index]})
