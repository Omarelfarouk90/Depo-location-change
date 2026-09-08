#!/bin/bash
# Monitor experiment progress and report every 15 minutes

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
cd "$SCRIPT_DIR"

RESULTS_FILE="experiment_results/consolidated/experiment_results_batched_backup/results.csv"
MONITOR_LOG="$SCRIPT_DIR/monitor_log.txt"
CHECK_INTERVAL=900  # 15 minutes in seconds

TOTAL_EXPECTED=400  # 20 instances × 2 modes × 10 reps
BATCH_SIZE=100  # 5 instances × 2 modes × 10 reps

echo "========================================================================"
echo "EXPERIMENT MONITOR - Started at $(date)"
echo "========================================================================"
echo ""
echo "Monitoring file: $RESULTS_FILE"
echo "Check interval: 15 minutes"
echo "Total expected runs: $TOTAL_EXPECTED"
echo ""
echo "Progress updates will be saved to: $MONITOR_LOG"
echo ""
echo "Press Ctrl+C to stop monitoring (experiment will continue running)"
echo ""

# Initialize log
echo "Experiment Monitor Log - Started at $(date)" > "$MONITOR_LOG"
echo "========================================" >> "$MONITOR_LOG"
echo "" >> "$MONITOR_LOG"

CHECK_NUM=0
START_TIME=$(date +%s)

while true; do
    CHECK_NUM=$((CHECK_NUM + 1))
    CURRENT_TIME=$(date +%s)
    ELAPSED=$((CURRENT_TIME - START_TIME))
    ELAPSED_MIN=$((ELAPSED / 60))
    
    echo "----------------------------------------"
    echo "Check #$CHECK_NUM at $(date) (Elapsed: ${ELAPSED_MIN} min)"
    echo "----------------------------------------"
    
    # Check if results file exists
    if [ ! -f "$RESULTS_FILE" ]; then
        echo "⏳ Results file not yet created... waiting"
        echo "[Check #$CHECK_NUM - $(date)] Results file not yet created" >> "$MONITOR_LOG"
    else
        # Count completed runs (subtract 1 for header)
        COMPLETED=$(wc -l < "$RESULTS_FILE")
        COMPLETED=$((COMPLETED - 1))
        
        # Calculate progress
        PROGRESS=$((COMPLETED * 100 / TOTAL_EXPECTED))
        CURRENT_BATCH=$((COMPLETED / BATCH_SIZE + 1))
        RUNS_IN_CURRENT_BATCH=$((COMPLETED % BATCH_SIZE))
        
        echo "📊 Progress: $COMPLETED / $TOTAL_EXPECTED runs ($PROGRESS%)"
        echo "📦 Current Batch: $CURRENT_BATCH of 4"
        echo "   Runs in current batch: $RUNS_IN_CURRENT_BATCH / $BATCH_SIZE"
        
        # Estimate remaining time
        if [ $COMPLETED -gt 0 ]; then
            AVG_TIME_PER_RUN=$((ELAPSED / COMPLETED))
            REMAINING_RUNS=$((TOTAL_EXPECTED - COMPLETED))
            EST_REMAINING_SEC=$((REMAINING_RUNS * AVG_TIME_PER_RUN))
            EST_REMAINING_MIN=$((EST_REMAINING_SEC / 60))
            EST_REMAINING_HOURS=$((EST_REMAINING_MIN / 60))
            EST_REMAINING_MIN=$((EST_REMAINING_MIN % 60))
            
            echo "⏱️  Estimated time remaining: ${EST_REMAINING_HOURS}h ${EST_REMAINING_MIN}m"
            echo "   (based on ${AVG_TIME_PER_RUN}s average per run)"
        fi
        
        # Get last few entries to show current instance
        LAST_ENTRY=$(tail -n 1 "$RESULTS_FILE")
        CURRENT_INSTANCE=$(echo "$LAST_ENTRY" | cut -d',' -f1)
        CURRENT_MODE=$(echo "$LAST_ENTRY" | cut -d',' -f2)
        CURRENT_REP=$(echo "$LAST_ENTRY" | cut -d',' -f3)
        
        echo "🔄 Currently processing:"
        echo "   Instance: $CURRENT_INSTANCE"
        echo "   Mode: $CURRENT_MODE"
        echo "   Replication: $CURRENT_REP/10"
        
        # Log to file
        echo "[Check #$CHECK_NUM - $(date)] Progress: $COMPLETED/$TOTAL_EXPECTED ($PROGRESS%) - Batch $CURRENT_BATCH - ETA: ${EST_REMAINING_HOURS}h ${EST_REMAINING_MIN}m" >> "$MONITOR_LOG"
        
        # Check if complete
        if [ $COMPLETED -ge $TOTAL_EXPECTED ]; then
            echo ""
            echo "✅ EXPERIMENT COMPLETE!"
            echo "✅ All $TOTAL_EXPECTED runs finished!"
            echo ""
            echo "[COMPLETE - $(date)] All $TOTAL_EXPECTED runs finished after ${ELAPSED_MIN} minutes" >> "$MONITOR_LOG"
            
            # Check for batch analysis files
            echo "📊 Analysis files generated:"
            for i in 1 2 3 4; do
                BATCH_FILE="experiment_results/consolidated/experiment_results_batched_backup/batch_${i}_analysis.txt"
                if [ -f "$BATCH_FILE" ]; then
                    echo "   ✓ Batch $i analysis: $BATCH_FILE"
                else
                    echo "   ⏳ Batch $i analysis: pending"
                fi
            done
            
            echo ""
            echo "Results location:"
            echo "  📁 Raw data: $RESULTS_FILE"
            echo "  📁 Analyses: experiment_results/consolidated/experiment_results_batched_backup/batch_*_analysis.txt"
            echo "  📁 Log: $MONITOR_LOG"
            
            exit 0
        fi
        
        # Check for failed runs
        FAILED=$(grep ",Inf," "$RESULTS_FILE" | wc -l)
        if [ $FAILED -gt 0 ]; then
            echo "⚠️  Warning: $FAILED runs failed (cost=Inf)"
        fi
    fi
    
    echo ""
    echo "Next check in 15 minutes..."
    echo ""
    
    # Sleep for 15 minutes
    sleep $CHECK_INTERVAL
done
