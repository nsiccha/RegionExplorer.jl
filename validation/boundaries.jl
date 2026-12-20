# Run with the resolved RegionExplorer test environment:
# julia --project=/path/to/environment validation/boundaries.jl
# Select the existing affected contracts without running unrelated app/actions tests.
using Test

const testdir = normpath(joinpath(@__DIR__, "..", "test"))
@testset "RegionExplorer boundaries" begin
    include(joinpath(testdir, "boundaries.jl"))
    include(joinpath(testdir, "changelog.jl"))
end
println("BOUNDARY_ACCEPTANCE_COMPLETE Julia=", VERSION,
        " candidate=", readchomp(`git -C $(dirname(testdir)) rev-parse HEAD`))
