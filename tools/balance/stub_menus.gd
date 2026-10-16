extends CanvasLayer
## Stand-in for the run's menus in bot runs: records how the run ended instead of showing the result screen.

var result := {}


func show_result(title: String, subtitle: String, _color: Color, _button: String) -> void:
	if result.is_empty():
		result = {"title": title, "subtitle": subtitle}
