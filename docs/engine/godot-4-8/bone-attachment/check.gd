extends SceneTree
## Run: godot --headless --path . -s check.gd
## The glTF has a hat that is a child of the bone "head" (at y 1.3). The import
## makes a BoneAttachment3D "head" with the hat in it. Outside the scene tree,
## the code adds the transforms of the parents to find the hat.


func _initialize() -> void:
	print("CHECK version ", Engine.get_version_info().string)
	var top: Node3D = (load("res://bone_hat.gltf") as PackedScene).instantiate()
	var attachment: BoneAttachment3D = top.find_children("*", "BoneAttachment3D", true, false)[0]
	var skeleton := attachment.get_parent() as Skeleton3D
	var bone := skeleton.find_bone(attachment.bone_name)
	var hat: MeshInstance3D = attachment.get_child(0)
	print("CHECK out of the tree: the attachment %s (bone %s) has the origin %s; the pose of the bone has the origin %s" % [
			attachment.name, attachment.bone_name, attachment.transform.origin, skeleton.get_bone_global_pose(bone).origin])
	print("CHECK out of the tree: the hat by the transforms of its parents is at y %.3f; with the pose of the bone, at y %.3f" % [
			_up_to(top, hat, false).origin.y, _up_to(top, hat, true).origin.y])
	root.add_child(top)
	await process_frame
	await process_frame
	print("CHECK in the tree: the attachment has the origin %s; the hat is at y %.3f" % [attachment.transform.origin, hat.global_position.y])
	quit()


func _up_to(top: Node, node: Node3D, with_bone: bool) -> Transform3D:
	var t := node.transform
	var parent := node.get_parent()
	while parent != null and parent != top:
		var local := (parent as Node3D).transform
		if with_bone and parent is BoneAttachment3D:
			var skeleton := parent.get_parent() as Skeleton3D
			local = skeleton.get_bone_global_pose(skeleton.find_bone((parent as BoneAttachment3D).bone_name))
		t = local * t
		parent = parent.get_parent()
	return t
