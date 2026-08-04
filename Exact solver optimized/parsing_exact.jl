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
                    fixed_cost = parse(Float64, parts[7])  # Read depot activation cost
                    # Parse depot capacity (with backward compatibility)
                    capacity = length(parts) >= 9 ? [parse(Float64, parts[8]), parse(Float64, parts[9])] : [Inf, Inf]
                    depots[depot_id] = Depot(depot_id, parse(Float64, parts[2]), parse(Float64, parts[3]), fixed_cost, capacity)
                elseif current_section == "VEHICLE_CONFIG"
                    v_id = parse(Int, parts[1])
                    periods = [parse(Int, p) for p in split(parts[5], ',')]
                    vehicles[v_id] = Vehicle(v_id, parse(Int, parts[2]), parse(Int, parts[3]), parse(Int, parts[4]), periods)
                elseif current_section == "CUSTOMERS"
                    c_id = parse(Int, parts[1])
                    periods = [parse(Int, p) for p in split(parts[7], ',')]
                    # Parse product demands if present in the same line (new format)
                    if length(parts) > 7
                        demands = [parse(Float64, parts[8]), parse(Float64, parts[9])]
                        customers[c_id] = Customer(c_id, parse(Float64, parts[2]), parse(Float64, parts[3]), parse(Float64, parts[4]), parse(Float64, parts[5]), parse(Float64, parts[6]), periods, demands)
                    else
                        customers[c_id] = Customer(c_id, parse(Float64, parts[2]), parse(Float64, parts[3]), parse(Float64, parts[4]), parse(Float64, parts[5]), parse(Float64, parts[6]), periods, [])
                    end
                elseif current_section == "DISTANCE_MATRIX"
                    from_id, to_id = parse(Int, parts[1]), parse(Int, parts[2])
                    dist = parse(Float64, parts[3])
                    time = parse(Float64, parts[4])
                    dist_time_matrix[(from_id, to_id)] = (dist, time)
                elseif current_section == "PRODUCTS"
                    # Support old format with separate PRODUCTS section
                    c_id = parse(Int, parts[1])
                    demands = [parse(Float64, parts[2]), parse(Float64, parts[3])]
                    if haskey(customers, c_id)
                        cust = customers[c_id]
                        customers[c_id] = Customer(cust.id, cust.x, cust.y, cust.ready_time, cust.due_time, cust.service_time, cust.periods, demands)
                    end
                end
            end
        end
    end
    return vehicle_types, depots, customers, vehicles, dist_time_matrix
end