@testset "A region among its neighbours" begin
    (; units, level, region, vals, color, neighbours) = region_fixture()

    # frame_box: the bounds widened by the same Mercator distance on every side
    box = frame_box(region; margin = 0.12)["geometry"]["coordinates"]
    merc(lat) = log(tan(π / 4 + deg2rad(lat) / 2))
    m = deg2rad(0.12 * 1.0)            # the longer side is the 1° width
    @test box[1][1] ≈ 13.0 - 0.12 && box[2][1] ≈ 14.0 + 0.12
    @test merc(52.0) - merc(box[1][2]) ≈ m && merc(box[2][2]) - merc(52.5) ≈ m
    @test_throws ArgumentError frame_box(fc())
    @test_throws ArgumentError frame_box(Dict("type" => "Point", "coordinates" => [13.0, 52.0]))

    vl = lowered(choropleth(vals, units; color, tooltip = Any[Dict("field" => "name")],
                            context = (; rows = neighbours, geo = level, tooltip = Any[Dict("field" => "name")]),
                            outline = region, labels = :name))
    ls = vl["layer"]
    mk = [l["mark"] for l in ls]
    # Bottom to top: the grey neighbours, the coloured regions, the outline, the names (halo, then type).
    @test [x["type"] for x in mk] == ["geoshape", "geoshape", "geoshape", "text", "text"]
    # The neighbours' grey is translucent, so it reads as background on the light and the dark page.
    @test mk[1]["fill"] == "rgba(128,128,128,0.3)" && !haskey(mk[2], "fill")
    @test any(t -> get(t, "field", "") == "name", ls[1]["encoding"]["tooltip"])
    # The outline is unfilled (fill: null), so it never catches the hover and clicks of the regions under it.
    @test haskey(mk[3], "fill") && mk[3]["fill"] === nothing && mk[3]["stroke"] == "#c0392b"
    @test ls[3]["encoding"]["tooltip"] === nothing
    # One projection, fitted to the outline's box, and every layer clipped at the map's edges.
    @test all(l -> l["projection"] == ls[1]["projection"], ls)
    @test ls[1]["projection"]["type"] == "mercator" && flat_coords(ls[1]["projection"]["fit"]["geometry"]["coordinates"]) ≈ flat_coords(box)
    @test all(x -> get(x, "clip", false) === true, mk)
    # Names: dark type over a white halo, a double name broken at the hyphen, at the region's centroid.
    @test mk[4]["stroke"] == "#ffffff" && mk[5]["color"] == "#111111" && mk[5]["lineBreak"] == "\n"
    lab = Dict(r["AGS"] => r for r in ls[5]["data"]["values"])
    @test lab["a"]["label_text"] == "Nord-\nOst" && lab["a"]["key"] == "k-a"
    @test lab["a"]["label_lon"] ≈ 13.25 && lab["a"]["label_lat"] ≈ 52.25
    # Both name layers let hover, clicks and taps through to the region under the name
    # AlgebraOfVega's `aov-passive` style, which its
    # runtime turns into Vega's `interactive: false`, and no tooltip of their own.
    # The regions under them keep theirs.
    passive(m) = (s = get(m, "style", nothing); s == "aov-passive" || (s isa AbstractVector && "aov-passive" in s))
    @test passive(mk[4]) && passive(mk[5])
    @test ls[4]["encoding"]["tooltip"] === nothing && ls[5]["encoding"]["tooltip"] === nothing
    @test !any(passive, mk[1:3])
    @test any(t -> get(t, "field", "") == "name", ls[2]["encoding"]["tooltip"])
    # On a framed map the browser fits each name to the map's edge, on the halo and the type alike:
    # moved inward until whole, or, past the limit, font size 0, which neither draws nor catches the mouse.
    for m in mk[4:5]
        @test occursin("scale('projection', [datum.label_lon, datum.label_lat])", m["fontSize"]["expr"])
        @test occursin("width", m["fontSize"]["expr"]) && occursin("height", m["fontSize"]["expr"])
        @test endswith(m["fontSize"]["expr"], "? 11 : 0")
        @test occursin("abs($(m["dx"]["expr"])) <= 24", m["fontSize"]["expr"])
        @test occursin("abs($(m["dy"]["expr"])) <= 24", m["fontSize"]["expr"])
        @test startswith(m["dx"]["expr"], "clamp(") && occursin("datum.label_hw", m["dx"]["expr"])
        @test startswith(m["dy"]["expr"], "clamp(") && occursin("height - datum.label_below", m["dy"]["expr"])
    end
    # A name's extent, halo included: a wider name is wider, and each further line reaches
    # further down, since Vega centres the first line on the point and sets the others below it.
    extent = RegionExplorer._label_extent
    @test extent("Kiel")[1] < extent("Nordfriesland")[1] && extent("Kiel")[2] == extent("Nordfriesland")[2] == 9.0
    @test extent("Nord-\nOst")[2] == 22.0 && extent("Nord-\nOst")[1] == extent("Nord-")[1]
    @test extent("Rhein-\nSieg-\nKreis")[2] == 35.0
    @test extent("Ä")[1] == extent("A")[1] > extent("a")[1] > extent("i")[1]
    @test lab["a"]["label_hw"] == extent("Nord-\nOst")[1] && lab["a"]["label_below"] == 22.0
    # Names at a moved point are fitted the same way, from that point.
    fitted = lowered(choropleth(vals, units; color, context = (neighbours, level), outline = region, labels = :name,
                                label_moved = Dict("a" => (13.1, 52.1))))["layer"]
    @test fitted[5]["data"]["values"][1]["label_lon"] == 13.1 && haskey(fitted[5]["mark"], "dx")
    # A map without a frame does not clip its names, so they stay where they are.
    plain = lowered(choropleth(vals, units; color, labels = :name))["layer"]
    @test plain[end]["mark"]["fontSize"] == 11 && !haskey(plain[end]["mark"], "dx") && !haskey(plain[end]["mark"], "clip")
    @test !haskey(plain[end]["data"]["values"][1], "label_hw")
    # A map with no coloured regions (decision 0h703pw): neutral, each region keeping its row and tooltip,
    # no colour channel and no legend of its own. Its marks take `color_scale`.
    states = (AGS = ["R", "N"], name = ["Rot", "Nord"])
    neutral = lowered(choropleth(states, level; color = nothing, tooltip = Any[Dict("field" => "name")]))
    nl = haskey(neutral, "layer") ? neutral["layer"][1] : neutral
    @test nl["mark"]["fill"] == "rgba(128,128,128,0.3)" && !haskey(nl["encoding"], "color") && !haskey(nl["encoding"], "stroke")
    @test nl["mark"]["stroke"] == "white"
    @test any(t -> get(t, "field", "") == "name", nl["encoding"]["tooltip"])
    @test Set(r["name"] for r in nl["data"]["values"]) == Set(["Rot", "Nord"])
    stations = AlgebraOfVega.data((lon = [13.5], lat = [52.2], v = [70.0])) * AlgebraOfVega.mapping(:lon, :lat; color = :v => "Messwert") *
               AlgebraOfVega.visual(AlgebraOfVega.Makie.Scatter)
    dotted = lowered(choropleth(states, level; color = nothing, marks = stations, frame = region, outline = region, outline_color = :ink,
                                color_scale = (; colormap = :viridis, colorrange = (50.0, 150.0))))["layer"]
    dots = only(filter(l -> l["mark"]["type"] == "point", dotted))
    @test dots["encoding"]["color"]["scale"]["scheme"] == "viridis" && dots["encoding"]["color"]["scale"]["domain"] == [50.0, 150.0]
    @test !haskey(dotted[1]["encoding"], "color") && !haskey(dotted[1]["encoding"], "stroke")
    @test all(l -> l["mark"]["clip"] === true, dotted)
    # Adjacent cells stroked in their own colour (decision 0h703pw, AoV snag geoshape-strokec-3ca728d0): the same
    # scale as the fill and no second legend, or the stroke paints another colour over every border. Since
    # AoV 0.2.99 the stroke carries the fill's own scale and legend, which Vega-Lite merges into one colour bar
    # (AoV snag vega6-continuous-b5f07f87); the hidden stroke legend and its domainMin/domainMax are gone.
    # The fill's legend adds the compact labels, which the one bar shows. The labels stay on the fill alone:
    # before 0.2.99 AoV gave a stroke on the fill's column its one-colour-bar workaround only when the stroke
    # had no legend of its own (AoV 738d210). From AoV 0.2.99 to 0.2.132 the stroke kept the fill's legend
    # without the labels (Vega-Lite 6.5 writes "10 Tsd." whichever of the two carries them); from 0.2.133 AoV
    # draws the bar once by giving such a stroke no legend (`legend: null`, AoV snag rendered-portfol-820ec3a2).
    scale = (; colormap = :viridis, colorrange = (0.0, 3.0))
    seamless = lowered(choropleth(vals, units; color, stroke = :fill, strokeWidth = 0.7, color_scale = scale,
                                  context = (neighbours, level), outline = region))["layer"]
    cellenc = seamless[2]["encoding"]
    @test cellenc["stroke"]["field"] == cellenc["color"]["field"] == "share"
    fillscale, strokescale = cellenc["color"]["scale"], cellenc["stroke"]["scale"]
    @test fillscale["scheme"] == strokescale["scheme"] == "viridis"
    @test fillscale["clamp"] === strokescale["clamp"] === true
    @test strokescale == fillscale && fillscale["domain"] == [0.0, 3.0]
    filllegend, strokelegend = cellenc["color"]["legend"], cellenc["stroke"]["legend"]
    @test filllegend["labelExpr"] == RegionExplorer._compact_legend_labels(:de)
    if pkgversion(AlgebraOfVega) >= v"0.2.133"
        @test strokelegend === nothing
    else
        @test Dict(strokelegend) == Dict(k => v for (k, v) in filllegend if k != "labelExpr")
    end
    @test !haskey(seamless[2]["mark"], "stroke") && seamless[2]["mark"]["strokeWidth"] == 0.7
    # A translucent neighbour stroked in its own colour would double at every border.
    @test seamless[1]["mark"]["fill"] == "rgba(128,128,128,0.3)" && seamless[1]["mark"]["strokeWidth"] == 0
    @test !haskey(seamless[1]["encoding"], "stroke")
    @test seamless[3]["mark"]["fill"] === nothing     # the outline still catches no click
    @test_throws ArgumentError choropleth(states, level; color = nothing, stroke = :fill)
    # A fixed stroke stays what it was, a theme colour included.
    plain = lowered(choropleth(vals, units; color))
    plainl = haskey(plain, "layer") ? plain["layer"][1] : plain
    @test plainl["mark"]["stroke"] == "white" && !haskey(plainl["encoding"], "stroke")
    nostroke = lowered(choropleth(vals, units; color, stroke = nothing, strokeWidth = 0))
    nosl = haskey(nostroke, "layer") ? nostroke["layer"][1] : nostroke
    @test !haskey(nosl["encoding"], "stroke") && get(nosl["mark"], "stroke", nothing) === nothing
    ink = lowered(choropleth(vals, units; color, stroke = :ink))
    inkl = haskey(ink, "layer") ? ink["layer"][1] : ink
    @test !haskey(inkl["encoding"], "stroke") && inkl["mark"]["style"] == "aov-ink-stroke"
    # Names moved off a neighbour's (decision 0h703pw): those at the given place, the others at their centroids,
    # one table for every level, so a key the rows do not hold is ignored.
    named = lowered(choropleth(vals, units; color, labels = (; rows = states, text = :name, at = level, key = :AGS,
                                                            moved = Dict("N" => (14.9, 52.4), "Z" => (1.0, 1.0)))))["layer"]
    placed = Dict(r["AGS"] => r for r in named[end]["data"]["values"])
    @test placed["N"]["label_lon"] == 14.9 && placed["N"]["label_lat"] == 52.4
    # Another level's names let the pointer through to the coloured units under them by default.
    @test passive(named[end]["mark"]) && passive(named[end-1]["mark"]) && named[end]["encoding"]["tooltip"] === nothing
    # `interactive = true` keeps them handles for their own rows: their tooltip, their row, no passive style.
    statetip = Any[Dict("field" => "name", "title" => "Bundesland")]
    handles = lowered(choropleth(vals, units; color, labels = (; rows = states, text = :name, at = level, key = :AGS,
                                                              interactive = true, tooltip = statetip)))["layer"]
    for l in handles[end-1:end]
        @test !passive(l["mark"]) && only(l["encoding"]["tooltip"])["title"] == "Bundesland"
    end
    @test Set(r["name"] for r in handles[end]["data"]["values"]) == Set(["Rot", "Nord"])
    # A handle without a tooltip still gives its row on a click.
    bare = lowered(choropleth(vals, units; color, labels = (; rows = states, text = :name, at = level, key = :AGS,
                                                           interactive = true)))["layer"]
    @test !passive(bare[end]["mark"])
    # A tooltip on names that let the pointer through would never show: refused, naming both ways out.
    tipmsg = try
        choropleth(vals, units; color, labels = (; rows = states, text = :name, at = level, key = :AGS, tooltip = statetip))
        ""
    catch e
        e isa ArgumentError ? e.msg : rethrow()
    end
    @test occursin("Drop `tooltip`", tipmsg) && occursin("interactive = true", tipmsg)
    # An empty tooltip (or none) is no tooltip.
    @test passive(lowered(choropleth(vals, units; color, labels = (; rows = states, text = :name, at = level, key = :AGS,
                                                                   tooltip = Any[], interactive = false)))["layer"][end]["mark"])
    @test_throws ArgumentError choropleth(vals, units; color, labels = (; rows = states, text = :name, at = level, interactive = "yes"))
    @test placed["R"]["label_lon"] ≈ 13.5 && placed["R"]["label_lat"] ≈ 52.25
    @test sort(collect(keys(placed))) == ["N", "R"]
    onmap = lowered(choropleth(vals, units; color, labels = :name, label_moved = Dict("a" => (13.1, 52.1))))["layer"]
    placed2 = Dict(r["AGS"] => r for r in onmap[end]["data"]["values"])
    @test placed2["a"]["label_lon"] == 13.1 && placed2["b"]["label_lon"] ≈ 13.75
    @test_throws ArgumentError choropleth(vals, units; color, label_moved = Dict("a" => (13.1, 52.1)),
                                          labels = (; rows = states, text = :name, at = level, key = :AGS))
    # A table with no key column cannot say which name moves.
    @test_throws ArgumentError choropleth(vals, units; color, labels = (; rows = (name = ["Rot"], lon = [1.0], lat = [2.0]), text = :name,
                                                                        at = (:lon, :lat), key = :AGS, moved = Dict("R" => (3.0, 4.0))))
    # The app's marks are clipped at the map's edges too, each keeping its own plot type.
    pts = AlgebraOfVega.data((lon = [13.2, 15.5], lat = [52.2, 52.4])) * AlgebraOfVega.mapping(:lon, :lat)
    marks = pts * AlgebraOfVega.visual(AlgebraOfVega.Makie.Scatter; color = "red") +
            pts * AlgebraOfVega.visual(AlgebraOfVega.Makie.Lines)
    withmarks = lowered(choropleth(vals, units; color, context = (neighbours, level), outline = region, marks))["layer"]
    @test [l["mark"]["type"] for l in withmarks[end-1:end]] == ["point", "line"]
    @test withmarks[end-1]["mark"]["color"] == "red"
    @test all(l -> l["mark"]["clip"] === true, withmarks)
    # Marks may carry their own config (a per-layer tooltip): each is still clipped and keeps its tooltip.
    tip(title) = AlgebraOfVega.config(encoding = Dict(:tooltip => [Dict("field" => "name", "title" => title)]))
    ring_of(k, title, colour) = AlgebraOfVega.data((AGS = [k], name = [k])) * AlgebraOfVega.mapping(:AGS) *
        AlgebraOfVega.geoshape(level; projection = (; type = "mercator", fit = frame_box(region))) *
        AlgebraOfVega.visual(; fill = nothing, stroke = colour, strokeWidth = 2.2) * tip(title)
    tipped = ring_of("R", "Gebiet", "#8e44ad") + ring_of("N", "Nachbar", "#2c3e50") +
             AlgebraOfVega.data((lon = [13.2], lat = [52.2], name = ["P"])) * AlgebraOfVega.mapping(:lon, :lat) *
             AlgebraOfVega.visual(AlgebraOfVega.Makie.Scatter) * tip("Messstelle")
    tipped_layers = lowered(choropleth(vals, units; color, context = (neighbours, level), outline = region, marks = tipped))["layer"]
    @test all(l -> l["mark"]["clip"] === true, tipped_layers)
    @test [l["encoding"]["tooltip"][1]["title"] for l in tipped_layers[end-2:end]] == ["Gebiet", "Nachbar", "Messstelle"]
    @test [l["mark"]["stroke"] for l in tipped_layers[end-2:end-1]] == ["#8e44ad", "#2c3e50"]

    # Without neighbours an outline marks the region on the full map: nothing is fitted or clipped.
    full = lowered(choropleth(vals, units; color, outline = geo_subset(units, Set(["a"])), marks))
    @test full["layer"][2]["mark"]["fill"] === nothing
    @test all(l -> !haskey(get(l, "projection", Dict()), "fit") && !(l["mark"] isa AbstractDict && haskey(l["mark"], "clip")), full["layer"])
    # frame = nothing keeps the neighbours and fits everything; a GeoJSON frame frames on it;
    # neighbours without an outline frame the coloured regions.
    nofit = lowered(choropleth(vals, units; color, context = (neighbours, level), outline = region, frame = nothing))
    @test all(l -> !haskey(l["projection"], "fit"), nofit["layer"])
    own = lowered(choropleth(vals, units; color, context = (neighbours, level), frame = geo_subset(units, Set(["a"]))))
    @test flat_coords(own["layer"][1]["projection"]["fit"]["geometry"]["coordinates"]) ≈
          flat_coords(frame_box(geo_subset(units, Set(["a"])))["geometry"]["coordinates"])
    auto = lowered(choropleth(vals, units; color, context = (neighbours, level)))
    @test flat_coords(auto["layer"][1]["projection"]["fit"]["geometry"]["coordinates"]) ≈ flat_coords(frame_box(units)["geometry"]["coordinates"])
    # A projection the app sets keeps its settings and gains the fit.
    albers = lowered(choropleth(vals, units; color, context = (neighbours, level), geoshape_kw = (; projection = (; type = "albers", rotate = [0, 0]))))
    @test all(l -> l["projection"]["type"] == "albers" && l["projection"]["rotate"] == [0, 0] && haskey(l["projection"], "fit"), albers["layer"])

    # A name sits at the centroid of its region's largest polygon, holes left out, or at the app's coordinates.
    holed = Dict{String,Any}("type" => "MultiPolygon",
                             "coordinates" => [[ring(10.0, 10.0, 11.0, 11.0)], [ring(0.0, 0.0, 4.0, 4.0), reverse(ring(0.0, 0.0, 2.0, 4.0))]])
    hl = lowered(choropleth((AGS = ["c"], share = [1.0], name = ["C"]), fc(feat("c", holed)); color, labels = :name))
    @test hl["layer"][end]["data"]["values"][1]["label_lon"] ≈ 3.0 && hl["layer"][end]["data"]["values"][1]["label_lat"] ≈ 2.0
    at = lowered(choropleth((AGS = ["a"], share = [1.0], name = ["A"], lon = [13.1], lat = [52.4]), units;
                            color, labels = :name, label_at = (:lon, :lat)))
    @test at["layer"][end]["data"]["values"][1]["label_lon"] == 13.1 && at["layer"][end]["data"]["values"][1]["label_lat"] == 52.4

    # outline_color = :ink: the page's text colour in light and dark mode (AoV's aov-ink style), painted
    # on the stroke of an unfilled shape that still lets clicks through (fill: null).
    inked = lowered(choropleth(vals, units; color, context = (neighbours, level), outline = region, outline_color = :ink))
    om = inked["layer"][3]["mark"]
    @test om["fill"] === nothing && om["filled"] === false && om["style"] == "aov-ink" && !haskey(om, "stroke")
    @test om["strokeWidth"] == 2.5 && om["clip"] === true && inked["config"]["style"]["aov-ink"]["color"] == "#333"
    @test lowered(choropleth(vals, units; color, outline = region, outline_color = :purple))["layer"][2]["mark"]["stroke"] == "purple"

    @test_throws ArgumentError choropleth(vals, units; color, frame = "R")
    @test_throws ArgumentError choropleth(vals, units; color, context = (; rows = neighbours, geo = level, colour = "grey"))
    @test_throws ArgumentError choropleth(vals, units; color, context = (; rows = neighbours))
    @test_throws ArgumentError choropleth(vals, units; color, labels = :nope)
end

@testset "Geometry by address" begin
    (; units, level, region, vals, color, neighbours) = region_fixture()
    U, L = "/geo/units.geojson", "/geo/level.geojson"
    # Where a geoshape layer's shapes come from: the lookup's data source.
    source(l) = only(t for t in l["transform"] if haskey(t, "lookup"))["from"]["data"]

    # A region among its neighbours with every layer's geometry by address: the browser loads each file
    # once, and the spec carries only rows and the frame box the app passes.
    vl = lowered(choropleth(vals, U; color, context = (; rows = neighbours, geo = L),
                            outline = (; rows = (; AGS = ["R"]), geo = L), frame = region))
    ls = vl["layer"]
    @test [l["mark"]["type"] for l in ls] == ["geoshape", "geoshape", "geoshape"]
    @test [get(source(l), "url", nothing) for l in ls] == [L, U, L] && !any(l -> haskey(source(l), "values"), ls)
    @test ls[3]["mark"]["fill"] === nothing && ls[3]["mark"]["stroke"] == "#c0392b" && ls[3]["encoding"]["tooltip"] === nothing
    @test ls[3]["data"]["values"] == [Dict("AGS" => "R")]
    @test all(l -> flat_coords(l["projection"]["fit"]["geometry"]["coordinates"]) ≈ flat_coords(frame_box(region)["geometry"]["coordinates"]), ls)
    @test all(l -> l["mark"]["clip"] === true, ls)
    # A box the app computed itself frames exactly with `frame_margin = 0`.
    box = frame_box(region)
    own = lowered(choropleth(vals, U; color, context = (neighbours, L), frame = box, frame_margin = 0))
    @test flat_coords(own["layer"][1]["projection"]["fit"]["geometry"]["coordinates"]) ≈ flat_coords(box["geometry"]["coordinates"])

    # An outline from rows and parsed geometry: `frame = :auto` frames on the outlined regions alone.
    tab = lowered(choropleth(vals, units; color, context = (neighbours, level), outline = ((; AGS = ["R"]), level)))
    @test flat_coords(tab["layer"][1]["projection"]["fit"]["geometry"]["coordinates"]) ≈ flat_coords(frame_box(region)["geometry"]["coordinates"])
    @test tab["layer"][3]["mark"]["fill"] === nothing
    # Borders of many regions over finer units on the full map (no neighbours, so nothing is framed).
    borders = lowered(choropleth(vals, U; color, outline = (; rows = (; AGS = ["R", "N"]), geo = L),
                                 outline_color = "#ffffff", outline_width = 1.6))
    @test borders["layer"][2]["mark"]["stroke"] == "#ffffff" && borders["layer"][2]["mark"]["strokeWidth"] == 1.6
    @test all(l -> !haskey(l["projection"], "fit"), borders["layer"])
    # The outline's join key may be spelled `data_column => geo_property`, like `context`'s.
    pair = lowered(choropleth(vals, U; color, outline = (; rows = (; region = ["R"]), geo = L, key = :region => :AGS)))
    @test only(t for t in pair["layer"][2]["transform"] if haskey(t, "lookup"))["from"]["key"] == "properties.AGS"

    # What needs coordinates on the server says what to pass when the geometry is an address.
    @test occursin("frame", argument_message(() -> choropleth(vals, U; color, context = (neighbours, L))))
    @test occursin("the outline", argument_message(() -> choropleth(vals, U; color, context = (neighbours, L), outline = ((; AGS = ["R"]), L))))
    @test occursin("rows", argument_message(() -> choropleth(vals, U; color, outline = L)))
    @test occursin("label_at", argument_message(() -> choropleth(vals, U; color, labels = :name)))
    @test_throws ArgumentError choropleth(vals, U; color, outline = (; rows = (; AGS = ["R"]), geo = L, colour = "red"))
    @test_throws ArgumentError choropleth(vals, U; color, outline = (; geo = L))

    # Names placed from parsed geometry while the map loads it by address: only the points enter the spec.
    named = lowered(choropleth(vals, U; color, labels = :name, label_at = units))
    lab = Dict(r["AGS"] => r for r in named["layer"][end]["data"]["values"])
    @test lab["a"]["label_lon"] ≈ 13.25 && lab["a"]["label_lat"] ≈ 52.25 && lab["a"]["key"] == "k-a"
    @test !occursin("coordinates", AlgebraOfVega.JSON.json(named))

    # Names of another level (the regions of `level` over the units), from a table of their own: each carries its own row.
    other = (AGS = ["R", "N"], name = ["Groß-Region", "Nachbar"], ziel = ["z-R", "z-N"], lon = [13.5, 14.5], lat = [52.3, 52.3])
    cols = lowered(choropleth(vals, U; color, labels = (; rows = other, text = :name, at = (:lon, :lat))))
    @test [l["mark"]["type"] for l in cols["layer"][end-1:end]] == ["text", "text"]
    nm = Dict(r["AGS"] => r for r in cols["layer"][end]["data"]["values"])
    @test nm["R"]["label_text"] == "Groß-\nRegion" && nm["R"]["ziel"] == "z-R" && nm["N"]["label_lon"] == 14.5
    geoat = lowered(choropleth(vals, U; color, labels = (; rows = other, text = :name, at = level)))
    gm = Dict(r["AGS"] => r for r in geoat["layer"][end]["data"]["values"])
    @test gm["R"]["label_lon"] ≈ 13.5 && gm["N"]["label_lon"] ≈ 14.5 && gm["R"]["label_lat"] ≈ 52.25
    @test occursin("at", argument_message(() -> choropleth(vals, U; color, labels = (; rows = other, text = :name))))
    @test occursin("label_at", argument_message(() -> choropleth(vals, U; color, labels = (; rows = other, text = :name, at = (:lon, :lat)),
                                                        label_at = (:lon, :lat))))
    @test_throws ArgumentError choropleth(vals, U; color, labels = (; rows = other, text = :name, at = nothing))
    @test_throws ArgumentError choropleth(vals, U; color, labels = (; rows = other, text = :nope, at = (:lon, :lat)))
end

@testset "Empty polygon labels" begin
    square = rectangle(10.0, 50.0, 11.0, 51.0)
    vals = (AGS = ["a", "b"], name = ["A", "B"], n = [1.0, 2.0])
    lower(geo) = AlgebraOfVega.to_vegalite(choropleth(vals, geo; color = :n, labels = :name))
    polygon_map = lower(fc(feat("a", square), feat("b", geometry("Polygon", Any[]))))
    # RFC 7946 §3.1 permits empty coordinates to represent a null geometry.
    # Match the existing empty-Polygon behavior throughout the public map path.
    for empty in (geometry("Polygon", Any[]), geometry("MultiPolygon", Any[]), geometry("MultiPolygon", [Any[]]))
        geo = fc(feat("a", square), feat("b", empty))
        original = deepcopy(geo)
        spec = lower(geo)
        @test all(isnan, RegionExplorer._label_point(empty))
        @test spec["layer"][end]["data"] == polygon_map["layer"][end]["data"]
        labels = spec["layer"][end]["data"]["values"]
        @test length(labels) == 1 && only(labels)["AGS"] == "a"
        @test only(labels)["label_lon"] ≈ 10.5
        @test only(labels)["label_lat"] ≈ 50.5
        @test geo == original
        # A map with only empty geometry still cannot choose an automatic frame.
        @test_throws ArgumentError frame_box(empty)
    end
    larger = rectangle(20.0, 50.0, 22.0, 52.0)
    multi = geometry("MultiPolygon", [square["coordinates"], larger["coordinates"]])
    point = RegionExplorer._label_point(multi)
    @test point[1] ≈ 21.0 && point[2] ≈ 51.0
end
