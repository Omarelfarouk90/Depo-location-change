# Test depot choice on Metaheuristic (original)
push!(LOAD_PATH, joinpath(@__DIR__, ".."))
using Random
using StatsBase
using Printf

include(joinpath(@__DIR__, "..", "Metaheuristic", "parsing.jl"))
include(joinpath(@__DIR__, "..", "Metaheuristic", "structures.jl"))
include(joinpath(@__DIR__, "..", "Metaheuristic", "operators.jl"))
include(joinpath(@__DIR__, "..", "Metaheuristic", "local_search.jl"))
include(joinpath(@__DIR__, "..", "Metaheuristic", "adaptive_vns.jl"))
include(joinpath(@__DIR__, "..", "Metaheuristic", "rl_bandit.jl"))
include(joinpath(@__DIR__, "..", "Metaheuristic", "preprocessing.jl"))
include(joinpath(@__DIR__, "..", "Metaheuristic", "travel_time.jl"))

# Configuration
const TIME_LIMIT = 60.0
const BANDIT_EPSILON = 0.25
const BANDIT_ALPHA = 0.11
Random.seed!(42)

PATH = "data/actual_instance1.txt"

println("="^60)
println("Testing Metaheuristic (original) with Depot Choice")
println("="^60)

# Parse instance
instance = parse_grocery_file(PATH)
dist, time_matrix = build_distance_matrix(instance)
candidates = build_candidate_lists(instance, dist, 3)

# Display available vehicles
println("\n--- Available Vehicles ---")
for (v_id, v) in instance["vehicles"]
    vt = instance["vehicle_types"][v.type_id]
    start_depot = instance["depots"][v.start_depot]
    println("  Vehicle $v_id: type=$(v.type_id), depot=$(v.start_depot) (€$(start_depot.activation_cost))")
end

# Run optimization
println("\nStarting optimization...")
best_solution, scores, unserved = adaptive_vns(instance, dist, candidates; time_limit=TIME_LIMIT)

# Display results
if best_solution !== nothing && !isempty(best_solution)
    println("\n" * "="^60)
    println("RESULTS")
    println("="^60)
    
    total_cost = solution_cost(best_solution, instance)
    println("Total Cost: €$(round(total_cost, digits=2))")
    
    # Track depots used
    active_depots = Set{Int}()
    for r in best_solution
        if length(r.seq) > 2
            vehicle = instance["vehicles"][r.vehicle_id]
            push!(active_depots, vehicle.start_depot)
        end
    end
    
    depot_cost = 0.0
    for depot_id in active_depots
        depot = instance["depots"][depot_id]
        depot_cost += depot.activation_cost
    end
    
    println("Depot Activation Cost: €$(round(depot_cost, digits=2))")
    println("Active Depots: $(sort(collect(active_depots)))")
    
    println("\n--- Routes ---")
    for (i, r) in enumerate(best_solution)
        if length(r.seq) > 2
            vehicle = instance["vehicles"][r.vehicle_id]
            depot = instance["depots"][vehicle.start_depot]
            println("Route $i: vehicle=$(r.vehicle_id), depot=$(vehicle.start_depot) (€$(depot.activation_cost))")
        end
    end
else
    println("No feasible solution found!")
end
