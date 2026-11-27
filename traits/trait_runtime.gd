extends RefCounted
## 每个单位独享；配置与共享 TraitData 不保存触发次数。

var used: bool = false
var trigger_count: int = 0


func reset_scope() -> void:
	used = false
