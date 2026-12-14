class_name TestParse5
extends RefCounted

func test() -> void:
	var cond_type := "hero_trait"
	var trait: String = ""
	if cond_type == "hero_trait":
		trait = "test"
	print(trait)
