# VRP Exact Solver - Optimized Version

## Overview

This is an advanced exact solver for the Vehicle Routing Problem (VRP) with time-dependent travel times, time windows, and multiple vehicle types. It leverages Gurobi's powerful branch-and-cut capabilities with optimized parameter profiles for different problem sizes.

## Key Features

- **6 Optimization Profiles**: Specialized parameter sets for different objectives and instance sizes
- **Advanced Cut Generation**: Configurable cutting plane strategies (Clique, Cover, FlowCover, MIR, etc.)
- **Intelligent Branching**: Multiple branching strategies (Pseudo-cost, Strong, Auto)
- **Solution Pool Management**: Keep multiple high-quality solutions
- **Warm Start Support**: Initialize with heuristic solutions
- **Lazy Constraint Callbacks**: Optional subtour elimination callbacks
- **Time-Dependent Travel**: Piecewise travel time calculations
- **Comprehensive Statistics**: Detailed solution metrics and route information

## Optimization Profiles

### 1. **BALANCED** (Default for 20-40 customers)
- **Purpose**: Balance solution quality and solve time
- **Best for**: Medium-sized instances, general use
- **Settings**: 
  - MIPFocus: 0 (balanced)
  - Cuts: Moderate (level 1)
  - Heuristics: 5% effort
  - MIPGap: 1%
- **Expected**: Good solution in 30-60 minutes

### 2. **FEASIBILITY** (Quick solutions)
- **Purpose**: Find any feasible solution quickly
- **Best for**: Large instances, initial solution generation, tight time limits
- **Settings**: 
  - MIPFocus: 1 (feasibility)
  - Cuts: Aggressive (level 2)
  - Heuristics: 10% effort
  - MIPGap: 5%
- **Expected**: Feasible solution in 5-15 minutes

### 3. **OPTIMALITY** (Small instances <20 customers)
- **Purpose**: Prove optimality with tight gap
- **Best for**: Small instances, when optimal solution is required
- **Settings**: 
  - MIPFocus: 2 (optimality)
  - Cuts: Aggressive
  - Strong branching
  - MIPGap: 0.1%
- **Expected**: Optimal/near-optimal in 10-30 minutes

### 4. **LARGESCALE** (40-60+ customers)
- **Purpose**: Handle large instances efficiently
- **Best for**: Large-scale problems, 50+ customers
- **Settings**: 
  - MIPFocus: 1 (feasibility first)
  - Cuts: Very aggressive (level 3)
  - Heuristics: 15% effort
  - Memory-efficient node method
  - Multiple threads
- **Expected**: Good solution in 1-2 hours

### 5. **HYBRID** (Advanced with callbacks)
- **Purpose**: Best performance with lazy constraints
- **Best for**: Very large instances, when callbacks are beneficial
- **Settings**: 
  - Balanced MIPFocus
  - Aggressive cuts
  - Lazy constraint support
  - Solution pool enabled
- **Expected**: High-quality solution with incremental improvements

### 6. **MEMORY_EFFICIENT** (Limited resources)
- **Purpose**: Minimize memory usage
- **Best for**: Resource-constrained environments, very large instances
- **Settings**: 
  - Barrier method for root node
  - Moderate cuts
  - Memory-conscious settings
  - Reduced thread count
- **Expected**: Slower but stable on large instances

## Usage Examples

### Basic Usage

```julia
using JuMP, Gurobi

include("main_exact_optimized.jl")

# Solve with default balanced profile
solution = solve_vrp_from_file(
    "../data/grocery_instance_ors3.txt",
    time_limit=1800,
    profile=:balanced
)
```

### Small Instance (Optimal Solution)

```julia
# 10-20 customers - seek proven optimal
solution = solve_vrp_from_file(
    "../data/grocery_instance_ors2.txt",
    time_limit=600,      # 10 minutes
    profile=:optimality,
    mip_gap=0.001        # 0.1% gap
)
```

### Large Instance (Fast Feasible Solution)

```julia
# 50+ customers - find good solution quickly
solution = solve_vrp_from_file(
    "../data/grocery_instance_50ors1.txt",
    time_limit=3600,        # 1 hour
    profile=:largescale,
    aggressive_cuts=true,
    mip_gap=0.03            # 3% gap acceptable
)
```

### Benchmark Multiple Profiles

```julia
# Compare all profiles on same instance
results = benchmark_profiles(
    "../data/grocery_instance_ors3.txt",
    time_limit=600  # 10 min per profile
)
```

### Advanced Options

```julia
solution = solve_vrp_optimized(
    instance_path,
    time_limit_sec=3600,
    profile=:hybrid,
    aggressive_cuts=true,
    branch_strategy=:strong,      # :pseudo, :strong, :auto
    enable_callbacks=true,        # Lazy constraints
    solution_pool_size=20,        # Keep 20 best solutions
    mip_gap=0.01,                 # 1% optimality gap
    warm_start_solution=heur_sol  # Optional initial solution
)
```

## Profile Selection Guide

| Instance Size | Customers | Recommended Profile | Time Limit | Expected Gap |
|--------------|-----------|-------------------|------------|--------------|
| Tiny | 5-10 | OPTIMALITY | 5-10 min | <0.1% |
| Small | 10-20 | OPTIMALITY | 10-30 min | <0.5% |
| Medium | 20-40 | BALANCED | 30-60 min | 1-2% |
| Large | 40-60 | LARGESCALE | 1-2 hours | 2-5% |
| Very Large | 60+ | LARGESCALE/HYBRID | 2-4 hours | 5-10% |
| Quick Check | Any | FEASIBILITY | 5-15 min | 5-15% |

## Output Format

The solver provides detailed information:

```
🎉 SOLUTION FOUND!
================================================================================
Status: OPTIMAL
Total Cost: 1245.67
Best Bound: 1240.32
Optimality Gap: 0.43%
Solve Time: 1834.56s
================================================================================

🚛 ROUTE DETAILS:
================================================================================
Vehicle 1 (Type 1) - Period 1
  Route: 0 → 5 → 12 → 8 → 3 → 0
  Cost: 423.45
  Distance: 67.89
  Est. Time: 124.50 min
  Load: 45.0, 12.0
--------------------------------------------------------------------------------
Vehicle 2 (Type 1) - Period 1
  Route: 0 → 7 → 15 → 2 → 11 → 0
  Cost: 398.23
  Distance: 62.34
  Est. Time: 118.20 min
  Load: 38.0, 15.0
--------------------------------------------------------------------------------

📊 SUMMARY STATISTICS:
================================================================================
Number of Routes: 3
Total Distance: 189.45
Total Travel Time: 356.80 min
Customers Served: 20
================================================================================
```

## Performance Tips

1. **Start with FEASIBILITY profile** on unknown instances to quickly check solvability
2. **Use BALANCED profile** for most medium-sized instances
3. **Enable aggressive_cuts=true** for large instances (40+ customers)
4. **Increase solution_pool_size** if you want alternative solutions
5. **Use warm start** from heuristic solver to accelerate exact solver
6. **Adjust mip_gap** based on time constraints (higher gap = faster solve)
7. **Run benchmark_profiles()** to find best profile for your instance type

## Requirements

- Julia 1.8+
- JuMP.jl
- Gurobi.jl (with valid license)
- Printf (standard library)

## Files

- `config_exact_optimized.jl` - Profile definitions and configuration functions
- `model_exact_optimized.jl` - Core MIP model with optimization features
- `main_exact_optimized.jl` - Main launcher with examples
- `struct_exact.jl` - Data structures
- `parsing_exact.jl` - Instance file parser
- `timetravel_exact.jl` - Time-dependent travel time calculations

## Comparison with Basic Solver

| Feature | Basic Solver | Optimized Solver |
|---------|-------------|------------------|
| Profiles | None (fixed params) | 6 specialized profiles |
| Cut Configuration | Basic (commented) | Advanced, configurable |
| Branching | Default | Multiple strategies |
| Solution Pool | Single solution | Multiple solutions |
| Callbacks | Not supported | Lazy constraint support |
| Warm Start | Not supported | Heuristic initialization |
| Memory Management | Default | Configurable |
| Performance | Good for small | Optimized for all sizes |

## Troubleshooting

**Problem**: Out of memory on large instances
**Solution**: Use `profile=:memory_efficient` or reduce `solution_pool_size`

**Problem**: No solution within time limit
**Solution**: Try `profile=:feasibility` with `aggressive_cuts=true`

**Problem**: Solution quality poor
**Solution**: Increase `time_limit`, use `profile=:optimality`, or decrease `mip_gap`

**Problem**: Very slow progress
**Solution**: Try different `branch_strategy` (:strong for small, :pseudo for large)

## References

- Gurobi Optimizer Reference Manual: https://www.gurobi.com/documentation/
- MIP Parameter Tuning Guide: https://www.gurobi.com/documentation/current/refman/mip_models.html

## License

Same as parent project.
