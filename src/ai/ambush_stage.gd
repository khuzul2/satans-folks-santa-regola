class_name AmbushStage
extends Resource
## One stage of a night ambush's staging (P3-B). An AmbushType lists `pre_stages` (they run in order before the first burst) and
## `post_stages` (they run in order after the fight is won). A stage is a `kind` the WaveDirector has a handler for, and a length.
## Built-in kinds: &"tell" (the classic tell with the mist closing in at its end), &"darkness_in", &"eyes", &"mist_in",
## &"mist_out", &"darkness_out", &"reveal" (LOOK-8: one enemy shown in a shaft of moonlight, AmbushReveal;
## the director also runs it inside the tell, the first time a type is met). New kinds are plugged in with WaveDirector.register_stage().

const TELL: StringName = &"tell"
const DARKNESS_IN: StringName = &"darkness_in"
const EYES: StringName = &"eyes"
const MIST_IN: StringName = &"mist_in"
const MIST_OUT: StringName = &"mist_out"
const DARKNESS_OUT: StringName = &"darkness_out"
const REVEAL: StringName = &"reveal"

@export var kind: StringName = TELL
@export var duration_s: float = -1.0               # -1 = the type's tell length (tell) or the tuning's mist_in_s, mist_out_s, darkness_in_s, darkness_out_s
@export var subtitle: StringName = &""             # the line said when the stage starts ("" = none)


static func make(p_kind: StringName, p_duration_s: float = -1.0, p_subtitle: StringName = &"") -> AmbushStage:
	var s: AmbushStage = AmbushStage.new()
	s.kind = p_kind
	s.duration_s = p_duration_s
	s.subtitle = p_subtitle
	return s
