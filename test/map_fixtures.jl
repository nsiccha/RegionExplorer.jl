# Helpers shared by the map, grid and region tests. Each call creates fresh inputs.
lowered(spec) = AlgebraOfVega.JSON.parse(AlgebraOfVega.JSON.json(AlgebraOfVega.to_vegalite(spec)))
flat_coords(c) = Float64[x for p in c for x in p]
ring(x0, y0, x1, y1) = [[x0, y0], [x1, y0], [x1, y1], [x0, y1], [x0, y0]]
geometry(t, c) = Dict{String,Any}("type" => t, "coordinates" => c)
rectangle(x0, y0, x1, y1) = geometry("Polygon", [ring(x0, y0, x1, y1)])
function feat(k, g; key = "AGS", name = nothing)
    properties = Dict{String,Any}(key => k)
    name === nothing || (properties["name"] = name)
    return Dict{String,Any}("type" => "Feature", "properties" => properties, "geometry" => g)
end
fc(fs::AbstractVector) = Dict{String,Any}("type" => "FeatureCollection", "features" => fs)
fc(fs...) = fc(Any[fs...])

function region_fixture()
    units = fc(feat("a", rectangle(13.0, 52.0, 13.5, 52.5)), feat("b", rectangle(13.5, 52.0, 14.0, 52.5)))
    level = fc(feat("R", rectangle(13.0, 52.0, 14.0, 52.5)), feat("N", rectangle(14.0, 52.0, 15.0, 52.5)))
    region = geo_subset(level, Set(["R"]))
    vals = (AGS = ["a", "b"], share = [1.0, 2.0], name = ["Nord-Ost", "Süd"], key = ["k-a", "k-b"])
    color = :share => "Anteil"
    neighbours = (AGS = ["N"], name = ["Nachbar"])
    return (; units, level, region, vals, color, neighbours)
end

function argument_message(f)
    try
        f()
        return ""
    catch err
        err isa ArgumentError || rethrow()
        return err.msg
    end
end
