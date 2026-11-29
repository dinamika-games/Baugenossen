class_name Progress
extends RefCounted
## Hold the cooperative's progress (DESIGN.md, 4): which missions are completed
## and which wishes of the residents are fulfilled. There is no character to
## build: the game is the building.

var completed_missions: Array[String] = []
## The fulfilled wishes, as "mission:objective" (as keys).
var fulfilled_wishes: Dictionary = {}


func has_completed(mission_id: String) -> bool:
    return mission_id in completed_missions


## A copy, which changes apart from this one.
func copy() -> Progress:
    var result := Progress.new()
    result.completed_missions = completed_missions.duplicate()
    result.fulfilled_wishes = fulfilled_wishes.duplicate()
    return result


func to_dict() -> Dictionary:
    var wishes: Array = fulfilled_wishes.keys()
    wishes.sort()
    return {"completed_missions": completed_missions.duplicate(), "fulfilled_wishes": wishes}


## Read the progress, keeping only the known missions; never null (a damaged
## record gives an empty progress, reported in [param problems]).
static func from_dict(data: Variant, content: ContentDb, problems: Array[String]) -> Progress:
    var progress := Progress.new()
    if not data is Dictionary:
        problems.append("the progress is not an object")
        return progress
    for id in data.get("completed_missions", []):
        if content.missions.has(str(id)) and str(id) not in progress.completed_missions:
            progress.completed_missions.append(str(id))
        else:
            problems.append("unknown mission %s" % id)
    var wishes: Variant = data.get("fulfilled_wishes", [])
    if not wishes is Array:
        problems.append("the fulfilled wishes are not a list")
        return progress
    for key in wishes:
        if key is String and _is_wish(key, content):
            progress.fulfilled_wishes[key] = true
        else:
            problems.append("unknown wish %s" % key)
    return progress


## Whether the key names a wish of a mission: "<mission ID>:<objective ID>"
## of one of its optional objectives.
static func _is_wish(key: String, content: ContentDb) -> bool:
    var parts := key.split(":")
    if parts.size() != 2 or not content.missions.has(parts[0]):
        return false
    for objective in content.mission(parts[0]).get("optional_objectives", []):
        if str(objective.get("id", "")) == parts[1]:
            return true
    return false
