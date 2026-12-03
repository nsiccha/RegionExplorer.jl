using Test, RegionExplorer, AlgebraOfVega, Tables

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

@testset "Decimal scaling boundaries" begin
    # These scaled products are exactly representable in Float64. The helper
    # retains Float64 rounding, rather than promising arbitrary precision.
    for d in (18, 19, 20, 21)
        @test de_number(1.25; digits = d) == "1,25" * "0"^(d - 2)
        @test de_number(-1.25; digits = d) == "−1,25" * "0"^(d - 2)
    end
    @test de_number(1e-20; digits = 21) == "0," * "0"^19 * "10"
    @test de_number(0.0; digits = 38) == "0," * "0"^38
    @test de_number(1e-38; digits = 38) == "0," * "0"^37 * "1"
    @test de_number(1234.5; digits = -2) == "1.200"
    @test de_number(-0.04; digits = 1) == "0,0"
    # The existing formatter stores the scaled count in Int128. Neither its
    # scale nor that count may wrap; this does not add arbitrary precision.
    for d in (39, 64)
        @test_throws OverflowError de_number(1.25; digits = d)
        @test_throws OverflowError de_number(0.0; digits = d)
    end
    @test_throws InexactError de_number(1e39; digits = 0)
    @test_throws InexactError de_number(2.0; digits = 38)
    for value in (missing, nothing, NaN, Inf)
        @test de_number(value; digits = 64) == "–"
    end
end

@testset "Empty polygon labels" begin
    geometry(t, c) = Dict{String,Any}("type" => t, "coordinates" => c)
    feature(id, g) = Dict{String,Any}("type" => "Feature", "properties" => Dict("AGS" => id), "geometry" => g)
    collection(fs...) = Dict{String,Any}("type" => "FeatureCollection", "features" => Any[fs...])
    square = geometry("Polygon", [[[10.0, 50.0], [11.0, 50.0], [11.0, 51.0], [10.0, 51.0], [10.0, 50.0]]])
    vals = (AGS = ["a", "b"], name = ["A", "B"], n = [1.0, 2.0])
    lower(geo) = AlgebraOfVega.to_vegalite(choropleth(vals, geo; color = :n, labels = :name))
    polygon_map = lower(collection(feature("a", square), feature("b", geometry("Polygon", Any[]))))
    # RFC 7946 §3.1 permits empty coordinates to represent a null geometry.
    # Match the existing empty-Polygon behavior throughout the public map path.
    for empty in (geometry("Polygon", Any[]), geometry("MultiPolygon", Any[]), geometry("MultiPolygon", [Any[]]))
        geo = collection(feature("a", square), feature("b", empty))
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
    larger = geometry("Polygon", [[[20.0, 50.0], [22.0, 50.0], [22.0, 52.0], [20.0, 52.0], [20.0, 50.0]]])
    multi = geometry("MultiPolygon", [square["coordinates"], larger["coordinates"]])
    point = RegionExplorer._label_point(multi)
    @test point[1] ≈ 21.0 && point[2] ≈ 51.0
end
