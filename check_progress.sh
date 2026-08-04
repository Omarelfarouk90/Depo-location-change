#!/bin/bash
clear
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "   VRP STATISTICAL EXPERIMENT - LIVE STATUS"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

LOG_FILE="/home/omar/Documents/VRP-Grocery-update-1/Grocery_vrp_structured/experiment_output_new.log"

# Get latest progress
LATEST=$(grep "Progress:" "$LOG_FILE" | tail -1)
echo "📊 Latest: $LATEST"
echo ""

# Count completed runs
TOTAL_RUNS=150
COMPLETED=$(grep -c "Progress:" "$LOG_FILE")
echo "✅ Completed: $COMPLETED / $TOTAL_RUNS runs"

# Calculate percentage
PERCENT=$(awk "BEGIN {printf \"%.1f\", ($COMPLETED/$TOTAL_RUNS)*100}")
echo "📈 Overall Progress: $PERCENT%"
echo ""

# Current instance and variant
echo "🔄 Current Status:"
grep -E "Processing instance:|Variant:" "$LOG_FILE" | tail -2
echo ""

# Time estimate
AVG_TIME=57
REMAINING=$((($TOTAL_RUNS - $COMPLETED) * $AVG_TIME))
HOURS=$(($REMAINING / 3600))
MINUTES=$((($REMAINING % 3600) / 60))
echo "⏱️  Estimated time remaining: ${HOURS}h ${MINUTES}m"
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "To refresh: ./check_progress.sh"
echo "To monitor live: tail -f $LOG_FILE"
