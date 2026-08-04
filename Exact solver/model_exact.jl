function solve_vrp_from_file(file_path::String; time_limit_sec)
    vehicle_types, depots, customers, vehicles, dist_time_matrix = parse_instance(file_path)
    # 🔍 Step 1: Check base asymmetry before processing
    #check_asymmetry(dist_time_matrix)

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
    model = Model(HiGHS.Optimizer)
    set_time_limit_sec(model, time_limit_sec)
    # HiGHS settings (open-source solver, no license needed)
    set_optimizer_attribute(model, "output_flag", true)
    set_optimizer_attribute(model, "log_to_console", true)
    # Note: HiGHS doesn't support NodeLimit, MIPFocus, VarBranch, Cuts parameters (Gurobi-specific)

    @variable(model, x[i in N_ids, j in N_ids, v in V_ids, p in P_ids], Bin)
    @variable(model, z[v in V_ids, p in P_ids], Bin)
    @variable(model, y[d in D_ids], Bin)  # Depot activation variable (once per depot)
    @variable(model, A[i in N_ids, v in V_ids, p in P_ids] >= 0)

    @objective(model, Min,
        sum(depots[d].fixed_cost * y[d] for d in D_ids) +  # Depot activation costs (once per depot)
        sum(vehicle_types[vehicles[v].type_id].fixed_cost * z[v, p] for v in V_ids, p in P_ids) +
        sum(dist_time_matrix[(i, j)][1] * vehicle_types[vehicles[v].type_id].variable_cost * x[i, j, v, p]
            for (i, j) in keys(dist_time_matrix), v in V_ids, p in P_ids if haskey(avg_tdd_time_matrix, (i,j,p)))
    )

    @constraint(model, VisitOnce[c in C_ids], sum(x[i, c, v, p] for i in N_ids if i != c for v in V_ids for p in P_ids) == 1)
    
    # Period compatibility: Customer can only be served by vehicle if their periods overlap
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
    
    @constraint(model, FlowConservation[c in C_ids, v in V_ids, p in P_ids], sum(x[i, c, v, p] for i in N_ids if i != c) == sum(x[c, j, v, p] for j in N_ids if j != c))

    for v in V_ids
        for p in setdiff(P_ids, vehicles[v].periods)
            @constraint(model, sum(x[i, j, v, p] for i in N_ids, j in N_ids) == 0)
        end
    end

    @constraint(model, LinkDepotStart[v in V_ids, p in vehicles[v].periods], sum(x[vehicles[v].start_depot, j, v, p] for j in C_ids) == z[v, p])
    @constraint(model, RouteCompletion[v in V_ids, p in vehicles[v].periods], sum(x[i, vehicles[v].end_depot, v, p] for i in C_ids) == z[v, p])

    # Depot activation constraints: Vehicle can only use activated depots
    @constraint(model, DepotActivationStart[v in V_ids, p in vehicles[v].periods], z[v, p] <= y[vehicles[v].start_depot])
    @constraint(model, DepotActivationEnd[v in V_ids, p in vehicles[v].periods], z[v, p] <= y[vehicles[v].end_depot])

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

    # Depot capacity constraints: Track total throughput per depot per period
    # Sum ALL customer demands served by vehicles based at depot d, not just the first customer
    # on each route. Using incoming arcs (x[i,c,v,p]) instead of direct-depot arcs (x[d,c,v,p])
    # correctly captures all customers regardless of their position in the route.
    for d in D_ids, p in P_ids, k in K_ids
        @constraint(model, 
            sum(node_info[c].demands[k] * 
                sum(x[i, c, v, p] for i in N_ids if i != c for v in V_ids if vehicles[v].start_depot == d && p in vehicles[v].periods) 
                for c in C_ids) <= depots[d].capacity[k])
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
    println("✅ Model built successfully. Starting HiGHS optimizer...")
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
        
        # Calculate depot costs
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
        
        println("Total Cost: ", round(total_cost, digits=2))
        println("  ├─ Routing Cost (vehicles + travel): ", round(routing_cost, digits=2))
        println("  └─ Depot Activation Cost: ", round(depot_cost, digits=2))
        println("------------------------------------------")
        println("Active Depots: ", join(active_depots, ", "))
        for d_id in active_depots
            println("  Depot $d_id: €$(round(depots[d_id].fixed_cost, digits=2))")
        end
        println("------------------------------------------")
        
        # Display depot capacity usage
        println("📦 Depot Capacity Usage:")
        x_val_preview = value.(x)
        for d_id in active_depots
            depot = depots[d_id]
            for p in P_ids
                # Calculate total load handled by this depot in this period
                # (vehicles that start from this depot)
                depot_loads = zeros(length(K_ids))
                for v_id in V_ids
                    if vehicles[v_id].start_depot == d_id && p in vehicles[v_id].periods
                        for c in C_ids
                            if x_val_preview[d_id, c, v_id, p] > 0.5
                                for k in K_ids
                                    # Count customer demand served by this vehicle
                                    depot_loads[k] += node_info[c].demands[k]
                                end
                            end
                        end
                    end
                end
                
                # Only print if depot is actually used in this period
                if any(depot_loads .> 1e-9)
                    println("  Depot $d_id, Period $p:")
                    for k in K_ids
                        product_name = k == 1 ? "Product_A" : "Product_B"
                        usage_pct = depot.capacity[k] < Inf ? round(depot_loads[k] / depot.capacity[k] * 100, digits=1) : 0.0
                        capacity_str = depot.capacity[k] < Inf ? "$(round(depot.capacity[k], digits=1))" : "∞"
                        println("    $product_name: $(round(depot_loads[k], digits=1))/$capacity_str units ($usage_pct%)")
                    end
                end
            end
        end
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