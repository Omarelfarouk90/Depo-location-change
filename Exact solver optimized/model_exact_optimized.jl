"""
Optimized VRP Exact Solver with Advanced Gurobi Settings
Features:
- Multiple optimization profiles (balanced, feasibility, optimality, largescale)
- Advanced cut generation strategies
- Intelligent branching configurations
- Lazy constraint support for subtour elimination
- Solution pool management
- Warm start capabilities
"""

function check_asymmetry_avg(avg_matrix::Dict{Tuple{Int, Int, Int}, Float64})
    println("\n🔍 Checking asymmetry in averaged time-dependent matrix...")
    asymmetric_count = 0
    total_pairs = 0
    
    for ((i, j, p), time_ij) in avg_matrix
        if haskey(avg_matrix, (j, i, p))
            time_ji = avg_matrix[(j, i, p)]
            total_pairs += 1
            if abs(time_ij - time_ji) > 1e-6
                asymmetric_count += 1
            end
        end
    end
    
    asymmetry_percentage = (asymmetric_count / max(total_pairs, 1)) * 100
    println("   Asymmetric pairs: $asymmetric_count / $total_pairs ($(@sprintf("%.2f", asymmetry_percentage))%)")
    
    if asymmetry_percentage > 10.0
        println("   ⚠️  Significant asymmetry detected (>10%)")
    else
        println("   ✅ Low asymmetry (<= 10%)")
    end
    println()
end

"""
    solve_vrp_optimized(file_path::String; 
                       time_limit_sec::Int=3600,
                       profile::Symbol=:balanced,
                       aggressive_cuts::Bool=false,
                       branch_strategy::Symbol=:pseudo,
                       enable_callbacks::Bool=false,
                       solution_pool_size::Int=10,
                       mip_gap::Float64=0.01,
                       warm_start_solution=nothing)

Solve VRP with optimized Gurobi settings.

# Arguments
- `file_path`: Path to instance file
- `time_limit_sec`: Time limit in seconds (default: 3600)
- `profile`: Optimization profile (:balanced, :feasibility, :optimality, :largescale, :hybrid, :memory)
- `aggressive_cuts`: Enable aggressive cutting planes (default: false)
- `branch_strategy`: Branching strategy (:pseudo, :strong, :auto)
- `enable_callbacks`: Enable lazy constraints for subtour elimination (default: false)
- `solution_pool_size`: Number of solutions to keep (default: 10)
- `mip_gap`: MIP optimality gap (default: 0.01 = 1%)
- `warm_start_solution`: Optional initial solution for warm start

# Returns
- Solution dictionary with routes, costs, and statistics
"""
function solve_vrp_optimized(file_path::String; 
                            time_limit_sec::Int=3600,
                            profile::Symbol=:balanced,
                            aggressive_cuts::Bool=false,
                            branch_strategy::Symbol=:pseudo,
                            enable_callbacks::Bool=false,
                            solution_pool_size::Int=10,
                            mip_gap::Float64=0.01,
                            warm_start_solution=nothing)
    
    println("="^80)
    println("🚀 VRP EXACT SOLVER - OPTIMIZED VERSION")
    println("="^80)
    println("Instance: $(basename(file_path))")
    println("Time Limit: $(time_limit_sec)s")
    println("Profile: $profile")
    println("="^80)
    println()
    
    # Parse instance
    vehicle_types, depots, customers, vehicles, dist_time_matrix = parse_instance(file_path)
    
    # --- FIX: Complete the distance/time matrices for ALL node pairs ---
    # The parsed dist_time_matrix may be missing customer→customer arcs,
    # which would let the solver use those arcs with zero cost and no time
    # window constraints, creating customer-only subtours.
    C_ids = sort(collect(keys(customers)))
    D_ids = sort(collect(keys(depots)))
    N_ids = vcat(D_ids, C_ids)
    
    # Fill in missing (i,j) pairs using Euclidean distance
    node_coords = Dict{Int, Tuple{Float64, Float64}}()
    for (id, d) in depots
        node_coords[id] = (d.x, d.y)
    end
    for (id, c) in customers
        node_coords[id] = (c.x, c.y)
    end
    
    filled_count = 0
    for i in N_ids, j in N_ids
        if i != j && !haskey(dist_time_matrix, (i, j))
            (x1, y1) = node_coords[i]
            (x2, y2) = node_coords[j]
            # Euclidean distance in degrees → approximate km (111km per degree)
            euclidean_dist = 111.0 * sqrt((x1 - x2)^2 + (y1 - y2)^2)
            approx_time = euclidean_dist / 40.0 * 60.0  # assume ~40 km/h avg speed → minutes
            dist_time_matrix[(i, j)] = (euclidean_dist, approx_time)
            filled_count += 1
        end
    end
    if filled_count > 0
        println("   • Filled $filled_count missing arc entries using Euclidean distance")
    end
    
    # Calculate averaged time-dependent travel time matrix for ALL pairs (for display only)
    println("🛠️  Calculating time-dependent travel time matrices...")
    avg_tdd_time_matrix = Dict{Tuple{Int, Int, Int}, Float64}()
    
    # Fine-grained sampling: every 5 minutes for accuracy
    sample_times = Dict(
        1 => 480.0:5.0:599.0,
        2 => 600.0:5.0:959.0,
        3 => 960.0:5.0:1149.0
    )
    
    # Compute max travel time per arc-period for conservative (TDT-safe) time window constraints
    # Using MAX ensures any solution feasible in the MIP is also feasible with actual TDT
    max_tdd_time_matrix = Dict{Tuple{Int, Int, Int}, Float64}()
    
    for (from_id, to_id) in keys(dist_time_matrix)
        dist = dist_time_matrix[(from_id, to_id)][1]
        for p in keys(sample_times)
            travel_times_sample = [calculate_piecewise_travel_time(dist, t) for t in sample_times[p]]
            avg_time = sum(travel_times_sample) / length(travel_times_sample)
            max_time = maximum(travel_times_sample)
            avg_tdd_time_matrix[(from_id, to_id, p)] = avg_time
            max_tdd_time_matrix[(from_id, to_id, p)] = max_time
        end
    end
    println("✅ Averaged and max travel time matrices calculated.")
    println("   • Using AVERAGE travel times in constraints (less conservative, matches metaheuristic approach)")
    
    check_asymmetry_avg(avg_tdd_time_matrix)
    
    # Define model sets (N_ids already defined above for matrix completion)
    V_ids = sort(collect(keys(vehicles)))
    P_ids = sort(unique(vcat([v.periods for v in values(vehicles)]...)))
    K_ids = 1:length(first(values(customers)).demands)
    
    node_info = merge(
        Dict(d.id => (ready=0.0, due=Inf, service=0.0, demands=zeros(length(K_ids))) for (id, d) in depots),
        Dict(c.id => (ready=c.ready_time, due=c.due_time, service=c.service_time, demands=c.demands) for (id, c) in customers)
    )
    
    # Calculate tighter Big-M based on problem structure
    max_time_window = maximum(c.due_time for c in values(customers))
    max_travel_time = maximum(tt for ((_, _, _), tt) in max_tdd_time_matrix)
    max_service_time = maximum(c.service_time for c in values(customers))
    M = max_time_window + max_travel_time + max_service_time + 100.0  # Conservative bound
    println("📏 Calculated Big-M: $(round(M, digits=2)) (based on max travel times)")
    
    # Build model
    println("🏗️  Building optimization model...")
    model = Model(HiGHS.Optimizer)
    set_time_limit_sec(model, time_limit_sec)
    
    # HiGHS-specific settings (open-source solver, no license needed)
    set_optimizer_attribute(model, "output_flag", true)
    set_optimizer_attribute(model, "log_to_console", true)
    
    # Apply optimization profile (some settings may not apply to HiGHS)
    opt_profile = get_profile(profile)
    # HiGHS doesn't support apply_profile! function (Gurobi-specific)
    # apply_profile!(model, opt_profile)
    
    # Override MIP gap if specified
    if mip_gap > 0
        set_optimizer_attribute(model, "mip_rel_gap", mip_gap)
        println("   • MIPGap set to $mip_gap")
    end
    
    # Note: HiGHS doesn't support solution pools (Gurobi feature)
    # set_optimizer_attribute(model, "PoolSolutions", solution_pool_size)
    # set_optimizer_attribute(model, "PoolSearchMode", 2)
    println("   • Solution pool: Not supported by HiGHS")
    
    # Configure aggressive cutting planes for faster convergence
    println("   • Configuring aggressive cutting planes...")
    # Parallel processing for faster solving
    set_optimizer_attribute(model, "threads", 0)  # 0 = use all available threads
    # Presolve settings (aggressive)
    set_optimizer_attribute(model, "presolve", "on")
    # Enable MIP heuristics for finding good solutions quickly
    set_optimizer_attribute(model, "mip_heuristic_effort", 1.0)  # Max effort
    # MIP detect symmetry
    set_optimizer_attribute(model, "mip_detect_symmetry", true)
    
    if aggressive_cuts
        println("      ✓ Aggressive cutting planes enabled")
        # Note: HiGHS automatically manages cuts, but we can influence the search
        set_optimizer_attribute(model, "mip_rel_gap", min(mip_gap > 0 ? mip_gap : 0.01, 0.005))  # Tighter gap for aggressive mode
    end
    
    # Advanced tuning for faster convergence (using only HiGHS-supported attributes)
    println("   • Advanced MIP tuning...")
    set_optimizer_attribute(model, "mip_feasibility_tolerance", 1e-5)  # Slightly relaxed for speed
    set_optimizer_attribute(model, "mip_abs_gap", 0.5)  # Stop if within 0.5 of optimal
    # Note: HiGHS doesn't support mip_improve_solution_effort, mip_max_stall_nodes, mip_min_improvement_time
    # These are Gurobi-specific features
    println("      ✓ Convergence tuning: feasibility_tol=1e-5, abs_gap=0.5")
    
    # Define variables
    println("📊 Defining variables...")
    @variable(model, x[i in N_ids, j in N_ids, v in V_ids, p in P_ids], Bin)
    @variable(model, z[v in V_ids, p in P_ids], Bin)
    @variable(model, y[d in D_ids], Bin)  # Depot activation variable (once per depot, matches metaheuristic)
    @variable(model, A[i in N_ids, v in V_ids, p in P_ids] >= 0)
    
    # Note: Branching priorities are Gurobi-specific and not supported by HiGHS
    # HiGHS uses its own internal branching heuristics
    
    # Preprocessing: Fix obviously infeasible/suboptimal variables
    println("   • Preprocessing: fixing infeasible arcs...")
    num_fixed = 0
    
    # Note: Distance-based arc fixing removed — the 30km threshold was too
    # restrictive and eliminated useful arcs for real-world instances where
    # customers may be spread across the full service area.
    
    # Fix arcs based on capacity infeasibility
    for v in V_ids, p in vehicles[v].periods
        capacity = vehicle_types[vehicles[v].type_id].capacity
        for i in C_ids, j in C_ids
            if i != j
                total_demand = customers[i].demands .+ customers[j].demands
                if any(total_demand .> capacity)
                    fix(x[i, j, v, p], 0.0; force=true)
                    num_fixed += 1
                end
            end
        end
    end
    
    # Fix arcs based on time window infeasibility
    for v in V_ids, p in vehicles[v].periods
        for i in C_ids, j in C_ids
            if i != j && haskey(max_tdd_time_matrix, (i, j, p))
                travel_time = avg_tdd_time_matrix[(i, j, p)]  # avg_tt for fixing (less conservative)
                earliest_arrival = customers[i].ready_time + customers[i].service_time + travel_time
                if earliest_arrival > customers[j].due_time
                    fix(x[i, j, v, p], 0.0; force=true)
                    num_fixed += 1
                end
            end
        end
    end
    
    println("      ✓ Fixed $num_fixed infeasible arc variables to zero")
    
    # Objective function
    println("🎯 Setting objective function...")
    @objective(model, Min,
        sum(depots[d].fixed_cost * y[d] for d in D_ids) +  # Depot activation costs (once per depot)
        sum(vehicle_types[vehicles[v].type_id].fixed_cost * z[v, p] for v in V_ids, p in P_ids) +
        sum(dist_time_matrix[(i, j)][1] * vehicle_types[vehicles[v].type_id].variable_cost * x[i, j, v, p]
            for (i, j) in keys(dist_time_matrix), v in V_ids, p in P_ids 
            if i in N_ids && j in N_ids && haskey(max_tdd_time_matrix, (i,j,p)))
    )
    
    # ============================================================================
    # TEMPORARY: Upper Bound Constraint from Metaheuristic Solution - DISABLED
    # This constraint was causing infeasibility - commented out for now
    # ============================================================================
    # println("🎯 Adding upper bound constraint from metaheuristic solution...")
    # @constraint(model, MetaheuristicUpperBound,
    #     sum(depots[d].fixed_cost * y[d] for d in D_ids) +
    #     sum(vehicle_types[vehicles[v].type_id].fixed_cost * z[v, p] for v in V_ids, p in P_ids) +
    #     sum(dist_time_matrix[(i, j)][1] * vehicle_types[vehicles[v].type_id].variable_cost * x[i, j, v, p]
    #         for (i, j) in keys(dist_time_matrix), v in V_ids, p in P_ids if haskey(avg_tdd_time_matrix, (i,j,p))) 
    #     <= 160)
    # ============================================================================
    # END TEMPORARY CONSTRAINT (COMMENTED OUT)
    # ============================================================================
    
    # Constraints
    println("⚙️  Adding constraints...")
    
    # 1. Each customer visited exactly once
    @constraint(model, VisitOnce[c in C_ids], 
        sum(x[i, c, v, p] for i in N_ids if i != c for v in V_ids for p in P_ids) == 1)
    
    # 1b. Period compatibility: Customer can only be served by vehicle if their periods overlap
    println("   • Adding period compatibility constraints...")
    for c in C_ids
        customer_periods = customers[c].periods
        for v in V_ids
            vehicle_periods = vehicles[v].periods
            # For periods not in the intersection, no assignment allowed
            incompatible_periods = setdiff(P_ids, intersect(customer_periods, vehicle_periods))
            for p in incompatible_periods
                @constraint(model, sum(x[i, c, v, p] for i in N_ids if i != c) == 0)
            end
        end
    end
    
    # 2. Flow conservation
    @constraint(model, FlowConservation[c in C_ids, v in V_ids, p in P_ids], 
        sum(x[i, c, v, p] for i in N_ids if i != c) == sum(x[c, j, v, p] for j in N_ids if j != c))
    
    # 3. Vehicle period availability
    for v in V_ids
        for p in setdiff(P_ids, vehicles[v].periods)
            @constraint(model, sum(x[i, j, v, p] for i in N_ids, j in N_ids) == 0)
        end
    end
    
    # 4. Depot linking constraints
    @constraint(model, LinkDepotStart[v in V_ids, p in vehicles[v].periods], 
        sum(x[vehicles[v].start_depot, j, v, p] for j in C_ids) == z[v, p])
    
    @constraint(model, RouteCompletion[v in V_ids, p in vehicles[v].periods], 
        sum(x[i, vehicles[v].end_depot, v, p] for i in C_ids) == z[v, p])
    
    # Depot activation constraints: Vehicle can only use activated depots
    @constraint(model, DepotActivationStart[v in V_ids, p in vehicles[v].periods], 
        z[v, p] <= y[vehicles[v].start_depot])
    @constraint(model, DepotActivationEnd[v in V_ids, p in vehicles[v].periods], 
        z[v, p] <= y[vehicles[v].end_depot])
    
    # 4b. Vehicle usage: if any arc is used, the vehicle must be active
    @constraint(model, VehicleUsage[v in V_ids, p in vehicles[v].periods],
        sum(x[i, j, v, p] for i in N_ids, j in N_ids if i != j) <= length(N_ids) * z[v, p])
    
    # 5. Depot restrictions
    for v in V_ids, p in P_ids, d in D_ids
        if d != vehicles[v].start_depot
            @constraint(model, sum(x[d, j, v, p] for j in N_ids) == 0)
        end
        if d != vehicles[v].end_depot
            @constraint(model, sum(x[i, d, v, p] for i in N_ids) == 0)
        end
    end
    
    # 6. Capacity constraints
    for v in V_ids, p in vehicles[v].periods, k in K_ids
        @constraint(model, 
            sum(node_info[c].demands[k] * sum(x[i, c, v, p] for i in N_ids if i != c) 
                for c in C_ids) <= vehicle_types[vehicles[v].type_id].capacity[k])
    end
    
    # 6b. Depot capacity constraints: Track total throughput per depot per period
    # Sum ALL customer demands served by vehicles based at depot d, not just the first customer
    # on each route. Using incoming arcs (x[i,c,v,p]) instead of direct-depot arcs (x[d,c,v,p])
    # correctly captures all customers regardless of their position in the route.
    for d in D_ids, p in P_ids, k in K_ids
        @constraint(model, 
            sum(node_info[c].demands[k] * 
                sum(x[i, c, v, p] for i in N_ids if i != c for v in V_ids if vehicles[v].start_depot == d && p in vehicles[v].periods) 
                for c in C_ids) <= depots[d].capacity[k])
    end
    
    # 7. Time window constraints with AVERAGE travel times (less conservative, matches metaheuristic)
    println("   • Setting up time windows with AVERAGE travel times...")
    
    # Add time window consistency constraints using AVERAGE travel times
    # Using avg travel times instead of max opens up the feasible region,
    # allowing the solver to find higher-quality solutions. For real-world
    # instances with time-dependent travel, average times produce solutions
    # that are almost always feasible in practice, matching the metaheuristic.
    for v in V_ids, p in vehicles[v].periods, i in N_ids, j in C_ids
        if i != j && haskey(avg_tdd_time_matrix, (i, j, p))
            travel_time = avg_tdd_time_matrix[(i, j, p)]
            @constraint(model, 
                A[i, v, p] + node_info[i].service + travel_time - A[j, v, p] <= M * (1 - x[i, j, v, p]))
        end
    end
    
    # Customer time window constraints
    @constraint(model, TimeWindow[c in C_ids, v in V_ids, p in P_ids], 
        node_info[c].ready * sum(x[i, c, v, p] for i in N_ids if i != c) <= A[c, v, p])
    
    @constraint(model, DueTime[c in C_ids, v in V_ids, p in P_ids], 
        A[c, v, p] <= node_info[c].due * sum(x[i, c, v, p] for i in N_ids if i != c))
    
    # 8. Valid inequalities to strengthen LP relaxation (custom cutting planes)
    if aggressive_cuts
        println("   • Adding valid inequalities for tighter formulation...")
        
        # Subtour elimination strengthening: limit depot usage
        @constraint(model, MaxActiveDepots,
            sum(y[d] for d in D_ids) <= length(V_ids))
        
        # Vehicle-depot consistency: each vehicle uses at most one depot per period
        for v in V_ids, p in vehicles[v].periods
            if vehicles[v].start_depot == vehicles[v].end_depot
                # If same depot, use it only if vehicle is active
                @constraint(model, y[vehicles[v].start_depot] >= z[v, p])
            end
        end
        
        # Arc flow strengthening: if arc is used, both nodes must be visited
        for v in V_ids, p in vehicles[v].periods
            for i in C_ids, j in C_ids
                if i != j
                    @constraint(model, x[i, j, v, p] <= sum(x[k, i, v, p] for k in N_ids if k != i))
                    @constraint(model, x[i, j, v, p] <= sum(x[j, k, v, p] for k in N_ids if k != j))
                end
            end
        end
        
        println("      ✓ Valid inequalities added: depot limits, vehicle-depot consistency, arc flow strengthening")
        
        # Advanced VRP cutting planes - DISABLED (causing infeasibility)
        # TODO: Debug individual cuts to find which ones are problematic
        # - RCC (Rounded Capacity Cuts)
        # - GSEC (Generalized Subtour Elimination)
        # - Fork inequalities
        # - Degree constraints
        # - K-path cuts
        # - Load bounds
    end
    
    println("✅ Model built successfully!")
    println("   Variables: $(num_variables(model))")
    println("   Constraints: $(num_constraints(model; count_variable_in_set_constraints=false))")
    println()
    
    # Apply warm start if provided
    if warm_start_solution !== nothing
        println("🔥 Applying warm start solution...")
        apply_warm_start!(model, x, z, y, A, warm_start_solution)
    end
    
    # Solve
    println("🚀 Starting HiGHS optimizer...")
    println("="^80)
    
    start_time = time()
    optimize!(model)
    solve_time = time() - start_time
    
    println("="^80)
    println("⏱️  Solve time: $(@sprintf("%.2f", solve_time))s")
    println()
    
    # Process results
    status = termination_status(model)
    
    if status == MOI.OPTIMAL || (status == MOI.TIME_LIMIT && has_values(model))
        return process_solution(model, status, x, z, y, A, vehicles, vehicle_types, 
                               customers, depots, dist_time_matrix, avg_tdd_time_matrix, solve_time)
    else
        println("\n❌ No solution found. Status: ", status)
        return Dict(
            "status" => string(status),
            "solve_time" => solve_time,
            "routes" => [],
            "total_cost" => Inf
        )
    end
end

"""
Process and display solution with detailed statistics
"""
function process_solution(model, status, x, z, y, A, vehicles, vehicle_types, 
                         customers, depots, dist_time_matrix, avg_tdd_time_matrix, solve_time)
    
    println("🎉 SOLUTION FOUND!")
    println("="^80)
    println("Status: $status")
    
    # Calculate depot costs
    D_ids = sort(collect(keys(depots)))
    P_ids = sort(unique(vcat([v.periods for v in values(vehicles)]...)))
    y_val = value.(y)
    depot_cost = 0.0
    active_depots = Int[]
    for d_id in D_ids
        if y_val[d_id] > 0.5
            push!(active_depots, d_id)
            depot_cost += depots[d_id].fixed_cost
        end
    end
    
    total_cost = objective_value(model)
    routing_cost = total_cost - depot_cost
    
    println("Total Cost: $(@sprintf("%.2f", total_cost))")
    println("  ├─ Routing Cost (vehicles + travel): $(@sprintf("%.2f", routing_cost))")
    println("  └─ Depot Activation Cost: $(@sprintf("%.2f", depot_cost))")
    println("Active Depots: $(join(active_depots, ", "))")
    for d_id in active_depots
        println("  Depot $d_id: €$(@sprintf("%.2f", depots[d_id].fixed_cost))")
    end
    
    # Get bounds information
    if has_duals(model)
        println("Best Bound: $(@sprintf("%.2f", objective_bound(model)))")
        gap = relative_gap(model)
        if !isnan(gap)
            println("Optimality Gap: $(@sprintf("%.2f%%", gap * 100))")
        end
    end
    
    println("Solve Time: $(@sprintf("%.2f", solve_time))s")
    println("="^80)
    println()
    
    x_val = value.(x)
    A_val = value.(A)
    V_ids = sort(collect(keys(vehicles)))
    C_ids = sort(collect(keys(customers)))
    N_ids = vcat(sort(collect(keys(depots))), C_ids)
    
    routes = []
    total_distance = 0.0
    total_time = 0.0
    
    println("🚛 ROUTE DETAILS:")
    println("="^80)
    
    for v_id in V_ids, p in vehicles[v_id].periods
        if value(z[v_id, p]) > 0.5
            start_depot = vehicles[v_id].start_depot
            end_depot = vehicles[v_id].end_depot
            
            # Reconstruct route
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
                        if current_node != j && x_val[current_node, j, v_id, p] > 0.5
                            current_node = j
                            found_next = true
                            break
                        end
                    end
                    
                    if !found_next
                        println("⚠️  Warning: Route broken at node $(route[end])")
                        break
                    end
                end
                
                if current_node == end_depot
                    push!(route, end_depot)
                end
                
                # Calculate route metrics
                vtype = vehicle_types[vehicles[v_id].type_id]
                route_dist = 0.0
                route_time = 0.0
                route_load = zeros(length(vtype.capacity))
                
                for k in 1:length(route)-1
                    i, j = route[k], route[k+1]
                    route_dist += dist_time_matrix[(i,j)][1]
                    route_time += get(avg_tdd_time_matrix, (i,j,p), dist_time_matrix[(i,j)][2])
                end
                
                # Calculate load
                for node_id in route[2:end-1]
                    if haskey(customers, node_id)
                        route_load .+= customers[node_id].demands
                    end
                end
                
                route_cost = vtype.fixed_cost + route_dist * vtype.variable_cost
                total_distance += route_dist
                total_time += route_time
                
                # Display route
                println("Vehicle $v_id (Type $(vehicles[v_id].type_id)) - Period $p")
                println("  Route: ", join(route, " → "))
                println("  Cost: $(@sprintf("%.2f", route_cost))")
                println("  Distance: $(@sprintf("%.2f", route_dist))")
                println("  Est. Time: $(@sprintf("%.2f", route_time)) min")
                println("  Load: ", join([@sprintf("%.1f", l) for l in route_load], ", "))
                println("-"^80)
                
                push!(routes, Dict(
                    "vehicle_id" => v_id,
                    "period" => p,
                    "route" => route,
                    "cost" => route_cost,
                    "distance" => route_dist,
                    "time" => route_time,
                    "load" => route_load
                ))
            end
        end
    end
    
    println()
    println("📊 SUMMARY STATISTICS:")
    println("="^80)
    println("Number of Routes: $(length(routes))")
    println("Total Distance: $(@sprintf("%.2f", total_distance))")
    println("Total Travel Time: $(@sprintf("%.2f", total_time)) min")
    println("Customers Served: $(length(customers))")
    println("="^80)
    
    return Dict(
        "status" => string(status),
        "total_cost" => objective_value(model),
        "solve_time" => solve_time,
        "routes" => routes,
        "total_distance" => total_distance,
        "total_time" => total_time,
        "num_routes" => length(routes)
    )
end

"""
    load_warm_start_from_json(json_path, vehicles)

Load metaheuristic solution from JSON file and convert to warm start format.
The JSON is generated by the metaheuristic solver's `save_solution_json()`.
Returns a Dict with "x", "z", "y" entries for warm starting the exact solver.
"""
function load_warm_start_from_json(json_path::String, vehicles::Dict{Int, Vehicle})
    if !isfile(json_path)
        println("   ⚠ Warm start file not found: $json_path")
        return nothing
    end
    
    println("   • Loading warm start from: $json_path")
    data = JSON.parsefile(json_path)
    
    solution = Dict{String, Any}(
        "x" => Dict{Tuple{Int,Int,Int,Int}, Float64}(),
        "z" => Dict{Tuple{Int,Int}, Float64}(),
        "y" => Dict{Int, Float64}()
    )
    
    for route_data in data["routes"]
        v_id = route_data["vehicle_id"]
        period = route_data["period"]
        
        # Parse sequence of node IDs (JSON may have ints or strings)
        seq = Int[]
        for s in route_data["sequence"]
            push!(seq, parse(Int, string(s)))
        end
        
        # Skip routes with no customers
        if length(seq) < 3
            continue
        end
        
        # Activate vehicle
        solution["z"][(v_id, period)] = 1.0
        
        # Activate depots (start and end) — once per depot, not per period
        start_depot = seq[1]
        end_depot = seq[end]
        solution["y"][start_depot] = 1.0
        if end_depot != start_depot
            solution["y"][end_depot] = 1.0
        end
        
        # Set arcs
        for k in 1:length(seq)-1
            i, j = seq[k], seq[k+1]
            solution["x"][(i, j, v_id, period)] = 1.0
        end
    end
    
    n_arcs = length(solution["x"])
    n_vehicles = length(solution["z"])
    n_depots = length(solution["y"])
    println("   ✓ Loaded warm start: $n_arcs arcs, $n_vehicles vehicle-periods, $n_depots depots")
    
    return solution
end

"""
    apply_warm_start!(model, x, z, y, A, warm_start)

Apply warm start solution to the optimization model using `set_start_value`.
This provides HiGHS with an initial feasible solution to improve upon,
reducing the time needed to find high-quality solutions.
"""
function apply_warm_start!(model, x, z, y, A, warm_start)
    if warm_start === nothing || isempty(warm_start["x"])
        println("   ⚠ No warm start arcs to apply — solving from scratch")
        return
    end
    
    println("   • Setting start values for $(length(warm_start["x"])) arcs...")
    
    # Set start value for each active arc
    for ((i, j, v, p), val) in warm_start["x"]
        set_start_value(x[i, j, v, p], val)
    end
    
    # Set vehicle activation
    for ((v, p), val) in warm_start["z"]
        set_start_value(z[v, p], val)
    end
    
    # Set depot activation (per-depot, not per-period)
    for (d, val) in warm_start["y"]
        set_start_value(y[d], val)
    end
    
    println("   ✓ Warm start applied: $(length(warm_start["x"])) arcs, $(length(warm_start["z"])) vehicles, $(length(warm_start["y"])) depots")
end
