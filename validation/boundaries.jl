# Run with the resolved RegionExplorer test environment:
# julia --project=/path/to/environment validation/boundaries.jl
# Select the existing affected contracts without running unrelated app/actions tests.
using Test, RegionExplorer, HTMXObjects, AlgebraOfVega

const testdir = normpath(joinpath(@__DIR__, "..", "test"))
const selected = Set([
    "German formatting", "Compact German numbers", "Risk helpers",
    "A region among its neighbours", "Geometry by address", "Funnel plot",
])
const seen = Set{String}()
source = joinpath(testdir, "runtests.jl")
for expression in Meta.parseall(read(source, String); filename = source).args
    expression isa Expr && expression.head === :macrocall || continue
    expression.args[1] === Symbol("@testset") || continue
    name = expression.args[3]
    name in selected || continue
    Core.eval(@__MODULE__, expression)
    push!(seen, name)
end
@test seen == selected
include(joinpath(testdir, "boundaries.jl"))
include(joinpath(testdir, "changelog.jl"))
println("BOUNDARY_ACCEPTANCE_COMPLETE Julia=", VERSION,
        " candidate=", readchomp(`git -C $(dirname(testdir)) rev-parse HEAD`))
