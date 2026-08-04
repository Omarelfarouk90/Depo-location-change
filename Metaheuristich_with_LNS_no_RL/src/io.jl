# Input/Output functions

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
