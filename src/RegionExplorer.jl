module RegionExplorer

using HTMXObjects
using AlgebraOfVega

export Level, explorer_table, explorer_map, explained_chart, captioned,
    explorer_page, de_number, de_int, de_percent, de_signed_percent,
    missingish, simulated_badge, glossary, kpi_tile,
    click_through_script, filter_through_script, url_base, assets_prefix,
    vl_config, chart, risk_level, risk_badge, risk_inline, numcell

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

"Table cell carrying its numeric sort value (empty when missing)."
numcell(text, value) = h.td(text; data_sort_value = missingish(value) ? "" : string(Float64(value)))

# --- Simulated-data labelling -------------------------------------------------

simulated_badge(label = "simulierte Daten"; class = "region-explorer-sim") =
    h.small(class = class)(label)

# --- Vega-Lite base config (German numbers) -----------------------------------

const _VL_BASE = Dict(
    "locale" => Dict("number" => Dict("decimal" => ",", "thousands" => ".", "grouping" => [3],
                                      "currency" => ["", " €"])),
    "axisX" => Dict("labelAngle" => 0))

"A later config(config=…) term replaces an earlier one, so merge once via vl_config."
vl_config(extra::AbstractDict...) = merge(_VL_BASE, extra...)

chart(spec; kw...) = vdraw(spec; kw...)

# --- Captioned charts -----------------------------------------------------------

"Chart with title, one-line reading aid and an expandable explanation."
captioned(spec, id; title, short, long) =
    AlgebraOfVega.with_plot_caption(spec, HTMXObjects.CaptionSpec(; title, short, long = h.div(long...));
                                    plot_id = id)
explained_chart(spec; id, title, short, long) = captioned(spec, id; title, short, long)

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

# --- Click-through: chart marks open table rows --------------------------------

"""
    click_through_script(routes; open_fn="regionExplorerOpenRow", scroll=false, interval_ms=500)

One delegated script: each registered AoV view gets a click listener that
expands the target table row in place (lazy detail included). Nothing scrolls
unless `scroll=true`. `routes` maps a chart id to a JS function body
`function(d){ ... return rowId; }`. The poll re-wires views that a responsive
re-embed replaced. This wraps the current polling workaround; a native AoV
click hook is tracked as a snag.
"""
function click_through_script(routes::AbstractDict; open_fn = "regionExplorerOpenRow",
                              scroll = false, interval_ms = 500)
    entries = join(["    '" * k * "': " * v for (k, v) in routes], ",\n")
    scroll_js = scroll ? "    r.scrollIntoView({behavior: 'smooth', block: 'start'});\n" : ""
    return """
(function(){
  var routes = {
$(entries)
  };
  window.$(open_fn) = function(id){
    var r = document.getElementById(id); if(!r) return;
    if(r.getAttribute('aria-expanded') !== 'true'){
      var b = r.querySelector('button[aria-controls]'); (b || r).click();
    }
$(scroll_js)  };
  function wire(){
    var views = window.AoV && window.AoV.views; if(!views) return;
    Object.keys(routes).forEach(function(id){
      var v = views[id]; if(!v || v.__regionExplorerWired) return;
      v.__regionExplorerWired = true;
      v.addEventListener('click', function(e, item){
        var d = item && item.datum; if(!d) return;
        var row = routes[id](d); if(row) window.$(open_fn)(row);
      });
    });
  }
  setInterval(wire, $(interval_ms));
})();
"""
end

"""
    filter_through_script(routes; table, zoom_url=nothing, zoom_target=nothing, interval_ms=500)

Map/chart clicks that update the shown table rows instead of scrolling:
each route maps a chart id to `function(d){ return {q: 'search text', fokus: 'key'}; }`.
The click sets the table's search via `htmxoTableSearch` (ancestor text keeps
the whole Kreis subtree visible) and, when `zoom_url`/`zoom_target` are given,
re-renders the map zoomed to `fokus` through an in-place HTMX swap. No scrolling.
"""
function filter_through_script(routes::AbstractDict; table, zoom_url = nothing,
                               zoom_target = nothing, interval_ms = 500)
    entries = join(["    '" * k * "': " * v for (k, v) in routes], ",\n")
    zoom_js = (zoom_url === nothing || zoom_target === nothing) ? "" : """
      if(r.fokus && window.htmx){
        htmx.ajax('GET', '$(zoom_url)?fokus=' + encodeURIComponent(r.fokus),
                  {target: '$(zoom_target)', swap: 'innerHTML'});
      }
"""
    return """
(function(){
  var routes = {
$(entries)
  };
  function wire(){
    var views = window.AoV && window.AoV.views; if(!views) return;
    Object.keys(routes).forEach(function(id){
      var v = views[id]; if(!v || v.__regionExplorerWired) return;
      v.__regionExplorerWired = true;
      v.addEventListener('click', function(e, item){
        var d = item && item.datum; if(!d) return;
        var r = routes[id](d); if(!r) return;
        if(r.q && window.htmxoTableSearch) htmxoTableSearch('$(table)', r.q);
$(zoom_js)      });
    });
  }
  setInterval(wire, $(interval_ms));
})();
"""
end

# --- Levels and the explorer table ----------------------------------------------

"""
One level of a region hierarchy (e.g. `:kreis` parents, `:kita` children).
`key(row)` must be unique across the whole tree; `parent(childrow)` returns the
parent level's key. `headers`/`master` follow `master_detail_table`; `detail_url`
is a per-row URL (or `nothing`); `groupings` is forwarded for leaf levels.
"""
struct Level
    name::Symbol
    rows::Any
    key::Function
    headers::Any
    master::Function
    detail_url::Any
    detail::Any
    parent::Any
    groupings::Any
    initially_open::Any
end

function Level(; name::Symbol, rows, key, headers, master, detail_url = nothing,
               detail = nothing, parent = nothing, groupings = nothing,
               initially_open = nothing)
    return Level(name, rows, key, headers, master, detail_url, detail, parent,
                 groupings, initially_open)
end

"""
    explorer_table(levels; id="explorer", texts=table_texts(:de), kw...)

One hierarchical `master_detail_table` over one or two `Level`s. With two
levels the second level's rows become the first level's children; the child
level's `headers`/`master` render the child rows (shared columns). Extra
keywords forward to `master_detail_table` (e.g. `searchable`, `groupings`).
"""
struct _Row
    level::Int
    row::Any
    keyval::Any
end

function explorer_table(levels::AbstractVector; id = "explorer",
                        texts = HTMXObjects.table_texts(:de), kw...)
    length(levels) in (1, 2) ||
        throw(ArgumentError("explorer_table supports one or two levels, got $(length(levels))"))
    top = levels[1]
    if length(levels) == 1
        extra = Dict{Symbol,Any}()
        top.detail === nothing || (extra[:detail] = top.detail)
        top.initially_open === nothing || (extra[:initially_open] = top.initially_open)
        return HTMXObjects.master_detail_table(top.headers, top.rows;
            key = top.key, master = top.master, detail_url = top.detail_url,
            id, texts, extra..., kw...)
    end
    child = levels[2]
    child.parent === nothing &&
        throw(ArgumentError("second level :$(child.name) needs a `parent` function"))
    parents = [_Row(1, r, top.key(r)) for r in top.rows]
    children_of = Dict{Any,Vector{_Row}}()
    for r in child.rows
        push!(get!(children_of, child.parent(r), _Row[]), _Row(2, r, child.key(r)))
    end
    lv = levels
    extra = Dict{Symbol,Any}()
    if any(l -> l.detail !== nothing, lv)
        extra[:detail] = w -> begin
            f = lv[w.level].detail
            f === nothing ? nothing : f(w.row)
        end
    end
    return HTMXObjects.master_detail_table(top.headers, parents;
        key = w -> w.keyval,
        master = w -> lv[w.level].master(w.row),
        children = w -> w.level == 1 ? get(children_of, w.keyval, _Row[]) : _Row[],
        detail_url = w -> begin
            f = lv[w.level].detail_url
            f === nothing ? nothing : f(w.row)
        end,
        initially_open = w -> begin
            f = lv[w.level].initially_open
            f === nothing ? false : (f isa Bool ? f : f(w.row))
        end,
        id, texts, extra..., kw...)
end

"""
    explorer_map(levels, level_name; color, geo_key=:AGS, height=440, kw...)

Geoshape choropleth for the named level. `color` is an AoV mapping pair such as
`:share => "Anteil (%)"`. The level must carry `geometry` (GeoJSON dict) via its
rows' join: pass `geometry=` and `values` (a Tables source with the geo key and
the coloured column). Clicks are wired separately with `click_through_script`.
"""
function explorer_map(level::Level; values, geometry, geo_key = :AGS,
                      color = nothing, height = 440, stroke = "white",
                      strokeWidth = 0.75, kw...)
    color === nothing && throw(ArgumentError("explorer_map needs `color`, e.g. :share => \"Anteil (%)\""))
    return AlgebraOfVega.data(values) *
           AlgebraOfVega.mapping(geo_key; color = color) *
           AlgebraOfVega.geoshape(geometry) *
           AlgebraOfVega.visual(; stroke, strokeWidth) *
           AlgebraOfVega.config(; height, kw...)
end

# --- Page shell -------------------------------------------------------------------

"""
    explorer_page(content; title, nav, base="", assets="assets/vendor", extra_head=[])

Pico page shell with deep-link-safe asset paths. `nav` is a vector of
`(label, href)` pairs rendered as header navigation; `extra_head` carries the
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


