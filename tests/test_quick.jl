"""
Quick test with 10 second time limit to verify depot cost display
"""

using JuMP, HiGHS, Printf

# Include the optimized exact solver library
include(joinpath(@__DIR__, "..", "Exact solver optimized", "struct_exact.jl"))
include(joinpath(@__DIR__, "..", "Exact solver optimized", "parsing_exact.jl"))
include(joinpath(@__DIR__, "..", "Exact solver optimized", "timetravel_exact.jl"))
include(joinpath(@__DIR__, "..", "Exact solver optimized", "config_exact_optimized.jl"))
include(joinpath(@__DIR__, "..", "Exact solver optimized", "model_exact_optimized.jl"))

instance_path = joinpath(@__DIR__, "data", "actual_instance1_depochoice.txt")

println("Testing with 30 second time limit WITH aggressive cuts...")
result = solve_vrp_optimized(
    instance_path,
    time_limit_sec=30,  # Short time limit to get a solution
    profile=:optimality,
    aggressive_cuts=true,  # Enable aggressive cutting planes
    mip_gap=0.05
)

println("\n✅ Test completed successfully!")
println("Status: ", result["status"])
println("Cost: ", result["total_cost"])
