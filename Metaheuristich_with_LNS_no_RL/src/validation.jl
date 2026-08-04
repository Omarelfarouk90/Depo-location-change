# Solution validation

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
