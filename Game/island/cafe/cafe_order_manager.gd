extends RefCounted
class_name CafeOrderManager

# Waiter lifecycle states required by the Cafe service pipeline.
enum State {
	IDLE_AT_COUNTER,
	EXITING_COUNTER,
	GOING_TO_TABLE,
	SERVING_TABLE,
	RETURNING_TO_COUNTER,
	ENTERING_COUNTER,
}

signal order_queued(order: Dictionary)
signal order_dispatched(order: Dictionary, waiter_id: String)
signal order_served(order: Dictionary, waiter_id: String)
signal order_cancelled(order: Dictionary, waiter_id: String, reason: String)

var pending_orders: Array[Dictionary] = []
var waiter_ids: Array[String] = []
var waiter_states: Dictionary = {}
var waiter_orders: Dictionary = {}
var _next_order_id: int = 1
var _rr_index: int = 0

func register_waiter(waiter_id: String) -> void:
	if not waiter_ids.has(waiter_id):
		waiter_ids.append(waiter_id)
	waiter_states[waiter_id] = State.IDLE_AT_COUNTER
	waiter_orders[waiter_id] = {}

func get_state(waiter_id: String) -> int:
	return int(waiter_states.get(waiter_id, State.IDLE_AT_COUNTER))

func set_state(waiter_id: String, new_state: int) -> void:
	waiter_states[waiter_id] = new_state

func active_order_for_waiter(waiter_id: String) -> Dictionary:
	return waiter_orders.get(waiter_id, {})

func active_order_count() -> int:
	var n: int = pending_orders.size()
	for wid in waiter_ids:
		var o: Dictionary = waiter_orders.get(wid, {})
		if not o.is_empty():
			n += 1
	return n

func has_order_for_customer(customer_id: String) -> bool:
	for o in pending_orders:
		if String(o.get("customer_id", "")) == customer_id:
			return true
	for wid in waiter_ids:
		var o: Dictionary = waiter_orders.get(wid, {})
		if not o.is_empty() and String(o.get("customer_id", "")) == customer_id:
			return true
	return false

func place_order(
	customer_id: String,
	seat_index: int,
	anchor_local: Vector3,
	focus_local: Vector3,
	item: String = "Coffee",
	require_seated: bool = false,
	source: String = "counter"
) -> Dictionary:
	var order: Dictionary = {
		"id": _next_order_id,
		"customer_id": customer_id,
		"seat_index": seat_index,
		"anchor_local": anchor_local,
		"focus_local": focus_local,
		"item": item,
		"require_seated": require_seated,
		"source": source,
		"cancelled": false,
		"created_ms": Time.get_ticks_msec(),
	}
	_next_order_id += 1
	pending_orders.append(order)
	order_queued.emit(order)
	return order

# Selects the next idle waiter in strict round-robin order so male and female
# waiters share table service evenly. Returns {"waiter_id": String, "order": Dictionary}
# or {} when no order is pending or all waiters are busy.
func try_dispatch_next() -> Dictionary:
	if pending_orders.is_empty() or waiter_ids.is_empty():
		return {}
	var count: int = waiter_ids.size()
	for offset in count:
		var idx: int = (_rr_index + offset) % count
		var wid: String = waiter_ids[idx]
		if get_state(wid) == State.IDLE_AT_COUNTER:
			var order: Dictionary = pending_orders.pop_front()
			_rr_index = (idx + 1) % count
			waiter_orders[wid] = order
			waiter_states[wid] = State.EXITING_COUNTER
			order_dispatched.emit(order, wid)
			return {"waiter_id": wid, "order": order}
	return {}

func mark_served(waiter_id: String) -> Dictionary:
	var order: Dictionary = waiter_orders.get(waiter_id, {})
	if order.is_empty():
		return {}
	waiter_orders[waiter_id] = {}
	waiter_states[waiter_id] = State.RETURNING_TO_COUNTER
	order_served.emit(order, waiter_id)
	return order

func mark_idle(waiter_id: String) -> void:
	waiter_orders[waiter_id] = {}
	waiter_states[waiter_id] = State.IDLE_AT_COUNTER

# Cancels pending and in-flight orders belonging to customer_id.
# Returns array of waiter IDs that must abort delivery and return to counter.
func cancel_for_customer(customer_id: String, reason: String = "customer_left") -> Array[String]:
	var remaining: Array[Dictionary] = []
	for o in pending_orders:
		if String(o.get("customer_id", "")) == customer_id:
			o["cancelled"] = true
			order_cancelled.emit(o, "", reason)
		else:
			remaining.append(o)
	pending_orders = remaining

	var abort_waiters: Array[String] = []
	for wid in waiter_ids:
		var o: Dictionary = waiter_orders.get(wid, {})
		if not o.is_empty() and String(o.get("customer_id", "")) == customer_id:
			o["cancelled"] = true
			waiter_orders[wid] = {}
			order_cancelled.emit(o, wid, reason)
			var st: int = get_state(wid)
			if st == State.EXITING_COUNTER or st == State.GOING_TO_TABLE or st == State.SERVING_TABLE:
				waiter_states[wid] = State.RETURNING_TO_COUNTER
				abort_waiters.append(wid)
	return abort_waiters

func reset() -> void:
	pending_orders.clear()
	_rr_index = 0
	for wid in waiter_ids:
		waiter_orders[wid] = {}
		waiter_states[wid] = State.IDLE_AT_COUNTER
