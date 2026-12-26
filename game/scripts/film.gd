class_name Film
extends RefCounted
## What a camera has recorded: pictures, one after another in a file, and a log of what there was to
## see and when. The log stays when the pictures are thrown away to make room.

const MOST_BYTES := 250_000_000  ## of pictures, for all films together
const QUALITY := 0.62
const LOG_STEP := 0.25  ## seconds between two entries of `high` and `fast`
const GAP := 0.6  ## what comes back this soon was never gone

static var _open := {}  ## films by id, while anybody needs them
static var _busy := {}  ## films with pictures that are still being packed
static var _count := 0  ## so that no two films of the same second share a name
static var _full := MOST_BYTES  ## a test makes the disk smaller

var id := ""
var seconds := 0.0
var spans := {}  ## what was seen, to a list of [from, to] in seconds
var high := PackedFloat32Array()  ## metres above where the camera started
var fast := PackedFloat32Array()  ## metres a second
var times := PackedFloat32Array()  ## when each picture was taken
var done := false  ## nothing more is coming
var gone := false  ## thrown away

var _at := PackedInt64Array()  ## where each picture ends in the file
var _file: FileAccess
var _waiting := {}  ## pictures on their way, by number: null until they are packed
var _asked := 0
var _written := 0
var _tasks := {}


static func make() -> Film:
	var f := Film.new()
	_count += 1
	f.id = "%d-%d" % [Time.get_unix_time_from_system(), _count]
	_open[f.id] = f
	return f


## The film with this name, or null when there is none.
static func find(name_: String) -> Film:
	if _open.has(name_):
		return _open[name_]
	var log_: Variant = JSON.parse_string(FileAccess.get_file_as_string(log_file(name_))) if FileAccess.file_exists(log_file(name_)) else null
	if not log_ is Dictionary:
		return null
	var f := Film.new()
	f.id = name_
	f.seconds = log_.get("seconds", 0.0)
	f.spans = log_.get("spans", {})
	f.high = PackedFloat32Array(log_.get("high", []))
	f.fast = PackedFloat32Array(log_.get("fast", []))
	f.times = PackedFloat32Array(log_.get("times", []))
	f._at = PackedInt64Array(log_.get("at", []))
	f.done = true
	if not FileAccess.file_exists(film_file(name_)):
		f._forget_pictures()
	_open[name_] = f
	return f


static func film_file(name_: String) -> String:
	return Paths.videos().path_join(name_ + ".film")


static func log_file(name_: String) -> String:
	return Paths.videos().path_join(name_ + ".json")


# ---- recording

## A picture as the graphics card has it. Packing it takes a moment, so that happens on the side.
func add_picture(raw: PackedByteArray, size: Vector2i, at: float) -> void:
	var n := _asked
	_asked += 1
	_waiting[n] = null
	times.append(at)
	_busy[self] = true
	_tasks[n] = WorkerThreadPool.add_task(_pack.bind(n, raw, size), false, "film")


func _pack(n: int, raw: PackedByteArray, size: Vector2i) -> void:
	var img := Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, raw)
	img.convert(Image.FORMAT_RGB8)
	_packed.call_deferred(n, img.save_jpg_to_buffer(QUALITY))


func _packed(n: int, jpg: PackedByteArray) -> void:
	if _tasks.has(n):
		WorkerThreadPool.wait_for_task_completion(_tasks[n])
		_tasks.erase(n)
	if _tasks.is_empty():
		_busy.erase(self)
	_waiting[n] = jpg
	while _waiting.get(_written) != null:
		_store(_waiting[_written])
		_waiting.erase(_written)
		_written += 1
	if done and _waiting.is_empty():
		_close()


## Waits for the pictures that are still being packed. A game that closes in the middle of it never ends.
static func settle() -> void:
	for f: Film in _busy.keys():
		for n in f._tasks:
			WorkerThreadPool.wait_for_task_completion(f._tasks[n])
		f._tasks.clear()
	_busy.clear()


func _store(jpg: PackedByteArray) -> void:
	if gone:
		return
	if _file == null:
		_file = FileAccess.open(film_file(id), FileAccess.WRITE)
		if _file == null:
			return
	_file.store_buffer(jpg)
	_at.append(_file.get_position())


## Remembers what there was to see at this moment.
func note(what: String, at: float) -> void:
	var list: Array = spans.get_or_add(what, [])
	if list and at - list[-1][1] < GAP:
		list[-1][1] = snappedf(at, 0.01)
	else:
		list.append([snappedf(at, 0.01), snappedf(at, 0.01)])


func note_move(at: float, height: float, speed: float) -> void:
	while high.size() <= int(at / LOG_STEP):
		high.append(snappedf(height, 0.1))
		fast.append(snappedf(speed, 0.1))


func finish(length: float) -> void:
	seconds = length
	done = true
	if _waiting.is_empty():
		_close()
	else:
		write_log()


func _close() -> void:
	if gone:
		return
	if _file:
		_file.close()
		_file = null
	write_log()


## True once every picture is in the file.
func ready() -> bool:
	return done and _waiting.is_empty()


func write_log() -> void:
	if _file:
		_file.flush()
	var f := FileAccess.open(log_file(id), FileAccess.WRITE)
	if f:
		# Pictures that aren't in the file yet are left out: the game may end before they are.
		f.store_string(JSON.stringify({"seconds": snappedf(seconds, 0.01), "spans": spans, "high": _short(high), "fast": _short(fast), "times": _short(times.slice(0, _at.size()), 0.001), "at": Array(_at)}))


static func _short(a: PackedFloat32Array, step := 0.1) -> Array:
	return Array(a).map(func(v): return snappedf(v, step))


# ---- looking at it

func pictures() -> int:
	return _at.size()


## The number of the picture that is on screen at this second.
func number(at: float) -> int:
	return clampi(times.bsearch(at + 0.001) - 1, 0, maxi(_at.size() - 1, 0))


func picture(n: int) -> Image:
	if n < 0 or n >= _at.size():
		return null
	var f := FileAccess.open(film_file(id), FileAccess.READ)
	if f == null:
		return null
	var from: int = _at[n - 1] if n > 0 else 0
	f.seek(from)
	var img := Image.new()
	return img if img.load_jpg_from_buffer(f.get_buffer(_at[n] - from)) == OK else null


## The highest value between two moments.
static func _top(of: PackedFloat32Array, from: float, to: float) -> float:
	var best := 0.0
	for i in range(clampi(int(from / LOG_STEP), 0, of.size()), clampi(int(to / LOG_STEP) + 1, 0, of.size())):
		best = maxf(best, of[i])
	return best


func top_height(from := 0.0, to := INF) -> float:
	return _top(high, from, minf(to, seconds))


func top_speed(from := 0.0, to := INF) -> float:
	return _top(fast, from, minf(to, seconds))


## The second between two moments in which it was highest.
func top_at(from := 0.0, to := INF) -> float:
	var best := clampi(int(from / LOG_STEP), 0, high.size())
	for i in range(best, clampi(int(minf(to, seconds) / LOG_STEP) + 1, 0, high.size())):
		if high[i] > high[best]:
			best = i
	return maxf(best * LOG_STEP, from)


## What there is to see between two moments, each with how many seconds.
func seen(from := 0.0, to := INF) -> Dictionary:
	var out := {}
	for what in spans:
		var sum := 0.0
		var any := false
		for s in spans[what]:
			if s[1] >= from and s[0] <= to:
				any = true
				sum += minf(s[1], to) - maxf(s[0], from) + 0.2
		if any:
			out[what] = sum
	return out


# ---- the disk

func bytes() -> int:
	return int(_at[-1]) if _at else 0


func _forget_pictures() -> void:
	times.clear()
	_at.clear()


func throw_pictures_away() -> void:
	DirAccess.remove_absolute(film_file(id))
	_forget_pictures()
	write_log()


static func throw_away(name_: String) -> void:
	if _open.has(name_):
		_open[name_].gone = true
		_open[name_]._file = null
		_open.erase(name_)
	for f in [film_file(name_), log_file(name_)]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)


## Bytes that the pictures of all films take up.
static func on_disk() -> int:
	var sum := 0
	for f in DirAccess.get_files_at(Paths.videos()):
		if f.ends_with(".film"):
			sum += FileAccess.get_size(Paths.videos().path_join(f))
	return sum


## Makes room when there are too many films: the pictures of `order`, film names with the ones that
## matter least first, go until the rest fits. Returns how many went.
static func make_room(order: Array) -> int:
	var sum := on_disk()
	var gone := 0
	for name_ in order:
		if sum <= _full:
			break
		var f := find(name_)
		if f and f.ready() and f.bytes() > 0:
			sum -= f.bytes()
			f.throw_pictures_away()
			gone += 1
	return gone


## Deletes films that nobody has any more.
static func sweep(wanted: Dictionary) -> void:
	for f in DirAccess.get_files_at(Paths.videos()):
		var name_ := f.get_basename()
		if f.get_extension() in ["film", "json"] and not wanted.has(name_) and not (_open.has(name_) and not _open[name_].done):
			throw_away(name_)
