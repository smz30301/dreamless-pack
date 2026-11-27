extends Resource
## 索引仅指向地图的命名槽位，不包含战斗坐标。
enum SpawnRole { DEFAULT = -1, FRONT, MID, BACK, FLANK_TOP, FLANK_BOTTOM }
const ROLE_NAMES = ["前排", "中排", "后排", "上侧翼", "下侧翼"]
const NAMES = {"LINE": "战线", "WEDGE": "楔形", "FORTRESS": "堡垒", "PINCER": "夹击", "BACKLINE_SUPPORT": "后排支援", "SPREAD": "分散"}
const ORDERS = {
	"LINE": [[1, 0, 2], [0, 1, 2], [0, 1, 2]],
	"WEDGE": [[0, 1, 2], [1, 2, 0], [0, 1, 2]],
	"FORTRESS": [[0, 1, 2], [0, 1, 2], [0, 1, 2]],
	"PINCER": [[0, 1, 2], [0, 1, 2], [0, 1, 2]],
	"BACKLINE_SUPPORT": [[0, 1, 2], [2, 1, 0], [1, 0, 2]],
	"SPREAD": [[0, 1, 2], [1, 2, 0], [1, 2, 0]]}

static func slot_order(formation: String, role: int) -> Array:
	return ORDERS.get(formation, ORDERS.LINE)[role] if role < 3 else [0, 1]
