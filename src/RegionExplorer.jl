module RegionExplorer

# The reusable core of a "region map + drill-down table" dashboard: German
# formatting (its own words German or English, as the page declares), captioned charts, choropleth maps that zoom in place, one
# regroupable master/detail table driven by column definitions, chart clicks
# that update the table instead of scrolling, and a Pico page shell. An app
# supplies data, columns and explanations.

using HTMXObjects
import AlgebraOfVega as AoV
import GeoInterface as GI
import GeometryOps as GO
import SpecialFunctions
import Tables

export missingish, de_text, de_number, de_int, de_percent, de_signed_percent,
    de_compact, de_compact_interval, de_compact_estimate, estimate_lines, url_base, assets_prefix, risk_level, risk_inline, risk_badge, numcell,
    simulated_badge, GERMAN, ENGLISH, POINTER, captioned, merge_features_by_key,
    geo_subset, frame_box, frame_neighbours, cell_boxes, cell_box_table, choropleth, ranking, funnel, funnel_limits, Column, explorer_table, zoom_links, zoom_link, switch_pills, breadcrumb,
    chart_click_script, TOUCH_HINT, touch_hint, explorer_layout, region_body, explorer_assets,
    glossary, kpi_tile, kpi_row, explorer_page

# --- Missing values ---------------------------------------------------------

missingish(x) = ismissing(x) || x === nothing || (x isa AbstractFloat && !isfinite(x))

"""
    de_text(x; empty = "–")

An optional text as a page shows it: `empty` (the dash `de_number` writes for a
missing number) when `x` is missing (`missingish`) or a string that is empty or
only whitespace, else the string itself. Any other value is an
`ArgumentError`: a number goes through `de_number`/`de_int`/`de_percent`, a
date through HTMXObjects' `format_date`, so nothing is written as `1.5e6`.
"""
de_text(x; empty = "–") = missingish(x) ? empty :
    throw(ArgumentError(string("de_text writes text; got ", repr(x), " (", typeof(x), "). Write a number with ",
                               "de_number, de_int or de_percent and a date with format_date; pass `string(x)` ",
                               "only for a value whose `string` is the text to show")))
de_text(x::AbstractString; empty = "–") = all(isspace, x) ? empty : String(x)

# --- The page's language --------------------------------------------------------

# Every word and number format RegionExplorer writes itself (the layout's words,
# the divider's spoken value, the legend's units, the touch hint, a funnel's
# lines, the caption's controls, the table's texts) is German or English. Each
# function that writes some takes `lang`, which defaults to the page's language:
# the `__lang__` the route's mount chain declares (`HTMXObjects.page_lang()`),
# German when it declares none. The `de_*` helpers stay German whatever the page.
_page_lang() = something(HTMXObjects.page_lang(), "de")

# `:de` or `:en` for `lang`: a symbol names one of the two; a BCP 47 tag (the
# page's) is German for "de" and its regions ("de-CH"), else English, as
# HTMXObjects' own texts fall back to English for a language they lack.
function _lang(lang::Symbol)
    lang in (:de, :en) || throw(ArgumentError("RegionExplorer writes German (`lang = :de`) or English " *
                                              "(`lang = :en`); got `lang = $(repr(lang))`"))
    return lang
end
_lang(lang::AbstractString) = lowercase(first(split(lang, '-'))) == "de" ? :de : :en

# `{name}` in a text, filled in.
_fill(text, subs...) = replace(text, ("{" * string(k) * "}" => string(v) for (k, v) in subs)...)

const _TEXTS = (
    de = (; display = "Anzeige:", modes = ("Nur Karte", "Karte und Ansicht", "Nur Ansicht"),
          divider = "Breite von Karte und Ansicht", divider_value = "Karte {pct} %",
          touch_hint = "Auf dem Touchscreen: Tippen zeigt, langes Drücken klickt.",
          simulated = "simulierte Daten", risk = ("hoch", "mittel", "niedrig"),
          funnel_series = ("beobachtet", "Schätzung"), funnel_line = "Linie", funnel_pooled = "Gesamt",
          funnel_limits = ("{level}-%-Grenze unten", "{level}-%-Grenze oben")),
    en = (; display = "Show:", modes = ("Map only", "Map and view", "View only"),
          divider = "Width of map and view", divider_value = "Map {pct}%",
          touch_hint = "On a touch screen: tap to show, long-press to click.",
          simulated = "simulated data", risk = ("high", "medium", "low"),
          funnel_series = ("observed", "estimate"), funnel_line = "Line", funnel_pooled = "Overall",
          funnel_limits = ("lower {level}% limit", "upper {level}% limit")))
_texts(lang) = _TEXTS[_lang(lang)]

# English digits for RegionExplorer's own few numbers (a risk's percentage, a
# funnel limit's level): `de_number`'s with the separators swapped, 1,234.5.
_en_number(x; digits = 1) = map(c -> c == '.' ? ',' : c == ',' ? '.' : c, de_number(x; digits))
_percent(x, lang) = _lang(lang) === :de ? de_percent(x) :
    missingish(x) ? "–" : _en_number(100 * Float64(x); digits = 0) * "%"

# --- German number formatting ----------------------------------------------

function _group_thousands(digits::AbstractString)
    parts = String[]
    while length(digits) > 3
        pushfirst!(parts, digits[end-2:end])
        digits = digits[1:end-3]
    end
    pushfirst!(parts, digits)
    return join(parts, ".")
end

"""
German decimal: comma separator, thousands grouped with '.', true minus sign.
Uses Float64 rounding and an Int128 scaled count. More than 38 decimal places
throws OverflowError; a scaled count outside Int128 throws InexactError.
"""
function de_number(x; digits = 1)
    missingish(x) && return "–"
    # Integer digits, not `string(::Float64)`: that writes 1.0e6 from a million
    # on and 1.0e-5 below 1e-4.
    d = max(digits, 0)
    # Use the same exact scale for multiplication and splitting. Machine-Int
    # powers wrap from 10^19; checked Int128 scaling also refuses overflow
    # beyond 10^38 instead of silently printing an unrelated number.
    scale = foldl(Base.Checked.checked_mul, Iterators.repeated(Int128(10), d); init = Int128(1))
    n = round(Int128, abs(round(Float64(x); digits)) * scale)
    ip, fp = divrem(n, scale)
    minus = x < 0 && n > 0 ? "−" : ""     # no "−0" for a small negative value
    return minus * _group_thousands(string(ip)) * (d > 0 ? "," * lpad(string(fp), d, '0') : "")
end

de_int(x) = de_number(x; digits = 0)
de_percent(x; digits = 0) = missingish(x) ? "–" : de_number(100 * Float64(x); digits) * " %"
de_signed_percent(x; digits = 0) = missingish(x) ? "–" :
    (x > 0 ? "+" : "") * de_percent(x; digits)

# --- Compact German numbers: 76 Tsd., 1,7 Mio., 2,3 Mrd. ----------------------

# The unit words and the size from which a number takes one are HTMXObjects'
# table texts (`compact_thousand` … `compact_trillion`, `compact_from`), so a
# table, a map legend and a hover on one page write "Tsd." alike; the rounding
# below is RegionExplorer's own (decisions `0okiig0`, `1i7pve9`).
const _DE_TABLE_TEXTS = table_texts(:de)

# The units of `texts`, largest first: their powers of ten and their texts
# ("{number} Tsd.", "{number}k").
_compact_units(texts) = ((12, texts.compact_trillion), (9, texts.compact_billion),
                         (6, texts.compact_million), (3, texts.compact_thousand))

# The power of ten and unit text a magnitude is written in: the largest unit
# it reaches, none below `from`.
function _compact_unit(a, from)
    a >= from || return 0, ""
    for (e, unit) in _compact_units(_DE_TABLE_TEXTS)
        a >= 10.0^e && return e, unit
    end
    return 0, ""
end

# Decimals of the unit 10^e to round at (negative: left of the point). With an
# uncertainty `sd`, its decade; otherwise `sigdigits` significant digits of
# `a`, but never inside the unit's whole part. Never finer than whole units.
function _compact_digits(a, e, sd, sigdigits)
    missingish(sd) || sd <= 0 || return e - max(floor(Int, log10(sd)), 0)
    whole = 1
    while a >= 10.0^(e + whole)
        whole += 1
    end
    return min(max(sigdigits - whole, 0), e)
end

# Unit and rounding for magnitude `a`, the unit picked again when rounding
# reaches the next one: 999.700 is "1,0 Mio.", not "1.000 Tsd.".
function _compact_scale(a, sd, sigdigits, from)
    sigdigits >= 1 || throw(ArgumentError("sigdigits must be at least 1, got $sigdigits"))
    e, name = _compact_unit(a, from)
    d = _compact_digits(a, e, sd, sigdigits)
    r = round(a / 10.0^e; digits = d) * 10.0^e
    e2, name2 = _compact_unit(r, from)
    return e2 == e ? (e, name, d) : (e2, name2, _compact_digits(r, e2, sd, sigdigits))
end

_compact_text(x, e, d) = de_number(Float64(x) / 10.0^e; digits = d)
_with_unit(s, unit) = isempty(unit) ? s : _fill(unit, :number => s)

# Two bounds as a range. A dash between a minus sign and a number reads as one
# more minus ("−61–−25 Tsd."), so a range with a negative bound says "bis", as
# HTMXObjects' `format_interval` does with German texts.
_range_text(l, u) = l * (startswith(l, "−") || startswith(u, "−") ? " bis " : "–") * u

"""
    de_compact(x; sd = nothing, sigdigits = 2, from = 10_000)

`x` in German, abbreviated from `from` on with Tsd., Mio., Mrd. or Bio.:
"76 Tsd.", "263 Tsd.", "1,7 Mio.", "2,3 Mrd.", "1,5 Bio."; below `from` a whole
number ("9.870"). The unit words, after a no-break space, and the default
`from` are HTMXObjects' `table_texts(:de)` (`compact_thousand` …
`compact_trillion`, `compact_from`), as its tables write them.
With an uncertainty `sd` the last digit is its decade (76.200 ± 11.000 is
"80 Tsd."); without one (`nothing`, missing or ≤ 0), `sigdigits` significant
digits, never cutting the unit's whole part. Never finer than whole units: for
counts and other whole-unit quantities. A fractional estimate (a ratio, a
slope) is HTMXObjects' `format_interval(est, lo, hi; texts = table_texts(:de))`,
a lone fractional value `format_number(x; texts = table_texts(:de), sigdigits)`.
"""
function de_compact(x; sd = nothing, sigdigits = 2, from = _DE_TABLE_TEXTS.compact_from)
    missingish(x) && return "–"
    e, name, d = _compact_scale(abs(Float64(x)), sd, sigdigits, from)
    return _with_unit(_compact_text(x, e, d), name)
end

# The standard deviation of a normal 95 % interval this wide: the uncertainty
# an interval without its own `sd` is rounded at.
_interval_sd(lo, hi) = (Float64(hi) - Float64(lo)) / (2 * 1.959964)

# Unit and rounding for an interval and its estimate: the unit of the largest
# magnitude `a`, the last digit at the decade of `sd`, else of the sd the
# interval's width implies (`sigdigits` only for a reversed interval). One
# digit more while two different bounds would still read the same, never finer
# than whole units.
function _interval_scale(a, lo, hi, sd, sigdigits, from)
    s = missingish(sd) || sd <= 0 ? _interval_sd(lo, hi) : sd
    e, name, d = _compact_scale(a, s, sigdigits, from)
    while d < e && _compact_text(lo, e, d) == _compact_text(hi, e, d)
        d += 1
    end
    return e, name, d
end

"""
    de_compact_interval(lo, hi; sd = nothing, sigdigits = 2, from = 10_000)

An interval written like `de_compact`, the unit once: both bounds in the larger
bound's unit and rounded at the same place, the decade of `sd`, or without one
of the sd a 95 % interval of this width has, `(hi - lo) / 3.92`:
"60–100 Tsd.", "1,37–1,43 Mio.", "850–1.200". Two different bounds never read
the same, and a negative bound makes it a "bis" range ("−60 bis 30 Tsd."). An
interval of zero width is an exact value, written once in full ("1.397.680").
"""
function de_compact_interval(lo, hi; sd = nothing, sigdigits = 2, from = _DE_TABLE_TEXTS.compact_from)
    (missingish(lo) || missingish(hi)) && return "–"
    lo == hi && return de_int(lo)
    e, name, d = _interval_scale(max(abs(Float64(lo)), abs(Float64(hi))), lo, hi, sd, sigdigits, from)
    return _with_unit(_range_text(_compact_text(lo, e, d), _compact_text(hi, e, d)), name)
end

# The texts of an estimate and of its interval, "1,40 Mio." and
# "(1,37–1,43 Mio.)", in one unit and rounded at one place; the interval is
# `nothing` where the estimate stands alone (missing, exact, no interval).
function _compact_estimate_parts(est, lo, hi, sd, sigdigits, from)
    missingish(est) && return "–", nothing
    (missingish(lo) || missingish(hi)) && return de_compact(est; sd, sigdigits, from), nothing
    lo == hi && return de_int(est), nothing
    a = max(abs(Float64(est)), abs(Float64(lo)), abs(Float64(hi)))
    e, name, d = _interval_scale(a, lo, hi, sd, sigdigits, from)
    return _with_unit(_compact_text(est, e, d), name),
           "(" * _with_unit(_range_text(_compact_text(lo, e, d), _compact_text(hi, e, d)), name) * ")"
end

"""
    de_compact_estimate(est, lo, hi; sd = nothing, sigdigits = 2, from = 10_000)

An estimate with its interval in one text, "1,40 Mio. (1,37–1,43 Mio.)": all
three in one unit and rounded at one place, `de_compact_interval`'s. An interval
of zero width is an exact value, written once in full ("1.397.680"); without
an interval it is `de_compact(est; sd, sigdigits, from)`. A table cell takes
`estimate_lines`, which keeps the two parts whole in a narrow column.
"""
function de_compact_estimate(est, lo, hi; sd = nothing, sigdigits = 2, from = _DE_TABLE_TEXTS.compact_from)
    estimate, interval = _compact_estimate_parts(est, lo, hi, sd, sigdigits, from)
    return interval === nothing ? estimate : estimate * " " * interval
end

"""
    estimate_lines(est, lo, hi; sd = nothing, sigdigits = 2, from = 10_000)

`de_compact_estimate` as a table cell: the estimate, and under it the interval
in small type ("1,40 Mio." over "(1,37–1,43 Mio.)"), each kept on one line
in every column width. The cell's text stays `de_compact_estimate`'s, so the
table's search and ⬇ CSV read it as one line. A number without an interval
(exact, missing bounds, missing) is that text alone. The layout comes with
`explorer_assets()`; without it the cell is one line.
"""
function estimate_lines(est, lo, hi; sd = nothing, sigdigits = 2, from = _DE_TABLE_TEXTS.compact_from)
    estimate, interval = _compact_estimate_parts(est, lo, hi, sd, sigdigits, from)
    interval === nothing && return estimate
    return h.span(class = "region-explorer-estimate")(h.span(estimate), " ", h.small(interval))
end

# --- URL helpers (proxy-safe) -----------------------------------------------

"Forwarded mount prefix (e.g. \"/p/regions\") -> URL base without trailing slash; \"\" standalone."
url_base(pfx) = begin
    c = strip(pfx === nothing ? "" : string(pfx), '/')
    isempty(c) ? "" : "/" * c
end

"""
Vendor path for the page at `target`. Behind a path-stripping proxy (`base`,
e.g. "/p/regions") it is absolute under that mount: the proxy hands `/p/regions`
and `/p/regions/` to the app as the same `/`, but the browser resolves a
relative path against `/p/` for the first. Standalone (no `base`: a direct
visit or a static bundle) it is page-relative, one `../` per directory the
browser resolves against, so a trailing slash counts.
"""
function assets_prefix(target::AbstractString; base::AbstractString = "")
    isempty(base) || return base * "/assets/vendor"
    path = first(split(target, '?'; limit = 2))
    depth = max(count(==('/'), path) - 1, 0)
    return "../"^depth * "assets/vendor"
end

# --- Risk helpers -------------------------------------------------------------

"""
    risk_level(p; high = 0.6, mid = 0.3, lang = <the page's>, labels)

The risk class of probability `p`: `labels` (in `lang`, "hoch", "mittel",
"niedrig" or "high", "medium", "low") from `high` and `mid` on.
`risk_inline` and `risk_badge` write it with `p` as a percentage in `lang`,
after a dot in the class's colour: red from `high` on, amber from `mid` on, green
below (`explorer_assets()`; `data-risk-level` is `high`, `mid` or `low` in every
language, `data-risk` the label).
"""
function risk_level(p; high = 0.6, mid = 0.3, lang = _page_lang(), labels = _texts(lang).risk)
    missingish(p) && return missing
    return p >= high ? labels[1] : p >= mid ? labels[2] : labels[3]
end

# The risk class as a word that is the same in every language, for the styles.
_risk_rank(p; high = 0.6, mid = 0.3, _...) = p >= high ? "high" : p >= mid ? "mid" : "low"

risk_inline(p; class = "region-explorer-risk", lang = _page_lang(), kwargs...) = missingish(p) ? h.span("–") :
    h.span(risk_level(p; lang, kwargs...) * " (" * _percent(p, lang) * ")"; class,
           data_risk = risk_level(p; lang, kwargs...), data_risk_level = _risk_rank(p; kwargs...))

risk_badge(p; class = "region-explorer-risk", lang = _page_lang(), kwargs...) = missingish(p) ? h.span("–") :
    h.span(risk_level(p; lang, kwargs...), h.br(), h.small(_percent(p, lang)); class,
           data_risk = risk_level(p; lang, kwargs...), data_risk_level = _risk_rank(p; kwargs...))

_splat(x) = x isa Tuple ? x : (x,)

"""
    numcell(text, value)

A table cell that shows `text` and stands for the number `value`: it sorts by
`value` (`data-sort-value`), and the table's ⬇ CSV writes `value` itself
(`data-htmxo-number`: `0.123`, `1234`) instead of the shown text (`12,3 %`,
`1.234`); HTMXObjects right-aligns it as a number cell. A missing value
(`missing`, `nothing`, NaN, ±Inf) leaves both empty.
"""
numcell(text, value) = missingish(value) ?
    h.td(_splat(text)...; data_sort_value = "", data_htmxo_number = "") :
    h.td(_splat(text)...; data_sort_value = string(Float64(value)), data_htmxo_number = _exact_number(value))

# The number a CSV writes, as HTMXObjects' `number_cell` writes it: an integer
# as itself (`true`/`false` as 1/0, as it sorts), any other real in Julia's
# shortest round-trip form.
_exact_number(x::Integer) = string(x)
_exact_number(x::Bool) = string(Int(x))
_exact_number(x::Real) = string(Float64(x))

# --- Simulated-data labelling -------------------------------------------------

"""
    simulated_badge(label = nothing; class = "region-explorer-sim", lang = <the page's>)

A small \"simulierte Daten\" mark (\"simulated data\" in English, `lang`), or
`label`: a pill with an amber border, its text in the colour around it
(`explorer_assets()`).
"""
simulated_badge(label = nothing; class = "region-explorer-sim", lang = _page_lang()) =
    h.small(class = class)(something(label, _texts(lang).simulated))

# --- Charts ---------------------------------------------------------------------

# Successive `config(config = …)` terms merge, so every chart ends in `* GERMAN`
# (German number format 1.234,5, German dates and times, horizontal x labels),
# or `* ENGLISH` on an English page, and clickable charts add `* POINTER`.
#
# AlgebraOfVega supplies d3's de-DE number and time locale. Date order and
# clock come from format strings, which Vega
# defaults to US ones (`03 PM`, `Okt 11`, `Okt 26, 2026`), so GERMAN also sets
# them: a time axis picks one per tick spacing (`15:00`, `Di 6.`, `11. Okt`,
# `März`, `2026`) and a tooltip or text date reads `26.10.2026`. A field with
# a `timeUnit` keeps Vega-Lite's own tooltip format; give it a `format`.
const GERMAN = AoV.locale_config(:de) * AoV.config(config = Dict(
    "timeFormat" => "%d.%m.%Y",
    "axisTemporal" => Dict("format" => Dict("milliseconds" => ".%L", "seconds" => ":%S",
                                            "minutes" => "%H:%M", "hours" => "%H:%M",
                                            "date" => "%a %-d.", "week" => "%-d. %b",
                                            "month" => "%B", "year" => "%Y")),
    "axisX" => Dict("labelAngle" => 0)))
# The same for an English page: d3's en-US number and time locale (1,234.5, Vega's
# own US date formats) and horizontal x labels.
const ENGLISH = AoV.locale_config(:en) * AoV.config(config = Dict("axisX" => Dict("labelAngle" => 0)))
const POINTER = AoV.config(config = Dict("mark" => Dict("cursor" => "pointer")))

_chart_locale(lang) = (; de = GERMAN, en = ENGLISH)[_lang(lang)]

"""
    captioned(spec, id; title, short, long, heading = nothing, lang = <the page's>, texts = plot_texts(lang), kw...)

Chart with title, one-line reading aid and an expandable explanation. The
words AlgebraOfVega writes around it (the "Mehr" toggle, the export menu, a
zoomed map's "Zoom zurücksetzen" button) are in `lang`, German or English.

`heading = 3` makes the chart's title its `<h3>`, so a screen reader that moves
through the page by its headings reaches the chart; the title looks as before.
Give the level one below the heading the chart sits under. `nothing` keeps the
title plain bold text (HTMXObjects' `CaptionSpec(; heading)`).

Other keywords forward to AoV's `with_plot_caption` (e.g.
`images=(), data_download=false, html_download=false` for a map that serves as
a selector in a narrow panel).
"""
captioned(spec, id; title, short, long, heading = nothing, lang = _page_lang(),
          texts = AoV.plot_texts(_lang(lang)), kw...) =
    AoV.with_plot_caption(spec, HTMXObjects.CaptionSpec(; title, short, long = h.div(long...), heading);
                          plot_id = id, texts, kw...)

# --- Maps -----------------------------------------------------------------------

# Compare IDs by exact text across sources. Within each source, remember the
# original value so e.g. 1 and "1" cannot silently become the same district.
function _id_text(value, key, kind, i)
    id = string(value)
    if value === nothing || ismissing(value) || isempty(strip(id))
        throw(ArgumentError("$kind $i has an empty or missing region ID for $(repr(key)): $(repr(value))"))
    end
    return id
end

function _checked_id!(seen, value, key, kind, i)
    id = _id_text(value, key, kind, i)
    original = get!(seen, id, value)
    isequal(original, value) || throw(ArgumentError(
        "$kind $i has ambiguous region ID $(repr(value)) for $(repr(key)): it has the same text as $(repr(original))"))
    return id
end

function _feature_id!(seen, f, key, i)
    props = get(f, "properties", nothing)
    props isa AbstractDict && haskey(props, key) || throw(ArgumentError("feature $i has no property $(repr(key))"))
    return _checked_id!(seen, props[key], key, "feature", i)
end

function _identified(features, key)
    seen = Dict{String,Any}()
    k = string(key)
    return ((_feature_id!(seen, f, k, i), f) for (i, f) in enumerate(features))
end

function _ids(values, key, kind)
    seen = Dict{String,Any}()
    k = string(key)
    return (_checked_id!(seen, v, k, kind, i) for (i, v) in enumerate(values))
end

# A text column cannot contain two different encodings of the same text.
_ids(values::AbstractVector{<:AbstractString}, key, kind) =
    (_id_text(v, key, kind, i) for (i, v) in enumerate(values))

function _table_ids(t, key)
    Symbol(key) in Tables.columnnames(t) || throw(ArgumentError("no region ID column $(repr(string(key))) in table"))
    return _ids(Tables.getcolumn(t, Symbol(key)), key, "row")
end

"""
    merge_features_by_key(features, key; dissolve = false) -> Vector

One MultiPolygon feature per `properties[key]`, with the properties of the
key's first feature: boundary files (VG250) split some regions into several
features, while the map draws one geometry per table row.
Each ID must be present, nonblank and unambiguous. Repeated IDs group
together, but different IDs with identical text (such as `1` and `"1"`)
in the same input raise an `ArgumentError`. Original properties are preserved.

`dissolve = true` draws each key as the union of its parts: the map of a
coarser level built from a finer one (Bezirke from Ortsteile, Länder from
Kreise). Borders between parts disappear, so the map, its hover and a
selected region's outline show only the coarser level's borders; an area no
part covers stays a hole, and separate pieces (islands, exclaves) stay
separate polygons. Outer rings come out counter-clockwise and holes
clockwise (RFC 7946). The union is GeometryOps' exact OverlayNG overlay: the
parts need not share their border vertices, and the coordinates may be in
any planar system (longitude/latitude or UTM metres). The union skips
empty polygons. A group with no polygons left has an empty MultiPolygon.
"""
function merge_features_by_key(features, key; dissolve = false)
    props_by_key = Dict{String,Any}()
    coords_by_key = Dict{String,Vector{Any}}()
    order = String[]
    for (k, f) in _identified(features, key)
        if !haskey(coords_by_key, k)
            props_by_key[k] = f["properties"]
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
                                           "coordinates" => dissolve ? _dissolve(coords_by_key[k]) :
                                                                       coords_by_key[k])))
    end
    return merged
end

# The union of GeoJSON polygon coordinates, as GeoJSON MultiPolygon coordinates.
# GeometryOps has no union of many polygons, so pairs are merged level by level;
# `target` keeps the areal part where two parts touch along a line, and its
# default Foster-Hormann clipping fails on shared borders, so OverlayNG is named.
function _dissolve(polygons)
    parts = Any[_gi_polygon(p) for p in polygons if !isempty(p)]
    isempty(parts) && return Any[]
    while length(parts) > 1
        parts = Any[i < length(parts) ? GI.MultiPolygon(GO.union(GO.OverlayNG(), parts[i], parts[i+1];
                                                                 target = GI.PolygonTrait())) : parts[i]
                    for i in 1:2:length(parts)]
    end
    whole = only(parts)
    polys = GI.geomtrait(whole) isa GI.PolygonTrait ? [whole] : collect(GI.getgeom(whole))
    return Any[Any[_geojson_ring(r, i == 1) for (i, r) in enumerate(GI.getring(p))] for p in polys]
end

_closed(ring) = first(ring) == last(ring) ? ring : vcat(ring, [first(ring)])
function _gi_polygon(rings)
    any(isempty, rings) && throw(ArgumentError("cannot dissolve a polygon with an empty ring"))
    return GI.Polygon([GI.LinearRing([(Float64(q[1]), Float64(q[2])) for q in _closed(r)]) for r in rings])
end

# A closed ring as GeoJSON positions, counter-clockwise when `outer`, else clockwise.
function _geojson_ring(ring, outer)
    pts = Any[Any[Float64(GI.x(q)), Float64(GI.y(q))] for q in GI.getpoint(ring)]
    pts = _closed(pts)
    twice_area = sum(pts[i][1] * pts[i+1][2] - pts[i+1][1] * pts[i][2] for i in 1:length(pts)-1)
    return (twice_area > 0) == outer ? pts : reverse(pts)
end

"""
    geo_subset(geo, keep; key = "AGS") -> FeatureCollection

Select every part of the regions in `keep` from a GeoJSON FeatureCollection
or a vector such as the result of `merge_features_by_key`. A list or set of
IDs selects by exact text (`1` matches `"1"`, but not `"01"`). Each source
must have valid IDs as for `merge_features_by_key`. Features stay in input
order. Unknown IDs and repeated selectors add no features.
"""
function geo_subset(geo, keep; key = "AGS")
    selected = _selection(keep, key)
    return Dict{String,Any}("type" => "FeatureCollection", "features" => _select_features(geo, selected, key))
end

_selection(keep, key) = Set(_ids(keep, key, "selector"))
function _selection(keep::Set{String}, key)
    for (i, id) in enumerate(keep)
        _id_text(id, key, "selector", i)
    end
    return keep
end

_select_features(geo, selected, key) = Any[f for (id, f) in _identified(_features(geo), key) if id in selected]

# The features of a GeoJSON object: a FeatureCollection, a Feature, a bare
# geometry or a vector of features.
_features(g::AbstractVector) = g
_features(g::AbstractDict) = _features(Val(Symbol(get(g, "type", "FeatureCollection"))), g)
_features(::Val{:FeatureCollection}, g) = g["features"]
_features(::Val{:Feature}, g) = Any[g]
_features(::Val, g) = Any[Dict{String,Any}("type" => "Feature", "properties" => Dict{String,Any}(), "geometry" => g)]

# Every (lon, lat) position of a GeoJSON object, passed to `f`.
_positions(f, g::AbstractVector) = foreach(x -> _positions(f, x), g)
_positions(f, g::AbstractDict) = _positions(f, Val(Symbol(g["type"])), g)
_positions(f, ::Val{:FeatureCollection}, g) = _positions(f, g["features"])
_positions(f, ::Val{:Feature}, g) = g["geometry"] === nothing ? nothing : _positions(f, g["geometry"])
_positions(f, ::Val{:GeometryCollection}, g) = _positions(f, g["geometries"])
_positions(f, ::Val, g) = _coords(f, g["coordinates"])
_coords(f, c) = isempty(c) ? nothing : first(c) isa Real ? f(Float64(c[1]), Float64(c[2])) : foreach(x -> _coords(f, x), c)

_merc_y(lat) = log(tan(π / 4 + deg2rad(lat) / 2))
_merc_lat(y) = rad2deg(2 * atan(exp(y)) - π / 2)

"""
    frame_box(geo; margin = 0.12) -> Feature

A box around the bounds of `geo` (a GeoJSON FeatureCollection, Feature,
geometry or vector of features), widened on every side by `margin` times its
longer side in Mercator units (so the margin is the same all round), as a
GeoJSON MultiPoint Feature of its two corners. A projection fitted to it,
`(; type = "mercator", fit = frame_box(region))`, shows the region filling the
map with its surroundings at the edges; `choropleth` frames itself (`frame`).
"""
function frame_box(geo; margin = 0.12)
    x0, x1, y0, y1 = Inf, -Inf, Inf, -Inf
    _positions(geo) do lon, lat
        x, y = deg2rad(lon), _merc_y(lat)
        x0, x1, y0, y1 = min(x0, x), max(x1, x), min(y0, y), max(y1, y)
    end
    isfinite(x0) || throw(ArgumentError("frame_box: the geometry has no coordinates"))
    (x1 > x0 || y1 > y0) || throw(ArgumentError("frame_box: the geometry is a single point, which a map cannot be fitted to"))
    m = margin * max(x1 - x0, y1 - y0)
    corner(x, y) = [rad2deg(x), _merc_lat(y)]
    return Dict{String,Any}("type" => "Feature", "properties" => Dict{String,Any}(),
        "geometry" => Dict{String,Any}("type" => "MultiPoint",
                                       "coordinates" => [corner(x0 - m, y0 - m), corner(x1 + m, y1 + m)]))
end

"""
    frame_neighbours(level_geo, region; key = "AGS", frame = nothing, margin = 0.12,
                     aspect = (0.7, 1.6)) -> Vector{String}

The keys of the other regions of `level_geo` (one level as parsed GeoJSON: a
FeatureCollection or a vector of features) that a map framed on `region` shows:
the neighbours to draw in grey around it (`choropleth`'s `context`) and to link
in its "Nachbarn:" row, so the map and the links name the same regions.
`region` is the selected region's key, `key` the property holding it.

The map is framed as `choropleth` frames it: on `frame` (default: the region's
own shape in `level_geo`; pass what you pass `choropleth` as `frame`) with
`margin` (its `frame_margin`). It shows that box whole at every width, and
beyond it, along one axis, what its width/height ratio adds; `aspect` is the
range of ratios covered. The default covers the explorer's map beside the view
on desktop windows (measured 0.9 to 1.5 for maps 440 to 560 px high) and on a
phone in desktop view; the wider map of the "Karte" mode can show the page
background beyond the regions listed. A region counts when its shape meets that
area, not merely its bounding box. In the order of `level_geo`.
"""
function frame_neighbours(level_geo, region; key = "AGS", frame = nothing, margin = 0.12, aspect = (0.7, 1.6))
    lo, hi = aspect
    0 < lo <= hi || throw(ArgumentError("frame_neighbours: `aspect` is (lowest, highest) width/height ratio, 0 < lowest <= highest; got $(repr(aspect))"))
    selected = _id_text(region, key, "selector", 1)
    feats = collect(_identified(_features(level_geo), key))
    target = frame === nothing ? Any[f for (id, f) in feats if id == selected] : frame
    isempty(_features(target)) && throw(ArgumentError(
        "frame_neighbours: no feature of the level has $(key) = $(repr(string(region))), so there is nothing to frame on"))
    areas = _shown_areas(frame_box(target; margin), lo, hi)
    return String[id for (id, f) in feats
                  if id != selected && get(f, "geometry", nothing) !== nothing && _meets(f["geometry"], areas)]
end

# What a map fitted to `box` shows at width/height ratios lo to hi, as two
# (lon0, lat0, lon1, lat1) boxes: the box widened to the widest map, and the box
# heightened to the tallest. A map shows the fitted box whole and adds to it
# along one axis only, so every ratio in between shows a part of one of them.
function _shown_areas(box, lo, hi)
    (lon0, lat0), (lon1, lat1) = box["geometry"]["coordinates"]
    x0, x1, y0, y1 = deg2rad(lon0), deg2rad(lon1), _merc_y(lat0), _merc_y(lat1)
    w, h = x1 - x0, y1 - y0
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    wide, tall = max(w, hi * h) / 2, max(h, w / lo) / 2
    lonlat(xa, ya, xb, yb) = (rad2deg(xa), _merc_lat(ya), rad2deg(xb), _merc_lat(yb))
    return (lonlat(cx - wide, y0, cx + wide, y1), lonlat(x0, cy - tall, x1, cy + tall))
end

# Whether a GeoJSON geometry meets one of the (lon0, lat0, lon1, lat1) areas:
# its bounding box first, then its shape (GeometryOps).
function _meets(geom, areas)
    a0, b0, a1, b1 = Inf, Inf, -Inf, -Inf
    _positions(geom) do x, y
        a0, b0, a1, b1 = min(a0, x), min(b0, y), max(a1, x), max(b1, y)
    end
    near = [r for r in areas if a0 <= r[3] && a1 >= r[1] && b0 <= r[4] && b1 >= r[2]]
    isempty(near) && return false
    shape = _gi_geometry(Val(Symbol(geom["type"])), geom)
    shape === nothing && return true
    return any(r -> GO.intersects(shape, _gi_polygon([[[r[1], r[2]], [r[3], r[2]], [r[3], r[4]], [r[1], r[4]]]])), near)
end
_gi_geometry(::Val{:Polygon}, g) = _gi_polygon(g["coordinates"])
_gi_geometry(::Val{:MultiPolygon}, g) = GI.MultiPolygon([_gi_polygon(p) for p in g["coordinates"]])
_gi_geometry(::Val, g) = nothing   # points and lines: their bounding box decides

# A projection fitted to `fit`, keeping the app's projection type and settings.
_with_fit(p::Union{Symbol,AbstractString}, fit) = (; type = string(p), fit)
_with_fit(p::NamedTuple, fit) = merge(p, (; fit))
_with_fit(p::AbstractDict, fit) = merge(Dict{String,Any}(string(k) => v for (k, v) in p), Dict{String,Any}("fit" => fit))
_with_fit(::Nothing, fit) = (; fit)

# What the map is fitted to. `:auto` frames on the outline (or, without one, on
# the coloured regions) when neighbours are drawn around them; without
# neighbours it fits everything drawn, as a plain choropleth does.
_frame_target(frame::Symbol, geo, context, outline) = frame === :auto ? _auto_frame(geo, context, outline) : _bad_frame(frame)
_frame_target(::Nothing, geo, context, outline) = nothing
_frame_target(frame::Union{AbstractDict,AbstractVector}, geo, context, outline) = frame
_frame_target(frame, geo, context, outline) = _bad_frame(frame)
_bad_frame(frame) = throw(ArgumentError("choropleth: `frame` is :auto, nothing or a GeoJSON object to fit the map to; got $(repr(frame))"))
_auto_frame(geo, ::Nothing, ::Nothing) = nothing
_auto_frame(geo, ::Nothing, outline) = nothing
_auto_frame(geo, context, ::Nothing) = _measured(geo, "the coloured regions")
_auto_frame(geo, context, outline) = _measured(outline, "the outline")

# The parsed geometry `frame = :auto` measures. Geometry given by address is
# loaded by the browser, so its bounds are not known here.
_measured(g::Union{AbstractDict,AbstractVector}, what) = g
_measured(o::NamedTuple, what) = _measured_rows(o.geo, o, what)
_measured_rows(g::AbstractString, o, what) = _measured(g, what)
_measured_rows(g, o, what) = _keyed_features(g, o.rows, o.key)
_measured(g::AbstractString, what) = throw(ArgumentError(
    "choropleth: `frame = :auto` frames the map on $what, whose geometry is given by address ($(repr(g))), " *
    "so its bounds are not known here. Pass `frame` = the region's GeoJSON (only its box enters the spec) " *
    "or a box you computed together with `frame_margin = 0`, or `frame = nothing` to fit everything drawn"))

# A keyword given as a NamedTuple: its `required` fields, the optional ones defaulting to `defaults`.
function _fields(c::NamedTuple, name, required, defaults)
    absent = setdiff(required, keys(c))
    isempty(absent) || throw(ArgumentError("choropleth: `$name` needs $(join(required, ", ")); got $(keys(c))"))
    extra = setdiff(keys(c), (required..., keys(defaults)...))
    isempty(extra) || throw(ArgumentError("choropleth: `$name` takes $(join((required..., keys(defaults)...), ", ")); got $(Tuple(extra))"))
    return merge(defaults, c)
end

# The neighbours drawn in grey: `(rows, geo)` or `(; rows, geo, key, tooltip)`.
_context(::Nothing, key) = nothing
_context(c::Tuple{Any,Any}, key) = _context((; rows = c[1], geo = c[2]), key)
_context(c::NamedTuple, key) = _fields(c, "context", (:rows, :geo), (; key, tooltip = Any[]))
_context(c, key) = throw(ArgumentError("choropleth: `context` is `(rows, geo)` or `(; rows, geo, key, tooltip)`; got $(typeof(c))"))

# The selected region's border: a GeoJSON object, or, like `context`, `(rows,
# geo)` or `(; rows, geo, key)`, the rows naming the outlined regions of `geo`.
_outline(::Nothing, key) = nothing
_outline(o::Union{AbstractDict,AbstractVector}, key) = o
_outline(o::Tuple{Any,Any}, key) = _outline((; rows = o[1], geo = o[2]), key)
_outline(o::NamedTuple, key) = _fields(o, "outline", (:rows, :geo), (; key))
_outline(o::AbstractString, key) = throw(ArgumentError(
    "choropleth: an `outline` given by address needs the rows naming the outlined regions: `outline = (; rows, geo = $(repr(o)), key)`"))
_outline(o, key) = throw(ArgumentError("choropleth: `outline` is a GeoJSON object, `(rows, geo)` or `(; rows, geo, key)`; got $(typeof(o))"))

# A join key is a column name shared by both sides, or `data_column => geo_property`.
_data_key(k::Pair) = first(k)
_data_key(k) = k
_geo_key(k::Pair) = string(last(k))
_geo_key(k) = string(k)

# The features of `geo` whose key matches a row of `rows`.
function _keyed_features(geo, rows, key)
    keep = Set(_table_ids(Tables.columns(rows), _data_key(key)))
    return _select_features(geo, keep, _geo_key(key))
end

# The regions a table names, their shapes looked up in its `geo` by key (by the
# browser when `geo` is an address).
function _keyed_shapes(c, proj)
    _check_join(c.rows, c.geo, c.key)
    return AoV.data(c.rows) * AoV.mapping(_data_key(c.key)) * _regions(c.geo; key = c.key, projection = proj)
end

# --- Grid cells as longitude/latitude boxes -------------------------------------

"""
    CellBoxes

A map's regions given as longitude/latitude boxes, from `cell_boxes`.
"""
struct CellBoxes{T}
    boxes::T
end

# A map's regions: GeoJSON polygons (AoV's `geoshape`), or grid cells as
# longitude/latitude boxes (`cell_boxes`, AoV's `geobox`).
_regions(geo; kw...) = AoV.geoshape(geo; kw...)
_regions(c::CellBoxes; kw...) = AoV.geobox(c.boxes; kw...)

"""
    cell_boxes(boxes) -> CellBoxes

The regions of a `choropleth` as grid cells, each a longitude/latitude box:
pass it as `geo`, as `context`'s `geo` or as a keyed `outline`'s `geo`. Each
cell is drawn as one rectangle (AlgebraOfVega's `geobox`) instead of a GeoJSON
polygon, the same picture, drawn and redrawn about twice as fast. Measured on
16,100 census cells in headless Chrome: a layer switch 1044 → 553 ms and a
redraw 792 → 344 ms on a CPU throttled 4×.

`boxes` is a table of the key column and `west`, `south`, `east`, `north` in
degrees (`cell_box_table` writes it from GeoJSON cells), `by_url(table, url)`
for a table the browser loads once from an address, or that address alone.
Serve `rows_json(table)` at the address.

`frame = :auto` and `labels` read the boxes in Julia, so give the table with its
address, `cell_boxes(by_url(table, url))`, when you use them; with the address
alone they say what to pass instead, as for a GeoJSON address.

A box is exact under the Mercator projection every `choropleth` uses. Draw cells
that are not longitude/latitude boxes (a grid in a projected system) as GeoJSON
polygons.
"""
cell_boxes(boxes) = CellBoxes(_cell_source(boxes))
_cell_source(b::AbstractString) = isempty(b) ? throw(ArgumentError("cell_boxes: the address of the box table is empty")) : String(b)
function _cell_source(b)
    _is_geojson(b) && throw(ArgumentError(
        "cell_boxes: `boxes` is GeoJSON. Build the box table with `cell_box_table(geojson; key)` and serve it, " *
        "or pass the GeoJSON itself as `geo` to draw the cells as polygons"))
    Tables.istable(b) || throw(ArgumentError(
        "cell_boxes: `boxes` is a table of the key and `west`, `south`, `east`, `north`, `by_url(table, url)` or that table's address; got $(typeof(b))"))
    return b
end
_is_geojson(b::AbstractDict) = haskey(b, "type") || haskey(b, "features")
_is_geojson(b::AbstractVector) = !isempty(b) && all(f -> f isa AbstractDict && haskey(f, "geometry"), b)
_is_geojson(b) = false

"""
    cell_box_table(geo; key, tolerance = 0.02) -> NamedTuple of columns

The box table of grid cells given as GeoJSON polygons (a FeatureCollection or a
vector of features), for `cell_boxes`: one row per feature, its
`properties[key]` in the column `key` and its bounds in `west`, `south`, `east`
and `north` (degrees). It belongs in the app's data build, beside the GeoJSON it
is made from; serve it with AlgebraOfVega's `rows_json`. A feature without
geometry has no box and is left out.

Each cell must be a longitude/latitude box: every vertex within `tolerance` of
the box's width from its west or east edge and within `tolerance` of its height
from its south or north edge, and its area within twice `tolerance` of the
box's. Otherwise an `ArgumentError` names the cell; draw such cells as GeoJSON
polygons. The default accepts coordinates rounded to 5 decimals (about 1 m) on
100 m cells.
"""
function cell_box_table(geo; key, tolerance = 0.02)
    k = string(key)
    ids = Any[]
    west, south, east, north = Float64[], Float64[], Float64[], Float64[]
    for (_, f) in _identified(_features(geo), k)
        g = get(f, "geometry", nothing)
        g === nothing && continue
        props = f["properties"]
        w, s, e, n = _cell_box(g, props[k], tolerance)
        push!(ids, props[k]); push!(west, w); push!(south, s); push!(east, e); push!(north, n)
    end
    return NamedTuple{(Symbol(k), :west, :south, :east, :north)}((identity.(ids), west, south, east, north))
end

# A cell's (west, south, east, north), refusing a shape that is not a box.
function _cell_box(g, id, tolerance)
    w, s, e, n = Inf, Inf, -Inf, -Inf
    _positions(g) do x, y
        w, s, e, n = min(w, x), min(s, y), max(e, x), max(n, y)
    end
    (e > w && n > s) || throw(ArgumentError("cell_box_table: cell $(repr(id)) has no area, so it is no box"))
    dx, dy = tolerance * (e - w), tolerance * (n - s)
    _positions(g) do x, y
        min(x - w, e - x) <= dx && min(y - s, n - y) <= dy && return
        throw(ArgumentError("cell_box_table: cell $(repr(id)) is not a longitude/latitude box: its vertex ($x, $y) " *
                            "lies off the corners of its bounds (west $w, south $s, east $e, north $n). Draw such cells as GeoJSON polygons"))
    end
    box, area = (e - w) * (n - s), _area(g)
    abs(area - box) <= 2 * tolerance * box || throw(ArgumentError(
        "cell_box_table: cell $(repr(id)) is not a longitude/latitude box: its area is $(round(100 * area / box; digits = 1)) % " *
        "of its bounds' (west $w, south $s, east $e, north $n). Draw such cells as GeoJSON polygons"))
    return (w, s, e, n)
end
_area(g::AbstractDict) = _area(Val(Symbol(g["type"])), g)
_area(::Val{:Polygon}, g) = last(_polygon_centroid(g["coordinates"]))
_area(::Val{:MultiPolygon}, g) = sum(p -> last(_polygon_centroid(p)), g["coordinates"]; init = 0.0)
_area(::Val, g) = 0.0

# The boxes as columns Julia can read, or `nothing` when only their address is given.
_cell_table(c::CellBoxes{String}) = nothing
_cell_table(c::CellBoxes) = Tables.columns(c.boxes)

# Check both local sources even when the browser does the lookup and Julia
# needs neither a frame nor labels. A URL alone carries no IDs to inspect.
function _check_join(rows, geo, key)
    foreach(identity, _table_ids(Tables.columns(rows), _data_key(key)))
    _check_geometry(geo, _geo_key(key))
end
_check_geometry(::AbstractString, key) = nothing
_check_geometry(geo, key) = foreach(identity, _identified(_features(geo), key))
function _check_geometry(c::CellBoxes, key)
    t = _cell_table(c)
    t === nothing || foreach(identity, _table_ids(t, key))
end

# `frame = :auto` measures cells by their boxes: all of them, or those `rows` names.
_measured(c::CellBoxes, what) = _cell_bounds(c, nothing, nothing, what)
_measured_rows(c::CellBoxes, o, what) = _cell_bounds(c, o.rows, o.key, what)
function _cell_bounds(c, rows, key, what)
    t = _cell_table(c)
    t === nothing && throw(ArgumentError(
        "choropleth: `frame = :auto` frames the map on $what, whose cells are given by address only ($(repr(c.boxes))), " *
        "so their bounds are not known here. Give the box table with its address, `cell_boxes(by_url(table, url))`, " *
        "or pass `frame` = the region's GeoJSON, a box you computed together with `frame_margin = 0`, or `frame = nothing`"))
    keep = rows === nothing ? nothing : Set(_table_ids(Tables.columns(rows), _data_key(key)))
    ids = keep === nothing ? nothing : collect(_table_ids(t, _geo_key(key)))
    w, s, e, n = Inf, Inf, -Inf, -Inf
    for (i, (bw, bs, be, bn)) in enumerate(zip(_edges(t)...))
        keep === nothing || ids[i] in keep || continue
        w, s, e, n = min(w, bw), min(s, bs), max(e, be), max(n, bn)
    end
    isfinite(w) || throw(ArgumentError("choropleth: `frame = :auto` frames the map on $what, but none of them has a box"))
    return Dict{String,Any}("type" => "Feature", "properties" => Dict{String,Any}(),
        "geometry" => Dict{String,Any}("type" => "MultiPoint", "coordinates" => [[w, s], [e, n]]))
end
_edges(t) = (Tables.getcolumn(t, :west), Tables.getcolumn(t, :south), Tables.getcolumn(t, :east), Tables.getcolumn(t, :north))

# How the regions are painted. `color = nothing` draws them all in the neutral
# grey; `stroke = :fill` strokes each in its own colour on the fill's scale (AoV's
# one `Color` scale reaches a mapped stroke), which leaves no hairline between
# adjacent cells, however fine the grid.
_stroke_key(stroke) = stroke
_stroke_key(stroke::Symbol) = Val(stroke)
_fixed_stroke(stroke) = (; stroke)
_fixed_stroke(::Val{s}) where {s} = (; stroke = s)
_fixed_stroke(::Val{:fill}) = (;)
_region_mapping(key, ::Nothing, stroke) = AoV.mapping(key)
_region_mapping(key, color, stroke) = AoV.mapping(key; color)
_region_mapping(key, color, ::Val{:fill}) = AoV.mapping(key; color, strokecolor = color)
_region_mapping(key, ::Nothing, ::Val{:fill}) = throw(ArgumentError(
    "choropleth: `stroke = :fill` strokes each region in its mapped colour, and `color = nothing` maps none; pass a stroke colour or `stroke = nothing`"))
_neutral_fill(::Nothing, grey) = (; color = grey)
_neutral_fill(color, grey) = (;)

# The neighbours' grey: translucent, so it reads as background on the light and
# the dark page alike (on white it is #d9d9d9).
const _CONTEXT_GREY = "rgba(128,128,128,0.3)"

_context_layer(c, proj; color, stroke, strokeWidth, clip) =
    _keyed_shapes(c, proj) * AoV.visual(; color, _context_stroke(_stroke_key(stroke), strokeWidth)..., clip...) * AoV.config(encoding = Dict("tooltip" => c.tooltip))

# A translucent fill stroked in its own colour doubles at every border, so beside
# a field drawn with `stroke = :fill` the neighbours have no stroke.
_context_stroke(stroke, strokeWidth) = (; _fixed_stroke(stroke)..., strokeWidth)
_context_stroke(::Val{:fill}, strokeWidth) = (; stroke = nothing, strokeWidth = 0)

# The outline is drawn unfilled (`fill = nothing`, Vega-Lite `fill: null`). A
# transparent fill, and even `filled = false` (Vega-Lite then fills it
# transparent to keep it interactive), would catch the hover and clicks meant
# for the regions under it.
_outlined(shapes, color, width, clip) =
    shapes * AoV.visual(; fill = nothing, _outline_stroke(color)..., strokeWidth = width, clip...) *
    AoV.config(encoding = Dict("tooltip" => nothing))

# The outline's stroke: a colour, or `:ink`, the page's text colour in light and
# dark mode (AoV's `color = :ink`, its `aov-ink` style). Vega-Lite paints a
# mark's colour on its stroke only when the mark is unfilled, so `:ink` sets
# `filled = false`; the explicit `fill = nothing` still keeps it from catching
# clicks (`filled = false` alone would fill it transparent).
_outline_stroke(color) = (; stroke = color)
_outline_stroke(color::Symbol) = _outline_stroke(Val(color))
_outline_stroke(::Val{:ink}) = (; filled = false, color = :ink)
_outline_stroke(::Val{c}) where {c} = (; stroke = string(c))
_outline_layer(o::NamedTuple, proj; color, width, clip) = _outlined(_keyed_shapes(o, proj), color, width, clip)
function _outline_layer(outline, proj; color, width, clip)
    feats = Any[Dict{String,Any}("type" => "Feature", "properties" => Dict{String,Any}("outline" => string(i)),
                                 "geometry" => f["geometry"]) for (i, f) in enumerate(_features(outline))]
    return _outlined(AoV.data((; outline = [string(i) for i in eachindex(feats)])) * AoV.mapping(:outline) *
                     AoV.geoshape(feats; projection = proj), color, width, clip)
end

# Signed area and first moments (area × centroid) of a ring, the vertices taken
# relative to the first one for precision.
function _ring_moments(ring)
    x0, y0 = Float64(ring[1][1]), Float64(ring[1][2])
    a = mx = my = 0.0
    n = length(ring)
    for i in 1:n
        p, q = ring[i], ring[mod1(i + 1, n)]
        xi, yi, xj, yj = p[1] - x0, p[2] - y0, q[1] - x0, q[2] - y0
        c = xi * yj - xj * yi
        a += c; mx += (xi + xj) * c; my += (yi + yj) * c
    end
    A = a / 2
    return A, mx / 6 + A * x0, my / 6 + A * y0
end

function _mean_position(g)
    sx = sy = 0.0; n = 0
    _coords(g) do x, y
        sx += x; sy += y; n += 1
    end
    return (sx / n, sy / n)
end

# The centroid of a polygon (outer ring minus holes, whatever their winding) and its area.
function _polygon_centroid(rings)
    area = mx = my = 0.0
    for (k, ring) in enumerate(rings)
        isempty(ring) && continue
        a, x, y = _ring_moments(ring)
        s = (k == 1 ? 1 : -1) * sign(a)
        area += s * a; mx += s * x; my += s * y
    end
    return area > 0 ? ((mx / area, my / area), area) : (_mean_position(rings), 0.0)
end

# Where a region's name goes: the centroid of its largest polygon.
_label_point(g::AbstractDict) = _label_point(Val(Symbol(g["type"])), g)
_label_point(::Val{:Point}, g) = (Float64(g["coordinates"][1]), Float64(g["coordinates"][2]))
_label_point(::Val{:Polygon}, g) = first(_polygon_centroid(g["coordinates"]))
function _label_point(::Val{:MultiPolygon}, g)
    isempty(g["coordinates"]) && return (NaN, NaN)
    cs = [_polygon_centroid(p) for p in g["coordinates"]]
    return first(cs[argmax(last.(cs))])
end
function _label_point(::Val, g)
    sx = sy = 0.0; n = 0
    _positions(g) do x, y
        sx += x; sy += y; n += 1
    end
    return (sx / n, sy / n)
end

# Each region's (lon, lat) label position, NaN where there is none: the
# centroid of its largest polygon in parsed geometry, or the app's columns.
_label_points(geo::Union{AbstractDict,AbstractVector}, key) =
    Dict(id => _label_point(f["geometry"]) for (id, f) in _identified(_features(geo), key)
         if get(f, "geometry", nothing) !== nothing)
_label_points(geo::AbstractString, key) = throw(ArgumentError(
    "choropleth: `labels` puts each name at its region's centroid, but the regions' geometry is given by address " *
    "($(repr(geo))), so it is not known here. Pass `label_at = (:lon, :lat)` columns of `values`, " *
    "or `label_at` = the regions' parsed GeoJSON (only the name points enter the spec)"))
# A cell's name goes at the centre of its box.
function _label_points(c::CellBoxes, key)
    t = _cell_table(c)
    t === nothing && throw(ArgumentError(
        "choropleth: `labels` puts each name at the centre of its cell, but the cells are given by address only " *
        "($(repr(c.boxes))), so their boxes are not known here. Give the box table with its address, " *
        "`cell_boxes(by_url(table, url))`, or pass `label_at = (:lon, :lat)` columns of `values`"))
    return Dict(id => ((w + e) / 2, (s + n) / 2) for (id, w, s, e, n) in zip(_table_ids(t, key), _edges(t)...))
end
_label_points(::Nothing, key) = throw(ArgumentError(
    "choropleth: names from a table of their own need `at`: `labels = (; rows, text, at = (:lon, :lat))` or `at` = their regions' GeoJSON"))
_label_points(at, key) = throw(ArgumentError("choropleth: `label_at` is `(:lon_column, :lat_column)`, GeoJSON or cell boxes; got $(repr(at))"))

_at_columns(at::Tuple) = at
_at_columns(at) = ()

function _label_positions(cols, at, geo, key, moved)
    explicit = at isa Tuple{Symbol,Symbol}
    ids = explicit && moved === nothing ? nothing : collect(_table_ids(cols, _data_key(key)))
    if explicit
        coord(c) = [missingish(v) ? NaN : Float64(v) for v in cols[c]]
        lon, lat = coord(at[1]), coord(at[2])
    else
        pts = _label_points(at === nothing ? geo : at, _geo_key(key))
        ps = [get(pts, id, (NaN, NaN)) for id in ids]
        lon, lat = first.(ps), last.(ps)
    end
    moved === nothing && return lon, lat

    # A shared move table can contain names from other levels. A move can
    # reposition a shape's name only if that shape supplied a starting point.
    seen = Dict{String,Any}()
    to = Dict(_checked_id!(seen, k, _data_key(key), "move", i) => (Float64(v[1]), Float64(v[2]))
              for (i, (k, v)) in enumerate(moved))
    for (i, id) in enumerate(ids)
        explicit || (isfinite(lon[i]) && isfinite(lat[i])) || continue
        haskey(to, id) && ((lon[i], lat[i]) = to[id])
    end
    return lon, lat
end

# Names on the coloured regions (`labels = :name`, a column of `values`), or on
# other regions from a table of their own (`labels = (; rows, text, at, key,
# moved, interactive, tooltip)`). A name lets hover, clicks and taps through to
# the map under it, so the reader reaches the cell or region there (on a fine
# field a name covers several cells). A name on its own region needs nothing
# else: the region under it gives the same row. Another level's names can be
# handles for their own rows instead (`interactive = true`), covering what lies
# under them.
_label_layers(values, geo, key, labels::Symbol, label_at, label_moved, tooltip; clip) =
    _name_layers(values, labels, label_at, geo, key, label_moved; clip)
function _label_layers(values, geo, key, l::NamedTuple, label_at, label_moved, tooltip; clip)
    label_at === nothing || throw(ArgumentError("choropleth: names from a table of their own are placed by its `at`; drop `label_at`"))
    label_moved === nothing || throw(ArgumentError("choropleth: names from a table of their own are moved by its `moved`; drop `label_moved`"))
    l = _fields(l, "labels", (:rows, :text, :at), (; key, tooltip = Any[], moved = nothing, interactive = false))
    return _name_layers(l.rows, l.text, l.at, nothing, l.key, l.moved; clip, handle = _name_handle(l.interactive, l.tooltip))
end
_label_layers(values, geo, key, l, label_at, label_moved, tooltip; clip) = throw(ArgumentError(
    "choropleth: `labels` is a column of `values` (`:name`) or `(; rows, text, at, key, moved, interactive, tooltip)`; got $(repr(l))"))

# What a name does with the pointer: `nothing` lets it through to the map under
# the name; a tooltip (possibly empty) makes the name a handle for its own row.
# A tooltip on names that let the pointer through would never show, so it is refused.
_no_tooltip(t) = t === nothing || (t isa AbstractVector && isempty(t))
_name_handle(interactive::Bool, tooltip) = interactive ? something(tooltip, Any[]) :
    _no_tooltip(tooltip) ? nothing : throw(ArgumentError(
        "choropleth: region names let hover, clicks and taps through to the map under them, so the `tooltip` in " *
        "`labels` would never show. Drop `tooltip`, or pass `interactive = true` to make the names handles for " *
        "their own rows (hover shows the tooltip, a click gives the row); they then cover what lies under them"))
_name_handle(interactive, tooltip) = throw(ArgumentError("choropleth: `interactive` in `labels` is `true` or `false`; got $(repr(interactive))"))

const _LABEL_FONT_SIZE = 11
const _LABEL_LINE_HEIGHT = 13   # Vega's line height: the font size plus 2
const _LABEL_PADDING = 2.5      # the 1.5 px halo and 1 px of air
const _LABEL_ABOVE = _LABEL_LINE_HEIGHT / 2 + _LABEL_PADDING   # how far every name reaches above its point
const _LABEL_MAX_MOVE = 24      # pixels: further, and a name lands on another region too often

# A letter's width in em, in bold sans-serif. A Vega-Lite spec cannot measure
# text, so this table stands in, set for the wide faces: of the 503 name lines
# of Germany's counties and states it is never short in the Arial class or Noto
# Sans (about 20 % wide) and short by at most 2 % in DejaVu Sans, which the
# padding covers.
_letter_em(c) = c in "iljI.,'’:;!|" ? 0.36 : c in "frt()-/ " ? 0.50 : c in "mwMW" ? 1.08 : isuppercase(c) ? 0.80 : 0.70

# How far a name reaches from its point on the map, in pixels, halo included: to
# either side, and downwards. Vega centres a name's first line on the point and
# sets the further lines below it, so only the way down grows with the lines.
function _label_extent(text)
    lines = split(text, '\n')
    width = maximum(l -> sum(_letter_em, l; init = 0.0), lines) * _LABEL_FONT_SIZE
    return (width / 2 + _LABEL_PADDING, (length(lines) - 1) * _LABEL_LINE_HEIGHT + _LABEL_ABOVE)
end

# On a framed map, what clips a name is its edge, and how far the map reaches
# beyond the frame depends on its width: known in the browser only, and changing
# with the divider. So the browser decides, from each name's extent. A name that
# would be cut moves inward just far enough to be whole. One that would have to
# move further than _LABEL_MAX_MOVE, or that is larger than the map, takes font
# size 0, which neither draws nor catches the mouse. Without that limit a long
# name whose point lies off the map travels up to its whole width, and on the 400
# counties of Germany 19 % of the moved names then ended outside their own region
# (at 24 px 5 %; of the names that do not move, 4 %). `moved` positions are treated
# like any other point.
const _LABEL_POINT = "scale('projection', [datum.label_lon, datum.label_lat])"
const _LABEL_DX = "clamp($_LABEL_POINT[0], datum.label_hw, width - datum.label_hw) - $_LABEL_POINT[0]"
const _LABEL_DY = "clamp($_LABEL_POINT[1], $_LABEL_ABOVE, height - datum.label_below) - $_LABEL_POINT[1]"
const _LABEL_SHOWN = string(
    "abs($_LABEL_DX) <= $_LABEL_MAX_MOVE && abs($_LABEL_DY) <= $_LABEL_MAX_MOVE && ",
    "2 * datum.label_hw <= width && $_LABEL_ABOVE + datum.label_below <= height")
_label_fit(::@NamedTuple{}) = (; fontsize = _LABEL_FONT_SIZE)
_label_fit(::NamedTuple) = (; fontSize = Dict("expr" => "$_LABEL_SHOWN ? $_LABEL_FONT_SIZE : 0"),
    dx = Dict("expr" => _LABEL_DX), dy = Dict("expr" => _LABEL_DY))
_passive(::Nothing) = (; inspectable = false)   # names that let the pointer through
_passive(handle) = (;)
_label_extents(texts, ::@NamedTuple{}) = (;)
function _label_extents(texts, ::NamedTuple)
    extents = _label_extent.(texts)
    return (; label_hw = first.(extents), label_below = last.(extents))
end

# Region names in dark type over a white halo (the same text stroked white
# beneath), legible on every fill; a double name breaks at its hyphen. With
# `handle = nothing` both layers are `inspectable = false`: AlgebraOfVega gives
# their marks Vega's `interactive: false`, so hover, tooltips, clicks, taps and
# hover links reach the cell or region under the name, as they pass an
# unfilled outline. A `handle` tooltip makes each name catch the pointer
# itself, carrying its own row and that tooltip.
function _name_layers(rows, text_col, at, geo, gk, moved; clip, handle = nothing)
    cols = Tables.columntable(rows)
    for c in (text_col, _at_columns(at)...)
        haskey(cols, c) || throw(ArgumentError("choropleth: no column :$c in the labelled rows (columns: $(join(keys(cols), ", ")))"))
    end
    lon, lat = _label_positions(cols, at, geo, gk, moved)
    keep = [i for i in eachindex(lon) if isfinite(lon[i]) && isfinite(lat[i]) && !missingish(cols[text_col][i])]
    texts = [replace(string(t), "-" => "-\n") for t in cols[text_col][keep]]
    rows = merge(map(c -> c[keep], cols),
                 (; label_lon = lon[keep], label_lat = lat[keep], label_text = texts),
                 _label_extents(texts, clip))
    text(; kw...) = AoV.visual(AoV.Makie.Text; font = :bold, align = (:center, :center),
                               lineBreak = "\n", _label_fit(clip)..., clip..., _passive(handle)..., kw...)
    base = AoV.data(rows) * AoV.mapping(:label_lon, :label_lat; text = :label_text)
    tip = AoV.config(encoding = Dict("tooltip" => handle))
    return base * text(; color = "#ffffff", stroke = "#ffffff", strokeWidth = 3, strokeOpacity = 0.85) * tip +
           base * text(; color = "#111111") * tip
end

# The colour legend of a numeric colour labels its values from 10.000 on as
# compact numbers in the units of HTMXObjects' `table_texts(lang)`, those of
# `de_compact`: Tsd., Mio., Mrd. or Bio. after a no-break space ("500 Tsd.",
# "1,5 Mio."), in English k, M, B or T ("500k", "1.5M"). The unit is picked again
# where rounding reaches the next one, with up to four significant digits so
# neighbouring ticks stay apart ("102,5 Tsd." between 102 and 103 Tsd. on a
# narrow scale). Below the texts' `compact_from` (10.000), a category, and a tick
# Vega leaves blank (a log scale labels only some ticks) keep Vega's own label,
# which the chart's locale already writes at the precision of the tick step.
# Vega-Lite reads `labelExpr` on the coloured layer's own legend, not from the
# config.
function _compact_legend_labels(lang)
    texts = table_texts(_lang(lang))
    units = _compact_units(texts)
    # From the largest unit down: a value is written in a unit from 999,95 of
    # the unit below on, where four significant digits there would read 1.000.
    labels = foldl(units[end-1:-1:1]; init = _legend_unit_label(units[end]...)) do rest, (e, unit)
        "abs(datum.value) >= $(10^e - 5 * 10^(e - 5)) ? $(_legend_unit_label(e, unit)) : " * rest
    end
    return "isNumber(datum.value) && datum.label !== '' && abs(datum.value) >= $(texts.compact_from - 0.5) ? (" *
           labels * ") : datum.label"
end

# A legend label in the unit 10^e: the value's four significant digits in the
# unit's text, `{number}` filled in ("{number} Tsd." is `format(…) + ' Tsd.'`).
function _legend_unit_label(e, unit)
    number = "format(datum.value / 1e$e, ',.4~r')"
    parts = split(unit, "{number}")
    terms = String[]
    for (i, part) in enumerate(parts)
        i > 1 && push!(terms, number)
        isempty(part) || push!(terms, _vega_string(part))
    end
    return join(terms, " + ")
end

# A text as a Vega expression's string literal.
_vega_string(s) = "'" * replace(s, "\\" => "\\\\", "'" => "\\'") * "'"

# The column a colour mapping (`:share`, `:share => "Anteil (%)"`, `:share => f => "…"`) reads.
_color_column(c::Pair) = _color_column(first(c))
_color_column(c::Symbol) = c
_color_column(c::AbstractString) = Symbol(c)

# Compact legend labels for a colour column of numbers (not of categories,
# dates or flags, whose legends keep their own labels).
_color_legend(values, ::Nothing, lang) = Dict{String,Any}()
function _color_legend(values, color, lang)
    col = Tables.getcolumn(Tables.columns(values), _color_column(color))
    all(v -> missingish(v) || (v isa Real && !(v isa Bool)), col) || return Dict{String,Any}()
    return Dict{String,Any}("color" => Dict("legend" => Dict("labelExpr" => _compact_legend_labels(lang))))
end

"""
    choropleth(values, geo; key=:AGS, color, tooltip=[], height=440,
               color_scale=(; colormap=:blues), geoshape_kw=(;), stroke="white",
               strokeWidth=0.75, marks=nothing,
               context=nothing, context_color="rgba(128,128,128,0.3)",
               outline=nothing, outline_color="#c0392b", outline_width=2.5,
               frame=:auto, frame_margin=0.12, labels=nothing, label_at=nothing,
               label_moved=nothing, lang=<the page's>)

Regions of `geo` (a GeoJSON FeatureCollection, or its address, which the
browser loads once) coloured by a column of `values`, joined on `key`. `color` is an AoV mapping pair such as
`:share => "Anteil (%)"`; `tooltip` lists Vega-Lite tooltip entries. The legend
sits below the map; a numeric colour's legend writes its values from 10.000 on
as compact numbers ("500 Tsd.", "1,5 Mio."; in English "500k", "1.5M"), labels
that would touch are dropped, and a label at either end of the gradient is
moved inside it, so the chart's edge never cuts one (AlgebraOfVega's lowering).
Clickable (`POINTER`), with numbers and dates in `lang`: German (`GERMAN`), or
English (`ENGLISH`). To
zoom, pass `geo_subset(geo, keys)` and the matching rows. `marks` adds layers
on the map, e.g. points at longitude/latitude (`mapping(:lon, :lat) * visual(Scatter)`);
a layer may carry its own `config(...)`, such as its own tooltip.

`color = nothing` colours no region: they are the map's neutral background, in
`context_color`, each still carrying its row, tooltip and click, for a map whose
data are its `marks` (`color_scale` then colours those).

`stroke = :fill` strokes each region in its own colour, on the fill's scale. Use
it for adjacent cells (a field on a grid or mesh): a canvas leaves a light
hairline between polygons drawn without a stroke, and on a fine grid those wash
out the colours. `context` then has no stroke. Otherwise `stroke` is one colour,
`:ink` or `nothing`.

A region among its neighbours:

- `context = (rows, geo)` (or `(; rows, geo, key = key, tooltip = [])`) draws
  the neighbouring regions in grey (`context_color`, translucent so it reads as
  background on the light and the dark page) below the coloured ones; a click
  on one gives its row.
- `outline` (GeoJSON, e.g. `geo_subset(level_geo, Set([k]))`, or like
  `context` `(rows, geo)` / `(; rows, geo, key = key)`, the rows naming the
  outlined regions) draws the selected region's border on top, unfilled, so
  it never catches the hover and clicks of the regions under it.
  `outline_color` is a colour, or `:ink`: the page's text colour in light and
  dark mode.
- `frame` is what the map is fitted to, with `frame_margin` around it
  (`frame_box`): with `context`, `:auto` frames on the outline (only the
  named regions for a keyed outline), or on all supplied `geo` without an
  outline. Without `context` it fits everything drawn. `nothing` always
  fits everything; a GeoJSON object frames on it. A framed map clips every
  layer at its edges, `marks` included. A geoshape layer in `marks` must use
  the same projection
  (`(; type = "mercator", fit = frame_box(...))`).
- `labels = :name` writes that column on each region, in dark type over a
  white halo, at the centroid of the region's largest polygon, or at
  `label_at = (:lon, :lat)` columns of `values`, or at the centroids in
  `label_at` = a GeoJSON. `labels = (; rows, text, at, key = key, moved = nothing,
  interactive = false, tooltip = [])` writes the names of other regions
  (another level) from a table of their own, `at` being its `(:lon, :lat)`
  columns or their regions' GeoJSON. Names let hover, clicks and taps through
  to the map under them, so the reader reaches the cell or region there.
  `interactive = true` makes another level's names handles for their own rows
  instead: hovering one shows `tooltip`, a click gives its row, and the name
  covers what lies under it. A `tooltip` without `interactive = true` would
  never show and is an `ArgumentError`.
  Two names that collide: `moved = Dict(region_key => (lon, lat))` in that
  table's keywords, or `label_moved` with `labels = :name`, places those names
  there and leaves the others at their centroids. A move needs a finite
  starting point from the shape or cell box. Use explicit coordinate columns
  for independent labels. Unused keys are ignored, so one table serves
  every level. On a framed map a name that would
  be cut at the map's edge moves inward just far enough to be whole, at every
  width; one that would have to move more than 24 px is not drawn.

Geometry by address (`geo`, `context`'s and `outline`'s `geo`) keeps every
page and fragment free of it; only rows, the frame box and name points enter
the spec. What needs coordinates on the server then comes from the app:
`frame` (a GeoJSON of the region, or a box with `frame_margin = 0`) when
`context` is drawn, and `label_at` for `labels`.

Every map pans and zooms, at every level (AlgebraOfVega's map pan and zoom):
the mouse wheel zooms around the pointer, a drag pans, two fingers pinch and
move it on a touch screen, and a "Zoom zurücksetzen" button ("Reset zoom";
`captioned`'s `lang`) brings back the fitted view. Every layer moves with the
map, and names stay fitted to its edge.
A drag is no click, so a pan never drills down through `chart_click_script`.
The spec carries no params of its own, which would keep the map still.

Grid cells that are longitude/latitude boxes draw about twice as fast as boxes
than as polygons: pass `cell_boxes(boxes)` wherever a `geo` goes (`geo`,
`context`'s and a keyed `outline`'s), with `boxes` the table `cell_box_table`
writes, `by_url(table, url)`, or its address.
"""
function choropleth(values, geo; key = :AGS, color, tooltip = Any[], height = 440,
                    color_scale = (; colormap = :blues), geoshape_kw = (;),
                    stroke = "white", strokeWidth = 0.75, marks = nothing,
                    context = nothing, context_color = _CONTEXT_GREY,
                    outline = nothing, outline_color = "#c0392b", outline_width = 2.5,
                    frame = :auto, frame_margin = 0.12, labels = nothing, label_at = nothing, label_moved = nothing,
                    lang = _page_lang())
    ctx = _context(context, key)
    outline = _outline(outline, key)
    join_key = something(get(geoshape_kw, :key, nothing), key)
    _check_join(values, geo, join_key)
    target = _frame_target(frame, geo, ctx, outline)
    proj = get(geoshape_kw, :projection, :mercator)
    target === nothing || (proj = _with_fit(proj, frame_box(target; margin = frame_margin)))
    clip = target === nothing ? (;) : (; clip = true)
    polygons = AoV.data(values) * _region_mapping(key, color, _stroke_key(stroke)) * _regions(geo; merge(geoshape_kw, (; projection = proj))...) *
               AoV.visual(; _neutral_fill(color, context_color)..., _fixed_stroke(_stroke_key(stroke))..., strokeWidth, clip...) *
               AoV.config(encoding = merge(Dict{String,Any}("tooltip" => tooltip), _color_legend(values, color, lang)))
    layers = ctx === nothing ? polygons : _context_layer(ctx, proj; color = context_color, stroke, strokeWidth, clip) + polygons
    outline === nothing || (layers = layers + _outline_layer(outline, proj; color = outline_color, width = outline_width, clip))
    labels === nothing || (layers = layers + _label_layers(values, geo, join_key, labels, label_at, label_moved, tooltip; clip))
    marks === nothing || (layers = layers + (isempty(clip) ? marks : marks * AoV.visual(; clip...)))
    # A colour legend's labels that would touch are dropped (`labelOverlap`),
    # keeping at least 8 px between the ones shown.
    return layers * AoV.config(height = height, scales = AoV.scales(Color = color_scale),
                               config = Dict("legend" => Dict("orient" => "bottom", "titleLimit" => 0,
                                                              "gradientLength" => 260, "labelOverlap" => "greedy",
                                                              "labelSeparation" => 8))) * POINTER * _chart_locale(lang)
end

"""
    ranking(values; label, value, xlabel, ylabel, tooltip=[], lang=<the page's>)

Dot ranking of regions by `value` (one row per region, highest first): the
friendly companion of a choropleth. Clickable (`POINTER`), with numbers in
`lang` (German or English). Accepts row and column Tables.jl sources, including
`AlgebraOfVega.by_url` tables; the plot keeps the supplied data address.
"""
function ranking(values; label, value, xlabel, ylabel, tooltip = Any[], color = "#2a78d6", lang = _page_lang())
    cols = Tables.columns(values)
    labels = collect(Tables.getcolumn(cols, label))
    order = labels[sortperm(collect(Tables.getcolumn(cols, value)); rev = true, by = v -> missingish(v) ? -Inf : v)]
    return AoV.data(values) * AoV.mapping(value => xlabel, y = label => ylabel) *
           AoV.visual(AoV.Makie.Scatter; color, markersize = 9) *
           AoV.config(height = 22 * length(labels) + 40,
                      encoding = Dict("y" => Dict("sort" => order), "tooltip" => tooltip)) * POINTER * _chart_locale(lang)
end

# --- Funnel plot ------------------------------------------------------------------

"""
    funnel_limits(pooled, exposure; level = 0.95, model = :poisson) -> (lo, hi)

The range around the `pooled` rate that a unit with this `exposure` reaches by
chance alone with probability `level` (normal approximation; `z` is the
two-sided normal quantile of `level`: 1.96 for 0.95, 3.09 for 0.998).

- `model = :poisson`: a rate of events per unit of exposure (complaints per
  child and quarter, cases per inhabitant and year).
  `pooled ± z·√(pooled / exposure)`, the lower limit at least 0.
- `model = :binomial`: a share of `exposure` trials (the share of children, of
  firms). `pooled ± z·√(pooled·(1 − pooled) / exposure)`, both limits within
  0 and 1.

A unit whose own rate lies outside the limits at its own exposure is unusual
at that level (`funnel` draws the limits as curves). The limits count chance
alone (no overdispersion term): where units differ for real reasons and the
exposures are large (whole regions with 100.000 inhabitants), most units lie
outside them.
"""
function funnel_limits(pooled, exposure; level = 0.95, model = :poisson)
    z = _funnel_z(level)
    exposure > 0 || throw(ArgumentError("funnel_limits: exposure must be positive; got $exposure"))
    if model === :poisson
        pooled >= 0 || throw(ArgumentError("funnel_limits: a Poisson rate is at least 0; got pooled = $pooled"))
        half = z * sqrt(pooled / exposure)
        return (max(pooled - half, 0.0), pooled + half)
    elseif model === :binomial
        0 <= pooled <= 1 || throw(ArgumentError("funnel_limits: a binomial share lies within 0 and 1; got pooled = $pooled"))
        half = z * sqrt(pooled * (1 - pooled) / exposure)
        return (max(pooled - half, 0.0), min(pooled + half, 1.0))
    end
    throw(ArgumentError("funnel_limits: model is :poisson or :binomial; got $(repr(model))"))
end

function _funnel_z(level)
    0 < level < 1 || throw(ArgumentError("a funnel limit's level is a probability between 0 and 1 " *
                                         "(0.95, 0.998); got $level"))
    return sqrt(2) * SpecialFunctions.erfinv(level)
end

# "95", "99,8" ("99.8" in English): a level as a percentage without trailing zeros.
function _level_text(level, lang)
    text = rstrip(rstrip(de_number(100 * level; digits = 3), '0'), ',')
    return _lang(lang) === :de ? text : replace(text, ',' => '.')
end

_field_title(f::Pair) = (first(f), string(last(f)))
_field_title(f) = (f, string(f))

const _FUNNEL_DASHES = (:dash, :dot, :dashdot, :dashdotdot)
const _FUNNEL_GREY = "#9a9a9a"
const _FUNNEL_COLORS = ("#8a8985", "#2a78d6")   # observed, estimate (ranking's blue)

"""
    funnel(values; exposure, rate, label, xlabel, ylabel, estimate = nothing,
           pooled = nothing, limits = (0.95, 0.998), model = :poisson, periods = 1,
           per = 1, lang = <the page's>, series = ("beobachtet", "Schätzung"),
           digits = 1, tooltip = [], height = 420)

Funnel plot: each unit's (a region's, a facility's) `rate` over its
`exposure`, between the control limits around the pooled rate. A small unit's
rate varies more by chance alone, so the limits form a funnel that narrows
to the right, and only a unit outside it is unusual. `values` has one row per
unit; `exposure` (horizontal axis), `rate` and `label` name its columns.

- `rate` is per one unit of exposure (`events / exposure`), as are `pooled` and
  `estimate`. `per = 100` shows every rate per 100 (the axis, tooltips and
  limits): complaints per 100 children.
- `label` is the unit's name in the tooltip: a column, or `column => title`
  (`:name => "Einrichtung"`).
- `limits` are the levels of the limit curves (dashed, dotted, …), from
  `funnel_limits` with `model` (`:poisson` for a rate of events, `:binomial`
  for a share). `pooled` is the rate they are centred on, drawn as a solid
  line; by default the exposure-weighted mean of `rate` over the drawn rows.
- `periods`: how much exposure one unit on the horizontal axis carries. A rate
  per child and quarter over four quarters, plotted over the children, has
  `periods = 4`, and the limits at `n` children are those of `4n`
  child-quarters.
- `estimate` (optional) is a column of model estimates, such as a shrunk
  (Bayes) median. Each unit is then drawn twice, its observed rate as an open
  dot and its estimate as a filled one, joined by a bar, and `series` names
  the two in the legend and tooltip (in English "observed" and "estimate").
- The tooltip shows the label, exposure, observed rate and estimate (`digits`
  decimals); `tooltip` adds entries after these (fields of `values`).
- A row without its exposure or rate is not drawn; an exposure of 0 or less is
  an `ArgumentError`.

Every column of `values` stays on its dots, so a click (`chart_click_script`)
gets the unit's own row. Clickable (`POINTER`). Its numbers and its own words
(the limit lines, "Linie", "Gesamt") are in `lang`, German or English.
"""
function funnel(values; exposure, rate, label, xlabel, ylabel, estimate = nothing, pooled = nothing,
                limits = (0.95, 0.998), model = :poisson, periods = 1, per = 1, lang = _page_lang(),
                series = _texts(lang).funnel_series, digits = 1, tooltip = Any[], height = 420)
    words = _texts(lang)
    cols = Tables.columntable(values)
    label_col, label_title = _field_title(label)
    xs, ys = cols[exposure], cols[rate]
    est = estimate === nothing ? nothing : cols[estimate]
    keep = [i for i in eachindex(xs) if !missingish(xs[i]) && !missingish(ys[i])]
    isempty(keep) && throw(ArgumentError("funnel: no row has both `$exposure` and `$rate`"))
    for i in keep
        xs[i] > 0 || throw(ArgumentError("funnel: an exposure must be positive; row $i of `$exposure` is $(xs[i])"))
    end
    periods > 0 || throw(ArgumentError("funnel: periods must be positive; got $periods"))
    length(series) == 2 || throw(ArgumentError("funnel: series names the observed rate and the estimate; got $(repr(series))"))
    p = pooled === nothing ? sum(ys[i] * xs[i] for i in keep) / sum(xs[i] for i in keep) : pooled

    base = map(c -> identity.(c[keep]), cols)
    x = Float64.(xs[keep])
    observed = per .* Float64.(ys[keep])
    estimated = est === nothing ? nothing : [missingish(v) ? missing : per * Float64(v) for v in est[keep]]
    fmt = ",.$(digits)f"
    X, Y = :funnel_x => xlabel, :funnel_y => ylabel

    # The limit curves on a geometric grid, so they stay smooth where they bend
    # most (the small units), and the pooled rate as a line along them.
    grid = exp.(range(log(0.9 * minimum(x)), log(1.05 * maximum(x)); length = 100))
    line_tip = AoV.config(encoding = Dict("tooltip" => Any[
        Dict("field" => "funnel_line", "title" => words.funnel_line),
        Dict("field" => "funnel_x", "title" => xlabel, "format" => ",~f"),
        Dict("field" => "funnel_y", "title" => ylabel, "format" => fmt)]))
    layers = nothing
    add(l) = (layers = layers === nothing ? l : layers + l)
    for (k, level) in enumerate(sort(collect(limits); rev = true))
        bounds = [funnel_limits(p, g * periods; level, model) for g in grid]
        lower, upper = (_fill(t, :level => _level_text(level, lang)) for t in words.funnel_limits)
        table = (; funnel_x = vcat(grid, grid), funnel_y = per .* vcat(first.(bounds), last.(bounds)),
                   funnel_line = vcat(fill(lower, length(grid)), fill(upper, length(grid))))
        dash = _FUNNEL_DASHES[mod1(length(limits) - k + 1, length(_FUNNEL_DASHES))]
        add(AoV.data(table) * AoV.mapping(X, Y; group = :funnel_line) *
            AoV.visual(AoV.Makie.Lines; color = _FUNNEL_GREY, linestyle = dash) * line_tip)
    end
    mean_line = (; funnel_x = [first(grid), last(grid)], funnel_y = fill(per * p, 2), funnel_line = fill(words.funnel_pooled, 2))
    add(AoV.data(mean_line) * AoV.mapping(X, Y) * AoV.visual(AoV.Makie.Lines; color = _FUNNEL_GREY) * line_tip)

    point_tip = AoV.config(encoding = Dict("tooltip" => Any[
        Dict("field" => string(label_col), "title" => label_title),
        Dict("field" => "funnel_x", "title" => xlabel, "format" => ",~f"),
        Dict("field" => "funnel_observed", "title" => series[1], "format" => fmt),
        (estimated === nothing ? () : (Dict("field" => "funnel_estimate", "title" => series[2], "format" => fmt),))...,
        tooltip...]))
    points(y, name, rows = eachindex(x)) = merge(map(c -> c[rows], base),
        (; funnel_x = x[rows], funnel_y = identity.(y[rows]), funnel_series = fill(name, length(rows)), funnel_observed = observed[rows],
           (estimated === nothing ? (;) : (; funnel_estimate = identity.(estimated[rows])))...))
    if estimated === nothing
        add(AoV.data(points(observed, series[1])) * AoV.mapping(X, Y) *
            AoV.visual(AoV.Makie.Scatter; color = last(_FUNNEL_COLORS), markersize = 8) * point_tip)
        return layers * AoV.config(; height) * POINTER * _chart_locale(lang)
    end
    has = findall(!ismissing, estimated)
    shown = Float64.(estimated[has])
    bars = merge(points(estimated, series[2], has),
                 (; funnel_lo = min.(observed[has], shown), funnel_hi = max.(observed[has], shown)))
    color = :funnel_series => ""
    add(AoV.data(bars) * AoV.mapping(X, :funnel_lo => ylabel, :funnel_hi) *
        AoV.visual(AoV.Makie.Rangebars; color = "#b7d3f6") * point_tip)
    add(AoV.data(points(observed, series[1])) * AoV.mapping(X, Y; color) *
        AoV.visual(AoV.Makie.Scatter; filled = false, markersize = 8) * point_tip)
    add(AoV.data(points(estimated, series[2], has)) * AoV.mapping(X, Y; color) *
        AoV.visual(AoV.Makie.Scatter; markersize = 8) * point_tip)
    return layers * AoV.config(; height, config = Dict("legend" => Dict("orient" => "top")),
                               scales = AoV.scales(Color = (; categories = collect(series), palette = collect(_FUNNEL_COLORS)))) *
           POINTER * _chart_locale(lang)
end

"""
    zoom_links(entries; target, label, class="region-explorer-zoom", collapse_above=nothing)

In-place zoom controls for a map: one `hx-get` link per entry, swapping the
entry's `url` into its `target` (default: the `target` keyword). Each entry is
a named tuple `(; key, text, url, page, target=nothing, table=nothing, q=nothing, current=false)`.

`page` is the address of the whole page at that level (e.g.
`base * "/?region=01058"`), which the app's page route renders. The link
points there and pushes it into the address bar when it zooms, so reload, a
shared URL, a new tab and Back reach the level, while a click still swaps in
place. `page = nothing` gives a link that only swaps in place; an entry
without `page` is an `ArgumentError`. With `table`, the link also sets that
table's search to `q` (`""` clears it). `current = true` marks the link
`aria-current` (the level or metric shown).

Links carry `data-region-zoom=key`, so a chart click can trigger the same link
(`chart_click_script` action `zoom`). They are plain `hx-get` links, so a
`record!` static export rewrites them to the recorded fragments. More than
`collapse_above` entries fold into a `<details>` named by `label` and the count.
"""
function zoom_links(entries; target, label, class = "region-explorer-zoom", collapse_above = nothing)
    links = Any[]
    for (i, e) in enumerate(entries)
        i > 1 && push!(links, " · ")
        push!(links, _zoom_link(e, target))
    end
    if collapse_above !== nothing && length(entries) > collapse_above
        return h.details(class = class)(h.summary(string(rstrip(label, ':'), " (", length(entries), ")")), h.p(links...))
    end
    return h.p(class = class)(h.small(label), " ", links...)
end

"One `zoom_links` link on its own, e.g. inside a detail fragment."
zoom_link(e; target) = _zoom_link(e, target)

"""
    switch_pills(entries; target, label, class="region-explorer-switch")

A switch among a few mutually exclusive views of a region (a measure, a map
level, a year, a section): `label`, then one pill per entry. Entries are
`zoom_links` entries. The one with `current = true` is the view shown: a
filled pill that is no link (`aria-current`), so it needs no `page`. Every
other pill is a zoom link, so a pick swaps in place and pushes its `page`
like any zoom (`page = nothing` swaps only). An entry's `url` and `page`
keep what the other switches show and change only what this one switches.
At most one entry is current. The pills wrap in a narrow column.
"""
function switch_pills(entries; target, label, class = "region-explorer-switch")
    count(e -> get(e, :current, false), entries) <= 1 || throw(ArgumentError(
        "switch_pills \"$label\": more than one entry has `current = true`; a switch shows one view"))
    pills = Any[]
    for e in entries
        push!(pills, " ", get(e, :current, false) ? h.span(e.text; aria_current = "true") : _zoom_link(e, target))
    end
    return h.p(class = class)(h.small(label), pills...)
end

# htmx cancels the browser's own navigation on a plain click of an `hx-get`
# link, so `href` serves the new tab and the reload only.
function _zoom_link(e, target)
    haskey(e, :page) || throw(ArgumentError("zoom link entry \"$(e.key)\" has no `page`: give it the " *
        "address of the page at that level, or `page = nothing` for a link that only swaps in place"))
    attrs = (; href = something(e.page, "#"), hx_get = e.url,
             hx_target = something(get(e, :target, nothing), target), hx_swap = "innerHTML",
             data_region_zoom = e.key)
    e.page === nothing || (attrs = merge(attrs, (; hx_push_url = e.page)))
    get(e, :current, false) && (attrs = merge(attrs, (; aria_current = "true")))
    if get(e, :table, nothing) !== nothing
        attrs = merge(attrs, (; data_region_action = "{\"table\":" * _js_string(e.table) *
            ",\"q\":" * _js_string(something(get(e, :q, nothing), "")) * "}"))
    end
    return h.a(e.text; attrs...)
end

"""
    breadcrumb(entries; target)

Where the map stands, e.g. Deutschland › Schleswig-Holstein › Neumünster.
Entries are `zoom_links` entries; all but the last are links that zoom back
out in place (each with its `page`), the last is the current region.
"""
breadcrumb(entries; target) = h.nav(aria_label = "breadcrumb", class = "region-explorer-breadcrumb")(
    h.ul((h.li(i == length(entries) ? h.strong(e.text) : _zoom_link(e, target))
          for (i, e) in enumerate(entries))...))

# JSON strings for action attributes and script literals. JSON owns control
# character escaping; escaping '<' also keeps a route id from closing an HTML
# script element. The two Unicode separators stay safe in JavaScript strings.
_js_string(s) = replace(AoV.JSON.json(string(s)), '<' => "\\u003c", '\u2028' => "\\u2028", '\u2029' => "\\u2029")

# --- Chart clicks: update the table in place --------------------------------------

"""
    TOUCH_HINT

How a clickable chart works on a touch screen, in German: a tap shows a mark's
tooltip, a long press is the click (AlgebraOfVega's touch input, which writes
no hint of its own). Put it in the chart's caption beside your sentence about
what a click does. `touch_hint()` is the same in the page's language.
"""
const TOUCH_HINT = _TEXTS.de.touch_hint

"""
    touch_hint(; lang = <the page's>)

`TOUCH_HINT` in `lang`: "Auf dem Touchscreen: Tippen zeigt, langes Drücken
klickt." in German, "On a touch screen: tap to show, long-press to click." in
English. `lang` is a keyword, as for every other function that writes words;
`touch_hint(lang)` (RegionExplorer 0.1.20's spelling) is the same.
"""
touch_hint(; lang = _page_lang()) = _texts(lang).touch_hint
touch_hint(lang) = touch_hint(; lang)

"""
    chart_click_script(routes) -> String

Wire AoV chart clicks to in-page actions; nothing scrolls. `routes` maps a
plot id to a JS function `function(d){ ... }` that receives the clicked mark's
row (AoV's `aov:click` event, `event.detail.datum`; a map region gives its
table row) and returns an action object (or nothing):

- `zoom: key`: click the first `zoom_links` link with `data-region-zoom=key`
  (zoom the map, adding one history entry; the link applies its own table
  search);
- `table: '#id', q: 'text'`: set that table's search (`htmxoTableSearch`);
- `open: key`: expand the master row of leaf `key` in place (lazy detail
  included), within `table` when given.

`window.regionExplorerAct(action)` runs the same actions from a link. A link's
table search applies only when the link swaps in place, not when the browser
opens its page (Ctrl/Cmd-click). The script may sit in the page body: running
it again (Back restores the body) updates the routes without adding listeners.
"""
function chart_click_script(routes::AbstractDict)
    entries = join(["  routes[" * _js_string(k) * "] = " * v * ";" for (k, v) in routes], "\n")
    return """
(function(){
  var installed = window.regionExplorerRoutes;
  var routes = installed || (window.regionExplorerRoutes = Object.create(null));
$(entries)
  if(installed) return;
  function esc(s){ return (window.CSS && CSS.escape) ? CSS.escape(String(s)) : String(s); }
  function openRow(table, key){
    var sel = 'tr[data-htmxo-leaf="' + esc(key) + '"]';
    var root = table ? document.querySelector(table) : document;
    var r = root && (root.querySelector(sel) || (table ?
            root.querySelector('[id="' + esc('row-' + key) + '"]') : document.getElementById('row-' + key)));
    if(!r || r.getAttribute('aria-expanded') === 'true') return;
    var b = r.querySelector('button[aria-controls]'); (b || r).click();
  }
  function act(a){
    if(!a) return;
    if(a.zoom != null){
      var z = document.querySelector('[data-region-zoom="' + esc(a.zoom) + '"]'); if(z) z.click();
    }
    if(a.table && a.q != null && window.htmxoTableSearch) htmxoTableSearch(a.table, a.q);
    if(a.open != null) openRow(a.table, a.open);
  }
  window.regionExplorerAct = act;
  document.addEventListener('click', function(e){
    var el = e.target.closest && e.target.closest('[data-region-action]'); if(!el) return;
    if(el.matches('a[href]:not([href="#"])') && !e.defaultPrevented) return;   // the browser opens the page
    var a = JSON.parse(el.getAttribute('data-region-action'));
    a.zoom = null; act(a);
  });
  document.addEventListener('aov:click', function(e){
    var route = routes[e.detail.id];
    if(route) act(route(e.detail.datum));
  });
})();
"""
end

# --- The explorer table -------------------------------------------------------------

"""
    Column(label; cell, value=nothing, help=nothing, summary=nothing, sort_keys=())

One column of an `explorer_table`. `cell(row)` renders the row's content (a
string, a node or a tuple of them); `value(row)` is the number the cell stands
for. A column with a `value` sorts by it, writes it into the table's ⬇ CSV as
an exact number (`0.123`, not `12,3 %`; an empty field when missing) and is
right-aligned (`numcell`); without one it sorts and exports its text. `summary`
is the column's value in a group row, an HTMXObjects `ColumnSummary` (`:sum`,
`:mean`, `:ratio`, …) that the browser recomputes for every grouping. `help`
explains the column in its header (ⓘ).

`sort_keys` gives a cell that combines several quantities (an estimate with its
interval, `estimate_lines`: `440 Tsd.` over `(410–480 Tsd.)`) several sort orders, picked from a `▾`
menu in the header: `name => row -> value` pairs, at least two, the first the
column's default, or HTMXObjects' `interval_sort_keys(est, lo, hi; texts)` for
the estimate, both bounds and the interval's width. The table writes each
row's values on its cell, so such a column has no `value`.
"""
struct Column
    label::String
    cell::Function
    value::Union{Nothing,Function}
    help::Union{Nothing,String}
    summary::Union{Nothing,HTMXObjects.ColumnSummary}
    sort_keys::Vector{Pair{String,Any}}
end

function Column(label; cell, value = nothing, help = nothing, summary = nothing, sort_keys = ())
    # HTMXObjects checks the keys (at least two named orders); only a column that has
    # them needs an HTMXObjects with `sort_keys`.
    keys = isempty(sort_keys) ? Pair{String,Any}[] : HTMXObjects.ColumnSpec(label; sort_keys).sort_keys
    any(k -> last(k) === nothing, keys) && throw(ArgumentError(string("Column(", repr(label),
        "): explorer_table computes each cell's sort values, so every sort key needs its function, ",
        "`name => row -> value` or `interval_sort_keys(est, lo, hi; texts)`")))
    isempty(keys) || value === nothing || throw(ArgumentError(string("Column(", repr(label),
        "): `sort_keys` gives the column's sort values (the first key is its default order); drop `value`")))
    return Column(label, cell, value, help, summary, keys)
end

_header(c::Column) = c.help === nothing && isempty(c.sort_keys) ? c.label :
    isempty(c.sort_keys) ? HTMXObjects.ColumnSpec(c.label; help = c.help) :
    HTMXObjects.ColumnSpec(c.label; help = c.help, sort_keys = c.sort_keys)
_td(content, v) = v === nothing ? h.td(_splat(content)...) : numcell(content, v)
_cell(c::Column, r) = _td(c.cell(r), c.value === nothing ? nothing : c.value(r))

"""
    explorer_table(rows; columns, key, id, detail_url, groupings=nothing, group_by=nothing,
                   lang=<the page's>, texts=table_texts(lang), kw...)

One sortable, searchable master/detail table over `rows`, its columns given
as `Column`s. Every leaf opens its detail in place from `detail_url(row)`
(drill-down is always there), the leaf label being the toggle. With
`groupings` (`name => row -> key` pairs, `nothing` for the flat view) the
reader regroups in the browser, with no request, so a `record!` static bundle
regroups too; group rows show the key, the count and each column's `summary`.
The table's own words (search, sort menus, group rows) are HTMXObjects'
`table_texts` in `lang`, German or English.
Other keywords forward to `master_detail_table` (`initially_open`,
`search_query`, …).
"""
function explorer_table(rows; columns::AbstractVector{Column}, key, id, detail_url,
                        groupings = nothing, group_by = nothing, lang = _page_lang(),
                        texts = HTMXObjects.table_texts(_lang(lang)), kw...)
    headers = Any[_header(c) for c in columns]
    master = r -> Tuple(_cell(c, r) for c in columns)
    grouped = groupings === nothing ? (;) : (; groupings, group_by,
        group_summary = [c.label => c.summary for c in columns if c.summary !== nothing])
    return HTMXObjects.master_detail_table(headers, rows; key, master, detail_url, id, texts,
        searchable = true, detail_toggle = :label, grouped..., kw...)
end

# --- Map-left, view-right layout --------------------------------------------------

# The layout modes' keys, in the order of the texts' `modes`; the script and the
# remembered choice use the keys, whatever the page's language.
const _LAYOUT_MODES = ("karte", "beides", "ansicht")

"""
    explorer_layout(body; id, lang=<the page's>, label="Anzeige:", url=nothing, url_params=(;))

The persistent frame of a region explorer: three toggle buttons, drawn as
`switch_pills`, to show only the map, both, or only the view ("Nur Karte",
"Karte und Ansicht", "Nur Ansicht" after `label`; in English "Show:", "Map
only", "Map and view", "View only"), and the zoom target `id` holding `body`
(`region_body`). The split and the mode are
remembered per browser; a zoom swaps the body only, so they survive it, and
the window stays where it is.

`url_params` (HTMXObjects' declaration of the address parameters the zoom
target shows: the level, e.g. `url_params(region = key => :key; values =
(region = all_keys,))`, and what a `switch_pills` switches) and `url` (the
fragment route that renders them from those request parameters, e.g.
`base * "/region"` answering `/region?key=01`) let the address choose the view
in the browser: when the page opens with other values in its address than it
was rendered for, the zoom target loads them. In a static bundle, whose page
file always holds the view it was exported at, a reload, a new tab or a shared
link of a deeper level then shows that level.
"""
function explorer_layout(body; id, lang = _page_lang(), label = _texts(lang).display, url = nothing, url_params = (;))
    isempty(url_params) == (url === nothing) || throw(ArgumentError("explorer_layout: give `url` and " *
        "`url_params` together: the level the address names loads from `url` with the declared parameter"))
    level = url === nothing ? (;) : (; hx_get = url, hx_trigger = "none", url_params...)
    return h.div(class = "region-explorer", data_region_layout = "beides")(
        h.p(class = "region-explorer-modes")(h.small(label), " ",
            (h.button(text; type = "button", aria_pressed = mode == "beides" ? "true" : "false",
                      data_region_mode = mode) for (mode, text) in zip(_LAYOUT_MODES, _texts(lang).modes))...),
        h.div(; id, class = "region-explorer-body", level...)(body))
end

# The map's share of the grid's width, in percent: where it starts and how far
# the divider moves it. The markup carries them, so the grid's style and the
# script read one source.
const _SPLIT_START, _SPLIT_MIN, _SPLIT_MAX = 42, 20, 80

"""
    region_body(map, view; nav=(), view_id="region-explorer-view", lang=<the page's>)

One region's content: `nav` (breadcrumb, zoom links) above the map on the left
and `view` (usually an HTMXObjects `tabset`) on the right, with a divider you
drag sideways, or focus and move with ←/→ (Home and End: the map's smallest and
largest share). It is a window splitter to assistive technology: its value is
the map's share of the width, kept current as it moves and across a zoom, named
in `lang` ("Karte 42 %", in English "Map 42%").
`view_id` is the target for swapping the view alone (a Kita picked on the map),
leaving the map as it is. Outside `explorer_layout` (a zoom route opened as a
page) it keeps the same layout at the default split, so the map, which stays in
view while the page scrolls, never covers the view.

In a window at most 600 px wide (a phone held upright) the map stands above the
view instead, both the full width, without the divider, and the map scrolls
with the page. Wider windows, a phone's desktop view (980 px) among them, keep
the two columns.
"""
function region_body(map, view; nav = (), view_id = "region-explorer-view", lang = _page_lang())
    words = _texts(lang)
    return h.div(class = "region-explorer-region")(
        nav...,
        h.div(class = "region-explorer-grid")(
            h.div(class = "region-explorer-map")(map),
            h.div(class = "region-explorer-divider", role = "separator", aria_orientation = "vertical",
                  aria_label = words.divider, tabindex = "0",
                  aria_valuenow = string(_SPLIT_START), aria_valuemin = string(_SPLIT_MIN),
                  aria_valuemax = string(_SPLIT_MAX), aria_valuetext = _fill(words.divider_value, :pct => _SPLIT_START)),
            h.div(id = view_id, class = "region-explorer-view")(view)))
end

# A `kpi_row` fits as many tiles side by side as are at least 220 px wide; a
# tile in it drops Pico's article margin, the grid's gap spaces them. A
# `simulated_badge` is a pill with an amber border, its text in the colour
# around it (in a table row's label button Pico makes that the inverse colour).
# Every `kpi_row` carries these rules itself, so key figures look
# the same on a page without `explorer_assets()` (snag regionexplorer-k-b336312e).
const _KPI_CSS = """
.region-explorer-kpis{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(220px,100%),1fr));gap:1rem;margin:1rem 0}
.region-explorer-kpis>.region-explorer-kpi{margin:0}
.region-explorer-kpi>p{font-size:1.4rem;margin:.2rem 0}
.region-explorer-sim{display:inline-block;font-size:.7em;font-weight:600;vertical-align:middle;padding:.1em .6em;border-radius:1em;border:1px solid #fab219;color:inherit;white-space:nowrap}
"""

# The layout modes and `switch_pills` share one pill look. The shown view is
# filled in the text colour (Pico's contrast tokens, which Pico does not rewrite
# on a button), never in Pico's primary blue (user direction 0zg2xyu).
# Nothing in the zoom target is a scroll anchor: a map's script in a swapped-in
# body lays the page out while the new body still sits above the old one, and
# the browser would scroll down by the new body's height to keep an old row in
# place. An `estimate_lines` cell puts its interval under the estimate by CSS,
# not a `<br>`, so the table's search and CSV read the cell as one line; neither
# part breaks inside (a narrow column broke "2,27 Mio. (2,18–2,37 Mio.)" over
# five lines). A risk class has a dot before it in its colour.
# The key-figure rules (`_KPI_CSS`) are in the layout too, for a `kpi_tile` or a
# `simulated_badge` outside a `kpi_row`.
# In a window at most `_PHONE_WIDTH` px wide the grid is one column: the map
# above the view, no divider, and the map not sticky, since in one column it
# would cover the view while the reader scrolls it. Beside the view, the map's
# 220 px minimum left a 390 px phone's table 112 px, its place names broken
# letter by letter. The 600 px breakpoint leaves room for the view on narrow
# pages. A media query, not a container query: it
# never changes a desktop page, whatever box an app puts the explorer in, and
# it needs no `container-type`, which would collapse an explorer in a box that
# takes its width from its content. These rules follow the ones they override,
# which have the same specificity.
const _PHONE_WIDTH = 600
const _LAYOUT_CSS = """
p:is(.region-explorer-modes,.region-explorer-switch){display:flex;flex-wrap:wrap;align-items:center;gap:.3rem;margin-bottom:.5rem}
p:is(.region-explorer-modes,.region-explorer-switch)>small{margin-right:.2rem}
p.region-explorer-modes>button,p.region-explorer-switch>:is(a,span){display:inline-block;width:auto;margin:0;padding:.1rem .7rem;border:1px solid var(--pico-muted-border-color);border-radius:1rem;background:transparent;color:inherit;font-size:.85rem;font-weight:400;line-height:1.5;text-decoration:none;box-shadow:none;outline:none}
p.region-explorer-modes>button:is(:hover,:focus-visible),p.region-explorer-switch>a:is(:hover,:focus-visible){border-color:var(--pico-contrast);box-shadow:none}
p.region-explorer-modes>button:focus-visible,p.region-explorer-switch>a:focus-visible{outline:2px solid var(--pico-contrast);outline-offset:2px}
p.region-explorer-modes>button[aria-pressed="true"],p.region-explorer-switch>span[aria-current]{background:var(--pico-contrast-background);border-color:var(--pico-contrast-background);color:var(--pico-contrast-inverse);font-weight:600}
.region-explorer-breadcrumb ul{margin-bottom:.25rem}
.region-explorer-zoom{font-size:.9rem;line-height:1.6;margin-bottom:.5rem}
details.region-explorer-zoom summary{font-size:.9rem}
a[data-region-zoom][aria-current]{font-weight:600}
.region-explorer-body{overflow-anchor:none}
.region-explorer-grid{display:grid;grid-template-columns:minmax(220px,var(--region-split,$(_SPLIT_START)%)) .6rem minmax(0,1fr);gap:.75rem;align-items:start}
.region-explorer-map{position:sticky;top:1rem;min-width:0}
.region-explorer-view{min-width:0}
.region-explorer-divider{align-self:stretch;cursor:col-resize;border-radius:.3rem;background:var(--pico-muted-border-color);min-height:12rem}
.region-explorer-divider:hover,.region-explorer-divider:focus-visible,.region-explorer-divider.dragging{background:var(--pico-primary-background)}
.region-explorer[data-region-layout="karte"] .region-explorer-grid{grid-template-columns:minmax(0,1fr)}
.region-explorer[data-region-layout="karte"] .region-explorer-view,
.region-explorer[data-region-layout="karte"] .region-explorer-divider,
.region-explorer[data-region-layout="ansicht"] .region-explorer-map,
.region-explorer[data-region-layout="ansicht"] .region-explorer-divider{display:none}
.region-explorer[data-region-layout="ansicht"] .region-explorer-grid{grid-template-columns:minmax(0,1fr)}
@media (max-width:$(_PHONE_WIDTH)px){.region-explorer-grid{grid-template-columns:minmax(0,1fr)}.region-explorer-divider{display:none}.region-explorer-map{position:static}}
.region-explorer-estimate>*{white-space:nowrap}
.region-explorer-estimate>small{display:block}
$(_KPI_CSS).region-explorer-risk::before{content:"●";content:"●" / "";margin-right:.35em;color:var(--region-explorer-risk-color,currentColor)}
.region-explorer-risk[data-risk-level="high"]{--region-explorer-risk-color:#d03b3b}
.region-explorer-risk[data-risk-level="mid"]{--region-explorer-risk-color:#fab219}
.region-explorer-risk[data-risk-level="low"]{--region-explorer-risk-color:#0ca30c}
"""

# Divider drag (pointer and ←/→, Home, End), the three layout modes, the
# remembered split (also on an explorer htmx brings in later: a lazy load, a page
# Back restores), and the open tab kept across a zoom: once the swapped-in tabset
# has settled (its links are live), it opens the tab of the same name when it has
# one (a lazy tab then loads once), also when a progress placeholder answered the
# zoom first. Listeners are added once per document. A
# `region_body` without its `explorer_layout` (a zoom route opened as a page)
# keeps a dragged split on its own grid. A divider's ARIA value follows the split
# its explorer shows: a zoom swaps in a new divider, rendered at the start value,
# under a root that keeps its split, and a key moves from what is shown, which on
# a grid without its root is not the split remembered for the browser.
const _LAYOUT_JS = """
(function(){
  if(window.regionExplorerLayout) return;
  window.regionExplorerLayout = true;
  var KEY = 'region-explorer-layout';
  function load(){ try { return JSON.parse(localStorage.getItem(KEY)) || {}; } catch(e){ return {}; } }
  function save(st){ try { localStorage.setItem(KEY, JSON.stringify(st)); } catch(e){} }
  function refit(){ window.dispatchEvent(new Event('resize')); }
  function holder(dv){ return dv.closest('.region-explorer') || dv.closest('.region-explorer-grid'); }
  function shownSplit(dv){
    var pct = parseFloat(holder(dv).style.getPropertyValue('--region-split'));
    return isNaN(pct) ? Number(dv.getAttribute('aria-valuenow')) : pct;
  }
  function showSplits(el){
    el.querySelectorAll('.region-explorer-divider').forEach(function(dv){
      var pct = String(Math.round(shownSplit(dv)));
      dv.setAttribute('aria-valuenow', pct);
      dv.setAttribute('aria-valuetext', dv.getAttribute('aria-valuetext').replace(/[0-9]+/, pct));
    });
  }
  function apply(root){
    var st = load();
    if(st.split) root.style.setProperty('--region-split', st.split + '%');
    showSplits(root);
    setMode(root, st.mode || 'beides', false);
  }
  function setMode(root, mode, persist){
    root.setAttribute('data-region-layout', mode);
    root.querySelectorAll('[data-region-mode]').forEach(function(b){
      b.setAttribute('aria-pressed', b.getAttribute('data-region-mode') === mode ? 'true' : 'false');
    });
    if(persist){ var st = load(); st.mode = mode; save(st); refit(); }
  }
  function setSplit(dv, pct){
    pct = Math.max(Number(dv.getAttribute('aria-valuemin')), Math.min(Number(dv.getAttribute('aria-valuemax')), pct));
    var root = holder(dv);
    root.style.setProperty('--region-split', pct + '%');
    showSplits(root);
    var st = load(); st.split = Math.round(pct); save(st);
  }
  function init(){ document.querySelectorAll('.region-explorer').forEach(apply); }
  document.addEventListener('DOMContentLoaded', init);
  if(document.readyState !== 'loading') init();
  document.addEventListener('htmx:load', function(e){
    var el = e.detail.elt; if(!el.querySelectorAll) return;
    if(el.matches('.region-explorer')) apply(el);
    el.querySelectorAll('.region-explorer').forEach(apply);
    showSplits(el);
  });
  document.addEventListener('click', function(e){
    var b = e.target.closest && e.target.closest('[data-region-mode]'); if(!b) return;
    setMode(b.closest('.region-explorer'), b.getAttribute('data-region-mode'), true);
  });
  document.addEventListener('pointerdown', function(e){
    var dv = e.target.closest && e.target.closest('.region-explorer-divider'); if(!dv) return;
    var grid = dv.closest('.region-explorer-grid');
    e.preventDefault(); dv.classList.add('dragging');
    function move(ev){ var r = grid.getBoundingClientRect(); setSplit(dv, 100 * (ev.clientX - r.left) / r.width); }
    function up(){ dv.classList.remove('dragging'); document.removeEventListener('pointermove', move);
                   document.removeEventListener('pointerup', up); refit(); }
    document.addEventListener('pointermove', move); document.addEventListener('pointerup', up);
  });
  document.addEventListener('keydown', function(e){
    var dv = e.target.closest && e.target.closest('.region-explorer-divider'); if(!dv) return;
    if(e.altKey || e.ctrlKey || e.metaKey) return;
    var to = e.key === 'ArrowLeft' ? shownSplit(dv) - 5 : e.key === 'ArrowRight' ? shownSplit(dv) + 5 :
             e.key === 'Home' ? Number(dv.getAttribute('aria-valuemin')) :
             e.key === 'End' ? Number(dv.getAttribute('aria-valuemax')) : null;
    if(to === null) return;
    e.preventDefault();
    setSplit(dv, to); refit();
  });
  // A zoom whose answer first shows a progress placeholder (a level computed on
  // demand) keeps the zoom target at the height of the level it replaces until
  // the new level is in, or nothing in it is loading any more. Otherwise the
  // short placeholder pulls the page below the explorer into the window, the
  // browser keeps that in place, and the arriving level pushes the reader down
  // by its height.
  document.addEventListener('htmx:beforeSwap', function(e){
    var t = e.detail.target;
    if(t && t.matches && t.matches('.region-explorer-body')) t.style.minHeight = t.offsetHeight + 'px';
  });
  document.addEventListener('htmx:afterSettle', function(){
    document.querySelectorAll('.region-explorer-body').forEach(function(z){
      if(z.style.minHeight && (z.querySelector('.region-explorer-region') || !z.querySelector('[hx-trigger]'))) z.style.minHeight = '';
    });
  });
  // The open tab kept across a zoom: a swap into a target that holds a tabset
  // (a zoom, a view picked on the map) remembers the target and its open tab,
  // and once that swap has happened, the first settle that finds a tabset in
  // the target opens the tab of that name. A progress placeholder that answers
  // first settles with no tabset and leaves the name pending; the poll that
  // brings the level replaces the placeholder, so the new tabset is looked up
  // in the remembered target, not in the settled element (the replaced
  // placeholder). The name is dropped once the target has settled with its
  // level in, or with nothing in it loading any more.
  var openTab = null;
  function activeTab(el){ var a = el && el.querySelector('.tabset nav a.contrast'); return a ? a.textContent.trim() : null; }
  function loading(z){ return !z.querySelector('.region-explorer-region') && !!z.querySelector('[hx-trigger]'); }
  document.addEventListener('htmx:beforeSwap', function(e){
    var t = e.detail.target; if(!t || !t.closest || !t.closest('.region-explorer')) return;
    if(t.querySelector('.tabset')) openTab = {zone: t, name: activeTab(t), swapped: false};
  });
  document.addEventListener('htmx:afterSwap', function(e){
    if(openTab && e.detail.target === openTab.zone) openTab.swapped = true;
  });
  document.addEventListener('htmx:afterSettle', function(){
    if(!openTab || !openTab.swapped) return;
    var z = openTab.zone;
    if(!z.isConnected){ openTab = null; return; }
    var links = z.querySelectorAll('.tabset nav a');
    if(!links.length){ if(!loading(z)) openTab = null; return; }
    var name = openTab.name; openTab = null;
    for(var i = 0; i < links.length; i++){
      if(links[i].textContent.trim() === name){ if(!links[i].classList.contains('contrast')) links[i].click(); break; }
    }
  });
})();
"""

"The layout's styles and script, once per page (`extra_head`)."
explorer_assets() = (h.style(HTMXObjects.Raw(_LAYOUT_CSS)), h.script(HTMXObjects.Raw(_LAYOUT_JS)))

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

"""
    kpi_tile(label, value, context...; simulated = false, lang = <the page's>,
             badge_label = "simulierte Daten", badge_class = "region-explorer-sim")

A key figure: `label` above `value` in large type, `context` below it. A
`simulated` figure carries `simulated_badge` ("simulated data" in English)
after its label, a space between them. Put tiles in a `kpi_row` (a row of one
for a single figure): the row brings their styles to any page.
"""
kpi_tile(label, value, context...; simulated = false, lang = _page_lang(), badge_label = _texts(lang).simulated,
         badge_class = "region-explorer-sim") =
    h.article(class = "region-explorer-kpi")(h.small(label, (simulated ? (" ", simulated_badge(badge_label; class = badge_class)) : ())...),
              h.p(value), h.small(context...))

"""
    kpi_row(tiles...)

A row of `kpi_tile`s: as many side by side as fit at 220 px or more each,
wrapping onto further rows, each tile as wide as the others. The row carries
its own styles (the grid, the tiles' large values, the simulated-data badge) in
a `<style>` before its tiles, so it looks the same on any page, with or without
`explorer_assets()` in the head. Text versions of the page leave the style out.
"""
kpi_row(tiles...) = h.div(class = "region-explorer-kpis")(h.style(HTMXObjects.Raw(_KPI_CSS)), tiles...)

# --- Page shell -------------------------------------------------------------------

_html(x) = sprint(show, MIME"text/html"(), x)

"""
    explorer_page(content; title, head_title=title, nav=[], base="", assets="assets/vendor",
                  vega=(;), lang=<the route's __lang__, else "de">, error_texts=error_texts(lang),
                  extra_head=[], kw...)

HTMXObjects' `pico_page` with RegionExplorer's head, German unless the route
declares another language: `lang` is the page's `<html lang>`, and the
framework's words (`error_texts`) follow it, German for "de", else English. The
header's home link is `title` (bold) to `base * "/"`; `nav` holds `pico_page`'s
navigation entries (`label => href`, `private(label => href)`, or elements),
and the entry of the page being read gets `aria-current="page"`. `head_title`
is the document's `<title>`. The head carries `explorer_assets()` and
AlgebraOfVega's `vega_head(; vega...)` (`vega = nothing` leaves it out), then
`extra_head`; an `extra_head` element identical to one of those is left out.
Every other keyword (`footer`, `nav_label`, `skip_link`, `runtime`, `tables`,
the library versions, …) goes to `pico_page`.
"""
function explorer_page(content; title, head_title = title, nav = Pair[], base = "",
                       assets = "assets/vendor", vega = (;),
                       lang = something(HTMXObjects.page_lang(), "de"),
                       error_texts = HTMXObjects.error_texts(_lang(lang)), extra_head = Any[], kw...)
    own = Any[explorer_assets()...]
    vega === nothing || append!(own, AoV.vega_head(; vega...))
    rendered = Set(_html(x) for x in own)
    head = vcat(own, Any[x for x in extra_head if _html(x) ∉ rendered])
    return HTMXObjects.pico_page(content; brand = title => base * "/", nav, title = head_title,
                                 assets, lang, error_texts, extra_head = head, kw...)
end

end # module RegionExplorer
