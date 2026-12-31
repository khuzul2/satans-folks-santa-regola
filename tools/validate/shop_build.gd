class_name ShopBuild
extends RefCounted
## Turns content_src/shops.json into content/shops/shop_*.tres (studio/talk/plan.md). Pure: text in, text out, so that a test
## can compare with the committed files. The files are written as text, without uid lines. The rules of a shop (what a row
## must have) are content_check.gd's; here only what cannot be built is refused.

const SOURCE: String = "res://content_src/shops.json"
const OUT_DIR: String = "res://content/shops"
const IDS: Dictionary[String, String] = {"item": "item_id", "weapon": "weapon_id", "service": "service", "recipe": "recipe_id"}
const NUMBERS: Array[String] = ["count", "price", "forced_price", "stock", "restock_cycles"]

var errors: Array[String] = []
var files: Dictionary[String, String] = {}      # "<shop id>.tres" -> text


func build(source: String) -> bool:
	errors.clear()
	files.clear()
	var parsed: Variant = JSON.parse_string(source)
	if not (parsed is Array):
		errors.append("shops.json is not a list")
		return false
	var shops: Array = parsed
	for shop: Variant in shops:
		if shop is Dictionary:
			var d: Dictionary = shop
			_shop(d)
		else:
			errors.append("a shop is not an object")
	return errors.is_empty()


func _only(d: Dictionary, keys: Array[String], what: String) -> void:
	for k: Variant in d:
		if not keys.has(str(k)):
			errors.append("%s has an unknown key `%s`" % [what, k])


func _whole(v: Variant, what: String) -> int:
	if v is float:
		var f: float = v
		if is_equal_approx(f, roundf(f)):
			return roundi(f)
	errors.append("%s: `%s` must be a whole number" % [what, v])
	return 0


func _shop(d: Dictionary) -> void:
	var id: String = str(d.get("id", ""))
	_only(d, ["id", "npc", "refuses_at_status", "offers"], id)
	if not id.begins_with("shop_") or files.has(id + ".tres"):
		errors.append("`%s`: a shop id begins with shop_ and is used once" % id)
	var subs: String = ""
	var refs: Array[String] = []
	var list: Variant = d.get("offers", [])
	if not (list is Array):
		errors.append("%s: `offers` must be a list" % id)
		return
	var offers: Array = list
	for i: int in range(offers.size()):
		var what: String = "%s offer %d" % [id, i + 1]
		if not (offers[i] is Dictionary):
			errors.append(what + " is not an object")
			continue
		var o: Dictionary = offers[i]
		var keys: Array[String] = ["name"]
		keys.append_array(IDS.keys())
		keys.append_array(NUMBERS)
		_only(o, keys, what)
		var sid: String = "offer_%d" % (i + 1)
		subs += "\n[sub_resource type=\"Resource\" id=\"%s\"]\nscript = ExtResource(\"shop_offer\")\n" % sid
		for k: String in IDS:
			if o.has(k):
				subs += "%s = &\"%s\"\n" % [IDS[k], str(o[k])]
		if o.has("name"):
			subs += "name_key = &\"%s\"\n" % str(o["name"])
		for k: String in NUMBERS:
			if o.has(k):
				subs += "%s = %d\n" % [k, _whole(o[k], what)]
		refs.append("SubResource(\"%s\")" % sid)
	var out: String = "[gd_resource type=\"Resource\" script_class=\"ShopDef\" format=3]\n\n"
	for script: String in ["shop_def", "shop_offer"]:
		out += "[ext_resource type=\"Script\" path=\"res://src/contracts/%s.gd\" id=\"%s\"]\n" % [script, script]
	out += subs
	out += "\n[resource]\nscript = ExtResource(\"shop_def\")\nid = &\"%s\"\nnpc_id = &\"%s\"\n" % [id, str(d.get("npc", ""))]
	if d.has("refuses_at_status"):
		out += "refuses_at_status = %d\n" % _whole(d["refuses_at_status"], id)
	out += "offers = Array[ExtResource(\"shop_offer\")]([%s])\n" % ", ".join(refs)
	files[id + ".tres"] = out
