@tool
class_name ScatterBrushShape

func _init() -> void:
    assert(false, "cannot instantiate base class ScatterBrushShape")


## Returns true if the given point lies within the shape
func contains(point: Vector2) -> bool:
    assert(false, "not implemented")
    return false


## Returns a random point uniformly distributed within the shape
func random_point(rng: RandomNumberGenerator) -> Vector2:
    assert(false, "not implemented")
    return Vector2(0, 0)


## Returns the origin of the shape. This is not necessarily the
## centerpoint, but a stable position relative to the shape
func origin() -> Vector2:
    assert(false, "not implemented")
    return Vector2(0, 0)


class Rectangle extends ScatterBrushShape:
    var top_left: Vector2
    var bottom_right: Vector2


    func _init(top_left: Vector2, bottom_right: Vector2) -> void:
        self.top_left = top_left
        self.bottom_right = bottom_right


    func contains(point: Vector2) -> bool:
        return point.x > self.top_left.x and point.x < self.bottom_right.x and point.y > self.top_left.y and point.y < self.bottom_right.y


    func random_point(rng: RandomNumberGenerator) -> Vector2:
        return Vector2(
            rng.randf_range(self.top_left.x, self.bottom_right.x),
            rng.randf_range(self.top_left.y, self.bottom_right.y),
        )


    func origin() -> Vector2:
        return self.top_left


class Circle extends ScatterBrushShape:
    var center: Vector2
    var radius: float


    func _init(center: Vector2, radius: float) -> void:
        self.center = center
        self.radius = radius


    func contains(point: Vector2) -> bool:
        return Geometry2D.is_point_in_circle(point, self.center, self.radius)


    func random_point(rng: RandomNumberGenerator) -> Vector2:
        var v := Vector2.from_angle(rng.randf_range(0, TAU))
        var r := self.radius * sqrt(rng.randf())
        return v * r + self.center


    func origin() -> Vector2:
        return self.center


class Triangle extends ScatterBrushShape:
    var p1: Vector2
    var p2: Vector2
    var p3: Vector2


    func _init(p1: Vector2, p2: Vector2, p3: Vector2) -> void:
        self.p1 = p1
        self.p2 = p2
        self.p3 = p3


    func random_point(rng: RandomNumberGenerator) -> Vector2:
        var a: Vector2 = self.p2 - self.p1
        var b: Vector2 = self.p3 - self.p1
        var u1: float = rng.randf()
        var u2: float = rng.randf()
        if u1 + u2 > 1:
            u1 = 1 - u1
            u2 = 1 - u2
        var w: Vector2 = a * u1 + b * u2
        return w + self.p1


    func origin() -> Vector2:
        return self.p1


class Polygon extends ScatterBrushShape:
    var boundary: PackedVector2Array
    var triangles: Array[Triangle]
    var weights: PackedFloat32Array


    func _init(boundary: PackedVector2Array):
        self.boundary = boundary
        self.triangles = []
        self.weights = []
        var points := Geometry2D.triangulate_polygon(boundary)
        for i in range(0, len(points), 3):
            var t = Triangle.new(
                boundary[points[i]],
                boundary[points[i + 1]],
                boundary[points[i + 2]],
            )
            var b: Vector2 = t.p2 - t.p1
            var c: Vector2 = t.p3 - t.p1
            var u: float = b.length_squared() * c.length_squared()
            var v: float = b.dot(c)
            var w = 0.5 * sqrt(u - v * v)
            self.triangles.append(t)
            self.weights.append(w)


    func contains(point: Vector2) -> bool:
        return Geometry2D.is_point_in_polygon(point, self.boundary)


    func random_point(rng: RandomNumberGenerator) -> Vector2:
        var tidx: int = rng.rand_weighted(self.weights)
        return self.triangles[tidx].random_point(rng)


    func origin() -> Vector2:
        return self.boundary[0]
