# Count selector visits to distinguish one pass from a scan per feature,
# independently of compilation time or the speed of the test machine.
struct CountedSelectors <: AbstractVector{String}
    ids::Vector{String}
    visits::Base.RefValue{Int}
end
Base.size(s::CountedSelectors) = size(s.ids)
Base.getindex(s::CountedSelectors, i::Int) = (s.visits[] += 1; s.ids[i])

@testset "Region IDs, shapes and map labels" begin
    square(x) = [[[x, 50.0], [x+1, 50.0], [x+1, 51.0], [x, 51.0], [x, 50.0]]]
    feature(id, coords; name = string(id), type = "Polygon") = Dict{String,Any}(
        "type" => "Feature", "properties" => Dict{String,Any}("AGS" => id, "name" => name),
        "geometry" => Dict{String,Any}("type" => type, "coordinates" => coords))
    fc(fs) = Dict{String,Any}("type" => "FeatureCollection", "features" => fs)
    coords(f) = f["geometry"]["coordinates"]
    ids(geo) = [f["properties"]["AGS"] for f in geo["features"]]
    lower(rows, geo; kw...) = AlgebraOfVega.to_vegalite(choropleth(rows, geo; color = nothing, kw...))
    function message(f)
        try
            f()
            return ""
        catch err
            err isa ArgumentError || rethrow()
            return err.msg
        end
    end
    a, b = feature(1, square(10)), feature(2, square(11))
    rows = (; AGS = [1], name = ["One"])
    level = fc([a, b])
    original = deepcopy(level)

    @testset "No silent merges or ambiguous lookups" begin
        absent = feature(1, square(10))
        delete!(absent["properties"], "AGS")
        for bad in (absent, merge(a, Dict("properties" => nothing)),
                    feature("", square(10)), feature(" \t", square(10)))
            for dissolve in (false, true)
                msg = message(() -> merge_features_by_key([b, bad], "AGS"; dissolve))
                @test occursin("feature 2", msg) && occursin("AGS", msg)
            end
            @test_throws ArgumentError geo_subset([bad], ["unknown"])
        end
        for raw in (1, nothing, missing), rev in (false, true)
            parts = [feature(raw, square(10)), feature(string(raw), square(40))]
            rev && reverse!(parts)
            before = deepcopy(parts)
            for dissolve in (false, true)
                msg = message(() -> merge_features_by_key(parts, "AGS"; dissolve))
                @test occursin("AGS", msg) && occursin("feature $(raw === 1 || rev ? 2 : 1)", msg)
            end
            @test_throws ArgumentError geo_subset(fc(parts), [string(raw)])
            @test_throws ArgumentError frame_neighbours(parts, "1"; frame = level)
            @test_throws ArgumentError cell_box_table(parts; key = :AGS)
            @test_throws ArgumentError choropleth(rows, fc(parts); color = nothing)
            @test_throws ArgumentError choropleth(rows, level; color = nothing, labels = :name, label_at = parts)
            @test_throws ArgumentError choropleth(rows, level; color = nothing, context = (rows, level), outline = (rows, parts))
            @test isequal(parts, before)
        end
        for id in (nothing, missing, "", "  ")
            @test_throws ArgumentError frame_neighbours(level, id)
            @test_throws ArgumentError geo_subset(level, [id])
        end
        badrows = (; AGS = Any[1, "1"])
        badboxes = cell_boxes(merge(cell_box_table(level; key = :AGS), badrows))
        @test_throws ArgumentError choropleth(badrows, level; color = nothing)
        @test_throws ArgumentError choropleth(rows, level; color = nothing, context = (badrows, level))
        @test_throws ArgumentError choropleth(rows, badboxes; color = nothing)
        @test_throws ArgumentError choropleth(rows, level; color = nothing, context = (rows, level), outline = (rows, badboxes))
        @test_throws ArgumentError choropleth(rows, level; color = nothing, labels = :name,
                                              label_moved = Dict{Any,Any}(1 => (10, 50), "1" => (40, 50)))
    end

    @testset "Select all pieces in source order" begin
        pieces = [b, a, feature("01", square(30)), feature(1, square(12)), feature(" 1 ", square(40))]
        before = deepcopy(pieces)
        for geo in (pieces, fc(pieces)), keep in (["1", "2", "1"], Set(["2", "1"]), [1, 2], Set([1, 2]))
            @test geo_subset(geo, keep) == fc(pieces[[1, 2, 4]])
        end
        for geo in (pieces, fc(pieces)), keep in (String[], Set{String}(), ["absent"])
            @test geo_subset(geo, keep) == fc(Any[])
        end
        @test ids(geo_subset(pieces, ["01"])) == ["01"]
        @test ids(geo_subset(pieces, [" 1 "])) == [" 1 "]
        @test frame_neighbours(level, "1") == ["2"]
        @test geo_subset(level, frame_neighbours(level, 1)) == fc([b])
        for dissolve in (false, true)
            merged = merge_features_by_key(pieces, "AGS"; dissolve)
            @test ids(fc(merged)) == Any[2, 1, "01", " 1 "]
            @test geo_subset(merged, ["1"]) == geo_subset(fc(merged), Set([1])) == fc([merged[2]])
            @test length(coords(merged[2])) == 2
        end
        @test pieces == before
        for n in (64, 128)
            selectors = CountedSelectors(string.(1:n), Ref(0))
            @test length(geo_subset([feature(i, square(10)) for i in 1:n], selectors)["features"]) == n
            @test selectors.visits[] == n
        end
    end

    @testset "Union ignores empty polygons only" begin
        empty = feature(1, Any[]; name = "first")
        union_of(fs) = merge_features_by_key(fs, "AGS"; dissolve = true)
        expected = coords(only(union_of([a])))
        for parts in ([empty, a], [a, empty])
            before = deepcopy(parts)
            multi = feature(1, coords.(parts); type = "MultiPolygon")
            for fs in (parts, [multi])
                merged = only(union_of(fs))
                @test coords(merged) == expected
                @test merged["properties"] == first(fs)["properties"]
                @test coords(only(merge_features_by_key(fs, "AGS"))) == coords.(parts)
            end
            @test parts == before
        end
        all_empty = union_of([empty, b, feature(1, [Any[]]; type = "MultiPolygon")])
        @test ids(fc(all_empty)) == [1, 2]
        @test all_empty[1]["geometry"]["type"] == "MultiPolygon" && isempty(coords(all_empty[1]))
        @test all_empty[1]["properties"]["name"] == "first"
        @test_throws ArgumentError union_of([a, feature(1, [Any[]])])
    end

    @testset "A saved move requires a position" begin
        geo = fc([feature("01", square(10)), feature("02", Any[]), feature("03", square(12))])
        names = (; AGS = ["01", "02", "99", "03"], name = ["One", "Empty", "Absent", missing])
        moves = Dict(id => (10.3, 50.2) for id in ("01", "02", "99", "03", "other"))
        boxes = cell_boxes((; AGS = ["01", "02"], west = [10., NaN], east = [11., NaN],
                            south = [50., 50.], north = [51., 51.]))
        before = deepcopy((geo, names, moves))
        for at in (geo, boxes)
            for spec in (lower(names, at; labels = :name, label_moved = moves),
                         lower(rows, level; labels = (; rows = names, text = :name, at, moved = moves, interactive = true)))
                for layer in spec["layer"][end-1:end]
                    label = only(layer["data"]["values"])
                    @test label["AGS"] == "01" && label["label_text"] == "One"
                    @test (label["label_lon"], label["label_lat"]) == moves["01"]
                end
            end
        end
        free = (; AGS = ["99"], name = ["Independent"], lon = [10.7], lat = [50.8])
        for spec in (lower(free, geo; labels = :name, label_at = (:lon, :lat)),
                     lower(rows, level; labels = (; rows = free, text = :name, at = (:lon, :lat), interactive = true)))
            @test only(spec["layer"][end]["data"]["values"])["label_lon"] == 10.7
        end
        @test isequal((geo, names, moves), before)
    end

    @testset "Zoom after merging" begin
        merged = merge_features_by_key([a, b], "AGS"; dissolve = true)
        selected = geo_subset(merged, ["1"])
        context = ((; AGS = [2]), level)
        fit(spec) = coords(first(spec["layer"])["projection"]["fit"])
        for geo in (fc(merged), cell_boxes(cell_box_table(merged; key = :AGS)))
            @test fit(lower(rows, geo; context)) == coords(frame_box(merged))
            @test fit(lower(rows, geo; context, frame = selected)) == coords(frame_box(selected))
            @test fit(lower(rows, geo; context, outline = (rows, geo))) == coords(frame_box(selected))
            other = (; id = ["1"], name = ["One"])
            labels = (; rows = other, key = :id => :AGS, text = :name, at = geo, moved = Dict(1 => (10.2, 50.3)))
            @test only(lower(rows, geo; labels)["layer"][end]["data"]["values"])["label_lon"] == 10.2
        end
    end
    @test level == original
end
