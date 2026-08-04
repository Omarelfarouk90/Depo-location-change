# --- Advanced Gurobi Configuration for Large-Scale VRP ---
# Optimized settings for branch-and-cut with enhanced performance

# Time-Dependent Model Configuration (Based on Ichoua et al., 2003)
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

# --- Gurobi Optimization Profiles ---
# Different configurations for various problem sizes and objectives

struct GurobiProfile
    name::String
    params::Dict{String, Any}
    description::String
end

# Profile 1: Balanced - Good for medium-sized instances (10-50 customers)
const BALANCED_PROFILE = GurobiProfile(
    "Balanced",
    Dict(
        "MIPFocus" => 0,           # Balance between bound and feasibility
        "Cuts" => 2,               # Moderate cut generation
        "VarBranch" => 0,          # Automatic variable branching
        "MIPGap" => 0.75,          # 75% optimality gap
        "Presolve" => 2,           # Aggressive presolve
        "Heuristics" => 0.05,      # 5% time on heuristics
        "NodeMethod" => 1,         # Dual simplex at nodes
        "BranchDir" => 0,          # Automatic branch direction
    ),
    "Balanced approach for medium instances"
)

# Profile 2: Feasibility Focus - Prioritize finding feasible solutions quickly
const FEASIBILITY_PROFILE = GurobiProfile(
    "Feasibility",
    Dict(
        "MIPFocus" => 1,           # Focus on feasibility
        "Cuts" => 2,               # Moderate cuts for better feasibility
        "VarBranch" => 0,          # Automatic branching
        "MIPGap" => 0.75,          # 15% gap acceptable for finding solutions
        "Presolve" => 2,           # Aggressive presolve
        "Heuristics" => 0.30,      # 30% time on heuristics - VERY AGGRESSIVE
        "RINS" => 50,              # Run RINS frequently (every 50 nodes)
        "SubMIPNodes" => 1000,     # More nodes in sub-MIP heuristics
        "NoRelHeurTime" => 300,    # Time for NoRel heuristic
        "Threads" => 0,            # Use all threads
    ),
    "Quick feasible solution finding for large instances"
)

# Profile 3: Optimality Focus - Best bounds for smaller instances
const OPTIMALITY_PROFILE = GurobiProfile(
    "Optimality",
    Dict(
        "MIPFocus" => 2,           # Focus on proving optimality
        "Cuts" => 3,               # Aggressive cuts
        "VarBranch" => 3,          # Pseudo cost branching
        "MIPGap" => 0.001,         # 0.1% optimality gap
        "Presolve" => 2,           # Aggressive presolve
        "Heuristics" => 0.02,      # Less time on heuristics
        "NodeMethod" => 2,         # Barrier at root, dual simplex at nodes
        "BranchDir" => 1,          # Branch up first
        "CutPasses" => 10,         # Multiple cut passes
    ),
    "Tight bounds for small-medium instances"
)

# Profile 4: Large-Scale - For 50+ customers
const LARGESCALE_PROFILE = GurobiProfile(
    "LargeScale",
    Dict(
        "MIPFocus" => 1,           # Focus on feasibility
        "Cuts" => 2,               # Moderate cuts
        "VarBranch" => 0,          # Automatic branching
        "MIPGap" => 0.75,          # 75% gap for large instances
        "Presolve" => 2,           # Aggressive presolve
        "Heuristics" => 0.10,      # 10% time on heuristics
        "Threads" => 0,            # Use all available threads
        "NodefileStart" => 0.5,    # Write to disk sooner (GB)
        "SolutionLimit" => 10,     # Stop after 10 solutions
        "ImproveStartTime" => 300, # Start improvement after 5 min
        "ImproveStartGap" => 0.20, # Improve solutions within 20% gap
    ),
    "Aggressive settings for large-scale problems"
)

# Profile 5: Hybrid - Adaptive approach with callbacks
const HYBRID_PROFILE = GurobiProfile(
    "Hybrid",
    Dict(
        "MIPFocus" => 0,           # Balanced
        "Cuts" => -1,              # Auto cuts
        "VarBranch" => -1,         # Auto branching
        "MIPGap" => 0.75,          # 75% gap
        "Presolve" => -1,          # Auto presolve
        "Heuristics" => 0.05,      # 5% time on heuristics
        "LazyConstraints" => 1,    # Enable lazy constraints
        "PreCrush" => 1,           # Crush presolve for lazy constraints
    ),
    "Adaptive approach with lazy constraint support"
)

# Profile 6: Memory-Efficient - For memory-constrained environments
const MEMORY_EFFICIENT_PROFILE = GurobiProfile(
    "MemoryEfficient",
    Dict(
        "MIPFocus" => 1,           # Focus on feasibility
        "Cuts" => 0,               # Disable cuts (memory intensive)
        "VarBranch" => 0,          # Simple branching
        "MIPGap" => 0.75,          # 75% gap acceptable
        "Presolve" => 1,           # Conservative presolve
        "Heuristics" => 0.01,      # Minimal heuristics
        "Threads" => 1,            # Single thread to save memory
        "NodefileStart" => 0.1,    # Write to disk early
        "NodeMethod" => 0,         # Primal simplex (less memory)
    ),
    "Memory-conscious settings for resource-constrained systems"
)

# Mapping for easy selection
const OPTIMIZATION_PROFILES = Dict(
    :balanced => BALANCED_PROFILE,
    :feasibility => FEASIBILITY_PROFILE,
    :optimality => OPTIMALITY_PROFILE,
    :largescale => LARGESCALE_PROFILE,
    :hybrid => HYBRID_PROFILE,
    :memory => MEMORY_EFFICIENT_PROFILE
)

"""
    get_profile(profile_name::Symbol)

Get optimization profile by name. Available profiles:
- :balanced - Good general-purpose settings
- :feasibility - Quick feasible solution finding
- :optimality - Best for proving optimality
- :largescale - For 50+ customers
- :hybrid - Adaptive with callback support
- :memory - Memory-efficient settings
"""
function get_profile(profile_name::Symbol)
    if haskey(OPTIMIZATION_PROFILES, profile_name)
        return OPTIMIZATION_PROFILES[profile_name]
    else
        @warn "Unknown profile: $profile_name. Using :balanced profile."
        return BALANCED_PROFILE
    end
end

"""
    apply_profile!(model::Model, profile::GurobiProfile)

Apply optimization profile parameters to Gurobi model.
"""
function apply_profile!(model::Model, profile::GurobiProfile)
    println("📊 Applying Gurobi Profile: $(profile.name)")
    println("   Description: $(profile.description)")
    println("   Parameters:")
    
    for (param, value) in profile.params
        set_optimizer_attribute(model, param, value)
        println("   • $param = $value")
    end
    println()
end

"""
    configure_cuts!(model::Model; aggressive::Bool=false)

Configure specific cut types for enhanced performance.
Set aggressive=true for more aggressive cutting planes.
"""
function configure_cuts!(model::Model; aggressive::Bool=false)
    if aggressive
        println("🔪 Configuring Aggressive Cuts...")
        set_optimizer_attribute(model, "CutPasses", 20)
        set_optimizer_attribute(model, "GomoryPasses", 10)
        set_optimizer_attribute(model, "CoverCuts", 2)
        set_optimizer_attribute(model, "FlowCoverCuts", 2)
        set_optimizer_attribute(model, "FlowPathCuts", 2)
        set_optimizer_attribute(model, "MIRCuts", 2)
        set_optimizer_attribute(model, "NetworkCuts", 2)
        set_optimizer_attribute(model, "CliqueCuts", 2)
    else
        println("🔪 Configuring Moderate Cuts...")
        set_optimizer_attribute(model, "CutPasses", 10)
        set_optimizer_attribute(model, "GomoryPasses", 5)
        set_optimizer_attribute(model, "CoverCuts", 1)
        set_optimizer_attribute(model, "FlowCoverCuts", 1)
        set_optimizer_attribute(model, "MIRCuts", 1)
    end
    println()
end

"""
    configure_branching!(model::Model; strategy::Symbol=:pseudo)

Configure branching strategy.
Strategies: :pseudo (pseudo-cost), :strong (strong branching), :auto
"""
function configure_branching!(model::Model; strategy::Symbol=:pseudo)
    branch_map = Dict(
        :pseudo => 3,
        :strong => 2,
        :auto => -1
    )
    
    if haskey(branch_map, strategy)
        println("🌳 Configuring Branching Strategy: $strategy")
        set_optimizer_attribute(model, "VarBranch", branch_map[strategy])
        println()
    else
        @warn "Unknown branching strategy: $strategy"
    end
end
