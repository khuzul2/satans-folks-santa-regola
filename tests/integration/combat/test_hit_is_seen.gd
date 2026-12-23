extends TestCase
## P3-V: a blow that lands is seen to land: on or within two ticks of contact the drawn weapon lies over the body's hit zones on screen
## (tools/validate/contact_check.gd, which also runs on a swings file that is not in yet).


func _check(name: String) -> void:
	var check: ContactCheck = ContactCheck.new()
	var bad: Array[String] = []
	for c: ContactCheck.Contact in await check.weapon(name):
		print("[CONTACT] %s" % c.line())
		if not c.passes():
			bad.append(c.id)
	assert_true(bad.is_empty(), "%s: the blow lands but the drawn weapon is not over the body: %s" % [name, ", ".join(bad)])


func test_a_knife_blow_that_lands_is_seen() -> void:
	await _check("knife")


func test_a_pitchfork_blow_that_lands_is_seen() -> void:
	await _check("pitchfork")


func test_a_club_blow_that_lands_is_seen() -> void:
	await _check("club")


func test_a_handaxe_blow_that_lands_is_seen() -> void:
	await _check("handaxe")


func test_a_sword_blow_that_lands_is_seen() -> void:
	await _check("sword")
