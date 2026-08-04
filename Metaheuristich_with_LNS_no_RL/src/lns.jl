# LNS destroy and repair operators

function random_destroy(routes, num_remove, instance)
    all_customer_positions = []
    for (r_idx, route) in enumerate(routes)
        for pos in 2:length(route.seq)-1
            node_idx = route.seq[pos]
            node = instance["all_nodes"][node_idx]
            if isa(node, Customer)
                push!(all_customer_positions, (r_idx, pos, node_idx))
            end
        end
    end
    if isempty(all_customer_positions) || num_remove == 0
        return []
    end
    num_to_remove = min(num_remove, length(all_customer_positions))
    selected = sample(all_customer_positions, num_to_remove, replace=false)
    return [node_idx for (_, _, node_idx) in selected]
end

function worst_destroy(routes, num_remove, instance, dist)
    customer_costs = []
    for (r_idx, route) in enumerate(routes)
        for pos in 2:length(route.seq)-1
            node_idx = route.seq[pos]
            node = instance["all_nodes"][node_idx]
            if isa(node, Customer)
                prev_idx = route.seq[pos-1]
                next_idx = route.seq[pos+1]
                cost_before = dist[prev_idx, node_idx] + dist[node_idx, next_idx]
                cost_after = dist[prev_idx, next_idx]
                removal_saving = cost_before - cost_after
                push!(customer_costs, (removal_saving, r_idx, pos, node_idx))
            end
        end
    end
    if isempty(customer_costs) || num_remove == 0
        return []
    end
    sort!(customer_costs, by=x->x[1])
    num_to_remove = min(num_remove, length(customer_costs))
    return [node_idx for (_, _, _, node_idx) in customer_costs[1:num_to_remove]]
end

function related_destroy(routes, num_remove, instance, dist)
    all_customer_indices = []
    for route in routes
        for pos in 2:length(route.seq)-1
            node_idx = route.seq[pos]
            node = instance["all_nodes"][node_idx]
            if isa(node, Customer)
                push!(all_customer_indices, node_idx)
            end
        end
    end
    if isempty(all_customer_indices) || num_remove == 0
        return []
    end
    seed_idx = rand(all_customer_indices)
    removed = [seed_idx]
    remaining = setdiff(all_customer_indices, [seed_idx])
    while length(removed) < min(num_remove, length(all_customer_indices))
        if isempty(remaining)
            break
        end
        min_dist = Inf
        closest_idx = nothing
        for cand_idx in remaining
            for rem_idx in removed
                d = dist[rem_idx, cand_idx]
                if d < min_dist
                    min_dist = d
                    closest_idx = cand_idx
                end
            end
        end
        if closest_idx !== nothing
            push!(removed, closest_idx)
            setdiff!(remaining, [closest_idx])
        else
            break
        end
    end
    return removed
end

function shaw_destroy(routes, num_remove, instance, dist)
    all_customer_indices = []
    for route in routes
        for pos in 2:length(route.seq)-1
            node_idx = route.seq[pos]
            node = instance["all_nodes"][node_idx]
            if isa(node, Customer)
                push!(all_customer_indices, node_idx)
            end
        end
    end
    if isempty(all_customer_indices) || num_remove == 0
        return []
    end
    seed_idx = rand(all_customer_indices)
    removed = [seed_idx]
    remaining = setdiff(all_customer_indices, [seed_idx])
    seed_node = instance["all_nodes"][seed_idx]
    w_dist = 0.4; w_time = 0.3; w_demand = 0.3
    while length(removed) < min(num_remove, length(all_customer_indices))
        if isempty(remaining)
            break
        end
        min_relatedness = Inf
        best_idx = nothing
        for cand_idx in remaining
            cand_node = instance["all_nodes"][cand_idx]
            dist_similarity = dist[seed_idx, cand_idx] / 100.0
            time_diff = abs(seed_node.ready - cand_node.ready) + abs(seed_node.due - cand_node.due)
            time_similarity = time_diff / 1000.0
            demand_diff = sum(abs.(seed_node.demands .- cand_node.demands))
            demand_similarity = demand_diff / 50.0
            relatedness = w_dist * dist_similarity + w_time * time_similarity + w_demand * demand_similarity
            if relatedness < min_relatedness
                min_relatedness = relatedness
                best_idx = cand_idx
            end
        end
        if best_idx !== nothing
            push!(removed, best_idx)
            setdiff!(remaining, [best_idx])
        else
            break
        end
    end
    return removed
end

function remove_customers_from_routes!(routes, customer_indices_to_remove, instance, dist)
    nodes_to_remove = Set(customer_indices_to_remove)
    for (r_idx, route) in enumerate(routes)
        new_seq = [node_idx for node_idx in route.seq if !(node_idx in nodes_to_remove)]
        if length(new_seq) != length(route.seq)
            vehicle = instance["vehicles"][route.vehicle_id]
            feasible, new_route = evaluate_route(new_seq, instance, dist, vehicle)
            if feasible
                routes[r_idx] = new_route
            else
                start_depot_idx = instance["node_map"][vehicle.start_depot]
                end_depot_idx = instance["node_map"][vehicle.end_depot]
                feasible_empty, empty_route = evaluate_route([start_depot_idx, end_depot_idx], instance, dist, vehicle)
                if feasible_empty
                    routes[r_idx] = empty_route
                end
            end
        end
    end
end

function greedy_repair!(routes, customer_ids_to_insert, instance, dist)
    node_map = instance["node_map"]
    for cust_id in customer_ids_to_insert
        cust_idx = node_map[cust_id]
        best_insertion = nothing
        best_cost_increase = Inf
        for (r_idx, route) in enumerate(routes)
            vehicle = instance["vehicles"][route.vehicle_id]
            for pos in 2:length(route.seq)
                new_seq = vcat(route.seq[1:pos-1], [cust_idx], route.seq[pos:end])
                feasible, new_route = evaluate_route(new_seq, instance, dist, vehicle)
                if feasible
                    cost_increase = new_route.cost - route.cost
                    if cost_increase < best_cost_increase
                        best_cost_increase = cost_increase
                        best_insertion = (r_idx, pos, new_route)
                    end
                end
            end
        end
        if best_insertion !== nothing
            r_idx, pos, new_route = best_insertion
            routes[r_idx] = new_route
        else
            return false
        end
    end
    return true
end

function regret_repair!(routes, customer_ids_to_insert, instance, dist; k::Int=2)
    node_map = instance["node_map"]
    uninserted = Set(customer_ids_to_insert)
    while !isempty(uninserted)
        best_regret = -Inf
        best_customer = nothing
        best_insertion = nothing
        for cust_id in uninserted
            cust_idx = node_map[cust_id]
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
                return false
            end
            sort!(insertion_options, by=x->x[1])
            regret_value = if length(insertion_options) >= k
                insertion_options[k][1] - insertion_options[1][1]
            else
                insertion_options[1][1]
            end
            if regret_value > best_regret
                best_regret = regret_value
                best_customer = cust_id
                best_insertion = insertion_options[1]
            end
        end
        if best_insertion !== nothing && best_customer !== nothing
            cost_increase, r_idx, pos, new_route = best_insertion
            routes[r_idx] = new_route
            delete!(uninserted, best_customer)
        else
            return false
        end
    end
    return true
end

function lns_iteration(routes, instance, dist, destroy_weights, repair_weights; 
                       min_destroy_pct=0.10, max_destroy_pct=0.30)
    working_routes = deepcopy(routes)
    total_customers = 0
    for route in working_routes
        for pos in 2:length(route.seq)-1
            node_idx = route.seq[pos]
            if isa(instance["all_nodes"][node_idx], Customer)
                total_customers += 1
            end
        end
    end
    if total_customers == 0
        return working_routes, 0.0, "none", "none"
    end
    destroy_pct = min_destroy_pct + rand() * (max_destroy_pct - min_destroy_pct)
    num_to_remove = max(1, min(total_customers, Int(ceil(total_customers * destroy_pct))))
    destroy_op = select_operator_roulette(destroy_weights)
    removed_indices = if destroy_op == "random"
        random_destroy(working_routes, num_to_remove, instance)
    elseif destroy_op == "worst"
        worst_destroy(working_routes, num_to_remove, instance, dist)
    elseif destroy_op == "related"
        related_destroy(working_routes, num_to_remove, instance, dist)
    elseif destroy_op == "shaw"
        shaw_destroy(working_routes, num_to_remove, instance, dist)
    else
        random_destroy(working_routes, num_to_remove, instance)
    end
    if isempty(removed_indices)
        return working_routes, 0.0, destroy_op, "none"
    end
    removed_customer_ids = []
    for node_idx in removed_indices
        node = instance["all_nodes"][node_idx]
        if isa(node, Customer)
            push!(removed_customer_ids, node.id)
        end
    end
    remove_customers_from_routes!(working_routes, removed_indices, instance, dist)
    repair_op = select_operator_roulette(repair_weights)
    repaired = if repair_op == "greedy"
        greedy_repair!(working_routes, removed_customer_ids, instance, dist)
    elseif repair_op == "regret2"
        regret_repair!(working_routes, removed_customer_ids, instance, dist, k=2)
    elseif repair_op == "regret3"
        regret_repair!(working_routes, removed_customer_ids, instance, dist, k=3)
    else
        greedy_repair!(working_routes, removed_customer_ids, instance, dist)
    end
    if !repaired
        return routes, 0.0, destroy_op, repair_op
    end
    old_cost = solution_cost(routes, instance)
    new_cost = solution_cost(working_routes, instance)
    improvement = old_cost - new_cost
    return working_routes, improvement, destroy_op, repair_op
end
