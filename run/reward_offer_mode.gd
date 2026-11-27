extends RefCounted

enum Mode { SMART_SYNERGY, RANDOM_THREE }


static func is_valid(value: int) -> bool:
	return value in [Mode.SMART_SYNERGY, Mode.RANDOM_THREE]

