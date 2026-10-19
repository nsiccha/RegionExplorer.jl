module RegionExplorer

# The reusable core of a "region map + drill-down table" dashboard: German
# formatting, captioned charts, choropleth maps that zoom in place, one
# regroupable master/detail table driven by column definitions, chart clicks
# that update the table instead of scrolling, and a Pico page shell. An app
# supplies data, columns and explanations.

using HTMXObjects
import AlgebraOfVega as AoV

export missingish, de_number, de_int, de_percent, de_signed_percent,
    url_base, assets_prefix, risk_level, risk_inline, risk_badge, numcell,
    simulated_badge, GERMAN, POINTER, captioned, merge_features_by_key,
    geo_subset, choropleth, Column, explorer_table, zoom_links,
    chart_click_script, glossary, kpi_tile, explorer_page

# --- Missing values ---------------------------------------------------------

missingish(x) = ismissing(x) || x === nothing || (x isa AbstractFloat && !isfinite(x))

# --- German number formatting ----------------------------------------------

function _group_thousands(s::AbstractString)
    neg = startswith(s, "-")
    digits = neg ? s[2:end] : s
    parts = String[]
    while length(digits) > 3
        pushfirst!(parts, digits[end-2:end])
        digits = digits[1:end-3]
    end
    pushfirst!(parts, digits)
    return (neg ? "−" : "") * join(parts, ".")
end

"German decimal: comma separator, thousands grouped with '.', true minus sign."
function de_number(x; digits = 1)
    missingish(x) && return "–"
    v = round(Float64(x); digits = digits)
    s = digits == 0 ? string(round(Int, v)) : string(v)
    if digits > 0
        ip, fp = occursin('.', s) ? split(s, '.') : (s, "")
        fp = rpad(fp, digits, '0')
        return _group_thousands(ip) * "," * fp
    end
    return _group_thousands(s)
end

de_int(x) = de_number(x; digits = 0)
de_percent(x; digits = 0) = missingish(x) ? "–" : de_number(100 * Float64(x); digits) * " %"
de_signed_percent(x; digits = 0) = missingish(x) ? "–" :
    (x > 0 ? "+" : "") * de_percent(x; digits)

# --- URL helpers (proxy-safe) -----------------------------------------------

"Forwarded mount prefix (e.g. \"/p/SQKM\") -> URL base without trailing slash; \"\" standalone."
url_base(pfx) = begin
    c = strip(pfx === nothing ? "" : string(pfx), '/')
    isempty(c) ? "" : "/" * c
end

"Page-relative vendor path: works behind a path-stripping proxy and in a static bundle."
function assets_prefix(target::AbstractString)
    path = first(split(target, '?'; limit = 2))
    depth = max(count(!isempty, split(path, '/')) - 1, 0)
    return "../"^depth * "assets/vendor"
end

# --- Risk helpers -------------------------------------------------------------

function risk_level(p; high = 0.6, mid = 0.3, labels = ("hoch", "mittel", "niedrig"))
    missingish(p) && return missing
    return p >= high ? labels[1] : p >= mid ? labels[2] : labels[3]
end

risk_inline(p; class = "region-explorer-risk", kwargs...) = missingish(p) ? h.span("–") :
    h.span(risk_level(p; kwargs...) * " (" * de_percent(p) * ")"; class,
           data_risk = risk_level(p; kwargs...))

risk_badge(p; class = "region-explorer-risk", kwargs...) = missingish(p) ? h.span("–") :
    h.span(risk_level(p; kwargs...), h.br(), h.small(de_percent(p)); class,
           data_risk = risk_level(p; kwargs...))

_splat(x) = x isa Tuple ? x : (x,)

"Table cell carrying its numeric sort value (empty when missing)."
numcell(text, value) = h.td(_splat(text)...; data_sort_value = missingish(value) ? "" : string(Float64(value)))

# --- Simulated-data labelling -------------------------------------------------

simulated_badge(label = "simulierte Daten"; class = "region-explorer-sim") =
    h.small(class = class)(label)

# --- Charts ---------------------------------------------------------------------

# Successive `config(config = …)` terms merge, so every chart ends in `* GERMAN`
# (German number format 1.234,5 and horizontal x labels) and clickable charts
# add `* POINTER`.
const GERMAN = AoV.config(config = Dict(
    "locale" => Dict("number" => Dict("decimal" => ",", "thousands" => ".", "grouping" => [3],
                                      "currency" => ["", " €"])),
    "axisX" => Dict("labelAngle" => 0)))
const POINTER = AoV.config(config = Dict("mark" => Dict("cursor" => "pointer")))

"Chart with title, one-line reading aid and an expandable explanation, captions in German."
captioned(spec, id; title, short, long, texts = AoV.plot_texts(:de)) =
    AoV.with_plot_caption(spec, HTMXObjects.CaptionSpec(; title, short, long = h.div(long...));
                          plot_id = id, texts)

# --- Maps -----------------------------------------------------------------------

"""
    merge_features_by_key(features, key) -> Vector

One MultiPolygon feature per `properties[key]`: boundary files (VG250) split
some regions into several features, while the map draws one geometry per
table row.
"""
function merge_features_by_key(features, key)
    props_by_key = Dict{String,Any}()
    coords_by_key = Dict{String,Vector{Any}}()
    order = String[]
    for f in features
        props = f["properties"]
        k = string(get(props, key, ""))
        isempty(k) && continue
        if !haskey(coords_by_key, k)
            props_by_key[k] = props
            coords_by_key[k] = Any[]
            push!(order, k)
        end
        geom = get(f, "geometry", nothing)
        geom === nothing && continue
        coords = get(geom, "coordinates", nothing)
        coords isa Vector || continue
        if geom["type"] == "Polygon"
            push!(coords_by_key[k], coords)
        elseif geom["type"] == "MultiPolygon"
            append!(coords_by_key[k], coords)
        end
    end
    merged = Any[]
    for k in order
        push!(merged, Dict{String,Any}(
            "type" => "Feature", "properties" => props_by_key[k],
            "geometry" => Dict{String,Any}("type" => "MultiPolygon",
                                           "coordinates" => coords_by_key[k])))
    end
    return merged
end

"The features whose `properties[key]` is in `keep`: the geometry of a zoomed map."
geo_subset(geo, keep; key = "AGS") = Dict{String,Any}("type" => "FeatureCollection",
    "features" => Any[f for f in geo["features"] if f["properties"][key] in keep])

"""
    choropleth(values, geo; key=:AGS, color, tooltip=[], height=440,
               color_scale=(; colormap=:blues), geoshape_kw=(;), stroke="white",
               strokeWidth=0.75)

Regions of `geo` (a GeoJSON FeatureCollection) coloured by a column of
`values`, joined on `key`. `color` is an AoV mapping pair such as
`:share => "Anteil (%)"`; `tooltip` lists Vega-Lite tooltip entries. The legend
sits below the map. Clickable (`POINTER`) with German numbers (`GERMAN`). To
zoom, pass `geo_subset(geo, keys)` and the matching rows.
"""
function choropleth(values, geo; key = :AGS, color, tooltip = Any[], height = 440,
                    color_scale = (; colormap = :blues), geoshape_kw = (;),
                    stroke = "white", strokeWidth = 0.75)
    return AoV.data(values) * AoV.mapping(key; color) * AoV.geoshape(geo; geoshape_kw...) *
           AoV.visual(; stroke, strokeWidth) *
           AoV.config(height = height, scales = AoV.scales(Color = color_scale),
                      config = Dict("legend" => Dict("orient" => "bottom", "titleLimit" => 0,
                                                     "gradientLength" => 260)),
                      encoding = Dict("tooltip" => tooltip)) * POINTER * GERMAN
end

"""
    zoom_links(entries; target, label, class="region-explorer-zoom")

In-place zoom controls for a map: one `hx-get` link per entry, swapping the
entry's `url` into `target`. Each entry is a named tuple
`(; key, text, url, table=nothing, q=nothing)`; with `table`, the link also
sets that table's search to `q` (`""` clears it). Links carry
`data-region-zoom=key`, so a chart click can trigger the same link
(`chart_click_script` action `zoom`). They are plain `hx-get` links, so a
`record!` static export rewrites them to the recorded fragments.
"""
function zoom_links(entries; target, label, class = "region-explorer-zoom")
    links = Any[]
    for (i, e) in enumerate(entries)
        i > 1 && push!(links, " · ")
        attrs = (; href = "#", hx_get = e.url, hx_target = target, hx_swap = "innerHTML",
                 data_region_zoom = e.key, onclick = "event.preventDefault()")
        if get(e, :table, nothing) !== nothing
            attrs = merge(attrs, (; data_region_action = "{\"table\":" * _js_string(e.table) *
                ",\"q\":" * _js_string(something(get(e, :q, nothing), "")) * "}"))
        end
        push!(links, h.a(e.text; attrs...))
    end
    return h.p(class = class)(h.small(label), " ", links...)
end

# Minimal JSON string literal for the data attribute above.
_js_string(s) = "\"" * replace(string(s), "\\" => "\\\\", "\"" => "\\\"") * "\""

# --- Chart clicks: update the table in place --------------------------------------

"""
    chart_click_script(routes; interval_ms=500) -> String

Wire AoV chart clicks to in-page actions; nothing scrolls. `routes` maps a
chart id to a JS function `function(d){ ... }` that receives the clicked datum
and returns an action object (or nothing):

- `zoom: key`: click the `zoom_links` link(s) with `data-region-zoom=key`
  (zoom the map; the link applies its own table search);
- `table: '#id', q: 'text'`: set that table's search (`htmxoTableSearch`);
- `open: key`: expand the master row of leaf `key` in place (lazy detail
  included), within `table` when given.

`window.regionExplorerAct(action)` runs the same actions from a link. The
script polls `window.AoV.views` to attach listeners (re-wiring views a zoom
replaced) until AoV has a documented click hook (AoV snag
`aov-mark-click-h-42ead2bc`).
"""
function chart_click_script(routes::AbstractDict; interval_ms = 500)
    entries = join(["    " * _js_string(k) * ": " * v for (k, v) in routes], ",\n")
    return """
(function(){
  var routes = {
$(entries)
  };
  function esc(s){ return (window.CSS && CSS.escape) ? CSS.escape(String(s)) : String(s); }
  function openRow(table, key){
    var sel = 'tr[data-htmxo-leaf="' + esc(key) + '"]';
    var r = (table && document.querySelector(table + ' ' + sel)) || document.querySelector(sel) ||
            document.getElementById('row-' + key);
    if(!r || r.getAttribute('aria-expanded') === 'true') return;
    var b = r.querySelector('button[aria-controls]'); (b || r).click();
  }
  function act(a){
    if(!a) return;
    if(a.zoom != null){
      document.querySelectorAll('[data-region-zoom="' + esc(a.zoom) + '"]').forEach(function(el){ el.click(); });
    }
    if(a.table && a.q != null && window.htmxoTableSearch) htmxoTableSearch(a.table, a.q);
    if(a.open != null) openRow(a.table, a.open);
  }
  window.regionExplorerAct = act;
  document.addEventListener('click', function(e){
    var el = e.target.closest && e.target.closest('[data-region-action]'); if(!el) return;
    var a = JSON.parse(el.getAttribute('data-region-action'));
    a.zoom = null; act(a);
  });
  function wire(){
    var views = window.AoV && window.AoV.views; if(!views) return;
    Object.keys(routes).forEach(function(id){
      var v = views[id]; if(!v || v.__regionExplorerWired) return;
      v.__regionExplorerWired = true;
      v.addEventListener('click', function(e, item){
        var d = item && item.datum; if(!d) return;
        act(routes[id](d));
      });
    });
  }
  setInterval(wire, $(interval_ms));
})();
"""
end

# --- The explorer table -------------------------------------------------------------

"""
    Column(label; cell, value=nothing, help=nothing, group=nothing, group_value=nothing)

One column of an `explorer_table`. `cell(row)` renders the row's content (a
string, a node or a tuple of them); `value(row)` is its numeric sort value
(`nothing` sorts by the text). `group(g)` renders the column in a group row
and `group_value(g)` its sort value, where `g = (; name, grouping, path,
members)`; without `group` the group cell shows "–". `help` explains the
column in its header (ⓘ).
"""
struct Column
    label::String
    cell::Function
    value::Union{Nothing,Function}
    help::Union{Nothing,String}
    group::Union{Nothing,Function}
    group_value::Union{Nothing,Function}
end

Column(label; cell, value = nothing, help = nothing, group = nothing, group_value = nothing) =
    Column(label, cell, value, help, group, group_value)

_header(c::Column) = c.help === nothing ? c.label : HTMXObjects.ColumnSpec(c.label; help = c.help)
_td(content, v) = v === nothing ? h.td(_splat(content)...) : numcell(content, v)
_cell(c::Column, r) = _td(c.cell(r), c.value === nothing ? nothing : c.value(r))
_group_cell(c::Column, g) = c.group === nothing ? h.td("–") :
    _td(c.group(g), c.group_value === nothing ? nothing : c.group_value(g))

# Group callbacks get the group's own name and the grouping it belongs to: a
# single `group_by` name keeps plain keys, a list names groups by their path.
function _group_info(k, members, group_by, groupings)
    if group_by isa AbstractVector
        path = HTMXObjects.group_path(k)
        return (; name = last(path), grouping = group_by[length(path)], path, members)
    end
    grouping = something(group_by, first(first(groupings)))
    return (; name = string(k), grouping, path = [string(k)], members)
end

"""
    explorer_table(rows; columns, key, id, detail_url=nothing, groupings=nothing,
                   group_by=nothing, group_by_url=nothing, group_label=g -> (h.strong(g.name),),
                   texts=table_texts(:de), kw...)

One sortable, searchable master/detail table over `rows`, its columns given
as `Column`s. With `groupings` (`name => row -> key` pairs, `nothing` for the
flat view) the rows regroup: group rows show `group_label(g)` in the first
column and each column's `group(g)`. Leaves open their detail in place from
`detail_url(row)`, the leaf label being the toggle. Other keywords forward to
`master_detail_table` (`initially_open`, `search_query`, …).
"""
function explorer_table(rows; columns::AbstractVector{Column}, key, id, detail_url = nothing,
                        groupings = nothing, group_by = nothing, group_by_url = nothing,
                        group_label = g -> (h.strong(g.name),),
                        texts = HTMXObjects.table_texts(:de), kw...)
    headers = Any[_header(c) for c in columns]
    master = r -> Tuple(_cell(c, r) for c in columns)
    grouped = groupings === nothing ? (;) : (; groupings, group_by, group_by_url,
        group_master = (k, ms) -> begin
            g = _group_info(k, ms, group_by, groupings)
            (h.td(_splat(group_label(g))...), (_group_cell(c, g) for c in columns[2:end])...)
        end)
    return HTMXObjects.master_detail_table(headers, rows; key, master, detail_url, id, texts,
        searchable = true, detail_toggle = :label, grouped..., kw...)
end

# --- Glossary / KPI builders ----------------------------------------------------

"Definition list from \"term\" => definition pairs (definition: string or nodes)."
function glossary(terms; class = "region-explorer-glossar")
    parts = Any[]
    for (t, d) in terms
        push!(parts, h.dt(h.strong(t)))
        push!(parts, d isa AbstractString ? h.dd(d) : h.dd(d...))
    end
    return h.dl(class = class)(parts...)
end

kpi_tile(label, value, context...; simulated = false, badge_label = "simulierte Daten",
         badge_class = "region-explorer-sim") =
    h.article(h.small(label, simulated ? simulated_badge(badge_label; class = badge_class) : ""),
              h.p(value), h.small(context...))

# --- Page shell -------------------------------------------------------------------

"""
    explorer_page(content; title, head_title=title, nav=[], base="", assets="assets/vendor", extra_head=[])

Pico page shell with deep-link-safe asset paths. `nav` is a vector of
`label => href` pairs rendered as header navigation; `extra_head` carries the
app's own head nodes (Vega head, table JS, styles, click script).
"""
function explorer_page(content; title, head_title = title, nav = Pair[], base = "",
                       assets = "assets/vendor", extra_head = Any[])
    brand = h.ul(h.li(h.a(h.strong(title); href = base * "/")))
    links = Any[h.li(h.a(label; href)) for (label, href) in nav]
    nav_node = isempty(links) ? h.nav(brand) : h.nav(brand, h.ul(links...))
    head = Any[h.title(head_title)]
    append!(head, extra_head)
    return HTMXObjects.htmx(h.header(class = "container")(nav_node),
                            h.main(class = "container")(content);
                            assets, pico_version = HTMXObjects._PICO_VERSION,
                            extra_head = head)
end

end # module RegionExplorer
