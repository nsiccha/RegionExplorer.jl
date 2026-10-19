using Test
using RegionExplorer
using HTMXObjects
using AlgebraOfVega

@testset "German formatting" begin
    @test de_number(1234.56; digits = 1) == "1.234,6"
    @test de_number(1234.4; digits = 0) == "1.234"
    @test de_number(-1234.5; digits = 1) == "−1.234,5"
    @test de_number(missing) == "–"
    @test de_number(nothing) == "–"
    @test de_int(1859) == "1.859"
    @test de_percent(0.5476; digits = 1) == "54,8 %"
    @test de_percent(missing) == "–"
    @test de_signed_percent(0.05) == "+5 %"
    @test de_signed_percent(-0.05) == "−5 %"
    @test missingish(missing) && missingish(nothing) && missingish(NaN)
    @test !missingish(0.0)
end

@testset "URL helpers" begin
    @test url_base("") == ""
    @test url_base("/p/SQKM") == "/p/SQKM"
    @test url_base("p/SQKM/") == "/p/SQKM"
    @test assets_prefix("/") == "assets/vendor"
    @test assets_prefix("/kreis/01001") == "../assets/vendor"
    @test assets_prefix("/a/b/c") == "../../assets/vendor"
end

@testset "Risk helpers" begin
    @test risk_level(0.7) == "hoch"
    @test risk_level(0.4) == "mittel"
    @test risk_level(0.1) == "niedrig"
    @test risk_level(missing) === missing
    @test risk_level(0.7; labels = ("high", "mid", "low")) == "high"
end

html(x) = sprint(show, "text/html", x)

@testset "Chart clicks and zoom links" begin
    js = chart_click_script(Dict("karte" => "function(d){ return {zoom: 'kreis-' + d.AGS}; }",
                                 "punkte" => "function(d){ return {table: '#t', q: d.name, open: d.id}; }"))
    @test occursin("\"karte\"", js) && occursin("\"punkte\"", js)
    @test occursin("addEventListener", js) && occursin("htmxoTableSearch", js)
    @test occursin("window.regionExplorerAct", js)
    # Resolved behaviour: chart clicks never scroll or navigate away.
    @test !occursin("scrollIntoView", js) && !occursin("window.location", js)
    nav = html(zoom_links([(; key = "kreis-alle", text = "Alle", url = "/karte/alle", table = "#t", q = ""),
                           (; key = "kreis-01004", text = "Neumünster", url = "/karte/01004")];
                          target = "#map", label = "Karte zeigt:"))
    # Plain hx-get links: a record! static export rewrites them.
    @test occursin("hx-get=\"/karte/01004\"", nav) && occursin("hx-target=\"#map\"", nav)
    @test occursin("data-region-zoom=\"kreis-01004\"", nav)
    @test occursin("data-region-action", nav) && count("data-region-action", nav) == 1
end

@testset "Maps" begin
    sq(x0, y0) = [[[x0, y0], [x0 + 1, y0], [x0 + 1, y0 + 1], [x0, y0]]]
    feats = Any[Dict("properties" => Dict("AGS" => "01001"), "geometry" => Dict("type" => "Polygon", "coordinates" => sq(0, 0))),
                Dict("properties" => Dict("AGS" => "01001"), "geometry" => Dict("type" => "Polygon", "coordinates" => sq(2, 0))),
                Dict("properties" => Dict("AGS" => "01002"), "geometry" => Dict("type" => "MultiPolygon", "coordinates" => [sq(5, 5)]))]
    merged = merge_features_by_key(feats, "AGS")
    @test length(merged) == 2 && length(merged[1]["geometry"]["coordinates"]) == 2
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
    @test any(t -> get(t, "field", "") == "district", vl["encoding"]["tooltip"])
    # Captions write AoV's own words in German.
    cap = html(captioned(spec, "re-test"; title = "T", short = "S", long = (h.p("L"),)))
    @test occursin("Daten anzeigen", cap) && !occursin("Show data", cap)
end

@testset "Explorer table" begin
    rows = [(id = "K1", kreis = "Neumünster", name = "Kita A", n = 10),
            (id = "K2", kreis = "Neumünster", name = "Kita B", n = missing),
            (id = "K3", kreis = "Flensburg", name = "Kita C", n = 30)]
    total(g) = sum(skipmissing(r.n for r in g.members); init = 0)
    columns = [Column("Name"; cell = r -> r.name),
               Column("Kinder"; help = "Zahl der Kinder", cell = r -> de_int(r.n), value = r -> r.n,
                      group = g -> de_int(total(g)), group_value = total)]
    groupings = Pair{String,Any}["Kreis" => (r -> r.kreis), "Alle" => nothing]
    t = html(explorer_table(rows; columns, key = r -> r.id, id = "t-explorer",
                            detail_url = r -> "/kita/" * r.id, groupings, group_by = "Kreis"))
    @test occursin("t-explorer", t) && occursin("Kita A", t) && occursin("Kita C", t)
    @test occursin("data-htmxo-leaf=\"K1\"", t) && occursin("/kita/K1", t)
    @test occursin("Neumünster", t) && occursin("Flensburg", t)
    @test occursin("Zahl der Kinder", t)          # column help in the header
    @test occursin(">10<", t) && occursin(">30<", t)  # group sums
    @test occursin("data-sort-value=\"10.0\"", t)
    @test !occursin("No matching rows", t)        # German table texts
    # Nested levels name groups by their path; the callbacks get the level's own name.
    seen = String[]
    explorer_table(rows; columns, key = r -> r.id, id = "t-nested", groupings,
                   group_by = ["Kreis"], group_label = g -> (push!(seen, g.grouping * ":" * g.name); g.name))
    @test "Kreis:Neumünster" in seen
    flat = html(explorer_table(rows; columns, key = r -> r.id, id = "t-flat"))
    @test occursin("Kita B", flat) && occursin("–", flat)
end

@testset "Builders render" begin
    html = sprint(show, "text/html", glossary(["Rohquote" => "Beobachtete Quote."]; class = "g-test"))
    @test occursin("Rohquote", html) && occursin("g-test", html)
    badge = sprint(show, "text/html", simulated_badge())
    @test occursin("simulierte Daten", badge)
end
