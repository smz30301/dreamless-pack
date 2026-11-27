extends RefCounted

const Balance = preload("res://data/balance/balance_data_service.gd")

static var TYPES: Dictionary = Balance.apply_catalog("enemies", {
	"grunt": preload("res://enemy/data/grunt.tres"),
	"guardian": preload("res://enemy/data/guardian.tres"),
	"assassin": preload("res://enemy/data/assassin.tres"),
	"hex_mage": preload("res://enemy/data/hex_mage.tres"),
	"war_caller": preload("res://enemy/data/war_caller.tres"),
	"dread_whisperer": preload("res://enemy/data/dread_whisperer.tres"),
	"chain_warden": preload("res://enemy/data/chain_warden.tres"),
	"plague_spitter": preload("res://enemy/data/plague_spitter.tres"),
	"marksman": preload("res://enemy/data/marksman.tres")
}.merged(preload("res://enemy/ecology/registration.gd").TYPES))
