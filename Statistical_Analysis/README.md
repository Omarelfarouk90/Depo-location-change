# Statistical Analysis - Organized Repository

This folder contains all statistical analysis materials, scripts, results, visualizations, and data for the VRP Grocery delivery project.

## 📁 Folder Structure

### 📂 Scripts/
Contains all statistical analysis and visualization scripts.

**Julia Scripts:**
- `statistical_analysis.jl` - Main statistical analysis script for comparing algorithms
- `statistical_experiment.jl` - Experimental setup and execution for statistical testing
- `plot_statistical_results.jl` - Visualization script for generating plots from statistical results
- `comprehensive_analysis.jl` - Comprehensive analysis across all experiments

**Python Scripts:**
- `analyze_results.py` - Results analysis and processing script
- `monitor_and_analyze.py` - Real-time monitoring and analysis tool

### 📂 Results/
Contains all text-based statistical analysis results and summaries.

**Statistical Test Results:**
- `statistical_output.txt` - Main statistical analysis output
- `statistical_analysis_21-26.txt` - Statistical analysis for instances 21-26
- `rl_comparison_statistical_analysis.txt` - Statistical comparison of RL vs non-RL approaches
- `RL_COMPARISON_FINAL_RESULTS.txt` - Final results and conclusions of RL comparison

**Experiment Summaries:**
- `experiment_summary_main.txt` - Summary of main experiment results
- `experiment_summary_rl_comparison.txt` - Summary of RL comparison experiment
- `batch_1_analysis.txt` - Analysis of batched experiment results

### 📂 Plots/
Contains all visualization outputs and images.

**Solution Visualizations:**
- `grocery_solution_heuristic.png` - Visualization of heuristic solution
- `grocery_solution_with_vehicle_exploration.png` - Solution with vehicle exploration

**Statistical Plots:**
- `boxplots_aggregated.png` - Aggregated boxplots across all instances
- `boxplots_by_instance.png` - Instance-specific boxplot comparisons
- `significance_matrix.png` - Statistical significance matrix (pairwise comparisons)
- `win_loss_matrix.png` - Win/loss matrix for algorithm comparisons

### 📂 Data/
Contains experiment result data files in structured formats.

**Main Experiments:**
- `experiment_results_main_final.json` - Final results from main experiments
- `experiment_results_main_intermediate.json` - Intermediate results from main experiments

**RL Comparison Experiments:**
- `experiment_results_rl_final.json` - Final results from RL comparison
- `experiment_results_rl_intermediate.json` - Intermediate results from RL comparison

**Batched Results:**
- `results.csv` - CSV format results from batched experiments

## 🎯 Key Findings

### Algorithm Comparisons
- **With RL vs Without RL**: Statistical significance testing performed across multiple instances
- **LNS Integration**: Analysis of Large Neighborhood Search integration impact
- **Vehicle Exploration**: Evaluation of different vehicle number exploration strategies

### Statistical Tests Performed
- Paired t-tests for algorithm comparisons
- Normality tests (Shapiro-Wilk)
- Power analysis to validate sample sizes
- Effect size calculations (Cohen's d)
- Win/loss matrices for pairwise comparisons

## 📊 How to Use

### Running Statistical Analysis
```bash
# Navigate to Scripts folder
cd Scripts/

# Run main statistical analysis
julia statistical_analysis.jl

# Generate visualizations
julia plot_statistical_results.jl

# Run comprehensive analysis
julia comprehensive_analysis.jl
```

### Viewing Results
1. Check `Results/` folder for text-based statistical outputs
2. View `Plots/` folder for visualizations
3. Access raw data in `Data/` folder for further analysis

### Interpreting Plots
- **Boxplots**: Show distribution of objective values across different algorithms
- **Significance Matrix**: Green indicates statistically significant differences (p < 0.05)
- **Win/Loss Matrix**: Shows which algorithm performed better in pairwise comparisons

## 📝 Notes

- All statistical tests use α = 0.05 significance level
- Effect sizes are calculated using Cohen's d
- Multiple testing corrections are applied where appropriate
- Results are based on 30 independent runs per configuration for robust statistical power

## 🔍 Related Documentation

- See parent directory's `STATISTICAL_TESTING_README.md` for methodology details
- See `RL_COMPARISON_GUIDE.md` for RL comparison experiment design
- See `QUICK_REFERENCE.md` for general project reference

---

**Last Updated:** February 13, 2026
**Organization Date:** February 13, 2026
