using Test
using RegionExplorer
using HTMXObjects
using AlgebraOfVega

@testset "German formatting" begin
    @test de_number(1234.56; digits = 1) == "1.234,6"
    @test de_number(1234.4; digits = 0) == "1.234"
    @test de_number(-1234.5; digits = 1) == "−1.234,5"
    # string(::Float64) switches to 1.0e6 notation from a million and below 1e-4
    @test de_number(15_548_280; digits = 1) == "15.548.280,0"
    @test de_number(2.3e9; digits = 1) == "2.300.000.000,0"
    @test de_number(-2.3e9; digits = 2) == "−2.300.000.000,00"
    @test de_number(999_999.95; digits = 1) == "1.000.000,0"
    @test de_number(1e-5; digits = 6) == "0,000010"
    @test de_number(-0.04; digits = 1) == "0,0"
    @test de_number(missing) == "–"
    @test de_number(nothing) == "–"
    @test de_int(1859) == "1.859"
    @test de_percent(0.5476; digits = 1) == "54,8 %"
    @test de_percent(missing) == "–"
    @test de_signed_percent(0.05) == "+5 %"
    @test de_signed_percent(-0.05) == "−5 %"
    @test missingish(missing) && missingish(nothing) && missingish(NaN)
    @test !missingish(0.0)
    # An optional text: the same dash as a missing number when there is none.
    @test de_text(missing) == de_text(nothing) == de_text(NaN) == de_number(missing) == "–"
    @test de_text("") == de_text("  \n\t") == "–"
    @test de_text("Universität Bonn") == "Universität Bonn"
    @test de_text(" Bonn ") == " Bonn "          # text is shown as given, not trimmed
    @test de_text(SubString("Bonn, Köln", 1, 4)) isa String
    @test de_text(SubString("Bonn, Köln", 1, 4)) == "Bonn"
    @test de_text(""; empty = "keine Angabe") == "keine Angabe"
    @test de_text(missing; empty = "") == ""
    @test de_text(join(String[], ", ")) == "–"  # an empty list joined
    # A number or a date is not text: string(1.5e6) would write "1.5e6".
    @test_throws ArgumentError de_text(1.5e6)
    @test_throws ArgumentError de_text(42)
    @test_throws ArgumentError de_text(:bonn)
end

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

@testset "Compact German numbers" begin
    # two significant digits, never cutting the unit's whole part; whole numbers below 10.000
    @test de_compact(76_200) == "76\u00a0Tsd."
    @test de_compact(263_456) == "263\u00a0Tsd."
    @test de_compact(12_345) == "12\u00a0Tsd."
    @test de_compact(1_682_946) == "1,7\u00a0Mio."
    @test de_compact(2.3e9) == "2,3\u00a0Mrd."
    @test de_compact(1.5e12) == "1,5\u00a0Bio."
    @test de_compact(999.7e9) == "1,0\u00a0Bio."
    @test de_compact(9_870) == "9.870"
    @test de_compact(5) == "5"
    @test de_compact(0) == "0"
    @test de_compact(-76_200) == "−76\u00a0Tsd."
    @test de_compact(missing) == "–"
    @test de_compact(NaN) == "–"
    # rounding that reaches the next unit, or the threshold, writes that unit
    @test de_compact(999_700) == "1,0\u00a0Mio."
    @test de_compact(999_400) == "999\u00a0Tsd."
    @test de_compact(9_999.6) == "10\u00a0Tsd."
    @test de_compact(1_682_946; sigdigits = 3) == "1,68\u00a0Mio."
    @test de_compact(1_500; from = 1_000) == "1,5\u00a0Tsd."
    @test de_compact(12_345; sigdigits = 9) == "12,345\u00a0Tsd."   # never finer than whole units
    @test_throws ArgumentError de_compact(76_200; sigdigits = 0)
    # The unit words, after a no-break space, and the threshold are HTMXObjects'
    # German table texts: where the rounding is the same, a table's compact
    # number and de_compact read alike.
    @test RegionExplorer._DE_TABLE_TEXTS.compact_from == table_texts(:de).compact_from == 10_000
    for x in (76_200, 263_456, 12_345, 1_682_946, 2.3e9, 2.3e12, -76_200, 999_700, 9_870)
        @test (x, de_compact(x)) == (x, format_number(x; compact = true, texts = table_texts(:de)))
    end
    # an uncertainty's decade sets the last digit
    @test de_compact(76_200; sd = 11_000) == "80\u00a0Tsd."
    @test de_compact(76_200; sd = 3_000) == "76\u00a0Tsd."
    @test de_compact(1_682_946; sd = 30_000) == "1,68\u00a0Mio."
    @test de_compact(9_000; sd = 11_000) == "10\u00a0Tsd."
    @test de_compact(76_200; sd = missing) == "76\u00a0Tsd."
    # intervals: the unit once, both bounds rounded at the same place, without an
    # sd at the decade of the sd a 95 % interval of that width has
    @test de_compact_interval(60_100, 103_000) == "60–100\u00a0Tsd."
    @test de_compact_interval(20_100, 36_700) == "20–37\u00a0Tsd."
    @test de_compact_interval(900_000, 1_200_000) == "0,90–1,20\u00a0Mio."
    @test de_compact_interval(9_000, 12_000) == "9,0–12,0\u00a0Tsd."
    @test de_compact_interval(850, 1_200) == "850–1.200"
    @test de_compact_interval(60_100, 103_000; sd = 11_000) == "60–100\u00a0Tsd."
    @test de_compact_interval(missing, 5) == "–"
    # a narrow interval keeps its width (snag writing-an-estim-a1af4244: was "1,4–1,4 Mio.")
    @test de_compact_interval(1_366_534, 1_428_887) == "1,37–1,43\u00a0Mio."
    @test de_compact_interval(1_366_534, 1_428_887; sd = 15_900) == "1,37–1,43\u00a0Mio."
    @test de_compact_interval(10_100, 10_400) == "10,10–10,40\u00a0Tsd."
    # two different bounds never read the same, even with an sd wider than the interval
    @test de_compact_interval(1_390_000, 1_410_000; sd = 100_000) == "1,39–1,41\u00a0Mio."
    @test de_compact_interval(10_100.2, 10_100.7) == "10,100–10,101\u00a0Tsd."   # never finer than whole units
    # zero width: an exact value, once and in full
    @test de_compact_interval(1_397_680, 1_397_680) == "1.397.680"
    # an estimate with its interval: one unit, one rounding place
    @test de_compact_estimate(1_397_680, 1_366_534, 1_428_887) == "1,40\u00a0Mio. (1,37–1,43\u00a0Mio.)"
    @test de_compact_estimate(1_397_680, 1_366_534, 1_428_887; sd = 15_900) == "1,40\u00a0Mio. (1,37–1,43\u00a0Mio.)"
    @test de_compact_estimate(990_000, 950_000, 1_030_000) == "0,99\u00a0Mio. (0,95–1,03\u00a0Mio.)"
    @test de_compact_estimate(76_200, 60_100, 103_000) == "80\u00a0Tsd. (60–100\u00a0Tsd.)"
    @test de_compact_estimate(22_300, 13_000, 34_000) == "22\u00a0Tsd. (13–34\u00a0Tsd.)"
    @test de_compact_estimate(490, 420, 610) == "490 (420–610)"
    @test de_compact_estimate(1_397_680, 1_397_680, 1_397_680) == "1.397.680"
    @test de_compact_estimate(76_200, missing, 103_000) == "76\u00a0Tsd."
    @test de_compact_estimate(missing, 60_100, 103_000) == "–"
    # As a table cell: the estimate over the interval, the same texts as
    # de_compact_estimate (snag writing-estimate-935fa952).
    cell = sprint(show, "text/html", estimate_lines(2_270_000, 2_180_000, 2_370_000))
    @test cell == "<span class=\"region-explorer-estimate\"><span>2,27\u00a0Mio.</span> <small>(2,18–2,37\u00a0Mio.)</small></span>"
    for (est, lo, hi) in ((1_397_680, 1_366_534, 1_428_887), (979_463, 979_125, 1_009_172), (8_957, 7_426, 10_681),
                          (76_200, 60_100, 103_000), (490, 420, 610), (-1_200, -2_500, 300))
        text = replace(sprint(show, "text/html", estimate_lines(est, lo, hi)), r"<[^>]*>" => "")
        @test text == de_compact_estimate(est, lo, hi)
    end
    @test sprint(show, "text/html", estimate_lines(1_397_680, 1_366_534, 1_428_887; sd = 1_000)) ==
          "<span class=\"region-explorer-estimate\"><span>1,398\u00a0Mio.</span> <small>(1,367–1,429\u00a0Mio.)</small></span>"
    # Without an interval the cell is the number alone.
    @test estimate_lines(1_397_680, 1_397_680, 1_397_680) == "1.397.680"
    @test estimate_lines(76_200, missing, 103_000) == "76\u00a0Tsd."
    @test estimate_lines(missing, 60_100, 103_000) == "–"
    # A negative bound makes the range a "bis" range, as HTMXObjects'
    # format_interval writes it: a dash after a minus sign reads as one more
    # minus ("−60–30 Tsd.").
    @test de_compact_interval(-61_000, 30_000) == "−60 bis 30\u00a0Tsd."
    @test de_compact_interval(-61_000, -25_000) == "−61 bis −25\u00a0Tsd."
    @test de_compact_estimate(-42_000, -61_000, -25_000) == "−42\u00a0Tsd. (−61 bis −25\u00a0Tsd.)"
    @test sprint(show, "text/html", estimate_lines(-42_000, -61_000, -25_000)) ==
          "<span class=\"region-explorer-estimate\"><span>−42\u00a0Tsd.</span> <small>(−61 bis −25\u00a0Tsd.)</small></span>"
end

@testset "URL helpers" begin
    @test url_base("") == ""
    @test url_base("/p/SQKM") == "/p/SQKM"
    @test url_base("p/SQKM/") == "/p/SQKM"
    @test assets_prefix("/") == "assets/vendor"
    @test assets_prefix("/kreis/01001") == "../assets/vendor"
    @test assets_prefix("/a/b/c") == "../../assets/vendor"
    @test assets_prefix("/daten/") == "../assets/vendor"
    @test assets_prefix("/"; base = "/p/SQKM") == "/p/SQKM/assets/vendor"
    @test assets_prefix("/region/01004?x=1"; base = "/p/SQKM") == "/p/SQKM/assets/vendor"
end

@testset "Risk helpers" begin
    @test risk_level(0.7) == "hoch"
    @test risk_level(0.4) == "mittel"
    @test risk_level(0.1) == "niedrig"
    @test risk_level(missing) === missing
    @test risk_level(0.7; labels = ("high", "mid", "low")) == "high"
end

include("actions.jl")
include("boundaries.jl")

@testset "Maps" begin
    sq(x0, y0) = [[[x0, y0], [x0 + 1, y0], [x0 + 1, y0 + 1], [x0, y0]]]
    feats = Any[Dict("properties" => Dict("AGS" => "01001"), "geometry" => Dict("type" => "Polygon", "coordinates" => sq(0, 0))),
                Dict("properties" => Dict("AGS" => "01001"), "geometry" => Dict("type" => "Polygon", "coordinates" => sq(2, 0))),
                Dict("properties" => Dict("AGS" => "01002"), "geometry" => Dict("type" => "MultiPolygon", "coordinates" => [sq(5, 5)]))]
    merged = merge_features_by_key(feats, "AGS")
    @test length(merged) == 2 && length(merged[1]["geometry"]["coordinates"]) == 2
    # dissolve = true: each key as the union of its parts, a coarser level built from a finer one.
    box(x0, y0, x1, y1) = [[[x0, y0], [x1, y0], [x1, y1], [x0, y1], [x0, y0]]]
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

@testset "A region among its neighbours" begin
    lowered(spec) = AlgebraOfVega.JSON.parse(AlgebraOfVega.JSON.json(AlgebraOfVega.to_vegalite(spec)))
    flat(c) = Float64[x for p in c for x in p]
    ring(x0, y0, x1, y1) = [[x0, y0], [x1, y0], [x1, y1], [x0, y1], [x0, y0]]
    sq(x0, y0, x1, y1) = Dict{String,Any}("type" => "Polygon", "coordinates" => [ring(x0, y0, x1, y1)])
    feat(k, g) = Dict{String,Any}("type" => "Feature", "properties" => Dict{String,Any}("AGS" => k), "geometry" => g)
    fc(fs...) = Dict{String,Any}("type" => "FeatureCollection", "features" => Any[fs...])
    units = fc(feat("a", sq(13.0, 52.0, 13.5, 52.5)), feat("b", sq(13.5, 52.0, 14.0, 52.5)))
    level = fc(feat("R", sq(13.0, 52.0, 14.0, 52.5)), feat("N", sq(14.0, 52.0, 15.0, 52.5)))
    region = geo_subset(level, Set(["R"]))
    vals = (AGS = ["a", "b"], share = [1.0, 2.0], name = ["Nord-Ost", "Süd"], key = ["k-a", "k-b"])
    color = :share => "Anteil"
    neighbours = (AGS = ["N"], name = ["Nachbar"])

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
    @test ls[1]["projection"]["type"] == "mercator" && flat(ls[1]["projection"]["fit"]["geometry"]["coordinates"]) ≈ flat(box)
    @test all(x -> get(x, "clip", false) === true, mk)
    # Names: dark type over a white halo, a double name broken at the hyphen, at the region's centroid.
    @test mk[4]["stroke"] == "#ffffff" && mk[5]["color"] == "#111111" && mk[5]["lineBreak"] == "\n"
    lab = Dict(r["AGS"] => r for r in ls[5]["data"]["values"])
    @test lab["a"]["label_text"] == "Nord-\nOst" && lab["a"]["key"] == "k-a"
    @test lab["a"]["label_lon"] ≈ 13.25 && lab["a"]["label_lat"] ≈ 52.25
    # Both name layers let hover, clicks and taps through to the region under the name
    # (snag odlplaus-draws-a-cbc8de43): AlgebraOfVega's `aov-passive` style, which its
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
    @test flat(own["layer"][1]["projection"]["fit"]["geometry"]["coordinates"]) ≈
          flat(frame_box(geo_subset(units, Set(["a"])))["geometry"]["coordinates"])
    auto = lowered(choropleth(vals, units; color, context = (neighbours, level)))
    @test flat(auto["layer"][1]["projection"]["fit"]["geometry"]["coordinates"]) ≈ flat(frame_box(units)["geometry"]["coordinates"])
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

@testset "Neighbours a framed map shows" begin
    ring(x0, y0, x1, y1) = [[x0, y0], [x1, y0], [x1, y1], [x0, y1], [x0, y0]]
    feat(k, g) = Dict{String,Any}("type" => "Feature", "properties" => Dict{String,Any}("AGS" => k), "geometry" => g)
    # Kreise of 1° longitude × 0.6° latitude (about square on the map at 52° N): R in the middle of a 7 × 7 grid.
    cell(i, j) = Dict{String,Any}("type" => "Polygon", "coordinates" => [ring(13.0 + i, 52.0 + 0.6j, 14.0 + i, 52.6 + 0.6j)])
    name(i, j) = (i, j) == (0, 0) ? "R" : "K$(i)_$(j)"
    level = Dict{String,Any}("type" => "FeatureCollection", "features" => Any[feat(name(i, j), cell(i, j)) for j in -3:3 for i in -3:3])
    ring1 = Set(name(i, j) for i in -1:1 for j in -1:1 if (i, j) != (0, 0))
    # The frame box (R plus 12 %) meets the eight Kreise around R; the map's usual widths add no further one.
    @test Set(frame_neighbours(level, "R")) == ring1 && !("R" in frame_neighbours(level, "R"))
    @test frame_neighbours(level, "R") == [f["properties"]["AGS"] for f in level["features"] if f["properties"]["AGS"] in ring1]
    # A map four times as wide as high also shows the next Kreise east and west, beside the box only.
    @test Set(frame_neighbours(level, "R"; aspect = (0.7, 4.0))) == union(ring1, Set(name(i, j) for i in (-2, 2) for j in -1:1))
    # Framed on another shape with the same bounds (the region's own units), the same Kreise.
    units = Dict{String,Any}("type" => "FeatureCollection", "features" => Any[feat("a", Dict{String,Any}("type" => "Polygon",
                "coordinates" => [ring(13.0, 52.0, 13.5, 52.6)])), feat("b", Dict{String,Any}("type" => "Polygon",
                "coordinates" => [ring(13.5, 52.0, 14.0, 52.6)]))])
    @test Set(frame_neighbours(level, "R"; frame = units)) == ring1
    # A region counts by its shape: an L around the far corner, whose bounding box covers the whole map, is not shown.
    ell = feat("L", Dict{String,Any}("type" => "Polygon", "coordinates" => [[[15.6, 50.0], [16.0, 50.0], [16.0, 54.6],
                [10.0, 54.6], [10.0, 54.2], [15.6, 54.2], [15.6, 50.0]]]))
    alone = Dict{String,Any}("type" => "FeatureCollection", "features" => Any[feat("R", cell(0, 0)), ell])
    @test frame_neighbours(alone, "R") == String[]
    @test_throws ArgumentError frame_neighbours(level, "nope")
    @test_throws ArgumentError frame_neighbours(level, "R"; aspect = (2.0, 1.0))
    @test TOUCH_HINT == "Auf dem Touchscreen: Tippen zeigt, langes Drücken klickt."
end

@testset "Geometry by address" begin
    lowered(spec) = AlgebraOfVega.JSON.parse(AlgebraOfVega.JSON.json(AlgebraOfVega.to_vegalite(spec)))
    flat(c) = Float64[x for p in c for x in p]
    ring(x0, y0, x1, y1) = [[x0, y0], [x1, y0], [x1, y1], [x0, y1], [x0, y0]]
    sq(x0, y0, x1, y1) = Dict{String,Any}("type" => "Polygon", "coordinates" => [ring(x0, y0, x1, y1)])
    feat(k, g) = Dict{String,Any}("type" => "Feature", "properties" => Dict{String,Any}("AGS" => k), "geometry" => g)
    fc(fs...) = Dict{String,Any}("type" => "FeatureCollection", "features" => Any[fs...])
    units = fc(feat("a", sq(13.0, 52.0, 13.5, 52.5)), feat("b", sq(13.5, 52.0, 14.0, 52.5)))
    level = fc(feat("R", sq(13.0, 52.0, 14.0, 52.5)), feat("N", sq(14.0, 52.0, 15.0, 52.5)))
    region = geo_subset(level, Set(["R"]))
    vals = (AGS = ["a", "b"], share = [1.0, 2.0], name = ["Nord-Ost", "Süd"], key = ["k-a", "k-b"])
    color = :share => "Anteil"
    neighbours = (AGS = ["N"], name = ["Nachbar"])
    U, L = "/geo/units.geojson", "/geo/level.geojson"
    # Where a geoshape layer's shapes come from: the lookup's data source.
    source(l) = only(t for t in l["transform"] if haskey(t, "lookup"))["from"]["data"]
    message(f) = try f(); "no error" catch e; e isa ArgumentError ? e.msg : "not an ArgumentError: $e" end

    # A region among its neighbours with every layer's geometry by address: the browser loads each file
    # once, and the spec carries only rows and the frame box the app passes.
    vl = lowered(choropleth(vals, U; color, context = (; rows = neighbours, geo = L),
                            outline = (; rows = (; AGS = ["R"]), geo = L), frame = region))
    ls = vl["layer"]
    @test [l["mark"]["type"] for l in ls] == ["geoshape", "geoshape", "geoshape"]
    @test [get(source(l), "url", nothing) for l in ls] == [L, U, L] && !any(l -> haskey(source(l), "values"), ls)
    @test ls[3]["mark"]["fill"] === nothing && ls[3]["mark"]["stroke"] == "#c0392b" && ls[3]["encoding"]["tooltip"] === nothing
    @test ls[3]["data"]["values"] == [Dict("AGS" => "R")]
    @test all(l -> flat(l["projection"]["fit"]["geometry"]["coordinates"]) ≈ flat(frame_box(region)["geometry"]["coordinates"]), ls)
    @test all(l -> l["mark"]["clip"] === true, ls)
    # A box the app computed itself frames exactly with `frame_margin = 0`.
    box = frame_box(region)
    own = lowered(choropleth(vals, U; color, context = (neighbours, L), frame = box, frame_margin = 0))
    @test flat(own["layer"][1]["projection"]["fit"]["geometry"]["coordinates"]) ≈ flat(box["geometry"]["coordinates"])

    # An outline from rows and parsed geometry: `frame = :auto` frames on the outlined regions alone.
    tab = lowered(choropleth(vals, units; color, context = (neighbours, level), outline = ((; AGS = ["R"]), level)))
    @test flat(tab["layer"][1]["projection"]["fit"]["geometry"]["coordinates"]) ≈ flat(frame_box(region)["geometry"]["coordinates"])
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
    @test occursin("frame", message(() -> choropleth(vals, U; color, context = (neighbours, L))))
    @test occursin("the outline", message(() -> choropleth(vals, U; color, context = (neighbours, L), outline = ((; AGS = ["R"]), L))))
    @test occursin("rows", message(() -> choropleth(vals, U; color, outline = L)))
    @test occursin("label_at", message(() -> choropleth(vals, U; color, labels = :name)))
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
    @test occursin("at", message(() -> choropleth(vals, U; color, labels = (; rows = other, text = :name))))
    @test occursin("label_at", message(() -> choropleth(vals, U; color, labels = (; rows = other, text = :name, at = (:lon, :lat)),
                                                        label_at = (:lon, :lat))))
    @test_throws ArgumentError choropleth(vals, U; color, labels = (; rows = other, text = :name, at = nothing))
    @test_throws ArgumentError choropleth(vals, U; color, labels = (; rows = other, text = :nope, at = (:lon, :lat)))
end

# Every choropleth pans and zooms (snag choropleth-map-p-14f9e933): AlgebraOfVega
# gives a map figure its gesture params and moves every layer's projection through
# their `extent`, unless the figure carries params of its own or a placed
# projection. So every form RegionExplorer builds must reach AoV without either.
@testset "Maps pan and zoom" begin
    lowered(spec) = AlgebraOfVega.JSON.parse(AlgebraOfVega.JSON.json(AlgebraOfVega.to_vegalite(spec)))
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
    sq(k, x, y; d = 1.0) = Dict("type" => "Feature", "properties" => Dict("AGS" => k),
        "geometry" => Dict("type" => "Polygon", "coordinates" => [[[x, y], [x + d, y], [x + d, y + d], [x, y + d], [x, y]]]))
    units = Dict("type" => "FeatureCollection", "features" => [sq("a", 9.0, 54.0), sq("b", 10.0, 54.0), sq("c", 9.0, 55.0)])
    level = Dict("type" => "FeatureCollection", "features" => [sq("L1", 9.0, 54.0; d = 2.0), sq("L2", 11.0, 54.0; d = 2.0)])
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
    lowered(spec) = AlgebraOfVega.JSON.parse(AlgebraOfVega.JSON.json(AlgebraOfVega.to_vegalite(spec)))
    flat(c) = Float64[x for p in c for x in p]
    message(f) = try f(); "no error" catch e; e isa ArgumentError ? e.msg : "not an ArgumentError: $e" end
    ring(x0, y0, x1, y1) = [[x0, y0], [x1, y0], [x1, y1], [x0, y1], [x0, y0]]
    poly(rings...) = Dict{String,Any}("type" => "Polygon", "coordinates" => Any[rings...])
    feat(k, g) = Dict{String,Any}("type" => "Feature", "properties" => Dict{String,Any}("gid" => k), "geometry" => g)
    fc(fs...) = Dict{String,Any}("type" => "FeatureCollection", "features" => Any[fs...])
    # Three 100 m cells near Kiel, one clockwise and one a MultiPolygon, coordinates rounded to 5 decimals.
    cells = fc(feat("a", poly(ring(10.0, 54.0, 10.00154, 54.0009))),
               feat("b", poly(reverse(ring(10.00154, 54.0, 10.00307, 54.0009)))),
               feat("c", Dict{String,Any}("type" => "MultiPolygon", "coordinates" => [[ring(10.0, 54.0009, 10.00153, 54.00180)]])),
               Dict{String,Any}("type" => "Feature", "properties" => Dict{String,Any}("gid" => "x"), "geometry" => nothing))

    # The box table: the key, then each cell's bounds; a feature without geometry has no box.
    t = cell_box_table(cells; key = :gid)
    @test keys(t) == (:gid, :west, :south, :east, :north)
    @test t.gid == ["a", "b", "c"] && eltype(t.gid) == String
    @test t.west == [10.0, 10.00154, 10.0] && t.east == [10.00154, 10.00307, 10.00153]
    @test t.south == [54.0, 54.0, 54.0009] && t.north == [54.0009, 54.0009, 54.0018]
    @test cell_box_table(cells["features"]; key = "gid") == t
    # A vertex rounded off its box by 1e-5 degrees (about 1 m) is still a box.
    nudged = fc(feat(7, poly([[10.0, 54.0], [10.00154, 54.00001], [10.00154, 54.0009], [10.00001, 54.0009], [10.0, 54.0]])))
    @test cell_box_table(nudged; key = :gid).gid == [7]
    # What is no box: a rotated square, a triangle on three corners, an L, no area, no key.
    rotated = fc(feat("r", poly([[10.0005, 54.0], [10.0015, 54.0003], [10.001, 54.0009], [10.0, 54.0006], [10.0005, 54.0]])))
    triangle = fc(feat("t", poly([[10.0, 54.0], [10.001, 54.0], [10.001, 54.001], [10.0, 54.0]])))
    ell = fc(feat("l", poly([[10.0, 54.0], [10.002, 54.0], [10.002, 54.001], [10.001, 54.001], [10.001, 54.002], [10.0, 54.002], [10.0, 54.0]])))
    flat_cell = fc(feat("f", poly(ring(10.0, 54.0, 10.001, 54.0))))
    @test occursin("\"r\" is not a longitude/latitude box", message(() -> cell_box_table(rotated; key = :gid)))
    @test occursin("its area is 50.0 %", message(() -> cell_box_table(triangle; key = :gid)))
    @test occursin("\"l\" is not a longitude/latitude box", message(() -> cell_box_table(ell; key = :gid)))
    @test occursin("no area", message(() -> cell_box_table(flat_cell; key = :gid)))
    @test occursin("no property \"AGS\"", message(() -> cell_box_table(cells; key = :AGS)))

    # `cell_boxes` takes a table, `by_url(table, url)` or an address, never GeoJSON.
    B = "/geo/boxen"
    @test occursin("cell_box_table", message(() -> cell_boxes(cells)))
    @test occursin("cell_box_table", message(() -> cell_boxes(cells["features"])))
    @test occursin("empty", message(() -> cell_boxes("")))
    @test occursin("Int64", message(() -> cell_boxes(3)))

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
    @test all(l -> flat(l["projection"]["fit"]["geometry"]["coordinates"]) ≈ flat(box["geometry"]["coordinates"]), vl["layer"])
    # A keyed outline of cells frames on the outlined cells alone, and is a rect without fill.
    out = lowered(choropleth(vals, cell_boxes(t); key = :gid, color, context = (; rows = (; gid = ["c"]), geo = cell_boxes(t)),
                             outline = (; rows = (; gid = ["b"]), geo = cell_boxes(t))))
    @test out["layer"][3]["mark"]["type"] == "rect" && out["layer"][3]["mark"]["fill"] === nothing
    @test haskey(source(out["layer"][3])["from"]["data"], "values")   # an inline table travels in the spec
    only_b = frame_box(Dict{String,Any}("type" => "MultiPoint", "coordinates" => [[10.00154, 54.0], [10.00307, 54.0009]]))
    @test flat(out["layer"][1]["projection"]["fit"]["geometry"]["coordinates"]) ≈ flat(only_b["geometry"]["coordinates"])
    # The context's join key may be spelled `data_column => box_column`.
    pair = lowered(choropleth(vals, cell_boxes(B); key = :gid, color, frame = nothing,
                              context = (; rows = (; zelle = ["c"]), geo = cell_boxes(B), key = :zelle => :gid)))
    @test source(pair["layer"][1])["lookup"] == "zelle" && source(pair["layer"][1])["from"]["key"] == "gid"
    # Names at the centres of their cells.
    named = lowered(choropleth(vals, cell_boxes(t); key = :gid, color, labels = :name))
    lab = Dict(r["gid"] => r for r in named["layer"][end]["data"]["values"])
    @test lab["a"]["label_lon"] ≈ 10.00077 && lab["a"]["label_lat"] ≈ 54.00045 && lab["b"]["label_lon"] ≈ 10.002305
    # Boxes given by address alone: what needs them in Julia says what to pass.
    @test occursin("by_url", message(() -> choropleth(vals, cell_boxes(B); key = :gid, color, context = ((; gid = ["c"]), cell_boxes(B)))))
    @test occursin("label_at", message(() -> choropleth(vals, cell_boxes(B); key = :gid, color, labels = :name)))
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
    @test occursin("data-sort-value=\"10.0\"", t)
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
    share = html(numcell("12,3 %", 0.123))
    @test occursin("data-sort-value=\"0.123\"", share) && occursin("data-htmxo-number=\"0.123\"", share)
    @test occursin("data-htmxo-number=\"1234\"", html(numcell("1.234", 1234)))
    @test occursin("data-htmxo-number=\"1\"", html(numcell("ja", true)))
    for v in (missing, nothing, NaN, Inf)
        c = html(numcell("–", v))
        @test occursin("data-sort-value=\"\"", c) && occursin("data-htmxo-number=\"\"", c)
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
    html = sprint(show, "text/html", glossary(["Rohquote" => "Beobachtete Quote."]; class = "g-test"))
    @test occursin("Rohquote", html) && occursin("g-test", html)
    badge = sprint(show, "text/html", simulated_badge())
    @test occursin("simulierte Daten", badge)
    # A row of tiles: the grid's class around the tiles, in order, each tile classed.
    row = sprint(show, "text/html", kpi_row(kpi_tile("Gemeinden", "10.786", "in 400 Kreisen"),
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
    css = sprint(show, "text/html", h.div(explorer_assets()...))
    @test occursin(".region-explorer-kpis{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(220px,100%),1fr))", css)
    @test occursin(".region-explorer-kpi>p{font-size:1.4rem", css)
    @test occursin(".region-explorer-sim{display:inline-block;", css) && occursin("border:1px solid #fab219", css)
    @test occursin(".region-explorer-risk::before{content:\"●\"", css)
    for level in ("high", "mid", "low")
        @test occursin(".region-explorer-risk[data-risk-level=\"$level\"]{--region-explorer-risk-color:", css)
    end
    # The level the dot's colour follows is the same word in every language, also
    # for custom thresholds and labels.
    for (p, level) in ((0.75, "high"), (0.45, "mid"), (0.1, "low")), lang in (:de, :en)
        @test occursin("data-risk-level=\"$level\"", sprint(show, "text/html", risk_badge(p; lang)))
        @test occursin("data-risk-level=\"$level\"", sprint(show, "text/html", risk_inline(p; lang)))
    end
    @test occursin("data-risk-level=\"high\"", sprint(show, "text/html",
        risk_badge(0.35; high = 0.3, mid = 0.1, labels = ("A", "B", "C"))))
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
    @test !occursin("Anfrage fehlgeschlagen", html(explorer_page(h.p("x"); title = "T", error_texts = nothing)))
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

@testset "Funnel plot" begin
    # Control limits: the two-sided normal quantile of the level (SQKM's hard-coded
    # 1.959964 and 3.090232), the Poisson lower limit at 0, binomial limits in [0, 1].
    lo, hi = funnel_limits(0.031, 300.0; level = 0.95)
    @test lo ≈ 0.031 - 1.959964 * sqrt(0.031 / 300) atol = 1e-8
    @test hi ≈ 0.031 + 1.959964 * sqrt(0.031 / 300) atol = 1e-8
    @test last(funnel_limits(0.031, 300.0; level = 0.998)) ≈ 0.031 + 3.090232 * sqrt(0.031 / 300) atol = 1e-8
    @test first(funnel_limits(0.031, 20.0; level = 0.998)) == 0.0
    blo, bhi = funnel_limits(0.12, 400; level = 0.95, model = :binomial)
    @test bhi - 0.12 ≈ 1.959964 * sqrt(0.12 * 0.88 / 400) atol = 1e-8
    @test 0.12 - blo ≈ 1.959964 * sqrt(0.12 * 0.88 / 400) atol = 1e-8
    @test funnel_limits(0.99, 10; level = 0.998, model = :binomial)[2] == 1.0
    @test_throws ArgumentError funnel_limits(0.03, 100; level = 95)
    @test_throws ArgumentError funnel_limits(0.03, 0)
    @test_throws ArgumentError funnel_limits(0.03, 100; model = :normal)
    @test_throws ArgumentError funnel_limits(1.2, 100; model = :binomial)

    units = (id = ["K1", "K2", "K3", "K4"], name = ["Kita A", "Kita B", "Kita C", "Kita D"],
             kinder = [20.0, 60.0, 140.0, missing], quote_ = [0.08, 0.02, 0.035, 0.03],
             schaetzung = [0.05, 0.025, missing, 0.03])
    kw = (exposure = :kinder, rate = :quote_, label = :name => "Einrichtung", per = 100, periods = 8,
          xlabel = "Kinder", ylabel = "Beschwerden je 100 Kinder und Quartal")
    vl = AlgebraOfVega.to_vegalite(funnel(units; kw..., estimate = :schaetzung, pooled = 0.031,
                                          series = ("Rohquote", "Bayes-Schätzung")))
    # The first layer's rows sit on the spec, every other layer's on the layer.
    allrows(v) = vcat(v["data"]["values"], [l["data"]["values"] for l in v["layer"] if haskey(l, "data")]...)
    rows = allrows(vl)
    line(name) = sort([(r["funnel_x"], r["funnel_y"]) for r in rows if get(r, "funnel_line", nothing) == name])
    # One curve per level and side over the drawn units' exposures, limits of
    # `periods * x` exposure, shown per 100; the pooled rate as a flat line.
    upper = line("99,8-%-Grenze oben")
    @test length(upper) == 100 && first(upper)[1] ≈ 0.9 * 20 && last(upper)[1] ≈ 1.05 * 140
    @test all(y ≈ 100 * last(funnel_limits(0.031, 8x; level = 0.998)) for (x, y) in upper)
    @test all(y ≈ 100 * first(funnel_limits(0.031, 8x; level = 0.95)) for (x, y) in line("95-%-Grenze unten"))
    @test all(y ≈ 3.1 for (_, y) in line("Gesamt"))
    # Dashed inner limit, dotted outer one, solid pooled line; then bars, open dots, filled dots.
    marks = [l["mark"] for l in vl["layer"]]
    @test [m["type"] for m in marks] == ["line", "line", "line", "errorbar", "point", "point"]
    @test marks[1]["strokeDash"] == [2, 4] && marks[2]["strokeDash"] == [6, 6] && !haskey(marks[3], "strokeDash")
    @test marks[5]["filled"] == false && marks[6]["filled"] == true
    # The unit without an exposure is not drawn; the one without an estimate keeps its observed dot.
    dots(series) = sort([(r["name"], r["funnel_y"]) for r in rows if get(r, "funnel_series", nothing) == series &&
                                                                       !haskey(r, "funnel_lo")])
    @test first.(dots("Rohquote")) == ["Kita A", "Kita B", "Kita C"] && last.(dots("Rohquote")) ≈ [8.0, 2.0, 3.5]
    @test first.(dots("Bayes-Schätzung")) == ["Kita A", "Kita B"] && last.(dots("Bayes-Schätzung")) ≈ [5.0, 2.5]
    # Every column of the unit stays on its dot (a click gets the unit's row).
    @test all(haskey(r, "id") for r in rows if haskey(r, "funnel_series"))
    color = vl["layer"][5]["encoding"]["color"]
    @test color["scale"]["domain"] == ["Rohquote", "Bayes-Schätzung"] && color["title"] == ""
    tip = vl["layer"][6]["encoding"]["tooltip"]
    @test [t["title"] for t in tip] == ["Einrichtung", "Kinder", "Rohquote", "Bayes-Schätzung"]
    @test tip[3]["format"] == ",.1f"
    @test vl["config"]["mark"]["cursor"] == "pointer" && haskey(vl["config"], "locale")

    # Without an estimate: one filled dot per unit, no legend; the pooled rate
    # defaults to the exposure-weighted mean; the levels and the model are the caller's.
    plain = AlgebraOfVega.to_vegalite(funnel(units; kw..., limits = (0.9,), model = :binomial))
    @test [l["mark"]["type"] for l in plain["layer"]] == ["line", "line", "point"]
    @test !haskey(plain["layer"][3]["encoding"], "color")
    pooled = (0.08 * 20 + 0.02 * 60 + 0.035 * 140) / 220
    @test all(r["funnel_y"] ≈ 100 * pooled for r in allrows(plain) if get(r, "funnel_line", nothing) == "Gesamt")
    @test any(get(r, "funnel_line", nothing) == "90-%-Grenze oben" for r in allrows(plain))
    @test_throws ArgumentError funnel(merge(units, (kinder = [20.0, 0.0, 140.0, 10.0],)); kw...)
    @test_throws ArgumentError funnel(units; kw..., series = ("nur eine",))
end

# An explorer on an English page (Portfolio's caesium article, todo 0lq2ode): every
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
