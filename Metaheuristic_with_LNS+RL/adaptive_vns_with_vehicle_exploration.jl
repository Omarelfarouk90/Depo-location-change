"""
Enhanced Adaptive VNS with Vehicle Exploration
Combines Strategy 1 (Vehicle Swap in Shake) + Strategy 5 (Vehicle Reassignment)
This allows the algorithm to explore new vehicle assignments, not just customer positions
"""

using Random, Statistics

"""
STRATEGY 1: Shake with Vehicle Swaps
Randomly swap customers between different vehicles during the shake phase (30% probability)
This helps escape local optima locked into specific vehicle assignments
"""
function shake_with_vehicle_exploration!(routes::Vector, instance::Dict, dist::Matrix, k::Int, rng::AbstractRNG)
    num_moves = k * 5
    
    for move_count in 1:num_moves
        if length(routes) < 2
            break
        end
        
        # 30% chance for vehicle swap, 70% for standard relocate
        if rand(rng) < 0.30
            # ===== VEHICLE SWAP: Exchange customer between two different vehicles =====
            non_empty_routes = [i for i in 1:length(routes) if length(routes[i].seq) > 2]
            
            if length(non_empty_routes) >= 2
                # Select two different routes
                rid1, rid2 = sample(rng, non_empty_routes, 2, replace=false)
                r1, r2 = routes[rid1], routes[rid2]
                
                # Pick random positions from each route (skip depot at pos 1 and end_depot at end)
                pos1 = rand(rng, 2:length(r1.seq)-1)
                pos2 = rand(rng, 2:length(r2.seq)-1)
                
                cust1_idx = r1.seq[pos1]
                cust2_idx = r2.seq[pos2]
                
                # Try swapping the two customers between routes
                old_seq1 = copy(r1.seq)
                old_seq2 = copy(r2.seq)
                old_load1 = copy(r1.load)
                old_load2 = copy(r2.load)
                
                # Swap customer indices
                r1.seq[pos1] = cust2_idx
                r2.seq[pos2] = cust1_idx
                
                # Update loads
                cust1_demands = instance["all_nodes"][cust1_idx].demands
                cust2_demands = instance["all_nodes"][cust2_idx].demands
                r1.load = r1.load .- cust1_demands .+ cust2_demands
                r2.load = r2.load .- cust2_demands .+ cust1_demands
                
                # Check feasibility (capacity + time windows)
                vehicle1 = instance["vehicles"][r1.vehicle_id]
                vehicle2 = instance["vehicles"][r2.vehicle_id]
                
                feasible1, new_r1 = evaluate_route(r1.seq, instance, dist, vehicle1)
                feasible2, new_r2 = evaluate_route(r2.seq, instance, dist, vehicle2)
                
                if feasible1 && feasible2
                    # Accept swap
                    routes[rid1] = new_r1
                    routes[rid2] = new_r2
                else
                    # Revert swap
                    r1.seq = old_seq1
                    r2.seq = old_seq2
                    r1.load = old_load1
                    r2.load = old_load2
                end
            end
        else
            # ===== STANDARD RELOCATE: Move customer within or between routes =====
            a = rand(rng, 1:length(routes))
            b = rand(rng, 1:length(routes))
            
            if length(routes[a].seq) <= 2 || length(routes[b].seq) <= 2
                continue
            end
            
            ia = rand(rng, 2:length(routes[a].seq)-1)
            jb = rand(rng, 2:length(routes[b].seq))
            
            res = delta_relocate(routes[a], ia, routes[b], jb, instance, dist)
            if res !== nothing
                _, _, new_a, new_b = res
                routes[a], routes[b] = new_a, new_b
            end
        end
    end
end


"""
STRATEGY 5: Vehicle Reassignment Phase
Systematically reassign a percentage of customers to their best-fit vehicles
This is more targeted than random shaking - optimizes vehicle allocation explicitly
"""
function reassign_to_best_vehicles!(routes::Vector, instance::Dict, dist::Matrix, 
                                     reassign_ratio::Float64=0.2, max_attempts::Int=50)
    num_customers = sum(length(r.seq) - 2 for r in routes)  # -2 for start and end depot
    num_to_reassign = max(1, Int(floor(num_customers * reassign_ratio)))
    
    # Collect all customer positions
    customer_positions = []
    for (route_idx, route) in enumerate(routes)
        for pos in 2:length(route.seq)-1
            push!(customer_positions, (route_idx, pos, route.seq[pos]))
        end
    end
    
    if length(customer_positions) < 2
        return  # Need at least 2 customers to reassign
    end
    
    # Randomly select customers to reassign
    selected_customers = sample(customer_positions, min(num_to_reassign, length(customer_positions)), replace=false)
    
    improved_any = false
    
    for (current_rid, current_pos, cust_idx) in selected_customers
        current_route = routes[current_rid]
        current_cost = solution_cost(routes, instance)
        
        best_rid = current_rid
        best_pos = current_pos
        best_cost = current_cost
        best_route_state = nothing
        
        attempts = 0
        
        # Try inserting this customer into each other vehicle
        for target_rid in 1:length(routes)
            if target_rid == current_rid
                continue  # Skip same vehicle
            end
            
            target_route = routes[target_rid]
            
            # Try various insertion positions in target vehicle
            for target_pos in 2:min(length(target_route.seq), length(target_route.seq))
                attempts += 1
                if attempts > max_attempts
                    break
                end
                
                # Save current state
                old_routes = [deepcopy(r) for r in routes]
                
                try
                    # Remove from current vehicle
                    deleteat!(routes[current_rid].seq, current_pos)
                    
                    # Insert into target vehicle
                    insert!(routes[target_rid].seq, target_pos, cust_idx)
                    
                    # Check feasibility
                    current_vehicle = instance["vehicles"][routes[current_rid].vehicle_id]
                    target_vehicle = instance["vehicles"][routes[target_rid].vehicle_id]
                    
                    feasible_current, new_current_route = evaluate_route(routes[current_rid].seq, instance, dist, current_vehicle)
                    feasible_target, new_target_route = evaluate_route(routes[target_rid].seq, instance, dist, target_vehicle)
                    
                    if feasible_current && feasible_target
                        routes[current_rid] = new_current_route
                        routes[target_rid] = new_target_route
                        
                        new_cost = solution_cost(routes, instance)
                        
                        if new_cost < best_cost - 1e-9
                            best_cost = new_cost
                            best_rid = target_rid
                            best_pos = target_pos
                            best_route_state = deepcopy(routes)
                            improved_any = true
                        else
                            # Revert failed attempt
                            routes = [deepcopy(r) for r in old_routes]
                        end
                    else
                        # Revert infeasible attempt
                        routes = [deepcopy(r) for r in old_routes]
                    end
                catch e
                    # Revert on error
                    routes = [deepcopy(r) for r in old_routes]
                end
            end
            
            if attempts > max_attempts
                break
            end
        end
        
        # If we found an improvement during reassignment, keep the best state
        if best_route_state !== nothing && best_rid != current_rid
            routes = deepcopy(best_route_state)
        end
    end
    
    return improved_any
end


"""
Enhanced Adaptive VNS with Vehicle Exploration
Combines both strategies: vehicle swaps in shake + systematic vehicle reassignment
"""
function adaptive_vns_with_vehicle_exploration(instance, dist, candidates; time_limit=TIME_LIMIT)
    start_all = time()
    best_solution = nothing
    best_cost = Inf
    
    # VNS operators
    operators = ["relocate", "twoopt", "swap"]
    scores = Dict(op => 1.0 for op in operators)
    bandit = init_bandit(candidates)
    
    # LNS operators with bandits
    destroy_operators = ["random", "worst", "related", "shaw"]
    repair_operators = ["greedy", "regret2", "regret3"]
    destroy_bandit = init_operator_bandit(destroy_operators)
    repair_bandit = init_operator_bandit(repair_operators)
    
    iteration = 0
    lns_improvements = 0
    vns_improvements = 0
    vehicle_reassignment_improvements = 0
    
    # Initial solution
    current_solution, unserved = initial_solution_regret(instance, dist)
    if !isempty(unserved)
        println("Initial solution could not serve all customers.")
        print_unserved_diagnostics(unserved, current_solution, instance, dist)
        return nothing, scores, unserved
    end
    
    current_cost = solution_cost(current_solution, instance)
    best_solution = deepcopy(current_solution)
    best_cost = current_cost
    println("Initial solution cost: $(@sprintf("%.2f", best_cost))")
    
    # Main optimization loop
    while time() - start_all < time_limit
        iteration += 1
        remaining = time_limit - (time() - start_all)
        
        # Cycle: VNS - VNS - LNS - Vehicle Reassignment
        phase = iteration % 4
        
        if phase == 0
            # ==================== VEHICLE REASSIGNMENT PHASE ====================

            
            reassign_routes = deepcopy(current_solution)
            improved = reassign_to_best_vehicles!(reassign_routes, instance, dist, 0.2, 100)
            
            reassign_cost = solution_cost(reassign_routes, instance)
            
            if reassign_cost < current_cost - 1e-9
                current_solution = deepcopy(reassign_routes)
                current_cost = reassign_cost
                vehicle_reassignment_improvements += 1
                
                if current_cost < best_cost - 1e-9
                    best_solution = deepcopy(current_solution)
                    best_cost = current_cost
                    # println("[Iter $iteration] REASSIGNMENT BEST $(@sprintf("%.2f", best_cost)) (time=$(@sprintf("%.1f", time()-start_all))s)")
                end
            end
            
        elseif phase == 3
            # ==================== LNS PHASE ====================
            lns_routes, improvement, destroy_op, repair_op = lns_iteration(
                current_solution, instance, dist, destroy_bandit, repair_bandit,
                min_destroy_pct=0.10, max_destroy_pct=0.30
            )
            
            lns_cost = solution_cost(lns_routes, instance)
            
            # Update operator bandits based on performance
            if improvement > 1e-9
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
            elseif improvement > -1e-9
                reward = 0.5
                update_operator_bandit!(destroy_bandit, destroy_op, reward)
                update_operator_bandit!(repair_bandit, repair_op, reward)
                
                current_solution = deepcopy(lns_routes)
                current_cost = lns_cost
            else
                reward = 0.1
                update_operator_bandit!(destroy_bandit, destroy_op, reward)
                update_operator_bandit!(repair_bandit, repair_op, reward)
            end
            
        else
            # ==================== VNS PHASE WITH VEHICLE EXPLORATION ====================
            ops_prob = [scores[op] for op in operators]
            op_order = sample(operators, Weights(ops_prob), length(operators), replace=false)
            
            shaken_solution = deepcopy(current_solution)
            k = 1
            
            while k <= 3 && time() - start_all < time_limit
                # STRATEGY 1: Shake with vehicle exploration (30% vehicle swaps)
                shake_with_vehicle_exploration!(shaken_solution, instance, dist, k, Random.GLOBAL_RNG)
                
                # Local search
                ls_time = max(0.2, remaining * 0.2)
                improved_routes = local_search_adaptive(shaken_solution, instance, dist, ls_time, 
                                                       op_order, candidates, bandit)
                improved_cost = solution_cost(improved_routes, instance)
                
                if improved_cost < current_cost - 1e-9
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
    end
    
    println("\n" * repeat("=", 80))
    println("=== OPTIMIZATION SUMMARY WITH VEHICLE EXPLORATION ===")
    println(repeat("=", 80))
    println("VNS improvements: $vns_improvements")
    println("LNS improvements: $lns_improvements")
    println("Vehicle Reassignment improvements: $vehicle_reassignment_improvements")
    println("Total iterations: $iteration")
    println("Final best cost: $(@sprintf("%.2f", best_cost))")
    println("\nDestroy operator scores:")
    for op in destroy_operators
        println("  $op: $(@sprintf("%.3f", destroy_bandit.scores[op])) (used $(destroy_bandit.counts[op]) times)")
    end
    println("\nRepair operator scores:")
    for op in repair_operators
        println("  $op: $(@sprintf("%.3f", repair_bandit.scores[op])) (used $(repair_bandit.counts[op]) times)")
    end
    println(repeat("=", 80))
    
    return best_solution, scores, []
end
