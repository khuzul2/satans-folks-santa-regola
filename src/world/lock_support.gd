class_name LockSupport
extends RefCounted
## Sets an Interactable up for a locked or unlocked thing. Shared by Door and Container.


## `locked` false: a plain press with `open_prompt`. Locked: the key opens at once, else the lock
## is picked by holding (time by strength and Soul.modifier(&"lockpick_time")), noisily.
static func configure(i: Interactable, locked: bool, key_id: StringName, strength: LockRules.Strength,
		tuning: InteractTuning, open_prompt: StringName) -> void:
	i.enabled = true
	i.hold_noise_radius = 0.0
	if not locked:
		i.prompt_key = open_prompt
		i.hold_time = 0.0
		return
	if key_id != &"" and Game.has_item(key_id):
		i.prompt_key = &"PROMPT_UNLOCK"
		i.hold_time = 0.0
		return
	i.prompt_key = &"PROMPT_PICK"
	i.hold_time = LockRules.pick_time(tuning.pick_simple_s, tuning.pick_strong_s, strength,
			Soul.modifier(&"lockpick_time"))
	if i.hold_time <= 0.0:                     # Avarice: the lock opens at once, with a press and no noise
		i.prompt_key = &"PROMPT_UNLOCK"
		return
	i.hold_noise_radius = tuning.pick_noise_radius_m
	i.hold_noise_interval = tuning.pick_noise_interval_s
