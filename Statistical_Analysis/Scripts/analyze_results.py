#!/usr/bin/env python3
"""
Statistical Analysis of Adaptive vs Uniform Operator Selection
"""

import pandas as pd
import numpy as np
from scipy import stats
import sys

def load_results(csv_path):
    """Load experiment results"""
    df = pd.read_csv(csv_path)
    # Filter out failed runs
    df = df[df['cost'] != float('inf')]
    return df

def paired_t_test(adaptive_costs, uniform_costs):
    """Perform paired t-test"""
    differences = np.array(adaptive_costs) - np.array(uniform_costs)
    t_stat, p_value = stats.ttest_rel(adaptive_costs, uniform_costs)
    mean_diff = np.mean(differences)
    std_diff = np.std(differences, ddof=1)
    ci = stats.t.interval(0.95, len(differences)-1, 
                          loc=mean_diff, 
                          scale=stats.sem(differences))
    return {
        't_statistic': t_stat,
        'p_value': p_value,
        'mean_difference': mean_diff,
        'std_difference': std_diff,
        'ci_lower': ci[0],
        'ci_upper': ci[1],
        'n': len(differences)
    }

def wilcoxon_test(adaptive_costs, uniform_costs):
    """Perform Wilcoxon signed-rank test (non-parametric)"""
    try:
        w_stat, p_value = stats.wilcoxon(adaptive_costs, uniform_costs)
        return {'w_statistic': w_stat, 'p_value': p_value}
    except:
        return {'w_statistic': None, 'p_value': None}

def cohens_d(adaptive_costs, uniform_costs):
    """Calculate Cohen's d effect size"""
    mean_diff = np.mean(adaptive_costs) - np.mean(uniform_costs)
    pooled_std = np.sqrt((np.var(adaptive_costs, ddof=1) + np.var(uniform_costs, ddof=1)) / 2)
    if pooled_std == 0:
        return 0.0
    return mean_diff / pooled_std

def interpret_effect_size(d):
    """Interpret Cohen's d"""
    abs_d = abs(d)
    if abs_d < 0.2:
        return "negligible"
    elif abs_d < 0.5:
        return "small"
    elif abs_d < 0.8:
        return "medium"
    else:
        return "large"

def analyze_by_instance(df):
    """Analyze results per instance"""
    instances = sorted(df['instance'].unique())
    results = []
    
    for instance in instances:
        inst_df = df[df['instance'] == instance]
        adaptive = inst_df[inst_df['mode'] == 'adaptive']['cost'].values
        uniform = inst_df[inst_df['mode'] == 'uniform']['cost'].values
        
        if len(adaptive) == 0 or len(uniform) == 0:
            continue
            
        results.append({
            'instance': instance,
            'adaptive_mean': np.mean(adaptive),
            'adaptive_std': np.std(adaptive, ddof=1) if len(adaptive) > 1 else 0,
            'uniform_mean': np.mean(uniform),
            'uniform_std': np.std(uniform, ddof=1) if len(uniform) > 1 else 0,
            'difference': np.mean(adaptive) - np.mean(uniform),
            'adaptive_best': np.min(adaptive),
            'uniform_best': np.min(uniform),
            'adaptive_time': np.mean(inst_df[inst_df['mode'] == 'adaptive']['time'].values),
            'uniform_time': np.mean(inst_df[inst_df['mode'] == 'uniform']['time'].values)
        })
    
    return pd.DataFrame(results)

def main():
    if len(sys.argv) < 2:
        print("Usage: python3 analyze_results.py <results.csv>")
        sys.exit(1)
    
    csv_path = sys.argv[1]
    
    # Load data
    print("Loading results...")
    df = load_results(csv_path)
    
    print("\n" + "="*70)
    print("STATISTICAL ANALYSIS: ADAPTIVE VS UNIFORM OPERATOR SELECTION")
    print("="*70)
    
    # Overall statistics
    print("\n--- OVERALL STATISTICS ---\n")
    for mode in ['adaptive', 'uniform']:
        mode_df = df[df['mode'] == mode]
        costs = mode_df['cost'].values
        times = mode_df['time'].values
        print(f"{mode.upper()}:")
        print(f"  Runs:       {len(costs)}")
        print(f"  Mean Cost:  {np.mean(costs):.2f} ± {np.std(costs, ddof=1):.2f}")
        print(f"  Min Cost:   {np.min(costs):.2f}")
        print(f"  Max Cost:   {np.max(costs):.2f}")
        print(f"  Mean Time:  {np.mean(times):.2f} s")
        print()
    
    # Per-instance analysis
    print("--- PER-INSTANCE ANALYSIS ---\n")
    instance_results = analyze_by_instance(df)
    
    # Display table
    print(f"{'Instance':<25} {'Adaptive':<12} {'Uniform':<12} {'Difference':<12} {'Winner':<10}")
    print("-" * 75)
    for _, row in instance_results.iterrows():
        winner = "Adaptive" if row['difference'] < 0 else "Uniform" if row['difference'] > 0 else "Tie"
        print(f"{row['instance']:<25} {row['adaptive_mean']:>11.2f} {row['uniform_mean']:>11.2f} "
              f"{row['difference']:>11.2f} {winner:<10}")
    
    adaptive_wins = (instance_results['difference'] < 0).sum()
    uniform_wins = (instance_results['difference'] > 0).sum()
    ties = (instance_results['difference'] == 0).sum()
    
    print("\nWin/Loss Summary:")
    print(f"  Adaptive wins: {adaptive_wins}")
    print(f"  Uniform wins:  {uniform_wins}")
    print(f"  Ties:          {ties}")
    
    # Paired statistical tests (aggregate across all instances)
    print("\n--- PAIRED STATISTICAL TESTS ---\n")
    
    # Get paired data (mean cost per instance)
    adaptive_means = instance_results['adaptive_mean'].values
    uniform_means = instance_results['uniform_mean'].values
    
    # T-test
    t_results = paired_t_test(adaptive_means, uniform_means)
    print("Paired t-test:")
    print(f"  Mean difference:  {t_results['mean_difference']:.4f}")
    print(f"  t-statistic:      {t_results['t_statistic']:.4f}")
    print(f"  p-value:          {t_results['p_value']:.6f}")
    print(f"  95% CI:           [{t_results['ci_lower']:.4f}, {t_results['ci_upper']:.4f}]")
    
    if t_results['p_value'] < 0.05:
        print("  ✓ SIGNIFICANT at α=0.05")
        if t_results['mean_difference'] < 0:
            print("  → Adaptive is statistically BETTER than Uniform")
        else:
            print("  → Uniform is statistically BETTER than Adaptive")
    else:
        print("  ✗ NOT SIGNIFICANT at α=0.05")
        print("  → No statistically significant difference detected")
    
    # Wilcoxon test
    print("\nWilcoxon Signed-Rank Test (non-parametric):")
    w_results = wilcoxon_test(adaptive_means, uniform_means)
    if w_results['p_value'] is not None:
        print(f"  W-statistic:      {w_results['w_statistic']:.4f}")
        print(f"  p-value:          {w_results['p_value']:.6f}")
        
        if w_results['p_value'] < 0.05:
            print("  ✓ SIGNIFICANT at α=0.05")
        else:
            print("  ✗ NOT SIGNIFICANT at α=0.05")
    else:
        print("  (Could not compute - not enough variation)")
    
    # Effect size
    print("\nEffect Size (Cohen's d):")
    d = cohens_d(adaptive_means, uniform_means)
    interpretation = interpret_effect_size(d)
    print(f"  Cohen's d:        {d:.4f}")
    print(f"  Interpretation:   {interpretation.upper()}")
    
    if abs(d) < 0.2:
        print("  → Practical significance: NEGLIGIBLE")
    elif abs(d) < 0.5:
        print("  → Practical significance: SMALL but detectable")
    elif abs(d) < 0.8:
        print("  → Practical significance: MEDIUM - practically important")
    else:
        print("  → Practical significance: LARGE - highly practically important")
    
    # Overall conclusion
    print("\n" + "="*70)
    print("CONCLUSION")
    print("="*70 + "\n")
    
    is_stat_sig = t_results['p_value'] < 0.05
    is_practical_sig = abs(d) >= 0.2
    
    if is_stat_sig and is_practical_sig:
        if t_results['mean_difference'] < 0:
            print("✓✓ ADAPTIVE SELECTION IS BOTH STATISTICALLY AND PRACTICALLY BETTER")
            print(f"   - Average improvement: {-t_results['mean_difference']:.2f} cost units")
            print(f"   - Effect size: {interpretation}")
            print(f"   - Wins {adaptive_wins}/{len(instance_results)} instances")
            print("\n   RECOMMENDATION: Use ADAPTIVE operator selection")
        else:
            print("⚠ UNIFORM SELECTION IS BOTH STATISTICALLY AND PRACTICALLY BETTER")
            print(f"   - Average improvement: {t_results['mean_difference']:.2f} cost units")
            print("\n   RECOMMENDATION: Use UNIFORM (random) selection")
    elif is_stat_sig and not is_practical_sig:
        print("⚠ STATISTICALLY SIGNIFICANT but PRACTICALLY NEGLIGIBLE")
        print(f"   - Statistical difference exists (p={t_results['p_value']:.6f})")
        print(f"   - But effect size is negligible (d={d:.4f})")
        print("\n   RECOMMENDATION: Either method acceptable - difference too small to matter")
    elif not is_stat_sig:
        print("✗ NO SIGNIFICANT DIFFERENCE DETECTED")
        print(f"   - p-value: {t_results['p_value']:.6f} (≥ 0.05)")
        print(f"   - Mean difference: {t_results['mean_difference']:.4f}")
        print("\n   RECOMMENDATION: Either method acceptable - no clear advantage")
    
    # Computation time comparison
    print("\n--- COMPUTATION TIME COMPARISON ---\n")
    avg_time_adaptive = df[df['mode'] == 'adaptive']['time'].mean()
    avg_time_uniform = df[df['mode'] == 'uniform']['time'].mean()
    print(f"Average time (Adaptive): {avg_time_adaptive:.2f} s")
    print(f"Average time (Uniform):  {avg_time_uniform:.2f} s")
    print(f"Time difference:         {avg_time_adaptive - avg_time_uniform:.2f} s")
    
    if abs(avg_time_adaptive - avg_time_uniform) < 1.0:
        print("→ Negligible time difference")
    else:
        print(f"→ {'Adaptive' if avg_time_adaptive < avg_time_uniform else 'Uniform'} is faster")
    
    print("\n" + "="*70)

if __name__ == "__main__":
    main()
