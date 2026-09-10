"""
Quick Pilot Test - Verifies Statistical Framework Setup
Author: Automated Statistical Testing Framework
Date: February 2026

This script runs a minimal experiment to verify everything works:
- 2 instances
- 5 replications
- 2 variants (adaptive vs uniform)
- ~5-10 minutes total runtime

Use this to validate your setup before running full experiments.
"""

using Random
using Printf

# Add current directory to load path
push!(LOAD_PATH, pwd())

println("="^80)
println("PILOT TEST: Statistical Framework Validation")
println("="^80)
println()

println("Step 1: Checking file structure...")
required_files = [
    joinpath("..", "Statistical_Analysis", "Scripts", "statistical_experiment.jl"),
    joinpath("..", "Statistical_Analysis", "Scripts", "statistical_analysis.jl"),
    joinpath("..", "Statistical_Analysis", "Scripts", "plot_statistical_results.jl"),
    joinpath("..", "Metaheuristic_withoutRL", "config_norl.jl"),
    joinpath("..", "Metaheuristic_withoutRL", "avns_norl.jl")
]

all_present = true
for file in required_files
    if isfile(joinpath(@__DIR__, file))
        println("  ✓ Found: $file")
    else
        println("  ✗ Missing: $file")
        all_present = false
    end
end

if !all_present
    println("\nERROR: Required files missing. Cannot proceed.")
    exit(1)
end

println("\nStep 2: Checking data directory...")
data_dir = joinpath(@__DIR__, "data")
if !isdir(data_dir)
    println("  ✗ Data directory not found: $data_dir")
    exit(1)
end

instances = [f for f in readdir(data_dir) if startswith(f, "actual_instance") && endswith(f, ".txt")]
if isempty(instances)
    println("  ✗ No instance files found in $data_dir")
    exit(1)
end

println("  ✓ Found $(length(instances)) instance files")
println("    Using first 2 for pilot test")

println("\nStep 3: Testing ADAPTIVE_MODE switching...")

# Test that we can read and modify config
config_path = joinpath(@__DIR__, "..", "Metaheuristic_withoutRL", "config_norl.jl")
original_config = read(config_path, String)

# Verify ADAPTIVE_MODE is present
if !occursin("ADAPTIVE_MODE", original_config)
    println("  ✗ ADAPTIVE_MODE parameter not found in config_norl.jl")
    println("    Was the framework installation completed?")
    exit(1)
end
println("  ✓ ADAPTIVE_MODE parameter found")

# Test modification
test_modes = ["adaptive", "uniform", "round_robin"]
for mode in test_modes
    modified = replace(original_config, r"const ADAPTIVE_MODE = \".*\"" => "const ADAPTIVE_MODE = \"$mode\"")
    if !occursin("const ADAPTIVE_MODE = \"$mode\"", modified)
        println("  ✗ Failed to modify ADAPTIVE_MODE to $mode")
        exit(1)
    end
end
println("  ✓ ADAPTIVE_MODE switching works")

println("\nStep 4: Loading statistical experiment module...")
try
    include(joinpath(@__DIR__, "..", "Statistical_Analysis", "Scripts", "statistical_experiment.jl"))
    println("  ✓ statistical_experiment.jl loaded successfully")
catch e
    println("  ✗ Error loading statistical_experiment.jl:")
    println("    $e")
    exit(1)
end

println("\nStep 5: Running minimal pilot experiment...")
println("  Configuration:")
println("    - Instances: 2")
println("    - Replications: 5 per instance-variant")
println("    - Variants: adaptive, uniform")
println("    - Total runs: 20 (2 × 5 × 2)")
println("    - Expected duration: 5-10 minutes")
println()

# Create minimal config
pilot_instances = [joinpath(data_dir, instances[i]) for i in 1:min(2, length(instances))]

pilot_config = ExperimentConfig(
    pilot_instances,
    5,  # Only 5 replications
    ["ALNS_adaptive", "ALNS_uniform"],
    2000,  # Different seed from main experiments
    joinpath(@__DIR__, "..", "experiment_results", "consolidated", "experiment_results", "pilot"),
    true,
    1.0
)

println("Starting pilot experiment...")
println()

try
    pilot_results = run_experiment(pilot_config)
    
    println("\n" * "="^80)
    println("✓ PILOT TEST SUCCESSFUL!")
    println("="^80)
    println()
    println("Results:")
    println("  - Completed runs: $(length(pilot_results))")
    println("  - Expected runs: 20")
    
    if length(pilot_results) >= 18  # Allow a couple failures
        println("  - Success rate: ✓ Good")
    else
        println("  - Success rate: ⚠ Low ($(length(pilot_results))/20)")
    end
    
    println()
    println("Next steps:")
    println("  1. Review pilot results in: experiment_results/consolidated/experiment_results/pilot/")
    println("  2. If successful, edit statistical_experiment.jl")
    println("     - Increase instances (e.g., 5-10)")
    println("     - Increase replications (e.g., 30-50)")
    println("     - Add more variants if desired")
    println("  3. Run full experiment:")
    println("     ./run_statistical_experiments.sh all")
    println()
    
catch e
    println("\n" * "="^80)
    println("✗ PILOT TEST FAILED")
    println("="^80)
    println()
    println("Error: $e")
    println()
    println("Stack trace:")
    for (exc, bt) in Base.catch_stack()
        showerror(stdout, exc, bt)
        println()
    end
    println()
    println("Troubleshooting:")
    println("  1. Check that all solver files are present")
    println("  2. Verify instance files are readable")
    println("  3. Check error messages above for specific issues")
    println("  4. Review STATISTICAL_TESTING_README.md")
    exit(1)
end
