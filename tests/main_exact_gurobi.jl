"""
Exact Solver with Gurobi Optimizer
Imports the optimized exact solver library and runs it with advanced Gurobi configurations
"""

using JuMP, Gurobi, Printf

# Include the optimized exact solver library
include(joinpath(@__DIR__, "..", "Exact solver optimized", "struct_exact.jl"))
include(joinpath(@__DIR__, "..", "Exact solver optimized", "parsing_exact.jl"))
include(joinpath(@__DIR__, "..", "Exact solver optimized", "timetravel_exact.jl"))
include(joinpath(@__DIR__, "..", "Exact solver optimized", "config_exact_optimized.jl"))
include(joinpath(@__DIR__, "..", "Exact solver optimized", "model_exact_gurobi.jl"))

"""
Main execution: Solve VRP instance with Gurobi optimizer
"""
function main()
    println("\n" * repeat("=", 100))
    println(repeat(" ", 30) * "🚀 VRP EXACT SOLVER - GUROBI 🚀")
    println(repeat("=", 100))
    println()

    # Configure instance and parameters
    # Use @__DIR__ to make path relative to script location, not current working directory
    instance_path = joinpath(@__DIR__, "data", "actual_instance21.txt")
    data_dir = joinpath(@__DIR__, "data")

    # Check if file exists
    if !isfile(instance_path)
        println("❌ Instance file not found: $instance_path")
        println("📁 Available instances:")
        for file in readdir(data_dir)
            if endswith(file, ".txt")
                println("   • $file")
            end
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
    # Disable expensive features for large instances (callbacks, aggressive cuts)
    use_callbacks = num_customers <= 30
    use_aggressive_cuts = num_customers <= 30

    profile = if num_customers <= 15
        println("🎯 Selected profile: OPTIMALITY (small instance)")
        :optimality
    elseif num_customers <= 30
        println("🎯 Selected profile: BALANCED (medium instance)")
        :balanced
    elseif num_customers <= 50
        println("🎯 Selected profile: FEASIBILITY (large instance)")
        :feasibility
    else
        println("🎯 Selected profile: HYBRID (very large instance)")
        :hybrid
    end

    # Set time limit based on instance size
    time_limit = if num_customers <= 15
        600   # 10 minutes for small
    elseif num_customers <= 30
        1800  # 30 minutes for medium
    elseif num_customers <= 50
        3600  # 1 hour for large
    else
        7200  # 2 hours for very large
    end

    println("⏱️  Time limit: $(time_limit)s ($(@sprintf("%.1f", time_limit/60)) min)")
    println()

    # Solve with Gurobi optimized settings
    solution = solve_vrp_gurobi(
        instance_path,
        time_limit_sec=time_limit,
        profile=profile,
        aggressive_cuts=use_aggressive_cuts,  # Aggressive cuts for small/medium; disabled for large
        branch_strategy=:pseudo,
        enable_callbacks=use_callbacks,   # TDT feasibility lazy constraints (disabled for large)
        solution_pool_size=10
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
