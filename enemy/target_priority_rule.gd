extends Resource

enum PriorityType {
	LOWEST_HP, HIGHEST_DAMAGE, HIGHEST_AP, NO_GUARD, BACKLINE, NEAREST,
	HIGHEST_STRESS, NOT_PANICKED, CLUSTER_VALUE, HAZARD_PULL_VALUE,
	MELEE_ALLY_PROXIMITY_AFTER_MOVE, LOS_EXPOSED
}
@export var priority_type: PriorityType = PriorityType.NEAREST
@export var weight: float = 1.0
