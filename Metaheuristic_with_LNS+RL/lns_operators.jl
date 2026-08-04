# Large Neighborhood Search (LNS) Destroy and Repair Operators
# These operators help escape local minima by removing and reinserting customers

# ===========================
# DESTROY OPERATORS
# ===========================

"""
Select random customers to remove from the current routes.

Collects all customer positions across routes, samples up to `num_remove`
without replacement, and returns the corresponding node indices for removal.
"""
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

"""
Select customers with the worst cost contribution for removal.

Computes the saving from removing each customer (edge before vs after), sorts
by lowest saving, and returns the node indices of the worst customers to remove.
"""
function worst_destroy(routes, num_remove, instance, dist)
    customer_costs = []
    
    for (r_idx, route) in enumerate(routes)
        for pos in 2:length(route.seq)-1
            node_idx = route.seq[pos]
            node = instance["all_nodes"][node_idx]
            if isa(node, Customer)
                # Calculate removal cost benefit
                prev_idx = route.seq[pos-1]
                next_idx = route.seq[pos+1]
                
                # Cost before removal
                cost_before = dist[prev_idx, node_idx] + dist[node_idx, next_idx]
                # Cost after removal (direct connection)
                cost_after = dist[prev_idx, next_idx]
                
                removal_saving = cost_before - cost_after
                push!(customer_costs, (removal_saving, r_idx, pos, node_idx))
            end
        end
    end
    
    if isempty(customer_costs) || num_remove == 0
        return []
    end
    
    # Sort by removal saving (least saving = worst customers)
    sort!(customer_costs, by=x->x[1])
    
    num_to_remove = min(num_remove, length(customer_costs))
    return [node_idx for (_, _, _, node_idx) in customer_costs[1:num_to_remove]]
end

"""
Select a cluster of spatially close customers for removal.

Starts from a random seed customer and repeatedly adds the closest remaining
customer to any removed node until `num_remove` is reached.
"""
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
    
    # Start with a random seed customer
    seed_idx = rand(all_customer_indices)
    removed = [seed_idx]
    remaining = setdiff(all_customer_indices, [seed_idx])
    
    # Iteratively add closest customers
    while length(removed) < min(num_remove, length(all_customer_indices))
        if isempty(remaining)
            break
        end
        
        # Find closest customer to any removed customer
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

"""
Select customers similar to a seed by distance, time window, and demand.

Uses weighted relatedness based on spatial distance, time window difference,
and demand difference to iteratively add the most related customers.
"""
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
    
    # Start with a random seed customer
    seed_idx = rand(all_customer_indices)
    removed = [seed_idx]
    remaining = setdiff(all_customer_indices, [seed_idx])
    
    seed_node = instance["all_nodes"][seed_idx]
    
    # Weights for similarity measures
    w_dist = 0.4
    w_time = 0.3
    w_demand = 0.3
    
    # Iteratively add most similar customers
    while length(removed) < min(num_remove, length(all_customer_indices))
        if isempty(remaining)
            break
        end
        
        min_relatedness = Inf
        best_idx = nothing
        
        for cand_idx in remaining
            cand_node = instance["all_nodes"][cand_idx]
            
            # Distance similarity (normalized)
            dist_similarity = dist[seed_idx, cand_idx] / 100.0  # Normalize
            
            # Time window similarity
            time_diff = abs(seed_node.ready - cand_node.ready) + abs(seed_node.due - cand_node.due)
            time_similarity = time_diff / 1000.0  # Normalize
            
            # Demand similarity
            demand_diff = sum(abs.(seed_node.demands .- cand_node.demands))
            demand_similarity = demand_diff / 50.0  # Normalize
            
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

"""
Remove specified customers from routes and re-evaluate feasibility.

Deletes any node indices in `customer_indices_to_remove`, re-evaluates each
modified route, and falls back to an empty depot-to-depot route if needed.
Updates routes in place.
"""
function remove_customers_from_routes!(routes, customer_indices_to_remove, instance, dist)
    nodes_to_remove = Set(customer_indices_to_remove)
    
    for (r_idx, route) in enumerate(routes)
        new_seq = [node_idx for node_idx in route.seq if !(node_idx in nodes_to_remove)]
        
        if length(new_seq) != length(route.seq)
            # Re-evaluate route after removal
            vehicle = instance["vehicles"][route.vehicle_id]
            feasible, new_route = evaluate_route(new_seq, instance, dist, vehicle)
            
            if feasible
                routes[r_idx] = new_route
            else
                # Keep only depot-to-depot if not feasible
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

# ===========================
# REPAIR OPERATORS
# ===========================

"""
Reinsert customers by minimum cost increase.

For each customer, tries all feasible positions across routes, selects the
lowest cost increase insertion, and updates the routes. Returns false if any
customer cannot be inserted.
"""
function greedy_repair!(routes, customer_ids_to_insert, instance, dist)
    node_map = instance["node_map"]
    
    for cust_id in customer_ids_to_insert
        cust_idx = node_map[cust_id]
        
        best_insertion = nothing
        best_cost_increase = Inf
        
        for (r_idx, route) in enumerate(routes)
            vehicle = instance["vehicles"][route.vehicle_id]
            
            # Check period compatibility: customer must be compatible with vehicle
            customer_node = instance["customers"][cust_id]
            if !is_period_compatible(customer_node, vehicle)
                continue  # Skip this vehicle if periods don't match
            end
            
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
            return false  # Could not insert this customer
        end
    end
    
    return true
end

"""
Reinsert customers using a regret-k heuristic.

At each step, evaluates insertion options for all remaining customers, chooses
the customer with the largest regret (gap between best and k-th best), and
inserts it at its best position. Returns false if any customer has no feasible
insertion.
"""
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
                
                # Check period compatibility: customer must be compatible with vehicle
                customer_node = instance["customers"][cust_id]
                if !is_period_compatible(customer_node, vehicle)
                    continue  # Skip this vehicle if periods don't match
                end
                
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
                return false  # Cannot insert this customer
            end
            
            sort!(insertion_options, by=x->x[1])
            
            # Calculate regret
            regret_value = if length(insertion_options) >= k
                insertion_options[k][1] - insertion_options[1][1]
            else
                insertion_options[1][1]  # Use best insertion cost if not enough options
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

# ===========================
# LNS ITERATION
# ===========================

"""
Perform one LNS iteration with bandit-selected destroy/repair operators.

Copies the current solution, chooses a destroy percentage, removes customers
using the selected destroy operator, reinserts them with the selected repair
operator, and returns the new routes, improvement value, and operator names.
"""
function lns_iteration(routes, instance, dist, destroy_bandit, repair_bandit; 
                       min_destroy_pct=0.10, max_destroy_pct=0.30)
    working_routes = deepcopy(routes)
    
    # Count total customers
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
    
    # Determine number of customers to remove
    destroy_pct = min_destroy_pct + rand() * (max_destroy_pct - min_destroy_pct)
    num_to_remove = max(1, min(total_customers, Int(ceil(total_customers * destroy_pct))))
    
    # Select destroy operator using bandit
    destroy_op = select_operator(destroy_bandit)
    
    # Apply destroy operator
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
    
    # Convert indices to customer IDs
    removed_customer_ids = []
    for node_idx in removed_indices
        node = instance["all_nodes"][node_idx]
        if isa(node, Customer)
            push!(removed_customer_ids, node.id)
        end
    end
    
    # Remove customers from routes
    remove_customers_from_routes!(working_routes, removed_indices, instance, dist)
    
    # Select repair operator using bandit
    repair_op = select_operator(repair_bandit)
    
    # Apply repair operator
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
        return routes, 0.0, destroy_op, repair_op  # Return original if repair failed
    end
    
    # Calculate improvement
    old_cost = solution_cost(routes, instance)
    new_cost = solution_cost(working_routes, instance)
    improvement = old_cost - new_cost
    
    return working_routes, improvement, destroy_op, repair_op
end
