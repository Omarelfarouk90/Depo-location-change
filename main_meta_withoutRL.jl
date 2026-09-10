# Add external packages
using DelimitedFiles
using Random
using Plots
using StatsBase
using DataStructures
using Printf
using JSON

# println("Current script directory: ", @__DIR__)
# println("Expected config path: ", joinpath(@__DIR__, "Metaheuristic", "config.jl"))
# println("Exists? ", isfile(joinpath(@__DIR__, "Metaheuristic", "config.jl")))
#time_dependent_norl.jl

include(joinpath(@__DIR__, "Metaheuristic_withoutRL","config_norl.jl"))
include(joinpath(@__DIR__, "Metaheuristic_withoutRL","time_dependent_config_norl.jl"))
include(joinpath(@__DIR__, "Metaheuristic_withoutRL","tdcalc_norl.jl"))
include(joinpath(@__DIR__, "Metaheuristic_withoutRL","structures_norl.jl"))
include(joinpath(@__DIR__, "Metaheuristic_withoutRL","parcing_norl.jl"))
include(joinpath(@__DIR__, "Metaheuristic_withoutRL","preprocessing_norl.jl"))
include(joinpath(@__DIR__, "Metaheuristic_withoutRL","operators_norl.jl"))
include(joinpath(@__DIR__, "Metaheuristic_withoutRL","lns_operators_norl.jl"))  # NEW: LNS destroy and repair operators
include(joinpath(@__DIR__, "Metaheuristic_withoutRL","avns_norl.jl"))
include(joinpath(@__DIR__, "Metaheuristic_withoutRL","validation_plot_norl.jl"))

function main()
    PATH = joinpath(@__DIR__, "data", "actual_instance16_centerpick.txt")

    t_setup = time()
    instance = parse_grocery_file(PATH)
    dist, _ = build_distance_matrix(instance)
    candidates = build_candidate_lists(instance, dist, K_NEIGHBORS)
    setup_time = time() - t_setup

    println("=== VRP Grocery Solver with Uniform VNS+LNS (LNS) ===")
    println("Instance: ", basename(PATH))
    println("Time limit: $(TIME_LIMIT == Inf ? "∞ (disabled)" : "$(TIME_LIMIT)s") | Max iterations: $MAX_ITERATIONS")
    println("Customers: $(length(instance["customers"]))")
    println("Vehicles: $(length(instance["vehicles"]))")
    println("\nUsing Uniform Large Neighborhood Search (LNS)")
    println("Operators have constant probability of being selected\n")
    println("Starting optimization...\n")

    t_algo = time()
    best_sol, final_scores, unserved_customers = adaptive_vns(instance, dist, candidates, time_limit=TIME_LIMIT)
    algo_time = time() - t_algo
    total_elapsed = setup_time + algo_time

    println("\n=== Uniform VNS+LNS (ALNS) Finished ===")

    if best_sol === nothing
        println("No complete solution found. Unserved customers: $unserved_customers")
    else
        display_solution_results(instance, best_sol, final_scores, algo_time)
    end

    println("\n--- Computation Timer ---")
    println("Setup time: $(round(setup_time, digits=2))s")
    println("Algorithm time ($MAX_ITERATIONS iterations): $(round(algo_time, digits=2))s")
    println("Total time: $(round(total_elapsed, digits=2))s")

    plot_solution(instance, best_sol, out_path="grocery_solution_heuristic.png")
end

# function main()
#     try
#         instance = parse_grocery_file(PATH)
#         dist, _ = build_distance_matrix(instance)
#         candidates = build_candidate_lists(instance, dist, K_NEIGHBORS)
#         println("Built candidate lists with k=$K_NEIGHBORS")

#         t0 = time()
#         best_sol, final_scores, unserved_customers = adaptive_vns(instance, dist, candidates, time_limit=TIME_LIMIT)
#         elapsed = time() - t0

#         println("\n=== Adaptive VNS with Time-Dependency Finished ===")

#         if best_sol === nothing
#             println("No complete solution found. Unserved customers: $unserved_customers")
#         else
#             display_solution_results(instance, best_sol, final_scores, elapsed)
#         end

#     catch e
#         if isa(e, SystemError) && occursin("no such file", e.msg)
#             println("\nError: A required file was not found. Please ensure '$PATH' exists in the same directory.")
#         else
#             rethrow(e)
#         end
#     end
# end

main()
