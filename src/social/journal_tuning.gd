class_name JournalTuning
extends Resource
## Numbers of the journal (content/rules/journal.tres).

const PATH: String = "res://content/rules/journal.tres"

@export var check_s: float = 0.25          # how often the journal looks at the run
@export var place_margin_m: float = 6.0    # a place is seen from this far outside its radius
@export var body_seen_m: float = 20.0      # a dead key person is recognised from this near
@export var ordinary_kept: int = 40        # day notes of the kinds that can come again and again
@export var stone_near_m: float = 12.0     # a named stone is on the map once the player has been this near
@export var read_walk_mps: float = 1.4     # walking pace with the journal open
@export var read_fall_s: float = 0.35      # off the ground for longer than this drops the book
