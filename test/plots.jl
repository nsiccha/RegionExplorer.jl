@testset "Ranking Tables inputs" begin
    columns = (name = ["A", "B", "C", "D", "E", "F"],
               n = Union{Missing,Float64}[-2, 3, 3, missing, NaN, Inf])
    rows = Tables.rowtable(columns)
    options = (; label = :name, value = :n, xlabel = "Value", ylabel = "Region")
    lower(table) = AlgebraOfVega.to_vegalite(ranking(table; options...))
    expected_order = ["B", "C", "A", "D", "E", "F"]
    baseline = lower(columns)
    for table in (columns, rows)
        original = deepcopy(table)
        plain = lower(table)
        remote = lower(AlgebraOfVega.by_url(table, "/ranking.json?v=1"))
        @test plain["encoding"]["y"]["sort"] == expected_order
        @test plain["encoding"] == remote["encoding"] == baseline["encoding"]
        @test isequal(plain["data"], baseline["data"])
        @test remote["data"]["url"] == "/ranking.json?v=1"
        @test remote["data"]["format"]["type"] == "json"
        @test !haskey(remote["data"], "values")
        @test plain["height"] == remote["height"] == 22 * length(rows) + 40
        @test isequal(table, original)
    end
    for table in ((name = String[], n = Float64[]), NamedTuple{(:name, :n),Tuple{String,Float64}}[])
        empty = lower(table)
        @test isempty(empty["encoding"]["y"]["sort"])
        @test empty["height"] == 40
    end
end

@testset "Funnel plot" begin
    # Control limits: the two-sided normal quantile of the level (approximately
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
