# RegionExplorer.jl

The reusable core of a "region map + drill-down table" dashboard built on
HTMXObjects.jl and AlgebraOfVega.jl: German number formatting, captioned
charts, choropleth maps that zoom in place, rankings, funnel plots, one regroupable
master/detail table driven by column definitions (`Column`, `explorer_table`),
zoom links, switch pills and breadcrumbs, chart clicks that update the table, the
map-left/view-right layout shell (`explorer_layout`, `region_body`,
`explorer_assets`, `explorer_page`), and proxy-safe URL helpers (`url_base`,
`assets_prefix`). An app supplies the data, the columns and the explanations.

## Installation

RegionExplorer supports Julia 1.10 and later. It and several dependencies are
installed from their public Git repositories. In a Julia REPL, create an app
environment and add the source dependencies together:

```julia
using Pkg
Pkg.activate("region-dashboard")
sources = [
    Pkg.PackageSpec(url = "https://github.com/nsiccha/PrecompileTools.jl", rev = "dogfood"),
    Pkg.PackageSpec(url = "https://github.com/nsiccha/Treebars.jl", rev = "main"),
    Pkg.PackageSpec(url = "https://github.com/nsiccha/DynamicObjects.jl", rev = "pre-inference"),
    Pkg.PackageSpec(url = "https://github.com/nsiccha/HTMX.jl", rev = "dev"),
    Pkg.PackageSpec(url = "https://github.com/nsiccha/HTMXObjects.jl", rev = "devibe"),
    Pkg.PackageSpec(url = "https://github.com/nsiccha/AlgebraOfVega.jl", rev = "dev"),
    Pkg.PackageSpec(url = "https://github.com/nsiccha/RegionExplorer.jl", rev = "main"),
]
Pkg.add(sources)
using RegionExplorer
de_number(1234.56; digits = 1) # "1.234,6"
```

The named branches are the maintained package lines. PrecompileTools uses the
maintained fork required by this dependency stack. Keep the generated
`Project.toml` and `Manifest.toml` with your app so its resolved commits are
reproducible. RegionExplorer's package UUID is
`996b4b39-c76f-4245-bb50-b88788535eee`.

Two functions work on the shapes themselves and need GeometryOps, which
RegionExplorer does not install or load: `frame_neighbours`, and
`merge_features_by_key` with `dissolve = true`. An app that calls one of them
adds it and imports it beside RegionExplorer:

```julia
geometry = [Pkg.PackageSpec(name = "GeometryOps")]
if VERSION < v"1.11"
    push!(geometry, Pkg.PackageSpec(
        url = "https://github.com/nsiccha/OpenBLASConsistentFPCSR_jll.jl", rev = "dogfood"))
end
Pkg.add(geometry)
import GeometryOps
```

On Julia 1.10 the OpenBLAS wrapper fork supplies compatibility with that Julia
version, using upstream's binary artifacts. Without GeometryOps the two calls
raise an `ArgumentError` that says so; everything else works.

## Use

```julia
import RegionExplorer as RE
```

Examples below use exported names. Import them with `using RegionExplorer`,
or qualify them with `RE.`. The application supplies its own tables, region
boundaries and routes; this repository contains no geographic dataset.

### Every drill-down level has an address

A zoom link, a breadcrumb step and a map click that zooms swap the next level
in place, and put that level's page address in the address bar. The window
stays where it is: nothing in the zoom target is the browser's scroll anchor,
so a swap does not push the page down by the new level's height. Reload, a
shared URL, a new tab (middle- or Ctrl/Cmd-click) and Back reach the level.
Each `zoom_links` entry names two addresses:

```julia
(; key = "01058", text = "Rendsburg-Eckernförde",
   url  = base * "/region/01058?kennzahl=arbeitsplaetze",   # the fragment the swap loads
   page = base * "/?region=01058&kennzahl=arbeitsplaetze")   # the page at that level
```

The app's page route renders the whole explorer at the level its query names
(here `@get index(; region = "de", kennzahl = "arbeitsplaetze")`), because a
reload, a new tab and a Back that htmx cannot restore from its snapshot load
that address. `page = nothing` keeps a link that only swaps in place; an entry
without `page` is an error.

A static bundle (HTMXObjects `export_site`) has no server to read the page
address, so its page file shows the level it was exported at. Declare the level
parameter on the frame, and the zoom target loads the level the address names
in the browser, live and in a bundle alike:

```julia
RE.explorer_layout(region_body(base, region); id = "app-region",
    url = base * "/region",                                    # @get region(; key::String)
    url_params = url_params(region = region => :key; values = (region = ALL_KEYS,)))
```

`url_params` is HTMXObjects' declaration (address parameter `region`, request
parameter `key`, every level in `values`); `url` is the fragment route that
renders a level from that request parameter. A parameter a switch changes (see
below) is declared in the same call, `url_params(region = region => :key,
measure = measure; values = (region = ALL_KEYS, measure = MEASURES))`, and the
route reads it too. Point the zoom links' and pills' `url` at the same route
(`base * "/region?key=01058&measure=a"`), so a bundle holds one fragment file
per view, and give `export_site` a `file_name` that names every page address
`index.html?region=…`, so the bundle holds one page file.

### A switch is a row of pills

What a level shows (a measure, a map level, a year, a section) is picked with
`switch_pills`: a small label, then one pill per option, the shown one filled.
Its entries are zoom link entries, so a pick swaps in place and has its page
address like any zoom. Each entry keeps what the other switches show in its
`url` and `page`:

```julia
switch_pills([(; key = "m-" * m, text = label,
                 url  = base * "/region/" * key * "?measure=" * m,
                 page = base * "/?region=" * key * "&measure=" * m,
                 current = m == measure)
              for (m, label) in MEASURES];
             target = "#app-region", label = "Kartenwert:")
```

The shown option (`current = true`) is not a link, so it needs no `page`; at
most one entry is current. The pills wrap in a narrow map column, and the
layout's "Anzeige:" modes look the same. The styles come with
`explorer_assets()`.

### A region among its neighbours

A drill-down map shows the selected region large, in its surroundings:

```julia
choropleth(units, unit_geo; color = :share => "Anteil (%)",
           context = (; rows = neighbours, geo = level_geo, tooltip = [Dict("field" => "name")]),
           outline = geo_subset(level_geo, Set([selected])),
           labels = :name)
```

`context` draws the neighbouring regions in grey below the coloured ones (a
click on one gives its row, so the app can zoom there), and `outline` draws
the selected region's border on top. The outline is unfilled (Vega-Lite
`fill: null`), so the regions under it keep their tooltips, table hover link
and clicks. With `context` the map frames itself on the outline (`frame =
:auto`): every layer shares one projection fitted to `frame_box(outline)`, the
outline's bounds plus a 12 % margin (`frame_margin`) on every side, and every
layer is clipped at the map's edges, the app's `marks` included. A keyed
outline frames only the regions named by its rows. With `context` but no
outline, `:auto` measures **all** the supplied geometry or boxes, even
when the coloured table names just one region. Use `frame = geo_subset(geo,
[selected])` to zoom in. `frame = nothing` fits everything drawn. Without
`context`, an outline marks the region on the full map.

`labels` writes a
column on each region in dark type over a white halo, at the centroid of the
region's largest polygon (or at `label_at = (:lon, :lat)`), a double name
broken at its hyphen. Where two names collide, `label_moved = Dict(key => (lon,
lat))` places those and leaves the rest (`moved` with `labels = (; rows, text,
at)`). A move needs a finite starting position from the shape or cell box.
Moves for empty or unmatched regions are ignored. To place names independently
of the shapes, supply `label_at = (:lon, :lat)` or `at = (:lon, :lat)` in
the separate label table.

Which neighbours to draw: `frame_neighbours(level_geo, selected)` gives the
keys of the regions the framed map shows (the frame box, plus what the map's
width adds beside it, by shape, not bounding box). Use them for `context`'s
rows and for the "Nachbarn:" zoom links, since a map click zooms through the
link of the same key. Pass it the `frame` and margin you pass `choropleth`.
The neighbours are a translucent grey and `outline_color = :ink` draws the
border in the page's text colour, so the map reads on light and dark pages. A
numeric colour legend writes compact numbers ("500 Tsd.", "1,5 Mio."; in English
"500k", "1.5M").
On a touch screen a tap shows a tooltip and a long press clicks; `TOUCH_HINT`
says so in German for the caption, `touch_hint()` in the page's language.

### A field, or stations over neutral regions

A model field on a grid or mesh is a choropleth of its cells. Stroke each cell
in its own colour, or a canvas leaves light hairlines between them that wash
out the colours on a fine grid. The states go on top, so selecting one moves
the frame and never cuts the field:

```julia
choropleth(cell_rows, "/geo/cells.geojson"; key = :cell, color = :estimate => "Feld (nSv/h)",
           color_scale = (; colormap = :viridis, colorrange = (20.0, 110.0)),   # fixed per quantity
           stroke = :fill,
           frame = geo_subset(states, Set([selected]); key = "SN_L"),
           outline = (; rows = (; SN_L = [selected]), geo = "/geo/states.geojson", key = :SN_L),
           outline_color = :ink,
           labels = (; rows = state_rows, text = :name, at = states, key = :SN_L,
                     moved = Dict("12" => (13.75, 51.95))))     # Brandenburg off Berlin
```

Cells that are longitude/latitude boxes (census grid squares) draw about twice
as fast as boxes than as polygons, with the same picture. Write their box table
once in the data build and pass `cell_boxes` wherever a `geo` goes:

```julia
boxes = cell_box_table(cells_geojson; key = :cell)   # :cell, :west, :south, :east, :north
# serve AlgebraOfVega.rows_json(boxes) at "/geo/cells-boxes"
choropleth(cell_rows, cell_boxes(AlgebraOfVega.by_url(boxes, "/geo/cells-boxes")); key = :cell, …)
```

A map whose data are its points colours no region. `color = nothing` draws them
as a neutral, clickable background, in the `context` grey:

```julia
choropleth(state_rows, states; key = :SN_L, color = nothing, marks = stations,
           color_scale = (; colormap = :viridis, colorrange = (50.0, 150.0)))
```

### Geometry by address

Any of a map's geometries can be its address instead of the parsed GeoJSON:
`geo`, and `context`'s and `outline`'s `geo`. The browser fetches each file
once, and every page and zoom fragment carries only its rows. An outline by
address names its regions with rows, as `context` does. Here `bezirke` is the
local feature vector [built below](#a-coarser-levels-map-from-a-finer-one).
Only the selected district's bounds enter the frame.

```julia
choropleth(units, "/geo/zones.geojson"; key = :zone, color = :share => "Anteil (%)",
           context = (; rows = neighbours, geo = "/geo/bezirke.geojson", key = :bezirk),
           outline = (; rows = (; bezirk = [selected]), geo = "/geo/bezirke.geojson", key = :bezirk),
           frame = geo_subset(bezirke, [selected]; key = "bezirk"))
```

Whatever needs coordinates comes from what the app passes, since the server
never sees the files:
- `frame`: the region's GeoJSON (only its box enters the spec), or a box of
  your own with `frame_margin = 0`.
- `label_at`: `(:lon, :lat)` columns, or a GeoJSON whose centroids place the
  names.

`labels = (; rows, text, at)` writes the names of another level, such as the
Bezirke over a map of finer zones; each name carries its own row. On the
Berlin traffic zones, a Bezirk's fragment is 7–11 KB this way and 278–524 KB
with its geometry inline.

### A coarser level's map from a finer one

`merge_features_by_key(features, key)` gives one MultiPolygon feature per
key, keeping every part as it is (VG250 splits some regions into several
features). When only the finest level has a boundary file, `dissolve = true`
draws each key as the union of its parts, so a Bezirk built from its Ortsteile
shows only its own border:

```julia
bezirke = merge_features_by_key(ortsteile["features"], "bezirk"; dissolve = true)
district = geo_subset(bezirke, [selected]; key = "bezirk")
```

The result of the merge is a vector in first-seen order. Each group keeps
its first feature's properties. Union skips empty polygons and keeps an
all-empty group as an empty MultiPolygon. `geo_subset` takes the vector or
a FeatureCollection and returns a FeatureCollection. A list or set selects
every matching part once in input order. Unknown IDs select nothing.

**Region IDs** must be present and nonblank. Fix or remove features with
absent, null or missing IDs before grouping. In each input, give each ID
one representation. Mixing `1` and `"1"` in the same source is ambiguous
and raises an `ArgumentError`. Across inputs, local lookups compare exact
text, so `frame_neighbours` results select numeric IDs too. `"01"`, `"1"`
and `" 1 "` remain distinct. For the browser's join, use the same key type
in the rows and boundary data. Check files served by URL when building them.

Borders between parts disappear; an area no part covers stays a hole; islands
and exclaves stay separate polygons. The union is GeometryOps' exact OverlayNG
overlay, so the parts need not share their border vertices, and any planar
coordinates work. The app loads GeometryOps for it (see Installation). It
belongs in the data build (all German Länder from the 433 VG250 Kreise take a
few seconds): write the result to the level's GeoJSON file rather than
dissolving per request.

### Large numbers in German

`de_compact` writes a large count with a German abbreviation, never an SI
prefix: `de_compact(76_200)` is "76 Tsd.", `de_compact(1_682_946)` is
"1,7 Mio.", `de_compact(2.3e9)` is "2,3 Mrd.", `de_compact(1.5e12)` is
"1,5 Bio."; below 10.000 (`from`) a number stays whole ("9.870"). The unit
words, after a no-break space so a unit never wraps onto a line of its own, and
the 10.000 are HTMXObjects' `table_texts(:de)`, the words its tables write. It keeps two significant digits (`sigdigits`) but never
cuts the unit's whole part ("263 Tsd."). An estimate passes its uncertainty
instead, and the last digit is that uncertainty's decade:
`de_compact(76_200; sd = 11_000)` is "80 Tsd.". `de_compact_interval(lo, hi)`
writes the unit once and rounds both bounds at one place: the decade of `sd`,
or without one of the sd a 95 % interval of that width has, `(hi - lo) / 3.92`:
"60–100 Tsd.", "1,37–1,43 Mio.". Two different bounds never read the same, and
an interval of zero width is an exact value, written once in full ("1.397.680").
`de_compact_estimate(est, lo, hi)` writes an estimate with its interval, all
three in one unit and at that place: "1,40 Mio. (1,37–1,43 Mio.)".
`estimate_lines(est, lo, hi)` is the same as a table cell: the estimate, and
under it the interval in small type, neither broken in a narrow column. A table
cell keeps the exact value as its sort key and as the number the table's ⬇ CSV
writes (`numcell(de_compact(x), x)`; a `Column`'s `value` does the same).

### An estimate column sorts by each part

A `Column` whose cell shows an estimate with its interval
("440 Tsd." over "(410–480 Tsd.)") sorts by the estimate, either bound or the
interval's width, picked from a `▾` menu in its header. `sort_keys` names the
orders; HTMXObjects' `interval_sort_keys` gives the usual five:

```julia
DE = table_texts(:de)
Column("Beschäftigte"; cell = r -> estimate_lines(r.q50, r.q025, r.q975),
       help = "Median mit 95-%-Intervall",
       sort_keys = interval_sort_keys(r -> r.q50, r -> r.q025, r -> r.q975; texts = DE))
```

`explorer_table` writes each row's values on its cell, so such a column has no
`value`. Other orders are `name => row -> value` pairs, at least two, the
first the default.

### The page frame

`explorer_page` is HTMXObjects' `pico_page` with RegionExplorer's head and
German defaults: the header's home link, the main navigation with the entry of
the page being read marked `aria-current="page"`, a skip link and a footer;
`<html lang="de">` unless the route declares a `__lang__`; toasts in that
language (`error_texts(:de)`, English for any other). The head brings `explorer_assets()` and AlgebraOfVega's
`vega_head(; vega...)` itself:

```julia
explorer_page(content; title = "Region dashboard", base, assets,
    nav = ["Karte" => base * "/", "Methodik" => base * "/methodik"],
    footer = h.small("Datenbasis: …"), vega = (; source = :inline), runtime = :linked)
```

Every keyword it does not name goes to `pico_page`.

### An English page

Every word and number format RegionExplorer writes itself follows the page's
language: the layout's modes and the divider's spoken value, the colour
legend's units ("1.5M"), chart numbers and dates (`ENGLISH` beside `GERMAN`),
`captioned`'s controls and a zoomed map's "Reset zoom", the table's texts, a
funnel's lines, `touch_hint()`, the risk and simulated-data marks. Declare it
once on the app, `__lang__ = "en"` in its `@htmx` struct, and every route under
it, its static export included, is English. A page that declares nothing, or
`"de"`, stays German. Outside a route (a constant built at load time) pass
`lang = :en` to the call. The `de_*` helpers are German by name and stay so.

## Tests

After the installation above, GeometryOps included, clone this repository and
develop that checkout in the same environment. From the directory that contains
`region-dashboard`:

```sh
git clone https://github.com/nsiccha/RegionExplorer.jl.git
julia --project=region-dashboard -e 'using Pkg; Pkg.develop(path="RegionExplorer.jl")'
julia --project=region-dashboard -e 'using Pkg; Pkg.test("RegionExplorer"; allow_reresolve=false)'
```

The separate JavaScript action check also needs Node.js:

```sh
julia --project=region-dashboard RegionExplorer.jl/test/actions_runtime.jl
```

Test geometries and tables are small synthetic fixtures constructed in the
test source; no boundary download or private application is needed.

## License

MIT; see [LICENSE](LICENSE). Dependencies retain their own licences. Data
supplied by an application needs its own appropriate licence and attribution.
