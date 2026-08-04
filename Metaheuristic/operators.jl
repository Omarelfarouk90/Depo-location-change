# --- Period Compatibility Check ---
"""
Check if a customer can be served by a vehicle based on their period constraints.
A customer can only be served by a vehicle if their delivery periods overlap.
"""
function is_period_compatible(customer::Customer, vehicle::Vehicle)
    return !isempty(intersect(customer.periods, vehicle.periods))
end

function is_period_compatible(customer_idx::Int, vehicle::Vehicle, instance)
    node = instance["all_nodes"][customer_idx]
    if isa(node, Customer)
        return is_period_compatible(node, vehicle)
    end
    return true  # Depots are always compatible
end

# --- Core Logic with Time-Dependency ---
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
    
    # Check period compatibility for all customers in the route
    for node_idx in seq
        node = all_nodes[node_idx]
        if isa(node, Customer)
            if !is_period_compatible(node, vehicle)
                return false, nothing
            end
        end
    end
    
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
    # 🐛 FIX: Ensure the route only contains customer indices for the internal part
    customer_nodes_only = filter(i -> i != start_depot_idx && i != end_depot_idx, seq)

    full_seq = vcat([start_depot_idx], customer_nodes_only, [end_depot_idx])
    #full_seq = vcat([start_depot_idx], seq[2:end-1], [end_depot_idx])
    # 🐛 Also check for duplicated customer nodes:
    if length(unique(customer_nodes_only)) != length(customer_nodes_only)
         #@warn "Duplicate customer found in route sequence during evaluation."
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

# Check depot capacity constraints across all routes in solution
# Tracks total throughput (outbound + inbound trips) per depot per period per product type
function check_depot_capacity(routes, instance)
    # Initialize depot usage tracking: depot_usage[(depot_id, period, product_k)] => total_load
    depot_usage = Dict{Tuple{Int,Int,Int}, Float64}()
    
    # Accumulate loads from all routes
    for route in routes
        if length(route.seq) <= 2  # Empty route (only start and end depot)
            continue
        end
        
        vehicle = instance["vehicles"][route.vehicle_id]
        depot_id = vehicle.start_depot
        period = route.period
        
        # Add route load to depot usage (counts both outbound and inbound trips)
        for k in 1:length(route.load)
            key = (depot_id, period, k)
            depot_usage[key] = get(depot_usage, key, 0.0) + route.load[k]
        end
    end
    
    # Check all depot capacity constraints
    for ((depot_id, period, k), usage) in depot_usage
        depot = instance["depots"][depot_id]
        if usage > depot.capacity[k] + 1e-9
            return false  # DEPOT CAPACITY VIOLATED
        end
    end
    
    return true  # All depot capacities satisfied
end

function initial_solution_regret(instance, dist; regret_k::Int=2)
    customers = collect(keys(instance["customers"]))
    vehicles = collect(values(instance["vehicles"]))
    routes = Route[]
    for period in 1:3
        period_vehicles = [v for v in vehicles if period in v.periods]
        for vehicle in period_vehicles
            start_depot_idx = instance["node_map"][vehicle.start_depot]
            end_depot_idx = instance["node_map"][vehicle.end_depot]
            feasible, route_obj = evaluate_route([start_depot_idx, end_depot_idx], instance, dist, vehicle)
            if feasible
                push!(routes, route_obj)
            end
        end
    end
    unassigned = Set(customers)
    while !isempty(unassigned)
        customer_regrets = []
        for cust_id in collect(unassigned)
            cust_idx = instance["node_map"][cust_id]
            insertion_options = []
            for (r_idx, route) in enumerate(routes)
                vehicle = instance["vehicles"][route.vehicle_id]
                # Check if customer can be served by this vehicle based on periods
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
                @warn "Customer $cust_id cannot be feasibly inserted. Remaining unassigned: $(length(unassigned))"
                return routes, collect(unassigned)
            end
            sort!(insertion_options, by = first)
            regret_val = if length(insertion_options) >= regret_k
                insertion_options[regret_k][1] - insertion_options[1][1]
            else
                insertion_options[1][1]
            end
            push!(customer_regrets, (regret_val, insertion_options[1], cust_id))
        end
        sort!(customer_regrets, by = first, rev = true)
        best_choice = customer_regrets[1]
        best_insertion_info = best_choice[2]
        cust_to_insert_id = best_choice[3]
        route_to_update_idx = best_insertion_info[2]
        new_route_obj = best_insertion_info[4]
        routes[route_to_update_idx] = new_route_obj
        pop!(unassigned, cust_to_insert_id)
    end
    return routes, []
end

function delta_relocate(route_a, ia, route_b, jb, instance, dist)
    seq_a = route_a.seq; seq_b = route_b.seq
    u_idx = seq_a[ia]
    demands_u = instance["all_nodes"][u_idx].demands
    v_b = instance["vehicles"][route_b.vehicle_id]
    
    # Check period compatibility: customer must be compatible with destination vehicle
    if !is_period_compatible(u_idx, v_b, instance)
        return nothing
    end
    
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
    
    # Check period compatibility: both customers must be compatible with their destination vehicles
    v_a = instance["vehicles"][route_a.vehicle_id]
    v_b = instance["vehicles"][route_b.vehicle_id]
    if !is_period_compatible(u_idx, v_b, instance) || !is_period_compatible(v_idx, v_a, instance)
        return nothing
    end
    
    demands_u = instance["all_nodes"][u_idx].demands
    demands_v = instance["all_nodes"][v_idx].demands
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

function solution_cost(routes, instance)
    total_cost = 0.0
    for r in routes
        if length(r.seq) > 2
            vehicle = instance["vehicles"][r.vehicle_id]
            vehicle_type = instance["vehicle_types"][vehicle.type_id]
            total_cost += vehicle_type.fixed_cost
            total_cost += r.cost
        end
    end
    
    # Add depot activation costs
    depot_cost = calculate_depot_costs(routes, instance)
    total_cost += depot_cost
    
    return total_cost
end

# Calculate depot activation costs based on which depots are used
function calculate_depot_costs(routes, instance)
    active_depots = Set{Int}()  # Track which depot IDs are used
    
    for r in routes
        if length(r.seq) > 2  # Route has customers
            vehicle = instance["vehicles"][r.vehicle_id]
            push!(active_depots, vehicle.start_depot)
            push!(active_depots, vehicle.end_depot)
        end
    end
    
    depot_cost = 0.0
    for depot_id in active_depots
        depot = instance["depots"][depot_id]
        depot_cost += depot.activation_cost
    end
    
    return depot_cost
end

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