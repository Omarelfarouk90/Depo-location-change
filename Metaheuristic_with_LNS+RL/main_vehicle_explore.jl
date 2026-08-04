# Add external packages
using DelimitedFiles
using Random
using Plots
using StatsBase
using DataStructures
using Printf

# println("Current script directory: ", @__DIR__)
# println("Expected config path: ", joinpath(@__DIR__, "Metaheuristic", "config.jl"))
# println("Exists? ", isfile(joinpath(@__DIR__, "Metaheuristic", "config.jl")))


include("config.jl"))
include("structures.jl"))
include("travel_time.jl"))
include("parsing.jl"))
include("preprocessing.jl"))
include("rl_bandit.jl"))
include("operators.jl"))
include("lns_operators.jl"))  # NEW: LNS destroy and repair operators
include("local_search.jl"))
include("adaptive_vns_with_vehicle_exploration.jl"))
include("validation_plot.jl"))

function main()
    PATH = joinpath(@__DIR__, "data", "actual_instance20.txt")
    instance = parse_grocery_file(PATH)
    dist, _ = build_distance_matrix(instance)
    candidates = build_candidate_lists(instance, dist, K_NEIGHBORS)

    println("=== VRP Grocery Solver with Hybrid VNS+LNS and RL ===")
    println("Instance: ", basename(PATH))
    println("Time limit: $(TIME_LIMIT)s")
    println("Customers: $(length(instance["customers"]))")
    println("Vehicles: $(length(instance["vehicles"]))")
    println("\nStarting optimization...\n")

    t0 = time()
    best_sol, final_scores, unserved_customers = adaptive_vns_with_vehicle_exploration(instance, dist, candidates, time_limit=TIME_LIMIT)
    elapsed = time() - t0

    println("\n=== Hybrid VNS+LNS with RL Finished ===")

    if best_sol === nothing
        println("No complete solution found. Unserved customers: $unserved_customers")
    else
        display_solution_results(instance, best_sol, final_scores, elapsed)
    end

    plot_solution(instance, best_sol, out_path="grocery_solution_with_vehicle_exploration.png")
end

main()

