#!/usr/bin/env python3
"""
Monitor RL comparison experiment and automatically run analysis when complete
"""
import time
import subprocess
import os
from datetime import datetime
from pathlib import Path

LOG_FILE = "../experiment_results/consolidated/experiment_results_rl_comparison_backup/experiment_rl_comparison.log"
RESULTS_FILE = "../experiment_results/consolidated/experiment_results_rl_comparison_backup/experiment_results_final.json"
CHECK_INTERVAL = 300  # 5 minutes
TOTAL_RUNS = 240

def count_completed_runs():
    """Count how many runs have completed"""
    try:
        with open(LOG_FILE, 'r') as f:
            return f.read().count("Cost:")
    except FileNotFoundError:
        return 0

def is_experiment_complete():
    """Check if experiment has finished"""
    try:
        with open(LOG_FILE, 'r') as f:
            return "Experiment Complete!" in f.read()
    except FileNotFoundError:
        return False

def is_process_running():
    """Check if Julia experiment process is still running"""
    result = subprocess.run(
        ["ps", "aux"],
        capture_output=True,
        text=True
    )
    return "statistical_experiment" in result.stdout

def run_analysis():
    """Run statistical analysis on completed experiment"""
    print("\n" + "="*80)
    print("RUNNING STATISTICAL ANALYSIS")
    print("="*80)
    
    cmd = [
        "julia", "--project=.", "-e",
        'include("statistical_analysis.jl"); '
        'results = load_results("../experiment_results/consolidated/experiment_results_rl_comparison_backup/experiment_results_final.json"); '
        'compare_all_variants(results, 0.05)'
    ]
    
    subprocess.run(cmd, check=True)

def generate_plots():
    """Generate visualization plots"""
    print("\n" + "="*80)
    print("GENERATING PLOTS")
    print("="*80)
    
    cmd = [
        "julia", "--project=.", "-e",
        'include("plot_statistical_results.jl"); '
        'generate_all_plots("../experiment_results/consolidated/experiment_results_rl_comparison_backup/experiment_results_final.json")'
    ]
    
    subprocess.run(cmd, check=True)

def main():
    print("="*80)
    print("RL COMPARISON EXPERIMENT MONITOR")
    print("="*80)
    print(f"Started: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}")
    print(f"Checking every {CHECK_INTERVAL // 60} minutes")
    print()
    
    while True:
        # Check if complete
        if is_experiment_complete():
            print(f"\n✓ EXPERIMENT COMPLETED at {datetime.now().strftime('%H:%M:%S')}")
            
            # Verify results file
            if Path(RESULTS_FILE).exists() and Path(RESULTS_FILE).stat().st_size > 0:
                file_size = Path(RESULTS_FILE).stat().st_size / 1024  # KB
                print(f"✓ Results file saved: {RESULTS_FILE} ({file_size:.1f} KB)")
                
                try:
                    # Run analysis
                    run_analysis()
                    
                    # Generate plots
                    generate_plots()
                    
                    # List generated plots
                    print("\n" + "="*80)
                    print("GENERATED PLOTS:")
                    print("="*80)
                    plots_dir = Path("../experiment_results/consolidated/experiment_results_rl_comparison_backup/plots")
                    if plots_dir.exists():
                        for plot in sorted(plots_dir.glob("*.png")):
                            size = plot.stat().st_size / 1024
                            print(f"  {plot.name} ({size:.1f} KB)")
                    
                    print("\n" + "="*80)
                    print("✓ ANALYSIS COMPLETE")
                    print("="*80)
                    print(f"Finished: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}")
                    return 0
                    
                except subprocess.CalledProcessError as e:
                    print(f"\n✗ ERROR during analysis: {e}")
                    return 1
            else:
                print(f"✗ ERROR: Results file not found or empty!")
                return 1
        
        # Check if process is still running
        if not is_process_running():
            print(f"\n✗ WARNING: Process may have stopped unexpectedly!")
            print("Latest log entries:")
            subprocess.run(["tail", "-20", LOG_FILE])
            return 1
        
        # Show progress
        completed = count_completed_runs()
        progress = 100 * completed / TOTAL_RUNS
        remaining_mins = (TOTAL_RUNS - completed) * 58 / 60
        
        timestamp = datetime.now().strftime('%H:%M:%S')
        print(f"[{timestamp}] Progress: {completed}/{TOTAL_RUNS} ({progress:.1f}%) - "
              f"Est. {remaining_mins:.0f} min remaining")
        
        # Wait before next check
        time.sleep(CHECK_INTERVAL)

if __name__ == "__main__":
    try:
        exit(main())
    except KeyboardInterrupt:
        print("\n\nMonitoring interrupted by user")
        exit(130)
