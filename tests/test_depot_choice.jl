# Test depot choice on modified instance1
push!(LOAD_PATH, joinpath(@__DIR__, ".."))
using Random
using StatsBase
using Printf

include(joinpath(@__DIR__, "..", "Metaheuristic_with_LNS+RL", "config.jl"))
include(joinpath(@__DIR__, "..", "Metaheuristic_with_LNS+RL", "parsing.jl"))
include(joinpath(@__DIR__, "..", "Metaheuristic_with_LNS+RL", "structures.jl"))
include(joinpath(@__DIR__, "..", "Metaheuristic_with_LNS+RL", "operators.jl"))
include(joinpath(@__DIR__, "..", "Metaheuristic_with_LNS+RL", "local_search.jl"))
include(joinpath(@__DIR__, "..", "Metaheuristic_with_LNS+RL", "adaptive_vns.jl"))
include(joinpath(@__DIR__, "..", "Metaheuristic_with_LNS+RL", "lns_operators.jl"))
include(joinpath(@__DIR__, "..", "Metaheuristic_with_LNS+RL", "rl_bandit.jl"))
include(joinpath(@__DIR__, "..", "Metaheuristic_with_LNS+RL", "preprocessing.jl"))
include(joinpath(@__DIR__, "..", "Metaheuristic_with_LNS+RL", "travel_time.jl"))

# Configuration
const TIME_LIMIT = 60.0  # Short run for testing
Random.seed!(42)

# Instance file
PATH = "data/actual_instance1.txt"

println("="^60)
println("Running VRP solver on: $PATH")
println("This instance has 2 depots with different activation costs:")
println("  Depot 0: €50.0 activation cost")
println("  Depot 1: €75.0 activation cost")
println("Vehicles available at both depots for comparison.")
println("Time limit: $(TIME_LIMIT)s")
println("="^60)

# Parse instance
instance = parse_grocery_file(PATH)

# Build distance matrix
dist, time_matrix = build_distance_matrix(instance)

# Build candidates list
candidates = build_candidate_lists(instance, dist, K_NEIGHBORS)

# Display available vehicles
println("\n--- Available Vehicles ---")
for (v_id, v) in instance["vehicles"]
    vt = instance["vehicle_types"][v.type_id]
    start_depot = instance["depots"][v.start_depot]
    println("  Vehicle $v_id: type=$(v.type_id) ($(vt.name)), start_depot=$(v.start_depot) (€$(start_depot.activation_cost)), periods=$(v.periods)")
end

# Run the optimization
println("\nStarting optimization...")
best_solution, scores, unserved = adaptive_vns(instance, dist, candidates; time_limit=TIME_LIMIT)

# Display results
if best_solution !== nothing && !isempty(best_solution)
    println("\n" * "="^60)
    println("FINAL SOLUTION SUMMARY")
    println("="^60)
    
    total_cost = solution_cost(best_solution, instance)
    println("Total Cost: €$(round(total_cost, digits=2))")
    
    # Calculate cost breakdown
    routing_cost = 0.0
    active_depots = Set{Int}()
    
    for r in best_solution
        if length(r.seq) > 2
            vehicle = instance["vehicles"][r.vehicle_id]
            vehicle_type = instance["vehicle_types"][vehicle.type_id]
            global routing_cost += vehicle_type.fixed_cost + r.cost
            push!(active_depots, vehicle.start_depot)
            push!(active_depots, vehicle.end_depot)
        end
    end
    
    depot_cost = 0.0
    for depot_id in active_depots
        depot = instance["depots"][depot_id]
        global depot_cost += depot.activation_cost
    end
    
    println("  ├─ Routing Cost (vehicles + travel): €$(round(routing_cost, digits=2))")
    println("  └─ Depot Activation Cost: €$(round(depot_cost, digits=2))")
    
    println("\n--- Routes ---")
    for (i, r) in enumerate(best_solution)
        if length(r.seq) > 2
            vehicle = instance["vehicles"][r.vehicle_id]
            vehicle_type = instance["vehicle_types"][vehicle.type_id]
            depot = instance["depots"][vehicle.start_depot]
            println("Route $i: period=$(r.period), vehicle=$(r.vehicle_id) (type=$(vehicle.type_id)), depot=$(vehicle.start_depot) (€$(depot.activation_cost)), travel_cost=$(round(r.cost, digits=2)), fixed_cost=$(vehicle_type.fixed_cost)")
        end
    end
    
    println("\n--- Active Depots ---")
    for depot_id in sort(collect(active_depots))
        depot = instance["depots"][depot_id]
        vehicles_using = [r.vehicle_id for r in best_solution if length(r.seq) > 2 && instance["vehicles"][r.vehicle_id].start_depot == depot_id]
        println("Depot $depot_id: Activation Cost = €$(depot.activation_cost), Used by $(length(vehicles_using)) vehicle(s): $(vehicles_using)")
    end
    
    println("\n--- Depot Selection Analysis ---")
    if length(active_depots) == 1
        depot_id = first(active_depots)
        println("✓ OPTIMAL: Only Depot $depot_id is used (€$(instance["depots"][depot_id].activation_cost) activation cost)")
        println("  This saves on activation costs compared to using both depots.")
    else
        println("⚠ Multiple depots used. Total activation cost: €$(round(depot_cost, digits=2))")
        println("  Depots used: $(sort(collect(active_depots)))")
        println("  This may be optimal if the routing savings outweigh the extra depot cost.")
    end
else
    println("No feasible solution found!")
end
