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

# --- RL Bandit for Candidate Selection ---
mutable struct NeighborBandit
    scores::Vector{Vector{Float64}}
    counts::Vector{Vector{Int}}
    epsilon::Float64
    alpha::Float64
end

# --- RL Bandit for LNS Operator Selection ---
mutable struct OperatorBandit
    operators::Vector{String}
    scores::Dict{String, Float64}
    counts::Dict{String, Int}
    epsilon::Float64
    alpha::Float64
end