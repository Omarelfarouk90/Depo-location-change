# Test script to run instance1 with depot choice
include(joinpath(@__DIR__, "..", "Metaheuristic_with_LNS+RL", "solve_groceryvrp__benchmark_heuristicAVNS5_Update.jl"))

# Override the PATH to use our modified instance
PATH = joinpath(@__DIR__, "..", "data", "actual_instance1.txt")

println("="^60)
println("Running VRP solver on: $PATH")
println("This instance has 2 depots with different activation costs:")
println("  Depot 0: €50.0 activation cost")
println("  Depot 1: €75.0 activation cost")
println("Vehicles available at both depots for comparison.")
println("="^60)

# Parse instance
instance = parse_grocery_file(PATH)
dist = build_distance_matrix(instance)

# Run the optimization
 best_solution, scores, unserved = adaptive_vns(instance, dist, candidates)

# Display results
if best_solution !== nothing
    println("\n" * "="^60)
    println("FINAL SOLUTION SUMMARY")
    println("="^60)
    
    total_cost = solution_cost(best_solution, instance)
    println("Total Cost: €$(round(total_cost, digits=2))")
    
    # Calculate cost breakdown
    routing_cost = 0.0
    depot_cost = 0.0
    active_depots = Set{Int}()
    
    for r in best_solution
        if length(r.seq) > 2
            vehicle = instance["vehicles"][r.vehicle_id]
            vehicle_type = instance["vehicle_types"][vehicle.type_id]
            routing_cost += vehicle_type.fixed_cost + r.cost
            push!(active_depots, vehicle.start_depot)
            push!(active_depots, vehicle.end_depot)
        end
    end
    
    for depot_id in active_depots
        depot = instance["depots"][depot_id]
        depot_cost += depot.activation_cost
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
    else
        println("⚠ Multiple depots used. Checking if this is optimal...")
        for depot_id in active_depots
            println("  Depot $depot_id: €$(instance["depots"][depot_id].activation_cost)")
        end
    end
else
    println("No feasible solution found!")
end
