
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

# --- Preprocessing ---
function build_distance_matrix(instance)
    n = length(instance["all_nodes"])
    dist = zeros(n, n)
    time_matrix = zeros(n, n)
    node_map = instance["node_map"]

    # Track which arcs are present
    filled = Set{Tuple{Int,Int}}()

    for (from_id, to_data) in instance["dist_time_matrix"]
        !haskey(node_map, from_id) && continue
        i = node_map[from_id]
        for (to_id, (d, t)) in to_data
            !haskey(node_map, to_id) && continue
            j = node_map[to_id]
            dist[i, j] = d
            time_matrix[i, j] = t
            push!(filled, (i, j))
        end
    end

    # Fill missing arcs with Euclidean distance estimates
    all_nodes = instance["all_nodes"]
    missing_count = 0
    for i in 1:n, j in 1:n
        if i != j && (i, j) ∉ filled
            c1 = all_nodes[i]
            c2 = all_nodes[j]
            # Euclidean distance in degrees → approximate km (111km per degree)
            euclidean_dist = 111.0 * sqrt((c1.x - c2.x)^2 + (c1.y - c2.y)^2)
            approx_time = euclidean_dist / 40.0 * 60.0  # assume ~40 km/h avg speed → minutes
            dist[i, j] = euclidean_dist
            time_matrix[i, j] = approx_time
            missing_count += 1
        end
    end

    if missing_count > 0
        println("⚠️  WARNING: $missing_count missing arc(s) in distance matrix. Filled with Euclidean estimates.")
    end

    return dist, time_matrix
end

function build_candidate_lists(instance, dist, k)
    n = length(instance["all_nodes"])
    candidates = [Int[] for _ in 1:n]
    node_map = instance["node_map"]
    customer_nodes = [c for c in instance["all_nodes"] if c.id in keys(instance["customers"])]

    for node_i in customer_nodes
        i = node_map[node_i.id]
        dists_to_i = Tuple{Float64, Int}[]
        for node_j in customer_nodes
            j = node_map[node_j.id]
            if i != j
                push!(dists_to_i, (dist[i, j], j))
            end
        end
        sort!(dists_to_i)
        candidates[i] = [j for (d, j) in dists_to_i[1:min(k, end)]]
    end
    return candidates
end

# --- Core Logic with Time-Dependency ---

"""
Propagates time constraints through a route sequence from a starting index.
MODIFIED to use the new piecewise time-dependent travel time calculation.
"""
function propagate_suffix(seq, start_idx, start_time, instance, dist, vehicle_type_id, period)
    all_nodes = instance["all_nodes"]
    ready = [n.ready for n in all_nodes]
    due = [n.due for n in all_nodes]
    service = [n.service for n in all_nodes]
    
    arrival = zeros(length(seq))
    wait = zeros(length(seq))
    time_ = start_time
    
    # Initialize arrival and wait time for the node before the start_idx
    if start_idx > 1
        arrival[start_idx-1] = start_time
        wait[start_idx-1] = 0.0
    end

    for k in start_idx:length(seq)
        i = seq[k-1]
        j = seq[k]
        
        # --- MODIFICATION IS HERE ---
        # Calculate departure time from node i
        departure_time_from_i = time_ + service[i]
        
        # Get travel time using the new piecewise function
        distance_ij = dist[i, j]
        travel_time = calculate_piecewise_travel_time(distance_ij, departure_time_from_i)
        # --- END MODIFICATION ---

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

"""
Evaluates a single route for feasibility and cost.
MODIFIED to pass the distance matrix to propagate_suffix.
"""
function evaluate_route(seq, instance, dist, vehicle)
    all_nodes = instance["all_nodes"]
    demands = [n.demands for n in all_nodes]
    
    # Check period compatibility for all customers in the route
    for node_idx in seq
        node = all_nodes[node_idx]
        if isa(node, Customer)
            if !is_period_compatible(node, vehicle)
                return false, nothing
            end
        end
    end
    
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
     # 🐛 FIX: Ensure the route only contains customer indices for the internal part
    customer_nodes_only = filter(i -> i != start_depot_idx && i != end_depot_idx, seq)

    full_seq = vcat([start_depot_idx], customer_nodes_only, [end_depot_idx])
    #full_seq = vcat([start_depot_idx], seq[2:end-1], [end_depot_idx])
    # 🐛 Also check for duplicated customer nodes:
    if length(unique(customer_nodes_only)) != length(customer_nodes_only)
         #@warn "Duplicate customer found in route sequence during evaluation."
         return false, nothing 
    end
    
    
    
    # --- MODIFICATION IS HERE ---
    vehicle_type_id = vehicle.type_id
    period = vehicle.periods[1] # Assuming vehicle operates in one period per route
    feasible, arrival_times, wait_times = propagate_suffix(full_seq, 2, all_nodes[start_depot_idx].ready, instance, dist, vehicle_type_id, period)
    # --- END MODIFICATION ---

    if !feasible
        return false, nothing
    end

    distance = sum(dist[full_seq[k-1], full_seq[k]] for k in 2:length(full_seq))
    vehicle_type = instance["vehicle_types"][vehicle.type_id]
    variable_cost_component = distance * vehicle_type.variable_cost

    return true, Route(vehicle.id, vehicle.periods[1], full_seq, current_load, arrival_times, wait_times, variable_cost_component)
end