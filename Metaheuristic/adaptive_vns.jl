const VEHICLE_REASSIGNMENT_FREQ = 50  # Perform vehicle reassignment every N iterations

function adaptive_vns(instance, dist, candidates; time_limit=TIME_LIMIT)
    start_all = time()
    best_solution = nothing; best_cost = Inf
    operators = ["relocate",  "twoopt","swap"]
    #operators = ["relocate", "swap", "twoopt"]
    #operators = [ "twoopt", "swap","relocate"]
    scores = Dict(op => 1.0 for op in operators)
    bandit = init_bandit(candidates)
    iteration = 0
    current_solution, unserved = initial_solution_regret(instance, dist)
    if !isempty(unserved)
        println("Initial solution could not serve all customers.")
        return nothing, scores, unserved
    end
    current_cost = solution_cost(current_solution, instance)
    best_solution = deepcopy(current_solution)
    best_cost = current_cost
    println("Initial solution cost: $(@sprintf("%.2f", best_cost))")
    while time() - start_all < time_limit
        iteration += 1
        remaining = time_limit - (time() - start_all)
        ops_prob = [scores[op] for op in operators]
        op_order = sample(operators, Weights(ops_prob), length(operators), replace=false)
        shaken_solution = deepcopy(current_solution)
        k = 1
        while k <= 3 && time() - start_all < time_limit
            for _ in 1:(k * 5)
                if length(shaken_solution) < 2 break end
                a = rand(1:length(shaken_solution)); b = rand(1:length(shaken_solution))
                if length(shaken_solution[a].seq) <= 2 || length(shaken_solution[b].seq) <= 2 continue end
                ia = rand(2:length(shaken_solution[a].seq)-1)
                jb = rand(2:length(shaken_solution[b].seq))
                res = delta_relocate(shaken_solution[a], ia, shaken_solution[b], jb, instance, dist)
                if res !== nothing
                    _, _, new_a, new_b = res
                    shaken_solution[a], shaken_solution[b] = new_a, new_b
                end
            end
            ls_time = max(0.2, remaining * 0.2)
            improved_routes = local_search_adaptive(shaken_solution, instance, dist, ls_time, op_order, candidates, bandit)
            improved_cost = solution_cost(improved_routes, instance)
            if improved_cost < current_cost - 1e-9
                current_solution = deepcopy(improved_routes)
                current_cost = improved_cost
                scores[op_order[1]] += 3.0; scores[op_order[2]] += 1.5
                if current_cost < best_cost - 1e-9
                    best_solution = deepcopy(current_solution)
                    best_cost = current_cost
                    println("[Iter $iteration] New GLOBAL BEST $(@sprintf("%.2f", best_cost)) (K=$k, op=$(op_order[1]))")
                end
                k = 1
                break
            else
                k += 1
            end
        end
        if iteration % 5 == 0
            for op in keys(scores) scores[op] = max(0.1, scores[op] * 0.95) end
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
    return best_solution, scores, []
end