extends TestCase
## PM1-R2-V: the indoor cull hides only the far tree levels (LOD2 and billboards) of the coarse cells.


func _coarse_mm(node_name: String) -> MultiMeshInstance3D:
	var coarse: Node3D = Node3D.new()
	coarse.name = "Coarse"
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = node_name
	coarse.add_child(mmi)
	return mmi


func test_far_levels_are_hidden_and_near_levels_kept() -> void:
	assert_true(IndoorCull._is_far_tree_level(_coarse_mm("pine-1_L2_3_4")), "LOD2 is far")
	assert_true(IndoorCull._is_far_tree_level(_coarse_mm("gnarled-tree-3_L3_-2_7")), "billboard is far")
	assert_false(IndoorCull._is_far_tree_level(_coarse_mm("pine-1_L1_3_4")), "LOD1 stays")


func test_not_a_coarse_cell() -> void:
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = "pine-1_L3"
	assert_false(IndoorCull._is_far_tree_level(mmi), "no parent, no cull")
