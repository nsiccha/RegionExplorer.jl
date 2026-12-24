# RegionExplorer loads GeometryOps for no app: one without a map never needs it, one
# with a map loads it itself. This suite has loaded it, so a fresh process answers.
@testset "GeometryOps is the app's to load" begin
    code = """
    using RegionExplorer
    message(f) = try f(); "no error" catch err; err isa ArgumentError || rethrow(); err.msg end
    square(id, x) = Dict("type" => "Feature", "properties" => Dict("AGS" => id), "geometry" => Dict("type" => "Polygon",
        "coordinates" => [[[x, 50.0], [x + 1, 50.0], [x + 1, 51.0], [x, 51.0], [x, 50.0]]]))
    level = Any[square("1", 10.0), square("1", 11.0), square("2", 12.0)]
    dissolved() = merge_features_by_key(level, "AGS"; dissolve = true)
    println(count(p -> p.name == "GeometryOps", keys(Base.loaded_modules)))
    println(de_number(1234.5))
    println(length(merge_features_by_key(level, "AGS")))
    println(message(dissolved))
    println(message(() -> frame_neighbours(level, "1")))
    import GeometryOps
    println([length(f["geometry"]["coordinates"]) for f in dissolved()])
    println(frame_neighbours(level, "1"))
    """
    out = readlines(`$(Base.julia_cmd()) --startup-file=no --project=$(Base.active_project()) -e $code`)
    @test length(out) == 7
    loaded, number, merged, dissolve_error, neighbours_error, dissolved, neighbours = out
    @test loaded == "0"
    @test number == "1.234,5" && merged == "2"     # what needs no geometry package works without it
    for (message, call) in ((dissolve_error, "merge_features_by_key(...; dissolve = true)"),
                            (neighbours_error, "frame_neighbours"))
        @test startswith(message, "$call needs the package GeometryOps")
        @test occursin("Project.toml", message) && occursin("`import GeometryOps`", message)
    end
    @test dissolved == "[1, 1]" && neighbours == "[\"2\"]"     # loading it is all an app has to do
end
