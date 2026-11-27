extends RefCounted


static func change(data: Dictionary, currency: String, receipt: String, source: String, kind: String,
		amount: int) -> String:
	if currency not in ["echoes", "memory"] or receipt.is_empty() or amount == 0:
		return "交易参数无效。"
	var run: Dictionary = data.run
	var account: Dictionary = run if currency == "echoes" else run.profile
	var ledger: Dictionary = run.demo.ledger if currency == "echoes" else run.profile.ledger
	var id := "%s/%s" % [run.id, receipt]
	if ledger.has(id):
		return "该笔交易已结算。"
	var before: int = int(account[currency])
	if before + amount < 0:
		return "%s不足，还差 %d。" % ["残响" if currency == "echoes" else "记忆", -amount - before]
	account[currency] = before + amount
	ledger[id] = {"id": id, "run_id": run.id, "currency": currency, "source": source,
		"type": kind, "amount": amount, "before": before, "after": account[currency],
		"time": int(Time.get_unix_time_from_system()), "settled": true}
	return ""


static func valid_ledger(ledger: Dictionary, currency: String, balance: int) -> bool:
	var total := 0
	for id: String in ledger:
		var row: Variant = ledger[id]
		if not row is Dictionary or not row.has_all(["id", "run_id", "currency", "source", "type", "amount", "before", "after", "time", "settled"]):
			return false
		if not row.amount is int or not row.before is int or not row.after is int or not row.time is int:
			return false
		if row.id != id or row.currency != currency or row.after < 0 or not row.settled or row.after != row.before + row.amount:
			return false
		total += int(row.amount)
	return total == balance
