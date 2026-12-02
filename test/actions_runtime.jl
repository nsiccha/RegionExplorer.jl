# Focused JavaScript event-contract check; needs Node, no browser or server.
# Run: julia --project=. test/actions_runtime.jl
using RegionExplorer
using AlgebraOfVega
using HTMXObjects

queries = ["", "Süd \"A\" \\ B", join(Char.(0:31)), "</ScRiPt><script>unexpected()</script>", "a\u2028b\u2029c", "🗺 & < >"]
ids = ["map", "__proto__", "constructor", "toString", "hasOwnProperty", queries[4], queries[5]]
routes = Dict(id => "function(d){ return {table: '#chosen', q: d.name}; }" for id in ids)
link(q) = sprint(show, MIME"text/html"(), zoom_link(
    (; key = "a", text = "A", url = "/region/a", page = "/?region=a", table = "#chosen", q); target = "#map"))
fixture = (; script = chart_click_script(routes), ids, queries, links = link.(queries),
             update = chart_click_script(Dict("map" => "function(d){ return {table: '#chosen', q: 'updated'}; }")))
mktemp() do path, io
    write(io, AlgebraOfVega.JSON.json(fixture))
    close(io)
    run(`node $(joinpath(@__DIR__, "actions_runtime.cjs")) $path`)
end
