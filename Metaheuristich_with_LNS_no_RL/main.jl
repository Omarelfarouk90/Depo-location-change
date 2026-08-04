#!/usr/bin/env julia
#=
VRP Grocery Solver - Main Entry Point
Modular implementation with ALNS-style roulette wheel operator selection
=#

# Add the src directory to the load path
push!(LOAD_PATH, @__DIR__)

# Required packages
using DelimitedFiles
using Random
using Plots
using StatsBase
using DataStructures
using Printf

# Load modules
include("src/config.jl")
include("src/types.jl")
include("src/time_dependent.jl")
include("src/io.jl")
include("src/operators_alns.jl")
include("src/route_eval.jl")
include("src/initial_solution.jl")
include("src/local_search.jl")
include("src/lns.jl")
include("src/vns.jl")
include("src/validation.jl")
include("src/visualization.jl")

# Set random seed
Random.seed!(RANDOM_SEED)

function main()
    # Path to instance file - adjust as needed
    PATH = joinpath(@__DIR__, "..", "data", "actual_instance1_limittw.txt")
    
    if !isfile(PATH)
        println("Error: Instance file not found at: $PATH")
        println("Please ensure the data file exists or update the PATH variable.")
        return
    end
    
    println("=== VRP Grocery Solver with Hybrid VNS+LNS (ALNS) ===")
    println("Instance: ", basename(PATH))
    println("Time limit: $(TIME_LIMIT)s")
    
    instance = parse_grocery_file(PATH)
    dist, _ = build_distance_matrix(instance)
    candidates = build_candidate_lists(instance, dist, K_NEIGHBORS)
    
    println("Customers: $(length(instance["customers"]))")
    println("Vehicles: $(length(instance["vehicles"]))")
    println("\nStarting optimization...\n")
    
    t0 = time()
    best_sol, final_scores, unserved_customers = adaptive_vns(instance, dist, candidates, time_limit=TIME_LIMIT)
    elapsed = time() - t0
    
    println("\n=== Hybrid VNS+LNS Finished ===")

    if best_sol === nothing
        println("No complete solution found. Unserved customers: $unserved_customers")
    else
        display_solution_results(instance, best_sol, final_scores, elapsed)
    end
end

# Run the solver
if abspath(PROGRAM_FILE) == @__FILE__
    main()
end
