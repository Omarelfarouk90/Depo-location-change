"""
Exact Solver with Optimized Gurobi Settings
Imports the optimized exact solver library and runs it with advanced configurations
"""

using JuMP, Gurobi, Printf

# Include the optimized exact solver library
include(joinpath(@__DIR__, "..", "Exact solver optimized", "struct_exact.jl"))
include(joinpath(@__DIR__, "..", "Exact solver optimized", "parsing_exact.jl"))
include(joinpath(@__DIR__, "..", "Exact solver optimized", "timetravel_exact.jl"))
include(joinpath(@__DIR__, "..", "Exact solver optimized", "config_exact_optimized.jl"))
include(joinpath(@__DIR__, "..", "Exact solver optimized", "model_exact_optimized.jl"))

"""
Main execution: Solve VRP instance with optimized settings
"""
function main()
    println("\n" * repeat("=", 100))
    println(repeat(" ", 30) * "🚀 VRP EXACT SOLVER - OPTIMIZED 🚀")
    println(repeat("=", 100))
    println()

    # Configure instance and parameters
    instance_path = joinpath(@__DIR__, "data", "actual_instance15.txt")

    # Check if file exists
    if !isfile(instance_path)
        println("❌ Instance file not found: $instance_path")
        println("📁 Available instances:")
        data_dir = joinpath(@__DIR__, "data")
        if isdir(data_dir)
            for file in readdir(data_dir)
                if endswith(file, ".txt")
                    println("   • $file")
                end
            end
        else
            println("   ⚠️  Data directory not found: $data_dir")
        end
        return
    end

    # Determine instance size and select appropriate profile
    println("📊 Analyzing instance...")
    vehicle_types, depots, customers, vehicles, dist_time_matrix = parse_instance(instance_path)
    num_customers = length(customers)
    println("   Customers: $num_customers")
    println("   Vehicles: $(length(vehicles))")
    println("   Depots: $(length(depots))")
    println()

    # Auto-select profile based on instance size
    profile = if num_customers <= 15
        println("🎯 Selected profile: OPTIMALITY (small instance)")
        :optimality
    elseif num_customers <= 30
        println("🎯 Selected profile: BALANCED (medium instance)")
        :balanced
    elseif num_customers <= 50
        println("🎯 Selected profile: LARGESCALE (large instance)")
        :largescale
    else
        println("🎯 Selected profile: HYBRID (very large instance)")
        :hybrid
    end

    # Set time limit and gap based on instance size
    time_limit, mip_gap = if num_customers <= 15
        (600, 0.01)    # 10 min, 1% gap for small
    elseif num_customers <= 30
        (100000, 0.02)   # 30 min, 2% gap for medium
    elseif num_customers <= 50
        (200000, 0.20)  # 4 hours, 20% gap for large (feasibility focus)
    else
        (216000, 0.30)  # 6 hours, 30% gap for very large
    end

    println("⏱️  Time limit: $(time_limit)s ($(@sprintf("%.1f", time_limit/60)) min)")
    println("🎯 MIP Gap tolerance: $(@sprintf("%.1f%%", mip_gap*100))")

    # Special message for large instances
    if num_customers >= 40
        println("\n⚠️  LARGE INSTANCE DETECTED ($(num_customers) customers)")
        println("   🎯 Strategy: FEASIBILITY-FIRST approach")
        println("   • Time limit: $(@sprintf("%.1f", time_limit/3600)) hours (extended for large instances)")
        println("   • MIP gap: $(@sprintf("%.0f%%", mip_gap*100)) (relaxed to find ANY feasible solution)")
        println("   • Using FEASIBILITY profile with aggressive heuristics")
        println("   • Goal: Find feasible solution, then improve within time limit")
        println("   • Reference: Metaheuristic found 259.31 in 44s\n")

        # Override profile for large instances to prioritize feasibility
        if num_customers >= 40
            profile = :feasibility
            println("   ℹ️  Profile overridden to FEASIBILITY for better chance of finding solution")
        end
    end
    println()

    # Solve with optimized settings
    # For large instances, use more aggressive feasibility settings
    solution = solve_vrp_optimized(
        instance_path,
        time_limit_sec=time_limit,
        profile=profile,
        aggressive_cuts=(num_customers >= 40),  # Very aggressive for large instances
        branch_strategy=(num_customers >= 40 ? :auto : :pseudo),  # Let Gurobi decide for large
        enable_callbacks=false,
        solution_pool_size=(num_customers <= 30 ? 10 : 20),  # MORE solutions for large to increase chances
        mip_gap=mip_gap
    )

    println("\n" * repeat("=", 100))
    println("✅ OPTIMIZATION COMPLETE!")
    println(repeat("=", 100))

    if haskey(solution, "total_cost") && solution["total_cost"] != Inf
        println("\n📊 FINAL RESULTS:")
        println("   Total Cost: $(@sprintf("%.2f", solution["total_cost"]))")
        println("   Number of Routes: $(solution["num_routes"])")
        println("   Total Distance: $(@sprintf("%.2f", solution["total_distance"]))")
        println("   Total Time: $(@sprintf("%.2f", solution["total_time"])) min")
        println("   Solve Time: $(@sprintf("%.2f", solution["solve_time"]))s")
        println("   Status: $(solution["status"])")
    else
        println("\n❌ No solution found or time limit exceeded")
    end

    println("\n" * repeat("=", 100))

    return solution
end



# Run if executed directly
if abspath(PROGRAM_FILE) == @__FILE__
    solution = main()
end

main()
