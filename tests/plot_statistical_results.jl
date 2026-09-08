"""
Visualization Module for Statistical Experiment Results
Author: Automated Statistical Testing Framework
Date: February 2026

Generates publication-quality plots for statistical analysis:
- Box plots comparing objective values
- Convergence curves with confidence bands
- Operator selection heatmaps
- Statistical significance matrices
"""

using Plots
using Statistics
using JSON
using Printf
using StatsPlots
using Distributions
using HypothesisTests

"""
Load experimental results
"""
function load_results(filepath::String)
    return JSON.parsefile(filepath)
end

"""
Create box plots comparing variants across instances
"""
function plot_boxplots_by_instance(results, output_dir::String)
    # Group by instance and variant
    grouped = Dict{String, Dict{String, Vector{Float64}}}()
    
    for r in results
        inst = r["instance_name"]
        var = r["variant"]
        cost = r["best_cost"]
        
        if cost == Inf continue end  # Skip failed runs
        
        if !haskey(grouped, inst)
            grouped[inst] = Dict{String, Vector{Float64}}()
        end
        if !haskey(grouped[inst], var)
            grouped[inst][var] = Float64[]
        end
        push!(grouped[inst][var], cost)
    end
    
    # Create subplot for each instance
    instances = sort(collect(keys(grouped)))
    variants = sort(unique([r["variant"] for r in results]))
    
    n_instances = length(instances)
    n_cols = min(3, n_instances)
    n_rows = ceil(Int, n_instances / n_cols)
    
    plots = []
    
    for inst in instances
        inst_data = grouped[inst]
        
        # Prepare data for box plot
        plot_data = []
        labels = []
        
        for var in variants
            if haskey(inst_data, var)
                push!(plot_data, inst_data[var])
                push!(labels, var)
            end
        end
        
        if !isempty(plot_data)
            p = boxplot(labels, plot_data,
                       title=inst,
                       ylabel="Objective Value",
                       legend=false,
                       xrotation=45,
                       size=(400, 300))
            push!(plots, p)
        end
    end
    
    # Combine into single figure
    if !isempty(plots)
        combined = plot(plots..., layout=(n_rows, n_cols), size=(n_cols*400, n_rows*300))
        savefig(combined, joinpath(output_dir, "boxplots_by_instance.png"))
        println("Saved: boxplots_by_instance.png")
    end
end

"""
Create aggregated box plot across all instances
"""
function plot_boxplots_aggregated(results, output_dir::String)
    # Group by variant
    grouped = Dict{String, Vector{Float64}}()
    
    for r in results
        var = r["variant"]
        cost = r["best_cost"]
        
        if cost == Inf continue end
        
        if !haskey(grouped, var)
            grouped[var] = Float64[]
        end
        push!(grouped[var], cost)
    end
    
    variants = sort(collect(keys(grouped)))
    plot_data = [grouped[var] for var in variants]
    
    p = boxplot(variants, plot_data,
               title="Performance Comparison Across All Instances",
               ylabel="Objective Value",
               xlabel="Variant",
               legend=false,
               xrotation=45,
               size=(600, 500))
    
    savefig(p, joinpath(output_dir, "boxplots_aggregated.png"))
    println("Saved: boxplots_aggregated.png")
end

"""
Plot convergence curves with confidence bands
"""
function plot_convergence_curves(results, output_dir::String)
    # Group by variant
    grouped = Dict{String, Vector{Vector{Tuple{Float64, Float64}}}}()
    
    for r in results
        var = r["variant"]
        if haskey(r, "convergence_history") && !isempty(r["convergence_history"])
            if !haskey(grouped, var)
                grouped[var] = []
            end
            
            # Convert to tuples
            history = [(float(h[1]), float(h[2])) for h in r["convergence_history"]]
            push!(grouped[var], history)
        end
    end
    
    if isempty(grouped)
        println("No convergence data available for plotting")
        return
    end
    
    variants = sort(collect(keys(grouped)))
    colors = [:blue, :red, :green, :orange, :purple]
    
    p = plot(xlabel="Time (seconds)", 
             ylabel="Best Objective Value",
             title="Convergence Comparison",
             legend=:topright,
             size=(800, 600))
    
    for (idx, var) in enumerate(variants)
        histories = grouped[var]
        
        # Find common time grid
        max_time = maximum([maximum([t for (t, c) in h]) for h in histories])
        time_grid = 0:1.0:max_time
        
        # Interpolate each history onto grid
        interpolated = []
        for history in histories
            interp_costs = Float64[]
            for t in time_grid
                # Find last recorded cost <= t
                idx = findlast(h -> h[1] <= t, history)
                if idx !== nothing
                    push!(interp_costs, history[idx][2])
                end
            end
            if length(interp_costs) == length(time_grid)
                push!(interpolated, interp_costs)
            end
        end
        
        if isempty(interpolated) continue end
        
        # Compute median and percentiles
        n_times = length(time_grid)
        medians = [median([interp[i] for interp in interpolated]) for i in 1:n_times]
        p25 = [quantile([interp[i] for interp in interpolated], 0.25) for i in 1:n_times]
        p75 = [quantile([interp[i] for interp in interpolated], 0.75) for i in 1:n_times]
        
        # Plot median line
        plot!(p, time_grid, medians, 
              label=var,
              linewidth=2,
              color=colors[mod1(idx, length(colors))])
        
        # Plot confidence band
        plot!(p, time_grid, p25,
              fillrange=p75,
              fillalpha=0.2,
              linewidth=0,
              label="",
              color=colors[mod1(idx, length(colors))])
    end
    
    savefig(p, joinpath(output_dir, "convergence_curves.png"))
    println("Saved: convergence_curves.png")
end

"""
Create statistical significance matrix
"""
function plot_significance_matrix(results, output_dir::String)
    variants = sort(unique([r["variant"] for r in results]))
    n = length(variants)
    
    # Compute p-values for each pair (simplified - uses t-test on raw costs)
    p_matrix = zeros(n, n)
    
    for i in 1:n
        for j in 1:n
            if i == j
                p_matrix[i, j] = 1.0
            else
                # Get costs for each variant
                costs_i = [r["best_cost"] for r in results if r["variant"] == variants[i] && r["best_cost"] < Inf]
                costs_j = [r["best_cost"] for r in results if r["variant"] == variants[j] && r["best_cost"] < Inf]
                
                if !isempty(costs_i) && !isempty(costs_j)
                    # Simple unpaired t-test (for visualization)
                    mean_diff = mean(costs_i) - mean(costs_j)
                    pooled_std = sqrt((var(costs_i) + var(costs_j)) / 2)
                    n_eff = min(length(costs_i), length(costs_j))
                    t_stat = mean_diff / (pooled_std / sqrt(n_eff))
                    
                    # Approximate p-value
                    p_val = 2 * (1 - cdf(Normal(), abs(t_stat)))
                    p_matrix[i, j] = p_val
                else
                    p_matrix[i, j] = 1.0
                end
            end
        end
    end
    
    # Create heatmap
    p = heatmap(variants, variants, p_matrix,
               title="Pairwise Significance (p-values)",
               xlabel="Variant",
               ylabel="Variant",
               c=:RdYlGn,
               clims=(0, 1),
               colorbar_title="p-value",
               xrotation=45,
               size=(600, 600))
    
    # Annotate with p-values
    for i in 1:n
        for j in 1:n
            if i != j
                color = p_matrix[i, j] < 0.05 ? :white : :black
                annotate!(p, j, i, text(@sprintf("%.3f", p_matrix[i, j]), 8, color))
            end
        end
    end
    
    savefig(p, joinpath(output_dir, "significance_matrix.png"))
    println("Saved: significance_matrix.png")
end

"""
Plot operator usage statistics
"""
function plot_operator_usage(results, output_dir::String)
    # Extract operator scores by variant
    grouped = Dict{String, Dict{String, Vector{Float64}}}()
    
    for r in results
        var = r["variant"]
        if haskey(r, "operator_scores") && !isempty(r["operator_scores"])
            if !haskey(grouped, var)
                grouped[var] = Dict{String, Vector{Float64}}()
            end
            
            for (op, score) in r["operator_scores"]
                if !haskey(grouped[var], op)
                    grouped[var][op] = Float64[]
                end
                push!(grouped[var][op], score)
            end
        end
    end
    
    if isempty(grouped)
        println("No operator usage data available")
        return
    end
    
    # Create bar plot for each variant
    variants = sort(collect(keys(grouped)))
    plots = []
    
    for var in variants
        ops_data = grouped[var]
        operators = sort(collect(keys(ops_data)))
        mean_scores = [mean(ops_data[op]) for op in operators]
        
        p = bar(operators, mean_scores,
               title=var,
               ylabel="Average Score",
               legend=false,
               xrotation=45,
               size=(400, 300))
        push!(plots, p)
    end
    
    if !isempty(plots)
        combined = plot(plots..., 
                       layout=(length(plots), 1),
                       size=(600, length(plots)*300))
        savefig(combined, joinpath(output_dir, "operator_usage.png"))
        println("Saved: operator_usage.png")
    end
end

"""
Create win/tie/loss matrix
"""
function plot_win_loss_matrix(results, output_dir::String)
    # Group by instance and variant
    grouped = Dict{String, Dict{String, Vector{Float64}}}()
    
    for r in results
        inst = r["instance_name"]
        var = r["variant"]
        cost = r["best_cost"]
        
        if cost == Inf continue end
        
        if !haskey(grouped, inst)
            grouped[inst] = Dict{String, Vector{Float64}}()
        end
        if !haskey(grouped[inst], var)
            grouped[inst][var] = Float64[]
        end
        push!(grouped[inst][var], cost)
    end
    
    variants = sort(unique([r["variant"] for r in results]))
    n = length(variants)
    
    # Count wins for each pair
    win_matrix = zeros(Int, n, n)
    
    for inst_data in values(grouped)
        # Get mean cost for each variant on this instance
        means = Dict(var => mean(costs) for (var, costs) in inst_data)
        
        for i in 1:n
            for j in 1:n
                if i != j && haskey(means, variants[i]) && haskey(means, variants[j])
                    if means[variants[i]] < means[variants[j]]
                        win_matrix[i, j] += 1
                    end
                end
            end
        end
    end
    
    # Create heatmap
    p = heatmap(variants, variants, win_matrix,
               title="Win/Loss Matrix (Wins by Row)",
               xlabel="Opponent",
               ylabel="Variant",
               c=:blues,
               colorbar_title="Wins",
               xrotation=45,
               size=(600, 600))
    
    # Annotate with counts
    for i in 1:n
        for j in 1:n
            if i != j
                annotate!(p, j, i, text(string(win_matrix[i, j]), 10, :white))
            end
        end
    end
    
    savefig(p, joinpath(output_dir, "win_loss_matrix.png"))
    println("Saved: win_loss_matrix.png")
end

"""
Generate all visualizations
"""
function generate_all_plots(results_file::String, output_dir::String=joinpath(@__DIR__, "..", "consolidated", "experiment_results", "plots"))
    mkpath(output_dir)
    
    println("\n" * "="^80)
    println("Generating Visualizations")
    println("="^80)
    println("Input: $results_file")
    println("Output: $output_dir")
    println()
    
    results = load_results(results_file)
    println("Loaded $(length(results)) results")
    
    # Generate all plots
    println("\nGenerating plots...")
    
    plot_boxplots_aggregated(results, output_dir)
    plot_boxplots_by_instance(results, output_dir)
    plot_convergence_curves(results, output_dir)
    plot_significance_matrix(results, output_dir)
    plot_operator_usage(results, output_dir)
    plot_win_loss_matrix(results, output_dir)
    
    println("\n" * "="^80)
    println("✓ All plots generated successfully!")
    println("="^80)
end

"""
Example usage
"""
function visualize_experiment_results()
    results_file = joinpath(@__DIR__, "..", "consolidated", "experiment_results", "experiment_results_final.json")
    
    if !isfile(results_file)
        println("ERROR: Results file not found: $results_file")
        println("Run statistical_experiment.jl first to generate results")
        return
    end
    
    generate_all_plots(results_file)
end

# Uncomment to run visualization
# visualize_experiment_results()
