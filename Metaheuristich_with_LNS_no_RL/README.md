# VRP Grocery Solver - Modular Library

This folder contains a modular implementation of the VRP Grocery Solver with ALNS-style operator selection.

## Structure

```
Metaheuristich_with_LNS_no_RL/
├── main.jl                     # Main entry point
├── src/
│   ├── config.jl              # Configuration constants
│   ├── types.jl               # Data structures (Depot, Customer, Vehicle, Route)
│   ├── time_dependent.jl      # Time-dependent travel calculations
│   ├── io.jl                  # File parsing and distance matrix building
│   ├── operators_alns.jl      # ALNS roulette wheel operator selection
│   ├── route_eval.jl          # Route evaluation and cost calculation
│   ├── initial_solution.jl    # Initial solution construction (regret heuristic)
│   ├── local_search.jl        # Local search operators (relocate, swap, 2-opt)
│   ├── lns.jl                 # LNS destroy/repair operators
│   ├── vns.jl                 # Main adaptive VNS algorithm
│   ├── validation.jl          # Solution validation
│   └── visualization.jl       # Plotting functions
└── README.md                   # This file
```

## Usage

Run the solver with:

```bash
julia main.jl
```

Or include it in another script:

```julia
include("main.jl")
```

## Configuration

Edit `src/config.jl` to modify:
- `TIME_LIMIT`: Maximum optimization time (default: 40s)
- `RANDOM_SEED`: Random seed for reproducibility
- `K_NEIGHBORS`: Number of nearest neighbors for candidate lists
- `TIME_PERIODS`: Time period definitions
- `TRAVEL_SPEED_MATRIX`: Speed matrix for time-dependent travel

## Input Data

The solver expects instance files in the `../data/` directory (relative to main.jl).
Update the `PATH` variable in `main.jl` to point to your instance file.

## Algorithm

The solver uses:
- **Hybrid VNS+LNS**: Variable Neighborhood Search with Large Neighborhood Search
- **ALNS-style operator selection**: Roulette wheel selection with adaptive weights
- **Operators**:
  - VNS: relocate, swap, 2-opt
  - Destroy: random, worst, related, shaw
  - Repair: greedy, regret-2, regret-3
- **Adaptive weights**: Operators are rewarded based on solution quality improvement

## Output

- Console output with optimization progress
- Final solution summary with route details
- Solution plot saved as `grocery_solution_heuristic.png`
- Solution validation results
