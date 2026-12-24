extends SceneTree
## Prints Godot's own licence and those of the libraries inside it.

func _initialize() -> void:
	print("BEGIN\n", Engine.get_license_text(), "\n")
	for c in Engine.get_copyright_info():
		print(c.name)
		for p in c.parts:
			for who in p.copyright:
				print("    (c) ", who)
			print("    License: ", p.license)
	var texts := Engine.get_license_info()
	for l in texts:
		print("\n--- ", l, " ---\n", texts[l])
	print("END")
	quit()
