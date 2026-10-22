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

## Tests

```sh
julia --project=. -e 'using Pkg; Pkg.test()'
```
