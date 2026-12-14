class_name Objectives
extends RefCounted
## Validate and evaluate the objectives of the missions: deterministic
## predicates over a [SiteAnalysis] (DESIGN.md, 5.2).
##
## Every result is a dictionary with: "id", "satisfied", "current", "required",
## "text" (with the placeholders {current} and {required}), "hint_key" (why
## it is not satisfied, or ""), "hint_values" (the content texts for the
## placeholders of the hint, such as the name of a part for {part}), "cells"
## and "instances" to highlight.
##
## Every unmet objective says why it fails; the hint names the first reason
## found, and the most specific one: a wall in the way rather than "nobody
## can reach it", a missing bed rather than "a room still lacks something".
##
## An unknown or not yet implemented type fails the content load (see
## [method validate]); it never passes silently.

## The parameters of each implemented type: name -> kind.
const TYPES := {
    "usable_tag_count":
    {
        "tag": "string",
        "minimum": "int",
        "?indoors": "bool",
        "?outdoors": "bool",
        "?zone": "zone",
        "?reachable": "bool",
        "?count_instances": "bool",
    },
    "enclosed_room_count": {"minimum": "int", "minimum_width": "int", "?accessible": "bool"},
    "room_with_tags": {"tags": "array", "minimum_count": "int", "?minimum_width": "int"},
    "distinct_rooms_with_tags": {"requirements": "array"},
    "reachable_zone": {"zone_id": "zone"},
    "connected_zones": {"a": "zone", "b": "zone", "?mode": "string"},
    "green_area": {"minimum_cells": "int"},
    "preserve_instances": {"ids": "array"},
    "max_height": {"cells": "int"},
    "forbidden_occupancy": {"zone_id": "zone"},
    "no_unsupported_parts": {},
    "all_of": {"objectives": "array"},
}

## Named in DESIGN.md, 5.2, but not implemented yet: no mission may use them.
const FUTURE_TYPES := [
    "daylight",
    "wheelchair_access",
    "material_budget",
    "water_clearance",
    "habitat",
    "heritage_preservation",
]

const COMMON_FIELDS := ["id", "type", "text", "gratitude"]

## The hints of a part which nobody reaches, said of a zone instead.
const ZONE_HINTS := {
    "HINT_NO_ROOM_TO_STAND": "HINT_ZONE_NO_GROUND",
    "HINT_UNREACHABLE": "HINT_ZONE_UNREACHABLE",
}


## Check an objective of the mission; return the problems (empty if valid).
static func validate(
    objective: Dictionary, mission: Dictionary, _content: ContentDb
) -> Array[String]:
    var problems: Array[String] = []
    var type := str(objective.get("type", ""))
    if type in FUTURE_TYPES:
        problems.append("the objective type %s is not implemented yet" % type)
        return problems
    if not TYPES.has(type):
        problems.append("unknown objective type '%s'" % type)
        return problems
    for field in ["id", "text"]:
        if not objective.has(field):
            problems.append("lacks the field %s" % field)
    var spec: Dictionary = TYPES[type]
    for key in spec:
        var name := str(key).trim_prefix("?")
        var optional := str(key).begins_with("?")
        if not objective.has(name):
            if not optional:
                problems.append("lacks the parameter %s" % name)
            continue
        var problem := _check_kind(objective[name], str(spec[key]), mission)
        if problem != "":
            problems.append("parameter %s %s" % [name, problem])
    for name in objective:
        # NOTE (mristin):
        # The question mark only marks an optional parameter in the
        # specification; in the data, it is a typo.
        var known := spec.has(name) or spec.has("?" + name)
        if name not in COMMON_FIELDS and (str(name).begins_with("?") or not known):
            problems.append("unknown parameter %s" % name)
    if type == "connected_zones" and str(objective.get("mode", "walk")) not in ["walk"]:
        problems.append("mode %s is not implemented" % objective.get("mode"))
    return problems


static func _check_kind(value: Variant, kind: String, mission: Dictionary) -> String:
    match kind:
        "int":
            if not (value is int or value is float) or int(value) < 0:
                return "must be a non-negative number"
        "bool":
            if not value is bool:
                return "must be true or false"
        "string":
            if not value is String or str(value) == "":
                return "must be a text"
        "array":
            if not value is Array:
                return "must be a list"
        "zone":
            if not mission.get("zones", {}).has(str(value)):
                return "refers to the unknown zone %s" % value
    return ""


static func _result(
    objective: Dictionary, satisfied: bool, current: int, required: int
) -> Dictionary:
    return {
        "id": str(objective["id"]),
        "satisfied": satisfied,
        "current": current,
        "required": required,
        "text": str(objective["text"]),
        "hint_key": "",
        "hint_values": {},
        "cells": [],
        "instances": [],
    }


static func evaluate(
    objective: Dictionary, analysis: SiteAnalysis, mission: Dictionary
) -> Dictionary:
    var type := str(objective["type"])
    var result: Dictionary
    match type:
        "usable_tag_count":
            result = _usable_tag_count(objective, analysis, mission)
        "enclosed_room_count":
            result = _enclosed_room_count(objective, analysis)
        "room_with_tags":
            result = _room_with_tags(objective, analysis, mission)
        "distinct_rooms_with_tags":
            result = _distinct_rooms_with_tags(objective, analysis, mission)
        "reachable_zone":
            result = _reachable_zone(objective, analysis, mission)
        "connected_zones":
            result = _connected_zones(objective, analysis, mission)
        "green_area":
            var cells := analysis.green_cells()
            var required := int(objective["minimum_cells"])
            result = _result(objective, cells.size() >= required, cells.size(), required)
            if cells.size() < required:
                result["hint_key"] = "HINT_NO_GREEN" if cells.is_empty() else "HINT_MORE_GREEN"
        "preserve_instances":
            result = _preserve_instances(objective, analysis)
        "max_height":
            result = _max_height(objective, analysis)
        "forbidden_occupancy":
            result = _forbidden_occupancy(objective, analysis, mission)
        "no_unsupported_parts":
            var problems := analysis.support_problems()
            result = _result(objective, problems.is_empty(), problems.size(), 0)
            for id in analysis.support.problem_ids():
                result["instances"].append(id)
            if not problems.is_empty():
                var first := analysis.support.problem_ids()[0]
                result["hint_key"] = str(problems[first])
                # NOTE (mristin):
                # The hint names the part (the {part} of ERROR_UNSUPPORTED).
                result["hint_values"] = {
                    "part": analysis.grid.definition_of(analysis.grid.instances[first]).name
                }
        "all_of":
            result = _all_of(objective, analysis, mission)
        _:
            push_error("Unknown objective type %s" % type)
            result = _result(objective, false, 0, 1)
    return result


static func zone_rect(mission: Dictionary, zone_id: String) -> Rect2i:
    var rect: Array = mission["zones"][zone_id]["rect"]
    return Rect2i(int(rect[0]), int(rect[1]), int(rect[2]), int(rect[3]))


static func _usable_tag_count(
    objective: Dictionary, analysis: SiteAnalysis, mission: Dictionary
) -> Dictionary:
    var grid := analysis.grid
    var tag := str(objective["tag"])
    var must_reach := bool(objective.get("reachable", true))
    var by_instance := bool(objective.get("count_instances", false))
    var zone := Rect2i()
    if objective.has("zone"):
        zone = zone_rect(mission, str(objective["zone"]))
    var count := 0
    var placed := 0
    var missed: Array[int] = []
    var hint := ""
    # NOTE (mristin):
    # A part in the wrong place is the last reason: in "seats in the west and
    # in the east", the seats in the east do not fail the west.
    var elsewhere: Array[int] = []
    for id in grid.sorted_ids():
        var instance: PartInstance = grid.instances[id]
        var definition := grid.definition_of(instance)
        if not definition.has_tag(tag):
            continue
        placed += 1
        if objective.has("zone") and not zone.has_point(instance.anchor):
            elsewhere.append(id)
            continue
        var reason := ""
        if bool(objective.get("indoors", false)) and not analysis.is_indoors(id):
            reason = "HINT_NOT_INDOORS"
        elif bool(objective.get("outdoors", false)) and analysis.is_indoors(id):
            reason = "HINT_NOT_OUTDOORS"
        elif must_reach and not analysis.is_usable(id):
            reason = _unreachable_hint(analysis, _interaction_cells(analysis, id))
        if reason != "":
            missed.append(id)
            if hint == "":
                hint = reason
            continue
        count += 1 if by_instance else definition.tag_value(tag)
    var required := int(objective["minimum"])
    var result := _result(objective, count >= required, count, required)
    if count < required:
        if hint == "" and not elsewhere.is_empty():
            hint = "HINT_NOT_IN_ZONE"
            missed = elsewhere
        if hint == "":
            hint = "HINT_NONE_PLACED" if placed == 0 else "HINT_NOT_ENOUGH"
        result["instances"] = missed
        result["hint_key"] = hint
    return result


## The cells where people use the part.
static func _interaction_cells(analysis: SiteAnalysis, id: int) -> Array[Vector2i]:
    var instance: PartInstance = analysis.grid.instances[id]
    var definition := analysis.grid.definition_of(instance)
    var result: Array[Vector2i] = []
    for offset in definition.interaction_offsets:
        result.append(instance.anchor + definition.mirror_offset(offset, instance.mirrored))
    # NOTE (mristin):
    # A table lamp is used from its table, too.
    var table := SupportEvaluator.table_under(analysis.grid, instance)
    if table != null:
        result.append_array(_interaction_cells(analysis, table.id))
    return result


## Why nobody reaches any of the cells: nowhere to stand, a wall on the way
## from the entry, no way up, or else in general.
static func _unreachable_hint(analysis: SiteAnalysis, cells: Array[Vector2i]) -> String:
    var standing: Array[Vector2i] = []
    for cell in cells:
        if analysis.navigation.is_standing(cell):
            standing.append(cell)
    if standing.is_empty():
        return "HINT_NO_ROOM_TO_STAND"
    # NOTE (mristin):
    # A player put a wall between the entry and the bench, and could not see
    # why the seats did not count: name the wall.
    for cell in standing:
        if _wall_towards_entry(analysis, cell):
            return "HINT_WALL_IN_THE_WAY"
    for cell in standing:
        if cell.y <= analysis.grid.entry.y:
            return "HINT_UNREACHABLE"
    return "HINT_NO_WAY_UP"


## Whether a wall stands on the way from the standing cell towards the entry,
## on its row.
static func _wall_towards_entry(analysis: SiteAnalysis, start: Vector2i) -> bool:
    var grid := analysis.grid
    var navigation := analysis.navigation
    if start.x == grid.entry.x:
        return false
    var towards_right := grid.entry.x > start.x
    var step := Vector2i(1, 0) if towards_right else Vector2i(-1, 0)
    var cell := start
    while grid.cell_in_bounds(cell) and navigation.is_standing(cell):
        if navigation.wall_between(cell, towards_right):
            return true
        if cell.x == grid.entry.x:
            break
        cell += step
    return false


static func _room_qualifies(
    room: RoomDetector.Room, analysis: SiteAnalysis, minimum_width: int
) -> bool:
    return room.width() >= minimum_width and analysis.room_accessible(room)


static func _enclosed_room_count(objective: Dictionary, analysis: SiteAnalysis) -> Dictionary:
    var minimum_width := int(objective["minimum_width"])
    var accessible := bool(objective.get("accessible", true))
    var count := 0
    var largest := 0
    var hint := "HINT_NO_ROOM"
    for room in analysis.rooms.rooms:
        largest = maxi(largest, room.width())
        if room.width() < minimum_width:
            hint = "HINT_ROOM_TOO_NARROW"
            continue
        if accessible and not analysis.room_accessible(room):
            hint = "HINT_ROOM_NO_ENTRANCE"
            continue
        count += 1
    var required := int(objective["minimum"])
    var result := _result(objective, count >= required, count, required)
    if count < required:
        # NOTE (mristin):
        # A room which is too narrow or shut is the better hint than "one more".
        result["hint_key"] = "HINT_MORE_ROOMS" if count > 0 and hint == "HINT_NO_ROOM" else hint
    return result


## The tags which have a usable instance in each room: room ID -> {tag: true}.
static func _tags_by_room(analysis: SiteAnalysis) -> Dictionary:
    var result := {}
    var grid := analysis.grid
    for id in grid.sorted_ids():
        if not analysis.is_usable(id) or not analysis.is_indoors(id):
            continue
        var room := analysis.room_of(id)
        if not result.has(room):
            result[room] = {}
        for tag in grid.definition_of(grid.instances[id]).tags:
            result[room][tag] = true
    return result


static func _room_has(tags_by_room: Dictionary, room: int, tags: Array) -> bool:
    for tag in tags:
        if not tags_by_room.get(room, {}).has(str(tag)):
            return false
    return true


static func _room_with_tags(
    objective: Dictionary, analysis: SiteAnalysis, mission: Dictionary
) -> Dictionary:
    var tags_by_room := _tags_by_room(analysis)
    var minimum_width := int(objective.get("minimum_width", 0))
    var count := 0
    var others: Array[RoomDetector.Room] = []
    for room in analysis.rooms.rooms:
        if (
            _room_qualifies(room, analysis, minimum_width)
            and _room_has(tags_by_room, room.id, objective["tags"])
        ):
            count += 1
        else:
            others.append(room)
    var required := int(objective["minimum_count"])
    var result := _result(objective, count >= required, count, required)
    if count < required:
        var hint := _room_hint(
            objective["tags"], minimum_width, others, analysis, mission, tags_by_room
        )
        result.merge(hint, true)
    return result


## Why none of the rooms has the tags with the area: no room (or no other
## room), too narrow, no way in, a part missing, or a part which does not
## count where it stands. Return the "hint_key", "hint_values" and
## "instances".
static func _room_hint(
    tags: Array,
    minimum_width: int,
    rooms: Array[RoomDetector.Room],
    analysis: SiteAnalysis,
    mission: Dictionary,
    tags_by_room: Dictionary
) -> Dictionary:
    var result := {"hint_key": "", "hint_values": {}, "instances": []}
    if rooms.is_empty():
        result["hint_key"] = (
            "HINT_NO_ROOM" if analysis.rooms.rooms.is_empty() else "HINT_MORE_ROOMS"
        )
        return result
    var big: Array[RoomDetector.Room] = []
    for room in rooms:
        if room.width() >= minimum_width:
            big.append(room)
    if big.is_empty():
        result["hint_key"] = "HINT_ROOM_TOO_NARROW"
        return result
    var open: Array[RoomDetector.Room] = []
    for room in big:
        if analysis.room_accessible(room):
            open.append(room)
    if open.is_empty():
        result["hint_key"] = "HINT_ROOM_NO_ENTRANCE"
        return result
    var best: RoomDetector.Room = open[0]
    var best_missing := _missing_tags(tags, tags_by_room, best.id)
    for room in open:
        var missing := _missing_tags(tags, tags_by_room, room.id)
        if missing.size() < best_missing.size():
            best = room
            best_missing = missing
    if best_missing.is_empty():
        result["hint_key"] = "HINT_ROOM_MISSING_THINGS"
        return result
    var tag := best_missing[0]
    var allowed := {}
    for room in rooms:
        allowed[room.id] = true
    var grid := analysis.grid
    for id in grid.sorted_ids():
        if not grid.definition_of(grid.instances[id]).has_tag(tag):
            continue
        # NOTE (mristin):
        # A part in a room which counts for something else is not this room's.
        if analysis.is_indoors(id) and not allowed.has(analysis.room_of(id)):
            continue
        result["instances"] = [id]
        if not analysis.is_indoors(id):
            result["hint_key"] = "HINT_NOT_INDOORS"
        elif not analysis.is_usable(id):
            result["hint_key"] = _unreachable_hint(analysis, _interaction_cells(analysis, id))
        elif _room_by_id(analysis, analysis.room_of(id)).width() < minimum_width:
            result["hint_key"] = "HINT_ROOM_TOO_NARROW"
        else:
            result["hint_key"] = "HINT_SAME_ROOM"
        return result
    var part := _part_with_tag(tag, analysis, mission)
    if part == null:
        result["hint_key"] = "HINT_ROOM_MISSING_THINGS"
    else:
        result["hint_key"] = "HINT_ROOM_LACKS"
        result["hint_values"] = {"part": part.name}
    return result


static func _missing_tags(tags: Array, tags_by_room: Dictionary, room: int) -> Array[String]:
    var result: Array[String] = []
    for tag in tags:
        if not tags_by_room.get(room, {}).has(str(tag)):
            result.append(str(tag))
    return result


static func _room_by_id(analysis: SiteAnalysis, id: int) -> RoomDetector.Room:
    for room in analysis.rooms.rooms:
        if room.id == id:
            return room
    return null


## A part with the tag, which the mission offers if possible, to name in a
## hint; null if there is none.
static func _part_with_tag(tag: String, analysis: SiteAnalysis, mission: Dictionary) -> PartDef:
    var content := analysis.grid.content
    if content == null:
        return null
    var ids: Array = mission.get("parts", {}).keys()
    ids.append_array(content.parts.keys())
    for id in ids:
        var definition := content.part(str(id))
        if definition != null and definition.has_tag(tag):
            return definition
    return null


## Match the requirements to distinct rooms, so that no room counts twice;
## return how many requirements the best matching fulfils.
static func _distinct_rooms_with_tags(
    objective: Dictionary, analysis: SiteAnalysis, mission: Dictionary
) -> Dictionary:
    var tags_by_room := _tags_by_room(analysis)
    var requirements: Array = objective["requirements"]
    var candidates: Array = []
    for requirement in requirements:
        var rooms: Array[int] = []
        for room in analysis.rooms.rooms:
            if (
                _room_qualifies(room, analysis, int(requirement.get("minimum_width", 0)))
                and _room_has(tags_by_room, room.id, requirement["tags"])
            ):
                rooms.append(room.id)
        candidates.append(rooms)
    var owner := {}
    var matched := _max_matching(candidates, owner)
    var result := _result(objective, matched >= requirements.size(), matched, requirements.size())
    if matched < requirements.size():
        result.merge(_distinct_hint(requirements, owner, analysis, mission), true)
    return result


## Why a requirement got no room of its own: the first unmatched one is
## explained with the rooms which the others do not take (if they take all,
## another room is needed).
static func _distinct_hint(
    requirements: Array, owner: Dictionary, analysis: SiteAnalysis, mission: Dictionary
) -> Dictionary:
    var matched_requirements := {}
    for room in owner:
        matched_requirements[int(owner[room])] = true
    for index in range(requirements.size()):
        if matched_requirements.has(index):
            continue
        var requirement: Dictionary = requirements[index]
        var free: Array[RoomDetector.Room] = []
        for room in analysis.rooms.rooms:
            if not owner.has(room.id):
                free.append(room)
        return _room_hint(
            requirement["tags"],
            int(requirement.get("minimum_width", 0)),
            free,
            analysis,
            mission,
            _tags_by_room(analysis)
        )
    return {"hint_key": "HINT_DISTINCT_ROOMS", "hint_values": {}, "instances": []}


## The size of the maximum matching of the requirements (each with its candidate
## rooms) to distinct rooms (augmenting paths); the owner gets the requirement
## of each matched room.
static func _max_matching(candidates: Array, owner := {}) -> int:
    var matched := 0
    for requirement in range(candidates.size()):
        if _augment(requirement, candidates, owner, {}):
            matched += 1
    return matched


static func _augment(
    requirement: int, candidates: Array, owner: Dictionary, visited: Dictionary
) -> bool:
    for room in candidates[requirement]:
        if visited.has(room):
            continue
        visited[room] = true
        if not owner.has(room) or _augment(int(owner[room]), candidates, owner, visited):
            owner[room] = requirement
            return true
    return false


static func _reachable_zone(
    objective: Dictionary, analysis: SiteAnalysis, mission: Dictionary
) -> Dictionary:
    var rect := zone_rect(mission, str(objective["zone_id"]))
    for cell in analysis.reachable:
        if rect.has_point(cell):
            return _result(objective, true, 1, 1)
    var result := _result(objective, false, 0, 1)
    var cells: Array[Vector2i] = []
    for y in range(rect.position.y, rect.end.y):
        for x in range(rect.position.x, rect.end.x):
            cells.append(Vector2i(x, y))
    var hint := _unreachable_hint(analysis, cells)
    result["hint_key"] = ZONE_HINTS.get(hint, hint)
    return result


static func _connected_zones(
    objective: Dictionary, analysis: SiteAnalysis, mission: Dictionary
) -> Dictionary:
    var a := zone_rect(mission, str(objective["a"]))
    var b := zone_rect(mission, str(objective["b"]))
    var graph := NavigationGraph.build(analysis.grid, str(objective.get("mode", "walk")))
    var starts: Array[Vector2i] = []
    for y in range(a.position.y, a.end.y):
        for x in range(a.position.x, a.end.x):
            starts.append(Vector2i(x, y))
    for cell in graph.reachable_from_many(starts):
        if b.has_point(cell):
            return _result(objective, true, 1, 1)
    var result := _result(objective, false, 0, 1)
    result["hint_key"] = "HINT_ZONES_NOT_CONNECTED"
    return result


static func _preserve_instances(objective: Dictionary, analysis: SiteAnalysis) -> Dictionary:
    var kept := 0
    var missing: Array[int] = []
    for value in objective["ids"]:
        var instance: PartInstance = analysis.grid.instances.get(int(value))
        if instance != null and instance.protected:
            kept += 1
        else:
            missing.append(int(value))
    var required: int = objective["ids"].size()
    var result := _result(objective, kept == required, kept, required)
    result["instances"] = missing
    if not missing.is_empty():
        result["hint_key"] = "HINT_MUST_STAY"
    return result


static func _max_height(objective: Dictionary, analysis: SiteAnalysis) -> Dictionary:
    var limit := int(objective["cells"])
    var highest := 0
    var over: Array[int] = []
    for id in analysis.grid.sorted_ids():
        var top := analysis.grid.top_of(analysis.grid.instances[id])
        highest = maxi(highest, top)
        if top > limit:
            over.append(id)
    var result := _result(objective, highest <= limit, highest, limit)
    result["instances"] = over
    if highest > limit:
        result["hint_key"] = "HINT_TOO_HIGH"
    return result


static func _forbidden_occupancy(
    objective: Dictionary, analysis: SiteAnalysis, mission: Dictionary
) -> Dictionary:
    var rect := zone_rect(mission, str(objective["zone_id"]))
    var inside: Array[int] = []
    for id in analysis.grid.sorted_ids():
        for key in analysis.grid.slots_of(analysis.grid.instances[id]):
            if rect.has_point(key):
                inside.append(id)
                break
    var result := _result(objective, inside.is_empty(), inside.size(), 0)
    result["instances"] = inside
    if not inside.is_empty():
        result["hint_key"] = "HINT_ZONE_MUST_STAY_FREE"
    return result


static func _all_of(
    objective: Dictionary, analysis: SiteAnalysis, mission: Dictionary
) -> Dictionary:
    var parts: Array = objective["objectives"]
    var done := 0
    var failed := {}
    for part in parts:
        var sub := evaluate(part, analysis, mission)
        if sub["satisfied"]:
            done += 1
        elif failed.is_empty():
            failed = sub
    var result := _result(objective, done == parts.size(), done, parts.size())
    if not failed.is_empty():
        result["hint_key"] = failed["hint_key"]
        result["hint_values"] = failed["hint_values"]
        result["instances"] = failed["instances"]
    return result
