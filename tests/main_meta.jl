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


include(joinpath(@__DIR__, "..", "Metaheuristic","config.jl"))
include(joinpath(@__DIR__, "..", "Metaheuristic","structures.jl"))
include(joinpath(@__DIR__, "..", "Metaheuristic","travel_time.jl"))
include(joinpath(@__DIR__, "..", "Metaheuristic","parsing.jl"))
include(joinpath(@__DIR__, "..", "Metaheuristic","preprocessing.jl"))
include(joinpath(@__DIR__, "..", "Metaheuristic","rl_bandit.jl"))
include(joinpath(@__DIR__, "..", "Metaheuristic","operators.jl"))
include(joinpath(@__DIR__, "..", "Metaheuristic","local_search.jl"))
include(joinpath(@__DIR__, "..", "Metaheuristic","adaptive_vns.jl"))
include(joinpath(@__DIR__, "..", "Metaheuristic","validation_plot.jl"))

function main()
    PATH = joinpath(@__DIR__, "data", "grocery_instance_ors_instancep22.txt")
    instance = parse_grocery_file(PATH)
    dist, _ = build_distance_matrix(instance)
    candidates = build_candidate_lists(instance, dist, K_NEIGHBORS)
    
    println("Instance: ", basename(PATH))
    
    t0 = time()
        best_sol, final_scores, unserved_customers = adaptive_vns(instance, dist, candidates, time_limit=10)
        elapsed = time() - t0
    
    println("\n=== Adaptive VNS with multi-Bandit and Time-Dependency Finished ===")

        if best_sol === nothing
            println("No complete solution found. Unserved customers: $unserved_customers")
        else
            display_solution_results(instance, best_sol, final_scores, elapsed)
        end
    plot_solution(instance, best_sol, out_path="grocery_solution_heuristic.png")
end



main()

