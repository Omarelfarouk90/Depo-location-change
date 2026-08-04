function local_search_adaptive(routes, instance, dist, time_left, operator_order, candidates)
    start = time()
    best_routes = deepcopy(routes)
    
    cust_to_route_map = Dict(c => i for (i, r) in enumerate(best_routes) for c in r.seq[2:end-1])
    
    improved = true
    while improved
        improved = false
        if time() - start > time_left break end
        
        for op in operator_order
            if op == "relocate"
                # Relocate logic...
                found_improvement = false
                shuffled_routes_indices = shuffle(1:length(best_routes))
                for a_idx in shuffled_routes_indices
                    r_a = best_routes[a_idx]
                    if length(r_a.seq) <= 2 continue end
                    ia = rand(2:length(r_a.seq)-1)
                    u_idx = r_a.seq[ia]
                    
                    candidate_nodes = candidates[u_idx]
                    for v_idx in candidate_nodes
                        !haskey(cust_to_route_map, v_idx) && continue
                        b_idx = cust_to_route_map[v_idx]
                        a_idx == b_idx && continue
                        
                        r_b = best_routes[b_idx]
                        for jb in 2:length(r_b.seq)
                            res = delta_relocate(r_a, ia, r_b, jb, instance, dist)
                            if res !== nothing && res[1] < -1e-9
                                _, _, new_a, new_b = res
                                best_routes[a_idx], best_routes[b_idx] = new_a, new_b
                                improved = true
                                cust_to_route_map = Dict(c => i for (i, r) in enumerate(best_routes) for c in r.seq[2:end-1])
                                found_improvement = true; break
                            end
                        end
                        found_improvement && break
                    end
                    found_improvement && break
                end

            elseif op == "swap"
                # Swap logic...
                found_improvement = false
                shuffled_routes_indices = shuffle(1:length(best_routes))
                for a_idx in shuffled_routes_indices
                    r_a = best_routes[a_idx]
                    if length(r_a.seq) <= 2 continue end
                    ia = rand(2:length(r_a.seq)-1)
                    u = r_a.seq[ia]
                    
                    for v in candidates[u]
                        !haskey(cust_to_route_map, v) && continue
                        b_idx = cust_to_route_map[v]
                        a_idx >= b_idx && continue # Avoid double-checking pairs
                        r_b = best_routes[b_idx]
                        jb = findfirst(x -> x == v, r_b.seq)
                        
                        res = delta_swap(r_a, ia, r_b, jb, instance, dist)
                        if res !== nothing && res[1] < -1e-9
                            _, _, new_a, new_b = res
                            best_routes[a_idx], best_routes[b_idx] = new_a, new_b
                            improved = true
                            cust_to_route_map = Dict(c => i for (i, r) in enumerate(best_routes) for c in r.seq[2:end-1])
                            found_improvement = true; break
                        end
                    end
                    found_improvement && break
                end

            elseif op == "twoopt"
                # 2-opt logic...
                found_improvement = false
                a_idx = rand(1:length(best_routes))
                r_a = best_routes[a_idx]
                if length(r_a.seq) > 4
                    seq_len = length(r_a.seq)
                    i = rand(2:seq_len-2)
                    k = rand(i+1:seq_len-1)
                    res = delta_2opt(r_a, i, k, instance, dist)
                    if res !== nothing && res[1] < -1e-9
                        _, _, new_a = res
                        best_routes[a_idx] = new_a
                        improved = true
                        found_improvement = true
                    end
                end
            end
            if improved break end
        end
    end
    return best_routes
end


"""
Greedy nearest-feasible re-insertion of a list of customer node indices
into a fresh route for `vehicle` starting and ending at its depot.
Returns (true, Route) on success, (false, nothing) if any customer
cannot be feasibly inserted.
"""
function greedy_rebuild_route(cust_node_ids, vehicle, instance, dist)
    depot_idx = instance["node_map"][vehicle.start_depot]
    remaining = collect(cust_node_ids)
    seq       = [depot_idx, depot_idx]

    while !isempty(remaining)
        best_pos  = nothing
        best_node = nothing
        best_c    = Inf
        best_r    = nothing

        for node in remaining
            for pos in 2:length(seq)
                new_seq = vcat(seq[1:pos-1], [node], seq[pos:end])
                ok, r   = evaluate_route(new_seq, instance, dist, vehicle)
                if ok && r.cost < best_c
                    best_c    = r.cost
                    best_pos  = pos
                    best_node = node
                    best_r    = r
                end
            end
        end

        best_node === nothing && return false, nothing
        seq = best_r.seq
        filter!(n -> n != best_node, remaining)
    end

    evaluate_route(seq, instance, dist, vehicle)
end

"""
Try reassigning routes to alternative vehicles, considering full depot activation costs.

Phase 1: Per-route vehicle reassignment using full solution_cost for comparison.
         Handles within-depot vehicle type optimization (e.g. cheaper van type).

Phase 2: Batch depot switching — atomically move ALL non-empty routes from one
         depot to matching vehicles at another depot. Only by switching all routes
         simultaneously can the solver discover that deactivating an expensive depot
         saves money (since a partial switch activates both depots at once).
         When the original customer sequence is infeasible from the target depot
         (different travel times), a greedy nearest-feasible re-insertion is tried.
"""
function try_vehicle_reassignment(routes, instance, dist)
    vehicles = instance["vehicles"]
    depots   = instance["depots"]

    best_routes = deepcopy(routes)
    best_cost   = solution_cost(best_routes, instance)

    # ------------------------------------------------------------------
    # Phase 1: per-route reassignment, evaluated with full solution_cost
    # ------------------------------------------------------------------
    for (i, route) in enumerate(best_routes)
        length(route.seq) <= 2 && continue

        for (v_id, vehicle) in vehicles
            (v_id == route.vehicle_id || !(route.period in vehicle.periods)) && continue

            feasible, alt_route = evaluate_route(route.seq, instance, dist, vehicle)
            !feasible && continue

            trial       = deepcopy(best_routes)
            trial[i]    = alt_route
            trial_cost  = solution_cost(trial, instance)

            if trial_cost < best_cost - 1e-9 &&
               check_depot_capacity(trial, instance) &&
               !has_duplicate_vehicles(trial)
                best_routes = trial
                best_cost   = trial_cost
            end
        end
    end

    # ------------------------------------------------------------------
    # Helper: greedy nearest-feasible re-insertion for a list of customer
    # node indices into a fresh route for `vehicle`.
    # Returns (true, Route) on success, (false, nothing) if any customer
    # cannot be inserted feasibly.
    # ------------------------------------------------------------------

    # ------------------------------------------------------------------
    # Phase 2: batch depot switch — move ALL routes from src → dst depot
    # ------------------------------------------------------------------
    depot_groups = Dict{Int, Vector{Int}}()
    for (i, route) in enumerate(best_routes)
        length(route.seq) > 2 || continue
        src = vehicles[route.vehicle_id].start_depot
        push!(get!(depot_groups, src, Int[]), i)
    end

    for (src_depot_id, route_indices) in depot_groups
        for (dst_depot_id, _) in depots
            dst_depot_id == src_depot_id && continue

            candidate    = deepcopy(best_routes)
            all_feasible = true

            for r_idx in route_indices
                r          = candidate[r_idx]
                # customer node ids (strip depot nodes)
                src_dep_idx = instance["node_map"][vehicles[r.vehicle_id].start_depot]
                cust_nodes  = filter(n -> n != src_dep_idx, r.seq[2:end-1])

                best_alt   = nothing
                best_alt_c = Inf

                for (_, veh) in vehicles
                    (veh.start_depot != dst_depot_id || !(r.period in veh.periods)) && continue

                    # Try original ordering first
                    ok, alt_r = evaluate_route(r.seq, instance, dist, veh)

                    # If infeasible, rebuild greedily from the target depot
                    if !ok
                        ok, alt_r = greedy_rebuild_route(cust_nodes, veh, instance, dist)
                    end

                    !ok && continue

                    vt = instance["vehicle_types"][veh.type_id]
                    c  = vt.fixed_cost + alt_r.cost
                    if c < best_alt_c
                        best_alt_c = c
                        best_alt   = alt_r
                    end
                end

                if best_alt === nothing
                    all_feasible = false
                    break
                end
                candidate[r_idx] = best_alt
            end

            if all_feasible
                cand_cost = solution_cost(candidate, instance)
                if cand_cost < best_cost - 1e-9 &&
                   check_depot_capacity(candidate, instance) &&
                   !has_duplicate_vehicles(candidate)
                    best_routes = candidate
                    best_cost   = cand_cost
                end
            end
        end
    end

    return best_routes
end

function adaptive_vns(instance, dist, candidates; time_limit=TIME_LIMIT)
    start_all = time()
    best_solution = nothing; best_cost = Inf

    # VNS operators from config
    vns_operators = VNS_OPERATORS
    vns_scores = Dict(op => 1.0 for op in vns_operators)
    vns_attempts = Dict(op => 0 for op in vns_operators)

    # LNS operators from config
    destroy_operators = LNS_DESTROY_OPERATORS
    repair_operators = LNS_REPAIR_OPERATORS
    destroy_scores = Dict(op => 1.0 for op in destroy_operators)
    repair_scores = Dict(op => 1.0 for op in repair_operators)
    destroy_attempts = Dict(op => 0 for op in destroy_operators)
    repair_attempts = Dict(op => 0 for op in repair_operators)

    # ALNS reward parameters
    REWARD_NEW_GLOBAL_BEST = 10.0
    REWARD_BETTER = 5.0
    REWARD_ACCEPTED = 2.0
    REWARD_REJECTED = 0.5

    iteration = 0
    lns_improvements = 0
    vns_improvements = 0
    lns_iter_cnt = 0
    vns_iter_cnt = 0

    # VNS/LNS ratio
    vns_count, lns_count = VNS_LNS_RATIO
    total_in_cycle = vns_count + lns_count

    # Initial solution
    if INITIAL_SOLUTION_METHOD == "greedy"
        current_solution, unserved = initial_solution_greedy(instance, dist)
    else
        current_solution, unserved = initial_solution_regret(instance, dist)
    end
    if !isempty(unserved)
        println("Initial solution could not serve all customers.")
        return nothing, vns_scores, unserved
    end

    current_cost = solution_cost(current_solution, instance)
    best_solution = deepcopy(current_solution)
    best_cost = current_cost

    # Validate depot capacity constraints
    if !check_depot_capacity(current_solution, instance)
        println("⚠️  WARNING: Initial solution violates depot capacity constraints!")
    end

    println("Initial solution cost ($(INITIAL_SOLUTION_METHOD)): $(@sprintf("%.2f", best_cost))")

    # Main optimization loop
    while true
        time() - start_all >= time_limit && break
        MAX_ITERATIONS > 0 && iteration >= MAX_ITERATIONS && break
        iteration += 1
        remaining = time_limit - (time() - start_all)

        # Determine VNS or LNS phase
        if OPERATOR_MODE == "VNS"
            use_lns = false
        elseif OPERATOR_MODE == "LNS"
            use_lns = true
        else  # VNS_LNS
            pos_in_cycle = ((iteration - 1) % total_in_cycle) + 1
            use_lns = pos_in_cycle > vns_count
        end

        if use_lns
            # ==================== LNS PHASE ====================
            lns_iter_cnt += 1

            # Select destroy operator based on ADAPTIVE_MODE
            if ADAPTIVE_MODE == "adaptive"
                destroy_weights = [destroy_scores[op] for op in destroy_operators]
                destroy_op = sample(destroy_operators, Weights(destroy_weights))
            elseif ADAPTIVE_MODE == "uniform"
                destroy_op = rand(destroy_operators)
            else  # round_robin
                destroy_op = destroy_operators[(lns_iter_cnt - 1) % length(destroy_operators) + 1]
            end
            destroy_attempts[destroy_op] += 1

            # Select repair operator based on ADAPTIVE_MODE
            if ADAPTIVE_MODE == "adaptive"
                repair_weights = [repair_scores[op] for op in repair_operators]
                repair_op = sample(repair_operators, Weights(repair_weights))
            elseif ADAPTIVE_MODE == "uniform"
                repair_op = rand(repair_operators)
            else  # round_robin
                repair_op = repair_operators[(lns_iter_cnt - 1) % length(repair_operators) + 1]
            end
            repair_attempts[repair_op] += 1

            # Perform LNS iteration
            lns_routes, improvement, _, _ = lns_iteration(
                current_solution, instance, dist, [destroy_op], [repair_op], 1, 1,
                min_destroy_pct=LNS_DESTROY_PCT_MIN, max_destroy_pct=LNS_DESTROY_PCT_MAX
            )

            lns_cost = solution_cost(lns_routes, instance)

            reward = REWARD_REJECTED
            if lns_cost < best_cost - 1e-9 && check_depot_capacity(lns_routes, instance)
                reward = REWARD_NEW_GLOBAL_BEST
                current_solution = deepcopy(lns_routes)
                current_cost = lns_cost
                best_solution = deepcopy(current_solution)
                best_cost = current_cost
                lns_improvements += 1
                println("[Iter $iteration] LNS NEW BEST $(@sprintf("%.2f", best_cost)) (destroy=$destroy_op, repair=$repair_op, time=$(@sprintf("%.1f", time()-start_all))s)")
            elseif lns_cost < current_cost - 1e-9 && check_depot_capacity(lns_routes, instance)
                reward = REWARD_BETTER
                current_solution = deepcopy(lns_routes)
                current_cost = lns_cost
            elseif abs(lns_cost - current_cost) < 1e-9
                reward = REWARD_ACCEPTED
                current_solution = deepcopy(lns_routes)
                current_cost = lns_cost
            end

            if ADAPTIVE_MODE == "adaptive"
                destroy_scores[destroy_op] = destroy_scores[destroy_op] * 0.95 + reward
                repair_scores[repair_op] = repair_scores[repair_op] * 0.95 + reward
            end

        else
            # ==================== VNS PHASE ====================
            vns_iter_cnt += 1

            if ADAPTIVE_MODE == "adaptive"
                ops_prob = [vns_scores[op] for op in vns_operators]
                op_order = sample(vns_operators, Weights(ops_prob), length(vns_operators), replace=false)
            elseif ADAPTIVE_MODE == "uniform"
                op_order = shuffle(vns_operators)
            else  # round_robin
                start_idx = ((vns_iter_cnt - 1) % length(vns_operators)) + 1
                op_order = [vns_operators[((start_idx + i - 2) % length(vns_operators)) + 1] for i in 1:length(vns_operators)]
            end

            primary_vns_op = op_order[1]
            vns_attempts[primary_vns_op] += 1

            shaken_solution = deepcopy(current_solution)
            k = 1

            while k <= 3 && time() - start_all < time_limit
                if ENABLE_SHAKING
                    for _ in 1:(k * 5)
                        if length(shaken_solution) < 2 break end
                        a = rand(1:length(shaken_solution))
                        b = rand(1:length(shaken_solution))

                        if length(shaken_solution[a].seq) <= 2 || length(shaken_solution[b].seq) <= 2
                            continue
                        end

                        ia = rand(2:length(shaken_solution[a].seq)-1)
                        jb = rand(2:length(shaken_solution[b].seq))

                        if ENABLE_VEHICLE_EXPLORATION && rand() < VEHICLE_SWAP_PROBABILITY && a != b
                            if length(shaken_solution[b].seq) > 2
                                jb_swap = rand(2:length(shaken_solution[b].seq)-1)
                                res = delta_swap(shaken_solution[a], ia, shaken_solution[b], jb_swap, instance, dist)
                                if res !== nothing
                                    _, _, new_a, new_b = res
                                    shaken_solution[a], shaken_solution[b] = new_a, new_b
                                end
                            end
                        else
                            res = delta_relocate(shaken_solution[a], ia, shaken_solution[b], jb, instance, dist)
                            if res !== nothing
                                _, _, new_a, new_b = res
                                shaken_solution[a], shaken_solution[b] = new_a, new_b
                            end
                        end
                    end
                end

                ls_time = max(0.2, remaining * 0.2)
                improved_routes = local_search_adaptive(shaken_solution, instance, dist, ls_time,
                                                       op_order, candidates)
                improved_cost = solution_cost(improved_routes, instance)

                if improved_cost < current_cost - 1e-9 && check_depot_capacity(improved_routes, instance)
                    current_solution = deepcopy(improved_routes)
                    current_cost = improved_cost

                    if current_cost < best_cost - 1e-9
                        if ADAPTIVE_MODE == "adaptive"
                            vns_scores[op_order[1]] += REWARD_NEW_GLOBAL_BEST
                            vns_scores[op_order[2]] += REWARD_BETTER
                        end
                        best_solution = deepcopy(current_solution)
                        best_cost = current_cost
                        vns_improvements += 1
                        println("[Iter $iteration] VNS NEW BEST $(@sprintf("%.2f", best_cost)) (K=$k, op=$(op_order[1]), time=$(@sprintf("%.1f", time()-start_all))s)")
                    else
                        if ADAPTIVE_MODE == "adaptive"
                            vns_scores[op_order[1]] += REWARD_BETTER
                            vns_scores[op_order[2]] += REWARD_ACCEPTED
                        end
                    end
                    k = 1
                    break
                else
                    if ADAPTIVE_MODE == "adaptive"
                        vns_scores[op_order[1]] = vns_scores[op_order[1]] * 0.95 + REWARD_REJECTED
                    end
                    k += 1
                end
            end
        end

        if ADAPTIVE_MODE == "adaptive" && iteration % 10 == 0
            for op in keys(vns_scores)
                vns_scores[op] = max(0.5, vns_scores[op] * 0.98)
            end
            for op in keys(destroy_scores)
                destroy_scores[op] = max(0.5, destroy_scores[op] * 0.98)
            end
            for op in keys(repair_scores)
                repair_scores[op] = max(0.5, repair_scores[op] * 0.98)
            end
        end

        if ENABLE_VEHICLE_REASSIGNMENT && iteration % VEHICLE_REASSIGNMENT_FREQ == 0
            reassigned = try_vehicle_reassignment(current_solution, instance, dist)
            reassigned_cost = solution_cost(reassigned, instance)
            if reassigned_cost < current_cost - 1e-9 && check_depot_capacity(reassigned, instance)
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

    println("\n=== Optimization Summary (without RL) ===")
    println("Operator mode: $OPERATOR_MODE")
    if OPERATOR_MODE == "VNS_LNS"
        println("VNS:LNS ratio: $vns_count : $lns_count")
    end
    println("VNS improvements: $vns_improvements (VNS phases: $vns_iter_cnt)")
    println("LNS improvements: $lns_improvements (LNS phases: $lns_iter_cnt)")
    println("Total iterations: $iteration")

    println("\nVNS Operator Performance:")
    for op in vns_operators
        avg_score = vns_attempts[op] > 0 ? vns_scores[op] / vns_attempts[op] : 0.0
        println("  $op: score=$(@sprintf("%.2f", vns_scores[op])), attempts=$(vns_attempts[op]), avg=$(@sprintf("%.3f", avg_score))")
    end

    println("\nLNS Destroy Operator Performance:")
    for op in destroy_operators
        avg_score = destroy_attempts[op] > 0 ? destroy_scores[op] / destroy_attempts[op] : 0.0
        println("  $op: score=$(@sprintf("%.2f", destroy_scores[op])), attempts=$(destroy_attempts[op]), avg=$(@sprintf("%.3f", avg_score))")
    end

    println("\nLNS Repair Operator Performance:")
    for op in repair_operators
        avg_score = repair_attempts[op] > 0 ? repair_scores[op] / repair_attempts[op] : 0.0
        println("  $op: score=$(@sprintf("%.2f", repair_scores[op])), attempts=$(repair_attempts[op]), avg=$(@sprintf("%.3f", avg_score))")
    end

    return best_solution, vns_scores, []
end

"""
Adaptive VNS with convergence tracking for statistical experiments
Wraps adaptive_vns to record convergence history at regular time intervals
"""
function adaptive_vns_with_tracking(instance, dist, candidates; 
                                   time_limit=TIME_LIMIT, 
                                   convergence_history=nothing,
                                   convergence_interval=1.0)
    if convergence_history === nothing
        return adaptive_vns(instance, dist, candidates, time_limit=time_limit)
    end
    
    start_time = time()
    last_record_time = start_time
    
    best_solution = nothing
    best_cost = Inf

    # Initial solution
    if INITIAL_SOLUTION_METHOD == "greedy"
        current_solution, unserved = initial_solution_greedy(instance, dist)
    else
        current_solution, unserved = initial_solution_regret(instance, dist)
    end
    if !isempty(unserved)
        return nothing, Dict(), unserved
    end
    
    current_cost = solution_cost(current_solution, instance)
    best_solution = deepcopy(current_solution)
    best_cost = current_cost
    
    push!(convergence_history, (0.0, best_cost))
    
    remaining = time_limit
    slice_duration = min(convergence_interval, time_limit / 10)
    
    vns_scores = Dict(op => 1.0 for op in VNS_OPERATORS)
    
    while remaining > 0
        slice_time = min(slice_duration, remaining)
        
        temp_sol, temp_scores, temp_unserved = adaptive_vns(
            instance, dist, candidates, time_limit=slice_time
        )
        
        if temp_sol !== nothing
            temp_cost = solution_cost(temp_sol, instance)
            if temp_cost < best_cost
                best_solution = temp_sol
                best_cost = temp_cost
                vns_scores = temp_scores
            end
        end
        
        elapsed = time() - start_time
        
        if elapsed - last_record_time >= convergence_interval
            push!(convergence_history, (elapsed, best_cost))
            last_record_time = elapsed
        end
        
        remaining = time_limit - elapsed
    end
    
    final_elapsed = time() - start_time
    push!(convergence_history, (final_elapsed, best_cost))
    
    return best_solution, vns_scores, []
end
