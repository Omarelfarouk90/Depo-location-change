# --- Solution Validation and Visualization ---
function validate_solution(instance, solution, dist)
    println("\n--- Solution Validation ---")
    if solution === nothing
        println("Validation Failed: No solution to validate.")
        return false
    end
    
    all_customers = Set(keys(instance["customers"]))
    served_customers = Set(c.id for r in solution for c in instance["all_nodes"][r.seq[2:end-1]])
    
    unserved = setdiff(all_customers, served_customers)
    if !isempty(unserved)
        println("Validation FAILED: Unserved customers: $unserved")
        return false
    end
    println("Validation OK: All customers are served.")
    
    for (i, route) in enumerate(solution)
        if length(route.seq) > 2
            vehicle = instance["vehicles"][route.vehicle_id]
            is_feasible, _ = evaluate_route(route.seq, instance, dist, vehicle)
            if !is_feasible
                println("Validation FAILED: Route $i for vehicle $(route.vehicle_id) is infeasible.")
                return false
            end
        end
    end
    println("Validation OK: All routes are feasible.")
    return true
end

function plot_solution(instance, solution; out_path=nothing)
    p = plot(title="VRP Solution", legend=:outertopright, size=(800, 800))
    for d in values(instance["depots"])
        scatter!(p, [d.x], [d.y], markershape=:square, markercolor=:red, markersize=8, label="Depot $(d.id)")
    end
    xs = [c.x for c in values(instance["customers"])]
    ys = [c.y for c in values(instance["customers"])]
    scatter!(p, xs, ys, markercolor=:blue, markersize=2, label="Customers")
    
    used_routes = filter(r -> length(r.seq) > 2, solution)
    if !isempty(used_routes)
        colors = distinguishable_colors(length(used_routes), [RGB(0.5,0.5,0.5)])
        for (i, route) in enumerate(used_routes)
            seq = route.seq
            rx = [instance["all_nodes"][j].x for j in seq]
            ry = [instance["all_nodes"][j].y for j in seq]
            plot!(p, rx, ry, linecolor=colors[i], linewidth=1.5, alpha=0.8, label="")
        end
    end
    total_cost = solution_cost(solution, instance)
    plot!(p, title="VRP Solution: $(length(used_routes)) routes, Total Cost: $(@sprintf("%.1f", total_cost))")
    
    if out_path !== nothing savefig(p, out_path) end
    display(p)
end

function save_solution_json(instance, best_sol, out_path="solution_output.json")
    # Save solution in JSON format for Python visualization
    used_routes = filter(r -> length(r.seq) > 2, best_sol)
    
    routes_data = []
    for (i, r) in enumerate(used_routes)
        route_dict = Dict(
            "route_num" => i,
            "period" => r.period,
            "vehicle_id" => r.vehicle_id,
            "sequence" => [instance["all_nodes"][node_idx].id for node_idx in r.seq],
            "cost" => r.cost
        )
        push!(routes_data, route_dict)
    end
    
    solution_data = Dict(
        "total_cost" => solution_cost(best_sol, instance),
        "num_routes" => length(used_routes),
        "routes" => routes_data
    )
    
    open(out_path, "w") do f
        write(f, JSON.json(solution_data, 2))
    end
    println("Solution JSON saved to '$out_path'")
end

function display_solution_results(instance, best_sol, final_scores, elapsed)
    used_routes = filter(r -> length(r.seq) > 2, best_sol)
    num_used_routes = length(used_routes)
    
    # Calculate cost components
    routing_cost = 0.0
    for r in used_routes
        vehicle = instance["vehicles"][r.vehicle_id]
        vehicle_type = instance["vehicle_types"][vehicle.type_id]
        routing_cost += vehicle_type.fixed_cost + r.cost
    end
    depot_cost = calculate_depot_costs(best_sol, instance)
    final_cost = routing_cost + depot_cost

    println("\n=== FINAL SOLUTION SUMMARY ===")
    println("Elapsed Time: $(@sprintf("%.1f", elapsed)) seconds")
    println("Total Cost: $(@sprintf("%.2f", final_cost))")
    println("  ├─ Routing Cost (vehicles + travel): $(@sprintf("%.2f", routing_cost))")
    println("  └─ Depot Activation Cost: $(@sprintf("%.2f", depot_cost))")
    println("Number of Used Routes: $num_used_routes")
    println("Operator Scores: ", Dict(k => round(v, digits=2) for (k,v) in final_scores))
    
    # Display depot usage information
    println("\n--- Depot Usage ---")
    active_depots = Set{Int}()
    depot_vehicles = Dict{Int, Vector{Int}}()
    
    for r in used_routes
        vehicle = instance["vehicles"][r.vehicle_id]
        push!(active_depots, vehicle.start_depot)
        push!(active_depots, vehicle.end_depot)
        
        if !haskey(depot_vehicles, vehicle.start_depot)
            depot_vehicles[vehicle.start_depot] = Int[]
        end
        if !(vehicle.id in depot_vehicles[vehicle.start_depot])
            push!(depot_vehicles[vehicle.start_depot], vehicle.id)
        end
    end
    
    for depot_id in sort(collect(active_depots))
        depot = instance["depots"][depot_id]
        vehicles_using = get(depot_vehicles, depot_id, Int[])
        println("Depot $depot_id: Cost = €$(@sprintf("%.2f", depot.activation_cost)), Used by $(length(vehicles_using)) vehicle(s): $(join(vehicles_using, ", "))")
    end
    
    println("\n--- Route Details ---")

    for (i, r) in enumerate(used_routes)
        node_ids = join([instance["all_nodes"][node_idx].id for node_idx in r.seq], " → ")
        vehicle = instance["vehicles"][r.vehicle_id]
        vehicle_type = instance["vehicle_types"][vehicle.type_id]
        total_route_cost = vehicle_type.fixed_cost + r.cost
        println("Route $(i): period=$(r.period), vehicle=$(r.vehicle_id), total_cost=$(@sprintf("%.2f", total_route_cost))")
        println("  Sequence: $node_ids\n")
    end

    # Validate solution
    is_valid = validate_solution(instance, best_sol, build_distance_matrix(instance)[1])
    println("Solution Validity: $(is_valid ? "✅ VALID" : "❌ INVALID")")

    # Save solution as JSON for Python visualization and exact-solver warm start
    out_dir = joinpath(@__DIR__, "..", "artifacts")
    save_solution_json(instance, best_sol, joinpath(out_dir, "solution_output.json"))

    # Optional: plot (still saves PNG)
    plot_solution(instance, best_sol, out_path=joinpath(out_dir, "grocery_solution_heuristic.png"))
    println("Plot saved as 'artifacts/grocery_solution_heuristic.png'")
end
