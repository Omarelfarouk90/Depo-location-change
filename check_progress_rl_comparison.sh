#!/bin/bash
clear
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "   RL vs CLASSIC ALNS COMPARISON EXPERIMENT"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

LOG_FILE="/home/omar/Documents/VRP-Grocery-update-1/Grocery_vrp_structured/experiment_rl_comparison.log"

# Check if file exists
if [ ! -f "$LOG_FILE" ]; then
    echo "⚠️  Experiment not yet started or log file not found"
    echo ""
    echo "To start the experiment:"
    echo "  ./run_rl_comparison.sh"
    exit 1
fi

# Get latest progress
LATEST=$(grep "Progress:" "$LOG_FILE" 2>/dev/null | tail -1)
if [ -z "$LATEST" ]; then
    echo "📊 Status: Starting up..."
else
    echo "📊 Latest: $LATEST"
fi
echo ""

# Count completed runs
TOTAL_RUNS=240
COMPLETED=$(grep -c "Progress:" "$LOG_FILE" 2>/dev/null)
echo "✅ Completed: $COMPLETED / $TOTAL_RUNS runs"

# Calculate percentage
if [ $COMPLETED -gt 0 ]; then
    PERCENT=$(awk "BEGIN {printf \"%.1f\", ($COMPLETED/$TOTAL_RUNS)*100}")
    echo "📈 Overall Progress: $PERCENT%"
else
    echo "📈 Overall Progress: 0.0% (initializing...)"
fi
echo ""

# Current instance and variant
echo "🔄 Current Status:"
grep -E "Processing instance:|Variant:" "$LOG_FILE" 2>/dev/null | tail -2
echo ""

# Time estimate
AVG_TIME=57
if [ $COMPLETED -gt 0 ]; then
    REMAINING=$((($TOTAL_RUNS - $COMPLETED) * $AVG_TIME))
    HOURS=$(($REMAINING / 3600))
    MINUTES=$((($REMAINING % 3600) / 60))
    echo "⏱️  Estimated time remaining: ${HOURS}h ${MINUTES}m"
else
    echo "⏱️  Estimated total time: ~3h 48m"
fi
echo ""

# Show which variants are included
echo "🎯 Comparing:"
echo "   • RL_Bandit (Reinforcement Learning)"
echo "   • ALNS_adaptive (Classical adaptive scoring)"
echo "   • ALNS_uniform (Uniform random)"
echo "   • ALNS_round_robin (Round-robin)"
echo ""

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "To refresh: ./check_progress_rl_comparison.sh"
echo "To monitor live: tail -f $LOG_FILE"
