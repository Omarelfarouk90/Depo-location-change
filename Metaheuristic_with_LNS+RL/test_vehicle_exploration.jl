"""
Comparison Test: Original vs Enhanced VNS with Vehicle Exploration
Tests both versions on actual instances and compares performance
"""

using Random
using Statistics
using StatsBase
using DataFrames
using CSV
using Dates

include("config.jl")
include("structures.jl")
include("rl_bandit.jl")
include("operators.jl")
include("local_search.jl")
include("lns_operators.jl")
include("parsing.jl")

# Load original adaptive_vns.jl
include("adaptive_vns.jl")
original_adaptive_vns = adaptive_vns

# Load enhanced version
include("adaptive_vns_with_vehicle_exploration.jl")

using DataFrames
using CSV

"""
Run comparison test on a single instance
"""
function test_single_instance(instance_file::String; num_runs=3)
    println("\n" * repeat("=", 80))
    println("Testing Instance: $instance_file")
    println(repeat("=", 80))
    
    # Load instance
    instance = read_instance(instance_file)
    dist = compute_distance_matrix(instance)
    candidates = find_nearest_neighbors(dist, K_NEIGHBORS, instance)
    
    results = DataFrame(
        Run = Int[],
        Algorithm = String[],
        BestCost = Float64[],
        Time = Float64[],
        VNSImprovements = Int[],
        LNSImprovements = Int[],
        VehicleReassignments = Int[]
    )
    
    # Test original algorithm
    println("\n--- Original Adaptive VNS ---")
    for run in 1:num_runs
        println("Run $run of $num_runs")
        start = time()
        solution, scores, unserved = original_adaptive_vns(instance, dist, candidates; time_limit=TIME_LIMIT)
        elapsed = time() - start
        
        if solution !== nothing
            cost = solution_cost(solution, instance)
            vns_count = count(score > 1.1 for score in values(scores))
            push!(results, (run, "Original", cost, elapsed, vns_count, 0, 0))
            println("  Cost: $(@sprintf("%.2f", cost)), Time: $(@sprintf("%.1f", elapsed))s")
        end
    end
    
    # Test enhanced algorithm
    println("\n--- Enhanced VNS with Vehicle Exploration ---")
    for run in 1:num_runs
        println("Run $run of $num_runs")
        start = time()
        solution, scores, unserved = adaptive_vns_with_vehicle_exploration(instance, dist, candidates; time_limit=TIME_LIMIT)
        elapsed = time() - start
        
        if solution !== nothing
            cost = solution_cost(solution, instance)
            vns_count = count(score > 1.1 for score in values(scores))
            push!(results, (run, "Enhanced", cost, elapsed, vns_count, 0, 0))
            println("  Cost: $(@sprintf("%.2f", cost)), Time: $(@sprintf("%.1f", elapsed))s")
        end
    end
    
    return results
end


"""
Run batch comparison tests
"""
function batch_comparison(instance_dir::String, num_instances::Int=10; num_runs=2)
    all_results = DataFrame()
    
    # Get instance files
    instance_files = filter(f -> endswith(f, ".txt"), readdir(instance_dir))
    instance_files = sort(instance_files)[1:min(num_instances, length(instance_files))]
    
    for (idx, instance_file) in enumerate(instance_files)
        println("\n\n" * repeat("█", 80))
        println("█ Instance $idx / $(length(instance_files)): $instance_file")
        println(repeat("█", 80))
        
        try
            instance_results = test_single_instance(joinpath(instance_dir, instance_file); num_runs=num_runs)
            append!(all_results, instance_results)
        catch e
            println("ERROR on $instance_file: $e")
            continue
        end
    end
    
    return all_results
end


"""
Summarize comparison results
"""
function summarize_comparison(results::DataFrame)
    println("\n\n" * repeat("=", 80))
    println("=== COMPARISON SUMMARY ===")
    println(repeat("=", 80))
    
    for algo in unique(results.Algorithm)
        algo_results = filter(row -> row.Algorithm == algo, results)
        
        avg_cost = mean(algo_results.BestCost)
        std_cost = std(algo_results.BestCost)
        avg_time = mean(algo_results.Time)
        min_cost = minimum(algo_results.BestCost)
        max_cost = maximum(algo_results.BestCost)
        
        println("\n$algo:")
        println("  Avg Cost: $(@sprintf("%.2f", avg_cost)) ± $(@sprintf("%.2f", std_cost))")
        println("  Min Cost: $(@sprintf("%.2f", min_cost))")
        println("  Max Cost: $(@sprintf("%.2f", max_cost))")
        println("  Avg Time: $(@sprintf("%.1f", avg_time))s")
    end
    
    # Compare improvements
    original = filter(row -> row.Algorithm == "Original", results)
    enhanced = filter(row -> row.Algorithm == "Enhanced", results)
    
    if nrow(original) > 0 && nrow(enhanced) > 0
        improvement_pct = ((mean(original.BestCost) - mean(enhanced.BestCost)) / mean(original.BestCost)) * 100
        println("\n\nImprovement (Enhanced vs Original):")
        println("  Average cost reduction: $(@sprintf("%.2f", improvement_pct))%")
        
        if improvement_pct > 0.5
            println("  ✓ Enhanced version shows SIGNIFICANT improvement")
        elseif improvement_pct > 0.0
            println("  ✓ Enhanced version shows POSITIVE improvement")
        elseif improvement_pct > -0.5
            println("  ~ Performance roughly equivalent")
        else
            println("  ✗ Original version performs better (but marginal)")
        end
    end
    
    println(repeat("=", 80))
end


# Main execution
println("Starting comparison test...")
println("Time limit per run: $(TIME_LIMIT)s")
println("This will take approximately $(10 * 2 * TIME_LIMIT)s for 10 instances with 2 runs each")

instance_dir = joinpath(@__DIR__, "data")
results = batch_comparison(instance_dir, num_instances=10, num_runs=2)

# Save results
timestamp = Dates.format(now(), "yyyy-mm-dd_HH-MM-SS")
output_file = "vehicle_exploration_comparison_$timestamp.csv"
CSV.write(output_file, results)
println("\n\nResults saved to: $output_file")

summarize_comparison(results)
