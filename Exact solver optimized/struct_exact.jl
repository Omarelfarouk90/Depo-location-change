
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
    fixed_cost::Float64  # Fixed cost to activate/use this depot
    capacity::Vector{Float64}  # Capacity per period for each product type [CAPACITY_A, CAPACITY_B]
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