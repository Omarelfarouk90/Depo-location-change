using DelimitedFiles
using Random
using Plots
using StatsBase
using DataStructures
using Printf

# --- Configuration ---
const PATH = "grocery_instance_50ors1.txt" # Path to the instance file
const TIME_LIMIT = 150.0 # seconds for demo
const RANDOM_SEED = 1134
Random.seed!(RANDOM_SEED)
const K_NEIGHBORS = 7# Number of neighbors for the candidate list

# RL Bandit Parameters
const BANDIT_EPSILON = 0.25
const BANDIT_ALPHA = 0.11
const BANDIT_TRIES = 10

# --- Time-Dependent Model Configuration (Based on Ichoua et al., 2003) ---
const TIME_PERIODS = Dict(
    1 => (480.0, 600.0),  # Morning Rush (8:00 - 10:00)
    2 => (600.0, 960.0),  # Mid-day (10:00 - 16:00)
    3 => (960.0, 1140.0) # Evening Rush (16:00 - 19:00)
)
const FINAL_PERIOD_END = 1140.0

const ARC_CATEGORIES_THRESHOLDS = Dict(
    1 => 25.0, # Category 1: Short trips (< 25 units)
    2 => 50.0  # Category 2: Medium trips (25-50 units)
)
const TRAVEL_SPEED_MATRIX = Dict(
    (1, 1) => 0.55, (1, 2) => 0.98, (1, 3) => 0.94,
    (2, 1) => 0.90, (2, 2) => 1.2, (2, 3) => 0.98,
    (3, 1) => 1.3, (3, 2) => 1.3, (3, 3) => 1.3
)

# const TRAVEL_SPEED_MATRIX = Dict(
#     (1, 1) => 0.5, (1, 2) => 0.8, (1, 3) => 0.4,
#     (2, 1) => 0.9, (2, 2) => 1.2, (2, 3) => 0.8,
#     (3, 1) => 1.3, (3, 2) => 1.8, (3, 3) => 1.2
# )

# --- Data Structures ---
struct Depot
    id::Int
    x::Float64
    y::Float64
    ready::Float64
    due::Float64
    service::Float64
    demands::Vector{Float64}
    periods::Vector{Int}
    vehicle_types::Vector{Int}
end

struct Customer
    id::Int
    x::Float64
    y::Float64
    ready::Float64
    due::Float64
    service::Float64
    demands::Vector{Float64}
    periods::Vector{Int}
end

struct Vehicle
    id::Int
    type_id::Int
    start_depot::Int
    end_depot::Int
    capacity::Vector{Float64}
    periods::Vector{Int}
end

struct VehicleType
    id::Int
    name::String
    capacity_vec::Vector{Float64}
    fixed_cost::Float64
    variable_cost::Float64
end

mutable struct Route
    vehicle_id::Int
    period::Int
    seq::Vector{Int}
    load::Vector{Float64}
    arrival_times::Vector{Float64}
    wait_times::Vector{Float64}
    cost::Float64
end

# --- RL Bandit for Candidate Selection ---
mutable struct NeighborBandit
    scores::Vector{Vector{Float64}}
    counts::Vector{Vector{Int}}
    epsilon::Float64
    alpha::Float64
end

function init_bandit(candidates::Vector{Vector{Int}}; epsilon=BANDIT_EPSILON, alpha=BANDIT_ALPHA)
    n = length(candidates)
    scores = [zeros(Float64, max(1, length(candidates[i]))) for i in 1:n]
    counts = [zeros(Int, length(scores[i])) for i in 1:n]
    return NeighborBandit(scores, counts, epsilon, alpha)
end

function select_candidate_for(bandit::NeighborBandit, candidates::Vector{Vector{Int}}, u_idx::Int)
    cand_list = candidates[u_idx]
    if isempty(cand_list)
        return (nothing, 0)
    end
    scores_vec = bandit.scores[u_idx]
    if rand() < bandit.epsilon
        idx = rand(1:length(cand_list))
    else
        maxval = maximum(scores_vec)
        max_indices = findall(x -> x == maxval, scores_vec)
        idx = rand(max_indices)
    end
    return (cand_list[idx], idx)
end

function update_bandit!(bandit::NeighborBandit, u_idx::Int, idx::Int, reward::Float64)
    if idx == 0 return end
    bandit.counts[u_idx][idx] += 1
    q = bandit.scores[u_idx][idx]
    bandit.scores[u_idx][idx] = q + bandit.alpha * (reward - q)
end

# --- Time-Dependent Travel Time Calculation (NEW) ---
function get_arc_category(distance::Float64)::Int
    if distance < ARC_CATEGORIES_THRESHOLDS[1]
        return 1
    elseif distance < ARC_CATEGORIES_THRESHOLDS[2]
        return 2
    else
        return 3
    end
end

function get_time_period(time::Float64)::Int
    for (p, (start_t, end_t)) in TIME_PERIODS
        if start_t <= time < end_t
            return p
        end
    end
    time < TIME_PERIODS[1][1] && return 1
    return length(TIME_PERIODS)
end

function calculate_piecewise_travel_time(dist::Float64, departure_time::Float64)::Float64
    if dist <= 1e-9 return 0.0 end
    arc_cat = get_arc_category(dist)
    current_time = departure_time
    remaining_dist = dist
    while remaining_dist > 1e-9
        current_period = get_time_period(current_time)
        speed = TRAVEL_SPEED_MATRIX[(arc_cat, current_period)]
        period_start, period_end = TIME_PERIODS[current_period]
        effective_period_end = (current_period == length(TIME_PERIODS)) ? Inf : period_end
        time_to_travel_remaining = remaining_dist / speed
        if current_time + time_to_travel_remaining <= effective_period_end
            current_time += time_to_travel_remaining
            remaining_dist = 0.0
            break
        else
            dist_in_period = speed * (effective_period_end - current_time)
            remaining_dist -= dist_in_period
            current_time = effective_period_end
        end
    end
    return current_time - departure_time
end

# --- File Parsing ---
function parse_grocery_file(path)
    vehicle_types = Dict{Int,VehicleType}()
    depots = Dict{Int,Depot}()
    vehicles = Dict{Int,Vehicle}()
    customers = Dict{Int,Customer}()
    dist_time_matrix = Dict{Int,Dict{Int,Tuple{Float64,Float64}}}()

    current_section = ""
    open(path, "r") do f
        for line in eachline(f)
            s = strip(line)
            if isempty(s) || startswith(uppercase(s), "PROBLEM_TITLE")
                continue
            end
            if startswith(uppercase(s), "VEHICLES_TYPES")
                current_section = "VEHICLES_TYPES"
                continue
            elseif startswith(uppercase(s), "DEPOTS")
                current_section = "DEPOTS"
                continue
            elseif startswith(uppercase(s), "VEHICLE_CONFIG")
                current_section = "VEHICLE_CONFIG"
                continue
            elseif startswith(uppercase(s), "DISTANCE_MATRIX")
                current_section = "DISTANCE_MATRIX"
                continue
            elseif startswith(uppercase(s), "CUSTOMERS")
                current_section = "CUSTOMERS"
                continue
            elseif startswith(uppercase(s), "PRODUCTS")
                current_section = "PRODUCTS"
                continue
            end
            parts = split(s)
            isempty(parts) && continue
            if current_section == "VEHICLES_TYPES" && !startswith(uppercase(s), "ID")
                type_id, type_name = parse(Int, parts[1]), parts[2]
                fixed_cost = parse(Float64, parts[end-1])
                variable_cost = parse(Float64, parts[end])
                capacities = [parse(Float64, p) for p in parts[3:end-2]]
                vehicle_types[type_id] = VehicleType(type_id, type_name, capacities, fixed_cost, variable_cost)
            elseif current_section == "DEPOTS" && !startswith(uppercase(s), "ID")
                d_id, x, y, start_p, end_p = parse(Int, parts[1]), parse(Float64, parts[2]), parse(Float64, parts[3]), parse(Int, parts[4]), parse(Int, parts[5])
                v_types = [parse(Int, v) for v in split(parts[6], ',')]
                depots[d_id] = Depot(d_id, x, y, 0.0, Inf, 0.0, zeros(length(first(values(vehicle_types)).capacity_vec)), collect(start_p:end_p), v_types)
            elseif current_section == "VEHICLE_CONFIG" && !startswith(uppercase(s), "VEHICLE_ID")
                v_id, t_id, start_d, end_d = parse(Int, parts[1]), parse(Int, parts[2]), parse(Int, parts[3]), parse(Int, parts[4])
                periods = [parse(Int, p) for p in split(parts[5], ',')]
                vehicles[v_id] = Vehicle(v_id, t_id, start_d, end_d, vehicle_types[t_id].capacity_vec, periods)
            elseif current_section == "DISTANCE_MATRIX" && !startswith(uppercase(s), "FROM_ID")
                from_id, to_id, dist_val, time_val = parse(Int, parts[1]), parse(Int, parts[2]), parse(Float64, parts[3]), parse(Float64, parts[4])
                if !haskey(dist_time_matrix, from_id) 
                    dist_time_matrix[from_id] = Dict{Int,Tuple{Float64,Float64}}() 
                end
                dist_time_matrix[from_id][to_id] = (dist_val, time_val)
                # if !haskey(dist_time_matrix, from_id) dist_time_matrix[from_id] = Dict{Int,Tuple{Float64,Float64}}() end
                # dist_time_matrix[from_id][to_id] = (dist_val, time_val)
                # if !haskey(dist_time_matrix, to_id) dist_time_matrix[to_id] = Dict{Int,Tuple{Float64,Float64}}() end
                # dist_time_matrix[to_id][from_id] = (dist_val, time_val)
            elseif current_section == "CUSTOMERS" && !startswith(uppercase(s), "ID")
                c_id, x, y, ready, due, service = parse(Int, parts[1]), parse(Float64, parts[2]), parse(Float64, parts[3]), parse(Float64, parts[4]), parse(Float64, parts[5]), parse(Float64, parts[6])
                periods = [parse(Int, p) for p in split(parts[7], ',')]
                customers[c_id] = Customer(c_id, x, y, ready, due, service, Float64[], periods)
            elseif current_section == "PRODUCTS" && !startswith(uppercase(s), "CUST_ID")
                c_id = parse(Int, parts[1])
                demands = [parse(Float64, p) for p in parts[2:end]]
                customers[c_id] = Customer(c_id, customers[c_id].x, customers[c_id].y, customers[c_id].ready, customers[c_id].due, customers[c_id].service, demands, customers[c_id].periods)
            end
        end
    end
    all_nodes = vcat(collect(values(depots)), collect(values(customers)))
    node_map = Dict(node.id => i for (i, node) in enumerate(all_nodes))
    return Dict{String,Any}(
        "customers" => customers,
        "depots" => depots,
        "vehicles" => vehicles,
        "vehicle_types" => vehicle_types,
        "dist_time_matrix" => dist_time_matrix,
        "all_nodes" => all_nodes,
        "node_map" => node_map
    )
end

# --- Preprocessing ---
function build_distance_matrix(instance)
    n = length(instance["all_nodes"])
    dist = zeros(n, n)
    time_matrix = zeros(n, n)
    node_map = instance["node_map"]
    for (from_id, to_data) in instance["dist_time_matrix"]
        !haskey(node_map, from_id) && continue
        i = node_map[from_id]
        for (to_id, (d, t)) in to_data
            !haskey(node_map, to_id) && continue
            j = node_map[to_id]
            dist[i, j] = d
            time_matrix[i, j] = t
        end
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
    return total_cost
end

# --- RL-enhanced Local Search ---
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
    end
    return best_solution, scores, []
end

function validate_solution(instance, solution, dist)
    println("\n--- Solution Validation ---")
    if solution === nothing
        println("Validation Failed: No solution to validate.")
        return false
    end
    all_customers = Set(keys(instance["customers"]))
    served_customers = Set(c.id for r in solution for c in instance["all_nodes"][r.seq[2:end-1]])
    unserved = setdiff(all_customers, served_customers)
    if !isempty(unserved)
        println("Validation FAILED: Unserved customers: $unserved")
        return false
    end
    println("Validation OK: All customers are served.")
    for (i, route) in enumerate(solution)
        if length(route.seq) > 2
            vehicle = instance["vehicles"][route.vehicle_id]
            is_feasible, _ = evaluate_route(route.seq, instance, dist, vehicle)
            if !is_feasible
                println("Validation FAILED: Route $i for vehicle $(route.vehicle_id) is infeasible.")
                return false
            end
        end
    end
    println("Validation OK: All routes are feasible.")
    return true
end

function plot_solution(instance, solution; out_path=nothing)
    p = plot(title="VRP Solution", legend=:outertopright, size=(800, 800))
    for d in values(instance["depots"])
        scatter!(p, [d.x], [d.y], markershape=:square, markercolor=:red, markersize=8, label="Depot $(d.id)")
    end
    xs = [c.x for c in values(instance["customers"])]
    ys = [c.y for c in values(instance["customers"])]
    scatter!(p, xs, ys, markercolor=:blue, markersize=2, label="Customers")
    used_routes = filter(r -> length(r.seq) > 2, solution)
    if !isempty(used_routes)
        colors = distinguishable_colors(length(used_routes), [RGB(0.5,0.5,0.5)])
        for (i, route) in enumerate(used_routes)
            seq = route.seq
            rx = [instance["all_nodes"][j].x for j in seq]
            ry = [instance["all_nodes"][j].y for j in seq]
            plot!(p, rx, ry, linecolor=colors[i], linewidth=1.5, alpha=0.8, label="")
        end
    end
    total_cost = solution_cost(solution, instance)
    plot!(p, title="VRP Solution: $(length(used_routes)) routes, Total Cost: $(@sprintf("%.1f", total_cost))")
    if out_path !== nothing savefig(p, out_path) end
    display(p)
end

function main()
    try
        instance = parse_grocery_file(PATH)
        dist, _ = build_distance_matrix(instance)
        candidates = build_candidate_lists(instance, dist, K_NEIGHBORS)
        println("Built candidate lists with k=$K_NEIGHBORS")
        t0 = time()
        best_sol, final_scores, unserved_customers = adaptive_vns(instance, dist, candidates, time_limit=TIME_LIMIT)
        elapsed = time() - t0
        println("\n=== Adaptive VNS with Time-Dependency Finished ===")
        if best_sol === nothing
            println("No complete solution found. Unserved: $unserved_customers")
        else
            final_cost = solution_cost(best_sol, instance)
            num_used_routes = count(r -> length(r.seq) > 2, best_sol)
            println("Elapsed $(@sprintf("%.1f", elapsed))s   Best cost $(@sprintf("%.2f", final_cost))   Used Routes $(num_used_routes)")
            println("Final operator scores:", Dict(k => round(v, digits=2) for (k,v) in final_scores))
            is_valid = validate_solution(instance, best_sol, dist)
            println("\nFinal Result: The solution is $(is_valid ? "VALID 👍" : "INVALID 👎")")
            out_path_txt = "grocery_solution_heuristic.txt"
            open(out_path_txt, "w") do fo
                final_cost = solution_cost(best_sol, instance)
                used_routes = filter(r -> length(r.seq) > 2, best_sol)
                write(fo, "Total cost $(@sprintf("%.2f", final_cost)) Routes $(length(used_routes))\n")
                for (i, r) in enumerate(used_routes)
                    node_ids = join([instance["all_nodes"][node_idx].id for node_idx in r.seq], " ")
                    vehicle = instance["vehicles"][r.vehicle_id]
                    vehicle_type = instance["vehicle_types"][vehicle.type_id]
                    total_route_cost = vehicle_type.fixed_cost + r.cost
                    write(fo, "R$(i): period=$(r.period) vehicle=$(r.vehicle_id) total_cost=$(@sprintf("%.2f", total_route_cost)) seq=$node_ids\n")
                end
            end
            println("Saved solution to:", out_path_txt)
            plot_solution(instance, best_sol, out_path="grocery_solution_heuristic.png")
        end
    catch e
        if isa(e, SystemError) && occursin("no such file", e.msg)
            println("\nError: A required file was not found. Please ensure '$PATH' exists in the same directory.")
        else
            rethrow(e)
        end
    end
end

main()