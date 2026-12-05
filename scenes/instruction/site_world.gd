class_name SiteWorld
extends RefCounted
## Build the scenery of the instruction (DESIGN.md, 7, "The instruction"): a
## sunny morning on the building site, the worker's mat on the packed earth,
## a pallet of bricks, a stack of planks, the cones, the fence, and the tower
## crane of the cooperative behind them.

const CRANE := Color(1.0, 0.76, 0.1)


## Add the whole scenery to the parent.
static func build(parent: Node3D) -> void:
    var environment := Environment.new()
    var sky_material := ProceduralSkyMaterial.new()
    sky_material.sky_top_color = Color(0.3, 0.55, 0.85)
    sky_material.sky_horizon_color = Color(0.85, 0.88, 0.9)
    sky_material.ground_horizon_color = Color(0.75, 0.7, 0.6)
    sky_material.ground_bottom_color = Color(0.4, 0.33, 0.25)
    var sky := Sky.new()
    sky.sky_material = sky_material
    environment.background_mode = Environment.BG_SKY
    environment.sky = sky
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
    environment.ambient_light_energy = 0.5
    environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    var world_environment := WorldEnvironment.new()
    world_environment.environment = environment
    parent.add_child(world_environment)

    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-50, -35, 0)
    sun.light_color = Color(1.0, 0.95, 0.85)
    sun.light_energy = 1.0
    sun.shadow_enabled = true
    parent.add_child(sun)

    _build_ground(parent)
    _build_props(parent)
    _build_crane(parent)


static func _box(
    parent: Node3D, size: Vector3, color: Color, at_position: Vector3, turn := 0.0
) -> MeshInstance3D:
    var mesh := BoxMesh.new()
    mesh.size = size
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = 0.9
    var instance := MeshInstance3D.new()
    instance.mesh = mesh
    instance.material_override = material
    instance.position = at_position
    instance.rotation_degrees.y = turn
    parent.add_child(instance)
    return instance


static func _build_ground(parent: Node3D) -> void:
    _box(parent, Vector3(200, 0.2, 200), Color(0.4, 0.56, 0.26), Vector3(0, -0.12, 0))
    _box(parent, Vector3(9, 0.2, 9), Color(0.55, 0.42, 0.3), Vector3(0, -0.112, 0.5))
    # The mat, a little thicker than nothing, so that the hands and the toes
    # rest on its top at y = 0.
    _box(parent, Vector3(0.9, 0.012, 2.1), Color(0.2, 0.5, 0.45), Vector3(0, -0.006, 0.3))


static func _build_props(parent: Node3D) -> void:
    # A pallet of bricks.
    var pallet := Node3D.new()
    pallet.position = Vector3(-1.7, 0, -0.9)
    pallet.rotation_degrees.y = 20.0
    parent.add_child(pallet)
    _box(pallet, Vector3(0.8, 0.12, 0.8), Color(0.62, 0.48, 0.3), Vector3(0, 0.06, 0))
    for layer in range(4):
        for row in range(3):
            var turn := 0.0 if layer % 2 == 0 else 90.0
            var offset := Vector3((row - 1) * 0.25, 0.18 + layer * 0.12, 0)
            if turn != 0.0:
                offset = Vector3(0, offset.y, (row - 1) * 0.25)
            var size := Vector3(0.23, 0.11, 0.74) if turn == 0.0 else Vector3(0.74, 0.11, 0.23)
            _box(pallet, size, Color(0.72, 0.3, 0.2).darkened(0.05 * (row % 2)), offset)

    # A stack of planks.
    for i in range(5):
        _box(
            parent,
            Vector3(0.24, 0.05, 2.4),
            Color(0.82, 0.66, 0.42).darkened(0.04 * (i % 2)),
            Vector3(1.6 + (i % 2) * 0.03, 0.025 + i * 0.05, -0.2),
            -8.0
        )

    # The cones.
    var cone_mesh := CylinderMesh.new()
    cone_mesh.top_radius = 0.02
    cone_mesh.bottom_radius = 0.13
    cone_mesh.height = 0.4
    var cone_material := StandardMaterial3D.new()
    cone_material.albedo_color = Color(1.0, 0.4, 0.1)
    for at_position in [Vector3(1.2, 0.2, 1.8), Vector3(-1.3, 0.2, 1.9), Vector3(-2.4, 0.2, 0.6)]:
        var cone := MeshInstance3D.new()
        cone.mesh = cone_mesh
        cone.material_override = cone_material
        cone.position = at_position
        parent.add_child(cone)

    # The fence around the site.
    for i in range(10):
        var x := -4.5 + i
        _box(parent, Vector3(0.05, 1.2, 0.05), Color(0.6, 0.6, 0.62), Vector3(x, 0.6, -4.0))
        _box(
            parent,
            Vector3(0.98, 1.0, 0.01),
            Color(0.75, 0.78, 0.8, 1.0),
            Vector3(x + 0.5, 0.6, -4.0)
        )


## The tower crane of the cooperative behind the site.
static func _build_crane(parent: Node3D) -> void:
    var crane := Node3D.new()
    crane.position = Vector3(3.5, 0, -7.0)
    parent.add_child(crane)
    var height := 9.0
    _box(crane, Vector3(1.2, 0.4, 1.2), Color(0.5, 0.5, 0.5), Vector3(0, 0.2, 0))
    # The mast: four corner posts with rungs between them.
    for corner in [Vector2(-0.3, -0.3), Vector2(0.3, -0.3), Vector2(-0.3, 0.3), Vector2(0.3, 0.3)]:
        _box(crane, Vector3(0.08, height, 0.08), CRANE, Vector3(corner.x, height / 2.0, corner.y))
    for i in range(int(height / 0.75)):
        var y := 0.6 + i * 0.75
        _box(crane, Vector3(0.6, 0.05, 0.05), CRANE, Vector3(0, y, -0.3))
        _box(crane, Vector3(0.6, 0.05, 0.05), CRANE, Vector3(0, y, 0.3))
        _box(crane, Vector3(0.05, 0.05, 0.6), CRANE, Vector3(-0.3, y, 0))
        _box(crane, Vector3(0.05, 0.05, 0.6), CRANE, Vector3(0.3, y, 0))
    # The cab, the jib reaching over the site, the counter jib and its weight.
    _box(crane, Vector3(0.8, 0.7, 0.8), CRANE.darkened(0.1), Vector3(0.0, height + 0.35, -0.55))
    _box(crane, Vector3(9.0, 0.35, 0.35), CRANE, Vector3(-3.6, height + 0.9, 0))
    _box(crane, Vector3(3.0, 0.3, 0.3), CRANE, Vector3(1.8, height + 0.9, 0))
    _box(crane, Vector3(0.8, 0.9, 0.7), Color(0.45, 0.45, 0.48), Vector3(2.8, height + 0.4, 0))
    _box(crane, Vector3(0.12, 1.6, 0.12), CRANE, Vector3(0, height + 1.6, 0))
    # The rope and the hook, hanging above the bricks.
    _box(
        crane, Vector3(0.02, 5.6, 0.02), Color(0.2, 0.2, 0.2), Vector3(-5.2, height + 0.9 - 2.8, 0)
    )
    _box(crane, Vector3(0.18, 0.25, 0.1), Color(0.3, 0.3, 0.32), Vector3(-5.2, height - 4.95, 0))
