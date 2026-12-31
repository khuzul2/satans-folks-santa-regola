class_name JournalDef
extends Resource
## The words of the player's journal and when each is written (game-design.md 14). Built from content_src/journal.json
## into content/journal/journal.tres (tools/validate/build_journal.tscn). Id: journal.

const ID: StringName = &"journal"

@export var id: StringName
@export var status_keys: Dictionary[int, StringName] = {}       # Status, -2 to 2
@export var suns_keys: Dictionary[int, StringName] = {}         # Shadow level, 1 to 6
@export var deeds_none_key: StringName
@export var deeds: Array[JournalDeed] = []                      # in the order of the page
@export var leads: Array[JournalLead] = []                      # the first whose conditions hold is the one on the page
@export var lead_none_key: StringName
@export var notes: Array[JournalLead] = []                      # all whose conditions hold
@export var stories: Array[JournalStory] = []
@export var people: Array[JournalPerson] = []                   # the key persons
@export var places: Array[JournalPlace] = []
@export var day_keys: Dictionary[StringName, StringName] = {}           # kind of line -> key
@export var truth_found_keys: Dictionary[StringName, StringName] = {}   # truth id -> the line of the day it was found
@export var date_keys: Dictionary[int, StringName] = {}                  # month -> "{day} October"
@export var head_keys: Dictionary[StringName, StringName] = {}          # heading or standing word -> key
