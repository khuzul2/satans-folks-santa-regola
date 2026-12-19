class_name DismemberTuning
extends Resource
## Numbers of dismemberment (architecture.md 6.4). content/rules/dismember.tres.

@export var max_limbs: int = 24                      # live severed limbs in the world; the oldest retire first
@export var limb_life_s: float = 120.0               # a limb lies this long, then retires
@export var retire_s: float = 1.5                    # a retiring limb sinks into the ground over this long
@export var retire_sink_m: float = 0.45
@export var impulse_base: float = 0.9                # m/s along the blow
@export var impulse_per_damage: float = 0.015
@export var impulse_up: float = 1.2
@export var impulse_scatter: float = 0.4
@export var spin: float = 5.0                        # rad/s, per axis at most
@export var spray_body_s: float = 3.0                # the stump on the body sprays this long
@export var spray_limb_s: float = 1.0
@export var pool_body_radius_m: float = 0.55
@export var pool_limb_radius_m: float = 0.3
@export var min_box_m: float = 0.07                  # the collision box of a limb is never thinner than this
@export var limb_friction: float = 0.8
@export var limb_bounce: float = 0.05
@export var linear_damp: float = 0.4
@export var angular_damp: float = 1.2
## Mass in kg of each segment 0..12 (torso, head, pelvis, upper arm L, forearm L, hand L, R ..., thigh L, calf L, thigh R, calf R).
@export var segment_mass_kg: PackedFloat32Array = PackedFloat32Array([30.0, 5.0, 12.0, 2.5, 1.6, 0.5, 2.5, 1.6, 0.5, 8.0, 5.5, 8.0, 5.5])
@export var rng_stream: StringName = &"dismember"
