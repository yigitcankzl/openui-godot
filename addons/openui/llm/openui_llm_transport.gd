class_name OpenUILLMTransport
extends RefCounted

signal response(status_code: int, headers: PackedStringArray)
signal data(bytes: PackedByteArray)
signal completed
signal failed(message: String)


func start(_url: String, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	failed.emit("Transport is not implemented")


func poll() -> void:
	pass


func cancel() -> void:
	pass


func is_active() -> bool:
	return false
