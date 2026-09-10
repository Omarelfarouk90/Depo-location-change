"""
Statistical Experiment Harness for Testing Adaptive vs Non-Adaptive Operator Selection
Author: Automated Statistical Testing Framework
Date: February 2026

This script runs controlled experiments comparing:
- ALNS with adaptive scoring (Metaheuristic_withoutRL with ADAPTIVE_MODE="adaptive")
- ALNS with uniform random selection (Metaheuristic_withoutRL with ADAPTIVE_MODE="uniform")
- ALNS with round-robin selection (Metaheuristic_withoutRL with ADAPTIVE_MODE="round_robin")
- RL Bandit approach (Metaheuristic_with_LNS+RL)

Results are saved in JSON format for statistical analysis.
"""

using Random
using JSON
using Printf
using Dates
using Statistics

# Configuration structure for experiments
struct ExperimentConfig
    instances::Vector{String}      # List of instance file paths
    n_replications::Int            # Number of runs per instance-variant pair
    variants::Vector{String}        # Solver variants to test
    base_seed::Int                 # Base random seed
    output_dir::String             # Directory for results
    track_convergence::Bool        # Whether to track convergence history
    convergence_interval::Float64  # Time interval for convergence tracking (seconds)
end

# Result structure for a single run
struct RunResult
    instance_name::String
    variant::String
    replication::Int
    seed::Int
    best_cost::Float64
    computation_time::Float64
    iterations::Int
    unserved_customers::Int
    vns_improvements::Int
    lns_improvements::Int
    convergence_history::Vector{Tuple{Float64, Float64}}  # (time, cost)
    operator_usage::Dict{String, Int}
    operator_scores::Dict{String, Float64}
end

function Base.convert(::Type{Dict}, r::RunResult)
    return Dict(
        "instance_name" => r.instance_name,
        "variant" => r.variant,
        "replication" => r.replication,
        "seed" => r.seed,
        "best_cost" => r.best_cost,
        "computation_time" => r.computation_time,
        "iterations" => r.iterations,
        "unserved_customers" => r.unserved_customers,
        "vns_improvements" => r.vns_improvements,
        "lns_improvements" => r.lns_improvements,
        "convergence_history" => [(t, c) for (t, c) in r.convergence_history],
        "operator_usage" => r.operator_usage,
        "operator_scores" => r.operator_scores
    )
end

"""
Run a single experiment with specified configuration
"""
function run_single_experiment(instance_path::String, variant::String, seed::Int, 
                               replication::Int, convergence_interval::Float64)
    println("  [Rep $replication] Running $variant on $(basename(instance_path)) (seed=$seed)")
    
    # Set random seed for reproducibility
    Random.seed!(seed)
    
    # Configure the variant
    convergence_history = Vector{Tuple{Float64, Float64}}()
    
    if startswith(variant, "ALNS_")
        # Extract mode from variant name (everything after "ALNS_")
        mode = replace(variant, "ALNS_" => "")  # adaptive, uniform, or round_robin
        result = run_alns_variant(instance_path, mode, seed, replication, convergence_history, convergence_interval)
    elseif variant == "RL_Bandit"
        result = run_rl_variant(instance_path, seed, replication, convergence_history, convergence_interval)
    else
        error("Unknown variant: $variant")
    end
    
    return result
end

"""
Run ALNS variant (from Metaheuristic_withoutRL) using subprocess
"""
function run_alns_variant(instance_path::String, mode::String, seed::Int, 
                         replication::Int, convergence_history::Vector, convergence_interval::Float64)
    
    runner_script = joinpath(@__DIR__, "run_single.jl")
    
    try
        # Run in subprocess for clean environment
        output = read(`julia $runner_script $(instance_path) $(mode) $(seed)`, String)
        
        # Parse output
        cost = Inf
        elapsed_time = 0.0
        num_unserved = 999
        
        if occursin("RESULT_START", output)
            for line in split(output, "\n")
                if startswith(line, "cost=")
                    cost_str = strip(split(line, "=")[2])
                    cost = cost_str == "Inf" ? Inf : parse(Float64, cost_str)
                elseif startswith(line, "time=")
                    elapsed_time = parse(Float64, split(line, "=")[2])
                elseif startswith(line, "unserved=")
                    num_unserved = parse(Int, split(line, "=")[2])
                end
            end
        end
        
        return RunResult(
            basename(instance_path),
            "ALNS_$mode",
            replication,
            seed,
            cost,
            elapsed_time,
            0,
            num_unserved,
            0,
            0,
            convergence_history,
            Dict{String, Int}(),
            Dict{String, Float64}()
        )
    catch e
        println("    Error running solver: $e")
        return RunResult(
            basename(instance_path),
            "ALNS_$mode",
            replication,
            seed,
            Inf,
            0.0,
            0,
            999,
            0,
            0,
            convergence_history,
            Dict{String, Int}(),
            Dict{String, Float64}()
        )
    end
end

"""
Run RL Bandit variant (from Metaheuristic_with_LNS+RL)
"""
function run_rl_variant(instance_path::String, seed::Int, replication::Int, 
                       convergence_history::Vector, convergence_interval::Float64)
    
    runner_script = joinpath(@__DIR__, "run_single_rl.jl")
    
    try
        # Run in subprocess for clean environment
        output = read(`julia $runner_script $(instance_path) $(seed)`, String)
        
        # Parse output
        cost = Inf
        elapsed_time = 0.0
        num_unserved = 999
        
        if occursin("RESULT_START", output)
            for line in split(output, "\n")
                if startswith(line, "cost=")
                    cost_str = strip(split(line, "=")[2])
                    cost = cost_str == "Inf" ? Inf : parse(Float64, cost_str)
                elseif startswith(line, "time=")
                    elapsed_time = parse(Float64, split(line, "=")[2])
                elseif startswith(line, "unserved=")
                    num_unserved = parse(Int, split(line, "=")[2])
                end
            end
        end
        
        return RunResult(
            basename(instance_path),
            "RL_Bandit",
            replication,
            seed,
            cost,
            elapsed_time,
            0,
            num_unserved,
            0,
            0,
            convergence_history,
            Dict{String, Int}(),
            Dict{String, Float64}()
        )
    catch e
        println("    Error running RL solver: $e")
        return RunResult(
            basename(instance_path),
            "RL_Bandit",
            replication,
            seed,
            Inf,
            0.0,
            0,
            999,
            0,
            0,
            convergence_history,
            Dict{String, Int}(),
            Dict{String, Float64}()
        )
    end
end

"""
Run complete experiment with all configured variants and replications
"""
function run_experiment(config::ExperimentConfig)
    println("\n" * "="^80)
    println("Statistical Experiment: Adaptive vs Non-Adaptive Operator Selection")
    println("="^80)
    println("Started: $(Dates.now())")
    println("\nConfiguration:")
    println("  Instances: $(length(config.instances))")
    println("  Variants: $(join(config.variants, ", "))")
    println("  Replications per instance-variant: $(config.n_replications)")
    println("  Total runs: $(length(config.instances) * length(config.variants) * config.n_replications)")
    println("  Base seed: $(config.base_seed)")
    println("  Convergence tracking: $(config.track_convergence)")
    println("  Output directory: $(config.output_dir)")
    println()
    
    # Create output directory
    mkpath(config.output_dir)
    
    all_results = Vector{RunResult}()
    total_runs = length(config.instances) * length(config.variants) * config.n_replications
    current_run = 0
    
    # Run experiments
    for (inst_idx, instance_path) in enumerate(config.instances)
        instance_name = basename(instance_path)
        println("\n[$inst_idx/$(length(config.instances))] Processing instance: $instance_name")
        
        for variant in config.variants
            println("\n  Variant: $variant")
            
            for rep in 1:config.n_replications
                current_run += 1
                seed = config.base_seed + rep
                
                try
                    result = run_single_experiment(
                        instance_path, variant, seed, rep, 
                        config.track_convergence ? config.convergence_interval : 0.0
                    )
                    push!(all_results, result)
                    
                    # Progress update
                    progress = round(100 * current_run / total_runs, digits=1)
                    println("    Cost: $(@sprintf("%.2f", result.best_cost)), " *
                           "Time: $(@sprintf("%.2f", result.computation_time))s " *
                           "[Progress: $progress%]")
                    
                    # Save intermediate results every 10 runs
                    if current_run % 10 == 0
                        save_results(all_results, config.output_dir, "intermediate")
                        println("    (Intermediate results saved)")
                    end
                    
                catch e
                    println("    ERROR: $e")
                    # Log error but continue
                end
            end
        end
    end
    
    # Save final results
    println("\n" * "="^80)
    println("Experiment Complete!")
    println("Total successful runs: $(length(all_results))/$total_runs")
    println("Completed: $(Dates.now())")
    println("="^80)
    
    save_results(all_results, config.output_dir, "final")
    generate_summary(all_results, config.output_dir)
    
    return all_results
end

"""
Save results to JSON file
"""
function save_results(results::Vector{RunResult}, output_dir::String, suffix::String)
    filename = joinpath(output_dir, "experiment_results_$(suffix).json")
    
    results_dict = [convert(Dict, r) for r in results]
    
    open(filename, "w") do f
        JSON.print(f, results_dict, 2)
    end
    
    println("\nResults saved to: $filename")
end

"""
Generate summary statistics
"""
function generate_summary(results::Vector{RunResult}, output_dir::String)
    summary_file = joinpath(output_dir, "experiment_summary.txt")
    
    open(summary_file, "w") do f
        write(f, "="^80 * "\n")
        write(f, "Experiment Summary\n")
        write(f, "="^80 * "\n\n")
        write(f, "Generated: $(Dates.now())\n")
        write(f, "Total runs: $(length(results))\n\n")
        
        # Group by instance and variant
        grouped = Dict{Tuple{String, String}, Vector{Float64}}()
        for r in results
            key = (r.instance_name, r.variant)
            if !haskey(grouped, key)
                grouped[key] = Float64[]
            end
            push!(grouped[key], r.best_cost)
        end
        
        write(f, "Results by Instance and Variant:\n")
        write(f, "-"^80 * "\n\n")
        
        for instance_name in unique([r.instance_name for r in results])
            write(f, "Instance: $instance_name\n")
            for variant in unique([r.variant for r in results])
                key = (instance_name, variant)
                if haskey(grouped, key)
                    costs = grouped[key]
                    write(f, "  $variant:\n")
                    write(f, "    Mean: $(@sprintf("%.2f", mean(costs)))\n")
                    write(f, "    Std:  $(@sprintf("%.2f", std(costs)))\n")
                    write(f, "    Min:  $(@sprintf("%.2f", minimum(costs)))\n")
                    write(f, "    Max:  $(@sprintf("%.2f", maximum(costs)))\n")
                    write(f, "    N:    $(length(costs))\n")
                end
            end
            write(f, "\n")
        end
    end
    
    println("Summary saved to: $summary_file")
end

"""
Example usage with default configuration
"""
function run_default_experiment()
    # Use specific instances 21-26
    data_dir = joinpath(@__DIR__, "data")
    instances = [
        joinpath(data_dir, "actual_instance21.txt"),
        joinpath(data_dir, "actual_instance22.txt"),
        joinpath(data_dir, "actual_instance23.txt"),
        joinpath(data_dir, "actual_instance24.txt"),
        joinpath(data_dir, "actual_instance25.txt"),
        joinpath(data_dir, "actual_instance26.txt")
    ]
    
    config = ExperimentConfig(
        instances,
        10,  # 10 replications per instance-variant (sufficient for non-parametric tests)
        ["ALNS_adaptive", "ALNS_uniform", "ALNS_round_robin"],
        1000,  # Base seed
        joinpath(@__DIR__, "..", "consolidated", "experiment_results"),
        true,  # Track convergence
        1.0    # Record convergence every 1 second
    )
    
    results = run_experiment(config)
    
    println("\n✓ Experiment complete! Next steps:")
    println("  1. Run statistical_analysis.jl to analyze results")
    println("  2. Run plot_statistical_results.jl to generate visualizations")
    
    return results
end

"""
Comparison experiment: RL vs Classic ALNS variants
Compares main_meta_with_LNS.jl (RL) against main_meta_withoutRL.jl (Classic ALNS)
"""
function run_rl_comparison_experiment()
    # Use specific instances 21-26
    data_dir = joinpath(@__DIR__, "data")
    instances = [
        joinpath(data_dir, "actual_instance21.txt"),
        joinpath(data_dir, "actual_instance22.txt"),
        joinpath(data_dir, "actual_instance23.txt"),
        joinpath(data_dir, "actual_instance24.txt"),
        joinpath(data_dir, "actual_instance25.txt"),
        joinpath(data_dir, "actual_instance26.txt")
    ]
    
    config = ExperimentConfig(
        instances,
        10,  # 10 replications per instance-variant
        ["ALNS_adaptive", "ALNS_uniform", "ALNS_round_robin", "RL_Bandit"],  # Include RL
        1000,  # Base seed
        joinpath(@__DIR__, "..", "consolidated", "experiment_results_rl_comparison_backup"),
        true,  # Track convergence
        1.0    # Record convergence every 1 second
    )
    
    results = run_experiment(config)
    
    println("\n✓ RL Comparison Experiment complete!")
    println("  Compared: RL Bandit vs Classic ALNS (adaptive, uniform, round-robin)")
    println("  Next steps:")
    println("    1. Run statistical analysis on experiment_results/consolidated/experiment_results_rl_comparison_backup/")
    println("    2. Generate visualizations")
    
    return results
end

# Uncomment to run experiment
# run_default_experiment()
