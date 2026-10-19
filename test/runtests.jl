using Test
using RegionExplorer
using HTMXObjects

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

@testset "Click-through script" begin
    js = click_through_script(Dict("karte" => "function(d){ return 'row-' + d.AGS; }");
                              open_fn = "sqkmOpenRow")
    @test occursin("sqkmOpenRow", js)
    @test occursin("'karte'", js)
    @test occursin("row-", js)
    @test occursin("addEventListener", js)
    # Resolved behaviour: no scrolling unless explicitly requested.
    @test !occursin("scrollIntoView", js)
    @test occursin("scrollIntoView",
                   click_through_script(Dict("k" => "function(d){ return 'r'; }"); scroll = true))
    fjs = filter_through_script(Dict("karte" => "function(d){ return {q: d.district, fokus: d.AGS}; }");
                                table = "#explorer", zoom_url = "/karte", zoom_target = "#map")
    @test occursin("htmxoTableSearch", fjs)
    @test occursin("fokus=", fjs)
    @test !occursin("scrollIntoView", fjs)
end

@testset "Level validation" begin
    parent = Level(; name = :kreis, rows = [(ags = "01001", n = 1)],
                   key = r -> r.ags, headers = ["Kreis"], master = r -> (h.td(r.ags),))
    child = Level(; name = :kita, rows = [(id = "K1", ags = "01001")],
                  key = r -> r.id, headers = ["Kreis"], master = r -> (h.td(r.id),))
    # Missing parent function must fail loudly, not silently flatten.
    @test_throws ArgumentError explorer_table([parent, child]; id = "t-missing-parent")
    @test_throws ArgumentError explorer_table([parent, parent, parent]; id = "t-three")
end

@testset "Explorer table renders hierarchy" begin
    parents = [(ags = "01001", district = "Flensburg"), (ags = "01004", district = "Neumünster")]
    kids = [(id = "K1", ags = "01004", name = "Kita A"), (id = "K2", ags = "01004", name = "Kita B"),
            (id = "K3", ags = "01001", name = "Kita C")]
    levels = [
        Level(; name = :kreis, rows = parents, key = r -> "kreis-" * r.ags,
              headers = ["Name"], master = r -> (h.td(r.district),),
              detail_url = r -> "/kreis/" * r.ags),
        Level(; name = :kita, rows = kids, key = r -> r.id,
              headers = ["Name"], master = r -> (h.td(r.name),),
              detail_url = r -> "/einrichtung/" * r.id, parent = r -> "kreis-" * r.ags),
    ]
    node = explorer_table(levels; id = "test-explorer", searchable = true)
    html = sprint(show, "text/html", node)
    @test occursin("test-explorer", html)
    @test occursin("Flensburg", html)
    @test occursin("Neumünster", html)
    @test occursin("Kita A", html)
    @test occursin("row-kreis-01004", html)
    @test occursin("row-K1", html)
end

@testset "Builders render" begin
    html = sprint(show, "text/html", glossary(["Rohquote" => "Beobachtete Quote."]; class = "g-test"))
    @test occursin("Rohquote", html) && occursin("g-test", html)
    badge = sprint(show, "text/html", simulated_badge())
    @test occursin("simulierte Daten", badge)
end
