class_name Recognition
extends RefCounted
## Apply the rules of the gratitude and the recognition (DESIGN.md, 4):
## money can't buy you love, and nothing here is bought. Every resident
## keeps their own gratitude: the thanks of the projects which they asked for
## and of their wishes which were fulfilled. It is never spent, never lost
## and never passed from one resident to another. When a resident's gratitude
## reaches a gift of theirs (data/gifts.json), they give it: a look of the
## crane or of the worker's clothes, or parts which wait from then on in the
## yard of every level which gives a part of their kind.
##
## The recognition is the journeyman's book: a stamp for every solved project
## and for every fulfilled wish; enough stamps give a title, which the player
## wears (e.g., the journeyman's neckerchief).
##
## Everything is derived from the progress (the completed missions and the
## fulfilled wishes), so nothing more is saved and nothing can drift.

## The looks which the game can draw: on the crane (the site view) and on the
## worker's clothes (the camera view).
const CRANE_LOOKS := [
    "hook_knitted",
    "crane_bunting",
    "crane_flowers",
    "crane_lantern",
    "crane_windsock",
    "crane_birdhouse",
    "crane_bell",
]
const OUTFIT_LOOKS := [
    "helmet_flower", "vest_patch", "neckerchief", "golden_band", "vest_brushes", "helmet_lamp"
]


## Every resident's gratitude: resident ID -> thanks (only the residents with
## any).
static func gratitude(progress: Progress, content: ContentDb) -> Dictionary:
    var result := {}
    if progress == null:
        return result
    for mission_id in progress.completed_missions:
        var mission := content.mission(mission_id)
        _thank(result, mission, int(mission.get("gratitude", 0)))
    for key in progress.fulfilled_wishes:
        var parts: PackedStringArray = str(key).split(":")
        var mission := content.mission(parts[0])
        for objective in mission.get("optional_objectives", []):
            if str(objective["id"]) == parts[1]:
                _thank(result, mission, int(objective.get("gratitude", 0)))
    return result


static func _thank(result: Dictionary, mission: Dictionary, amount: int) -> void:
    if amount <= 0:
        return
    for resident_id in mission.get("requester_ids", []):
        result[str(resident_id)] = int(result.get(str(resident_id), 0)) + amount


## The most gratitude a resident can ever feel: every project they ask for
## solved, with all its wishes (a gift above it could never be given).
static func reachable_gratitude(resident_id: String, content: ContentDb) -> int:
    var total := 0
    for mission_id in content.mission_order:
        var mission := content.mission(mission_id)
        if resident_id not in mission["requester_ids"]:
            continue
        total += int(mission.get("gratitude", 0))
        for objective in mission["optional_objectives"]:
            total += int(objective.get("gratitude", 0))
    return total


## The gifts which the residents gave, in the order of data/gifts.json.
static func received_gifts(progress: Progress, content: ContentDb) -> Array[Dictionary]:
    var thanks := gratitude(progress, content)
    var result: Array[Dictionary] = []
    for gift in content.gifts:
        if int(thanks.get(str(gift["resident_id"]), 0)) >= int(gift["gratitude"]):
            result.append(gift)
    return result


## The gift a resident gives next, with "missing": how much more gratitude
## it takes; {} if they gave all theirs.
static func next_gift(resident_id: String, progress: Progress, content: ContentDb) -> Dictionary:
    var thanks := int(gratitude(progress, content).get(resident_id, 0))
    var best := {}
    for gift in content.gifts:
        if str(gift["resident_id"]) != resident_id or int(gift["gratitude"]) <= thanks:
            continue
        if best.is_empty() or int(gift["gratitude"]) < int(best["gratitude"]):
            best = gift
    if best.is_empty():
        return {}
    var result := best.duplicate()
    result["missing"] = int(best["gratitude"]) - thanks
    return result


## The stamps in the journeyman's book: one for every solved project and one
## for every fulfilled wish.
static func stamps(progress: Progress) -> int:
    if progress == null:
        return 0
    return progress.completed_missions.size() + progress.fulfilled_wishes.size()


## The highest title the stamps reach (the first title needs none).
static func title(progress: Progress, content: ContentDb) -> Dictionary:
    var count := stamps(progress)
    var result: Dictionary = content.titles[0]
    for candidate in content.titles:
        if count >= int(candidate["stamps"]):
            result = candidate
    return result


## The next title, with "missing": how many more stamps; {} at the top.
static func next_title(progress: Progress, content: ContentDb) -> Dictionary:
    var count := stamps(progress)
    for candidate in content.titles:
        if int(candidate["stamps"]) > count:
            var result: Dictionary = candidate.duplicate()
            result["missing"] = int(candidate["stamps"]) - count
            return result
    return {}


## The looks the player earned: look -> true (the gifts and the titles).
static func looks(progress: Progress, content: ContentDb) -> Dictionary:
    var result := {}
    for gift in received_gifts(progress, content):
        if str(gift.get("look", "")) != "":
            result[str(gift["look"])] = true
    var count := stamps(progress)
    for candidate in content.titles:
        if count >= int(candidate["stamps"]) and str(candidate["look"]) != "":
            result[str(candidate["look"])] = true
    return result


## The parts in the yard of the level: those it gives, and after them the
## gifted parts which join a part it gives (part ID -> count). The level
## stays solvable with its own parts alone; the gifts only open more
## solutions.
static func yard_parts(mission: Dictionary, progress: Progress, content: ContentDb) -> Dictionary:
    var parts: Dictionary = mission["parts"].duplicate()
    for gift in received_gifts(progress, content):
        if not gift.has("parts") or not mission["parts"].has(str(gift["joins"])):
            continue
        for part_id in gift["parts"]:
            parts[part_id] = int(parts.get(part_id, 0)) + int(gift["parts"][part_id])
    return parts


## The residents the player has met: those who ask for a project which is
## open or completed, in the order of the projects.
static func met_residents(progress: Progress, content: ContentDb) -> Array[String]:
    var result: Array[String] = []
    if progress == null:
        return result
    for mission_id in content.mission_order:
        var mission := content.mission(mission_id)
        if not Progression.mission_available(progress, mission):
            continue
        for resident_id in mission["requester_ids"]:
            if str(resident_id) not in result:
                result.append(str(resident_id))
    return result


## What changed between two states of the progress, for the completion:
## {"gifts": the gifts given now, "title": the new title or {}, "stamps": how
## many new stamps}.
static func changes(before: Progress, after: Progress, content: ContentDb) -> Dictionary:
    var given: Array[Dictionary] = []
    var old_ids := {}
    for gift in received_gifts(before, content):
        old_ids[str(gift["id"])] = true
    for gift in received_gifts(after, content):
        if not old_ids.has(str(gift["id"])):
            given.append(gift)
    var old_title := title(before, content)
    var new_title := title(after, content)
    return {
        "gifts": given,
        "title": new_title if new_title["id"] != old_title["id"] else {},
        "stamps": stamps(after) - stamps(before),
    }
