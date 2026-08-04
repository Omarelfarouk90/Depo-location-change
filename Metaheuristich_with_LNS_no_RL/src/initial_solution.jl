# Initial solution construction

function initial_solution_regret(instance, dist; regret_k::Int=2)
    customers = collect(keys(instance["customers"]))
    vehicles = collect(values(instance["vehicles"]))
    routes = Route[]
    for period in 1:3
        period_vehicles = [v for v in vehicles if period in v.periods]
        for vehicle in period_vehicles
            start_depot_idx = instance["node_map"][vehicle.start_depot]
            end_depot_idx = instance["node_map"][vehicle.end_depot]
            feasible, route_obj = evaluate_route([start_depot_idx, end_depot_idx], instance, dist, vehicle)
            if feasible
                push!(routes, route_obj)
            end
        end
    end
    unassigned = Set(customers)
    while !isempty(unassigned)
        customer_regrets = []
        for cust_id in collect(unassigned)
            cust_idx = instance["node_map"][cust_id]
            insertion_options = []
            for (r_idx, route) in enumerate(routes)
                vehicle = instance["vehicles"][route.vehicle_id]
                for pos in 2:length(route.seq)
                    new_seq = vcat(route.seq[1:pos-1], [cust_idx], route.seq[pos:end])
                    feasible, new_route = evaluate_route(new_seq, instance, dist, vehicle)
                    if feasible
                        cost_increase = new_route.cost - route.cost
                        push!(insertion_options, (cost_increase, r_idx, pos, new_route))
                    end
                end
            end
            if isempty(insertion_options)
                @warn "Customer $cust_id cannot be feasibly inserted. Remaining unassigned: $(length(unassigned))"
                return routes, collect(unassigned)
            end
            sort!(insertion_options, by = first)
            regret_val = if length(insertion_options) >= regret_k
                insertion_options[regret_k][1] - insertion_options[1][1]
            else
                insertion_options[1][1]
            end
            push!(customer_regrets, (regret_val, insertion_options[1], cust_id))
        end
        sort!(customer_regrets, by = first, rev = true)
        best_choice = customer_regrets[1]
        best_insertion_info = best_choice[2]
        cust_to_insert_id = best_choice[3]
        route_to_update_idx = best_insertion_info[2]
        new_route_obj = best_insertion_info[4]
        routes[route_to_update_idx] = new_route_obj
        pop!(unassigned, cust_to_insert_id)
    end
    return routes, []
end
