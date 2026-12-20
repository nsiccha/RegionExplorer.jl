html(x) = sprint(show, "text/html", x)

# Exercise the same literal data in Julia and in the chart's click handlers.
action_queries() = ["", "Kreis-01004", "Süd \"A\" \\ B", join(Char.(0:31)),
                    "</ScRiPt><script>unexpected()</script>", "<!--", "a\u2028b\u2029c", "🗺 & < >"]

# The data attribute a browser would read from the generated link.
function link_action(q; table)
    entry = (; key = "a", text = "A", url = "/region/a", page = "/?region=a", table, q)
    link = html(zoom_link(entry; target = "#map"))
    action = match(r"data-region-action=\"([^\"]*)\"", link).captures[1]
    return replace(action, "&quot;" => "\"", "&#39;" => "'", "&lt;" => "<", "&gt;" => ">", "&amp;" => "&")
end
