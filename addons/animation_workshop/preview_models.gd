@tool
extends Resource
## Editor model entries are identified by scene path.

@export var entries: Dictionary[String, String]
## Path relative to the project folder of the existing ACT authoring scene.
@export var act_sources: Dictionary[String, String]

func title_for(path: String) -> String:
	for title in entries:
		if entries[title] == path:
			return title
	return ""
