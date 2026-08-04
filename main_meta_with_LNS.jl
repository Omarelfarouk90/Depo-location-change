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


include(joinpath(@__DIR__, "Metaheuristic_with_LNS+RL", "config.jl"))
include(joinpath(@__DIR__, "Metaheuristic_with_LNS+RL", "structures.jl"))
include(joinpath(@__DIR__, "Metaheuristic_with_LNS+RL", "travel_time.jl"))
include(joinpath(@__DIR__, "Metaheuristic_with_LNS+RL", "parsing.jl"))
include(joinpath(@__DIR__, "Metaheuristic_with_LNS+RL", "preprocessing.jl"))
include(joinpath(@__DIR__, "Metaheuristic_with_LNS+RL", "rl_bandit.jl"))
include(joinpath(@__DIR__, "Metaheuristic_with_LNS+RL", "operators.jl"))
include(joinpath(@__DIR__, "Metaheuristic_with_LNS+RL", "lns_operators.jl"))  # NEW: LNS destroy and repair operators
include(joinpath(@__DIR__, "Metaheuristic_with_LNS+RL", "local_search.jl"))
include(joinpath(@__DIR__, "Metaheuristic_with_LNS+RL", "adaptive_vns.jl"))
include(joinpath(@__DIR__, "Metaheuristic_with_LNS+RL", "validation_plot.jl"))

"""
    Run the end-to-end VRP grocery solver pipeline for a single instance. 
    -loads the input instance from the local data folder \\
    -builds the distance matrix and candidate lists \\
    -prints a run summary  \\
    -executes the hybrid VNS+LNS algorithm with RL-guided operator selection within the configured time limit,\\
    -reports results.  \\
    -renders the final solution plot to a PNG file in the current directory. \\
"""
function main()
    PATH = joinpath(@__DIR__, "data", "actual_instance21.txt")

    t_setup = time()
    instance = parse_grocery_file(PATH)
    dist, _ = build_distance_matrix(instance)
    candidates = build_candidate_lists(instance, dist, K_NEIGHBORS)
    setup_time = time() - t_setup

    println("=== VRP Grocery Solver with Hybrid VNS+LNS and RL ===")
    println("Instance: ", basename(PATH))
    println("Time limit: $(TIME_LIMIT == Inf ? "∞ (disabled)" : "$(TIME_LIMIT)s") | Max iterations: $(MAX_ITERATIONS == typemax(Int) ? "unlimited" : MAX_ITERATIONS)")
    println("Insertion method: $INITIAL_INSERTION_METHOD | Vehicle swap: $(ENABLE_VEHICLE_SWAP ? "on" : "off")")
    println("Destroy operators: $(join(ACTIVE_DESTROY_OPERATORS, ", "))")
    println("Repair operators: $(join(ACTIVE_REPAIR_OPERATORS, ", "))")
    println("Customers: $(length(instance["customers"]))")
    println("Vehicles: $(length(instance["vehicles"]))")
    println("\nStarting optimization...\n")

    t_algo = time()
    best_sol, final_scores, unserved_customers = adaptive_vns(instance, dist, candidates, time_limit=TIME_LIMIT)
    algo_time = time() - t_algo
    total_elapsed = setup_time + algo_time

    println("\n=== Hybrid VNS+LNS with RL Finished ===")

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

main()

