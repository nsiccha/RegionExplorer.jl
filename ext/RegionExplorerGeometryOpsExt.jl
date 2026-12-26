module RegionExplorerGeometryOpsExt

# What RegionExplorer asks of GeometryOps: the union of a region's parts
# (`merge_features_by_key(...; dissolve = true)`) and whether a region's shape
# meets the area a framed map shows (`frame_neighbours`).

import GeoInterface as GI
import GeometryOps as GO
import RegionExplorer: RegionExplorer, _dissolve, _ring_moments, _shape_meets

# The union of GeoJSON polygon coordinates, as GeoJSON MultiPolygon coordinates.
# GeometryOps has no union of many polygons, so pairs are merged level by level;
# `target` keeps the areal part where two parts touch along a line, and its
# default Foster-Hormann clipping fails on shared borders, so OverlayNG is named.
function _dissolve(polygons)
    parts = Vector{Any}(_gi_polygons(polygons))
    isempty(parts) && return Any[]
    while length(parts) > 1
        parts = Any[i < length(parts) ? GI.MultiPolygon(GO.union(GO.OverlayNG(), parts[i], parts[i+1];
                                                                 target = GI.PolygonTrait())) : parts[i]
                    for i in 1:2:length(parts)]
    end
    whole = only(parts)
    polys = GI.geomtrait(whole) isa GI.PolygonTrait ? [whole] : collect(GI.getgeom(whole))
    return Any[Any[_geojson_ring(r, i == 1) for (i, r) in enumerate(GI.getring(p))] for p in polys]
end

_closed(ring) = first(ring) == last(ring) ? ring : vcat(ring, [first(ring)])
function _gi_polygon(rings)
    any(isempty, rings) && throw(ArgumentError("a polygon has an empty ring, so its shape is not known"))
    return GI.Polygon([GI.LinearRing([(Float64(q[1]), Float64(q[2])) for q in _closed(r)]) for r in rings])
end
# The polygons of a MultiPolygon's coordinates, without the empty ones, which cover nothing.
_gi_polygons(polygons) = [_gi_polygon(p) for p in polygons if !isempty(p)]

# A closed ring as GeoJSON positions, counter-clockwise when `outer`, else clockwise.
function _geojson_ring(ring, outer)
    pts = Any[Any[Float64(GI.x(q)), Float64(GI.y(q))] for q in GI.getpoint(ring)]
    pts = _closed(pts)
    return (first(_ring_moments(pts)) > 0) == outer ? pts : reverse(pts)
end

# Whether a GeoJSON geometry meets one of the (lon0, lat0, lon1, lat1) boxes its
# bounding box meets.
function _shape_meets(geom, boxes)
    shape = _gi_geometry(Val(Symbol(geom["type"])), geom)
    shape === nothing && return true
    return any(r -> GO.intersects(shape, _gi_polygon([[[r[1], r[2]], [r[3], r[2]], [r[3], r[4]], [r[1], r[4]]]])), boxes)
end
_gi_geometry(::Val{:Polygon}, g) = _gi_polygon(g["coordinates"])
_gi_geometry(::Val{:MultiPolygon}, g) = GI.MultiPolygon(_gi_polygons(g["coordinates"]))
_gi_geometry(::Val, g) = nothing   # points and lines: their bounding box decides

end
