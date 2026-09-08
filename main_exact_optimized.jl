"""
Exact Solver with Optimized Settings
Imports the optimized exact solver library and runs it with advanced configurations
"""

using JuMP, HiGHS, Printf, JSON  # Using HiGHS instead of Gurobi (open-source, no license needed)

# Include the optimized exact solver library
include(joinpath(@__DIR__, "Exact solver optimized", "struct_exact.jl"))
include(joinpath(@__DIR__, "Exact solver optimized", "parsing_exact.jl"))
include(joinpath(@__DIR__, "Exact solver optimized", "timetravel_exact.jl"))
include(joinpath(@__DIR__, "Exact solver optimized", "config_exact_optimized.jl"))
include(joinpath(@__DIR__, "Exact solver optimized", "model_exact_optimized.jl"))

"""
Main execution: Solve VRP instance with optimized settings
"""
function main()
    println("\n" * repeat("=", 100))
    println(repeat(" ", 30) * "🚀 VRP EXACT SOLVER - OPTIMIZED 🚀")
    println(repeat("=", 100))
    println()

    # Configure instance and parameters
    # Use @__DIR__ to make path relative to script location, not current working directory
    instance_path = joinpath(@__DIR__, "data", "actual_instance16.txt")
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

    # Set time limit based on instance size
    time_limit = if num_customers <= 15
        600    # 10 minutes for small
    elseif num_customers <= 30
        1800   # 30 minutes for medium
    elseif num_customers <= 50
        3600   # 1 hour for large
    else
        7200   # 2 hours for very large
    end

    println("⏱️  Time limit: $(time_limit)s ($(@sprintf("%.1f", time_limit/60)) min)")
    println()

    # Load warm start from metaheuristic solution if available
    warm_start_path = joinpath(@__DIR__, "artifacts", "solution_output.json")
    warm_start = if isfile(warm_start_path)
        println("📂 Metaheuristic solution found — loading warm start...")
        ws = load_warm_start_from_json(warm_start_path, vehicles)
        if ws !== nothing && !isempty(ws["x"])
            println("   ✓ Loaded $(length(ws["x"])) arcs from metaheuristic solution")
        else
            println("   ⚠ Warm start empty — solving from scratch")
        end
        ws
    else
        println("   ⚠ No metaheuristic solution at: $warm_start_path")
        println("   • Run main_meta_with_LNS.jl or main_meta_withoutRL.jl first to generate it")
        nothing
    end
    println()

    # Solve with optimized settings
    solution = solve_vrp_optimized(
        instance_path,
        time_limit_sec=time_limit,
        profile=profile,
        aggressive_cuts=true,  # Enable aggressive cuts for faster convergence
        branch_strategy=:pseudo,
        enable_callbacks=false,
        solution_pool_size=10,
        mip_gap=0.01,  # 1% gap
        warm_start_solution=warm_start  # Start from metaheuristic solution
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

# Run automatically when file is executed or included
# Comment out the line below if you only want to call main() manually
main()
