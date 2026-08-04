using JuMP
using Gurobi

# --- Time-Dependent Model Configuration (Based on Ichoua et al., 2003) ---
# This section is identical to the heuristic solver for consistency.
const TIME_PERIODS = Dict(
    1 => (480.0, 600.0),  # Morning Rush (8:00 - 10:00)
    2 => (600.0, 960.0),  # Mid-day (10:00 - 16:00)
    3 => (960.0, 1140.0) # Evening Rush (16:00 - 19:00)
)

# const TIME_PERIODS = Dict(
#     1 => (480.0, 1140.0),  # Morning Rush (8:00 - 10:00)
#     2 => (1140.0,2140.0),  # Mid-day (10:00 - 16:00)
#     3 => (2140.0,3140.0) # Evening Rush (16:00 - 19:00)
# )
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


# --- 1. Data Structures ---
struct VehicleType
    id::Int
    capacity::Vector{Float64}
    fixed_cost::Float64
    variable_cost::Float64
end

struct Depot
    id::Int
    x::Float64
    y::Float64
end

struct Customer
    id::Int
    x::Float64
    y::Float64
    ready_time::Float64
    due_time::Float64
    service_time::Float64
    periods::Vector{Int}
    demands::Vector{Float64}
end

struct Vehicle
    id::Int
    type_id::Int
    start_depot::Int
    end_depot::Int
    periods::Vector{Int}
end


# --- 2. File Parsing Function ---
function parse_instance(file_path::String)
    vehicle_types = Dict{Int, VehicleType}()
    depots = Dict{Int, Depot}()
    customers = Dict{Int, Customer}()
    vehicles = Dict{Int, Vehicle}()
    dist_time_matrix = Dict{Tuple{Int, Int}, Tuple{Float64, Float64}}()

    open(file_path, "r") do f
        current_section = ""
        for line in eachline(f)
            s = strip(line)
            if isempty(s) || startswith(uppercase(s), "PROBLEM_TITLE")
                continue
            elseif startswith(uppercase(s), "VEHICLES_TYPES")
                current_section = "VEHICLES_TYPES"
            elseif startswith(uppercase(s), "DEPOTS")
                current_section = "DEPOTS"
            elseif startswith(uppercase(s), "VEHICLE_CONFIG")
                current_section = "VEHICLE_CONFIG"
            elseif startswith(uppercase(s), "CUSTOMERS")
                current_section = "CUSTOMERS"
            elseif startswith(uppercase(s), "DISTANCE_MATRIX")
                current_section = "DISTANCE_MATRIX"
            elseif startswith(uppercase(s), "PRODUCTS")
                current_section = "PRODUCTS"
            else
                parts = split(s)
                if isempty(parts) || startswith(parts[1], "ID") || startswith(parts[1], "VEHICLE_ID") || startswith(parts[1], "FROM_ID") || startswith(parts[1], "CUST_ID")
                    continue
                end

                if current_section == "VEHICLES_TYPES"
                    type_id = parse(Int, parts[1])
                    capacities = [parse(Float64, parts[3]), parse(Float64, parts[4])]
                    fixed_cost = parse(Float64, parts[5])
                    variable_cost = parse(Float64, parts[6])
                    vehicle_types[type_id] = VehicleType(type_id, capacities, fixed_cost, variable_cost)
                elseif current_section == "DEPOTS"
                    depot_id = parse(Int, parts[1])
                    depots[depot_id] = Depot(depot_id, parse(Float64, parts[2]), parse(Float64, parts[3]))
                elseif current_section == "VEHICLE_CONFIG"
                    v_id = parse(Int, parts[1])
                    periods = [parse(Int, p) for p in split(parts[5], ',')]
                    vehicles[v_id] = Vehicle(v_id, parse(Int, parts[2]), parse(Int, parts[3]), parse(Int, parts[4]), periods)
                elseif current_section == "CUSTOMERS"
                    c_id = parse(Int, parts[1])
                    periods = [parse(Int, p) for p in split(parts[7], ',')]
                    customers[c_id] = Customer(c_id, parse(Float64, parts[2]), parse(Float64, parts[3]), parse(Float64, parts[4]), parse(Float64, parts[5]), parse(Float64, parts[6]), periods, [])
                elseif current_section == "DISTANCE_MATRIX"
                    from_id, to_id = parse(Int, parts[1]), parse(Int, parts[2])
                    dist = parse(Float64, parts[3])
                    time = parse(Float64, parts[4])
                    dist_time_matrix[(from_id, to_id)] = (dist, time)
                elseif current_section == "PRODUCTS"
                    c_id = parse(Int, parts[1])
                    demands = [parse(Float64, parts[2]), parse(Float64, parts[3])]
                    cust = customers[c_id]
                    customers[c_id] = Customer(cust.id, cust.x, cust.y, cust.ready_time, cust.due_time, cust.service_time, cust.periods, demands)
                end
            end
        end
    end
    return vehicle_types, depots, customers, vehicles, dist_time_matrix
end

# --- 🔎 Check Asymmetry in Base Distance/Time Matrix ---
function check_asymmetry(dist_time_matrix::Dict{Tuple{Int,Int},Tuple{Float64,Float64}})
    println("\n🔎 Checking for asymmetric distances/times (base matrix)...")
    asymmetric_pairs = []

    for (i, j) in keys(dist_time_matrix)
        if i != j && haskey(dist_time_matrix, (j, i))
            dist_ij, time_ij = dist_time_matrix[(i, j)]
            dist_ji, time_ji = dist_time_matrix[(j, i)]
            if abs(dist_ij - dist_ji) > 1e-6 || abs(time_ij - time_ji) > 1e-6
                push!(asymmetric_pairs, (i, j, dist_ij, dist_ji, time_ij, time_ji))
            end
        end
    end

    if isempty(asymmetric_pairs)
        println("✅ No asymmetry detected — all (i,j) pairs are symmetric.")
    else
        println("⚠️ Detected asymmetric arcs (showing up to 10 examples):")
        for (idx, (i, j, dij, dji, tij, tji)) in enumerate(asymmetric_pairs[1:min(10, length(asymmetric_pairs))])
            println("  • Arc ($i→$j): dist=$dij, time=$tij | reverse ($j→$i): dist=$dji, time=$tji")
        end
        println("Total asymmetric pairs found: ", length(asymmetric_pairs))
    end
end


# --- 🔎 Check Asymmetry in Averaged Time-Dependent Matrix ---
function check_asymmetry_avg(avg_tdd_time_matrix::Dict{Tuple{Int,Int,Int},Float64})
    println("\n🔎 Checking for asymmetric averaged travel times (time-dependent matrix)...")
    asymmetric_pairs = []

    for (i, j, p) in keys(avg_tdd_time_matrix)
        if i != j && haskey(avg_tdd_time_matrix, (j, i, p))
            t_ij = avg_tdd_time_matrix[(i, j, p)]
            t_ji = avg_tdd_time_matrix[(j, i, p)]
            if abs(t_ij - t_ji) > 1e-6
                push!(asymmetric_pairs, (i, j, p, t_ij, t_ji))
            end
        end
    end

    if isempty(asymmetric_pairs)
        println("✅ No asymmetry detected — all averaged travel times are symmetric across directions.")
    else
        println("⚠️ Detected asymmetric averaged arcs (showing up to 10 examples):")
        for (idx, (i, j, p, t_ij, t_ji)) in enumerate(asymmetric_pairs[1:min(10, length(asymmetric_pairs))])
            println("  • Period $p: ($i→$j) = $t_ij, ($j→$i) = $t_ji")
        end
        println("Total asymmetric period-arcs found: ", length(asymmetric_pairs))
    end
end

# --- Time-Dependent Travel Time Calculation (NEW) ---
# These functions are identical to the heuristic solver for consistency.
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




function solve_vrp_from_file(file_path::String; time_limit_sec=20)
    vehicle_types, depots, customers, vehicles, dist_time_matrix = parse_instance(file_path)
    # 🔍 Step 1: Check base asymmetry before processing
    check_asymmetry(dist_time_matrix)

    println("🛠️  Calculating averaged time-dependent travel time matrix...")
    avg_tdd_time_matrix = Dict{Tuple{Int, Int, Int}, Float64}()

    # (same averaging code you already have...)
    sample_times = Dict(
        1 => 480.0:30.0:599.0,
        2 => 600.0:60.0:959.0,
        3 => 960.0:60.0:1149.0
    )
    for (from_id, to_id) in keys(dist_time_matrix)
        dist = dist_time_matrix[(from_id, to_id)][1]
        for p in keys(sample_times)
            travel_times_sample = [calculate_piecewise_travel_time(dist, t) for t in sample_times[p]]
            avg_time = sum(travel_times_sample) / length(travel_times_sample)
            avg_tdd_time_matrix[(from_id, to_id, p)] = avg_time
        end
    end
    println("✅ Averaged matrix calculated.")

    # 🔍 Step 2: Check asymmetry in averaged matrix
    check_asymmetry_avg(avg_tdd_time_matrix)
    # --- MODIFICATION: Create an averaged, time-dependent travel time matrix ---
    # For a static MIP model, we cannot have travel time be a function of a variable (arrival time).
    # Instead, we pre-calculate an *average* travel time for each arc and period using the
    # sophisticated piecewise function. This provides a high-quality, static estimate.
    println("🛠️  Calculating averaged time-dependent travel time matrix...")
    avg_tdd_time_matrix = Dict{Tuple{Int, Int, Int}, Float64}() # (from, to, period) -> time

    # Define sample departure times within each period to average over
    sample_times = Dict(
        1 => 480.0:30.0:599.0,
        2 => 600.0:60.0:959.0,
        3 => 960.0:60.0:1149.0
    )

    for (from_id, to_id) in keys(dist_time_matrix)
        dist = dist_time_matrix[(from_id, to_id)][1]
        for p in keys(sample_times)
            travel_times_sample = [calculate_piecewise_travel_time(dist, t) for t in sample_times[p]]
            avg_time = sum(travel_times_sample) / length(travel_times_sample)
            avg_tdd_time_matrix[(from_id, to_id, p)] = avg_time
        end
    end
    println("✅ Averaged matrix calculated.")

    # --- Define model sets ---
    C_ids = sort(collect(keys(customers)))
    D_ids = sort(collect(keys(depots)))
    N_ids = vcat(D_ids, C_ids)
    V_ids = sort(collect(keys(vehicles)))
    P_ids = sort(unique(vcat([v.periods for v in values(vehicles)]...)))
    K_ids = 1:length(first(values(customers)).demands)

    node_info = merge(
        Dict(d.id => (ready=0.0, due=Inf, service=0.0, demands=zeros(length(K_ids))) for (id, d) in depots),
        Dict(c.id => (ready=c.ready_time, due=c.due_time, service=c.service_time, demands=c.demands) for (id, c) in customers)
    )

    M = 1e6

    # --- Build model ---
    model = Model(Gurobi.Optimizer)
    set_time_limit_sec(model, time_limit_sec)
    # Add these lines to control branching/exploration:
    set_optimizer_attribute(model, "NodeLimit", 9000000)      # Limit to 1000 nodes
    #set_optimizer_attribute(model, "MIPFocus", 1)          # Focus on finding feasible solutions
    #set_optimizer_attribute(model, "VarBranch", 2)         # Strong branching
    #set_optimizer_attribute(model, "Cuts", 3)              # Aggressive cut generation

    @variable(model, x[i in N_ids, j in N_ids, v in V_ids, p in P_ids], Bin)
    @variable(model, z[v in V_ids, p in P_ids], Bin)
    @variable(model, A[i in N_ids, v in V_ids, p in P_ids] >= 0)

    @objective(model, Min,
        sum(vehicle_types[vehicles[v].type_id].fixed_cost * z[v, p] for v in V_ids, p in P_ids) +
        sum(dist_time_matrix[(i, j)][1] * vehicle_types[vehicles[v].type_id].variable_cost * x[i, j, v, p]
            for (i, j) in keys(dist_time_matrix), v in V_ids, p in P_ids if haskey(avg_tdd_time_matrix, (i,j,p)))
    )

    @constraint(model, VisitOnce[c in C_ids], sum(x[i, c, v, p] for i in N_ids if i != c for v in V_ids for p in P_ids) == 1)
    @constraint(model, FlowConservation[c in C_ids, v in V_ids, p in P_ids], sum(x[i, c, v, p] for i in N_ids if i != c) == sum(x[c, j, v, p] for j in N_ids if j != c))

    for v in V_ids
        for p in setdiff(P_ids, vehicles[v].periods)
            @constraint(model, sum(x[i, j, v, p] for i in N_ids, j in N_ids) == 0)
        end
    end

    @constraint(model, LinkDepotStart[v in V_ids, p in vehicles[v].periods], sum(x[vehicles[v].start_depot, j, v, p] for j in C_ids) == z[v, p])
    @constraint(model, RouteCompletion[v in V_ids, p in vehicles[v].periods], sum(x[i, vehicles[v].end_depot, v, p] for i in C_ids) == z[v, p])

    for v in V_ids, p in P_ids, d in D_ids
        if d != vehicles[v].start_depot
            @constraint(model, sum(x[d, j, v, p] for j in N_ids) == 0)
        end
        if d != vehicles[v].end_depot
            @constraint(model, sum(x[i, d, v, p] for i in N_ids) == 0)
        end
    end

    for v in V_ids, p in vehicles[v].periods, k in K_ids
        @constraint(model, sum(node_info[c].demands[k] * sum(x[i, c, v, p] for i in N_ids if i != c) for c in C_ids) <= vehicle_types[vehicles[v].type_id].capacity[k])
    end

    # --- MODIFICATION: Use the new averaged time-dependent matrix in time constraints ---
    for v in V_ids, p in vehicles[v].periods, i in N_ids, j in C_ids
        if i != j && haskey(avg_tdd_time_matrix, (i, j, p))
            travel_time = avg_tdd_time_matrix[(i, j, p)]
            @constraint(model, A[i, v, p] + node_info[i].service + travel_time - A[j, v, p] <= M * (1 - x[i, j, v, p]))
        end
    end

    @constraint(model, TimeWindow[c in C_ids, v in V_ids, p in P_ids], node_info[c].ready * sum(x[i, c, v, p] for i in N_ids if i != c) <= A[c, v, p])
    @constraint(model, DueTime[c in C_ids, v in V_ids, p in P_ids], A[c, v, p] <= node_info[c].due * sum(x[i, c, v, p] for i in N_ids if i != c))

    # --- Solve and Print Results ---
    println("✅ Model built successfully. Starting Gurobi optimizer...")
    optimize!(model)

    # status = termination_status(model)
    # if status == MOI.OPTIMAL || (status == MOI.TIME_LIMIT && has_values(model))
    #     println("\n🎉 Solution found (status = $(status))")
    #     println("------------------------------------------")
    #     println("Total Cost: ", round(objective_value(model), digits=2))
    #     println("------------------------------------------\n")
        
    #     # Result printing logic...
    # else
    #     println("\n❌ No solution found. Status: ", status)
    # end
    status = termination_status(model)
    if status == MOI.OPTIMAL || (status == MOI.TIME_LIMIT && has_values(model))
        println("\n🎉 Solution found (status = $(status))")
        println("------------------------------------------")
        println("Total Cost: ", round(objective_value(model), digits=2))
        println("------------------------------------------\n")
        
        # --- NEW: Route reconstruction and printing logic ---
        x_val = value.(x)
        A_val = value.(A)

        println("🚛 Reconstructed Routes:")
        println("------------------------------------------")

        for v_id in V_ids, p in vehicles[v_id].periods
            # Check if this vehicle is used in this period
            if value(z[v_id, p]) > 0.5
                start_depot = vehicles[v_id].start_depot
                end_depot = vehicles[v_id].end_depot
                
                # Find the first customer visited from the start depot
                next_node = -1
                for j in C_ids
                    if x_val[start_depot, j, v_id, p] > 0.5
                        next_node = j
                        break
                    end
                end

                if next_node != -1
                    route = [start_depot]
                    current_node = next_node
                    
                    while current_node != end_depot
                        push!(route, current_node)
                        found_next = false
                        for j in N_ids
                            if current_node !=j && x_val[current_node, j, v_id, p] > 0.5
                                current_node = j
                                found_next = true
                                break
                            end
                        end
                        # Safety break for incomplete routes
                        if !found_next
                            println("⚠️ Warning: Route for Vehicle $v_id in Period $p is broken at node $(route[end]).")
                            break
                        end
                    end
                    # Add the end depot if the route completed successfully
                    if current_node == end_depot
                        push!(route, end_depot)
                    end

                    # Calculate route-specific cost and time
                    vtype = vehicle_types[vehicles[v_id].type_id]
                    route_dist_cost = 0.0
                    route_time = 0.0
                    for k in 1:length(route)-1
                        i = route[k]
                        j = route[k+1]
                        route_dist_cost += dist_time_matrix[(i,j)][1] * vtype.variable_cost
                        route_time += get(avg_tdd_time_matrix, (i,j,p), dist_time_matrix[(i,j)][2])
                    end
                    total_route_cost = vtype.fixed_cost + route_dist_cost

                    println("🚛 Vehicle ", v_id, " (Type: ", vehicles[v_id].type_id, ") in Period ", p)
                    println("   → Route: ", join(route, " -> "))
                    println("   → Route Cost: ", round(total_route_cost, digits=2))
                    println("   → Est. Travel Time: ", round(route_time, digits=2))
                    println("------------------------------------------")
                end
            end
        end
    else
        println("\n❌ No solution found. Status: ", status)
    end
end

# --- Run the solver ---
solve_vrp_from_file("grocery_instance_ors_instancep32.txt")
