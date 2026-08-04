# Adaptive VNS with LNS algorithm

const VEHICLE_REASSIGNMENT_FREQ = 50  # Perform vehicle reassignment every N iterations

"""
Try reassigning routes to alternative vehicles with lower fixed costs
This allows exploring different vehicle types and depots for the same route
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

function adaptive_vns(instance, dist, candidates; time_limit=TIME_LIMIT)
    start_all = time()
    best_solution = nothing; best_cost = Inf
    
    vns_operators = ["relocate", "twoopt", "swap"]
    vns_weights = init_operator_weights(vns_operators, reaction_factor=0.15)
    
    destroy_operators = ["random", "worst", "related", "shaw"]
    repair_operators = ["greedy", "regret2", "regret3"]
    destroy_weights = init_operator_weights(destroy_operators, reaction_factor=0.1)
    repair_weights = init_operator_weights(repair_operators, reaction_factor=0.1)
    
    iteration = 0
    lns_improvements = 0
    vns_improvements = 0
    
    current_solution, unserved = initial_solution_regret(instance, dist)
    if !isempty(unserved)
        println("Initial solution could not serve all customers.")
        return nothing, vns_weights, unserved
    end
    
    current_cost = solution_cost(current_solution, instance)
    best_solution = deepcopy(current_solution)
    best_cost = current_cost
    println("Initial solution cost: $(@sprintf("%.2f", best_cost))")
    
    while time() - start_all < time_limit
        iteration += 1
        remaining = time_limit - (time() - start_all)
        use_lns = (iteration % 3 == 0)
        
        if use_lns
            lns_routes, improvement, destroy_op, repair_op = lns_iteration(
                current_solution, instance, dist, destroy_weights, repair_weights,
                min_destroy_pct=0.10, max_destroy_pct=0.30
            )
            lns_cost = solution_cost(lns_routes, instance)
            # ALNS-style scoring: σ1 for best, σ2 for better, σ3 for accepted
            if improvement > 1e-9
                score = 33.0  # Good improvement
                update_operator_weights!(destroy_weights, destroy_op, score)
                update_operator_weights!(repair_weights, repair_op, score)
                current_solution = deepcopy(lns_routes)
                current_cost = lns_cost
                if current_cost < best_cost - 1e-9
                    score = 50.0  # Best solution found
                    update_operator_weights!(destroy_weights, destroy_op, score)
                    update_operator_weights!(repair_weights, repair_op, score)
                    best_solution = deepcopy(current_solution)
                    best_cost = current_cost
                    lns_improvements += 1
                    println("[Iter $iteration] LNS BEST $(@sprintf("%.2f", best_cost)) (destroy=$destroy_op, repair=$repair_op, time=$(@sprintf("%.1f", time()-start_all))s)")
                end
            elseif improvement > -1e-9
                score = 13.0  # Neutral (same cost)
                update_operator_weights!(destroy_weights, destroy_op, score)
                update_operator_weights!(repair_weights, repair_op, score)
                current_solution = deepcopy(lns_routes)
                current_cost = lns_cost
            else
                score = 1.0  # Worse solution
                update_operator_weights!(destroy_weights, destroy_op, score)
                update_operator_weights!(repair_weights, repair_op, score)
            end
        else
            # Select operator order using roulette wheel
            op_order = [select_operator_roulette(vns_weights) for _ in 1:length(vns_operators)]
            op_order = unique(op_order)  # Remove duplicates
            # Fill in any missing operators
            for op in vns_operators
                if !(op in op_order)
                    push!(op_order, op)
                end
            end
            shaken_solution = deepcopy(current_solution)
            k = 1
            while k <= 3 && time() - start_all < time_limit
                for _ in 1:(k * 5)
                    if length(shaken_solution) < 2 break end
                    a = rand(1:length(shaken_solution))
                    b = rand(1:length(shaken_solution))
                    if length(shaken_solution[a].seq) <= 2 || length(shaken_solution[b].seq) <= 2 
                        continue 
                    end
                    ia = rand(2:length(shaken_solution[a].seq)-1)
                    jb = rand(2:length(shaken_solution[b].seq))
                    res = delta_relocate(shaken_solution[a], ia, shaken_solution[b], jb, instance, dist)
                    if res !== nothing
                        _, _, new_a, new_b = res
                        shaken_solution[a], shaken_solution[b] = new_a, new_b
                    end
                end
                ls_time = max(0.2, remaining * 0.2)
                improved_routes = local_search_adaptive(shaken_solution, instance, dist, ls_time, 
                                                       op_order, candidates)
                improved_cost = solution_cost(improved_routes, instance)
                if improved_cost < current_cost - 1e-9
                    current_solution = deepcopy(improved_routes)
                    current_cost = improved_cost
                    # Reward operators with ALNS-style scores
                    update_operator_weights!(vns_weights, op_order[1], 33.0)
                    if length(op_order) > 1
                        update_operator_weights!(vns_weights, op_order[2], 20.0)
                    end
                    if current_cost < best_cost - 1e-9
                        best_solution = deepcopy(current_solution)
                        best_cost = current_cost
                        vns_improvements += 1
                        update_operator_weights!(vns_weights, op_order[1], 50.0)  # Best improvement
                        println("[Iter $iteration] VNS BEST $(@sprintf("%.2f", best_cost)) (K=$k, op=$(op_order[1]), time=$(@sprintf("%.1f", time()-start_all))s)")
                    end
                    k = 1
                    break
                else
                    k += 1
                end
                end
        end
        
        # VEHICLE REASSIGNMENT: Periodically try reassigning routes to cheaper vehicles/depots
        if iteration % VEHICLE_REASSIGNMENT_FREQ == 0
            reassigned = try_vehicle_reassignment(current_solution, instance, dist)
            reassigned_cost = solution_cost(reassigned, instance)
            if reassigned_cost < current_cost - 1e-9
                current_solution = reassigned
                current_cost = reassigned_cost
                if current_cost < best_cost - 1e-9
                    best_solution = deepcopy(current_solution)
                    best_cost = current_cost
                    println("[Iter $iteration] VEHICLE REASSIGNMENT BEST $(@sprintf("%.2f", best_cost))")
                end
            end
        end
    end
    
    println("\n=== Optimization Summary ===")
    println("VNS improvements: $vns_improvements")
    println("LNS improvements: $lns_improvements")
    println("Total iterations: $iteration")
    println("\nVNS operator weights:")
    for op in vns_operators
        avg_score = vns_weights.uses[op] > 0 ? vns_weights.scores[op] / vns_weights.uses[op] : 0.0
        println("  $op: weight=$(@sprintf("%.3f", vns_weights.weights[op])), uses=$(vns_weights.uses[op]), avg_score=$(@sprintf("%.2f", avg_score))")
    end
    println("\nDestroy operator weights:")
    for op in destroy_operators
        avg_score = destroy_weights.uses[op] > 0 ? destroy_weights.scores[op] / destroy_weights.uses[op] : 0.0
        println("  $op: weight=$(@sprintf("%.3f", destroy_weights.weights[op])), uses=$(destroy_weights.uses[op]), avg_score=$(@sprintf("%.2f", avg_score))")
    end
    println("\nRepair operator weights:")
    for op in repair_operators
        avg_score = repair_weights.uses[op] > 0 ? repair_weights.scores[op] / repair_weights.uses[op] : 0.0
        println("  $op: weight=$(@sprintf("%.3f", repair_weights.weights[op])), uses=$(repair_weights.uses[op]), avg_score=$(@sprintf("%.2f", avg_score))")
    end
    
    return best_solution, vns_weights, []
end
