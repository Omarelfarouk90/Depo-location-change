"""
    local_search_adaptive(routes, instance, dist, time_left, operator_order, candidates, bandit)

Run adaptive local search over a set of routes within a time budget.  \\

Iterates over the operator order (relocate, swap, twoopt), uses the neighbor bandit to pick candidates, \\
applies the first improving move found, and updates bandit rewards.  \\
Stops when no improvements remain or `time_left` is exhausted.
"""
function local_search_adaptive(routes, instance, dist, time_left, operator_order, candidates, bandit)
    start = time()
    best_routes = deepcopy(routes)
    cust_to_route_map = Dict(c => i for (i, r) in enumerate(best_routes) for c in r.seq[2:end-1])
    improved = true
    while improved
        improved = false
        if time() - start > time_left break end
        for op in operator_order
            if op == "relocate"
                found_improvement = false
                shuffled_routes_indices = shuffle(1:length(best_routes))
                for a_idx in shuffled_routes_indices
                    r_a = best_routes[a_idx]
                    if length(r_a.seq) <= 2 continue end
                    ia = rand(2:length(r_a.seq)-1)
                    u_idx = r_a.seq[ia]
                    for attempt in 1:BANDIT_TRIES
                        v_idx, cand_idx = select_candidate_for(bandit, candidates, u_idx)
                        if v_idx === nothing || !haskey(cust_to_route_map, v_idx) continue end
                        b_idx = cust_to_route_map[v_idx]
                        a_idx == b_idx && continue
                        r_b = best_routes[b_idx]
                        for jb in 2:length(r_b.seq)
                            res = delta_relocate(r_a, ia, r_b, jb, instance, dist)
                            if res !== nothing && res[1] < -1e-9
                                _, _, new_a, new_b = res
                                best_routes[a_idx], best_routes[b_idx] = new_a, new_b
                                update_bandit!(bandit, u_idx, cand_idx, 1.0)
                                improved = true
                                cust_to_route_map = Dict(c => i for (i, r) in enumerate(best_routes) for c in r.seq[2:end-1])
                                found_improvement = true; break
                            else
                                update_bandit!(bandit, u_idx, cand_idx, 0.0)
                            end
                        end
                        found_improvement && break
                    end
                    found_improvement && break
                end
            elseif op == "swap"
                found_improvement = false
                shuffled_routes_indices = shuffle(1:length(best_routes))
                for a_idx in shuffled_routes_indices
                    r_a = best_routes[a_idx]
                    if length(r_a.seq) <= 2 continue end
                    ia = rand(2:length(r_a.seq)-1)
                    u = r_a.seq[ia]
                    for attempt in 1:BANDIT_TRIES
                        v, cand_idx = select_candidate_for(bandit, candidates, u)
                        if v === nothing || !haskey(cust_to_route_map, v) continue end
                        b_idx = cust_to_route_map[v]
                        a_idx >= b_idx && continue
                        r_b = best_routes[b_idx]
                        jb = findfirst(x -> x == v, r_b.seq)
                        res = delta_swap(r_a, ia, r_b, jb, instance, dist)
                        if res !== nothing && res[1] < -1e-9
                            _, _, new_a, new_b = res
                            best_routes[a_idx], best_routes[b_idx] = new_a, new_b
                            update_bandit!(bandit, u, cand_idx, 1.0)
                            improved = true
                            cust_to_route_map = Dict(c => i for (i, r) in enumerate(best_routes) for c in r.seq[2:end-1])
                            found_improvement = true; break
                        else
                            update_bandit!(bandit, u, cand_idx, 0.0)
                        end
                        found_improvement && break
                    end
                    found_improvement && break
                end
            elseif op == "twoopt"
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
