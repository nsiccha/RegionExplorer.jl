using Test
using RegionExplorer
using HTMXObjects
using AlgebraOfVega

html(x) = sprint(show, "text/html", x)

@testset "Action strings round-trip" begin
    # These are data, including every JSON control character, not JavaScript.
    samples = ["", "Kreis-01004", "Süd \"A\" \\ B", join(Char.(0:31)),
               "</ScRiPt><script>unexpected()</script>", "<!--", "a\u2028b\u2029c", "🗺 & < >"]
    for s in samples
        encoded = RegionExplorer._js_string(s)
        @test AlgebraOfVega.JSON.parse(encoded) == s
        @test !any(c -> c < ' ' || c in ('<', '\u2028', '\u2029'), encoded)
    end
    @test RegionExplorer._js_string(:karte) == "\"karte\""
    @test RegionExplorer._js_string(12) == "\"12\""

    # Check the public link's serialized action after HTML attribute decoding.
    decode(s) = replace(replace(s, "&quot;" => "\"", "&#39;" => "'", "&lt;" => "<", "&gt;" => ">"), "&amp;" => "&")
    for q in samples
        entry = (; key = "a", text = "A", url = "/region/a", page = "/?region=a", table = "#t", q)
        link = html(zoom_link(entry; target = "#map"))
        action = match(r"data-region-action=\"([^\"]*)\"", link).captures[1]
        @test AlgebraOfVega.JSON.parse(decode(action)) == Dict("table" => "#t", "q" => q)
    end
end

@testset "Chart clicks and zoom links" begin
    js = chart_click_script(Dict("karte" => "function(d){ return {zoom: 'kreis-' + d.AGS}; }",
                                 "punkte" => "function(d){ return {table: '#t', q: d.name, open: d.id}; }"))
    @test occursin("\"karte\"", js) && occursin("\"punkte\"", js)
    @test occursin("addEventListener", js) && occursin("htmxoTableSearch", js)
    @test occursin("window.regionExplorerAct", js)
    # AoV's documented click event (AoV b4093e2), no polling of AoV internals.
    @test occursin("aov:click", js) && !occursin("setInterval", js) && !occursin("AoV.views", js)
    # Resolved behaviour: chart clicks never scroll or navigate away.
    @test !occursin("scrollIntoView", js) && !occursin("window.location", js)
    # A zoom clicks one link (one history entry), a re-run adds no listeners,
    # and a link's table search waits for its in-place swap.
    @test occursin("document.querySelector('[data-region-zoom=", js) && !occursin("querySelectorAll('[data-region-zoom", js)
    @test occursin("window.regionExplorerRoutes", js) && occursin("if(installed) return;", js)
    @test occursin("e.defaultPrevented", js)
    nav = html(zoom_links([(; key = "kreis-alle", text = "Alle", url = "/karte/alle", page = "/?region=alle",
                              table = "#t", q = ""),
                           (; key = "kreis-01004", text = "Neumünster", url = "/karte/01004", page = "/?region=01004")];
                          target = "#map", label = "Karte zeigt:"))
    # Plain hx-get links: a record! static export rewrites them.
    @test occursin("hx-get=\"/karte/01004\"", nav) && occursin("hx-target=\"#map\"", nav)
    @test occursin("data-region-zoom=\"kreis-01004\"", nav)
    @test occursin("data-region-action", nav) && count("data-region-action", nav) == 1
    folded = html(zoom_links([(; key = "k$i", text = "K$i", url = "/k/$i", page = "/?k=$i") for i in 1:20];
                             target = "#map", label = "Kreis:", collapse_above = 16))
    @test occursin("<details", folded) && occursin("Kreis (20)", folded)
end

@testset "Addressable zoom links" begin
    e = (; key = "region-01", text = "Schleswig-Holstein", url = "/region/01?kennzahl=a",
         page = "/?region=01&kennzahl=a")
    one = html(zoom_link(e; target = "#r"))
    # The page address is the href (reload, new tab) and the pushed address (Back);
    # the swap still loads the fragment.
    @test occursin("href=\"/?region=01&amp;kennzahl=a\"", one)
    @test occursin("hx-push-url=\"/?region=01&amp;kennzahl=a\"", one)
    @test occursin("hx-get=\"/region/01?kennzahl=a\"", one) && occursin("hx-target=\"#r\"", one)
    @test !occursin("onclick", one) && !occursin("aria-current", one)
    inplace = html(zoom_link((; key = "kita-K1", text = "Kita A", url = "/ansicht/kita-K1", page = nothing); target = "#v"))
    @test occursin("href=\"#\"", inplace) && !occursin("hx-push-url", inplace) && occursin("hx-get", inplace)
    @test occursin("aria-current=\"true\"", html(zoom_link((; e..., current = true); target = "#r")))
    # refused: an entry names its page address or opts out with `page = nothing`, so no app
    # silently keeps unaddressable drill-down (decision 19v3e7l, address prong)
    err = try zoom_link((; key = "region-02", text = "Hamburg", url = "/region/02"); target = "#r"); nothing catch x x end
    @test err isa ArgumentError && occursin("region-02", err.msg) && occursin("page = nothing", err.msg)
    @test_throws ArgumentError zoom_links([(; key = "k", text = "K", url = "/k")]; target = "#r", label = "K:")
end

@testset "Switch pills" begin
    entry(m; kw...) = (; key = "m-$m", text = uppercase(m), url = "/region/11?measure=$m",
                       page = "/?region=11&measure=$m", kw...)
    sw = html(switch_pills([entry("a"; current = true), entry("b"), entry("c"; page = nothing)];
                           target = "#r", label = "Kartenwert:"))
    @test occursin("class=\"region-explorer-switch\"", sw) && occursin("<small>Kartenwert:</small>", sw)
    # The shown view is a marked pill that is no link; the others zoom with their address.
    @test occursin("<span aria-current=\"true\">A</span>", sw)
    @test !occursin("hx-get=\"/region/11?measure=a\"", sw) && !occursin("data-region-zoom=\"m-a\"", sw)
    @test occursin("hx-get=\"/region/11?measure=b\"", sw) && occursin("hx-target=\"#r\"", sw)
    @test occursin("href=\"/?region=11&amp;measure=b\"", sw) && occursin("hx-push-url=\"/?region=11&amp;measure=b\"", sw)
    @test occursin("data-region-zoom=\"m-b\"", sw)
    # `page = nothing` swaps in place only, as for any zoom link.
    @test occursin("hx-get=\"/region/11?measure=c\"", sw) && count("hx-push-url", sw) == 1
    @test !occursin(" · ", sw)
    # The current entry needs no page; an entry's own target wins.
    cur = html(switch_pills([(; key = "j-2024", text = "2024", url = "/r?jahr=2024", current = true),
                             entry("b"; target = "#v")]; target = "#r", label = "Stichtag:"))
    @test occursin("<span aria-current=\"true\">2024</span>", cur) && occursin("hx-target=\"#v\"", cur)
    # refused: a switch shows exactly one view, one pill marked active
    # (user direction 19mny0l, mutually exclusive pills)
    err = try switch_pills([entry("a"; current = true), entry("b"; current = true)]; target = "#r", label = "K:"); nothing catch x x end
    @test err isa ArgumentError && occursin("more than one", err.msg)
    # refused: a pill that zooms names its page address (decision 19v3e7l, address prong)
    @test_throws ArgumentError switch_pills([(; key = "k", text = "K", url = "/k")]; target = "#r", label = "K:")
    # The pill look is shared with the layout modes and fills the shown view in
    # the text colour, never Pico's primary blue (user direction 0zg2xyu).
    css = RegionExplorer._LAYOUT_CSS
    pill_rules = filter(l -> occursin("region-explorer-switch", l) || occursin("region-explorer-modes", l), split(css, '\n'))
    @test length(pill_rules) >= 4 && !any(l -> occursin("pico-primary", l), pill_rules)
    @test occursin("--pico-contrast-background", css) && occursin("span[aria-current]", css) &&
          occursin("button[aria-pressed=\"true\"]", css)
end

