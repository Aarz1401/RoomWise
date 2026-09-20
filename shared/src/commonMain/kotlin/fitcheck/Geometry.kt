package fitcheck

import kotlin.math.*
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json

val roomJson = Json { prettyPrint = true; encodeDefaults = true; ignoreUnknownKeys = false }
private const val EPS = 1e-8
fun footprint(d: Dimensions, p: Pose): List<Point> = listOf(
    Point(-d.width/2, -d.depth/2), Point(d.width/2, -d.depth/2),
    Point(d.width/2, d.depth/2), Point(-d.width/2, d.depth/2)
).map { Point(p.x + it.x*cos(p.yaw) - it.z*sin(p.yaw), p.z + it.x*sin(p.yaw) + it.z*cos(p.yaw)) }
fun wallEnds(e: RoomElement): List<Point> = listOf(-.5, .5).map {
    Point(e.pose.x + it*e.dimensions.width*cos(e.pose.yaw), e.pose.z + it*e.dimensions.width*sin(e.pose.yaw))
}
private fun cross(a: Point, b: Point, c: Point) = (b.x-a.x)*(c.z-a.z) - (b.z-a.z)*(c.x-a.x)
private fun onEdge(p: Point, a: Point, b: Point) = abs(cross(a,b,p)) < EPS && p.x >= min(a.x,b.x)-EPS && p.x <= max(a.x,b.x)+EPS && p.z >= min(a.z,b.z)-EPS && p.z <= max(a.z,b.z)+EPS
fun inside(p: Point, polygon: List<Point>, includeEdge: Boolean = true): Boolean {
    if (polygon.size < 3) return false
    var result = false
    polygon.indices.forEach { i ->
        val a = polygon[i]; val b = polygon[(i+1)%polygon.size]
        if (onEdge(p,a,b)) return includeEdge
        if ((a.z > p.z) != (b.z > p.z) && p.x < (b.x-a.x)*(p.z-a.z)/(b.z-a.z)+a.x) result = !result
    }
    return result
}
private fun crossing(a: Point,b: Point,c: Point,d: Point) = cross(a,b,c)*cross(a,b,d) < -EPS && cross(c,d,a)*cross(c,d,b) < -EPS
fun overlaps(a: List<Point>, b: List<Point>): Boolean {
    // Separating-axis test on both rotated rectangles. Touching is treated conservatively as overlap.
    for (poly in listOf(a,b)) for (i in poly.indices) {
        val p = poly[i]; val q = poly[(i+1)%poly.size]; val axis = Point(-(q.z-p.z), q.x-p.x)
        val aa = a.map { it.x*axis.x+it.z*axis.z }; val bb = b.map { it.x*axis.x+it.z*axis.z }
        if (aa.max() < bb.min()-EPS || bb.max() < aa.min()-EPS) return false
    }
    return true
}
fun contained(shape: List<Point>, boundary: List<Point>): Boolean {
    if (!shape.all { inside(it,boundary) }) return false
    for (i in shape.indices) for (j in boundary.indices)
        if (crossing(shape[i],shape[(i+1)%shape.size],boundary[j],boundary[(j+1)%boundary.size])) return false
    // A concave notch can enter through a boundary vertex without a proper segment crossing.
    if (boundary.any { inside(it,shape,includeEdge=false) }) return false
    return shape.indices.all { i -> val a=shape[i];val b=shape[(i+1)%shape.size]; inside(Point((a.x+b.x)/2,(a.z+b.z)/2),boundary) }
}
data class PlacementResult(val boundary: String, val collisions: List<String>, val complete: Boolean) {
    val fits get() = complete && boundary == "Inside scanned boundary" && collisions.isEmpty()
    fun explanation() = listOf(boundary, if (collisions.isEmpty()) "No overlap with recognized objects" else "Overlaps: ${collisions.joinToString()}",
        if (fits) "Dimension footprint fits captured geometry" else "Fit not confirmed",
        "Door swing, chair movement and unrecognized objects are not checked").joinToString(" · ")
}
fun checkPlacement(room: Room, d: Dimensions, p: Pose): PlacementResult {
    require(d.valid() && listOf(p.x,p.z,p.yaw).all { it.isFinite() })
    val box = footprint(d,p)
    val complete = room.boundaryComplete && validPolygon(room.boundary)
    val collisions = room.objects.filter { it.dimensions.valid() && overlaps(box,footprint(it.dimensions,it.pose)) }.map { it.kind }
    return PlacementResult(if (!complete) "Boundary check incomplete" else if (contained(box,room.boundary)) "Inside scanned boundary" else "Outside scanned boundary", collisions, complete)
}
fun validPolygon(p: List<Point>): Boolean {
    if (p.size < 3 || p.any { !it.x.isFinite() || !it.z.isFinite() }) return false
    var area = 0.0
    for (i in p.indices) {
        val a=p[i];val b=p[(i+1)%p.size]
        if (hypot(a.x-b.x,a.z-b.z)<EPS) return false
        area += a.x*b.z-b.x*a.z
        for (j in i+1 until p.size) {
            if (j==i+1 || (i==0 && j==p.lastIndex)) continue
            val c=p[j];val d=p[(j+1)%p.size]
            if (crossing(a,b,c,d) || onEdge(a,c,d) || onEdge(b,c,d) || onEdge(c,a,b)) return false
        }
    }
    return abs(area) > .01
}
fun inferBoundary(walls: List<RoomElement>): List<Point> {
    if (walls.size < 3) return emptyList()
    val remaining=walls.map(::wallEnds).toMutableList()
    val first=remaining.removeAt(0); val result=mutableListOf(first[0],first[1])
    while (remaining.isNotEmpty()) {
        val last=result.last()
        val matches=remaining.flatMapIndexed { i, e -> e.mapIndexedNotNull { j, p -> if(hypot(p.x-last.x,p.z-last.z)<.03) i to j else null } }
        if(matches.size!=1) return emptyList()
        val (i,j)=matches.single();val edge=remaining.removeAt(i)
        result.add(edge[1-j])
    }
    if (hypot(result.last().x-result.first().x,result.last().z-result.first().z)>=.03) return emptyList()
    result.removeAt(result.lastIndex)
    return result.takeIf(::validPolygon) ?: emptyList()
}
fun decodeRoom(text: String): Room {
    require(text.length <= 5_000_000) { "Room file too large" }
    val r = roomJson.decodeFromString<Room>(text)
    require(r.schemaVersion==1 && r.units=="m" && r.coordinates=="right-handed:Y-up:floor-XZ:yaw-X-toward-Z") { "Unsupported room schema, units or coordinates" }
    require(r.walls.size+r.objects.size+r.openings.size<=5000)
    (r.walls+r.openings+r.objects).forEach { e ->
        require(listOf(e.pose.x,e.pose.z,e.pose.yaw,e.dimensions.width,e.dimensions.depth,e.dimensions.height).all { it.isFinite() && abs(it)<=1000 }) { "Invalid geometry" }
        require(e.dimensions.width>0 && e.dimensions.height>0 && e.dimensions.depth>=0)
        require(e.transform.isEmpty() || (e.transform.size==16 && e.transform.all { it.isFinite() }))
        if(e.transform.size==16) {
            require(abs(e.transform[12]-e.pose.x)<.001 && abs(e.transform[14]-e.pose.z)<.001) { "Transform/pose mismatch" }
            val yaw=atan2(e.transform[2],e.transform[0])
            require(abs(sin(yaw-e.pose.yaw))<.001 && cos(yaw-e.pose.yaw)>.999) { "Transform orientation mismatch" }
        }
    }
    require(r.boundary.all { it.x.isFinite() && it.z.isFinite() })
    require(!r.boundaryComplete || validPolygon(r.boundary)) { "Invalid boundary" }
    if(r.boundaryComplete) return r
    val b=inferBoundary(r.walls)
    return r.copy(boundary=b, boundaryComplete=b.isNotEmpty())
}
// Called by Swift before sharing, so phone exports use the same validation as desktop import.
class RoomBridge {
    fun validate(text: String): String = try {
        if (text.isBlank()) "" else roomJson.encodeToString(decodeRoom(text))
    } catch (_: Throwable) { "" }

    fun safeDecode(text: String): Room? = try {
        if (text.isBlank()) null else decodeRoom(text)
    } catch (_: Throwable) { null }

    fun encodeRoom(room: Room): String = try {
        roomJson.encodeToString(room)
    } catch (_: Throwable) { "" }

    fun encodeProducts(products: List<Product>): String = try {
        roomJson.encodeToString(products)
    } catch (_: Throwable) { "[]" }

    fun decodeProducts(text: String): List<Product> = try {
        if (text.isBlank()) emptyList() else roomJson.decodeFromString(text)
    } catch (_: Throwable) { emptyList() }
}
