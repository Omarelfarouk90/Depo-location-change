#!/bin/bash
# Quick progress checker for RL comparison experiment

LOG_FILE="artifacts/logs/experiment_rl_comparison.log"
TOTAL_RUNS=240

if [ ! -f "$LOG_FILE" ]; then
    echo "Log file not found: $LOG_FILE"
    exit 1
fi

echo "================================"
echo "RL Comparison Experiment Progress"
echo "================================"
echo ""

# Count completed runs
COMPLETED=$(grep -c "Cost:" "$LOG_FILE")
PROGRESS=$(awk "BEGIN {printf \"%.1f\", 100*$COMPLETED/$TOTAL_RUNS}")

# Get latest status
LATEST=$(tail -3 "$LOG_FILE" | grep -E "Rep|Cost:" | tail -2)

echo "Completed runs: $COMPLETED / $TOTAL_RUNS ($PROGRESS%)"
REMAINING_HOURS=$(awk "BEGIN {printf \"%.1f\", ($TOTAL_RUNS-$COMPLETED)*58.0/3600}")
REMAINING_MINS=$(awk "BEGIN {printf \"%.0f\", ($TOTAL_RUNS-$COMPLETED)*58.0/60}")
echo "Estimated time remaining: $REMAINING_HOURS hours ($REMAINING_MINS minutes)"
echo ""
echo "Latest activity:"
echo "$LATEST"
echo ""

# Check if complete
if grep -q "Experiment Complete!" "$LOG_FILE"; then
    echo "✓ EXPERIMENT COMPLETE!"
    echo ""
    echo "To analyze results, run:"
    echo "  julia --project=. -e 'include(\"Statistical_Analysis/Scripts/statistical_analysis.jl\"); results = load_results(\"experiment_results/consolidated/experiment_results_rl_comparison_backup/experiment_results_final.json\"); compare_all_variants(results, 0.05)'"
else
    echo "Status: Running..."
    # Check if process is actually running
    if ps aux | grep -v grep | grep -q "statistical_experiment"; then
        echo "Process: Active ✓"
    else
        echo "WARNING: Process may have stopped!"
    fi
fi

echo ""
echo "================================"
