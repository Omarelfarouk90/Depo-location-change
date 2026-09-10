# Statistical Testing Quick Reference Card

## 🚀 Quick Start Commands

```bash
# 1. Validate setup (5-10 min)
julia pilot_test.jl

# 2. Run full experiment (hours to days)
./run_statistical_experiments.sh all

# 3. Just analysis (if results exist)
./run_statistical_experiments.sh analysis

# 4. Just plots (if results exist)
./run_statistical_experiments.sh plots
```

## 📊 Key Results Files

| File | Contents |
|------|----------|
| `experiment_results/statistical_report.txt` | Full statistical analysis |
| `experiment_results/experiment_summary.txt` | Descriptive statistics |
| `experiment_results/plots/boxplots_aggregated.png` | Overall comparison |
| `experiment_results/plots/convergence_curves.png` | Learning over time |
| `experiment_results/plots/significance_matrix.png` | Which pairs significant |

## ✅ Decision Criteria

**Adaptive IS significantly better if ALL of:**
- ✓ Wilcoxon p-value < 0.05
- ✓ Cohen's |d| ≥ 0.5 (medium effect)
- ✓ Power ≥ 0.80
- ✓ Survives Bonferroni correction

**Adaptive is NOT significantly better if:**
- ✗ p-value ≥ 0.05 (any test)
- ✗ |d| < 0.2 (negligible effect)
- ✗ Power < 0.80 (need more data)

## 📈 Interpreting Statistics

### P-values
- p < 0.001: ***Very strong evidence***
- p < 0.01: **Strong evidence**
- p < 0.05: *Significant*
- p ≥ 0.05: Not significant

### Cohen's d (Effect Size)
- |d| < 0.2: Negligible (don't bother)
- 0.2 ≤ |d| < 0.5: Small
- 0.5 ≤ |d| < 0.8: **Medium (worthwhile!)**
- |d| ≥ 0.8: **Large (definitely use!)**

### Power
- Power < 0.60: Underpowered, inconclusive
- 0.60 ≤ Power < 0.80: Marginal
- Power ≥ 0.80: **Adequate**
- Power ≥ 0.90: Excellent

## ⚙️ Configuration Quick Edit

**File:** `statistical_experiment.jl`, function `run_default_experiment()`

```julia
# Quick test (1-2 hours)
instances[1:5],   # 5 instances
20,               # 20 reps
["ALNS_adaptive", "ALNS_uniform"]

# Moderate (6-12 hours)
instances[1:10],  # 10 instances
30,               # 30 reps
["ALNS_adaptive", "ALNS_uniform", "ALNS_round_robin"]

# Full study (1-2 days)
instances[1:20],  # 20 instances
50,               # 50 reps
["ALNS_adaptive", "ALNS_uniform", "ALNS_round_robin"]
```

## 🐛 Quick Troubleshooting

| Problem | Quick Fix |
|---------|-----------|
| Too slow | Reduce instances or reps |
| No significance | Check power (need more data?) |
| Crashes | Run `pilot_test.jl` first |
| Missing files | See STATISTICAL_TESTING_README.md |
| Out of memory | Reduce instances, run sequentially |

## 📝 Common Scenarios & Actions

### Scenario 1: Adaptive Significantly Better ✓
**Action:** Use adaptive in production, consider publishing

### Scenario 2: No Significant Difference
**Check power:** If < 0.80 → need more data  
**Check effect size:** If |d| < 0.2 → true negligible effect  
**Action:** May not need adaptive (simpler = better)

### Scenario 3: Mixed Results (t-test ≠ Wilcoxon)
**Action:** Use Wilcoxon (more conservative)  
**Reason:** Likely non-normal distribution or outliers

### Scenario 4: Significant but Small Effect Size
**Interpretation:** Real but tiny difference  
**Action:** Statistical ≠ practical; may not matter in practice

### Scenario 5: Large Effect but Not Significant
**Cause:** Insufficient power (too few samples)  
**Action:** Increase replications and re-run

## 🔬 Which Test to Trust?

**Primary test:** Wilcoxon signed-rank  
**Why:** No normality assumption, robust to outliers

**Supporting test:** Paired t-test  
**Why:** More powerful if assumptions hold

**If they disagree:** Trust Wilcoxon (conservative choice)

## 📊 Plot Interpretation

### Box Plots
- **Median line:** Typical performance
- **Box:** Middle 50% of results
- **Whiskers:** Range (excluding outliers)
- **Points:** Outliers
- **Lower box = better!**

### Convergence Curves
- **Median line:** Typical learning trajectory
- **Shaded band:** 25th-75th percentile confidence
- **Steeper early = faster learning**
- **Final plateau = solution quality**

### Significance Matrix
- **Green cells:** p < 0.05 (significant)
- **Red cells:** p ≥ 0.05 (not significant)
- **Darker green = stronger evidence**

### Win/Loss Matrix
- **Row i, Col j:** How many instances i beats j
- **High numbers on row = that variant wins often**

## ⚡ Performance Tuning

**To run faster (sacrifices power):**
```julia
# In statistical_experiment.jl
instances[1:3],  # Fewer instances
10,              # Fewer reps
```

```julia
# In Metaheuristic_withoutRL/config_norl.jl
const TIME_LIMIT = 25.0  # Shorter runs
```

**To get stronger results (takes longer):**
```julia
# In statistical_experiment.jl
instances[1:20],  # More instances
100,              # More reps
```

```julia
# In Metaheuristic_withoutRL/config_norl.jl
const TIME_LIMIT = 100.0  # Longer runs
```

## 📚 Documentation Files

| File | Purpose |
|------|---------|
| `STATISTICAL_TESTING_README.md` | **Complete guide** (read this!) |
| `IMPLEMENTATION_SUMMARY.md` | Technical details |
| `QUICK_REFERENCE.md` | This file (quick lookup) |

## 🎯 Publication Checklist

Before submitting to journal/conference:

- [ ] Report sample sizes (instances × reps)
- [ ] Show both t-test and Wilcoxon p-values
- [ ] Report Cohen's d with interpretation
- [ ] Show power analysis
- [ ] Apply Bonferroni correction
- [ ] Include boxplots + convergence curves
- [ ] Discuss practical significance
- [ ] Provide code/data for reproducibility

## 💡 Pro Tips

1. **Always run pilot test first** (`pilot_test.jl`)
2. **Trust Wilcoxon over t-test** (more robust)
3. **Effect size matters more than p-value** (practical vs statistical)
4. **Power < 0.80 = need more data** (can't draw conclusions)
5. **Bonferroni correction is conservative** (expect fewer significant results)
6. **Save intermediate results** (automatic every 10 runs)
7. **Check convergence plots** (ensure TIME_LIMIT is adequate)

## 🆘 Emergency Contacts

**If pilot test fails:**
1. Check file structure
2. Verify instance files exist
3. Review error messages
4. See STATISTICAL_TESTING_README.md § Troubleshooting

**If analysis crashes:**
1. Check results file exists
2. Verify JSON format is valid
3. Ensure sufficient memory
4. Run components separately

**If plots don't generate:**
1. Check Plots.jl installed: `using Plots`
2. Verify results contain convergence data
3. Run plots independently: `julia plot_statistical_results.jl`

## 🔄 Typical Workflow

```
1. Validate → julia pilot_test.jl (5-10 min)
              ↓ success
2. Configure → Edit statistical_experiment.jl
              ↓
3. Run       → ./run_statistical_experiments.sh all (hours)
              ↓
4. Review    → Read statistical_report.txt
              ↓
5. Interpret → Check decision criteria (above)
              ↓
6. Decide    → Use adaptive? Publish? Run more tests?
```

## ⏱️ Time Estimates

| Configuration | Instances | Reps | Variants | Duration |
|--------------|-----------|------|----------|----------|
| Pilot | 2 | 5 | 2 | 5-10 min |
| Quick | 5 | 20 | 2 | 2-4 hours |
| Moderate | 10 | 30 | 3 | 6-12 hours |
| Full | 20 | 50 | 3 | 1-2 days |
| Comprehensive | 20 | 100 | 4 | 2-4 days |

*Assuming TIME_LIMIT = 50s per run*

---

**Last Updated:** February 10, 2026  
**Version:** 1.0  
**For details:** See `STATISTICAL_TESTING_README.md`
