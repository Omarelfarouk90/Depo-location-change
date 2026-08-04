#!/bin/bash
clear
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "   VRP STATISTICAL EXPERIMENT - INSTANCES 21-26"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

LOG_FILE="/home/omar/Documents/VRP-Grocery-update-1/Grocery_vrp_structured/experiment_instances21-26.log"

# Get latest progress
LATEST=$(grep "Progress:" "$LOG_FILE" 2>/dev/null | tail -1)
echo "📊 Latest: $LATEST"
echo ""

# Count completed runs
TOTAL_RUNS=180
COMPLETED=$(grep -c "Progress:" "$LOG_FILE" 2>/dev/null)
echo "✅ Completed: $COMPLETED / $TOTAL_RUNS runs"

# Calculate percentage
if [ $COMPLETED -gt 0 ]; then
    PERCENT=$(awk "BEGIN {printf \"%.1f\", ($COMPLETED/$TOTAL_RUNS)*100}")
    echo "📈 Overall Progress: $PERCENT%"
else
    echo "📈 Overall Progress: 0.0% (starting...)"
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
    echo "⏱️  Estimated total time: ~2h 51m"
fi
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "To refresh: ./check_progress_21-26.sh"
echo "To monitor live: tail -f $LOG_FILE"
