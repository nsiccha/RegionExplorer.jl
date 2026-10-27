# RegionExplorer.jl

The reusable core of a "region map + drill-down table" dashboard built on
HTMXObjects.jl and AlgebraOfVega.jl: German number formatting, captioned
charts, choropleth maps that zoom in place, rankings, one regroupable
master/detail table driven by column definitions (`Column`, `explorer_table`),
zoom links, switch pills and breadcrumbs, chart clicks that update the table, the
map-left/view-right layout shell (`explorer_layout`, `region_body`,
`explorer_assets`, `explorer_page`), and proxy-safe URL helpers (`url_base`,
`assets_prefix`). An app supplies the data, the columns and the explanations.

It started as a nested package of SQKM.jl; its history up to the extraction is
that package's history.

## Use

Add it to an app's `[deps]` (uuid `996b4b39-c76f-4245-bb50-b88788535eee`) and
resolve the environment with the ecosystem resolver, which develops it from its
checkout like the other unregistered ecosystem packages.

### Every drill-down level has an address

A zoom link, a breadcrumb step and a map click that zooms swap the next level
in place, and put that level's page address in the address bar. Reload, a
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
layer is clipped at the map's edges. `frame = nothing` fits everything drawn;
any GeoJSON object frames on it. Without `context`, an outline marks the
region on the full map. `labels` writes a column on each region in dark type
over a white halo, at the centroid of the region's largest polygon (or at
`label_at = (:lon, :lat)`), a double name broken at its hyphen.

### Large numbers in German

`de_compact` writes a large count with a German abbreviation, never an SI
prefix: `de_compact(76_200)` is "76 Tsd.", `de_compact(1_682_946)` is
"1,7 Mio.", `de_compact(2.3e9)` is "2,3 Mrd."; below 10.000 (`from`) a number
stays whole ("9.870"). It keeps two significant digits (`sigdigits`) but never
cuts the unit's whole part ("263 Tsd."). An estimate passes its uncertainty
instead, and the last digit is that uncertainty's decade:
`de_compact(76_200; sd = 11_000)` is "80 Tsd.". `de_compact_interval(lo, hi)`
writes the unit once, "60–103 Tsd.", "0,9–1,2 Mio.". A table cell keeps the
exact value as its sort key (`numcell(de_compact(x), x)`).

## Tests

```sh
julia --project=. -e 'using Pkg; Pkg.test()'
```
