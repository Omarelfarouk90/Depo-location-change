# Statistical Significance Testing Framework for Adaptive Operator Selection

**Author**: Automated Statistical Testing Framework  
**Date**: February 2026  
**Purpose**: Determine whether adaptive operator selection significantly outperforms non-adaptive baselines in VRP solving

## Overview

This framework provides a rigorous statistical methodology to test the significance of adaptive operator selection mechanisms in your VRP solver. It compares:

- **ALNS with Adaptive Scoring** (Roulette wheel selection with ALNS rewards)
- **ALNS with Uniform Random Selection** (Pure random, no learning)
- **ALNS with Round-Robin Selection** (Deterministic sequential)
- **RL Multi-Armed Bandit** (Epsilon-greedy Q-learning)

## Files Structure

```
Grocery_vrp_structured/
├── statistical_experiment.jl         # Main experiment harness
├── statistical_analysis.jl            # Statistical tests and analysis
├── plot_statistical_results.jl       # Visualization generation
├── run_statistical_experiments.sh    # Batch execution script
├── STATISTICAL_TESTING_README.md     # This file
│
├── Metaheuristic_withoutRL/
│   ├── config_norl.jl                # Modified with ADAPTIVE_MODE parameter
│   ├── avns_norl.jl                  # Modified to support multiple modes
│   └── ...                            # Other solver files
│
└── experiment_results/                # Created during experiments
    ├── experiment_results_final.json
    ├── experiment_summary.txt
    ├── statistical_report.txt
    └── plots/
        ├── boxplots_aggregated.png
        ├── boxplots_by_instance.png
        ├── convergence_curves.png
        ├── significance_matrix.png
        ├── operator_usage.png
        └── win_loss_matrix.png
```

## Quick Start

### 1. Run Complete Analysis (Recommended)

```bash
cd Grocery_vrp_structured
./run_statistical_experiments.sh all
```

This will:
1. Run experiments on all instances with multiple replications
2. Perform statistical analysis (t-tests, Wilcoxon, effect sizes)
3. Generate all visualizations

Expected duration: 1-2 days (depending on configuration)

### 2. Run Individual Steps

**Run experiments only:**
```bash
./run_statistical_experiments.sh experiment
```

**Run analysis only (after experiments):**
```bash
./run_statistical_experiments.sh analysis
```

**Generate plots only (after experiments):**
```bash
./run_statistical_experiments.sh plots
```

### 3. Quick Test Run (5-10 minutes)

Edit `statistical_experiment.jl`, function `run_default_experiment()`:

```julia
config = ExperimentConfig(
    instances[1:3],  # Only 3 instances
    10,              # Only 10 replications (instead of 30)
    ["ALNS_adaptive", "ALNS_uniform"],  # Only 2 variants
    1000,
    joinpath(@__DIR__, "experiment_results"),
    true,
    1.0
)
```

Then run: `./run_statistical_experiments.sh all`

## Configuration

### Experiment Configuration

Edit `statistical_experiment.jl`, function `run_default_experiment()`:

```julia
config = ExperimentConfig(
    instances,          # Vector of instance file paths
    30,                 # Number of replications per instance-variant
    ["ALNS_adaptive", "ALNS_uniform", "ALNS_round_robin"],
    1000,               # Base random seed
    output_directory,
    true,               # Track convergence?
    1.0                 # Convergence tracking interval (seconds)
)
```

**Recommendations:**
- **Pilot study**: 3-5 instances, 10 replications (~1 hour)
- **Quick analysis**: 5-10 instances, 30 replications (~6 hours)
- **Full study**: 10-20 instances, 50-100 replications (1-2 days)

### Solver Time Limit

Edit `Metaheuristic_withoutRL/config_norl.jl`:

```julia
const TIME_LIMIT = 50.0  # Seconds per run
```

**Trade-offs:**
- Lower (25s): Faster experiments, may miss convergence
- Default (50s): Balanced
- Higher (100s): More robust results, longer runtime

### Adaptive Modes

The framework tests three operator selection strategies (configured in `config_norl.jl`):

```julia
const ADAPTIVE_MODE = "adaptive"      # Roulette wheel with ALNS scoring
const ADAPTIVE_MODE = "uniform"       # Uniform random selection
const ADAPTIVE_MODE = "round_robin"   # Sequential deterministic
```

**Do not manually change** this parameter - the experiment harness automatically switches between modes.

## Statistical Tests Performed

### 1. Paired t-test (Parametric)
- **Null hypothesis**: No difference in mean performance
- **Assumptions**: Normality of differences
- **Output**: t-statistic, p-value, 95% confidence interval

### 2. Wilcoxon Signed-Rank Test (Non-parametric)
- **Null hypothesis**: No difference in median performance
- **Advantages**: No normality assumption, robust to outliers
- **Output**: W-statistic, z-statistic, p-value

### 3. Cohen's d Effect Size
- **Measures**: Practical significance (magnitude of difference)
- **Interpretation**:
  - |d| < 0.2: Negligible
  - 0.2 ≤ |d| < 0.5: Small
  - 0.5 ≤ |d| < 0.8: Medium
  - |d| ≥ 0.8: Large

### 4. Power Analysis
- **Ensures**: Adequate sample size to detect effects
- **Target power**: ≥ 0.80 (80% chance to detect true effect)

### 5. Multiple Comparison Correction
- **Method**: Bonferroni correction
- **Prevents**: False discoveries when testing multiple pairs
- **Corrected α**: α_corrected = α / n_comparisons

## Interpreting Results

### Statistical Report

The report (`experiment_results/statistical_report.txt`) contains:

**For each pairwise comparison:**

1. **Data Summary**
   - Mean difference (positive = first variant worse)
   - Standard deviation and median

2. **Hypothesis Tests**
   - p-value < 0.05 → Significant difference
   - Both parametric and non-parametric results

3. **Effect Size**
   - Cohen's d interpretation (practical significance)

4. **Power Analysis**
   - Power ≥ 0.80 → Sufficient sample size

5. **Conclusion**
   - Combined interpretation of all metrics

### Example Interpretation

```
Comparison: ALNS_adaptive vs ALNS_uniform
Mean difference: -15.3 (adaptive achieves LOWER cost ✓)
p-value (t-test): 0.003 ✓ (< 0.05)
p-value (Wilcoxon): 0.007 ✓ (< 0.05)
Cohen's d: 0.68 (medium effect)
Power: 0.85 ✓ (≥ 0.80)

CONCLUSION: Adaptive significantly outperforms uniform
→ STATISTICAL and PRACTICAL significance confirmed ✓
```

**This means:**
- Adaptive selection is reliably better (p < 0.05)
- Improvement is meaningful in practice (d = 0.68)
- Study has adequate power (0.85)
- **You can confidently use adaptive selection!**

### Visualizations

**boxplots_aggregated.png**
- Shows distribution of objective values for each variant
- Visual comparison of mean, spread, and outliers

**convergence_curves.png**
- Median convergence over time with confidence bands
- Shows if adaptive learns faster

**significance_matrix.png**
- Heatmap of p-values for all pairwise comparisons
- Green cells = significant (p < 0.05)

**win_loss_matrix.png**
- How many instances each variant wins
- Quick summary of relative performance

**operator_usage.png**
- Average operator scores by variant
- Shows which operators were favored (adaptive only)

## Best Practices

### 1. Reproducibility
- Use consistent random seeds (already implemented)
- Document all parameter changes
- Save raw results before analysis

### 2. Statistical Validity
- **Never** cherry-pick instances after seeing results
- Use Bonferroni correction for multiple comparisons
- Report both statistical and practical significance
- Check power analysis results

### 3. Practical Considerations
- **Pilot first**: Run small test (3 instances, 10 reps)
- **Check convergence**: Ensure TIME_LIMIT is sufficient
- **Monitor failures**: Check for runs that didn't complete
- **Save incrementally**: Results saved every 10 runs

### 4. Reporting Results
Always report:
- Sample size (n instances, n replications)
- Both parametric and non-parametric test results
- Effect size (Cohen's d)
- Power analysis
- Multiple testing correction

## Troubleshooting

### Problem: Experiment Takes Too Long

**Solutions:**
1. Reduce instances: Use 5 instead of 20
2. Reduce replications: Use 30 instead of 50
3. Reduce TIME_LIMIT: Use 25s instead of 50s
4. Test fewer variants: Skip "round_robin"

### Problem: No Significant Difference Found

**Possible reasons:**
1. **Insufficient power**: Increase replications
2. **High variability**: Increase TIME_LIMIT for convergence
3. **Small true effect**: Adaptive may not help much on your instances
4. **Implementation issue**: Verify ADAPTIVE_MODE switching works

**Next steps:**
- Check power analysis (power < 0.80 → need more data)
- Examine convergence curves (adaptive learning?)
- Review operator usage (scores changing?)

### Problem: Mixed Results (One Test Significant, Other Not)

**Interpretation:**
- t-test assumes normality; Wilcoxon doesn't
- If only t-test significant: Check for outliers
- If only Wilcoxon significant: Likely non-normal distribution
- **Use Wilcoxon as primary** (more conservative)

### Problem: Statistical but Not Practical Significance

**Scenario**: p < 0.05 but |Cohen's d| < 0.2

**Interpretation:**
- Difference exists but is very small
- May not matter for real applications
- **Practical significance more important for decisions**

## Advanced Usage

### Custom Instance Selection

Edit `run_default_experiment()` in `statistical_experiment.jl`:

```julia
# Use specific instances
instances = [
    joinpath(data_dir, "actual_instance1.txt"),
    joinpath(data_dir, "actual_instance5.txt"),
    joinpath(data_dir, "actual_instance10.txt")
]
```

### Add RL Bandit Comparison

Complete the `run_rl_variant()` function in `statistical_experiment.jl`.
Then add to variants list:

```julia
["ALNS_adaptive", "ALNS_uniform", "RL_Bandit"]
```

### Custom Statistical Tests

Add to `statistical_analysis.jl`:

```julia
function my_custom_test(differences)
    # Your test implementation
    return result
end
```

### Parallel Execution

For faster experiments, use Julia's parallel capabilities:

```julia
using Distributed
addprocs(4)  # Use 4 CPU cores

@everywhere include("statistical_experiment.jl")

# Parallelize over replications
results = pmap(1:n_replications) do rep
    run_single_experiment(...)
end
```

## Publication Checklist

When publishing results, include:

- [ ] Clear description of adaptive mechanism
- [ ] Non-adaptive baseline clearly defined
- [ ] Sample size justification (power analysis)
- [ ] Both parametric and non-parametric tests
- [ ] Effect size metrics (Cohen's d)
- [ ] Multiple comparison correction applied
- [ ] Convergence curves and boxplots
- [ ] Raw data availability statement
- [ ] Reproducibility instructions (seeds, parameters)

## References

Statistical methods based on:

1. **Bartz-Beielstein et al. (2010)**: "Experimental Research in Evolutionary Computation"
2. **Cohen (1988)**: "Statistical Power Analysis for the Behavioral Sciences"
3. **Holm (1979)**: "A Simple Sequentially Rejective Multiple Test Procedure"
4. **Pisinger & Røpke (2019)**: "Large Neighborhood Search" - ALNS methodology

## Support

For issues or questions:
1. Check this README first
2. Examine log files in `experiment_results/`
3. Review intermediate results JSON files
4. Verify configuration parameters

## Next Steps After Analysis

### If Adaptive is Significantly Better:
1. ✓ Use adaptive selection in production
2. Consider publishing results
3. Investigate which operators benefit most
4. Test on additional instance types

### If No Significant Difference:
1. Check power analysis (need more data?)
2. Review operator diversity (too similar?)
3. Consider instance characteristics (some favor adaptive?)
4. Analyze operator-level statistics

### If Results Are Mixed:
1. Identify instance features where adaptive helps
2. Build instance classifier for adaptive selection
3. Hybrid approach: adaptive on hard instances
4. Further investigate convergence patterns

---

**Good luck with your statistical analysis!**

For detailed implementation questions, review the inline comments in each `.jl` file.
