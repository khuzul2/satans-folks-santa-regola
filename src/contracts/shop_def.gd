class_name ShopDef
extends Resource
## What one person sells (studio/talk/plan.md, game-design.md 15). Ids: shop_. Built from content_src/shops.json.

@export var id: StringName
@export var npc_id: StringName
@export var refuses_at_status: int = -2              # nothing is sold at this Status or below
@export var offers: Array[ShopOffer] = []
