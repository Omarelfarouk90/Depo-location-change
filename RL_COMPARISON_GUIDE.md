# RL vs Classic ALNS - Comparison Experiment Guide

## 📋 Overview

This experiment compares **four operator selection strategies** on instances 21-26:

1. **RL_Bandit** (main_meta_with_LNS.jl) - Reinforcement Learning with Q-learning
2. **ALNS_adaptive** (main_meta_withoutRL.jl) - Classical adaptive scoring
3. **ALNS_uniform** (main_meta_withoutRL.jl) - Uniform random selection
4. **ALNS_round_robin** (main_meta_withoutRL.jl) - Round-robin rotation

---

## 🚀 Quick Start

### Option 1: Run the Comparison Experiment (RECOMMENDED)

```bash
cd /home/omar/Documents/VRP-Grocery-update-1/Grocery_vrp_structured

# Make scripts executable
chmod +x run_rl_comparison.sh check_progress_rl_comparison.sh

# Start the experiment
./run_rl_comparison.sh
```

**Experiment Details:**
- **Instances**: 6 (actual_instance21.txt - actual_instance26.txt)
- **Variants**: 4 (RL_Bandit + 3 ALNS modes)
- **Replications**: 10 per instance-variant
- **Total runs**: 240
- **Estimated time**: ~3.8 hours

---

### Option 2: Run Individual Solver (Testing)

#### Test Classic ALNS (without RL):
```bash
cd /home/omar/Documents/VRP-Grocery-update-1/Grocery_vrp_structured
julia main_meta_withoutRL.jl
```

#### Test RL Version:
```bash
cd /home/omar/Documents/VRP-Grocery-update-1/Grocery_vrp_structured
julia main_meta_with_LNS.jl
```

---

## 📊 Monitoring Progress

### Quick Check:
```bash
./check_progress_rl_comparison.sh
```

### Auto-refresh (every 10 seconds):
```bash
watch -n 10 ./check_progress_rl_comparison.sh
```

### Live Log:
```bash
tail -f experiment_rl_comparison.log
```

### See Results So Far:
```bash
grep "Progress:" experiment_rl_comparison.log | tail -20
```

---

## 📈 After Completion: Statistical Analysis

### Run Analysis:
```bash
julia --project=. -e '
push!(LOAD_PATH, pwd())
include("statistical_analysis.jl")
results = load_results("experiment_results_rl_comparison/experiment_results_final.json")
println("Loaded $(length(results)) results")
compare_all_variants(results, 0.05)
' | tee statistical_analysis_rl_comparison.txt
```

### Generate Visualizations:
```bash
julia --project=. -e '
push!(LOAD_PATH, pwd())
include("plot_statistical_results.jl")
generate_all_plots("experiment_results_rl_comparison/experiment_results_final.json",
                   "experiment_results_rl_comparison/plots")
'
```

---

## 📁 Output Files

```
experiment_results_rl_comparison/
├── experiment_results_final.json       # Complete results
├── experiment_results_intermediate.json # Saved every 10 runs
├── experiment_summary.txt               # Summary statistics
└── plots/                               # Visualizations
    ├── boxplots_aggregated.png
    ├── boxplots_by_instance.png
    ├── significance_matrix.png
    └── win_loss_matrix.png

experiment_rl_comparison.log            # Full execution log
statistical_analysis_rl_comparison.txt  # Statistical test results
```

---

## 🎯 Expected Results

Based on previous experiments on instances 21-26:
- **Round-robin performed BEST** (lowest costs)
- **Uniform was second best**
- **Adaptive was WORST**

**Key Question**: Will RL_Bandit perform better than classical adaptive?

---

## 🔧 Troubleshooting

### If the experiment stops:
1. Check logs: `tail -50 experiment_rl_comparison.log`
2. Check for errors: `grep -i error experiment_rl_comparison.log`
3. Restart: `./run_rl_comparison.sh`

### If you need to stop:
```bash
# Find the process
ps aux | grep "statistical_experiment"

# Kill it
pkill -f "statistical_experiment"
```

---

## 📊 Direct Julia Execution (Advanced)

### Run the comparison function directly:
```bash
julia --project=. -e '
push!(LOAD_PATH, pwd())
include("statistical_experiment.jl")
run_rl_comparison_experiment()
'
```

### Run with custom configuration:
```julia
julia --project=.

using Random, JSON, Printf, Dates, Statistics
push!(LOAD_PATH, pwd())
include("statistical_experiment.jl")

# Custom setup
instances = ["data/actual_instance21.txt", "data/actual_instance22.txt"]
config = ExperimentConfig(
    instances,
    5,  # 5 replications (faster test)
    ["ALNS_round_robin", "RL_Bandit"],  # Compare only these two
    1000,
    "experiment_results_custom",
    true,
    1.0
)
results = run_experiment(config)
```

---

## 📝 Notes

- **Both Julia files use the SAME time limit** (50 seconds, set in config files)
- **Instances 21-26** are harder instances where differences are observable
- **10 replications** provide sufficient statistical power for non-parametric tests
- Results are automatically saved every 10 runs to prevent data loss

---

## 🎓 Understanding the Comparison

| Feature | RL_Bandit | ALNS_adaptive | ALNS_uniform | ALNS_round_robin |
|---------|-----------|---------------|--------------|------------------|
| **Learning** | Q-learning | Score-based | None | None |
| **Selection** | ε-greedy | Roulette wheel | Random | Fixed order |
| **Complexity** | High | Medium | Low | Low |
| **Exploration** | Controlled | Probabilistic | Maximum | Systematic |
| **File** | with_LNS.jl | withoutRL.jl | withoutRL.jl | withoutRL.jl |

---

## ✅ Checklist

Before running:
- [ ] Navigate to correct directory
- [ ] Make scripts executable (`chmod +x`)
- [ ] Check Julia is installed (`julia --version`)
- [ ] Ensure enough disk space (~50MB for results)
- [ ] Have ~4 hours available for completion

After completion:
- [ ] Run statistical analysis
- [ ] Generate visualizations
- [ ] Compare results with previous experiment
- [ ] Document findings

---

**Ready to start?** Run: `./run_rl_comparison.sh`
