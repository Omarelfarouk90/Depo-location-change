"""
Statistical Analysis Module for VRP Adaptive Operator Significance Testing
Author: Automated Statistical Testing Framework
Date: February 2026

This module provides comprehensive statistical tests to determine if adaptive
operator selection significantly outperforms non-adaptive baselines.

RECOMMENDED APPROACH FOR METAHEURISTIC RESULTS:
- Metaheuristic results often violate normality assumptions (skewed, bounded)
- NON-PARAMETRIC tests are preferred and emphasized in this analysis
- Parametric tests provided for reference only

Tests included:
PRIMARY TESTS (Non-parametric - robust to non-normality):
- Kruskal-Wallis test (non-parametric ANOVA for overall comparison)
- Wilcoxon signed-rank test (for paired comparisons)
- Mann-Whitney U test (for independent samples)
- Rank-biserial correlation (effect size for non-parametric tests)

SECONDARY TESTS (Parametric - for reference, requires normality):
- Paired t-test
- Cohen's d effect size

DIAGNOSTIC:
- Shapiro-Wilk normality test (checks if data is normally distributed)

CORRECTIONS:
- Bonferroni correction (for multiple comparisons)
- Power analysis
- Confidence intervals
"""

using Statistics
using Printf
using HypothesisTests
using Distributions
using JSON
using StatsBase
using Dates

"""
Load experimental results from JSON file
"""
function load_results(filepath::String)
    data = JSON.parsefile(filepath)
    return data
end

"""
Compute paired differences for each instance between two variants
Returns: vector of differences (variant1 - variant2) and instance names
"""
function compute_paired_differences(results, variant1::String, variant2::String)
    # Group by instance and variant
    grouped = Dict{String, Dict{String, Vector{Float64}}}()
    
    for r in results
        inst = r["instance_name"]
        var = r["variant"]
        cost = r["best_cost"]
        
        if !haskey(grouped, inst)
            grouped[inst] = Dict{String, Vector{Float64}}()
        end
        if !haskey(grouped[inst], var)
            grouped[inst][var] = Float64[]
        end
        push!(grouped[inst][var], cost)
    end
    
    # Compute differences for each instance
    instances = String[]
    differences = Float64[]
    
    for (inst, variants) in grouped
        if haskey(variants, variant1) && haskey(variants, variant2)
            costs1 = variants[variant1]
            costs2 = variants[variant2]
            
            # Take means for each instance (or could use medians)
            mean1 = mean(costs1)
            mean2 = mean(costs2)
            diff = mean1 - mean2  # Positive = variant1 worse
            
            push!(instances, inst)
            push!(differences, diff)
        end
    end
    
    return differences, instances
end

"""
Perform paired t-test
Null hypothesis: No difference between variants
"""
function paired_t_test(differences::Vector{Float64})
    n = length(differences)
    if n < 3
        return nothing, "Insufficient data (n < 3)"
    end
    
    mean_diff = mean(differences)
    std_diff = std(differences)
    se_diff = std_diff / sqrt(n)
    
    # t-statistic
    t_stat = mean_diff / se_diff
    
    # Degrees of freedom
    df = n - 1
    
    # Two-tailed p-value
    dist = TDist(df)
    p_value = 2 * (1 - cdf(dist, abs(t_stat)))
    
    # 95% confidence interval
    t_critical = quantile(dist, 0.975)
    ci_lower = mean_diff - t_critical * se_diff
    ci_upper = mean_diff + t_critical * se_diff
    
    result = Dict(
        "test" => "Paired t-test",
        "n" => n,
        "mean_difference" => mean_diff,
        "std_difference" => std_diff,
        "t_statistic" => t_stat,
        "df" => df,
        "p_value" => p_value,
        "ci_95" => (ci_lower, ci_upper),
        "significant_at_0.05" => p_value < 0.05
    )
    
    return result, nothing
end

"""
Perform Wilcoxon signed-rank test (non-parametric alternative to paired t-test)
"""
function wilcoxon_signed_rank_test(differences::Vector{Float64})
    n = length(differences)
    if n < 3
        return nothing, "Insufficient data (n < 3)"
    end
    
    # Remove zeros
    diffs_nonzero = filter(x -> abs(x) > 1e-9, differences)
    
    if length(diffs_nonzero) == 0
        return Dict(
            "test" => "Wilcoxon signed-rank",
            "n" => n,
            "p_value" => 1.0,
            "note" => "All differences are zero"
        ), nothing
    end
    
    # Rank absolute differences
    abs_diffs = abs.(diffs_nonzero)
    ranks = ordinalrank(abs_diffs)
    
    # Sum of positive ranks
    w_plus = sum(ranks[diffs_nonzero .> 0])
    
    # Sum of negative ranks
    w_minus = sum(ranks[diffs_nonzero .< 0])
    
    # Test statistic (smaller of the two)
    w_stat = min(w_plus, w_minus)
    
    # Normal approximation for p-value (valid for n >= 10)
    n_ranks = length(diffs_nonzero)
    expected = n_ranks * (n_ranks + 1) / 4.0
    variance = n_ranks * (n_ranks + 1) * (2 * n_ranks + 1) / 24.0
    z_stat = (w_stat - expected) / sqrt(variance)
    
    # Two-tailed p-value
    p_value = 2 * cdf(Normal(), z_stat)
    
    result = Dict(
        "test" => "Wilcoxon signed-rank",
        "n" => n,
        "n_nonzero" => n_ranks,
        "W+" => w_plus,
        "W-" => w_minus,
        "W_statistic" => w_stat,
        "z_statistic" => z_stat,
        "p_value" => p_value,
        "significant_at_0.05" => p_value < 0.05
    )
    
    return result, nothing
end

"""
Calculate Cohen's d effect size
d = (mean1 - mean2) / pooled_std
Interpretation: |d| < 0.2 = negligible, 0.2-0.5 = small, 0.5-0.8 = medium, > 0.8 = large
"""
function cohens_d(differences::Vector{Float64})
    mean_diff = mean(differences)
    std_diff = std(differences)
    
    # Cohen's d for paired data
    d = mean_diff / std_diff
    
    # Interpretation
    abs_d = abs(d)
    interpretation = if abs_d < 0.2
        "negligible"
    elseif abs_d < 0.5
        "small"
    elseif abs_d < 0.8
        "medium"
    else
        "large"
    end
    
    return Dict(
        "cohens_d" => d,
        "abs_cohens_d" => abs_d,
        "interpretation" => interpretation
    )
end

"""
Shapiro-Wilk normality test
Tests if data comes from a normal distribution
"""
function test_normality(data::Vector{Float64})
    n = length(data)
    if n < 3 || n > 5000
        return Dict("note" => "Sample size out of range for Shapiro-Wilk (need 3-5000)")
    end
    
    try
        test_result = HypothesisTests.ShapiroWilkTest(data)
        p_val = pvalue(test_result)
        
        return Dict(
            "test" => "Shapiro-Wilk",
            "n" => n,
            "W_statistic" => test_result.W,
            "p_value" => p_val,
            "is_normal_at_0.05" => p_val >= 0.05,
            "interpretation" => p_val >= 0.05 ? "Data appears normal (fail to reject H0)" : "Data may not be normal (reject H0)"
        )
    catch e
        return Dict("error" => "Failed to compute Shapiro-Wilk: $e")
    end
end

"""
Kruskal-Wallis test (non-parametric ANOVA)
Tests if multiple groups come from the same distribution
"""
function kruskal_wallis_test(results, variants::Vector{String})
    # Collect data for each variant across all instances
    groups = [Float64[] for _ in 1:length(variants)]
    
    for r in results
        idx = findfirst(v -> v == r["variant"], variants)
        if idx !== nothing && r["best_cost"] != Inf
            push!(groups[idx], r["best_cost"])
        end
    end
    
    # Filter out empty groups
    non_empty_groups = filter(g -> length(g) > 0, groups)
    non_empty_variants = [variants[i] for i in 1:length(variants) if length(groups[i]) > 0]
    
    if length(non_empty_groups) < 2
        return Dict("error" => "Need at least 2 groups with data")
    end
    
    try
        test_result = HypothesisTests.KruskalWallisTest(non_empty_groups...)
        p_val = pvalue(test_result)
        
        return Dict(
            "test" => "Kruskal-Wallis",
            "variants" => non_empty_variants,
            "n_groups" => length(non_empty_groups),
            "sample_sizes" => [length(g) for g in non_empty_groups],
            "H_statistic" => test_result.H,
            "df" => test_result.df,
            "p_value" => p_val,
            "significant_at_0.05" => p_val < 0.05,
            "interpretation" => p_val < 0.05 ? "At least one group differs significantly" : "No significant differences detected"
        )
    catch e
        return Dict("error" => "Failed to compute Kruskal-Wallis: $e")
    end
end

"""
Mann-Whitney U test (non-parametric independent samples test)
"""
function mann_whitney_u_test(group1::Vector{Float64}, group2::Vector{Float64})
    n1 = length(group1)
    n2 = length(group2)
    
    if n1 < 3 || n2 < 3
        return Dict("error" => "Need at least 3 samples per group")
    end
    
    try
        test_result = HypothesisTests.MannWhitneyUTest(group1, group2)
        p_val = pvalue(test_result)
        
        return Dict(
            "test" => "Mann-Whitney U",
            "n1" => n1,
            "n2" => n2,
            "U_statistic" => test_result.U,
            "p_value" => p_val,
            "significant_at_0.05" => p_val < 0.05
        )
    catch e
        return Dict("error" => "Failed to compute Mann-Whitney U: $e")
    end
end

"""
Rank-biserial correlation (effect size for Mann-Whitney U)
Values range from -1 to 1, similar interpretation to Cohen's d
"""
function rank_biserial(group1::Vector{Float64}, group2::Vector{Float64})
    n1 = length(group1)
    n2 = length(group2)
    
    try
        test_result = HypothesisTests.MannWhitneyUTest(group1, group2)
        U = test_result.U
        
        # Rank-biserial = 1 - (2U)/(n1*n2)
        # Or equivalently: 2*(U/(n1*n2)) - 1
        r = 1 - (2 * U) / (n1 * n2)
        
        # Interpretation (similar to Cohen's d)
        abs_r = abs(r)
        interpretation = if abs_r < 0.3
            "small"
        elseif abs_r < 0.5
            "medium"
        else
            "large"
        end
        
        return Dict(
            "rank_biserial" => r,
            "abs_rank_biserial" => abs_r,
            "interpretation" => interpretation
        )
    catch e
        return Dict("error" => "Failed to compute rank-biserial: $e")
    end
end

"""
Power analysis: Calculate statistical power or minimum detectable effect size
"""
function power_analysis(n::Int, effect_size::Float64, alpha::Float64=0.05)
    # For paired t-test
    # Calculate non-centrality parameter
    ncp = effect_size * sqrt(n)
    
    # Critical value
    t_crit = quantile(TDist(n-1), 1 - alpha/2)
    
    # Power = P(reject H0 | H1 is true)
    # = P(|T| > t_crit | δ ≠ 0)
    power = 1 - (cdf(NoncentralT(n-1, ncp), t_crit) - cdf(NoncentralT(n-1, ncp), -t_crit))
    
    return Dict(
        "n" => n,
        "effect_size" => effect_size,
        "alpha" => alpha,
        "power" => power,
        "sufficient" => power >= 0.80
    )
end

"""
Calculate minimum detectable effect size for given power
"""
function minimum_detectable_effect(n::Int, power::Float64=0.80, alpha::Float64=0.05)
    # Binary search for effect size that achieves desired power
    low, high = 0.0, 5.0
    tol = 0.001
    
    while high - low > tol
        mid = (low + high) / 2
        pwr = power_analysis(n, mid, alpha)["power"]
        
        if pwr < power
            low = mid
        else
            high = mid
        end
    end
    
    return (low + high) / 2
end

"""
Bonferroni correction for multiple comparisons
"""
function bonferroni_correction(p_values::Vector{Float64}, alpha::Float64=0.05)
    n_tests = length(p_values)
    corrected_alpha = alpha / n_tests
    
    significant = p_values .< corrected_alpha
    
    return Dict(
        "original_alpha" => alpha,
        "corrected_alpha" => corrected_alpha,
        "n_tests" => n_tests,
        "n_significant" => sum(significant),
        "significant_indices" => findall(significant)
    )
end

"""
Comprehensive pairwise comparison between two variants
"""
function compare_variants(results, variant1::String, variant2::String, alpha::Float64=0.05)
    println("\n" * "="^80)
    println("Pairwise Comparison: $variant1 vs $variant2")
    println("="^80)
    
    # Compute paired differences
    differences, instances = compute_paired_differences(results, variant1, variant2)
    
    if length(differences) == 0
        println("ERROR: No common instances found for comparison")
        return nothing
    end
    
    println("\nData Summary:")
    println("  Number of instances: $(length(instances))")
    println("  Mean difference ($(variant1) - $(variant2)): $(@sprintf("%.3f", mean(differences)))")
    println("  Std difference: $(@sprintf("%.3f", std(differences)))")
    println("  Median difference: $(@sprintf("%.3f", median(differences)))")
    
    # Normality test
    println("\n--- Normality Test (Shapiro-Wilk) ---")
    normality = test_normality(differences)
    if haskey(normality, "error") || haskey(normality, "note")
        println("  $(get(normality, "error", get(normality, "note", "")))")
    else
        println("  W-statistic: $(@sprintf("%.4f", normality["W_statistic"]))")
        println("  p-value: $(@sprintf("%.6f", normality["p_value"]))")
        println("  Result: $(normality["interpretation"])")
        if !normality["is_normal_at_0.05"]
            println("  ⚠ Data may violate normality assumption")
            println("  → Recommend using NON-PARAMETRIC tests (Wilcoxon)")
        end
    end
    
    # Interpretation note
    println("\n  Mean interpretation:")
    if mean(differences) < 0
        println("    → Negative mean: $variant1 achieves LOWER cost (better)")
    else
        println("    → Positive mean: $variant2 achieves LOWER cost (better)")
    end
    
    # Wilcoxon signed-rank test (RECOMMENDED for non-normal data)
    println("\n--- Wilcoxon Signed-Rank Test (Non-parametric) [RECOMMENDED] ---")
    w_result, w_error = wilcoxon_signed_rank_test(differences)
    if w_error !== nothing
        println("  ERROR: $w_error")
    else
        if haskey(w_result, "note")
            println("  $(w_result["note"])")
        else
            println("  W+ (positive ranks): $(@sprintf("%.1f", w_result["W+"]))")
            println("  W- (negative ranks): $(@sprintf("%.1f", w_result["W-"]))")
            println("  z-statistic: $(@sprintf("%.4f", w_result["z_statistic"]))")
            println("  p-value: $(@sprintf("%.6f", w_result["p_value"]))")
            println("  Significant at α=0.05? $(w_result["significant_at_0.05"] ? "YES ✓" : "NO")")
        end
    end
    
    # Paired t-test (for reference, requires normality assumption)
    println("\n--- Paired t-test (Parametric - for reference only) ---")
    t_result, t_error = paired_t_test(differences)
    if t_error !== nothing
        println("  ERROR: $t_error")
    else
        println("  t-statistic: $(@sprintf("%.4f", t_result["t_statistic"]))")
        println("  p-value: $(@sprintf("%.6f", t_result["p_value"]))")
        println("  95% CI: [$(@sprintf("%.3f", t_result["ci_95"][1])), $(@sprintf("%.3f", t_result["ci_95"][2]))]")
        println("  Significant at α=0.05? $(t_result["significant_at_0.05"] ? "YES ✓" : "NO")")
        if !get(normality, "is_normal_at_0.05", true)
            println("  ⚠ Caution: Data may not meet normality assumption")
        end
    end
    
    # Effect size
    println("\n--- Effect Size (Cohen's d) ---")
    effect = cohens_d(differences)
    println("  Cohen's d: $(@sprintf("%.4f", effect["cohens_d"]))")
    println("  |Cohen's d|: $(@sprintf("%.4f", effect["abs_cohens_d"]))")
    println("  Interpretation: $(effect["interpretation"])")
    
    # Power analysis
    println("\n--- Power Analysis ---")
    pwr = power_analysis(length(differences), effect["abs_cohens_d"], alpha)
    println("  Sample size (n): $(pwr["n"])")
    println("  Effect size: $(@sprintf("%.4f", pwr["effect_size"]))")
    println("  Statistical power: $(@sprintf("%.4f", pwr["power"]))")
    println("  Sufficient power (≥0.80)? $(pwr["sufficient"] ? "YES ✓" : "NO")")
    
    if !pwr["sufficient"]
        mde = minimum_detectable_effect(length(differences), 0.80, alpha)
        println("  Minimum detectable effect (for power=0.80): $(@sprintf("%.4f", mde))")
    end
    
    # Conclusion
    println("\n" * "-"^80)
    println("CONCLUSION:")
    if w_result !== nothing && t_result !== nothing
        # Prioritize Wilcoxon test (more robust for non-normal data)
        is_normal = get(normality, "is_normal_at_0.05", true)
        
        if w_result["significant_at_0.05"]
            println("  ✓ Wilcoxon test shows SIGNIFICANT difference (p < 0.05)")
            println("  Effect size is $(effect["interpretation"])")
            if effect["abs_cohens_d"] >= 0.5
                println("  → PRACTICAL and STATISTICAL significance confirmed ✓✓✓")
            else
                println("  → Statistically significant but small practical effect")
            end
            
            if t_result["significant_at_0.05"]
                println("  → Both parametric and non-parametric tests agree")
            else
                println("  → T-test not significant (may be due to violated assumptions)")
            end
        else
            println("  NO significant difference found (Wilcoxon test, p ≥ 0.05)")
            if t_result["significant_at_0.05"]
                println("  ⚠ T-test shows significance but Wilcoxon doesn't")
                if !is_normal
                    println("  → Likely due to non-normal data; trust Wilcoxon result")
                else
                    println("  → Mixed results; exercise caution")
                end
            else
                println("  → Cannot reject null hypothesis")
            end
        end
        
        if !is_normal
            println("\n  NOTE: Data appears non-normal; Wilcoxon test is more reliable")
        end
    end
    println("="^80)
    
    # Return results for programmatic use
    return Dict(
        "instances" => instances,
        "differences" => differences,
        "normality_test" => normality,
        "wilcoxon_test" => w_result,
        "t_test" => t_result,
        "effect_size" => effect,
        "power" => pwr
    )
end

"""
Perform all pairwise comparisons with multiple testing correction
"""
function compare_all_variants(results, alpha::Float64=0.05)
    variants = unique([r["variant"] for r in results])
    
    println("\n" * "="^80)
    println("COMPREHENSIVE ANALYSIS: All Pairwise Comparisons")
    println("="^80)
    println("\nVariants: $(join(variants, ", "))")
    println("Number of pairwise comparisons: $(binomial(length(variants), 2))")
    
    # First: Overall comparison using Kruskal-Wallis
    println("\n" * "="^80)
    println("OVERALL TEST: Kruskal-Wallis (Non-parametric ANOVA)")
    println("="^80)
    kw_result = kruskal_wallis_test(results, variants)
    if haskey(kw_result, "error")
        println("  ERROR: $(kw_result["error"])")
    else
        println("  Test: $(kw_result["test"])")
        println("  Number of groups: $(kw_result["n_groups"])")
        println("  Sample sizes: $(kw_result["sample_sizes"])")
        println("  H-statistic: $(@sprintf("%.4f", kw_result["H_statistic"]))")
        println("  Degrees of freedom: $(kw_result["df"])")
        println("  p-value: $(@sprintf("%.6f", kw_result["p_value"]))")
        println("  Significant at α=0.05? $(kw_result["significant_at_0.05"] ? "YES ✓" : "NO")")
        println("\n  Interpretation: $(kw_result["interpretation"])")
        
        if kw_result["significant_at_0.05"]
            println("  → Proceed with pairwise comparisons to identify which variants differ")
        else
            println("  → No overall difference detected; pairwise tests may still reveal patterns")
        end
    end
    
    # Collect all comparisons
    all_comparisons = []
    p_values = Float64[]
    
    for i in 1:length(variants)
        for j in (i+1):length(variants)
            comp_result = compare_variants(results, variants[i], variants[j], alpha)
            if comp_result !== nothing
                push!(all_comparisons, (variants[i], variants[j], comp_result))
                # Use Wilcoxon p-value (non-parametric) for multiple testing correction
                if comp_result["wilcoxon_test"] !== nothing && haskey(comp_result["wilcoxon_test"], "p_value")
                    push!(p_values, comp_result["wilcoxon_test"]["p_value"])
                end
            end
        end
    end
    
    # Multiple testing correction
    if length(p_values) > 1
        println("\n" * "="^80)
        println("MULTIPLE TESTING CORRECTION (Bonferroni)")
        println("="^80)
        
        correction = bonferroni_correction(p_values, alpha)
        println("  Original α: $(correction["original_alpha"])")
        println("  Bonferroni-corrected α: $(@sprintf("%.6f", correction["corrected_alpha"]))")
        println("  Number of tests: $(correction["n_tests"])")
        println("  Significant after correction: $(correction["n_significant"])")
        
        if correction["n_significant"] > 0
            println("\n  Significant comparisons:")
            for idx in correction["significant_indices"]
                comp = all_comparisons[idx]
                println("    $(comp[1]) vs $(comp[2]): p=$(@sprintf("%.6f", p_values[idx]))")
            end
        end
    end
    
    return all_comparisons
end

"""
Generate comprehensive statistical report
"""
function generate_statistical_report(results_file::String, output_file::String="statistical_report.txt")
    results = load_results(results_file)
    
    # Redirect output to file
    open(output_file, "w") do io
        redirect_stdout(io) do
            println("="^80)
            println("STATISTICAL ANALYSIS REPORT")
            println("Vehicle Routing Problem: Adaptive vs Non-Adaptive Operators")
            println("="^80)
            println("\nGenerated: $(Dates.now())")
            println("Data source: $results_file")
            println("Total runs: $(length(results))")
            
            # Perform all comparisons
            comparisons = compare_all_variants(results)
            
            println("\n" * "="^80)
            println("REPORT COMPLETE")
            println("="^80)
        end
    end
    
    println("\nStatistical report saved to: $output_file")
end

"""
Example usage
"""
function analyze_experiment_results()
    results_file = joinpath(@__DIR__, "..", "consolidated", "experiment_results", "experiment_results_final.json")
    
    if !isfile(results_file)
        println("ERROR: Results file not found: $results_file")
        println("Run statistical_experiment.jl first to generate results")
        return
    end
    
    results = load_results(results_file)
    println("Loaded $(length(results)) experimental results")
    
    # Perform comprehensive analysis
    comparisons = compare_all_variants(results)
    
    # Generate report
    generate_statistical_report(results_file)
    
    println("\n✓ Analysis complete!")
end

# Uncomment to run analysis
# analyze_experiment_results()
