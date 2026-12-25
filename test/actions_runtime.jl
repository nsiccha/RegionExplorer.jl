# Focused JavaScript event-contract check; needs Node, no browser or server.
# Run: julia --project=. test/actions_runtime.jl
using RegionExplorer
using AlgebraOfVega
using HTMXObjects

include("action_fixtures.jl")

# The rows `explorer_table` writes, with the attributes a click finds them by.
attributes(tag) = Dict(m[1] => m[2] for m in eachmatch(r"([\w-]+)=\"([^\"]*)\"", tag))
function table_row(id; grouped)
    kwargs = grouped ? (; groupings = ["Group" => (r -> r.group)], group_by = "Group") : (;)
    table = html(explorer_table([(; id, name = "Site", group = "g")]; key = r -> r.id, id = "t",
                                columns = [Column("Name"; cell = r -> r.name)], detail_url = r -> "/d", kwargs...))
    return (; key = id, row = attributes(only(eachmatch(r"<tr[^>]*htmxoMdToggle[^>]*>", table)).match))
end
# An ungrouped row has only an id, in which HTMXObjects writes "Köln 1" as "K--ln--1".
rows = [table_row(id; grouped) for (id, grouped) in
        ("flat" => false, "Köln 1" => false, "grouped" => true, "Köln 2" => true)]

queries = action_queries()
ids = ["map", "__proto__", "constructor", "toString", "hasOwnProperty", filter(!isempty, queries)...]
routes = Dict(id => "function(d){ return {table: '#chosen', q: d.name}; }" for id in ids)
actions = [link_action(q; table = "#chosen") for q in queries]
fixture = (; script = chart_click_script(routes), ids, queries, actions, rows,
             update = chart_click_script(Dict("map" => "function(d){ return {table: '#chosen', q: 'updated'}; }")))
mktemp() do path, io
    write(io, AlgebraOfVega.JSON.json(fixture))
    close(io)
    run(`node $(joinpath(@__DIR__, "actions_runtime.cjs")) $path`)
end
