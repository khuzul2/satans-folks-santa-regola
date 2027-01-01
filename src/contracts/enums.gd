class_name Enums
extends RefCounted
## Shared enums (architecture.md 5.3). Order is fixed: the integers go into saves
## and shader parameters. Add new values at the end only.

enum Phase { DAWN, DAY, DUSK, NIGHT }
enum Bell { PRIME, MASS, SEXT, VESPERS, COMPLINE, MIDNIGHT }
enum Weather { CLEAR, FOG, RAIN, STORM, DRIZZLE }   # CLEAR is the plain overcast day; saves store the number, so only append
enum Sin { IRE, LUST, AVARICE, PRIDE }
enum WoundTier { UNHURT, GLANCING, MINOR, MAJOR, GRIEVOUS, DEAD }
enum AgeGroup { ADULT, CHILD, NOT_HUMAN }
enum Faction { VILLAGE, CHURCH, INQUISITION, WILD, MICLET, PLAGUE, DEMON, HOLLOW, CULT }
enum BodyPart { HEAD, TORSO, ARM_L, ARM_R, LEG_L, LEG_R, SHIELD }
enum MoveKind { LIGHT, HEAVY, RIPOSTE, SHOVE, BASH, SHOT, THROW, EXECUTION }
enum HitOutcome { HIT, BLOCKED, PARRIED, EVADED }
enum Reaction { NONE, FLINCH, STAGGER, KNOCKDOWN, DISARM, GUARD_BREAK, DEATH }
enum Alert { CALM, INVESTIGATE, ALERTED }          # suspicion 0, 40, 100
enum EvidenceKind { BODY, BLOOD, PRINT, MISSING_GOODS }
enum DeedRepeat { ONCE, PER_SUBJECT, PER_SUBJECT_AND_DAY, PER_DAY, PER_HOUR, ALWAYS }
enum WitnessKind { SIGHT, SOUND }
enum Surface { MUD, GRASS, STONE, WOOD, WATER, SNOW }
enum CedeSituation { COMBAT, DIALOGUE, EXPLORE, DREAM }
enum CedeRefusal { NONE, NO_USE, ON_COOLDOWN, WARDED, RENOUNCED, TARGET_FORBIDDEN }
enum Ending { PRINCE, USURPER, PURGE, RENUNCIATION }
enum RunEnd { DEATH, SURRENDER, CAPTURE, ENDING }
enum DoorState { CLOSED, OPEN, LOCKED, BROKEN }     # WorldState.doors values

# Damage tags are bit flags: HitInfo.tags and *.resist_tags
const TAG_SLASH: int = 1
const TAG_BLUNT: int = 2
const TAG_PIERCE: int = 4
const TAG_SILVER: int = 8
const TAG_FIRE: int = 16
const TAG_HEMLOCK: int = 256                         # 32, 64 and 128 belong to CombatRules
