class_name SiteView
extends Node2D
## Draw a site as a side-view cutaway (DESIGN.md, 2.1 and 7): the sky, the
## ground, the parts, the preview of the carried part, the crane, the
## highlights, the alignment guides and the residents. Grid y grows upwards;
## the screen y grows downwards, so the cell (x, y) is drawn at
## (x, height - 1 - y). The view never changes the grid.

const CELL := 32.0
const GROUND_DEPTH := 3.0
## How far the ground and the hills reach beyond the site on both sides.
const WORLD_MARGIN := 4000.0
## The draw order of the layers (back to front).
const LAYER_ORDER := ["background", "window", "volume", "decor", "surface", "edge_v", "edge_h"]
## The plain soil below the tiles of the ground (the colour into which the
## tiles fade at the bottom; see dev/sprites/cut_ground.py).
const SOIL := Color8(135, 85, 49)
## How often a tile of the ground shows a find (a fossil, something lost),
## never two next to each other.
const FIND_CHANCE := 0.5
## The size of the counts over the cards of the yard, and the width of their
## black outline.
const COUNT_SIZE := 24
const COUNT_OUTLINE := 8

var grid: WorldGrid
## The hook in cells (grid coordinates, y up).
var hook := Vector2(4, 8)
## What the hook carries: {"definition": PartDef, "anchor": Vector2i,
## "mirrored": bool, "variant": int, "ok": bool}, or {}.
var preview: Dictionary = {}
## Whether the empty hook would lift the [member pointed] part.
var remove_mode := false
## What hangs under the hook: {"definition", "mirrored", "variant"}, or {}.
var carried: Dictionary = {}
## The yard left of the site: the kinds of the level's parts, and the card
## the hook is over (-1 for none).
var yard: Array[String] = []
## How many of each kind are left: part ID -> count (see [PartSupply]).
var yard_counts: Dictionary = {}
## The cards of the yard: Rect2(left, 0, width, height) in cells, one for
## each kind, as large as the part.
var yard_cards: Array[Rect2] = []
var yard_pointed := -1
## The instance the remove or move tool points at (0 for none).
var pointed := 0
## The instances and cells to highlight (unmet objectives, problems).
var highlighted: Array = []
var show_guides := false
var high_contrast := false
## The residents: Array of {"look", "position" (cells, float), "step"}.
var residents: Array = []
## A speech bubble: {"text": String, "position": Vector2 (cells)} or {}.
var bubble: Dictionary = {}
## The looks of the crane which the residents gave: look -> true (see
## [Recognition]).
var looks: Dictionary = {}

## The tiles of the ground from the left end of the world (see
## [method _ground_plan]).
var _ground_tiles: Array[Texture2D] = []


func site_size() -> Vector2:
    return Vector2(grid.width, grid.height) * CELL


## The screen position of a grid point (cells, y up).
func to_screen(point: Vector2) -> Vector2:
    return Vector2(point.x * CELL, (grid.height - point.y) * CELL)


## The grid point (cells, y up) of a screen position.
func to_grid(screen: Vector2) -> Vector2:
    return Vector2(screen.x / CELL, grid.height - screen.y / CELL)


func part_rect(definition: PartDef, anchor: Vector2i) -> Rect2:
    var size := definition.footprint
    match definition.layer:
        "edge_h":
            return Rect2(anchor.x * CELL, (grid.height - anchor.y) * CELL - 4.0, size.x * CELL, 8.0)
        "edge_v":
            return Rect2(
                anchor.x * CELL - 4.0, (grid.height - anchor.y - size.y) * CELL, 8.0, size.y * CELL
            )
        _:
            return Rect2(
                anchor.x * CELL,
                (grid.height - anchor.y - size.y) * CELL,
                size.x * CELL,
                size.y * CELL
            )


func _draw() -> void:
    if grid == null:
        return
    var size := site_size()
    _draw_hills(size)
    _draw_ground(size)
    _draw_grid_lines(size)
    var by_layer := {}
    for id in grid.sorted_ids():
        var instance: PartInstance = grid.instances[id]
        var layer := grid.definition_of(instance).layer
        if not by_layer.has(layer):
            by_layer[layer] = []
        by_layer[layer].append(instance)
    for layer in LAYER_ORDER:
        for instance in by_layer.get(layer, []):
            var definition := grid.definition_of(instance)
            var alpha := (
                0.35
                if instance.id == pointed and not remove_mode and not preview.is_empty()
                else 1.0
            )
            PartArt.draw_part(
                self,
                definition.visual_id,
                part_rect(definition, instance.anchor),
                instance.mirrored,
                instance.colour_variant,
                alpha
            )
    _draw_entry()
    _draw_highlights()
    if show_guides:
        _draw_guides(size)
    _draw_yard()
    _draw_preview()
    _draw_crane(size)
    for resident in residents:
        PartArt.draw_person(
            self, to_screen(resident["position"]), CELL, resident["look"], float(resident["step"])
        )
    _draw_bubble()


## The distant hills on the horizon behind the site, repeated sideways.
func _draw_hills(size: Vector2) -> void:
    var hills := Sprites.sprite("backdrop_hills")
    if hills == null:
        return
    var tile := Vector2(hills.get_width(), hills.get_height()) * (CELL * 6.0 / hills.get_height())
    var x := floorf(-WORLD_MARGIN / tile.x) * tile.x
    while x < size.x + WORLD_MARGIN:
        draw_texture_rect(hills, Rect2(Vector2(x, size.y - tile.y), tile), false)
        x += tile.x


## The ground under the site: the painted cut of the turf and the soil,
## repeated sideways, now and then with a find in the soil, and plain soil
## below it.
func _draw_ground(size: Vector2) -> void:
    draw_rect(Rect2(Vector2(-WORLD_MARGIN, size.y), Vector2(size.x + 2 * WORLD_MARGIN, 4000)), SOIL)
    # NOTE (mristin):
    # The tufts of the turf stick out a little above the ground line.
    var tile := Vector2(CELL * 4.0, CELL * 2.0)
    var first := floorf(-WORLD_MARGIN / tile.x) * tile.x
    var count := ceili((size.x + WORLD_MARGIN - first) / tile.x)
    var tiles := _ground_plan(count)
    if tiles.is_empty():
        draw_rect(
            Rect2(Vector2(-WORLD_MARGIN, size.y), Vector2(size.x + 2 * WORLD_MARGIN, 6)),
            Color("5f9a3f")
        )
        return
    for i in range(count):
        var at := Vector2(first + i * tile.x, size.y - CELL * 0.3)
        draw_texture_rect(tiles[i], Rect2(at, tile), false)


## The tiles of the ground, from the left end of the world: plain soil, and
## at random (always the same) a find, none twice before all were shown and
## never two finds or the same plain tile next to each other. Empty without
## the sprites.
func _ground_plan(count: int) -> Array[Texture2D]:
    if _ground_tiles.size() >= count:
        return _ground_tiles
    var plains := Sprites.variants("ground_tile")
    var finds := Sprites.variants("ground_find")
    if plains.is_empty():
        return _ground_tiles
    var random := RandomNumberGenerator.new()
    random.seed = 1848
    var deck: Array[Texture2D] = []
    var previous: Texture2D = null
    _ground_tiles.clear()
    for i in range(count):
        var texture: Texture2D = null
        if not finds.is_empty() and previous not in finds and random.randf() < FIND_CHANCE:
            if deck.is_empty():
                deck = _shuffled(finds, random)
            texture = deck.pop_back()
        else:
            texture = plains[random.randi_range(0, plains.size() - 1)]
            if texture == previous and plains.size() > 1:
                texture = plains[(plains.find(texture) + 1) % plains.size()]
        _ground_tiles.append(texture)
        previous = texture
    return _ground_tiles


static func _shuffled(
    textures: Array[Texture2D], random: RandomNumberGenerator
) -> Array[Texture2D]:
    var result := textures.duplicate()
    for i in range(result.size() - 1, 0, -1):
        var j := random.randi_range(0, i)
        var swap: Texture2D = result[i]
        result[i] = result[j]
        result[j] = swap
    return result


func _draw_grid_lines(size: Vector2) -> void:
    var colour := Color(1, 1, 1, 0.25 if not high_contrast else 0.5)
    for x in range(grid.width + 1):
        draw_line(Vector2(x * CELL, 0), Vector2(x * CELL, size.y), colour, 1.0)
    for y in range(grid.height + 1):
        draw_line(Vector2(0, y * CELL), Vector2(size.x, y * CELL), colour, 1.0)
    draw_rect(Rect2(Vector2.ZERO, size), Color(0.2, 0.3, 0.4, 0.6), false, 2.0)


func _draw_entry() -> void:
    var feet := to_screen(Vector2(grid.entry.x + 0.5, grid.entry.y))
    var flag := Sprites.sprite("entry_flag")
    if flag != null:
        # NOTE (mristin):
        # The pole is at a fifth of the sprite's width.
        var size := Vector2(CELL * 0.5, CELL * 1.5)
        draw_texture_rect(flag, Rect2(feet + Vector2(-10 - size.x * 0.2, -size.y), size), false)
        return
    draw_colored_polygon(
        PackedVector2Array(
            [feet + Vector2(-10, -40), feet + Vector2(10, -32), feet + Vector2(-10, -24)]
        ),
        Color("2f7a3a")
    )
    draw_line(feet + Vector2(-10, 0), feet + Vector2(-10, -40), Color("3b2a1c"), 2)


func _draw_highlights() -> void:
    var colour := Color(0.85, 0.15, 0.1, 0.9)
    for item in highlighted:
        if item is int and grid.instances.has(item):
            var instance: PartInstance = grid.instances[item]
            var rect := part_rect(grid.definition_of(instance), instance.anchor).grow(4)
            draw_rect(rect, colour, false, 4.0 if not high_contrast else 6.0)
            draw_string(
                ThemeDB.fallback_font,
                rect.position + Vector2(2, -4),
                "!",
                HORIZONTAL_ALIGNMENT_LEFT,
                -1,
                24,
                colour
            )
        elif item is Vector2i:
            var cell: Vector2i = item
            draw_rect(
                Rect2(cell.x * CELL, (grid.height - 1 - cell.y) * CELL, CELL, CELL),
                Color(0.85, 0.15, 0.1, 0.3)
            )


func _draw_guides(size: Vector2) -> void:
    if preview.is_empty():
        return
    var rect := part_rect(preview["definition"], preview["anchor"])
    var colour := Color("d4a017")
    for x in [rect.position.x, rect.end.x]:
        draw_dashed_line(Vector2(x, 0), Vector2(x, size.y), colour, 1.5, 8.0)
    for y in [rect.position.y, rect.end.y]:
        draw_dashed_line(Vector2(0, y), Vector2(size.x, y), colour, 1.5, 8.0)
    var anchor: Vector2i = preview["anchor"]
    draw_string(
        ThemeDB.fallback_font,
        rect.position + Vector2(0, -8),
        "x %d, y %d" % [anchor.x, anchor.y],
        HORIZONTAL_ALIGNMENT_LEFT,
        -1,
        18,
        colour
    )


func _draw_preview() -> void:
    var hook_screen := to_screen(hook)
    if preview.is_empty():
        return
    var definition: PartDef = preview["definition"]
    var rect := part_rect(definition, preview["anchor"])
    var ok := bool(preview["ok"])
    PartArt.draw_part(
        self, definition.visual_id, rect, bool(preview["mirrored"]), int(preview["variant"]), 0.6
    )
    var colour := Color("2f9a3a") if ok else Color("d0342c")
    draw_rect(rect.grow(3), colour, false, 3.0 if not high_contrast else 5.0)
    # NOTE (mristin):
    # The valid state shows as a symbol, too, not only as a colour.
    var mark := "✓" if ok else "✗"
    draw_string(
        ThemeDB.fallback_font,
        rect.position + Vector2(rect.size.x + 6, 20),
        mark,
        HORIZONTAL_ALIGNMENT_LEFT,
        -1,
        26,
        colour
    )
    draw_circle(hook_screen, 3.0, Color(0.2, 0.2, 0.2, 0.6))


## The cards of the yard: each kind of the level's parts at its real size on
## its card, with how many are left (greyed when none).
func _draw_yard() -> void:
    for index in range(mini(yard.size(), yard_cards.size())):
        var definition := grid.content.part(yard[index]) if grid.content != null else null
        if definition == null:
            continue
        var card := yard_cards[index]
        var box := Rect2(
            to_screen(Vector2(card.position.x + 0.1, card.size.y)),
            Vector2(card.size.x - 0.2, card.size.y) * CELL
        )
        var left_over := int(yard_counts.get(yard[index], 0))
        draw_rect(box, Color(1, 1, 1, 0.35))
        draw_rect(box, Color(1, 1, 1, 0.8), false, 2.0)
        var drawn := (
            Vector2(maxi(definition.footprint.x, 1), maxi(definition.footprint.y, 1)) * CELL
        )
        match definition.layer:
            "edge_h":
                drawn = Vector2(definition.footprint.x * CELL, 8)
            "edge_v":
                drawn = Vector2(8, definition.footprint.y * CELL)
        var rect := Rect2(
            box.position + Vector2((box.size.x - drawn.x) / 2.0, box.size.y - drawn.y), drawn
        )
        PartArt.draw_part(
            self, definition.visual_id, rect, false, 0, 1.0 if left_over > 0 else 0.25
        )
        # NOTE (mristin):
        # White with a thick black outline, readable over the bright sky and
        # the dark ground alike.
        var count := "×%d" % left_over
        var at := box.position + Vector2(0, -8)
        var alpha := 1.0 if left_over > 0 else 0.5
        draw_string_outline(
            ThemeDB.fallback_font,
            at,
            count,
            HORIZONTAL_ALIGNMENT_CENTER,
            box.size.x,
            COUNT_SIZE,
            COUNT_OUTLINE,
            Color(0, 0, 0, alpha)
        )
        draw_string(
            ThemeDB.fallback_font,
            at,
            count,
            HORIZONTAL_ALIGNMENT_CENTER,
            box.size.x,
            COUNT_SIZE,
            Color(1, 1, 1, alpha)
        )
        if index == yard_pointed:
            draw_rect(box.grow(3), Ui.ACCENT, false, 4.0)


## Where the carried block hangs under the hook: its top at the hook.
func hanging_rect() -> Rect2:
    var definition: PartDef = carried["definition"]
    var size := Vector2(maxi(definition.footprint.x, 1), maxi(definition.footprint.y, 1)) * CELL
    var top := to_screen(hook)
    match definition.layer:
        "edge_h":
            return Rect2(top + Vector2(-size.x / 2.0, 0), Vector2(size.x, 8))
        "edge_v":
            return Rect2(top + Vector2(-4, 0), Vector2(8, definition.footprint.y * CELL))
    return Rect2(top + Vector2(-size.x / 2.0, 0), size)


func _draw_crane(size: Vector2) -> void:
    var mast_x := size.x + CELL * 1.5
    var jib_y := -CELL * 2.0
    var steel := Color("e0a030")
    var dark := Color("3a3a3a")
    var jib_left := ((yard_cards[0].position.x if not yard_cards.is_empty() else 0.0) - 1.0) * CELL
    var jib_right := (float(grid.width) + 3.0) * CELL
    var jib := Rect2(jib_left, jib_y - 10, maxf(mast_x, jib_right) + CELL * 3.0 - jib_left, 14)
    var cab := Rect2(mast_x + CELL, jib_y - 10, CELL * 1.5, 34)
    var mast_sprite := Sprites.sprite("crane_mast_segment")
    var jib_sprite := Sprites.sprite("crane_jib_segment")
    var cab_sprite := Sprites.sprite("crane_cab")
    if mast_sprite != null:
        _draw_repeated(mast_sprite, Rect2(mast_x - 8, jib_y, 16, size.y - jib_y), Vector2(16, 24))
    else:
        draw_rect(Rect2(mast_x - 8, jib_y, 16, size.y - jib_y), steel)
        for i in range(int((size.y - jib_y) / 24.0)):
            var y := jib_y + i * 24.0
            draw_line(Vector2(mast_x - 8, y), Vector2(mast_x + 8, y + 24), dark, 1.5)
    if jib_sprite != null:
        _draw_repeated(jib_sprite, jib, Vector2(32, 14))
    else:
        draw_rect(jib, steel)
    if cab_sprite != null:
        draw_texture_rect(cab_sprite, cab, false)
    else:
        draw_rect(cab, dark)
    if looks.has("crane_bunting"):
        _draw_bunting(Vector2(jib.position.x, jib.end.y), jib.end.x)
    if looks.has("crane_flowers"):
        _draw_flower_box(Vector2(cab.get_center().x, cab.position.y))
    if looks.has("crane_lantern"):
        _draw_lantern(Vector2(mast_x - CELL * 4.0, jib.end.y))
    if looks.has("crane_windsock"):
        _draw_windsock(Vector2(mast_x - 8, jib.end.y + 4))
    if looks.has("crane_birdhouse"):
        _draw_birdhouse(Vector2(mast_x + 8, jib.end.y + CELL * 2.0))
    if looks.has("crane_bell"):
        _draw_bell(Vector2(cab.get_center().x, cab.end.y))
    var hook_screen := to_screen(hook)
    if not carried.is_empty():
        var hanging := hanging_rect()
        PartArt.draw_part(
            self,
            carried["definition"].visual_id,
            hanging,
            bool(carried["mirrored"]),
            int(carried["variant"]),
            1.0
        )
        hook_screen.y -= 6.0
    var trolley := Vector2(hook_screen.x, jib_y + 4)
    var trolley_sprite := Sprites.sprite("crane_trolley")
    var hook_sprite := Sprites.sprite("crane_hook")
    if trolley_sprite != null:
        draw_texture_rect(trolley_sprite, Rect2(trolley + Vector2(-14, -2), Vector2(28, 12)), false)
    else:
        draw_rect(Rect2(trolley + Vector2(-14, -2), Vector2(28, 12)), dark)
    draw_line(trolley + Vector2(0, 10), hook_screen + Vector2(0, -10), dark, 2.0)
    var claw := Ui.ACCENT if remove_mode else dark
    if hook_sprite != null:
        # NOTE (mristin):
        # The hook glows in the accent when it would lift the part under it.
        var tint := Ui.ACCENT.lightened(0.3) if remove_mode else Color.WHITE
        draw_texture_rect(
            hook_sprite, Rect2(hook_screen + Vector2(-8, -12), Vector2(16, 28)), false, tint
        )
    else:
        draw_line(trolley + Vector2(0, 10), hook_screen, dark, 2.0)
        draw_arc(hook_screen + Vector2(0, 8), 8.0, 0.0, PI, 10, claw, 3.0)
        draw_circle(hook_screen, 4.0, claw)
    if looks.has("hook_knitted"):
        _draw_knitted_cover(hook_screen + Vector2(0, -9))
    if remove_mode and pointed != 0 and grid.instances.has(pointed):
        var instance: PartInstance = grid.instances[pointed]
        var rect := part_rect(grid.definition_of(instance), instance.anchor).grow(4)
        draw_rect(rect, Ui.ACCENT, false, 4.0)


## Tomás's bunting: little flags in turns of colour along the jib.
func _draw_bunting(left: Vector2, right: float) -> void:
    var colours := [Color("d9483b"), Color("f2c14e"), Color("3f88c5"), Color("5aa469")]
    var x := left.x + 6.0
    var i := 0
    while x + 14.0 < right:
        var flag := PackedVector2Array(
            [Vector2(x, left.y), Vector2(x + 14.0, left.y), Vector2(x + 7.0, left.y + 14.0)]
        )
        draw_colored_polygon(flag, colours[i % colours.size()])
        x += 22.0
        i += 1
    draw_line(Vector2(left.x, left.y), Vector2(right, left.y), Color("6b4a2b"), 1.5)


## Ida's flower box on the cab: a wooden box with flowers.
func _draw_flower_box(bottom_middle: Vector2) -> void:
    var box := Rect2(bottom_middle + Vector2(-20, -10), Vector2(40, 10))
    for i in range(5):
        var stem := Vector2(box.position.x + 4.0 + i * 8.0, box.position.y)
        draw_line(stem, stem + Vector2(0, -8), Color("3d7a35"), 2.0)
        var petals := Color("e05a8a") if i % 2 == 0 else Color("f2c14e")
        draw_circle(stem + Vector2(0, -10), 4.0, petals)
        draw_circle(stem + Vector2(0, -10), 1.5, Color("fff3c4"))
    draw_rect(box, Color("8a5a32"))
    draw_rect(box, Color("4e3420"), false, 1.5)


## Priya's paper lantern, hanging from the jib by its cord.
func _draw_lantern(top_middle: Vector2) -> void:
    var sprite := Sprites.sprite("crane_lantern")
    var size := Vector2(20, 46)
    if sprite != null:
        draw_texture_rect(sprite, Rect2(top_middle - Vector2(size.x / 2.0, 0), size), false)
        return
    draw_line(top_middle, top_middle + Vector2(0, 8), Color("3b2a1c"), 1.5)
    draw_circle(top_middle + Vector2(0, 17), 7.0, Color("e8743b"))
    draw_line(top_middle + Vector2(0, 24), top_middle + Vector2(0, 31), Color("d9483b"), 2.0)


## Mei's windsock, its pole along the mast just under the jib and the sock
## blowing away from the mast (the jib runs along the top of the view, so
## nothing stands on it).
func _draw_windsock(pole_top: Vector2) -> void:
    var sprite := Sprites.sprite("crane_windsock")
    var size := Vector2(72, 55)
    if sprite != null:
        # NOTE (mristin):
        # The sock is painted blowing right of its pole: mirrored, it blows
        # left of the mast, clear of the checklist.
        draw_set_transform(pole_top, 0.0, Vector2(-1, 1))
        draw_texture_rect(sprite, Rect2(Vector2.ZERO, size), false)
        draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
        return
    draw_line(pole_top, pole_top + Vector2(0, size.y), Color("707b86"), 3.0)
    var top := pole_top + Vector2(-2, 6)
    var sock := PackedVector2Array(
        [top, top + Vector2(4 - size.x, 8), top + Vector2(4 - size.x, 16), top + Vector2(0, 24)]
    )
    draw_colored_polygon(sock, Color("e8743b"))


## Kofi's birdhouse, fixed to the side of the mast below the cab.
func _draw_birdhouse(left_middle: Vector2) -> void:
    var sprite := Sprites.sprite("crane_birdhouse")
    var size := Vector2(28, 36)
    var box := Rect2(left_middle - Vector2(0, size.y / 2.0), size)
    if sprite != null:
        draw_texture_rect(sprite, box, false)
        return
    var body := Rect2(box.position + Vector2(2, size.y * 0.35), Vector2(size.x - 4, size.y * 0.65))
    draw_rect(body, Color("c79a5b"))
    var roof := PackedVector2Array(
        [
            box.position + Vector2(0, size.y * 0.4),
            box.position + Vector2(size.x / 2.0, 0),
            box.position + Vector2(size.x, size.y * 0.4)
        ]
    )
    draw_colored_polygon(roof, Color("9a3b2e"))
    draw_circle(body.get_center(), size.x * 0.14, Color("3b2a1c"))


## Lucía's brass bell, hanging under the cab.
func _draw_bell(top_middle: Vector2) -> void:
    var sprite := Sprites.sprite("crane_bell")
    var size := Vector2(18, 26)
    if sprite != null:
        draw_texture_rect(sprite, Rect2(top_middle - Vector2(size.x / 2.0, 0), size), false)
        return
    draw_line(top_middle, top_middle + Vector2(0, 6), Color("3b2a1c"), 1.5)
    var bell := PackedVector2Array(
        [
            top_middle + Vector2(-3, 6),
            top_middle + Vector2(3, 6),
            top_middle + Vector2(size.x / 2.0, size.y - 4),
            top_middle + Vector2(-size.x / 2.0, size.y - 4),
        ]
    )
    draw_colored_polygon(bell, Color("d4a23a"))
    draw_circle(top_middle + Vector2(0, size.y - 3), 2.5, Color("8a6a20"))


## Vera's knitted cover: stripes of wool around the top of the hook.
func _draw_knitted_cover(bottom_middle: Vector2) -> void:
    var colours := [Color("c0392b"), Color("f4ead6"), Color("2e86ab")]
    for i in range(4):
        var stripe := Rect2(bottom_middle + Vector2(-5, -5.0 * (i + 1)), Vector2(10, 5))
        draw_rect(stripe, colours[i % colours.size()])
    draw_rect(Rect2(bottom_middle + Vector2(-5, -20), Vector2(10, 20)), Color("4e3420"), false, 1.0)


## Repeat the texture over the rectangle in tiles of the given size (the last
## tile cut off).
func _draw_repeated(texture: Texture2D, rect: Rect2, tile: Vector2) -> void:
    var source := Vector2(texture.get_width(), texture.get_height())
    var y := rect.position.y
    while y < rect.end.y:
        var x := rect.position.x
        var h := minf(tile.y, rect.end.y - y)
        while x < rect.end.x:
            var w := minf(tile.x, rect.end.x - x)
            draw_texture_rect_region(
                texture,
                Rect2(x, y, w, h),
                Rect2(Vector2.ZERO, source * Vector2(w / tile.x, h / tile.y))
            )
            x += tile.x
        y += tile.y


func _draw_bubble() -> void:
    if bubble.is_empty():
        return
    var font := ThemeDB.fallback_font
    var text := str(bubble["text"])
    var width := 360.0
    var lines := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, 18)
    var anchor := to_screen(bubble["position"]) + Vector2(-width / 2.0, -CELL * 3.6 - lines.y)
    var box := Rect2(anchor - Vector2(10, 22), Vector2(width + 20, lines.y + 20))
    var style := Sprites.box("speech_bubble", 36.0)
    if style != null:
        # NOTE (mristin):
        # The painted bubble has its tail below the middle of its bottom edge.
        style.texture_margin_bottom = 64.0
        draw_style_box(style, box.grow_individual(4, 4, 4, 30))
    else:
        draw_rect(box, Color.WHITE)
        draw_rect(box, Color("3b2a1c"), false, 2.0)
    draw_multiline_string(
        font, anchor, text, HORIZONTAL_ALIGNMENT_LEFT, width, 18, -1, Color("3b2a1c")
    )
