class_name Prints
## What the 3D printer needs and makes: filament from the shop, and every kind of part the player has
## printed. In the drawers, a printed part is the goods "print:" and a number of its own.

const PRINTER := "printer"
const SPOOL := 500.0  ## grams on a full one
const SAMPLE := 120.0  ## and on the one that comes with the printer

## dense in g/cm3, strong is what it takes in MPa along its lines, stiff its shear modulus in GPa, between
## how much of that is left from one layer to the next.
const STUFF := {
	"pla": {"name": "PLA", "dense": 1.24, "strong": 50.0, "stiff": 1.28, "between": 0.55},
	"petg": {"name": "PETG", "dense": 1.27, "strong": 45.0, "stiff": 0.75, "between": 0.75},
	"foam": {"name": "Foaming PLA", "dense": 0.62, "strong": 17.0, "stiff": 0.45, "between": 0.6},
	"flex": {"name": "Flexible filament", "dense": 1.21, "strong": 30.0, "stiff": 0.012, "between": 0.85},
}
const FILAMENT := {
	"pla_orange": {"stuff": "pla", "name": "PLA filament, orange", "color": Color(1.0, 0.42, 0.06), "price": 9.0},
	"pla_white": {"stuff": "pla", "name": "PLA filament, white", "color": Color(0.93, 0.93, 0.9), "price": 9.0},
	"pla_black": {"stuff": "pla", "name": "PLA filament, black", "color": Color(0.07, 0.07, 0.08), "price": 9.0},
	"pla_blue": {"stuff": "pla", "name": "PLA filament, blue", "color": Color(0.08, 0.3, 0.8), "price": 9.0},
	"pla_green": {"stuff": "pla", "name": "PLA filament, green", "color": Color(0.2, 0.65, 0.2), "price": 9.0},
	"petg_grey": {"stuff": "petg", "name": "PETG filament, grey", "color": Color(0.42, 0.45, 0.48), "price": 12.0},
	"foam_white": {"stuff": "foam", "name": "Foaming PLA, cream", "color": Color(0.9, 0.86, 0.74), "price": 19.0},
	"flex_black": {"stuff": "flex", "name": "Flexible filament, black", "color": Color(0.05, 0.05, 0.055), "price": 22.0},
}
const ABOUT := {
	"pla": "500 g. Easy to print, stiff, and heavy enough to notice on a rocket. The place to start.",
	"petg": "500 g. Tougher than PLA: it bends before it breaks. A thin fin of it flutters sooner, though.",
	"foam": "500 g. Foams up in the hot nozzle, so parts weigh half as much. They break more easily, too: make them thicker.",
	"flex": "500 g. Soft like rubber when it is printed, so a wheel of it holds on to the ground. Nothing that has to stay in shape, though: no fins, no propellers.",
}
const SHADER := "res://shaders/printed.gdshader"

static var made := {}  ## every printed part there is, by its goods: see `add`
static var _faces := {}
static var _meshes := {}


static func is_print(goods: String) -> bool:
	return goods.begins_with("print:")


static func info(goods: String) -> Dictionary:
	if is_print(goods):
		return {"name": made.get(goods, {}).get("name", "Printed part"), "price": 0.0, "about": "Out of your own printer."}
	if FILAMENT.has(goods):
		return FILAMENT[goods].merged({"about": ABOUT[FILAMENT[goods].stuff], "pack": int(SPOOL)})
	return {}


# ---- printed parts

## Makes a kind of printed part known and returns its goods. `r` has: name, mesh (the file with its shape),
## role, start and values (of the Shape it was), holes in mm, down (which side lay on the bed), infill, grams,
## stuff, and bands: the colours from the bed upwards as [from which height in mm, html colour].
static func add(r: Dictionary) -> String:
	r = JSON.parse_string(JSON.stringify(r))
	var goods := "print:" + JSON.stringify(r, "", true).md5_text().left(12)
	made[goods] = r
	return goods


## Keeps a shape in a file of its own, as the design may change or go. Returns its name.
static func keep(faces: PackedVector3Array) -> String:
	var name_ := lend(faces)
	var at := Paths.prints().path_join(name_ + ".stl")
	if not FileAccess.file_exists(at):
		var f := FileAccess.open(at, FileAccess.WRITE)
		if f:
			f.store_buffer(Triangles.write_stl(faces))
	return name_


## The same without a file, for a part that is only looked at. It is gone when the game ends.
static func lend(faces: PackedVector3Array) -> String:
	var name_ := name_of(faces)
	_faces[name_] = faces
	return name_


static func name_of(faces: PackedVector3Array) -> String:
	return hash_of(Triangles.write_stl(faces))


static func hash_of(bytes: PackedByteArray) -> String:
	var hash_ := HashingContext.new()
	hash_.start(HashingContext.HASH_MD5)
	hash_.update(bytes)
	return hash_.finish().hex_encode()


## What is in the drawers of the same shape, in another color or plastic: the most alike. "" when there is none.
## Two prints of one design are different goods, and a plan is happy with either.
static func like(goods: String, bank: Bank, least := 1) -> String:
	var best := ""
	var most := -1
	var r: Dictionary = made.get(goods, {})
	for g in made:
		if g != goods and r and made[g].mesh == r.mesh and made[g].role == r.role and bank.count(g) >= least:
			var alike := int(made[g].stuff == r.stuff) * 4 + int(made[g].infill == r.infill) * 2 + int(made[g].down == r.down)
			if alike > most:
				most = alike
				best = g
	return best


static func faces(mesh_: String) -> PackedVector3Array:
	if not _faces.has(mesh_):
		var at := Paths.prints().path_join(mesh_ + ".stl")
		_faces[mesh_] = Triangles.read_stl(FileAccess.get_file_as_bytes(at)).get("faces", PackedVector3Array()) if FileAccess.file_exists(at) else PackedVector3Array()
	return _faces[mesh_]


static func mesh(mesh_: String) -> ArrayMesh:
	if not _meshes.has(mesh_):
		_meshes[mesh_] = Solid.mesh(faces(mesh_), Triangles.shade(faces(mesh_), 32.0))
	return _meshes[mesh_]


## Forgets what is nowhere any more: neither goods in `used` nor files in `meshes`.
static func sweep(used: Dictionary, meshes: Dictionary) -> void:
	for g in made.keys():
		if used.has(g):
			meshes[made[g].mesh] = true
		else:
			made.erase(g)
	for f in DirAccess.get_files_at(Paths.prints()):
		if not meshes.has(f.get_basename()):
			DirAccess.remove_absolute(Paths.prints().path_join(f))


## The turn that puts a side of a shape onto the bed.
static func lay(down: Vector3) -> Basis:
	if down.z > 0.9999:  # head over heels, across its long way
		return Basis(Vector3(1, 0, 0), PI)
	return Basis(Quaternion(down.normalized(), Vector3(0, 0, -1)))


## The printer's space, in mm with z up, as the game's.
static func to_world() -> Basis:
	return Basis(Vector3(0.001, 0, 0), Vector3(0, 0, -0.001), Vector3(0, 0.001, 0))


## How a shape looks in plastic. `down` is the side that lay on the bed, in its own space; `cut` hides what
## is higher than that many mm above the bed, `infill` is what one sees there.
static func plastic(bands: Array, down: Vector3, low: float, infill := 0.15, cut := 1e6) -> ShaderMaterial:
	var m := MeshKit.shader_mat(SHADER, {"up": -down.normalized(), "low": low, "infill": infill, "cut": cut})
	paint(m, bands)
	return m


static func paint(m: ShaderMaterial, bands: Array) -> void:
	var colors := PackedColorArray()
	var from := PackedFloat32Array()
	for b in bands.slice(-6):
		colors.append(Color(b[1]))
		from.append(b[0])
	while colors.size() < 6:
		colors.append(colors[-1])
		from.append(1e6)
	m.set_shader_parameter("colors", colors)
	m.set_shader_parameter("starts", from)


## A picture-ready spool: the plastic on it shrinks with the grams that are left.
static func spool(n: Node3D, goods: String, grams: float, at := Vector3.ZERO) -> Node3D:
	var s := Node3D.new()
	s.position = at
	n.add_child(s)
	var side := MeshKit.mat(Color(0.1, 0.1, 0.11), 0.5)
	for x in [-1, 1]:
		MeshKit.cyl(s, 0.085, 0.004, side, Vector3(x * 0.029, 0, 0), Vector3(0, 0, 90))
	MeshKit.cyl(s, 0.028, 0.056, side, Vector3.ZERO, Vector3(0, 0, 90))
	var r := sqrt(0.03 * 0.03 + (0.077 * 0.077 - 0.03 * 0.03) * clampf(grams / SPOOL, 0.0, 1.0))
	if grams > 0.5:
		var roll := MeshKit.cyl(s, r, 0.053, MeshKit.mat(FILAMENT[goods].color, 0.35), Vector3.ZERO, Vector3(0, 0, 90))
		roll.name = "roll"
	# A dot, so that one sees it turn.
	for x in [-1, 1]:
		MeshKit.cyl(s, 0.012, 0.0045, MeshKit.mat(Color(0.75, 0.75, 0.72), 0.5), Vector3(x * 0.029, 0.05, 0), Vector3(0, 0, 90))
	return s


## Goods of this file, lying on y = 0.
static func look(n: Node3D, goods: String) -> void:
	if FILAMENT.has(goods):
		spool(n, goods, SPOOL, Vector3(0, 0.085, 0)).rotation_degrees = Vector3(0, 65, 0)
	elif made.has(goods):
		var p := PrintedPart.new(goods)
		p.dress(n)
		p.free()
