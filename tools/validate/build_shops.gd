extends Node
## Builds the shops: content_src/shops.json -> content/shops/shop_*.tres. Run headless as `res://tools/validate/build_shops.tscn`.
## Prints `[SHOPS] done files=N errors=N`; writes nothing when anything is refused.


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var build: ShopBuild = ShopBuild.new()
	if build.build(FileAccess.get_file_as_string(ShopBuild.SOURCE)):
		DirAccess.make_dir_recursive_absolute(ShopBuild.OUT_DIR)
		for f: String in DirAccess.get_files_at(ShopBuild.OUT_DIR):
			if f.ends_with(".tres") and not build.files.has(f):
				DirAccess.remove_absolute(ShopBuild.OUT_DIR.path_join(f))
		for f: String in build.files:
			var out: FileAccess = FileAccess.open(ShopBuild.OUT_DIR.path_join(f), FileAccess.WRITE)
			if out == null:
				build.errors.append("cannot write " + f)
			else:
				out.store_string(build.files[f])
	for e: String in build.errors:
		print("[SHOPS] fail " + e)
	print("[SHOPS] done files=%d errors=%d" % [build.files.size(), build.errors.size()])
	get_tree().quit(0 if build.errors.is_empty() else 1)
