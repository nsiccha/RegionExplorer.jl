# Changelog

All notable changes to RegionExplorer.jl are documented here, newest first.

Every landing that adds or changes public API (an export, a keyword, a method,
or documented behaviour a dependant can call) bumps the patch digit in
`Project.toml` and adds its entry under a new heading at the top of this file.
An entry that breaks something a dependant relies on says **Breaking:** and
what to change. A package or app that calls that API states the version as its
floor, for example `[compat] RegionExplorer = "0.1.1"`, so an environment that
pins an older RegionExplorer commit is refused when it resolves instead of
failing at run time.

## 0.1.38

- `chart_click_script` now opens rows in groups that load their rows on demand.
  It passes the key and optional table directly to HTMXObjects' `htmxoReveal`.
  A missing table or row still leaves other tables alone.
- **Breaking:** A named table excludes tables nested in its details. To scope
  a click to a nested table, name it directly. Omitting `table` still searches
  the page. If an element in scope has the key as its id, it takes priority
  over the row. Give that element a distinct id.
- Requires HTMXObjects 0.1.353.

## 0.1.37

- `frame_neighbours` finds a neighbour whose MultiPolygon has an empty polygon
  among its parts, where it stopped with a `BoundsError`. Empty polygons are
  skipped, as `merge_features_by_key(...; dissolve = true)` skips them. A polygon
  with an empty ring is still an `ArgumentError` in both, whose text no longer
  speaks of dissolving.

## 0.1.36

- `chart_click_script`'s `open: key` opens the row with HTMXObjects'
  `htmxoReveal`, where it looked up the table's own button and clicked it. A row
  in a tab that is not shown now opens its tab too. The row's link goes into the
  address also when the row was open already. A row that the table's search
  hides keeps its detail closed. The page still does not scroll.
- `explorer_page` leaves the framework's words to HTMXObjects, which writes them
  in the page's language: German, or English for an English page, as before. An
  app that passes `error_texts` with words of its own keeps them.
  `error_texts = nothing` now also gives the page's language, where older
  HTMXObjects versions wrote English; pass `error_texts(:en)` for that.
- Requires HTMXObjects 0.1.337.

## 0.1.35

- **Breaking:** RegionExplorer no longer loads GeometryOps. An app that calls
  `frame_neighbours` or `merge_features_by_key(...; dissolve = true)` names
  GeometryOps in its own `Project.toml` and loads it with `import GeometryOps`
  beside RegionExplorer; an app that already does changes nothing. Without it
  both calls raise an `ArgumentError` that names the package. Everything else,
  `choropleth` and `merge_features_by_key` without `dissolve` included, works
  without it. An app that calls neither no longer installs GeometryOps and the
  packages only it needs, and no longer needs a source for
  OpenBLASConsistentFPCSR_jll on Julia 1.10 on RegionExplorer's account.
- `de_percent`, `de_signed_percent`, the percentages of the risk texts and a
  funnel limit's level are no longer one step too low where the share lies
  halfway between two printed percentages: `de_percent(0.145)` is `15 %`,
  before `14 %`. They move the share's decimal point as HTMXObjects' percent
  columns do, where `100 * 0.145` is 14.499999999999998. Of the shares with
  three decimals from 0 to 1, 0.145, 0.285, 0.565 and 0.575 change. `digits`
  goes from 0 to 10, and a `Bool` raises an `ArgumentError`.
- `chart_click_script`'s `open: key` only opens. A second click on the same
  mark leaves the row open, where it closed the row before, and a closed group
  around the row opens too, where the row stayed hidden before. In a table
  without groupings it also finds a row whose key has a space, an umlaut or
  another special character, such as `Köln 1`; before, nothing happened.

## 0.1.34

- `de_number`, `de_int`, `de_percent`, `de_signed_percent` and the compact
  formats round a half away from zero, as HTMXObjects' number cells and group
  rows do: `de_percent(0.125)` is `13 %`, before `12 %`, and `de_int(2.5)` is
  `3`, before `2`. Only values exactly halfway between two printed numbers
  change, among them the percentages the risk texts write.
- Requires HTMXObjects 0.1.312.

## 0.1.33

- `numcell` and numeric `explorer_table` columns now use HTMXObjects 0.1.310
  for custom content. Sort keys and CSV fields keep the number's own
  precision. For example, `0.3f0` exports as `0.3`, and integer sort keys
  retain every digit. Boolean values still use 1 and 0, and absent values
  still leave both fields blank.

## 0.1.32

- In `explorer_table`, a column whose `value(row)` returns `nothing` now
  keeps its displayed content with an empty numeric sort key and CSV field,
  just like `missing`. Omit `value` to sort and export the displayed text.

## 0.1.31

- **Breaking:** Region IDs must be present, nonblank and unambiguous in each
  input. Fix or remove unkeyed features before grouping. Give different
  regions distinct IDs and use one representation per ID in a source.
  Mixing `1` and `"1"` there now raises an `ArgumentError`. Local selectors
  compare exact text across sources, so `"01"` stays distinct from `"1"`.
- **Breaking:** A saved label move no longer creates a name when the region
  has no usable shape or box. For independent names supply coordinate
  columns with `label_at = (:lon, :lat)` or `labels.at`.
- `geo_subset` accepts a feature vector directly from `merge_features_by_key`
  and indexes a list of IDs once. It still returns a FeatureCollection.
- `dissolve = true` skips empty polygons during union. An all-empty region
  keeps its first properties and an empty MultiPolygon.

## 0.1.30

- `captioned(...; heading = 3)` makes the chart's title its `<h3>` inside the
  caption, so a screen reader that moves through a page by its headings reaches
  each chart; the title looks as before. Give the level one below the heading
  the chart sits under. Without `heading` (the default `nothing`) the caption
  renders as before. Requires HTMXObjects 0.1.249, which RegionExplorer's
  compat floor now names.

## 0.1.29

- In a window at most 600 px wide (a phone held upright), `region_body` puts
  the map above the view, both the full width, hides the divider, and lets the
  map scroll with the page instead of staying in view, where it would cover the
  view. Before, the map kept its 220 px minimum beside the view at every width:
  on a 390 px phone a table in the view was 112 px wide, its place names broken
  letter by letter. Wider windows are unchanged, a phone browser's desktop view
  (980 px) included, and so are the layout modes: "Nur Karte" and "Nur
  Ansicht" show one part at every width. An app that stacks the explorer with
  its own rule can drop it once it requires
  0.1.29; an app that wants another width writes its own `@media` rule for
  `.region-explorer-grid`, `.region-explorer-divider` and
  `.region-explorer-map`.

## 0.1.28

- `de_compact`, `de_compact_interval`, `de_compact_estimate`, `estimate_lines`
  and the compact labels of a map's colour legend take their unit words and
  their threshold from HTMXObjects' table texts (`table_texts(:de)`, for an
  English legend `table_texts(:en)`: `compact_thousand` … `compact_trillion`,
  `compact_from`), the words HTMXObjects' compact table numbers use, instead of
  a copy of their own. Requires HTMXObjects 0.1.243. The rounding, every digit,
  the threshold (10.000) and the German unit words are unchanged, except:
  - a no-break space before the unit, so it never wraps onto its own line:
    `"76\u00a0Tsd."` where 0.1.27 wrote `"76 Tsd."`;
  - an English legend writes `500k` where it wrote `500K` (M and B stay);
  - from a trillion on the unit is "Bio." (English "T"): `de_compact(1.5e12)`
    is `"1,5\u00a0Bio."` where it was `"1.500 Mrd."`.

  **Breaking** for an app whose tests compare compact text: expect the no-break
  space (`"\u00a0"`) before Tsd., Mio., Mrd. and Bio.

## 0.1.27

- A `Column` with a `value`, and every `numcell(text, value)`, is now a number
  cell for the table: besides sorting by `value` (`data-sort-value`), the ⬇ CSV
  download writes `value` itself (`data-htmxo-number`: `0.123` and `1234`, not
  the shown `12,3 %` and `1.234`; an empty field when the value is missing), and
  HTMXObjects right-aligns the column and its header like its own number
  columns. `true`/`false` write `1`/`0`. Sorting, the shown text and search are
  unchanged. A cell that shows more than its value (a rank over its interval, a
  word) now exports only the value: give an estimate with its interval
  `sort_keys` instead, or drop `value` to export the text.

## 0.1.26

- `de_text(x; empty = "–")` writes an optional text field: the dash that
  `de_number` writes for a missing number when `x` is `missing`, `nothing`, a
  non-finite float, or a string that is empty or only whitespace, else the
  string as given. A number or any other non-text value is an `ArgumentError`
  naming `de_number` / `format_date`. It replaces app-local fallbacks such as
  `isempty(x) ? "–" : x`.

## 0.1.25

- `kpi_row` carries its own styles: a `<style>` before its tiles holds the
  row's grid, the tiles' large values and the simulated-data badge. Key figures
  now look the same on a page without a region explorer, with nothing added to
  the head; before, they came out unstyled unless the head carried
  `explorer_assets()` and with it the explorer's layout script. `explorer_assets()`
  still includes these rules, for a `kpi_tile` or `simulated_badge` outside a
  row. A page's Markdown and plain-text versions leave the style out.

## 0.1.24

- `ranking` accepts row and column Tables.jl sources, including
  `AlgebraOfVega.by_url` tables. Sorting reads the Tables interface without
  changing the input or replacing a supplied data address with inline rows.
- Map labels skip an empty `MultiPolygon`, as they already skip an empty
  `Polygon`, instead of failing while selecting its largest polygon.
- `de_number` uses checked `Int128` decimal scaling. Requested digit counts
  from 19 to 38 no longer wrap a machine integer and silently corrupt the
  result. **Breaking:** counts above 38 now throw `OverflowError` instead of
  wrapping; the scaled value must still fit `Int128` (`InexactError` otherwise).
  Float64 rounding and the ordinary formatting rules are unchanged. Choose
  digits appropriate to the input's precision; this is not arbitrary-precision
  formatting.

## 0.1.23

- Zoom-link table searches preserve control characters such as newlines and
  tabs. Their action data now uses JSON serialization; previously those
  characters made the browser's JSON parse fail.
- `chart_click_script` treats plot IDs as data, including names such as
  `__proto__` and `constructor`, and escapes string literals for embedding in
  an HTML script. Reinstalling the script still updates routes without
  adding listeners.
- A chart action with both `table` and `open` expands a row only inside that
  table. If the table or row is absent, it does nothing; previously it could
  open a matching row in a different table. An action without `table` still
  searches the page.

## 0.1.22

- A zoom whose level is computed on demand, so that an HTMXObjects progress
  placeholder answers it first, keeps the open tab, as a direct zoom does. The
  layout script used to drop the tab's name when the placeholder settled, and
  the level then opened on its first tab. It now waits until a tabset arrives
  in the zoom target, or until nothing in it is loading any more.
- `kpi_tile(...; simulated = true)` puts a space between the label and its
  `simulated_badge`, so the tile no longer reads "Messortesimulierte Daten".
  `explorer_assets()` now styles the badge, which had no style: a pill with an
  amber border, its text in the colour around it. An app that
  added its own trailing space to the label, or its own `badge_class` and pill
  style, can drop them.
- `risk_inline` and `risk_badge` put a dot before the risk class in its colour:
  red for high, amber for medium, green for low, styled by
  `explorer_assets()`. Both now carry `data-risk-level`, which is `high`,
  `mid` or `low` in every language and with custom `labels`; `data-risk` stays
  the label.

## 0.1.21

- `touch_hint` takes the language as a keyword, `touch_hint(; lang = :en)`, as
  every other function that writes words does (`captioned`, `choropleth`,
  `explorer_table`, …). In 0.1.20 it took the language only positionally, and
  `touch_hint(; lang = :en)` threw a `MethodError`. `touch_hint(:en)` still
  works; `touch_hint()` still follows the page's language.

## 0.1.20

- An explorer can be English. Every word and number format RegionExplorer
  writes itself follows the page's language, the `__lang__` the route's mount
  chain declares (`__lang__ = "en"` in the app's `@htmx` struct). A page that
  declares none stays German, so German apps are unchanged without an edit.
  That covers:
  - the layout's modes ("Show:", "Map only", "Map and view", "View only") and
    the divider's spoken name and value ("Width of map and view", `Map 42%`);
  - the colour legend's compact numbers ("500K", "1.5M", "2.3B") and the
    numbers and dates of `choropleth`, `ranking` and `funnel` (d3's en-US
    locale, Vega's own US date formats; new `ENGLISH` beside `GERMAN` for an
    app's own charts);
  - `captioned`'s controls, a zoomed map's "Reset zoom" button included
    (AlgebraOfVega's `plot_texts(:en)`);
  - `explorer_table`'s texts (HTMXObjects' `table_texts(:en)`);
  - a funnel's series ("observed", "estimate"), limit lines ("lower 95% limit")
    and pooled line ("Overall");
  - `touch_hint()` (new: "On a touch screen: tap to show, long-press to
    click."; `TOUCH_HINT` stays the German sentence);
  - `risk_level` / `risk_inline` / `risk_badge` ("medium (45%)"),
    `simulated_badge` and `kpi_tile`'s badge ("simulated data");
  - `explorer_page`'s toasts (`error_texts`), which now follow its `lang`.
- Each of these functions takes `lang` (`:de`, `:en`, or a BCP 47 tag such as
  `"en-GB"`), which defaults to the page's language. Pass it where no route
  declares one, such as a constant built at load time. A tag of another
  language gives English, as HTMXObjects' own texts do; a symbol other than
  `:de` or `:en` is an `ArgumentError`.
- A static bundle carries the language of the routes it is exported from.
- The `de_*` helpers are unchanged and stay German.

## 0.1.19

- `choropleth` draws grid cells that are longitude/latitude boxes as one
  rectangle each instead of a GeoJSON polygon: pass `cell_boxes(boxes)` as
  `geo`, as `context`'s `geo` or as a keyed `outline`'s `geo`. The picture is
  the same and draws about twice as fast. On a map of 16,107 census
  cells in headless Chrome (CPU throttled 4×, medians of 5), switching layers
  took 772 instead of 1253 ms and a redraw (resize, zoom step) 538 instead of
  1007 ms. Tooltips, the hover link, clicks, pan and zoom, `stroke = :fill`,
  framing and names work as for polygons.
- `boxes` is a table of the key column and `west`, `south`, `east`, `north`
  in degrees, `by_url(table, url)`, or that table's address. `frame = :auto`
  and `labels = :name` read the boxes in Julia, so with an address alone they
  ask for `by_url(table, url)` or what to pass instead, as for a GeoJSON
  address.
- `cell_box_table(geo; key, tolerance = 0.02)` writes that table from GeoJSON
  cells, in the app's data build. A cell that is not a longitude/latitude box
  (a rotated or projected grid square, a triangle, an L) is an
  `ArgumentError` naming it; draw such cells as polygons.
- This uses AlgebraOfVega 0.2.37's `geobox`, so the compat floor is
  `AlgebraOfVega = "0.2.37"`.

## 0.1.18

- Every `choropleth` map pans and zooms, at every level and with no keyword:
  the mouse wheel zooms around the pointer, a left drag pans, two fingers
  pinch and move the map on a touch screen, and a "Zoom zurücksetzen" button
  over the map's top-left corner, shown while it is zoomed or moved, brings
  back the fitted view. This is AlgebraOfVega's map pan and zoom (0.2.35).
  Every layer moves with the map: the coloured regions, the grey `context`,
  the `outline`, the names and the `marks`. A framed map stays cut at its
  frame, and its names stay whole at the edge as the map moves. The zoom
  survives a divider drag, and a level swapped in by a zoom link starts at
  its fitted view.
- A drag is no click (AlgebraOfVega 0.2.36): a pan that starts on a region
  no longer drills down through `chart_click_script`. A still click, a tap
  and a long press act as before. So the compat floor is
  `AlgebraOfVega = "0.2.36"`. With 0.2.35 alone, a map that pans would drill
  down on most drags that start on a large region.
- With the pointer over a map, the wheel zooms the map and no longer scrolls
  the page.

## 0.1.17

- Region names on a `choropleth` map let hover, clicks and taps through to the
  map under them. A reader hovering or tapping a name now reaches the cell or
  region beneath it: its tooltip, its `aov:click`, and its hover link to the
  table. Before, both text layers of every name took the pointer themselves.
  On a fine field (10 km cells) a name covered several cells, and hovering
  there showed the name's tooltip, or nothing, instead of the cell's value.
  This uses AlgebraOfVega 0.2.22's `visual(...; inspectable = false)`, so the
  compat floor is `AlgebraOfVega = "0.2.22"`.
- `labels = (; rows, text, at, …, interactive = true)` keeps another level's
  names as handles for their own rows, as before: hovering one shows the
  labels' `tooltip`, a click gives its row, and the name covers what lies
  under it. `labels = :name` always lets the pointer through, since the region
  under its name gives the same row.
- **Breaking:** a `tooltip` in `labels = (; …)` without `interactive = true`
  is an `ArgumentError`, because it would never show. Drop the `tooltip`
  (names then let the pointer through), or add `interactive = true` to keep
  the names as handles.

## 0.1.16

- A numeric colour legend under a `choropleth` map shows every label whole.
  Before, a label on a tick just inside either end of the gradient was centred
  on its value and the chart's edge cut its outer characters, so the legend
  stated a false number: `−3,35` read `3,35` and `−102,5 Tsd.` read
  `2,5 Tsd.`. AlgebraOfVega 0.2.21 now moves such a label just far enough to
  lie within the gradient, so the compat floor is `AlgebraOfVega = "0.2.21"`.
  A label that already fits stays where it was, or moves by at most about
  3 px. A consumer needs no legend `padding` of its own for this; one added
  only for this can go.

## 0.1.15

- `funnel(values; exposure, rate, label, xlabel, ylabel, …)` draws a funnel
  plot: each unit's rate over its exposure, between control limits around the
  pooled rate (95 % dashed and 99.8 % dotted by default, `limits = …`), the
  pooled rate as a solid line. With `estimate = :column` each unit also shows a
  model estimate (a shrunk Bayes median) as a filled dot beside its observed
  rate, joined by a bar. `per = 100` shows rates per 100, `periods` scales the
  exposure behind the limits (a rate per child and quarter over the children),
  `model = :binomial` draws limits for a share. German numbers, clickable, and
  every column of `values` stays on its dot for `chart_click_script`.
- `funnel_limits(pooled, exposure; level = 0.95, model = :poisson)` returns the
  limits `(lo, hi)` at one exposure, for flagging a unit outside them.
- New dependency: SpecialFunctions (`erfinv`, for the normal quantile of a
  level). AlgebraOfVega's dependencies already load it.

## 0.1.14

- A range with a negative bound reads "bis" instead of a dash in
  `de_compact_interval`, `de_compact_estimate` and `estimate_lines`:
  `"−60 bis 30 Tsd."`, `"−42 Tsd. (−61 bis −25 Tsd.)"`. Before, a dash after a
  minus sign read as one more minus (`"−61–−25 Tsd."`). HTMXObjects'
  `format_interval` already writes German ranges that way. Positive ranges are
  unchanged.
- `de_compact`'s docstring names the helpers for fractional estimates. They
  are HTMXObjects' `format_interval(est, lo, hi; texts = table_texts(:de))` and
  `format_number`, not `de_number` with digits an app picks itself. A test
  checks that an `explorer_table` column takes `format_interval` with
  `interval_sort_keys`.

## 0.1.13

- `GERMAN` now uses AlgebraOfVega's built-in de-DE locale instead of a local
  copy, requiring AlgebraOfVega 0.2.15. Currency formatting uses d3's
  non-breaking space before `€`. German date and time formats and horizontal
  x-axis labels remain unchanged; apps keep using `RegionExplorer.GERMAN`.

## 0.1.12

- The page stays inside the window at every divider position, also with a
  searchable `explorer_table` in the view pane. RegionExplorer now requires
  HTMXObjects 0.1.40, whose table toolbar (the search label, its field and the
  row count) wraps inside a column too narrow for one line. Before, a view pane
  narrower than about 480 px (on a 1600 px window, the map past about two thirds
  of the width, End on the divider included) let the toolbar reach past the
  window, and the whole page scrolled sideways. The table itself already
  scrolled inside its own box. RegionExplorer's own code is unchanged.

## 0.1.11

- On a framed `choropleth`, a name that would be cut at the map's edge moves
  inward just far enough to be whole, at every map width, so also as the divider
  moves. A name that would have to move more than 24 px is not drawn, so a name
  stays near its region. Hover and click on a moved name act on its region as
  before. Before, names were clipped at the edge, and `moved` was the only way
  around it. Maps without a frame are unchanged. There is no new keyword. A name's
  width is estimated, so a name can move a few pixels further than needed. Moved
  names are not checked against each other or against borders; `moved` still
  separates two names.

## 0.1.10

- `region_body`'s divider is a complete window splitter for assistive
  technology. Its value is the map's share of the width (`aria-valuenow`, 42 at
  the start, between `aria-valuemin` 20 and `aria-valuemax` 80, read out by
  `aria-valuetext` as `Karte 42 %`), kept current as it moves and across a zoom.
  Before, the focusable `separator` had no value, which axe-core reports as a
  critical `aria-required-attr` violation.
- Home and End move the focused divider to the map's smallest and largest share.
- ←/→ move from the split shown. On a `region_body` without its
  `explorer_layout` they started from the split remembered for the browser, so
  the first press could jump.

## 0.1.9

For model fields and clear administrative context on a region map (needs
AlgebraOfVega 0.2.9, now the `[compat]` floor):

- `choropleth(...; stroke = :fill)` strokes each region in its own colour, on
  the fill's scale. Adjacent cells then show no light hairlines, which on a fine
  grid washed out the colours. `context` has no stroke beside it.
- `choropleth(...; color = nothing)` colours no region: they are the map's
  neutral, clickable background in `context_color`, for a map whose data are its
  `marks`. Before, this was a bare `MethodError`, and an empty value table was
  the only way.
- `labels = (; rows, text, at, moved = Dict(key => (lon, lat)))`, and
  `label_moved` with `labels = :name`, place a few names and leave the others at
  their centroids, so Brandenburg can move off Berlin without a table of every
  position.

## 0.1.8

- `explorer_page` is HTMXObjects' `pico_page` with RegionExplorer's head and
  German defaults (needs HTMXObjects 0.1.23, now the `[compat]` floor):
  - The navigation marks the entry of the page being read with
    `aria-current="page"`, is labelled "Hauptnavigation", and a "Zum Inhalt
    springen" skip link leads to `<main>`. `nav` also takes
    `private(label => href)` entries and elements.
  - `footer = …` adds the page's footer (`<footer class="container">`).
  - The page is `<html lang="de">` unless the route declares a `__lang__`;
    `lang = …` sets it.
  - The framework's words (failed-request toasts, the loading line) are German,
    `error_texts = error_texts(:de)`; pass the app's own `error_texts` instead.
  - The head carries `explorer_assets()` and AlgebraOfVega's
    `vega_head(; vega...)` by itself: `vega = (; source = :vendor, …)` passes
    AoV's options, `vega = nothing` leaves it out. An `extra_head` element
    identical to one of those is left out.
  - Every other keyword goes to `pico_page` (`runtime = :linked`, `tables`,
    `nav_label`, `skip_link`, the library versions, …). Pico is `pico_page`'s
    (the pinned 2.1.1 under vendor assets), no longer
    `HTMXObjects._PICO_VERSION`.
- **Breaking:** an app that passes its own `vega_head(…)` in `extra_head` with
  other options than `vega` (for example `vega_head(; source = :inline)`) gets two
  Vega heads. Move the options to `vega = (; source = :inline)` and drop the
  `vega_head` from `extra_head`, or pass `vega = nothing`. An `h.title` in
  `extra_head` now throws: `head_title` is the page's `<title>`.
- Snag `re-explorer-page-bb690150`.

## 0.1.7

- `kpi_row(tiles...)` sets `kpi_tile`s side by side: as many as fit at 220 px
  or more each, wrapping onto further rows, every tile as wide as the others,
  1rem apart, the value at 1.4rem. Before, every app wrapped its tiles in a
  grid of its own. The
  layout comes with `explorer_assets()`. `kpi_tile`'s `<article>` now carries
  the class `region-explorer-kpi`. An app's own tile rules stay in force,
  since they select the tiles more specifically. Snag
  `re-explorer-page-bb690150`.

## 0.1.6

- `choropleth` labels a numeric colour legend from 10.000 on as compact German
  numbers in `de_compact`'s units: "500 Tsd.", "1 Mio.", "1,5 Mio.", "2,5 Mrd.",
  with up to four significant digits so neighbouring ticks stay apart ("102,5
  Tsd."). Before, the legend wrote full numbers ("1.000.000"). Values below
  10.000 and category legends keep Vega's own labels. Labels that would touch
  are dropped (`labelOverlap = "greedy"`, 8 px apart). An app's own `labelExpr`
  on the colour legend still wins.
- `outline_color = :ink` draws the selected region's border in the page's text
  colour in light and dark mode (AlgebraOfVega's ink). Before, `:ink` reached
  Vega-Lite as the colour name "ink".
- The neighbours' default `context_color` is a translucent grey,
  `rgba(128,128,128,0.3)`: the same `#d9d9d9` on a white page, and a dim grey
  instead of a bright patch on a dark one.
- `frame_neighbours(level_geo, region; key, frame, margin, aspect)` gives the
  keys of the other regions of a level that a map framed on `region` shows, for
  `choropleth`'s `context` rows and the "Nachbarn:" zoom links, so the map and
  the links name the same regions. It counts the frame box, plus what the map's
  width/height ratio adds beside it (`aspect`, by default 0.7 to 1.6: the
  explorer's map beside the view on desktop windows and on a phone in desktop
  view), and tests each region's shape, not only its bounding box.
- `TOUCH_HINT`: "Auf dem Touchscreen: Tippen zeigt, langes Drücken klickt.",
  for the caption of a clickable chart (a tap shows the tooltip, a long press
  clicks).
- Snag `arbeitsplatzatla-f4a0fd53`, design decision `1uy0uxk`.

## 0.1.5

- `estimate_lines(est, lo, hi; sd, sigdigits, from)` writes an estimate with
  its interval as a table cell: the estimate, and under it the interval in
  small type ("2,27 Mio." over "(2,18–2,37 Mio.)"), each kept on one line in
  every column width. The numbers are `de_compact_estimate`'s, and so is the
  cell's text, so the table's search and ⬇ CSV read it as one line. Before, a
  narrow `explorer_table` column broke `de_compact_estimate`'s one string at
  every space and after the dash, over up to five lines. The layout comes with
  `explorer_assets()`. Snag `writing-estimate-935fa952`.

## 0.1.4

- `de_compact_estimate(est, lo, hi; sd, sigdigits, from)` writes an estimate
  with its interval in one text, all three in one unit and rounded at one
  place: "1,40 Mio. (1,37–1,43 Mio.)". An interval of zero width gives the
  exact value in full ("1.397.680"); missing bounds give `de_compact(est)`.
- `de_compact_interval(lo, hi)` without `sd` rounds both bounds at the decade
  of the sd a 95 % interval of that width has, `(hi - lo) / 3.92`, instead of
  two significant digits of the larger bound. A narrow interval no longer
  collapses ("1,4–1,4 Mio." is now "1,37–1,43 Mio."), and a wide one no longer
  shows digits its width does not support ("60–103 Tsd." is now
  "60–100 Tsd.", "0,9–1,2 Mio." is now "0,90–1,20 Mio."). Two different bounds
  never read the same, also with an `sd`, and an interval of zero width is
  written once in full ("1.397.680", was "1,4–1,4 Mio."). Pass `sd` for an
  interval other than 95 %. Snag `writing-an-estim-a1af4244`.

## 0.1.3

- A framed `choropleth` accepts `marks` whose layers carry their own
  `config(...)`, such as a per-layer tooltip: each is clipped at the map's
  edges and keeps its config. Before, such marks threw
  `MethodError: no method matching *(::AlgebraOfVega.VegaSpec, ::AlgebraOfGraphics.Layer)`
  on a framed map. Needs AlgebraOfVega 0.2.5, now the `[compat]` floor. Snag
  `re-choropleth-ro-0da52da3`.

## 0.1.2

- `GERMAN` writes dates and times in German: day and month names from d3's
  de-DE time locale (`Montag`, `Okt`, `März`), time axes with the 24-hour clock
  and the day before the month (`15:00`, `Di 6.`, `11. Okt`, `März`, `2026`),
  and tooltip and text dates as `26.10.2026`. Before, a chart ending in
  `* GERMAN` showed `03 PM`, `Oct 11`, `February` and `Oct 26, 2026`. An
  explicit axis or field `format` still wins. A tooltip field with a
  `timeUnit` keeps Vega-Lite's own format, so give it a `format`. Snag
  `charts-with-a-te-0b71b114`.

## 0.1.1

- `merge_features_by_key(features, key; dissolve = true)` draws each key as the
  union of its parts: borders between parts disappear, an area no part covers
  stays a hole, and islands and exclaves stay separate polygons. The union is
  GeometryOps' exact OverlayNG overlay, so the parts need not share their
  border vertices. Rings come out closed, outer counter-clockwise and holes
  clockwise (RFC 7946). The default, `dissolve = false`, still concatenates
  the parts' polygons unchanged. New dependencies: GeometryOps 0.1.47 and
  GeoInterface 1. Snag `dissolve-a-finer-089b1cdd`.

## 0.1.0

- Everything before this changelog started.
