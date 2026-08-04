# Visualization functions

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

function display_solution_results(instance, best_sol, final_scores, elapsed)
    final_cost = solution_cost(best_sol, instance)
    used_routes = filter(r -> length(r.seq) > 2, best_sol)
    num_used_routes = length(used_routes)

    println("\n=== FINAL SOLUTION SUMMARY ===")
    println("Elapsed Time: $(@sprintf("%.1f", elapsed)) seconds")
    println("Total Cost: $(@sprintf("%.2f", final_cost))")
    println("Number of Used Routes: $num_used_routes")
    if isa(final_scores, OperatorWeights)
        println("Operator Weights: ", Dict(k => round(v, digits=2) for (k,v) in final_scores.weights))
    else
        println("Operator Scores: ", Dict(k => round(v, digits=2) for (k,v) in final_scores))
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

    is_valid = validate_solution(instance, best_sol, build_distance_matrix(instance)[1])
    println("Solution Validity: $(is_valid ? "✅ VALID" : "❌ INVALID")")

    plot_solution(instance, best_sol, out_path="grocery_solution_heuristic.png")
    println("Plot saved as 'grocery_solution_heuristic.png'")
end
