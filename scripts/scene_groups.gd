class_name SceneGroups
extends RefCounted
# Members of one or more groups that sit directly under a level root. A level root
# holds over a thousand children, so asking the tree for the group is far cheaper
# than walking every child and testing it, which the per-tick loops used to do.

static func under(scene: Node, groups: Array) -> Array[Node]:
	var result: Array[Node] = []
	if not scene.is_inside_tree():
		for member in scene.get_children():
			for group in groups:
				if member.is_in_group(group):
					result.append(member)
					break
		return result
	var tree := scene.get_tree()
	var seen := {}
	for group in groups:
		for member in tree.get_nodes_in_group(group):
			if member.get_parent() == scene and not seen.has(member):
				seen[member] = true
				result.append(member)
	return result
