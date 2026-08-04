"""
Try reassigning each non-empty route to an alternative vehicle.

For each route, evaluates all vehicles that can serve the route's period,
computes fixed plus variable costs, and keeps the cheapest feasible
alternative. Returns a new route list with any replacements applied.
"""
function try_vehicle_reassignment(routes, instance, dist)
    new_routes = deepcopy(routes)
    vehicles = instance["vehicles"]
    
    for (i, route) in enumerate(new_routes)
        if length(route.seq) <= 2
            continue  # Skip empty routes
        end
        
        current_vehicle = vehicles[route.vehicle_id]
        current_vtype = instance["vehicle_types"][current_vehicle.type_id]
        current_route_cost = current_vtype.fixed_cost + route.cost
        
        best_alternative_cost = current_route_cost
        best_alternative_route = nothing
        
        # Try all available vehicles in the same period
        for (v_id, vehicle) in vehicles
            # Skip if same vehicle or incompatible period
            if v_id == route.vehicle_id || !(route.period in vehicle.periods)
                continue
            end
            
            # Try evaluating this route with the alternative vehicle
            feasible, alt_route = evaluate_route(route.seq, instance, dist, vehicle)
            
            if feasible
                alt_vtype = instance["vehicle_types"][vehicle.type_id]
                alt_cost = alt_vtype.fixed_cost + alt_route.cost
                
                if alt_cost < best_alternative_cost - 1e-9
                    best_alternative_cost = alt_cost
                    best_alternative_route = alt_route
                end
            end
        end
        
        # Replace with better alternative if found
        if best_alternative_route !== nothing
            new_routes[i] = best_alternative_route
        end
    end
    
    return new_routes
end

"""
Run the hybrid VNS+LNS metaheuristic with RL-guided operator selection.

Builds an initial solution, alternates VNS shaking/local search with LNS
destroy/repair phases, updates bandits based on improvement, periodically
reassigns vehicles, and tracks the best solution within the time limit.
Returns `(best_solution, operator_scores, unserved_customers)`.
"""
function adaptive_vns(instance, dist, candidates; time_limit=TIME_LIMIT)
    start_all = time()
    best_solution = nothing; best_cost = Inf
    
    # VNS operators
    operators = ["relocate", "twoopt", "swap"]
    scores = Dict(op => 1.0 for op in operators)
    bandit = init_bandit(candidates)
    
    # LNS operators with bandits (filtered by config)
    destroy_operators = copy(ACTIVE_DESTROY_OPERATORS)
    repair_operators = copy(ACTIVE_REPAIR_OPERATORS)
    destroy_bandit = init_operator_bandit(destroy_operators)
    repair_bandit = init_operator_bandit(repair_operators)
    
    iteration = 0
    lns_improvements = 0
    vns_improvements = 0
    
    # Initial solution
    current_solution, unserved = if INITIAL_INSERTION_METHOD == "greedy"
        initial_solution_greedy(instance, dist)
    else
        initial_solution_regret(instance, dist)
    end
    if !isempty(unserved)
        println("Initial solution could not serve all customers.")
        print_unserved_diagnostics(unserved, current_solution, instance, dist)
        return nothing, scores, unserved
    end
    
    # Validate depot capacity constraints
    if !check_depot_capacity(current_solution, instance)
        println("⚠️  WARNING: Initial solution violates depot capacity constraints!")
        # Continue anyway, but flag the issue
    end
    
    current_cost = solution_cost(current_solution, instance)
    best_solution = deepcopy(current_solution)
    best_cost = current_cost
    println("Initial solution cost: $(@sprintf("%.2f", best_cost))")
    
    # Main optimization loop
    while time() - start_all < time_limit && iteration < MAX_ITERATIONS
        iteration += 1
        remaining = time_limit - (time() - start_all)
        
        # Alternate between VNS (2 iterations) and LNS (1 iteration)
        use_lns = (iteration % 3 == 0)
        
        if use_lns
            # ==================== LNS PHASE ====================
            lns_routes, improvement, destroy_op, repair_op = lns_iteration(
                current_solution, instance, dist, destroy_bandit, repair_bandit,
                min_destroy_pct=LNS_DESTROY_PCT_MIN, max_destroy_pct=LNS_DESTROY_PCT_MAX
            )
            
            lns_cost = solution_cost(lns_routes, instance)
            
            # Check depot capacity before accepting solution
            depot_capacity_ok = check_depot_capacity(lns_routes, instance)
            
            # Update operator bandits based on performance
            if improvement > 1e-9 && depot_capacity_ok
                # Good improvement and valid solution
                reward = 1.0 + improvement * 0.1
                update_operator_bandit!(destroy_bandit, destroy_op, reward)
                update_operator_bandit!(repair_bandit, repair_op, reward)
                
                current_solution = deepcopy(lns_routes)
                current_cost = lns_cost
                
                if current_cost < best_cost - 1e-9
                    best_solution = deepcopy(current_solution)
                    best_cost = current_cost
                    lns_improvements += 1
                    println("[Iter $iteration] LNS BEST $(@sprintf("%.2f", best_cost)) (destroy=$destroy_op, repair=$repair_op, time=$(@sprintf("%.1f", time()-start_all))s)")
                end
            elseif improvement > -1e-9 && depot_capacity_ok
                # Neutral or slight improvement and valid - accept with small reward
                reward = 0.5
                update_operator_bandit!(destroy_bandit, destroy_op, reward)
                update_operator_bandit!(repair_bandit, repair_op, reward)
                
                current_solution = deepcopy(lns_routes)
                current_cost = lns_cost
            else
                # Worse solution or depot capacity violated - penalize operators
                reward = 0.1
                update_operator_bandit!(destroy_bandit, destroy_op, reward)
                update_operator_bandit!(repair_bandit, repair_op, reward)
            end
            
        else
            # ==================== VNS PHASE ====================
            ops_prob = [scores[op] for op in operators]
            op_order = sample(operators, Weights(ops_prob), length(operators), replace=false)
            
            shaken_solution = deepcopy(current_solution)
            k = 1
            
            while k <= 3 && time() - start_all < time_limit
                # Shake with increasing intensity and vehicle exploration
                for _ in 1:(k * 5)
                    if length(shaken_solution) < 2 break end
                    a = rand(1:length(shaken_solution))
                    b = rand(1:length(shaken_solution))
                    
                    if length(shaken_solution[a].seq) <= 2 || length(shaken_solution[b].seq) <= 2 
                        continue 
                    end
                    
                    ia = rand(2:length(shaken_solution[a].seq)-1)
                    jb = rand(2:length(shaken_solution[b].seq))
                    
                    # VEHICLE EXPLORATION: Use swap instead of relocate with VEHICLE_SWAP_PROBABILITY
                    if ENABLE_VEHICLE_SWAP && rand() < VEHICLE_SWAP_PROBABILITY && a != b
                        # Try swapping customers between different vehicles
                        if length(shaken_solution[b].seq) > 2
                            jb_swap = rand(2:length(shaken_solution[b].seq)-1)
                            res = delta_swap(shaken_solution[a], ia, shaken_solution[b], jb_swap, instance, dist)
                            if res !== nothing
                                _, _, new_a, new_b = res
                                shaken_solution[a], shaken_solution[b] = new_a, new_b
                            end
                        end
                    else
                        # Standard relocate
                        res = delta_relocate(shaken_solution[a], ia, shaken_solution[b], jb, instance, dist)
                        if res !== nothing
                            _, _, new_a, new_b = res
                            shaken_solution[a], shaken_solution[b] = new_a, new_b
                        end
                    end
                end
                
                # Local search
                ls_time = max(0.2, remaining * 0.2)
                improved_routes = local_search_adaptive(shaken_solution, instance, dist, ls_time, 
                                                       op_order, candidates, bandit)
                improved_cost = solution_cost(improved_routes, instance)
                
                # Check depot capacity before accepting solution
                if improved_cost < current_cost - 1e-9 && check_depot_capacity(improved_routes, instance)
                    current_solution = deepcopy(improved_routes)
                    current_cost = improved_cost
                    
                    # Reward VNS operators
                    scores[op_order[1]] += 3.0
                    scores[op_order[2]] += 1.5
                    
                    if current_cost < best_cost - 1e-9
                        best_solution = deepcopy(current_solution)
                        best_cost = current_cost
                        vns_improvements += 1
                        println("[Iter $iteration] VNS BEST $(@sprintf("%.2f", best_cost)) (K=$k, op=$(op_order[1]), time=$(@sprintf("%.1f", time()-start_all))s)")
                    end
                    k = 1
                    break
                else
                    k += 1
                end
            end
        end
        
        # Decay scores periodically
        if iteration % 5 == 0
            for op in keys(scores)
                scores[op] = max(0.1, scores[op] * 0.95)
            end
        end
        
        # VEHICLE REASSIGNMENT: Periodically try reassigning routes to cheaper vehicles
        if iteration % VEHICLE_REASSIGNMENT_FREQ == 0
            reassigned = try_vehicle_reassignment(current_solution, instance, dist)
            reassigned_cost = solution_cost(reassigned, instance)
            if reassigned_cost < current_cost - 1e-9
                current_solution = reassigned
                current_cost = reassigned_cost
                if current_cost < best_cost - 1e-9
                    best_solution = deepcopy(current_solution)
                    best_cost = current_cost
                    println("[Iter $iteration] VEHICLE REASSIGNMENT BEST $(@sprintf("%.2f", best_cost)) (time=$(@sprintf("%.1f", time()-start_all))s)")
                end
            end
        end
    end
    
    println("\n=== Optimization Summary ===")
    println("VNS improvements: $vns_improvements")
    println("LNS improvements: $lns_improvements")
    println("Total iterations: $iteration")
    println("\nDestroy operator scores:")
    for op in destroy_operators
        println("  $op: $(@sprintf("%.3f", destroy_bandit.scores[op])) (used $(destroy_bandit.counts[op]) times)")
    end
    println("\nRepair operator scores:")
    for op in repair_operators
        println("  $op: $(@sprintf("%.3f", repair_bandit.scores[op])) (used $(repair_bandit.counts[op]) times)")
    end
    
    return best_solution, scores, []
end