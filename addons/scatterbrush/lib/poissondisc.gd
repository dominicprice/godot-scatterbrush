@tool
class_name ScatterBrushPoissonDisc
extends Object

# helper objects
var rng: RandomNumberGenerator

# the resources to add. they are provided to us in a dictionary, which
# we unwrap into arrays, so ids[i], radii[i] and weights[i] contain the
# information for a single resource
var ids: PackedInt64Array
var radii: PackedFloat32Array
var weights: PackedFloat32Array

# the grid containing all objects placed so far
var grid: Grid

# the last position which we stroked at
var last_stroke: Vector2

# parameters
var k: int
var min_stroke_sep: float
var limit_ms: int
var limit_size: int
var distance_fn: Callable

####################
# Object
#####################


func _init(
        resources: Dictionary[int, PDResource],
        initial_points: Array[Point],
        distance_fn: Callable,
        k: int = 30,
        limit_ms: int = 1000,
        limit_size: int = 1000,
        rng: RandomNumberGenerator = null,
) -> void:
    assert(len(resources) > 0, "no elements")

    # assign parameters
    self.k = k
    self.limit_ms = limit_ms
    self.limit_size = limit_size
    self.distance_fn = distance_fn

    # loop through all the resources, unpacking them and determining
    # the smallest radius (which will be used to construct the grid) and
    # the biggest radius (which will be used to determine the smallest
    # step at which we can paint)
    var minimum_radius: float = 1e30 # big enough
    var maximum_radius: float = 0
    for id in resources:
        var element := resources[id]
        if element.radius < minimum_radius:
            minimum_radius = element.radius
        if element.radius > maximum_radius:
            maximum_radius = element.radius
        self.ids.append(id)
        self.radii.append(element.radius)
        self.weights.append(element.weight * element.radius)

    # also loop through the initial points to check for a smaller
    # radius. we do not need to check for a maximum radius here, as
    # we will not be painting any more of these items unless they were
    # allready in the resources above
    for point in initial_points:
        if point.radius < minimum_radius:
            minimum_radius = point.radius

    # set up grid using the smallest radius
    self.grid = Grid.new(minimum_radius / sqrt(2))

    # set up the minimum stroke distance based on the maximum radius
    self.min_stroke_sep = maximum_radius

    # add the initial points
    for point in initial_points:
        self.grid.add_point(point.pos, point.radius)

    # create rng if none provided
    if rng == null:
        self.rng = RandomNumberGenerator.new()
        self.rng.randomize()
    else:
        self.rng = rng

####################
# Public methods
#####################


func generate(shape: ScatterBrushShape) -> Dictionary[int, PackedVector2Array]:
    if last_stroke != null:
        var stroke: Vector2 = shape.origin()
        if (stroke - last_stroke).length() < min_stroke_sep:
            return { }
    last_stroke = shape.origin()

    var start_ms := Time.get_ticks_msec()
    var active_list: PackedVector2Array = []
    var samples: Dictionary[int, PackedVector2Array] = { }
    var total_items: int = 0
    for id in ids:
        samples[id] = []

    # create the initial point
    for _i in range(k):
        if _should_exit(start_ms, total_items):
            return samples
        var x0 := shape.random_point(rng)
        var idx := rng.rand_weighted(weights)
        if _try_place(x0, idx, samples, active_list):
            total_items += 1
            break

    # generate points to fill the space
    while active_list.size() > 0:
        if _should_exit(start_ms, total_items):
            return samples
        var xidx := rng.randi_range(0, active_list.size() - 1)
        var xi := active_list[xidx]
        var created_sample = false
        var idx: int = rng.rand_weighted(weights)
        var r: float = radii[idx]
        for _attempt in range(k):
            var p: Vector2 = _generate_point_near(xi, r)
            if not shape.contains(p):
                continue
            if _try_place(p, idx, samples, active_list):
                total_items += 1
                created_sample = true
                break
        if not created_sample:
            active_list.remove_at(xidx)

    return samples

####################
# Utils
#####################


func _should_exit(start_ms: int, items: int) -> bool:
    if limit_ms > 0 and (Time.get_ticks_msec() - start_ms) > limit_ms:
        printerr("time limit exceeded")
        return true
    if limit_size > 0 and items > limit_size:
        printerr("size limit exceeded")
        return true
    return false


func _generate_point_near(p: Vector2, r: float) -> Vector2:
    var length = rng.randf_range(r, 2 * r)
    var angle = rng.randf_range(0, 2 * PI)
    return Vector2.from_angle(angle) * length + p


func _try_place(
        p: Vector2,
        idx: int,
        samples: Dictionary[int, PackedVector2Array],
        active_list: PackedVector2Array,
) -> bool:
    var r := radii[idx]
    if not _can_place(p, r):
        return false
    var id := ids[idx]
    samples[id].append(p)
    active_list.append(p)
    grid.add_point(p, r, id)
    return true


func _can_place(p: Vector2, r: float) -> bool:
    var n: int = 2 * ceili(r / grid.cell_size)
    var coords := Vector2i(
        floori(p.x / grid.cell_size),
        floori(p.y / grid.cell_size),
    )

    var x0 := coords.x - n
    var x1 := coords.x + n + 1
    var y0 := coords.y - n
    var y1 := coords.y + n + 1

    for x in range(x0, x1):
        for y in range(y0, y1):
            var o := grid.get_point(Vector2i(x, y))
            if o != null:
                var s: float = o.radius
                var d2: float = (o.pos - p).length_squared()
                if distance_fn.call(d2, r, s):
                    return false

    return true


class PDResource:
    var weight: float
    var radius: float


    func _init(radius: float, weight: float = 1) -> void:
        self.weight = weight
        self.radius = radius


class Point:
    var pos: Vector2
    var radius: float
    var id: int


    func _init(pos: Vector2i, radius: float, id: int = -1) -> void:
        self.pos = pos
        self.radius = radius
        self.id = id


class Grid:
    var data: Dictionary[Vector2i, Point]
    var cell_size: float


    func _init(cell_size: float):
        self.data = { }
        self.cell_size = cell_size


    func add_point(p: Vector2, radius: float, id: int = -1) -> void:
        var gp = Vector2i(
            floori(p.x / self.cell_size),
            floori(p.y / self.cell_size),
        )
        self.data[gp] = Point.new(p, radius, id)


    func get_point(p: Vector2i) -> Point:
        return self.data.get(p)
