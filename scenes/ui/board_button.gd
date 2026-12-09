class_name BoardButton
extends Button
## Be a big button of the main menu: a cream signboard in a wooden frame with
## nail heads at the corners, like the boards on a building site; the main
## button of a screen is warm orange. Hovered by the mouse, it grows a little.
## The hand cursor clicks it like any button.
##
## The painted boards (board_button_cream, board_button_orange; see [Sprites])
## stretch as nine-patches; without them, the board is drawn in code.

const WOOD := Color("8a5a2b")
const WOOD_LIGHT := Color("b07a45")
const CREAM := Color("f6e7c8")
const ORANGE := Color("d9772e")
const NAIL := Color("4a4a4f")
const GROW := 1.04

var primary := false


static func create(label: String, action: Callable, is_primary := false) -> BoardButton:
    var button := BoardButton.new()
    button.text = label
    button.primary = is_primary
    button.custom_minimum_size = Vector2(460, 72)
    button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    button.add_theme_font_size_override("font_size", 30)
    var ink := Color.WHITE if is_primary else Ui.INK
    for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
        button.add_theme_color_override(state, ink)
    button.add_theme_color_override("font_disabled_color", Color(Ui.INK, 0.35))
    var face := ORANGE if is_primary else CREAM
    var painted := "board_button_orange" if is_primary else "board_button_cream"
    if Sprites.sprite(painted) != null:
        button.add_theme_stylebox_override("normal", _painted(painted, Color.WHITE))
        button.add_theme_stylebox_override("hover", _painted(painted, Color(1.12, 1.12, 1.12)))
        button.add_theme_stylebox_override("pressed", _painted(painted, Color(0.85, 0.85, 0.85)))
        button.add_theme_stylebox_override("disabled", _painted(painted, Color(1, 1, 1, 0.55)))
    else:
        button.add_theme_stylebox_override("normal", _board(face))
        button.add_theme_stylebox_override("hover", _board(face.lightened(0.12)))
        button.add_theme_stylebox_override("pressed", _board(face.darkened(0.12)))
        button.add_theme_stylebox_override("disabled", _board(face.lerp(Color("d8d0c0"), 0.6)))
    button.add_theme_stylebox_override("focus", _focus())
    Ui.dress(button)
    button.pressed.connect(action)
    button.pressed.connect(Ui._click.bind(button))
    button.mouse_entered.connect(button._grow.bind(true))
    button.mouse_exited.connect(button._grow.bind(false))
    button.resized.connect(func() -> void: button.pivot_offset = button.size / 2.0)
    return button


## Show the [param texture] (drawn in white) just before the label, in the
## ink of the label, e.g. the globe of the language. The icon and the label
## stand together in the middle of the board (the icon of a button would sit
## on its frame).
func with_icon(texture: Texture2D, width := 36) -> BoardButton:
    var ink := Color.WHITE if primary else Ui.INK
    var row := HBoxContainer.new()
    row.alignment = BoxContainer.ALIGNMENT_CENTER
    row.add_theme_constant_override("separation", 12)
    row.mouse_filter = Control.MOUSE_FILTER_IGNORE
    row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var picture := TextureRect.new()
    picture.texture = texture
    picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    picture.custom_minimum_size = Vector2(width, width)
    picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    picture.modulate = ink
    picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
    row.add_child(picture)
    var label := Label.new()
    label.text = text
    label.add_theme_font_size_override("font_size", get_theme_font_size("font_size"))
    label.add_theme_color_override("font_color", ink)
    label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    row.add_child(label)
    add_child(row)
    # NOTE (mristin):
    # The label draws the text; the button keeps it for the screen readers
    # and the tests, but does not draw it again.
    for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
        add_theme_color_override(state, Color.TRANSPARENT)
    return self


static func _board(face: Color) -> StyleBoxFlat:
    var box := StyleBoxFlat.new()
    box.bg_color = face
    box.border_color = WOOD
    box.set_border_width_all(9)
    box.set_corner_radius_all(10)
    box.shadow_color = Color(0, 0, 0, 0.3)
    box.shadow_size = 6
    box.shadow_offset = Vector2(0, 4)
    box.content_margin_left = 28
    box.content_margin_right = 28
    box.content_margin_top = 10
    box.content_margin_bottom = 10
    return box


## The painted board, tinted (lighter under the mouse, darker when pressed).
static func _painted(id: String, tint: Color) -> StyleBoxTexture:
    var box := Sprites.box(id, 28.0)
    box.modulate_color = tint
    return box


static func _focus() -> StyleBoxFlat:
    var box := StyleBoxFlat.new()
    box.draw_center = false
    box.border_color = Color("f2c14b")
    box.set_border_width_all(4)
    box.set_corner_radius_all(14)
    box.expand_margin_left = 6
    box.expand_margin_right = 6
    box.expand_margin_top = 6
    box.expand_margin_bottom = 6
    return box


func _grow(on: bool) -> void:
    if disabled:
        return
    scale = Vector2.ONE * (GROW if on else 1.0)


func _draw() -> void:
    if get_theme_stylebox("normal") is StyleBoxTexture:
        return
    # NOTE (mristin):
    # The grain of the frame and a nail head in every corner.
    var frame := Rect2(Vector2.ZERO, size)
    draw_line(frame.position + Vector2(14, 3), Vector2(frame.end.x - 14, 3), WOOD_LIGHT, 2.0)
    draw_line(
        Vector2(14, frame.end.y - 4), Vector2(frame.end.x - 14, frame.end.y - 4), WOOD_LIGHT, 2.0
    )
    for corner in [
        Vector2(4.5, 4.5),
        Vector2(size.x - 4.5, 4.5),
        Vector2(4.5, size.y - 4.5),
        Vector2(size.x - 4.5, size.y - 4.5),
    ]:
        draw_circle(corner, 3.2, NAIL)
        draw_circle(corner + Vector2(-0.8, -0.8), 1.2, Color(1, 1, 1, 0.6))
