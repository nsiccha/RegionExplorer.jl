using Test
using RegionExplorer
using HTMXObjects
using AlgebraOfVega
import GeometryOps     # as an app with a map does: `dissolve = true` and `frame_neighbours` need it

include("boundaries.jl")

@testset "German dates and times on charts" begin
    pts = AlgebraOfVega.data((t = ["2026-10-26T15:00:00"], v = [1.0])) * AlgebraOfVega.mapping(:t, :v) *
          AlgebraOfVega.visual(AlgebraOfVega.Makie.Scatter)
    cfg = AlgebraOfVega.to_vegalite(pts * GERMAN * POINTER)["config"]
    # AoV owns the locale data; RegionExplorer composes it with its date/tick formats.
    locale = AlgebraOfVega.to_vegalite(pts * AlgebraOfVega.locale_config(:de))["config"]["locale"]
    @test cfg["locale"] == locale
    # German order and the 24-hour clock come from the formats, not the locale.
    @test cfg["timeFormat"] == "%d.%m.%Y"
    fmt = cfg["axisTemporal"]["format"]
    @test fmt["hours"] == fmt["minutes"] == "%H:%M"
    @test fmt["milliseconds"] == ".%L" && fmt["seconds"] == ":%S"
    @test fmt["date"] == "%a %-d." && fmt["week"] == "%-d. %b" && fmt["month"] == "%B" && fmt["year"] == "%Y"
    @test cfg["axisX"]["labelAngle"] == 0
    # POINTER merges in without replacing the shared config.
    @test cfg["mark"]["cursor"] == "pointer"
    # An app's own axis format on top replaces the per-spacing formats and keeps the rest.
    own = AlgebraOfVega.config(config = Dict("axisTemporal" => Dict("format" => "%a %d.%m. %H:%M")))
    cfg2 = AlgebraOfVega.to_vegalite(pts * GERMAN * own)["config"]
    @test cfg2["axisTemporal"]["format"] == "%a %d.%m. %H:%M"
    @test cfg2["locale"] == locale && cfg2["timeFormat"] == "%d.%m.%Y"
end

@testset "URL helpers" begin
    @test url_base("") == ""
    @test url_base("/p/regions") == "/p/regions"
    @test url_base("p/regions/") == "/p/regions"
    @test assets_prefix("/") == "assets/vendor"
    @test assets_prefix("/kreis/01001") == "../assets/vendor"
    @test assets_prefix("/a/b/c") == "../../assets/vendor"
    @test assets_prefix("/daten/") == "../assets/vendor"
    @test assets_prefix("/"; base = "/p/regions") == "/p/regions/assets/vendor"
    @test assets_prefix("/region/01004?x=1"; base = "/p/regions") == "/p/regions/assets/vendor"
end

include("actions.jl")
include("regions.jl")
include("geometry_optional.jl")

@testset "Maps" begin
    sq(x0, y0) = [[[x0, y0], [x0 + 1, y0], [x0 + 1, y0 + 1], [x0, y0]]]
    feats = Any[Dict("properties" => Dict("AGS" => "01001"), "geometry" => Dict("type" => "Polygon", "coordinates" => sq(0, 0))),
                Dict("properties" => Dict("AGS" => "01001"), "geometry" => Dict("type" => "Polygon", "coordinates" => sq(2, 0))),
                Dict("properties" => Dict("AGS" => "01002"), "geometry" => Dict("type" => "MultiPolygon", "coordinates" => [sq(5, 5)]))]
    merged = merge_features_by_key(feats, "AGS")
    @test length(merged) == 2 && length(merged[1]["geometry"]["coordinates"]) == 2
    # dissolve = true: each key as the union of its parts, a coarser level built from a finer one.
    box(x0, y0, x1, y1) = [ring(x0, y0, x1, y1)]
    part(k, c) = Dict("properties" => Dict("K" => k, "name" => "part of $k"),
                      "geometry" => Dict{String,Any}("type" => "Polygon", "coordinates" => c))
    twice(r) = sum(r[i][1] * r[i+1][2] - r[i+1][1] * r[i][2] for i in 1:length(r)-1)
    net_area(polys) = sum(twice(r) for p in polys for r in p) / 2
    ring8 = [part("R", box(x, y, x + 1, y + 1)) for x in 0:2, y in 0:2 if (x, y) != (1, 1)]
    tjunction = [part("T", box(0, 0, 2, 1)), part("T", box(0, 1, 1, 2)), part("T", box(1, 1, 2, 2))]
    apart = [part("A", box(10, 0, 11, 1)), part("A", box(12, 0, 13, 1))]
    dissolved = merge_features_by_key(vcat(ring8, tjunction, apart), "K"; dissolve = true)
    d = Dict(f["properties"]["K"] => f["geometry"]["coordinates"] for f in dissolved)
    @test length(d["R"]) == 1 && length(d["R"][1]) == 2 && net_area(d["R"]) ≈ 8   # around a gap: one polygon, one hole
    @test length(d["T"]) == 1 && length(d["T"][1]) == 1 && net_area(d["T"]) ≈ 4   # borders need not share vertices
    @test length(d["A"]) == 2 && net_area(d["A"]) ≈ 2                              # separate pieces stay separate
    # RFC 7946: closed rings, outer counter-clockwise, holes clockwise.
    @test all(r[1] == r[end] for v in values(d) for p in v for r in p)
    @test all(twice(p[1]) > 0 && all(twice(h) < 0 for h in p[2:end]) for v in values(d) for p in v)
    @test dissolved[1]["properties"]["name"] == "part of R" && dissolved[1]["geometry"]["type"] == "MultiPolygon"
    @test dissolved == merge_features_by_key(vcat(ring8, tjunction, apart), "K"; dissolve = true)
    # Without dissolve every part stays as it is.
    @test length(merge_features_by_key(ring8, "K")[1]["geometry"]["coordinates"]) == 8
    geo = Dict{String,Any}("type" => "FeatureCollection", "features" => merged)
    @test length(geo_subset(geo, Set(["01002"]))["features"]) == 1
    spec = choropleth((AGS = ["01001", "01002"], share = [10.0, 20.0], district = ["A", "B"]), geo;
                      color = :share => "Anteil (%)",
                      tooltip = Any[Dict("field" => "district", "type" => "nominal", "title" => "Kreis")])
    vl = AlgebraOfVega.to_vegalite(spec)
    @test vl["mark"] == "geoshape" || vl["mark"]["type"] == "geoshape"
    @test vl["config"]["locale"]["number"]["decimal"] == ","
    @test vl["config"]["mark"]["cursor"] == "pointer"
    @test vl["config"]["legend"]["orient"] == "bottom"
    @test vl["config"]["legend"]["labelOverlap"] == "greedy" && vl["config"]["legend"]["labelSeparation"] == 8
    @test any(t -> get(t, "field", "") == "district", vl["encoding"]["tooltip"])
    # A numeric colour's legend writes compact German numbers ("500 Tsd.", "1,5 Mio."); a category keeps its own labels.
    @test vl["encoding"]["color"]["legend"]["labelExpr"] == RegionExplorer._compact_legend_labels(:de)
    # Its end labels are moved inside the gradient, so the chart's edge cuts none:
    # `−3,35` on a tick just inside the start would read `3,35` (snag choropleth-legen-2e390d89).
    @test vl["encoding"]["color"]["legend"]["encoding"]["labels"]["dx"] ==
          Dict("value" => Dict("expr" => AlgebraOfVega._GRADIENT_LABEL_DX))
    neg = AlgebraOfVega.to_vegalite(choropleth((AGS = ["01001", "01002"], lf = [-3.3502, -3.15]), geo; color = :lf => "log"))
    @test neg["encoding"]["color"]["legend"]["labelExpr"] == RegionExplorer._compact_legend_labels(:de)
    @test haskey(neg["encoding"]["color"]["legend"]["encoding"]["labels"], "dx")
    for (label, color_scale) in ((:region => "Region", (; palette = ["#1b9e77", "#d95f02"])),
                                 (:flag => "Flagge", (; colormap = :blues)))
        cv = AlgebraOfVega.to_vegalite(choropleth((AGS = ["01001", "01002"], region = ["Nord", "Süd"], flag = [true, false]), geo;
                                                  color = label, color_scale))
        @test !haskey(get(cv["encoding"]["color"], "legend", Dict()), "labelExpr")
    end
    # Marks on the map: points at longitude/latitude over the polygons.
    pts = AlgebraOfVega.data((lon = [0.5], lat = [0.5], name = ["P"])) * AlgebraOfVega.mapping(:lon, :lat) *
          AlgebraOfVega.visual(AlgebraOfVega.Makie.Scatter)
    vm = AlgebraOfVega.to_vegalite(choropleth((AGS = ["01001"], share = [1.0]), geo; color = :share => "A", marks = pts))
    @test occursin("longitude", repr(vm)) && occursin("geoshape", repr(vm))
    # Captions write AoV's own words in German.
    cap = html(captioned(spec, "re-test"; title = "T", short = "S", long = (h.p("L"),)))
    @test occursin("Daten anzeigen", cap) && !occursin("Show data", cap)
    # `heading` makes the title the chart's heading (HTMXObjects 0.1.249); without
    # it the caption has none, and a level outside 1–6 is HTMXObjects' refusal.
    @test !occursin("caption-title", cap)
    headed = html(captioned(spec, "re-test"; title = "T", short = "S", long = (h.p("L"),), heading = 3))
    @test occursin("<h3 class=\"caption-title\"><strong>T</strong></h3>", headed)
    @test_throws ArgumentError captioned(spec, "re-test"; title = "T", short = "S", long = (h.p("L"),), heading = 7)
end

@testset "Neighbours a framed map shows" begin
    # Kreise of 1° longitude × 0.6° latitude (about square on the map at 52° N): R in the middle of a 7 × 7 grid.
    cell(i, j) = rectangle(13.0 + i, 52.0 + 0.6j, 14.0 + i, 52.6 + 0.6j)
    name(i, j) = (i, j) == (0, 0) ? "R" : "K$(i)_$(j)"
    level = fc(Any[feat(name(i, j), cell(i, j)) for j in -3:3 for i in -3:3])
    ring1 = Set(name(i, j) for i in -1:1 for j in -1:1 if (i, j) != (0, 0))
    # The frame box (R plus 12 %) meets the eight Kreise around R; the map's usual widths add no further one.
    @test Set(frame_neighbours(level, "R")) == ring1 && !("R" in frame_neighbours(level, "R"))
    @test frame_neighbours(level, "R") == [f["properties"]["AGS"] for f in level["features"] if f["properties"]["AGS"] in ring1]
    # A map four times as wide as high also shows the next Kreise east and west, beside the box only.
    @test Set(frame_neighbours(level, "R"; aspect = (0.7, 4.0))) == union(ring1, Set(name(i, j) for i in (-2, 2) for j in -1:1))
    # Framed on another shape with the same bounds (the region's own units), the same Kreise.
    units = fc(feat("a", rectangle(13.0, 52.0, 13.5, 52.6)), feat("b", rectangle(13.5, 52.0, 14.0, 52.6)))
    @test Set(frame_neighbours(level, "R"; frame = units)) == ring1
    # A region counts by its shape: an L around the far corner, whose bounding box covers the whole map, is not shown.
    ell = feat("L", geometry("Polygon", [[[15.6, 50.0], [16.0, 50.0], [16.0, 54.6],
                [10.0, 54.6], [10.0, 54.2], [15.6, 54.2], [15.6, 50.0]]]))
    alone = fc(feat("R", cell(0, 0)), ell)
    @test frame_neighbours(alone, "R") == String[]
    @test_throws ArgumentError frame_neighbours(level, "nope")
    @test_throws ArgumentError frame_neighbours(level, "R"; aspect = (2.0, 1.0))
    @test TOUCH_HINT == "Auf dem Touchscreen: Tippen zeigt, langes Drücken klickt."
end

# Every choropleth pans and zooms (snag choropleth-map-p-14f9e933): AlgebraOfVega
# gives a map figure its gesture params and moves every layer's projection through
# their `extent`, unless the figure carries params of its own or a placed
# projection. So every form RegionExplorer builds must reach AoV without either.
@testset "Maps pan and zoom" begin
    projections(d, out = Any[]) = (d isa AbstractDict && (haskey(d, "projection") && push!(out, d["projection"]);
                                                         foreach(k -> projections(get(d, k, nothing), out), ("layer", "spec")));
                                   d isa AbstractVector && foreach(x -> projections(x, out), d); out)
    function zooms(spec)
        vl = lowered(spec)
        ps = projections(vl)
        names = [p["name"] for p in get(vl, "params", Any[])]
        return "aov_zoom" in names && !isempty(ps) &&
               all(p -> occursin("aov_zoom", get(get(p, "extent", Dict()), "expr", "")), ps)
    end
    sq(k, x, y; d = 1.0) = feat(k, rectangle(x, y, x + d, y + d))
    units = fc([sq("a", 9.0, 54.0), sq("b", 10.0, 54.0), sq("c", 9.0, 55.0)])
    level = fc([sq("L1", 9.0, 54.0; d = 2.0), sq("L2", 11.0, 54.0; d = 2.0)])
    rows = (AGS = ["a", "b", "c"], share = [1.0, 2.0, 3.0], name = ["Nord-West", "B", "C"])
    color = :share => "Anteil"
    pts = AlgebraOfVega.data((lon = [9.5], lat = [54.5])) * AlgebraOfVega.mapping(:lon, :lat) *
          AlgebraOfVega.visual(AlgebraOfVega.Makie.Scatter)
    near = (; rows = (AGS = ["L2"],), geo = level)
    framed = choropleth(rows, units; color, context = near, outline = geo_subset(level, Set(["L1"])),
                        labels = :name, marks = pts)
    @test zooms(choropleth(rows, units; color))
    @test zooms(framed)                                                   # 6 layers on one projection
    @test zooms(framed * AlgebraOfVega.config(link = (; group = "app", key = :AGS)))   # hover-linked to a table
    @test zooms(choropleth(rows, units; color, outline = geo_subset(units, Set(["a"])), labels = :name))
    @test zooms(choropleth(rows, units; color = nothing, context = near, marks = pts,
                           outline = geo_subset(level, Set(["L1"]))))
    @test zooms(choropleth(rows, units; color, stroke = :fill))
    @test zooms(choropleth(rows, "geo/units.json"; color, labels = :name, label_at = units,
                           context = (; rows = (AGS = ["L2"],), geo = "geo/level.json"), frame = geo_subset(level, Set(["L1"]))))
    @test zooms(choropleth(rows, units; color, labels = (; rows = (AGS = ["L1"], name = ["Land"]), text = :name, at = level,
                                                         interactive = true, tooltip = Any[Dict("field" => "name")])))
    # Grid cells as boxes (`cell_boxes`) pan and zoom like polygons, beside polygon context and outline.
    boxes = cell_box_table(units; key = :AGS)
    @test zooms(choropleth(rows, cell_boxes(AlgebraOfVega.by_url(boxes, "geo/boxes.json")); color, stroke = :fill,
                           context = near, outline = geo_subset(level, Set(["L1"])), labels = :name, marks = pts))
    # Edge-fitted names read the zoomed projection, so they stay whole at the edge.
    fitted = last(filter(l -> l["mark"]["type"] == "text", lowered(framed)["layer"]))["mark"]
    @test occursin("scale('projection'", fitted["dx"]["expr"]) && occursin("width", fitted["dx"]["expr"])
end

@testset "Grid cells as boxes" begin
    poly(rings...) = geometry("Polygon", Any[rings...])
    grid_feature(k, g) = feat(k, g; key = "gid")
    # Three 100 m cells near Kiel, one clockwise and one a MultiPolygon, coordinates rounded to 5 decimals.
    cells = fc(grid_feature("a", poly(ring(10.0, 54.0, 10.00154, 54.0009))),
               grid_feature("b", poly(reverse(ring(10.00154, 54.0, 10.00307, 54.0009)))),
               grid_feature("c", Dict{String,Any}("type" => "MultiPolygon", "coordinates" => [[ring(10.0, 54.0009, 10.00153, 54.00180)]])),
               Dict{String,Any}("type" => "Feature", "properties" => Dict{String,Any}("gid" => "x"), "geometry" => nothing))

    # The box table: the key, then each cell's bounds; a feature without geometry has no box.
    t = cell_box_table(cells; key = :gid)
    @test keys(t) == (:gid, :west, :south, :east, :north)
    @test t.gid == ["a", "b", "c"] && eltype(t.gid) == String
    @test t.west == [10.0, 10.00154, 10.0] && t.east == [10.00154, 10.00307, 10.00153]
    @test t.south == [54.0, 54.0, 54.0009] && t.north == [54.0009, 54.0009, 54.0018]
    @test cell_box_table(cells["features"]; key = "gid") == t
    # A vertex rounded off its box by 1e-5 degrees (about 1 m) is still a box.
    nudged = fc(grid_feature(7, poly([[10.0, 54.0], [10.00154, 54.00001], [10.00154, 54.0009], [10.00001, 54.0009], [10.0, 54.0]])))
    @test cell_box_table(nudged; key = :gid).gid == [7]
    # What is no box: a rotated square, a triangle on three corners, an L, no area, no key.
    rotated = fc(grid_feature("r", poly([[10.0005, 54.0], [10.0015, 54.0003], [10.001, 54.0009], [10.0, 54.0006], [10.0005, 54.0]])))
    triangle = fc(grid_feature("t", poly([[10.0, 54.0], [10.001, 54.0], [10.001, 54.001], [10.0, 54.0]])))
    ell = fc(grid_feature("l", poly([[10.0, 54.0], [10.002, 54.0], [10.002, 54.001], [10.001, 54.001], [10.001, 54.002], [10.0, 54.002], [10.0, 54.0]])))
    flat_cell = fc(grid_feature("f", poly(ring(10.0, 54.0, 10.001, 54.0))))
    @test occursin("\"r\" is not a longitude/latitude box", argument_message(() -> cell_box_table(rotated; key = :gid)))
    @test occursin("its area is 50.0 %", argument_message(() -> cell_box_table(triangle; key = :gid)))
    @test occursin("\"l\" is not a longitude/latitude box", argument_message(() -> cell_box_table(ell; key = :gid)))
    @test occursin("no area", argument_message(() -> cell_box_table(flat_cell; key = :gid)))
    @test occursin("no property \"AGS\"", argument_message(() -> cell_box_table(cells; key = :AGS)))

    # `cell_boxes` takes a table, `by_url(table, url)` or an address, never GeoJSON.
    B = "/geo/boxen"
    @test occursin("cell_box_table", argument_message(() -> cell_boxes(cells)))
    @test occursin("cell_box_table", argument_message(() -> cell_boxes(cells["features"])))
    @test occursin("empty", argument_message(() -> cell_boxes("")))
    @test occursin("Int64", argument_message(() -> cell_boxes(3)))

    # A field of cells among grey context cells, every cell a rect looked up by key from its box table.
    vals = (gid = ["a", "b"], wert = [10.0, 20.0], name = ["Nord-Ost", "Süd"])
    color = :wert => "Lärm (%)"
    source(l) = only(tr for tr in l["transform"] if haskey(tr, "lookup"))
    vl = lowered(choropleth(vals, cell_boxes(AlgebraOfVega.by_url(t, B)); key = :gid, color, stroke = :fill, strokeWidth = 0.4,
                            context = (; rows = (; gid = ["c"]), geo = cell_boxes(B)),
                            tooltip = Any[Dict("field" => "name", "title" => "Zelle")]))
    ctx, field = vl["layer"]
    @test ctx["mark"]["type"] == field["mark"]["type"] == "rect"
    for l in (ctx, field)
        @test all(ch -> haskey(l["encoding"], ch), ("longitude", "latitude", "longitude2", "latitude2"))
        @test source(l)["from"]["data"]["url"] == B && source(l)["from"]["key"] == "gid" && source(l)["lookup"] == "gid"
        @test source(l)["from"]["fields"] == ["west", "south", "east", "north"]
        @test l["mark"]["clip"] === true
    end
    @test !occursin("coordinates\":[[[", AlgebraOfVega.JSON.json(vl))  # no polygon enters the spec
    # The seam stroke shares the fill's scale; the context cells have none and keep their grey.
    @test field["encoding"]["stroke"]["field"] == field["encoding"]["color"]["field"] == "wert"
    @test field["mark"]["strokeWidth"] == 0.4
    @test ctx["mark"]["fill"] == RegionExplorer._CONTEXT_GREY && ctx["mark"]["stroke"] === nothing
    @test field["encoding"]["color"]["legend"]["labelExpr"] == RegionExplorer._compact_legend_labels(:de)
    @test any(e -> get(e, "field", "") == "name", field["encoding"]["tooltip"])
    @test ctx["data"]["values"] == [Dict("gid" => "c")] && length(field["data"]["values"]) == 2
    # `frame = :auto` frames on the coloured cells' boxes, from the table Julia holds: all of them, as for GeoJSON.
    box = frame_box(Dict{String,Any}("type" => "MultiPoint", "coordinates" => [[10.0, 54.0], [10.00307, 54.0018]]))
    @test all(l -> flat_coords(l["projection"]["fit"]["geometry"]["coordinates"]) ≈ flat_coords(box["geometry"]["coordinates"]), vl["layer"])
    # A keyed outline of cells frames on the outlined cells alone, and is a rect without fill.
    out = lowered(choropleth(vals, cell_boxes(t); key = :gid, color, context = (; rows = (; gid = ["c"]), geo = cell_boxes(t)),
                             outline = (; rows = (; gid = ["b"]), geo = cell_boxes(t))))
    @test out["layer"][3]["mark"]["type"] == "rect" && out["layer"][3]["mark"]["fill"] === nothing
    @test haskey(source(out["layer"][3])["from"]["data"], "values")   # an inline table travels in the spec
    only_b = frame_box(Dict{String,Any}("type" => "MultiPoint", "coordinates" => [[10.00154, 54.0], [10.00307, 54.0009]]))
    @test flat_coords(out["layer"][1]["projection"]["fit"]["geometry"]["coordinates"]) ≈ flat_coords(only_b["geometry"]["coordinates"])
    # The context's join key may be spelled `data_column => box_column`.
    pair = lowered(choropleth(vals, cell_boxes(B); key = :gid, color, frame = nothing,
                              context = (; rows = (; zelle = ["c"]), geo = cell_boxes(B), key = :zelle => :gid)))
    @test source(pair["layer"][1])["lookup"] == "zelle" && source(pair["layer"][1])["from"]["key"] == "gid"
    # Names at the centres of their cells.
    named = lowered(choropleth(vals, cell_boxes(t); key = :gid, color, labels = :name))
    lab = Dict(r["gid"] => r for r in named["layer"][end]["data"]["values"])
    @test lab["a"]["label_lon"] ≈ 10.00077 && lab["a"]["label_lat"] ≈ 54.00045 && lab["b"]["label_lon"] ≈ 10.002305
    # Boxes given by address alone: what needs them in Julia says what to pass.
    @test occursin("by_url", argument_message(() -> choropleth(vals, cell_boxes(B); key = :gid, color, context = ((; gid = ["c"]), cell_boxes(B)))))
    @test occursin("label_at", argument_message(() -> choropleth(vals, cell_boxes(B); key = :gid, color, labels = :name)))
    @test lowered(choropleth(vals, cell_boxes(B); key = :gid, color, labels = :name, label_at = cells))["layer"][end]["mark"]["type"] == "text"
    # A plain GeoJSON choropleth is unchanged: polygons, no rect.
    plain = lowered(choropleth(vals, cells; key = :gid, color))
    @test plain["mark"] == "geoshape" || plain["mark"]["type"] == "geoshape"
end

@testset "Layout" begin
    # The current region (last) is no link, so it needs no page address.
    entries = [(; key = "region-de", text = "Deutschland", url = "/region/de", page = "/?region=de"),
               (; key = "region-01", text = "Schleswig-Holstein", url = "/region/01")]
    crumbs = html(breadcrumb(entries; target = "#r"))
    @test occursin("hx-get=\"/region/de\"", crumbs) && !occursin("hx-get=\"/region/01\"", crumbs)
    @test occursin("hx-push-url=\"/?region=de\"", crumbs)
    @test occursin("<strong>Schleswig-Holstein</strong>", crumbs)
    one = html(zoom_link((; key = "kita-K1", text = "Kita A", url = "/ansicht/kita-K1", page = nothing,
                          target = "#view"); target = "#r"))
    @test occursin("hx-target=\"#view\"", one)   # an entry's own target wins
    body = region_body(h.p("map"), h.p("view"); nav = (h.p("nav"),), view_id = "v")
    page = html(explorer_layout(body; id = "r"))
    @test occursin("id=\"r\"", page) && occursin("id=\"v\"", page)
    @test occursin("Nur Karte", page) && occursin("Nur Ansicht", page) && occursin("role=\"separator\"", page)
    # A focusable separator is a widget: WAI-ARIA requires its value, here the
    # map's share of the width, which the grid's style starts from too
    # (snag focusable-explor-83e53f70, axe-core's aria-required-attr).
    divider = match(r"<div [^>]*role=\"separator\"[^>]*>", page).match
    @test occursin("tabindex=\"0\"", divider) && occursin("aria-valuenow=\"42\"", divider)
    @test occursin("aria-valuemin=\"20\"", divider) && occursin("aria-valuemax=\"80\"", divider)
    @test occursin("aria-valuetext=\"Karte 42 %\"", divider)
    @test occursin("var(--region-split,42%)", html(h.div(explorer_assets()...)))
    # The modes are toggle buttons drawn as switch pills: the shown mode is aria-pressed.
    @test count("aria-pressed=\"true\"", page) == 1 && count("aria-pressed=\"false\"", page) == 2
    @test !occursin("outline", page)
    @test !occursin("hx-get", page)   # no declaration: the frame loads nothing
    # The address names the level: the zoom target loads it from `url` (a static
    # bundle's page file opened at a deeper level's address).
    addressed = html(explorer_layout(body; id = "r", url = "/region",
                                     url_params = url_params(region = "01" => :key; values = (region = ["de", "01"],))))
    frame = match(r"<div [^>]*id=\"r\"[^>]*>", addressed).match
    @test occursin("hx-get=\"/region\"", frame) && occursin("hx-trigger=\"none\"", frame)
    for (k, v) in pairs(url_params(region = "01" => :key; values = (region = ["de", "01"],)))
        @test occursin(replace(string(k), "_" => "-") * "=", frame)
    end
    @test_throws ArgumentError explorer_layout(body; id = "r", url = "/region")
    @test_throws ArgumentError explorer_layout(body; id = "r", url_params = url_params(region = "01"))
    assets = html(h.div(explorer_assets()...))
    @test occursin("setAttribute('aria-pressed'", assets) && !occursin("className", assets)
    @test occursin("--region-split", assets) && occursin("localStorage", assets) && occursin("htmx:afterSettle", assets)
    @test occursin("window.regionExplorerLayout", assets) && occursin("htmx:load", assets)
    # The grid has its split without the explorer_layout root (a zoom route opened
    # as a page), so the sticky map stays beside the view instead of over it.
    @test occursin("var(--region-split,42%)", assets)
    # A zoom leaves the window where it is: nothing in the zoom target is a
    # scroll anchor, and the target keeps its height while a progress
    # placeholder stands in for the new level (snag a-zoom-throws-th-308e7682).
    @test occursin(".region-explorer-body{overflow-anchor:none}", assets)
    # In a phone-wide window the map stands above the view, without the divider,
    # and scrolls with the page, so it cannot cover the view; beside it, a 390 px
    # phone's table got 112 px (snag explorer-layout-aae768be). The rules follow
    # the two-column ones they override, which have the same specificity.
    phone = "@media (max-width:600px){.region-explorer-grid{grid-template-columns:minmax(0,1fr)}" *
            ".region-explorer-divider{display:none}.region-explorer-map{position:static}}"
    @test occursin(phone, assets)
    @test findfirst(phone, assets).start > findfirst(".region-explorer-map{position:sticky", assets).start
    @test findfirst(phone, assets).start > findfirst(".region-explorer-grid{display:grid", assets).start
    # An estimate_lines cell: the interval under the estimate, neither part broken.
    @test occursin(".region-explorer-estimate>*{white-space:nowrap}", assets)
    @test occursin(".region-explorer-estimate>small{display:block}", assets)
    @test occursin("class=\"region-explorer-body\"", page)
    @test occursin("t.style.minHeight = t.offsetHeight", assets) && occursin("z.style.minHeight = ''", assets)
    vl = AlgebraOfVega.to_vegalite(ranking((district = ["A", "B"], share = [10.0, 30.0], key = ["a", "b"]);
                                           label = :district, value = :share, xlabel = "Anteil", ylabel = "Kreis"))
    @test vl["encoding"]["y"]["sort"] == ["B", "A"]   # highest first
end

@testset "Explorer table" begin
    rows = [(id = "K1", kreis = "Neumünster", name = "Kita A", n = 10),
            (id = "K2", kreis = "Neumünster", name = "Kita B", n = missing),
            (id = "K3", kreis = "Flensburg", name = "Kita C", n = 30)]
    columns = [Column("Name"; cell = r -> r.name),
               Column("Kinder"; help = "Zahl der Kinder", cell = r -> de_int(r.n), value = r -> r.n,
                      summary = ColumnSummary(:sum, r -> r.n))]
    groupings = Pair{String,Any}["Kreis" => (r -> r.kreis), "Alle" => nothing]
    detail_url = r -> "/kita/" * r.id
    t = html(explorer_table(rows; columns, key = r -> r.id, id = "t-explorer", detail_url, groupings,
                            group_by = "Kreis"))
    @test occursin("t-explorer", t) && occursin("Kita A", t) && occursin("Kita C", t)
    @test occursin("data-htmxo-leaf=\"K1\"", t) && occursin("/kita/K1", t)
    @test occursin("Neumünster", t) && occursin("Flensburg", t)
    @test occursin("Zahl der Kinder", t)            # column help in the header
    @test occursin("data-sort-value=\"10\"", t)
    @test !occursin("No matching rows", t)          # German table texts
    @test !occursin("hx-get=\"/", replace(t, "/kita/" => ""))  # regrouping needs no route
    # Nested levels (pills) work the same way.
    @test occursin("Kita B", html(explorer_table(rows; columns, key = r -> r.id, id = "t-nested",
                                                 detail_url, groupings, group_by = ["Kreis"])))
    flat = html(explorer_table(rows; columns, key = r -> r.id, id = "t-flat", detail_url))
    @test occursin("Kita B", flat) && occursin("–", flat)
    # A column with a `value` is a number cell: the ⬇ CSV writes the exact value,
    # not the German text, and a missing one an empty field (snag
    # explorer-table-n-7a0c4d8b). The flat table has no group sums, which carry
    # the attribute too.
    @test occursin("data-htmxo-number=\"10\"", flat) && occursin("data-htmxo-number=\"30\"", flat)
    @test occursin(r"<td[^>]*data-htmxo-number=\"\"[^>]*>–</td>", flat)
    @test !occursin("data-htmxo-number", html(RegionExplorer._cell(columns[1], rows[1])))
    # Custom labels must not change the stored number or promote it to Float64.
    formatted = (h.strong("30"), " %")
    for (text, value, key) in (("12,3 %", 0.123, "0.123"), ("1.234", 1234, "1234"),
                               ("ja", true, "1"), ("nein", false, "0"),
                               (formatted, 0.3f0, "0.3"),
                               (h.small("large"), Int64(2)^53 + 1, "9007199254740993"))
        cell = html(numcell(text, value))
        @test occursin("data-sort-value=\"$key\"", cell)
        @test occursin("data-htmxo-number=\"$key\"", cell)
    end
    @test occursin("<strong>30</strong> %", html(numcell(formatted, 0.3f0)))
    # A missing result still belongs to a numeric column, even when it is
    # `nothing` and the caller supplies markup as the visible placeholder.
    absent = [(id = "A$i", n = v) for (i, v) in enumerate((missing, nothing, NaN, Inf, -Inf))]
    placeholder(r) = ("n/a ", h.small(r.id))
    cols = [Column("Name"; cell = r -> r.id), Column("Value"; cell = placeholder, value = r -> r.n)]
    table = html(explorer_table(absent; columns = cols, key = r -> r.id, id = "t-absent", detail_url))
    for r in absent
        c = html(numcell(placeholder(r), r.n))
        @test occursin("data-sort-value=\"\"", c) && occursin("data-htmxo-number=\"\"", c)
        @test occursin(c, table)
    end
end

@testset "Explorer table: several sort orders for one column" begin
    DE = table_texts(:de)
    rows = [(id = "Z1", land = "Berlin", name = "Mitte", mean = 440_000.0, q025 = 410_000.0, q975 = 480_000.0),
            (id = "Z2", land = "Berlin", name = "Pankow", mean = 76_200.0, q025 = 60_000.0, q975 = 103_000.0),
            (id = "Z3", land = "Hamburg", name = "Altona", mean = missing, q025 = missing, q975 = missing)]
    estimate(r) = estimate_lines(r.mean, r.q025, r.q975)
    columns = [Column("Gebiet"; cell = r -> r.name),
               Column("Beschäftigte"; cell = estimate, help = "Schätzwert mit 95-%-Intervall",
                      sort_keys = interval_sort_keys(r -> r.mean, r -> r.q025, r -> r.q975; texts = DE),
                      summary = ColumnSummary(:sum, r -> r.mean; sigdigits = 2))]
    sort_attr(td) = match(r"data-htmxo-sort-keys=\"[^\"]*\"", html(td)).match
    for (groupings, group_by) in ((nothing, nothing), (Pair{String,Any}["Land" => (r -> r.land), "Keine" => nothing], "Land"))
        t = html(explorer_table(rows; columns, key = r -> r.id, id = "t-sortkeys", detail_url = r -> "/z/" * r.id,
                                groupings, group_by))
        # The header names the five orders in German, with its help and the ▾ menu.
        @test occursin(sort_attr(h.th(; sort_values(interval_sort_keys(; texts = DE)...)...)), t)
        @test occursin("Schätzwert", t) && occursin("Intervallbreite", t)
        @test occursin("Schätzwert mit 95-%-Intervall", t)
        # Each leaf's cell carries its five values (estimate, bounds, widths) and shows its text.
        @test occursin(sort_attr(h.td(; interval_sort_values(440_000.0, 410_000.0, 480_000.0)...)), t)
        @test occursin(sort_attr(h.td(; interval_sort_values(76_200.0, 60_000.0, 103_000.0)...)), t)
        @test occursin(sort_attr(h.td(; interval_sort_values(missing, missing, missing)...)), t)
        @test occursin("<span>440\u00a0Tsd.</span> <small>(410–480\u00a0Tsd.)</small>", t)
        @test occursin("<span>80\u00a0Tsd.</span> <small>(60–100\u00a0Tsd.)</small>", t)
    end
    # The reader's key comes back through default_sort.
    t = html(explorer_table(rows; columns, key = r -> r.id, id = "t-sortkey-default", detail_url = r -> "/z/" * r.id,
                            default_sort = (col = 2, key = "Intervallbreite", dir = :desc)))
    @test occursin("aria-sort=\"descending\"", t) && occursin("data-htmxo-sort-key=\"3\"", t)
    # A column without sort_keys keeps one order.
    plain = html(explorer_table(rows; columns = [Column("Gebiet"; cell = r -> r.name),
                                                  Column("Mittel"; cell = r -> de_compact(r.mean), value = r -> r.mean)],
                                key = r -> r.id, id = "t-onekey", detail_url = r -> "/z/" * r.id))
    @test !occursin("data-htmxo-sort-keys", plain)
    # refused: `value` would be a second, ignored source of the column's sort values
    @test_throws ArgumentError Column("B"; cell = estimate, value = r -> r.mean,
                                      sort_keys = interval_sort_keys(r -> r.mean, r -> r.q025, r -> r.q975))
    # refused: explorer_table builds the cells, so it must compute the values (names alone sort by text)
    @test_throws ArgumentError Column("B"; cell = estimate, sort_keys = interval_sort_keys(; texts = DE))
    # refused by HTMXObjects: a menu of one order
    @test_throws ArgumentError Column("B"; cell = estimate, sort_keys = ["Schätzwert" => r -> r.mean])
    # A fractional estimate (a ratio) is HTMXObjects' format_interval in the
    # cell, with the same sort orders (regionexplorer-use §4; snag
    # de-fractional-es-e923fd7e).
    ratios = [(id = "R1", name = "Methode A", q50 = 1.46, q025 = 0.89, q975 = 2.29),
              (id = "R2", name = "Methode B", q50 = -0.42, q025 = -0.61, q975 = -0.25)]
    ratio_col = Column("Verhältnis"; cell = r -> format_interval(r.q50, r.q025, r.q975; texts = DE),
                       sort_keys = interval_sort_keys(r -> r.q50, r -> r.q025, r -> r.q975; texts = DE))
    t = html(explorer_table(ratios; columns = [Column("Methode"; cell = r -> r.name), ratio_col],
                            key = r -> r.id, id = "t-ratio", detail_url = r -> "/r/" * r.id))
    @test occursin("1,5 (0,9–2,3)", t) && occursin(" bis ", t)
    @test occursin(sort_attr(h.td(; interval_sort_values(1.46, 0.89, 2.29)...)), t)
end

@testset "Builders render" begin
    gloss = html(glossary(["Rohquote" => "Beobachtete Quote."]; class = "g-test"))
    @test occursin("Rohquote", gloss) && occursin("g-test", gloss)
    badge = html(simulated_badge())
    @test occursin("simulierte Daten", badge)
    # A row of tiles: the grid's class around the tiles, in order, each tile classed.
    row = html(kpi_row(kpi_tile("Gemeinden", "10.786", "in 400 Kreisen"),
                       kpi_tile("Messorte", "1.700", "simuliert"; simulated = true)))
    @test startswith(row, "<div class=\"region-explorer-kpis\"><style>")
    @test occursin("</style><article class=\"region-explorer-kpi\">", row)
    @test count("<article class=\"region-explorer-kpi\">", row) == 2
    # The row carries its own styles, so tiles look right on a page whose head has
    # no explorer_assets() (snag regionexplorer-k-b336312e): the grid, the value's
    # size and the badge's pill, once per row, with the CSS's `>` left unescaped.
    @test count("<style>", row) == 1
    @test occursin(".region-explorer-kpis{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(220px,100%),1fr))", row)
    @test occursin(".region-explorer-kpis>.region-explorer-kpi{margin:0}", row)
    @test occursin(".region-explorer-kpi>p{font-size:1.4rem", row)
    @test occursin(".region-explorer-sim{display:inline-block;", row)
    # Text versions of the page read the figures, never the CSS.
    for mime in ("text/markdown", "text/plain")
        text = repr(mime, SemanticSection("Figures", Any[kpi_row(kpi_tile("Gemeinden", "10.786", "in 400 Kreisen"))]))
        @test occursin("10.786", text) && occursin("Gemeinden", text)
        @test !occursin("grid-template-columns", text) && !occursin("font-size", text)
    end
    @test findfirst("Gemeinden", row).start < findfirst("Messorte", row).start
    @test occursin("<p>10.786</p>", row) && occursin("simulierte Daten", row)
    # The badge follows its label after a space: "Messorte" and the badge never
    # read "Messortesimulierte Daten" (todo 0b27p7l). An unsimulated tile has none.
    @test occursin("<small>Messorte <small class=\"region-explorer-sim\">simulierte Daten</small></small>", row)
    @test occursin("<small>Gemeinden</small>", row)
    # Its layout ships with explorer_assets(), and so do the badge's pill and the
    # risk classes' dots.
    css = html(h.div(explorer_assets()...))
    @test occursin(".region-explorer-kpis{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(220px,100%),1fr))", css)
    @test occursin(".region-explorer-kpi>p{font-size:1.4rem", css)
    @test occursin(".region-explorer-sim{display:inline-block;", css) && occursin("border:1px solid #fab219", css)
    @test occursin(".region-explorer-risk::before{content:\"●\"", css)
    for level in ("high", "mid", "low")
        @test occursin(".region-explorer-risk[data-risk-level=\"$level\"]{--region-explorer-risk-color:", css)
    end
    # The level the dot's colour follows is the same word in every language, also
    # for custom thresholds and labels.
    for (p, level) in ((0.75, "high"), (0.6, "high"), (0.45, "mid"), (0.3, "mid"), (0.1, "low")), lang in (:de, :en)
        @test occursin("data-risk-level=\"$level\"", html(risk_badge(p; lang)))
        @test occursin("data-risk-level=\"$level\"", html(risk_inline(p; lang)))
    end
    for render in (risk_badge, risk_inline)
        custom = html(render(0.35; high = 0.35, mid = 0.1, labels = ("A", "B", "C")))
        @test occursin("data-risk-level=\"high\"", custom) && occursin("data-risk=\"A\"", custom)
        @test html(render(nothing)) == html(h.span("–"))
    end
end

# A site on explorer_page: the shell marks the nav entry of the request's page,
# and a subtree that declares its own language gets it.
@htmx struct ShellTestEnglish
    __lang__ = "en"
    @get index() = h.p("english")
end

@htmx struct ShellTestApp
    __page__(content) = let base = url_base(__prefix__)
        explorer_page(content; title = "Probe", base, assets = :cdn, footer = h.small("Datenbasis"),
                      nav = ["Karte" => base * "/", "Methodik" => base * "/modell", "Begriffe" => base * "/#begriffe"])
    end
    @get index() = h.p("start")
    @get modell(sub::String = "") = h.p("modell ", sub)
    @include en = ShellTestEnglish()
end

@testset "Page shell" begin
    once(head) = html(h.div(head...))
    page = html(explorer_page(h.p("Inhalt"); title = "Kita-Aufsicht SH", head_title = "Kita-Aufsicht Schleswig-Holstein",
                              base = "/p/X", nav = ["Karte" => "/p/X/", "Methodik" => "/p/X/modell"],
                              footer = h.small("Datenbasis"),
                              extra_head = Any[vega_head()..., explorer_assets()..., h.style("x{}")]))
    @test occursin("<html lang=\"de\"", page)
    @test occursin("<title>Kita-Aufsicht Schleswig-Holstein</title>", page)
    @test count("<title>Kita", page) == 1
    @test occursin("<a href=\"/p/X/\"><strong>Kita-Aufsicht SH</strong></a>", page)
    @test occursin("<nav aria-label=\"Hauptnavigation\">", page) && occursin("Zum Inhalt springen", page)
    @test occursin("<li><a href=\"/p/X/modell\">Methodik</a></li>", page)
    @test occursin("<main class=\"container\" id=\"main\"><p>Inhalt</p></main>", page)
    @test occursin("<footer class=\"container\"><small>Datenbasis</small></footer>", page)
    # German framework words (toasts, the loading line).
    @test occursin("Anfrage fehlgeschlagen", page) && occursin("Wird geladen…", page)
    # An app's own wording replaces them.
    @test !occursin("Anfrage fehlgeschlagen", html(explorer_page(h.p("x"); title = "T", error_texts = error_texts(:en))))
    # RegionExplorer's head and AoV's come once, also when the app still lists them,
    # and the app's own head stays.
    @test count(".region-explorer-grid{", page) == count(".region-explorer-grid{", once(explorer_assets()))
    @test count("vega-embed", page) == count("vega-embed", once(vega_head()))
    @test occursin("<style>x{}</style>", page)
    inline = html(explorer_page(h.p("x"); title = "T", vega = (; source = :inline),
                                extra_head = vega_head(; source = :inline)))
    @test count("vega-embed", inline) == count("vega-embed", once(vega_head(; source = :inline)))
    @test !occursin("vega-embed", html(explorer_page(h.p("x"); title = "T", vega = nothing)))
    @test occursin("pico.min.css", page) && !occursin("HTMXObjects._PICO", page)
    # refused by HTMXObjects' pico_page: a page has one <title>, and head_title is it
    @test_throws ArgumentError explorer_page(h.p("x"); title = "T", extra_head = Any[h.title("Zweiter")])

    route!(ShellTestApp())
    current(body) = [m.match for m in eachmatch(r"<a href=\"[^\"]*\" aria-current=\"page\">[^<]*", body)]
    answer(url; kw...) = String(dispatch(:GET, url; kw...).body)
    @test current(answer("/")) == ["<a href=\"/\" aria-current=\"page\">Karte"]
    @test current(answer("/modell")) == ["<a href=\"/modell\" aria-current=\"page\">Methodik"]
    @test current(answer("/modell/annahmen")) == ["<a href=\"/modell\" aria-current=\"page\">Methodik"]
    prefixed = answer("/modell"; headers = ["X-Forwarded-Prefix" => "/p/Probe"])
    @test current(prefixed) == ["<a href=\"/p/Probe/modell\" aria-current=\"page\">Methodik"]
    @test occursin("<a href=\"/p/Probe/\"><strong>Probe</strong></a>", prefixed)
    english = answer("/en")
    @test occursin("<html lang=\"en\"", english) && isempty(current(english))
    @test occursin("<footer class=\"container\"><small>Datenbasis</small></footer>", english)
end

# An explorer on an English page: every
# word and number format RegionExplorer writes follows the page's `__lang__`, and
# a page that declares none stays German.
const LANG_GEO = Dict{String,Any}("type" => "FeatureCollection", "features" => Any[
    Dict("type" => "Feature", "properties" => Dict("AGS" => "01"),
         "geometry" => Dict("type" => "Polygon", "coordinates" => [[[0, 0], [1, 0], [1, 1], [0, 0]]]))])
const LANG_ROWS = [(; AGS = "01", name = "Nord", n = 1.5e6, p = 0.45)]

# One explorer block as an app's route writes it, passing no language anywhere.
function lang_probe()
    spec = choropleth(LANG_ROWS, LANG_GEO; color = :n => "Cs-137",
                      tooltip = Any[Dict("field" => "name", "title" => "Region")])
    map = captioned(spec, "lang-map"; title = "Map", short = "A click zooms in. " * touch_hint(), long = (h.p("L"),))
    view = h.div(explorer_table(LANG_ROWS; columns = [Column("Region"; cell = r -> r.name)], key = r -> r.AGS,
                                id = "lang-table", detail_url = r -> "/d/" * r.AGS),
                 kpi_row(kpi_tile("Sites", "12", "measured"; simulated = true)), risk_inline(0.45),
                 funnel([(; e = 100.0, r = 0.03)]; exposure = :e, rate = :r, label = :e, xlabel = "x", ylabel = "y"),
                 ranking((name = ["Nord"], n = [1.5]); label = :name, value = :n, xlabel = "n", ylabel = "region"))
    return h.div(explorer_assets()..., explorer_layout(region_body(map, view); id = "lang-r"))
end

@htmx struct LangProbeEnglish
    __lang__ = "en-GB"
    @get index() = lang_probe()
end

@htmx struct LangProbe
    @get index() = lang_probe()
    @include en = LangProbeEnglish()
end

@testset "English pages" begin
    # The language: a symbol names German or English; a page's BCP 47 tag is
    # German for "de" and its regions, else English, as HTMXObjects' own texts.
    @test RegionExplorer._lang(:de) === :de && RegionExplorer._lang(:en) === :en
    @test RegionExplorer._lang("de-CH") === :de && RegionExplorer._lang("en-GB") === :en
    @test RegionExplorer._lang("fr") === :en
    @test_throws ArgumentError RegionExplorer._lang(:fr)
    @test_throws ArgumentError explorer_layout(h.p("x"); id = "r", lang = :fr)
    @test RegionExplorer._page_lang() == "de"     # outside a route: German, as before

    # German: HTMXObjects' unit words after a no-break space, as de_compact writes them.
    @test RegionExplorer._compact_legend_labels(:de) == "isNumber(datum.value) && datum.label !== '' && " *
        "abs(datum.value) >= 9999.5 ? (abs(datum.value) >= 999950000000 ? format(datum.value / 1e12, ',.4~r') + '\u00a0Bio.' : " *
        "abs(datum.value) >= 999950000 ? format(datum.value / 1e9, ',.4~r') + '\u00a0Mrd.' : " *
        "abs(datum.value) >= 999950 ? format(datum.value / 1e6, ',.4~r') + '\u00a0Mio.' : " *
        "format(datum.value / 1e3, ',.4~r') + '\u00a0Tsd.') : datum.label"
    @test TOUCH_HINT == touch_hint() == touch_hint(:de) == "Auf dem Touchscreen: Tippen zeigt, langes Drücken klickt."
    @test html(region_body(h.p("m"), h.p("v"))) == html(region_body(h.p("m"), h.p("v"); lang = :de))

    # English, call by call.
    @test touch_hint(:en) == touch_hint("en-US") == "On a touch screen: tap to show, long-press to click."
    # `lang` is a keyword here as on every other function that writes words (snag
    # touch-hint-lang-ff95c67f); the positional form of 0.1.20 stays the same.
    @test touch_hint(; lang = :en) == touch_hint(; lang = "en-GB") == touch_hint(:en)
    @test touch_hint(; lang = :de) == touch_hint(; lang = "de-CH") == TOUCH_HINT
    @test_throws ArgumentError touch_hint(; lang = :fr)
    @test_throws MethodError touch_hint(:de; lang = :en)    # one language, not two
    @test RegionExplorer._compact_legend_labels(:en) == "isNumber(datum.value) && datum.label !== '' && " *
        "abs(datum.value) >= 9999.5 ? (abs(datum.value) >= 999950000000 ? format(datum.value / 1e12, ',.4~r') + 'T' : " *
        "abs(datum.value) >= 999950000 ? format(datum.value / 1e9, ',.4~r') + 'B' : " *
        "abs(datum.value) >= 999950 ? format(datum.value / 1e6, ',.4~r') + 'M' : " *
        "format(datum.value / 1e3, ',.4~r') + 'k') : datum.label"
    # A unit text is a string literal of the expression, whatever it holds.
    @test RegionExplorer._legend_unit_label(3, "{number}") == "format(datum.value / 1e3, ',.4~r')"
    @test RegionExplorer._legend_unit_label(3, "ca. {number} Tsd. (o'Brien \\)") ==
          "'ca. ' + format(datum.value / 1e3, ',.4~r') + ' Tsd. (o\\'Brien \\\\)'"
    vl = AlgebraOfVega.to_vegalite(choropleth(LANG_ROWS, LANG_GEO; color = :n => "Cs-137", lang = :en))
    pts = AlgebraOfVega.data((x = [1.0], y = [2.0])) * AlgebraOfVega.mapping(:x, :y) *
          AlgebraOfVega.visual(AlgebraOfVega.Makie.Scatter)
    @test vl["config"]["locale"] == AlgebraOfVega.to_vegalite(pts * AlgebraOfVega.locale_config(:en))["config"]["locale"]
    @test AlgebraOfVega.to_vegalite(pts * ENGLISH)["config"]["locale"] == vl["config"]["locale"]
    @test vl["config"]["locale"]["number"]["decimal"] == "." && vl["config"]["axisX"]["labelAngle"] == 0
    @test !haskey(vl["config"], "timeFormat")     # Vega's own US date formats
    @test vl["encoding"]["color"]["legend"]["labelExpr"] == RegionExplorer._compact_legend_labels(:en)
    rk = AlgebraOfVega.to_vegalite(ranking((name = ["A"], n = [1.5]); label = :name, value = :n,
                                           xlabel = "n", ylabel = "region", lang = :en))
    @test rk["config"]["locale"]["number"]["decimal"] == "."
    layout = html(explorer_layout(region_body(h.p("m"), h.p("v"); lang = :en); id = "r", lang = :en))
    @test occursin("<small>Show:</small>", layout)
    @test occursin(">Map only<", layout) && occursin(">Map and view<", layout) && occursin(">View only<", layout)
    divider = match(r"<div [^>]*role=\"separator\"[^>]*>", layout).match
    @test occursin("aria-label=\"Width of map and view\"", divider) && occursin("aria-valuetext=\"Map 42%\"", divider)
    # The script keeps the spoken value current by its number, in either language.
    @test occursin(".replace(/[0-9]+/, pct)", html(h.div(explorer_assets()...)))
    @test html(explorer_table(LANG_ROWS; columns = [Column("Region"; cell = r -> r.name)], key = r -> r.AGS,
                              id = "t", detail_url = r -> "/d", lang = :en)) ==
          html(explorer_table(LANG_ROWS; columns = [Column("Region"; cell = r -> r.name)], key = r -> r.AGS,
                              id = "t", detail_url = r -> "/d", texts = table_texts(:en)))
    @test risk_level(0.7; lang = :en) == "high" && risk_level(0.4; lang = :en) == "medium" &&
          risk_level(0.1; lang = :en) == "low"
    @test occursin(">medium (45%)<", html(risk_inline(0.45; lang = :en)))
    @test occursin("<small>75%</small>", html(risk_badge(0.75; lang = :en))) &&
          occursin(">high<", html(risk_badge(0.75; lang = :en)))
    @test occursin(">mittel (45 %)<", html(risk_inline(0.45)))
    @test occursin(">simulated data<", html(simulated_badge(; lang = :en)))
    @test occursin(">simulated data<", html(kpi_tile("Sites", "12"; simulated = true, lang = :en)))
    @test occursin(">eigene<", html(simulated_badge("eigene"; lang = :en)))
    en_page = html(explorer_page(h.p("x"); title = "T", lang = "en"))
    @test occursin("<html lang=\"en\"", en_page) && !occursin("Anfrage fehlgeschlagen", en_page)
    # A funnel's own words: its series, its limit lines with the level in English digits, the pooled line.
    fv = AlgebraOfVega.to_vegalite(funnel((u = ["A", "B"], e = [20.0, 140.0], r = [0.08, 0.035], s = [0.05, missing]);
                                          exposure = :e, rate = :r, estimate = :s, label = :u, xlabel = "x", ylabel = "y",
                                          lang = :en))
    names = Set(r["funnel_line"] for r in vcat(fv["data"]["values"], [l["data"]["values"] for l in fv["layer"]
                                                                       if haskey(l, "data")]...) if haskey(r, "funnel_line"))
    @test names == Set(["lower 95% limit", "upper 95% limit", "lower 99.8% limit", "upper 99.8% limit", "Overall"])
    @test fv["layer"][5]["encoding"]["color"]["scale"]["domain"] == ["observed", "estimate"]
    @test fv["layer"][1]["encoding"]["tooltip"][1]["title"] == "Line"
    @test fv["config"]["locale"]["number"]["decimal"] == "."

    # One setting for the whole page: the route's `__lang__`. Nothing in the
    # English answer is German; the same route without a declaration is German.
    route!(LangProbe())
    german = String(dispatch(:GET, "/").body)
    english = String(dispatch(:GET, "/en").body)
    for word in ("Anzeige:", "Nur Karte", "Karte und Ansicht", "Breite von Karte", "Karte 42 %", "Tsd.", "Mio.",
                 "Zoom zurücksetzen", "Auf dem Touchscreen", "Daten anzeigen", "simulierte Daten", "mittel (45 %)",
                 "Suche", "Gesamt", "-%-Grenze", "beobachtet", "Linie")
        @test (word, occursin(word, german)) == (word, true)
        @test (word, occursin(word, english)) == (word, false)
    end
    @test occursin("Map only", english) && occursin("Map 42%", english) && occursin("long-press to click", english)
    @test occursin("simulated data", english) && occursin("medium (45%)", english) && occursin("Overall", english)
    @test occursin(RegionExplorer._compact_legend_labels(:en), english)
    @test occursin("\"decimal\":\".\"", english) && !occursin("\"decimal\":\",\"", english)
    # A static bundle is written through the same dispatch, so it carries the same words.
    static = String(dispatch(:GET, "/en"; static = StaticExport(; runtime = :inline)).body)
    @test occursin("Map only", static) && occursin("long-press to click", static) && !occursin("Nur Karte", static)
end

include("changelog.jl")
