class_name Chunk
extends RefCounted

var cx: int
var cz: int
var uid: int
var data: PackedByteArray
var mesh_state := 0   # 0 = not meshed, 1 = meshing, 2 = meshed
var gen_hash := 0   # hash of the generated blocks (before edits): identical seeds must give identical values
var stale := false    # edited while meshing
var sections: Array = []


func _init(p_cx: int, p_cz: int, p_uid: int, p_data: PackedByteArray) -> void:
	cx = p_cx
	cz = p_cz
	uid = p_uid
	data = p_data
	sections.resize(Blocks.SECTIONS)
