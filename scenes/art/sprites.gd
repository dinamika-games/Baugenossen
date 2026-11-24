class_name Sprites
extends RefCounted
## Load the painted sprites (DESIGN.md, 7): the parts in assets/parts/<visual_id>.png
## (<visual_id>_<n>.png for the colour variant n, if painted), the rest in
## assets/sprites/<id>.png. A missing sprite is null, and the caller draws its
## placeholder vector art instead, so that the game runs without them.
##
## The sprites are cut out of the paintings by dev/sprites/cut_sprites.py.

const PARTS := "res://assets/parts/"
const SPRITES := "res://assets/sprites/"

static var _cache := {}


## The texture of the file, or null if there is none (cached).
static func load_texture(path: String) -> Texture2D:
    if _cache.has(path):
        return _cache[path]
    var texture: Texture2D = null
    if ResourceLoader.exists(path):
        texture = load(path) as Texture2D
    _cache[path] = texture
    return texture


## The sprite of the part, in its colour variant if that is painted (the
## variants which are not painted use the first one).
static func part(visual_id: String, variant := 0) -> Texture2D:
    var count := variant_count(visual_id)
    if count == 0:
        return null
    var index := posmod(variant, count)
    if index == 0:
        return load_texture(PARTS + visual_id + ".png")
    return load_texture("%s%s_%d.png" % [PARTS, visual_id, index])


## How many colour variants of the part are painted (0 for none).
static func variant_count(visual_id: String) -> int:
    var key := "count:" + visual_id
    if _cache.has(key):
        return _cache[key]
    var count := 0
    if load_texture(PARTS + visual_id + ".png") != null:
        count = 1
        while load_texture("%s%s_%d.png" % [PARTS, visual_id, count]) != null:
            count += 1
    _cache[key] = count
    return count


## Another sprite (the crane, the residents, the site, the interface).
static func sprite(id: String) -> Texture2D:
    return load_texture(SPRITES + id + ".png")


## All painted variants of another sprite: <id>.png, then <id>_1.png,
## <id>_2.png... while they exist (empty for none).
static func variants(id: String) -> Array[Texture2D]:
    var result: Array[Texture2D] = []
    var texture := sprite(id)
    while texture != null:
        result.append(texture)
        texture = load_texture("%s%s_%d.png" % [SPRITES, id, result.size()])
    return result


## A nine-patch style box of a sprite, with the given margins (in the sprite's
## pixels) kept while it stretches; null without the sprite.
static func box(id: String, margin: float, content_margin := Vector2(28, 10)) -> StyleBoxTexture:
    var texture := sprite(id)
    if texture == null:
        return null
    var style := StyleBoxTexture.new()
    style.texture = texture
    style.set_texture_margin_all(margin)
    style.content_margin_left = content_margin.x
    style.content_margin_right = content_margin.x
    style.content_margin_top = content_margin.y
    style.content_margin_bottom = content_margin.y
    return style
