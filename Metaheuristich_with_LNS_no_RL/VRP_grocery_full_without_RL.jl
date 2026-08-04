#!/usr/bin/env julia
#=
VRP Grocery Solver - Complete Standalone Implementation
Hybrid Variable Neighborhood Search (VNS) with Large Neighborhood Search (LNS)

Features:
- Time-dependent travel times with piecewise calculation
- Multi-product capacity constraints
- Time window constraints
- LNS destroy/repair operators (random, worst, related, shaw)
- VNS local search operators (relocate, swap, 2-opt)
=#

# Required packages
using DelimitedFiles
using Random
using Plots
using StatsBase
using DataStructures
using Printf

# ==================== CONFIGURATION ====================

const TIME_LIMIT = 40.0
const RANDOM_SEED = 1134
Random.seed!(RANDOM_SEED)

const K_NEIGHBORS = 7

const TIME_PERIODS = Dict(
    1 => (480.0, 600.0),   # Morning Rush
    2 => (600.0, 960.0),   # Mid-day
    3 => (960.0, 1140.0)   # Evening Rush
)

const ARC_CATEGORIES_THRESHOLDS = Dict(1 => 25.0, 2 => 50.0)

const TRAVEL_SPEED_MATRIX = Dict(
    (1, 1) => 0.55, (1, 2) => 0.98, (1, 3) => 0.94,
    (2, 1) => 0.90, (2, 2) => 1.2,  (2, 3) => 0.98,
    (3, 1) => 1.3,  (3, 2) => 1.3,  (3, 3) => 1.3
)

# ==================== DATA STRUCTURES ====================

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
    activation_cost::Float64  # Fixed cost to activate/use this depot
    capacity::Vector{Float64}  # Capacity per period for each product type [CAPACITY_A, CAPACITY_B]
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



# ==================== TIME-DEPENDENT TRAVEL ====================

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

# ==================== FILE PARSING ====================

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
                activation_cost = parse(Float64, parts[7])  # Read depot activation cost
                # Parse depot capacity (with backward compatibility)
                capacity = length(parts) >= 9 ? [parse(Float64, parts[8]), parse(Float64, parts[9])] : [Inf, Inf]
                depots[d_id] = Depot(d_id, x, y, 0.0, Inf, 0.0, zeros(length(first(values(vehicle_types)).capacity_vec)), collect(start_p:end_p), v_types, activation_cost, capacity)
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
            elseif current_section == "CUSTOMERS" && !startswith(uppercase(s), "ID")
                c_id, x, y, ready, due, service = parse(Int, parts[1]), parse(Float64, parts[2]), parse(Float64, parts[3]), parse(Float64, parts[4]), parse(Float64, parts[5]), parse(Float64, parts[6])
                periods = [parse(Int, p) for p in split(parts[7], ',')]
                if length(parts) > 7
                    demands = [parse(Float64, p) for p in parts[8:end]]
                    customers[c_id] = Customer(c_id, x, y, ready, due, service, demands, periods)
                else
                    customers[c_id] = Customer(c_id, x, y, ready, due, service, Float64[], periods)
                end
            elseif current_section == "PRODUCTS" && !startswith(uppercase(s), "CUST_ID")
                c_id = parse(Int, parts[1])
                demands = [parse(Float64, p) for p in parts[2:end]]
                if haskey(customers, c_id)
                    customers[c_id] = Customer(c_id, customers[c_id].x, customers[c_id].y, customers[c_id].ready, customers[c_id].due, customers[c_id].service, demands, customers[c_id].periods)
                end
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

# ==================== PREPROCESSING ====================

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

# ==================== ALNS-STYLE ROULETTE WHEEL SELECTION ====================

mutable struct OperatorWeights
    operators::Vector{String}
    weights::Dict{String, Float64}
    scores::Dict{String, Float64}  # Cumulative scores for tracking
    uses::Dict{String, Int}        # Usage counts
    reaction_factor::Float64       # How fast weights adapt (0-1)
end

function init_operator_weights(operators::Vector{String}; reaction_factor=0.1)
    weights = Dict(op => 1.0 for op in operators)
    scores = Dict(op => 0.0 for op in operators)
    uses = Dict(op => 0 for op in operators)
    return OperatorWeights(operators, weights, scores, uses, reaction_factor)
end

function select_operator_roulette(op_weights::OperatorWeights)
    total_weight = sum(values(op_weights.weights))
    if total_weight <= 0.0
        return rand(op_weights.operators)
    end
    r = rand() * total_weight
    cumulative = 0.0
    for op in op_weights.operators
        cumulative += op_weights.weights[op]
        if r <= cumulative
            return op
        end
    end
    return op_weights.operators[end]
end

function update_operator_weights!(op_weights::OperatorWeights, operator::String, score::Float64)
    op_weights.uses[operator] += 1
    op_weights.scores[operator] += score
    
    # ALNS-style weight update: new_weight = old_weight * (1 - r) + score * r
    old_weight = op_weights.weights[operator]
    op_weights.weights[operator] = old_weight * (1 - op_weights.reaction_factor) + score * op_weights.reaction_factor
    
    # Ensure minimum weight
    op_weights.weights[operator] = max(0.1, op_weights.weights[operator])
end

function select_candidate_for_simple(candidates::Vector{Vector{Int}}, u_idx::Int)
    cand_list = candidates[u_idx]
    if isempty(cand_list)
        return nothing
    end
    return rand(cand_list)
end

# ==================== CORE OPERATORS ====================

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
 
# ==================== LNS OPERATORS ====================

function random_destroy(routes, num_remove, instance)
    all_customer_positions = []
    for (r_idx, route) in enumerate(routes)
        for pos in 2:length(route.seq)-1
            node_idx = route.seq[pos]
            node = instance["all_nodes"][node_idx]
            if isa(node, Customer)
                push!(all_customer_positions, (r_idx, pos, node_idx))
            end
        end
    end
    if isempty(all_customer_positions) || num_remove == 0
        return []
    end
    num_to_remove = min(num_remove, length(all_customer_positions))
    selected = sample(all_customer_positions, num_to_remove, replace=false)
    return [node_idx for (_, _, node_idx) in selected]
end

function worst_destroy(routes, num_remove, instance, dist)
    customer_costs = []
    for (r_idx, route) in enumerate(routes)
        for pos in 2:length(route.seq)-1
            node_idx = route.seq[pos]
            node = instance["all_nodes"][node_idx]
            if isa(node, Customer)
                prev_idx = route.seq[pos-1]
                next_idx = route.seq[pos+1]
                cost_before = dist[prev_idx, node_idx] + dist[node_idx, next_idx]
                cost_after = dist[prev_idx, next_idx]
                removal_saving = cost_before - cost_after
                push!(customer_costs, (removal_saving, r_idx, pos, node_idx))
            end
        end
    end
    if isempty(customer_costs) || num_remove == 0
        return []
    end
    sort!(customer_costs, by=x->x[1])
    num_to_remove = min(num_remove, length(customer_costs))
    return [node_idx for (_, _, _, node_idx) in customer_costs[1:num_to_remove]]
end

function related_destroy(routes, num_remove, instance, dist)
    all_customer_indices = []
    for route in routes
        for pos in 2:length(route.seq)-1
            node_idx = route.seq[pos]
            node = instance["all_nodes"][node_idx]
            if isa(node, Customer)
                push!(all_customer_indices, node_idx)
            end
        end
    end
    if isempty(all_customer_indices) || num_remove == 0
        return []
    end
    seed_idx = rand(all_customer_indices)
    removed = [seed_idx]
    remaining = setdiff(all_customer_indices, [seed_idx])
    while length(removed) < min(num_remove, length(all_customer_indices))
        if isempty(remaining)
            break
        end
        min_dist = Inf
        closest_idx = nothing
        for cand_idx in remaining
            for rem_idx in removed
                d = dist[rem_idx, cand_idx]
                if d < min_dist
                    min_dist = d
                    closest_idx = cand_idx
                end
            end
        end
        if closest_idx !== nothing
            push!(removed, closest_idx)
            setdiff!(remaining, [closest_idx])
        else
            break
        end
    end
    return removed
end

function shaw_destroy(routes, num_remove, instance, dist)
    all_customer_indices = []
    for route in routes
        for pos in 2:length(route.seq)-1
            node_idx = route.seq[pos]
            node = instance["all_nodes"][node_idx]
            if isa(node, Customer)
                push!(all_customer_indices, node_idx)
            end
        end
    end
    if isempty(all_customer_indices) || num_remove == 0
        return []
    end
    seed_idx = rand(all_customer_indices)
    removed = [seed_idx]
    remaining = setdiff(all_customer_indices, [seed_idx])
    seed_node = instance["all_nodes"][seed_idx]
    w_dist = 0.4; w_time = 0.3; w_demand = 0.3
    while length(removed) < min(num_remove, length(all_customer_indices))
        if isempty(remaining)
            break
        end
        min_relatedness = Inf
        best_idx = nothing
        for cand_idx in remaining
            cand_node = instance["all_nodes"][cand_idx]
            dist_similarity = dist[seed_idx, cand_idx] / 100.0
            time_diff = abs(seed_node.ready - cand_node.ready) + abs(seed_node.due - cand_node.due)
            time_similarity = time_diff / 1000.0
            demand_diff = sum(abs.(seed_node.demands .- cand_node.demands))
            demand_similarity = demand_diff / 50.0
            relatedness = w_dist * dist_similarity + w_time * time_similarity + w_demand * demand_similarity
            if relatedness < min_relatedness
                min_relatedness = relatedness
                best_idx = cand_idx
            end
        end
        if best_idx !== nothing
            push!(removed, best_idx)
            setdiff!(remaining, [best_idx])
        else
            break
        end
    end
    return removed
end

function remove_customers_from_routes!(routes, customer_indices_to_remove, instance, dist)
    nodes_to_remove = Set(customer_indices_to_remove)
    for (r_idx, route) in enumerate(routes)
        new_seq = [node_idx for node_idx in route.seq if !(node_idx in nodes_to_remove)]
        if length(new_seq) != length(route.seq)
            vehicle = instance["vehicles"][route.vehicle_id]
            feasible, new_route = evaluate_route(new_seq, instance, dist, vehicle)
            if feasible
                routes[r_idx] = new_route
            else
                start_depot_idx = instance["node_map"][vehicle.start_depot]
                end_depot_idx = instance["node_map"][vehicle.end_depot]
                feasible_empty, empty_route = evaluate_route([start_depot_idx, end_depot_idx], instance, dist, vehicle)
                if feasible_empty
                    routes[r_idx] = empty_route
                end
            end
        end
    end
end

function greedy_repair!(routes, customer_ids_to_insert, instance, dist)
    node_map = instance["node_map"]
    for cust_id in customer_ids_to_insert
        cust_idx = node_map[cust_id]
        best_insertion = nothing
        best_cost_increase = Inf
        for (r_idx, route) in enumerate(routes)
            vehicle = instance["vehicles"][route.vehicle_id]
            for pos in 2:length(route.seq)
                new_seq = vcat(route.seq[1:pos-1], [cust_idx], route.seq[pos:end])
                feasible, new_route = evaluate_route(new_seq, instance, dist, vehicle)
                if feasible
                    cost_increase = new_route.cost - route.cost
                    if cost_increase < best_cost_increase
                        best_cost_increase = cost_increase
                        best_insertion = (r_idx, pos, new_route)
                    end
                end
            end
        end
        if best_insertion !== nothing
            r_idx, pos, new_route = best_insertion
            routes[r_idx] = new_route
        else
            return false
        end
    end
    return true
end

function regret_repair!(routes, customer_ids_to_insert, instance, dist; k::Int=2)
    node_map = instance["node_map"]
    uninserted = Set(customer_ids_to_insert)
    while !isempty(uninserted)
        best_regret = -Inf
        best_customer = nothing
        best_insertion = nothing
        for cust_id in uninserted
            cust_idx = node_map[cust_id]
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
                return false
            end
            sort!(insertion_options, by=x->x[1])
            regret_value = if length(insertion_options) >= k
                insertion_options[k][1] - insertion_options[1][1]
            else
                insertion_options[1][1]
            end
            if regret_value > best_regret
                best_regret = regret_value
                best_customer = cust_id
                best_insertion = insertion_options[1]
            end
        end
        if best_insertion !== nothing && best_customer !== nothing
            cost_increase, r_idx, pos, new_route = best_insertion
            routes[r_idx] = new_route
            delete!(uninserted, best_customer)
        else
            return false
        end
    end
    return true
end

function lns_iteration(routes, instance, dist, destroy_weights, repair_weights; 
                       min_destroy_pct=0.10, max_destroy_pct=0.30)
    working_routes = deepcopy(routes)
    total_customers = 0
    for route in working_routes
        for pos in 2:length(route.seq)-1
            node_idx = route.seq[pos]
            if isa(instance["all_nodes"][node_idx], Customer)
                total_customers += 1
            end
        end
    end
    if total_customers == 0
        return working_routes, 0.0, "none", "none"
    end
    destroy_pct = min_destroy_pct + rand() * (max_destroy_pct - min_destroy_pct)
    num_to_remove = max(1, min(total_customers, Int(ceil(total_customers * destroy_pct))))
    destroy_op = select_operator_roulette(destroy_weights)
    removed_indices = if destroy_op == "random"
        random_destroy(working_routes, num_to_remove, instance)
    elseif destroy_op == "worst"
        worst_destroy(working_routes, num_to_remove, instance, dist)
    elseif destroy_op == "related"
        related_destroy(working_routes, num_to_remove, instance, dist)
    elseif destroy_op == "shaw"
        shaw_destroy(working_routes, num_to_remove, instance, dist)
    else
        random_destroy(working_routes, num_to_remove, instance)
    end
    if isempty(removed_indices)
        return working_routes, 0.0, destroy_op, "none"
    end
    removed_customer_ids = []
    for node_idx in removed_indices
        node = instance["all_nodes"][node_idx]
        if isa(node, Customer)
            push!(removed_customer_ids, node.id)
        end
    end
    remove_customers_from_routes!(working_routes, removed_indices, instance, dist)
    repair_op = select_operator_roulette(repair_weights)
    repaired = if repair_op == "greedy"
        greedy_repair!(working_routes, removed_customer_ids, instance, dist)
    elseif repair_op == "regret2"
        regret_repair!(working_routes, removed_customer_ids, instance, dist, k=2)
    elseif repair_op == "regret3"
        regret_repair!(working_routes, removed_customer_ids, instance, dist, k=3)
    else
        greedy_repair!(working_routes, removed_customer_ids, instance, dist)
    end
    if !repaired
        return routes, 0.0, destroy_op, repair_op
    end
    old_cost = solution_cost(routes, instance)
    new_cost = solution_cost(working_routes, instance)
    improvement = old_cost - new_cost
    return working_routes, improvement, destroy_op, repair_op
end

# ==================== LOCAL SEARCH ====================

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

# ==================== ADAPTIVE VNS WITH LNS ====================
 
const VEHICLE_REASSIGNMENT_FREQ = 50  # Perform vehicle reassignment every N iterations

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
        return nothing, scores, unserved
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

# ==================== VALIDATION & PLOTTING ====================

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

function display_solution_results(instance, best_sol, final_scores, elapsed)
    used_routes = filter(r -> length(r.seq) > 2, best_sol)
    num_used_routes = length(used_routes)
    
    # Calculate cost components
    routing_cost = 0.0
    for r in used_routes
        vehicle = instance["vehicles"][r.vehicle_id]
        vehicle_type = instance["vehicle_types"][vehicle.type_id]
        routing_cost += vehicle_type.fixed_cost + r.cost
    end
    depot_cost = calculate_depot_costs(best_sol, instance)
    final_cost = routing_cost + depot_cost

    println("\n=== FINAL SOLUTION SUMMARY ===")
    println("Elapsed Time: $(@sprintf("%.1f", elapsed)) seconds")
    println("Total Cost: $(@sprintf("%.2f", final_cost))")
    println("  ├─ Routing Cost (vehicles + travel): $(@sprintf("%.2f", routing_cost))")
    println("  └─ Depot Activation Cost: $(@sprintf("%.2f", depot_cost))")
    println("Number of Used Routes: $num_used_routes")
    if isa(final_scores, OperatorWeights)
        println("Operator Weights: ", Dict(k => round(v, digits=2) for (k,v) in final_scores.weights))
    else
        println("Operator Scores: ", Dict(k => round(v, digits=2) for (k,v) in final_scores))
    end
    
    # Display depot usage information
    println("\n--- Depot Usage ---")
    active_depots = Set{Int}()
    depot_vehicles = Dict{Int, Vector{Int}}()
    
    for r in used_routes
        vehicle = instance["vehicles"][r.vehicle_id]
        push!(active_depots, vehicle.start_depot)
        push!(active_depots, vehicle.end_depot)
        
        if !haskey(depot_vehicles, vehicle.start_depot)
            depot_vehicles[vehicle.start_depot] = Int[]
        end
        if !(vehicle.id in depot_vehicles[vehicle.start_depot])
            push!(depot_vehicles[vehicle.start_depot], vehicle.id)
        end
    end
    
    for depot_id in sort(collect(active_depots))
        depot = instance["depots"][depot_id]
        vehicles_using = get(depot_vehicles, depot_id, Int[])
        println("Depot $depot_id: Cost = €$(@sprintf("%.2f", depot.activation_cost)), Used by $(length(vehicles_using)) vehicle(s): $(join(vehicles_using, ", "))")
    end
    
    println("\n--- Route Details ---")

    for (i, r) in enumerate(used_routes)
        node_ids = join([instance["all_nodes"][node_idx].id for node_idx in r.seq], " → ")
        vehicle = instance["vehicles"][r.vehicle_id]
        vehicle_type = instance["vehicle_types"][vehicle.type_id]
        total_route_cost = vehicle_type.fixed_cost + r.cost
        println("Route $(i): period=$(r.period), vehicle=$(r.vehicle_id), total_cost=$(@sprintf("%.2f", total_route_cost))")
        println("  Sequence: $node_ids\n")
    end

    is_valid = validate_solution(instance, best_sol, build_distance_matrix(instance)[1])
    println("Solution Validity: $(is_valid ? "✅ VALID" : "❌ INVALID")")

    plot_solution(instance, best_sol, out_path="grocery_solution_heuristic.png")
    println("Plot saved as 'grocery_solution_heuristic.png'")
end

# ==================== MAIN ====================

function main()
    PATH = joinpath(@__DIR__, "..", "Grocery_vrp_structured", "data", "grocery_instance_ors_instancep1.txt")
    
    println("=== VRP Grocery Solver with Hybrid VNS+LNS and RL ===")
    println("Instance: ", basename(PATH))
    println("Time limit: $(TIME_LIMIT)s")
    
    instance = parse_grocery_file(PATH)
    dist, _ = build_distance_matrix(instance)
    candidates = build_candidate_lists(instance, dist, K_NEIGHBORS)
    
    println("Customers: $(length(instance["customers"]))")
    println("Vehicles: $(length(instance["vehicles"]))")
    println("\nStarting optimization...\n")
    
    t0 = time()
    best_sol, final_scores, unserved_customers = adaptive_vns(instance, dist, candidates, time_limit=TIME_LIMIT)
    elapsed = time() - t0
    
    println("\n=== Hybrid VNS+LNS with RL Finished ===")

    if best_sol === nothing
        println("No complete solution found. Unserved customers: $unserved_customers")
    else
        display_solution_results(instance, best_sol, final_scores, elapsed)
    end
end

# Run the solver
main()
