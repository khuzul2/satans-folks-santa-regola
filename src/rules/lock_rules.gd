class_name LockRules
extends RefCounted
## Pure lock rules (game-design.md 3): a key opens at once; otherwise the lock is picked by holding
## the button, with no tool. Simple locks take 6 s, strong ones 12 s, times the Soul modifier.

enum Strength { SIMPLE, STRONG }


static func pick_time(simple_s: float, strong_s: float, strength: Strength, modifier: float) -> float:
	var base: float = strong_s if strength == Strength.STRONG else simple_s
	return base * maxf(modifier, 0.0)
