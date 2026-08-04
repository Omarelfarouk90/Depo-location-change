# Route evaluation functions

function propagate_suffix(seq, start_idx, start_time, instance, dist, vehicle_type_id, period)
    all_nodes = instance["all_nodes"]
    ready = [n.ready for n in all_nodes]
    due = [n.due for n in all_nodes]
    service = [n.service for n in all_nodes]
    arrival = zeros(length(seq))
    wait = zeros(length(seq))
    time_ = start_time
    if start_idx > 1
        arrival[start_idx-1] = start_time
        wait[start_idx-1] = 0.0
    end
    for k in start_idx:length(seq)
        i = seq[k-1]
        j = seq[k]
        departure_time_from_i = time_ + service[i]
        distance_ij = dist[i, j]
        travel_time = calculate_piecewise_travel_time(distance_ij, departure_time_from_i)
        arrival_at_j = departure_time_from_i + travel_time
        time_ = max(ready[j], arrival_at_j)
        arrival[k] = time_
        wait[k] = time_ - arrival_at_j
        if time_ > due[j] + 1e-9
            return false, nothing, nothing
        end
    end
    return true, arrival, wait
end

function evaluate_route(seq, instance, dist, vehicle)
    all_nodes = instance["all_nodes"]
    demands = [n.demands for n in all_nodes]
    vehicle_capacity = vehicle.capacity
    current_load = zeros(length(vehicle_capacity))
    for node_idx in seq
        for i in 1:length(demands[node_idx])
            current_load[i] += demands[node_idx][i]
        end
    end
    for i in 1:length(current_load)
        if current_load[i] > vehicle_capacity[i] + 1e-9
            return false, nothing
        end
    end
    start_depot_idx = instance["node_map"][vehicle.start_depot]
    end_depot_idx = instance["node_map"][vehicle.end_depot]
    customer_nodes_only = filter(i -> i != start_depot_idx && i != end_depot_idx, seq)
    full_seq = vcat([start_depot_idx], customer_nodes_only, [end_depot_idx])
    if length(unique(customer_nodes_only)) != length(customer_nodes_only)
        return false, nothing 
    end
    vehicle_type_id = vehicle.type_id
    period = vehicle.periods[1]
    feasible, arrival_times, wait_times = propagate_suffix(full_seq, 2, all_nodes[start_depot_idx].ready, instance, dist, vehicle_type_id, period)
    if !feasible
        return false, nothing
    end
    distance = sum(dist[full_seq[k-1], full_seq[k]] for k in 2:length(full_seq))
    vehicle_type = instance["vehicle_types"][vehicle.type_id]
    variable_cost_component = distance * vehicle_type.variable_cost
    return true, Route(vehicle.id, vehicle.periods[1], full_seq, current_load, arrival_times, wait_times, variable_cost_component)
end

function solution_cost(routes, instance)
    used_vehicles = Set{Int}()
    variable_costs = 0.0
    active_depots = Set{Int}()
    for r in routes
        if length(r.seq) > 2
            push!(used_vehicles, r.vehicle_id)
            variable_costs += r.cost
            # Track which depots are used for activation cost
            vehicle = instance["vehicles"][r.vehicle_id]
            push!(active_depots, vehicle.start_depot)
            push!(active_depots, vehicle.end_depot)
        end
    end
    fixed_costs = 0.0
    for v_id in used_vehicles
        vehicle = instance["vehicles"][v_id]
        vehicle_type = instance["vehicle_types"][vehicle.type_id]
        fixed_costs += vehicle_type.fixed_cost
    end
    # Add depot activation costs
    depot_cost = 0.0
    for depot_id in active_depots
        depot = instance["depots"][depot_id]
        depot_cost += depot.activation_cost
    end
    return fixed_costs + variable_costs + depot_cost
end
