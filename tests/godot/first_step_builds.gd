extends RefCounted
## Build the sample solutions of the first steps after the tutorial and of
## the next steps to the first home (in [NextStepBuilds]), two designs of
## each (DESIGN.md, 5.3), with the placements of [SampleBuilds].

const SampleBuilds := preload("res://tests/godot/sample_builds.gd")
const NextStepBuilds := preload("res://tests/godot/next_step_builds.gd")

## The first and the next steps after the tutorial, two designs each
## (DESIGN.md, 5.3): the mission ID -> the methods which build a solution on a new site.
const FIRST_STEPS := {
    "lunch_outside": ["lunch_with_bench", "lunch_with_chairs"],
    "wind_wall": ["wind_wall_with_bench", "wind_wall_with_chairs"],
    "tool_shed": ["narrow_shed", "wide_shed"],
    "painting_hut": ["hut", "hut_with_table"],
    "night_room": ["night_room", "night_room_wide"],
    "little_kitchen": ["little_kitchen", "little_kitchen_reversed"],
    "washroom": ["washroom", "washroom_first"],
    "bird_lookout": ["lookout", "lookout_with_chairs"],
    "room_upstairs": ["room_upstairs", "room_up_the_ladder"],
    "summer_bedrooms": ["bedrooms_side_by_side", "bedrooms_upstairs"],
}

var builds: SampleBuilds
var content: ContentDb
## The designs of the next steps (M08-M11).
var next: NextStepBuilds


func _init(db: ContentDb) -> void:
    content = db
    builds = SampleBuilds.new(db)
    next = NextStepBuilds.new(builds)


## Build every sample solution of the mission on its own new site.
func solutions(mission_id: String) -> Array[WorldGrid]:
    var grids: Array[WorldGrid] = []
    for method in FIRST_STEPS.get(mission_id, []):
        var grid := builds.new_site(str(content.mission(mission_id)["site_id"]))
        var target: Object = self if has_method(method) else next
        target.call(method, grid)
        grids.append(grid)
    return grids


func lunch_with_bench(grid: WorldGrid) -> void:
    builds.place(grid, "bench_basic", 4, 0)
    builds.place(grid, "table_basic", 7, 0)
    builds.place(grid, "lamp_street", 10, 0)


func lunch_with_chairs(grid: WorldGrid) -> void:
    builds.place(grid, "chair_basic", 6, 0)
    builds.place(grid, "table_basic", 7, 0)
    builds.place(grid, "chair_basic", 9, 0, true)
    builds.place(grid, "lamp_street", 3, 0)
    builds.place(grid, "tree_small", 12, 0)


func wind_wall_with_bench(grid: WorldGrid) -> void:
    builds.place(grid, "bench_basic", 5, 0)
    builds.place(grid, "wall_wood", 8, 0)


func wind_wall_with_chairs(grid: WorldGrid) -> void:
    builds.place(grid, "chair_basic", 5, 0)
    builds.place(grid, "chair_basic", 6, 0)
    builds.place(grid, "wall_short", 7, 0)
    builds.place(grid, "flower_bed", 8, 0)
    builds.place(grid, "flower_bed", 10, 0)


## A shed of two walls with a roof on top: no door, nobody needs to go in.
func narrow_shed(grid: WorldGrid) -> void:
    builds.place(grid, "wall_wood", 6, 0)
    builds.place(grid, "wall_wood", 8, 0)
    builds.place(grid, "roof_flat", 6, 6)


func wide_shed(grid: WorldGrid) -> void:
    builds.place(grid, "wall_wood", 10, 0)
    builds.place(grid, "wall_wood", 14, 0)
    builds.place_row(grid, "roof_flat", 10, 14, 6)
    builds.place(grid, "grass_patch", 4, 0)


## The hut has its door towards the entry on the left.
func hut(grid: WorldGrid) -> void:
    builds.wall_with_door(grid, 4, 0)
    builds.place(grid, "chair_basic", 5, 0)
    builds.place(grid, "lamp_basic", 6, 0)
    builds.place(grid, "wall_wood", 8, 0)
    builds.place_row(grid, "roof_flat", 4, 8, 6)


func hut_with_table(grid: WorldGrid) -> void:
    builds.wall_with_door(grid, 8, 0)
    builds.place(grid, "lamp_basic", 9, 0)
    builds.place(grid, "table_basic", 10, 0)
    builds.place(grid, "chair_basic", 12, 0, true)
    builds.place(grid, "window_basic", 11, 3)
    builds.place(grid, "wall_wood", 14, 0)
    builds.place_row(grid, "roof_flat", 8, 14, 6)


func night_room(grid: WorldGrid) -> void:
    builds.wall_with_door(grid, 4, 0)
    builds.place(grid, "bed_single", 5, 0)
    builds.place(grid, "chair_basic", 8, 0)
    builds.place(grid, "lamp_basic", 9, 0)
    builds.place(grid, "wall_wood", 10, 0)
    builds.place_row(grid, "roof_flat", 4, 10, 6)


func night_room_wide(grid: WorldGrid) -> void:
    builds.place(grid, "tree_small", 1, 0)
    builds.wall_with_door(grid, 6, 0)
    builds.place(grid, "lamp_basic", 7, 0)
    builds.place(grid, "chair_basic", 8, 0)
    builds.place(grid, "window_basic", 9, 2)
    builds.place(grid, "bed_single", 12, 0, true)
    builds.place(grid, "wall_wood", 16, 0)
    builds.place_row(grid, "roof_flat", 6, 16, 6)


func little_kitchen(grid: WorldGrid) -> void:
    builds.wall_with_door(grid, 4, 0)
    builds.place(grid, "bed_single", 5, 0)
    builds.place(grid, "table_basic", 8, 0)
    builds.place(grid, "chair_basic", 10, 0, true)
    builds.place(grid, "stove_basic", 11, 0)
    builds.place(grid, "sink_basic", 13, 0)
    builds.place(grid, "wall_wood", 16, 0)
    builds.place_row(grid, "roof_flat", 4, 16, 6)


func little_kitchen_reversed(grid: WorldGrid) -> void:
    builds.place(grid, "bench_basic", 0, 0)
    builds.place(grid, "grass_patch", 3, 0)
    builds.wall_with_door(grid, 6, 0)
    builds.place(grid, "sink_basic", 7, 0)
    builds.place(grid, "stove_basic", 9, 0)
    builds.place(grid, "chair_basic", 11, 0)
    builds.place(grid, "table_basic", 12, 0)
    builds.place(grid, "window_basic", 10, 3)
    builds.place(grid, "window_basic", 14, 3)
    builds.place(grid, "bed_single", 15, 0, true)
    builds.place(grid, "wall_wood", 18, 0)
    builds.place_row(grid, "roof_flat", 6, 18, 6)
