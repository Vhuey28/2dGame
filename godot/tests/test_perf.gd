extends Node

func _ready() -> void:
	print("Starting movement test...")
	var campaign := Campaign.new(20261108)
	print("Campaign created")
	var settlements := campaign.settlements()
	var parties := campaign.parties()
	print("Settlements: ", settlements.size(), " Parties: ", parties.size())
	
	var orders := 0
	var order_start := Time.get_ticks_usec()
	for index in range(parties.size()):
		var party: CampaignMobileParty = parties[index]
		var target: CampaignSettlement = settlements[index % settlements.size()]
		if campaign.order_party_to_settlement(party.id, target.id):
			orders += 1
	var order_ms := float(Time.get_ticks_usec() - order_start) / 1000.0
	print("Orders: ", orders, " Time: ", order_ms, "ms")
	
	var frame_count := 10
	var frame_start := Time.get_ticks_usec()
	for frame in range(frame_count):
		campaign.advance_real(1.0 / 60.0)
	var elapsed_ms := float(Time.get_ticks_usec() - frame_start) / 1000.0
	var average_ms := elapsed_ms / float(frame_count)
	print("Simulation: ", elapsed_ms, "ms over ", frame_count, " frames (", average_ms, "ms/frame)")
	
	get_tree().quit(0)