extends Node
## 1.14：改名「拾山海」后的一次性旧存档迁移。
## config/name 变了会让 user:// 从 app_userdata/山海驯灵 变成 app_userdata/拾山海；
## 启动时（早于 LocaleManager 读设置）把旧目录里的存档与设置复制到新目录，绝不覆盖已有新档。

## 1.13 及以前的 config/name，也是旧 user:// 目录名。
const OLD_DIR_NAME := "山海驯灵"
const MARKER := "user://legacy_user_dir_migrated.txt"
## 不搬的引擎缓存目录（日志、着色器缓存之类，和玩家数据无关）。
const SKIP_DIRS: Array[String] = ["logs", "shader_cache", "objectdb_snapshots"]


func _ready() -> void:
	migrate_if_needed()


## 旧 user:// 目录：新目录的兄弟目录（Linux/Windows/macOS 的布局一致）。
func old_user_dir() -> String:
	return OS.get_user_data_dir().get_base_dir().path_join(OLD_DIR_NAME)


## 执行一次迁移；force 供自检重复调用。返回复制成功的文件数。
func migrate_if_needed(force: bool = false) -> int:
	var old_dir: String = old_user_dir()
	var new_dir: String = OS.get_user_data_dir()
	if old_dir == new_dir or not DirAccess.dir_exists_absolute(old_dir):
		return 0
	if not force and FileAccess.file_exists(MARKER):
		return 0
	DirAccess.make_dir_recursive_absolute(new_dir)
	var copied: int = _copy_tree(old_dir, new_dir)
	var marker: FileAccess = FileAccess.open(MARKER, FileAccess.WRITE)
	if marker != null:
		marker.store_line("from=%s" % old_dir)
		marker.store_line("copied=%d" % copied)
		marker.close()
	if copied > 0:
		print("1.14 旧存档迁移：从 %s 复制 %d 个文件到 %s" % [old_dir, copied, new_dir])
	return copied


## 只复制玩家数据：顶层文件 + saves 等目录；已有同名文件不覆盖。
func _copy_tree(source: String, target: String) -> int:
	var copied: int = 0
	for file_name: String in DirAccess.get_files_at(source):
		if file_name.ends_with(".import"):
			continue
		var from_path: String = source.path_join(file_name)
		var to_path: String = target.path_join(file_name)
		if FileAccess.file_exists(to_path):
			continue
		if DirAccess.copy_absolute(from_path, to_path) == OK:
			copied += 1
	for dir_name: String in DirAccess.get_directories_at(source):
		if SKIP_DIRS.has(dir_name):
			continue
		var from_dir: String = source.path_join(dir_name)
		var to_dir: String = target.path_join(dir_name)
		DirAccess.make_dir_recursive_absolute(to_dir)
		copied += _copy_tree(from_dir, to_dir)
	return copied
