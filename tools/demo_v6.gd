extends "res://tools/demo_v5.gd"

## Demo video v6 (tools/record_demo_v6.sh). Same takes as v4/v5 (part=main, part=end,
## part=caption, part=xclip5), with a request that sets a scene: the model is told to place 1-4
## Prop scenery pieces on the "scenery" anchor, and a bridge beside a campfire asks for two of
## them (the 2026-12-11 take: Prop("bridge") and Prop("campfire")).

const PROMPT_V6 := "Two skeleton knights guard a stone bridge beside a campfire. Roll to strike."


func _initialize() -> void:
	prompt = PROMPT_V6
	super._initialize()
