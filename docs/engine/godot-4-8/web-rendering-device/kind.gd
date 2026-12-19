class_name Kind
extends RefCounted
## The same match as Quality.default_preset() of the game.


static func preset() -> String:
	match RenderingServer.get_video_adapter_type():
		RenderingDevice.DEVICE_TYPE_DISCRETE_GPU:
			return "high"
		RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
			return "medium"
	return "low"
