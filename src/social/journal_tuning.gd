class_name JournalTuning
extends Resource
## Numbers of the journal (content/rules/journal.tres).

const PATH: String = "res://content/rules/journal.tres"

@export var check_s: float = 0.25          # how often the journal looks at the run
@export var place_margin_m: float = 6.0    # a place is seen from this far outside its radius
@export var body_seen_m: float = 20.0      # a dead key person is recognised from this near
@export var ordinary_kept: int = 40        # day notes of the kinds that can come again and again
