class_name DeedBooking
extends RefCounted
## The answer of DeedRules.book(): what a deed is worth now, and what to remember about it.

var booked: bool = false
var shadow_points: int = 0
var standing_delta: int = 0           # hundredths
var deed_id: StringName = &""
var cap_group: StringName = &""
var memory_key: String = ""           # key into the "last time" dictionary; "" = none
var memory_value: float = 0.0
