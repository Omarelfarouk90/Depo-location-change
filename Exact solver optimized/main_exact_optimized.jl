"""
Main launcher for optimized exact VRP solver
Demonstrates different optimization profiles for various instance sizes
"""

using JuMP, Gurobi, Printf

# Include required modules
include("struct_exact.jl")
include("parsing_exact.jl")
include("timetravel_exact.jl")
include("config_exact_optimized.jl")
include("model_exact_optimized.jl")

"""
Main function to solve VRP instance with specified profile
"""
function solve_vrp_from_file(instance_path::String; 
                            time_limit::Int=3600,
                            profile::Symbol=:balanced,
                            aggressive_cuts::Bool=false,
                            enable_callbacks::Bool=false,
                            mip_gap::Float64=0.01)
    
    println("\n" * "="^100)
    println(" "*20 * "🚀 VRP EXACT SOLVER - OPTIMIZED VERSION 🚀")
    println("="^100)
    println()
    
    if !isfile(instance_path)
        error("❌ Instance file not found: $instance_path")
    end
    
    solution = solve_vrp_optimized(
        instance_path,
        time_limit_sec=time_limit,
        profile=profile,
        aggressive_cuts=aggressive_cuts,
        enable_callbacks=enable_callbacks,
        mip_gap=mip_gap
    )
    
    return solution
end

# ============================================================================
# EXAMPLE USAGE FOR DIFFERENT INSTANCE SIZES
# ============================================================================

# Small instance (10-20 customers) - Use OPTIMALITY profile
# Seeks proven optimal solution with tight gap
function solve_small_instance()
    instance_path = "../data/grocery_instance_ors2.txt"
    println("\n🔹 SMALL INSTANCE - OPTIMALITY PROFILE")
    println("   Target: Proven optimal solution")
    println("   Time limit: 600s (10 min)")
    
    solution = solve_vrp_from_file(
        instance_path,
        time_limit=600,
        profile=:optimality,
        mip_gap=0.001  # 0.1% gap
    )
    
    return solution
end

# Medium instance (20-40 customers) - Use BALANCED profile
# Balances solution quality and solve time
function solve_medium_instance()
    instance_path = "../data/grocery_instance_ors3.txt"
    println("\n🔹 MEDIUM INSTANCE - BALANCED PROFILE")
    println("   Target: High-quality solution in reasonable time")
    println("   Time limit: 1800s (30 min)")
    
    solution = solve_vrp_from_file(
        instance_path,
        time_limit=1800,
        profile=:balanced,
        mip_gap=0.01  # 1% gap
    )
    
    return solution
end

# Large instance (40-60 customers) - Use LARGESCALE profile
# Emphasizes feasibility and heuristics
function solve_large_instance()
    instance_path = "../data/grocery_instance_ors4.txt"
    println("\n🔹 LARGE INSTANCE - LARGESCALE PROFILE")
    println("   Target: Feasible solution quickly, then improve")
    println("   Time limit: 3600s (60 min)")
    
    solution = solve_vrp_from_file(
        instance_path,
        time_limit=3600,
        profile=:largescale,
        aggressive_cuts=true,
        mip_gap=0.03  # 3% gap acceptable for large instances
    )
    
    return solution
end

# Very large instance (60+ customers) - Use HYBRID profile with callbacks
# Uses lazy constraints and aggressive search
function solve_very_large_instance()
    instance_path = "../data/grocery_instance_50ors1.txt"
    println("\n🔹 VERY LARGE INSTANCE - HYBRID PROFILE + CALLBACKS")
    println("   Target: Best solution within time limit")
    println("   Time limit: 7200s (2 hours)")
    
    solution = solve_vrp_from_file(
        instance_path,
        time_limit=7200,
        profile=:hybrid,
        aggressive_cuts=true,
        enable_callbacks=true,
        mip_gap=0.05  # 5% gap acceptable
    )
    
    return solution
end

# Quick feasibility check - Use FEASIBILITY profile
# Find any valid solution quickly
function solve_quick_feasibility()
    instance_path = "../data/grocery_instance_ors.txt"
    println("\n🔹 QUICK FEASIBILITY CHECK")
    println("   Target: Any feasible solution ASAP")
    println("   Time limit: 300s (5 min)")
    
    solution = solve_vrp_from_file(
        instance_path,
        time_limit=300,
        profile=:feasibility,
        mip_gap=0.10  # 10% gap acceptable for quick check
    )
    
    return solution
end

# ============================================================================
# PROFILE COMPARISON BENCHMARK
# ============================================================================

"""
Compare different profiles on the same instance
"""
function benchmark_profiles(instance_path::String, time_limit::Int=600)
    println("\n" * "="^100)
    println("📊 PROFILE COMPARISON BENCHMARK")
    println("="^100)
    println("Instance: $(basename(instance_path))")
    println("Time limit per profile: $(time_limit)s")
    println()
    
    profiles = [:feasibility, :balanced, :optimality, :largescale]
    results = Dict()
    
    for profile in profiles
        println("\n" * "-"^100)
        println("Testing profile: $profile")
        println("-"^100)
        
        try
            solution = solve_vrp_from_file(
                instance_path,
                time_limit=time_limit,
                profile=profile,
                mip_gap=0.01
            )
            
            results[profile] = solution
        catch e
            println("❌ Error with profile $profile: $e")
            results[profile] = nothing
        end
    end
    
    # Display comparison
    println("\n" * "="^100)
    println("📊 BENCHMARK SUMMARY")
    println("="^100)
    println(@sprintf("%-15s %12s %12s %12s %10s", "Profile", "Cost", "Routes", "Time (s)", "Status"))
    println("-"^100)
    
    for profile in profiles
        if results[profile] !== nothing
            sol = results[profile]
            println(@sprintf("%-15s %12.2f %12d %12.2f %10s", 
                    string(profile),
                    sol["total_cost"],
                    sol["num_routes"],
                    sol["solve_time"],
                    sol["status"]))
        else
            println(@sprintf("%-15s %12s %12s %12s %10s", 
                    string(profile), "FAILED", "-", "-", "ERROR"))
        end
    end
    println("="^100)
    
    return results
end

# ============================================================================
# MAIN EXECUTION
# ============================================================================

if abspath(PROGRAM_FILE) == @__FILE__
    # Default: solve medium instance with balanced profile
    instance_path = "../data/grocery_instance_ors3.txt"
    
    println("\n🚀 Default execution: Medium instance with BALANCED profile")
    println("="^80)
    
    solution = solve_vrp_from_file(
        instance_path,
        time_limit=1800,  # 30 minutes
        profile=:balanced,
        mip_gap=0.01
    )
    
    println("\n✅ Solve complete!")
    println("="^80)
    
    # Uncomment to run benchmarks:
    # results = benchmark_profiles("../data/grocery_instance_ors2.txt", 600)
    
    # Uncomment to solve specific instance size:
    # solve_small_instance()
    # solve_medium_instance()
    # solve_large_instance()
    # solve_very_large_instance()
end
