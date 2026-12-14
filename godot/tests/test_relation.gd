extends RefCounted


func _ready() -> void:
	print("Testing CampaignRelationTable...")
	var table := CampaignRelationTable.new()
	print("Created")
	table.set_relation(&"hero_a", &"hero_b", 50)
	print("Set relation")
	var rel := table.get_relation(&"hero_a", &"hero_b")
	print("Relation: ", rel)
	get_tree().quit(0)