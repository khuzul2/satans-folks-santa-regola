class_name Cond
extends Resource
## Base of all dialogue and content conditions (architecture.md 10). Typed resources, never expressions.
## The rules layer reads the subclass; this base only carries the negation flag.

@export var negate: bool = false
