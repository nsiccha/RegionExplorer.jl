# A landing that adds or changes public API bumps the patch version and adds its
# entry under a new heading at the top of CHANGELOG.md (user decision 0uokyy9),
# so a dependant can state that version as its [compat] floor. Two landings that
# bump at once then collide on that heading, never on a shared number.
@testset "CHANGELOG.md's newest version is Project.toml's version" begin
    headings = VersionNumber[]
    # eachline strips "\n" and "\r\n" alike: a Windows checkout writes CRLF.
    for line in eachline(joinpath(pkgdir(RegionExplorer), "CHANGELOG.md"))
        m = match(r"^## (\d+\.\d+\.\d+)\s*$", line)
        m === nothing || push!(headings, VersionNumber(m[1]))
    end
    @test !isempty(headings)
    @test first(headings) == pkgversion(RegionExplorer)
    @test allunique(headings)
    @test issorted(headings; rev = true)
end
