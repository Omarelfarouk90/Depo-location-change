# Add external packages
using DelimitedFiles
using Random
using Plots
using StatsBase
using DataStructures
using Printf
using JuMP
using HiGHS  # Using HiGHS instead of Gurobi (open-source, no license needed)


include(joinpath(@__DIR__, "Exact solver","config_exact.jl"))
include(joinpath(@__DIR__, "Exact solver","struct_exact.jl"))
include(joinpath(@__DIR__, "Exact solver","parsing_exact.jl"))
include(joinpath(@__DIR__, "Exact solver","timetravel_exact.jl"))
include(joinpath(@__DIR__, "Exact solver","model_exact.jl"))


# --- Run the solver ---
PATH = joinpath(@__DIR__, "data", "actual_instance1_limittw.txt")
println("Instance: ", basename(PATH))
    #instance = parse_grocery_file(PATH)
solve_vrp_from_file(PATH,time_limit_sec=60)