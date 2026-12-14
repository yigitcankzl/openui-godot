extends SceneTree
## Renders the two 128x128 Godot Asset Library icons into docs/asset-library/ from the bundled Lucide icons
## (addons/openui/icons, ISC): a cream glyph on a dark rounded square, "layout" for the core addon (UI panels),
## "box" for the world addon (3D).
##   $GODOT --headless --audio-driver Dummy --path . -s tools/make_asset_icons.gd

const SIZE := 128
const OUT := "res://docs/asset-library/"


func _init() -> void:
	_render("layout", "#3a5f8f", OUT + "icon-core.png")
	_render("box", "#3f7a5a", OUT + "icon-world.png")
	quit()


func _render(glyph: String, accent: String, path: String) -> void:
	var source := FileAccess.get_file_as_string("res://addons/openui/icons/%s.svg" % glyph)
	var body := source.substr(source.find(">") + 1).replace("</svg>", "")
	# 24-unit Lucide glyph scaled to 72 px and centred on a 128 px rounded square.
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128">
<rect width="128" height="128" rx="24" fill="#23201c"/>
<rect x="6" y="6" width="116" height="116" rx="19" fill="none" stroke="%s" stroke-width="4"/>
<g transform="translate(28 28) scale(3)" fill="none" stroke="#f2ebdd" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">%s</g>
</svg>""" % [accent, body]
	var image := Image.new()
	var err := image.load_svg_from_string(svg, 1.0)
	if err != OK or image.get_width() != SIZE:
		push_error("could not render %s (%s)" % [path, error_string(err)])
		return
	image.save_png(path)
	print("wrote %s (%dx%d)" % [path, image.get_width(), image.get_height()])
