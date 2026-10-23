# RegionExplorer.jl

The reusable core of a "region map + drill-down table" dashboard built on
HTMXObjects.jl and AlgebraOfVega.jl: German number formatting, captioned
charts, choropleth maps that zoom in place, rankings, one regroupable
master/detail table driven by column definitions (`Column`, `explorer_table`),
zoom links and breadcrumbs, chart clicks that update the table, the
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

## Tests

```sh
julia --project=. -e 'using Pkg; Pkg.test()'
```
