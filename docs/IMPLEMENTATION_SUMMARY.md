# Statistical Significance Testing Framework - Implementation Summary

## What Was Implemented

A complete, publication-quality statistical framework to rigorously test whether adaptive operator selection in your VRP solver provides significant improvement over non-adaptive baselines.

## Key Components Created

### 1. Non-Adaptive Baseline (✓ Complete)
**Modified files:**
- `Metaheuristic_withoutRL/config_norl.jl` - Added `ADAPTIVE_MODE` parameter
- `Metaheuristic_withoutRL/avns_norl.jl` - Modified to support 3 selection modes:
  - `"adaptive"` - Original ALNS with roulette wheel selection
  - `"uniform"` - Pure random selection (fair baseline)
  - `"round_robin"` - Deterministic sequential selection

**How it works:**
- Operator selection switches based on `ADAPTIVE_MODE` setting
- In non-adaptive modes, scoring still tracks performance but doesn't influence selection
- All other logic (destroy/repair, VNS, vehicle swapping) remains identical
- This ensures a clean comparison - only the selection strategy differs

### 2. Experimental Harness (✓ Complete)
**File:** `statistical_experiment.jl`

**Features:**
- Runs multiple replications with different random seeds
- Automatically switches between solver variants
- Tracks convergence history at configurable intervals
- Saves intermediate results every 10 runs (crash recovery)
- Structured JSON output for analysis
- Comprehensive error handling and logging

**Configuration:**
```julia
ExperimentConfig(
    instances,          # Which problem instances to test
    n_replications,     # Number of runs per instance-variant
    variants,           # Which solver variants to compare
    base_seed,          # For reproducibility
    output_dir,         # Where to save results
    track_convergence,  # Record solution improvement over time?
    convergence_interval  # How often to record (seconds)
)
```

### 3. Statistical Analysis Module (✓ Complete)
**File:** `statistical_analysis.jl`

**Tests Implemented:**

1. **Paired t-test** (parametric)
   - Null hypothesis: No mean difference
   - Outputs: t-statistic, p-value, 95% CI
   
2. **Wilcoxon signed-rank test** (non-parametric)
   - More robust, no normality assumption
   - Primary test for conservative conclusions
   
3. **Cohen's d effect size**
   - Measures practical significance
   - Interpretation: negligible/small/medium/large
   
4. **Power analysis**
   - Validates sample size adequacy
   - Target: ≥0.80 power
   
5. **Bonferroni correction**
   - Controls false discovery rate
   - Essential for multiple comparisons

**Functions:**
- `compare_variants(results, var1, var2)` - Single pairwise comparison
- `compare_all_variants(results)` - All pairs with correction
- `generate_statistical_report(results_file)` - Full analysis report

### 4. Visualization Module (✓ Complete)
**File:** `plot_statistical_results.jl`

**Plots Generated:**

1. **boxplots_aggregated.png** - Overall performance comparison
2. **boxplots_by_instance.png** - Per-instance breakdown
3. **convergence_curves.png** - Median+CI bands over time
4. **significance_matrix.png** - Heatmap of p-values
5. **operator_usage.png** - Operator scores by variant
6. **win_loss_matrix.png** - Head-to-head win counts

All plots publication-ready with clear labels and legends.

### 5. Convergence Tracking (✓ Complete)
**Modified:** `Metaheuristic_withoutRL/avns_norl.jl`

**Added function:**
```julia
adaptive_vns_with_tracking(instance, dist, candidates; 
                          convergence_history, 
                          convergence_interval)
```

Records `(time, best_cost)` pairs at regular intervals for convergence analysis.

### 6. Batch Execution Script (✓ Complete)
**File:** `run_statistical_experiments.sh`

**Usage:**
```bash
./run_statistical_experiments.sh all         # Full pipeline
./run_statistical_experiments.sh experiment  # Only run experiments
./run_statistical_experiments.sh analysis    # Only statistical tests
./run_statistical_experiments.sh plots       # Only visualizations
```

**Features:**
- Automatic logging with timestamps
- Progress tracking
- Error handling with informative messages
- Modular execution (can run steps separately)

### 7. Validation & Documentation (✓ Complete)

**Files:**
- `STATISTICAL_TESTING_README.md` - Comprehensive user guide (500+ lines)
- `pilot_test.jl` - Quick validation script (5-10 minute test)
- `IMPLEMENTATION_SUMMARY.md` - This file

## How to Use

### Quick Start (Recommended Path)

**Step 1: Validate Setup (5-10 minutes)**
```bash
cd Grocery_vrp_structured
julia pilot_test.jl
```

This runs a minimal experiment (2 instances, 5 reps) to verify everything works.

**Step 2: Configure Full Experiment**

Edit `statistical_experiment.jl`, function `run_default_experiment()`:

```julia
# For moderate analysis (6-12 hours)
config = ExperimentConfig(
    instances[1:10],    # 10 instances
    30,                 # 30 replications
    ["ALNS_adaptive", "ALNS_uniform"],
    1000,
    joinpath(@__DIR__, "experiment_results"),
    true,
    1.0
)
```

**Step 3: Run Full Experiment**
```bash
./run_statistical_experiments.sh all
```

**Step 4: Interpret Results**

Review these files:
1. `experiment_results/statistical_report.txt` - Statistical conclusions
2. `experiment_results/experiment_summary.txt` - Raw statistics
3. `experiment_results/plots/` - Visual comparisons

## Understanding the Output

### Statistical Report Structure

For each comparison (e.g., adaptive vs uniform):

```
=== Pairwise Comparison: ALNS_adaptive vs ALNS_uniform ===

Data Summary:
  Mean difference: -12.5  ← Negative = adaptive better
  Std difference: 8.3
  Median difference: -10.2

--- Paired t-test ---
  p-value: 0.003  ← < 0.05 = significant
  95% CI: [-18.2, -6.8]  ← Doesn't include 0
  Significant? YES ✓

--- Wilcoxon Signed-Rank Test ---
  p-value: 0.007  ← < 0.05 = significant
  Significant? YES ✓

--- Effect Size ---
  Cohen's d: 0.72  ← Medium-to-large effect
  Interpretation: medium

--- Power Analysis ---
  Power: 0.85  ← > 0.80 = good
  Sufficient? YES ✓

CONCLUSION:
  Both tests show SIGNIFICANT difference
  Effect size is medium
  → PRACTICAL and STATISTICAL significance confirmed ✓
```

### Decision Rules

**Adaptive is significantly better if:**
1. ✓ Wilcoxon p-value < 0.05 (primary test)
2. ✓ Cohen's |d| ≥ 0.5 (medium+ effect)
3. ✓ Power ≥ 0.80 (adequate sample size)
4. ✓ Survives Bonferroni correction (for multiple tests)

**All four must be satisfied for strong conclusion.**

## Technical Details

### Why These Tests?

1. **Paired tests** - Same instances for both variants (reduces variance)
2. **Wilcoxon** - Robust to outliers and non-normality (common in heuristics)
3. **Effect size** - Statistical significance ≠ practical importance
4. **Power analysis** - Ensures we didn't miss real effects due to small sample
5. **Multiple correction** - Prevents false positives when testing many pairs

### Assumptions and Validity

**Valid:**
- ✓ Independent instances
- ✓ Randomized seeds per replication
- ✓ Identical code except operator selection
- ✓ Same time limits and parameters

**Limitations:**
- Results specific to your instance set
- May not generalize to very different instances
- Time limit affects convergence and comparison

### Sample Size Guidance

**Minimum: 5 instances × 20 replications** = 100 data points per variant
- Detects large effects (d ≥ 0.8)
- Power ~0.70

**Recommended: 10 instances × 30-50 replications** = 300-500 data points
- Detects medium effects (d ≥ 0.5)
- Power ~0.80-0.90

**Comprehensive: 20 instances × 50-100 replications** = 1000-2000 data points
- Detects small effects (d ≥ 0.3)
- Power ~0.95

## Troubleshooting

### Issue: No significant difference found

**Possible causes:**
1. True null (adaptive doesn't help on your instances)
2. Insufficient power (need more replications)
3. High noise (increase TIME_LIMIT for better convergence)

**Check:**
- Power analysis: Is power < 0.80? → Increase replications
- Effect size: Is |d| < 0.2? → True small effect
- Convergence plots: Do curves plateau? → Adequate time

**Action:**
```julia
# If power < 0.80, calculate required sample size
mde = minimum_detectable_effect(n_instances, 0.80, 0.05)
println("Need effect size ≥ $mde to detect with power 0.80")
```

### Issue: Mixed results (one test sig, other not)

**Likely cause:** Non-normal differences or outliers

**Action:**
- Use Wilcoxon as primary (more conservative)
- Inspect boxplots for outliers
- Check per-instance results for anomalies

### Issue: Experiment too slow

**Quick fixes:**
1. Reduce instances: 20 → 5
2. Reduce replications: 50 → 30
3. Reduce TIME_LIMIT: 50s → 25s
4. Test fewer variants: 3 → 2

**Trade-off:** Lower power, can only detect larger effects

## Publication Checklist

Before submitting results:

- [ ] Clearly describe adaptive mechanism (ALNS scoring + roulette wheel)
- [ ] Define non-adaptive baseline (uniform random selection)
- [ ] Report sample sizes (n instances, n replications)
- [ ] Show power analysis (justify sample size)
- [ ] Report both t-test and Wilcoxon results
- [ ] Report Cohen's d with interpretation
- [ ] Apply and report multiple testing correction
- [ ] Include boxplots and convergence curves
- [ ] Discuss practical vs statistical significance
- [ ] Provide reproducibility details (seeds, code, parameters)

## File Modifications Made

### Modified Existing Files

1. **Metaheuristic_withoutRL/config_norl.jl**
   - Added: `const ADAPTIVE_MODE = "adaptive"`
   - Lines: +4

2. **Metaheuristic_withoutRL/avns_norl.jl**
   - Modified operator selection logic (6 locations)
   - Added: `adaptive_vns_with_tracking()` function
   - Lines: +70

### Created New Files

1. **statistical_experiment.jl** (~250 lines)
2. **statistical_analysis.jl** (~400 lines)
3. **plot_statistical_results.jl** (~300 lines)
4. **run_statistical_experiments.sh** (~100 lines)
5. **STATISTICAL_TESTING_README.md** (~500 lines)
6. **pilot_test.jl** (~150 lines)
7. **IMPLEMENTATION_SUMMARY.md** (this file, ~400 lines)

**Total: ~2000 lines of new code + documentation**

## Testing Status

### ✓ Implemented and Ready
- [x] Non-adaptive baseline (3 modes)
- [x] Experimental harness with tracking
- [x] Full statistical test suite
- [x] Visualization generation
- [x] Batch execution script
- [x] Pilot test validation
- [x] Comprehensive documentation

### ⚠ Partial Implementation
- [ ] RL Bandit variant runner (stub only)
  - Function defined but not implemented
  - User needs to adapt based on RL code structure

### 🔧 User Configuration Required
- Adjust experiment config (instances, replications)
- Review TIME_LIMIT setting
- Decide which variants to compare

## Expected Timeline

**Pilot Test**: 5-10 minutes
- Validates setup works
- 2 instances, 5 reps, 2 variants

**Quick Analysis**: 6-12 hours
- Exploratory study
- 10 instances, 30 reps, 2-3 variants
- ~300-450 solver runs

**Full Study**: 1-2 days
- Publication-quality
- 15-20 instances, 50-100 reps, 3-4 variants
- ~2000-4000 solver runs

**Per-run time**: ~50s (configurable via TIME_LIMIT)

## Next Steps

1. **Run pilot test**
   ```bash
   julia pilot_test.jl
   ```

2. **If pilot succeeds**, configure full experiment:
   - Edit `statistical_experiment.jl`
   - Adjust instances, replications, variants

3. **Run full experiment**
   ```bash
   ./run_statistical_experiments.sh all
   ```

4. **Analyze results**
   - Read `statistical_report.txt`
   - Review plots in `experiment_results/plots/`
   - Interpret using guidelines in README

5. **Draw conclusions**
   - Is adaptive significantly better?
   - Is effect size meaningful?
   - Does it generalize across instances?

## Support

**If you encounter issues:**

1. Check `STATISTICAL_TESTING_README.md` (comprehensive troubleshooting)
2. Review log files in `experiment_results/`
3. Inspect intermediate JSON results
4. Verify all files present (`pilot_test.jl` checks this)

**Common issues and solutions documented in README.**

## Summary

You now have a complete, statistically rigorous framework to:
- ✓ Compare adaptive vs non-adaptive operator selection
- ✓ Obtain publication-quality statistical evidence
- ✓ Generate professional visualizations
- ✓ Make data-driven decisions about your solver

The framework follows best practices from:
- Experimental algorithmics literature
- Applied statistics standards
- Heuristic optimization benchmarking guidelines

**You're ready to test whether your adaptive mechanism is truly significant!**

---

**Implementation Date**: February 10, 2026  
**Framework Version**: 1.0  
**Estimated Implementation Time**: ~2000 lines of code + documentation  
**Status**: ✓ Complete and Ready for Use
