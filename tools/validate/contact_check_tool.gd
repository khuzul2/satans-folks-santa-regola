extends Node
## P3-V: ContactCheck from the command line, on the project's swings or on a file that is not in yet:
##   python tools/gd.py --timeout 900 tool res://tools/validate/contact_check.tscn -- --file=<path to a swings .json> [--weapons=knife,club]
## One line per move and direction (with the contact tick and the hit zones on screen), a count, exit code 1 when anything fails.


func _ready() -> void:
	var names: PackedStringArray = PackedStringArray(ContactCheck.WEAPONS.keys())
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--file="):
			if not SwingTrack.use_file(arg.trim_prefix("--file=")):
				print("fail contact_check: %s does not read" % arg.get_file())
				get_tree().quit(1)
				return
		elif arg.begins_with("--weapons="):
			names = arg.trim_prefix("--weapons=").split(",")
	await get_tree().process_frame          # the root takes children only after this scene is in
	var check: ContactCheck = ContactCheck.new()
	var failed: int = 0
	var total: int = 0
	for name: String in names:
		for c: ContactCheck.Contact in await check.weapon(name):
			print("[CONTACT] %s" % c.line())
			total += 1
			failed += 0 if c.passes() else 1
	print("[CONTACT] %d blows, %d fail" % [total, failed])
	get_tree().quit(1 if failed > 0 else 0)
