@tool
extends StaticBody3D
class_name Chunk

#a little slice of the world...

const VERTICES_PER_SIDE : int = 8
const SIZE : float = 128.0

@export var mesh_instance : MeshInstance3D

@export var hitbox : CollisionShape3D

@export var noise : FastNoiseLite
@export var selector_noise : FastNoiseLite

var chunk_position : Vector2i = Vector2i.ZERO

@export_tool_button("Generate chunk", "Mesh") var update_chunk : Callable = generate_mesh

var _dimension : Dimension = load("res://data/dimension/island.tres")

func _ready() -> void:
	generate_mesh()

func generate_mesh() -> void:
	var st : SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	_add_vertices(st)
	_add_indices(st)
	
	st.generate_normals()
	
	var mesh : ArrayMesh = st.commit()
	
	mesh_instance.mesh = mesh
	hitbox.shape = mesh.create_trimesh_shape()

func set_chunk_position(pos : Vector2i = Vector2i.ZERO) -> void:
	_G.generation.update_chunk_position(self, pos, chunk_position)
	chunk_position = pos
	
	mesh_instance.mesh = null
	hitbox.shape = null
	
	set_deferred("global_position", Vector3(chunk_position.x * SIZE, 0.0, chunk_position.y * SIZE))
	
	$Label3D.text = str(chunk_position)
	
	generate_mesh()
	#global_position = Vector3(chunk_position.x * quads, 0.0, chunk_position.y * quads)

func _add_vertices(st: SurfaceTool) -> void:
	var quads : float = float(VERTICES_PER_SIDE) - 1.0
	var step : float = SIZE / quads
	var half_size : float = SIZE * 0.5

	for x : int in range(VERTICES_PER_SIDE):
		for z : int in range(VERTICES_PER_SIDE):
			var px : float = float(x) * step - half_size
			var pz : float = float(z) * step - half_size
			var py : float = _get_point_height(x, z, quads)
			var uv : Vector2 = Vector2(
				float(x) / quads,
				float(z) / quads
			)

			st.set_uv(uv)
			st.set_color(_dimension.terrain_gradient.sample((0.75 + py) / 1.75))
			var start_height : float = _dimension.terrain_max_height / 5.0
			st.add_vertex(Vector3(px, start_height + py  * _dimension.terrain_max_height, pz))
			

func _add_indices(st: SurfaceTool) -> void:
	var quads_per_side : int = VERTICES_PER_SIDE - 1

	for z: int in range(quads_per_side):
		for x: int in range(quads_per_side):
			var a: int = z * VERTICES_PER_SIDE + x
			var b: int = a + 1
			var c: int = a + VERTICES_PER_SIDE
			var d: int = c + 1

			# Clockwise winding, so the plane faces up
			st.add_index(a)
			st.add_index(c)
			st.add_index(b)

			st.add_index(b)
			st.add_index(c)
			st.add_index(d)

func _get_point_height(x : int, z : int, quads : float) -> float:
	var cx : float = x + chunk_position.x * quads
	var cz : float = z + chunk_position.y * quads
	
	return noise.get_noise_2d(cx, cz)
