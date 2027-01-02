extends SceneTree
## 手机 Android（GL Compatibility）不支持 S3TC/DXT5。脚本热更包会带上 scripts/ 下的资源，
## 因此禁止任何内嵌 DXT5 的 .res 纹理混入 scripts/ 或 assets/（应改用 PNG 导入或 WebP ctex）。
var _bad: Array = []

func _init() -> void:
	_scan("res://scripts")
	_scan("res://assets")
	if _bad.is_empty():
		print("PASS  未发现内嵌 DXT5 的 Texture 资源（scripts/assets）")
		print("RESULT passed=1 failed=0")
		quit(0)
		return
	for p in _bad:
		print("FAIL  DXT5 纹理资源: " + p)
	print("RESULT passed=0 failed=%d" % _bad.size())
	quit(1)

func _scan(dir_path: String) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	d.list_dir_begin()
	var n := d.get_next()
	while n != "":
		if n.begins_with("."):
			n = d.get_next()
			continue
		var full := dir_path + "/" + n
		if d.current_is_dir():
			_scan(full)
		elif n.ends_with(".res"):
			var r = ResourceLoader.load(full)
			if r is Texture2D:
				var img: Image = r.get_image()
				if img != null and img.is_compressed() and img.get_format() == Image.FORMAT_DXT5:
					_bad.append(full)
		n = d.get_next()
	d.list_dir_end()
