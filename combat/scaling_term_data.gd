extends Resource

enum ScalingStat { NONE, MAX_HP, ATTACK_POWER, AGILITY, SPELL_POWER, COMPOSURE }

@export var stat_type: ScalingStat = ScalingStat.NONE
@export var coefficient: float = 0.0
