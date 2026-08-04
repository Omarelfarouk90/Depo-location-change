# Local search operators

function delta_relocate(route_a, ia, route_b, jb, instance, dist)
    seq_a = route_a.seq; seq_b = route_b.seq
    u_idx = seq_a[ia]
    demands_u = instance["all_nodes"][u_idx].demands
    v_b = instance["vehicles"][route_b.vehicle_id]
    new_load_b = route_b.load .+ demands_u
    for i in 1:length(new_load_b)
        if new_load_b[i] > v_b.capacity[i] + 1e-9
            return nothing
        end
    end
    new_seq_a = vcat(seq_a[1:ia-1], seq_a[ia+1:end])
    new_seq_b = vcat(seq_b[1:jb-1], [u_idx], seq_b[jb:end])
    feasible_a, new_route_a = evaluate_route(new_seq_a, instance, dist, instance["vehicles"][route_a.vehicle_id])
    !feasible_a && return nothing
    feasible_b, new_route_b = evaluate_route(new_seq_b, instance, dist, v_b)
    !feasible_b && return nothing
    delta = (new_route_a.cost + new_route_b.cost) - (route_a.cost + route_b.cost)
    return delta, true, new_route_a, new_route_b
end

function delta_swap(route_a, ia, route_b, jb, instance, dist)
    seq_a = route_a.seq; seq_b = route_b.seq
    u_idx = seq_a[ia]; v_idx = seq_b[jb]
    demands_u = instance["all_nodes"][u_idx].demands
    demands_v = instance["all_nodes"][v_idx].demands
    v_a = instance["vehicles"][route_a.vehicle_id]
    v_b = instance["vehicles"][route_b.vehicle_id]
    new_load_a = route_a.load .- demands_u .+ demands_v
    new_load_b = route_b.load .- demands_v .+ demands_u
    for i in 1:length(new_load_a)
        if new_load_a[i] > v_a.capacity[i] + 1e-9 || new_load_b[i] > v_b.capacity[i] + 1e-9
            return nothing
        end
    end
    new_seq_a = copy(seq_a); new_seq_a[ia] = v_idx
    new_seq_b = copy(seq_b); new_seq_b[jb] = u_idx
    feasible_a, new_route_a = evaluate_route(new_seq_a, instance, dist, v_a)
    !feasible_a && return nothing
    feasible_b, new_route_b = evaluate_route(new_seq_b, instance, dist, v_b)
    !feasible_b && return nothing
    delta = (new_route_a.cost + new_route_b.cost) - (route_a.cost + route_b.cost)
    return delta, true, new_route_a, new_route_b
end

function delta_2opt(route, i, k, instance, dist)
    seq = route.seq
    if i < 2 || k >= length(seq) || i >= k return nothing end
    new_seq = vcat(seq[1:i-1], reverse(seq[i:k]), seq[k+1:end])
    vehicle = instance["vehicles"][route.vehicle_id]
    feasible, new_route = evaluate_route(new_seq, instance, dist, vehicle)
    !feasible && return nothing
    delta = new_route.cost - route.cost
    return delta, true, new_route
end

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
                found_improvement = false
                shuffled_routes_indices = shuffle(1:length(best_routes))
                for a_idx in shuffled_routes_indices
                    r_a = best_routes[a_idx]
                    if length(r_a.seq) <= 2 continue end
                    ia = rand(2:length(r_a.seq)-1)
                    u_idx = r_a.seq[ia]
                    for attempt in 1:5
                        v_idx = select_candidate_for_simple(candidates, u_idx)
                        if v_idx === nothing || !haskey(cust_to_route_map, v_idx) continue end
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
                found_improvement = false
                shuffled_routes_indices = shuffle(1:length(best_routes))
                for a_idx in shuffled_routes_indices
                    r_a = best_routes[a_idx]
                    if length(r_a.seq) <= 2 continue end
                    ia = rand(2:length(r_a.seq)-1)
                    u = r_a.seq[ia]
                    for attempt in 1:5
                        v = select_candidate_for_simple(candidates, u)
                        if v === nothing || !haskey(cust_to_route_map, v) continue end
                        b_idx = cust_to_route_map[v]
                        a_idx >= b_idx && continue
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
