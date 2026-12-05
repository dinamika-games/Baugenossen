extends RefCounted
## Build the sample solutions of the next steps between the small home and the
## first home, two designs of each (DESIGN.md, 5.3), with the placements of
## [SampleBuilds].

const SampleBuilds := preload("res://tests/godot/sample_builds.gd")

var builds: SampleBuilds


func _init(sample_builds: SampleBuilds) -> void:
    builds = sample_builds


## The bedroom on the left, the washroom behind an inner door on the right.
func washroom(grid: WorldGrid) -> void:
    builds.wall_with_door(grid, 4, 0)
    builds.place(grid, "bed_single", 5, 0)
    builds.wall_with_door(grid, 10, 0)
    builds.place(grid, "toilet_basic", 11, 0)
    builds.place(grid, "sink_basic", 12, 0)
    builds.place(grid, "wall_wood", 16, 0)
    builds.place_row(grid, "roof_flat", 4, 16, 6)


## The washroom first, then the bedroom, with a lamp in each and a tree; the
## doorways stay free.
func washroom_first(grid: WorldGrid) -> void:
    builds.wall_with_door(grid, 4, 0)
    builds.place(grid, "toilet_basic", 5, 0)
    builds.place(grid, "sink_basic", 6, 0)
    builds.place(grid, "lamp_basic", 8, 0)
    builds.wall_with_door(grid, 10, 0)
    builds.place(grid, "lamp_basic", 11, 0)
    builds.place(grid, "window_basic", 12, 3)
    builds.place(grid, "bed_single", 13, 0, true)
    builds.place(grid, "wall_wood", 16, 0)
    builds.place_row(grid, "roof_flat", 4, 16, 6)
    builds.place(grid, "tree_small", 17, 0)


## A platform on two walls; the floor overhangs to the left over the ladder.
func lookout(grid: WorldGrid) -> void:
    builds.place(grid, "wall_wood", 6, 0)
    builds.place(grid, "wall_wood", 10, 0)
    builds.place_row(grid, "floor_wood", 4, 10, 6)
    builds.place(grid, "ladder_basic", 4, 0)
    builds.place(grid, "bench_basic", 6, 6)


func lookout_with_chairs(grid: WorldGrid) -> void:
    builds.place(grid, "tree_small", 1, 0)
    builds.place(grid, "wall_wood", 10, 0)
    builds.place(grid, "wall_wood", 14, 0)
    builds.place_row(grid, "floor_wood", 8, 16, 6)
    builds.place(grid, "ladder_basic", 8, 0)
    builds.place(grid, "chair_basic", 10, 6)
    builds.place(grid, "chair_basic", 11, 6)
    builds.place(grid, "lamp_basic", 13, 6)


## Two storeys, the stairs inside, the bedroom upstairs.
func room_upstairs(grid: WorldGrid) -> void:
    builds.wall_with_door(grid, 4, 0)
    builds.place(grid, "wall_wood", 16, 0)
    builds.place(grid, "chair_basic", 5, 0)
    builds.place(grid, "table_basic", 6, 0)
    builds.place(grid, "stairs_basic", 9, 0)
    builds.place_row(grid, "floor_wood", 4, 16, 6)
    builds.place(grid, "wall_wood", 4, 6)
    builds.place(grid, "wall_wood", 16, 6)
    builds.place(grid, "bed_single", 5, 6)
    builds.place_row(grid, "roof_flat", 4, 16, 12)


## A narrower house with a ladder instead of the stairs, a window and a lamp.
func room_up_the_ladder(grid: WorldGrid) -> void:
    builds.wall_with_door(grid, 6, 0)
    builds.place(grid, "ladder_basic", 7, 0)
    builds.place(grid, "chair_basic", 9, 0)
    builds.place(grid, "lamp_basic", 10, 0)
    builds.place(grid, "wall_wood", 12, 0)
    builds.place_row(grid, "floor_wood", 6, 12, 6)
    builds.place(grid, "wall_wood", 6, 6)
    builds.place(grid, "wall_wood", 12, 6)
    builds.place(grid, "bed_single", 8, 6, true)
    builds.place(grid, "lamp_basic", 11, 6)
    builds.place(grid, "window_basic", 9, 9)
    builds.place_row(grid, "roof_flat", 6, 12, 12)


## Two bedrooms side by side; the second one behind an inner door.
func bedrooms_side_by_side(grid: WorldGrid) -> void:
    builds.wall_with_door(grid, 4, 0)
    builds.place(grid, "bed_single", 5, 0)
    builds.place(grid, "table_basic", 8, 0)
    builds.place(grid, "chair_basic", 10, 0)
    builds.wall_with_door(grid, 12, 0)
    builds.place(grid, "bed_single", 13, 0)
    builds.place(grid, "chair_basic", 16, 0)
    builds.place(grid, "chair_basic", 17, 0)
    builds.place(grid, "wall_wood", 20, 0)
    builds.place_row(grid, "roof_flat", 4, 20, 6)


## The kitchen below, two bedrooms upstairs, a lamp in each, and a garden.
func bedrooms_upstairs(grid: WorldGrid) -> void:
    builds.wall_with_door(grid, 4, 0)
    builds.place(grid, "table_basic", 5, 0)
    builds.place(grid, "chair_basic", 7, 0)
    builds.place(grid, "chair_basic", 8, 0)
    builds.place(grid, "stairs_basic", 9, 0)
    builds.place(grid, "chair_basic", 15, 0)
    builds.place(grid, "wall_wood", 16, 0)
    builds.place_row(grid, "floor_wood", 4, 16, 6)
    builds.place(grid, "wall_wood", 4, 6)
    builds.place(grid, "bed_single", 5, 6)
    builds.place(grid, "lamp_basic", 8, 6)
    builds.wall_with_door(grid, 10, 6)
    builds.place(grid, "bed_single", 11, 6)
    builds.place(grid, "lamp_basic", 15, 6)
    builds.place(grid, "wall_wood", 16, 6)
    builds.place_row(grid, "roof_flat", 4, 16, 12)
    builds.place(grid, "tree_small", 20, 0)
    builds.place(grid, "grass_patch", 24, 0)
    builds.place(grid, "grass_patch", 26, 0)
