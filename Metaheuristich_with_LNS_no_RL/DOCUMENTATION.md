# VRP Grocery Solver - Module Documentation

## Overview
This document describes the modular structure of the VRP Grocery Solver with ALNS-style roulette wheel operator selection.

## Module Dependencies

```
main.jl
  ├─ config.jl                    (constants)
  ├─ types.jl                     (data structures)
  ├─ time_dependent.jl            (uses: config.jl)
  ├─ io.jl                        (uses: types.jl)
  ├─ operators_alns.jl            (uses: types.jl)
  ├─ route_eval.jl                (uses: types.jl, time_dependent.jl)
  ├─ initial_solution.jl          (uses: types.jl, route_eval.jl)
  ├─ local_search.jl              (uses: types.jl, route_eval.jl, operators_alns.jl)
  ├─ lns.jl                       (uses: types.jl, route_eval.jl, operators_alns.jl)
  ├─ vns.jl                       (uses: all above modules)
  ├─ validation.jl                (uses: types.jl, route_eval.jl)
  └─ visualization.jl             (uses: types.jl, route_eval.jl)
```

## Module Contents

### config.jl
- `TIME_LIMIT`: Maximum optimization time
- `RANDOM_SEED`: Random seed for reproducibility
- `K_NEIGHBORS`: Candidate list size
- `TIME_PERIODS`: Time period definitions
- `ARC_CATEGORIES_THRESHOLDS`: Distance category thresholds
- `TRAVEL_SPEED_MATRIX`: Speed by arc category and time period

### types.jl
- `Depot`: Depot data structure
- `Customer`: Customer data structure
- `Vehicle`: Vehicle configuration
- `VehicleType`: Vehicle type with capacity and costs
- `Route`: Mutable route representation

### time_dependent.jl
- `get_arc_category(distance)`: Classify distance into categories
- `get_time_period(time)`: Determine time period for given time
- `calculate_piecewise_travel_time(dist, departure_time)`: Compute travel time with time-dependent speeds

### io.jl
- `parse_grocery_file(path)`: Parse instance file into data structures
- `build_distance_matrix(instance)`: Build distance and time matrices
- `build_candidate_lists(instance, dist, k)`: Create k-nearest neighbor lists

### operators_alns.jl
- `OperatorWeights`: Mutable struct tracking operator weights and scores
- `init_operator_weights(operators)`: Initialize operator weights
- `select_operator_roulette(op_weights)`: Roulette wheel selection
- `update_operator_weights!(op_weights, operator, score)`: Update weights based on performance
- `select_candidate_for_simple(candidates, u_idx)`: Random candidate selection

### route_eval.jl
- `propagate_suffix(seq, start_idx, start_time, ...)`: Propagate time along route
- `evaluate_route(seq, instance, dist, vehicle)`: Check feasibility and compute cost
- `solution_cost(routes, instance)`: Calculate total solution cost (fixed + variable)

### initial_solution.jl
- `initial_solution_regret(instance, dist)`: Construct initial solution using regret-k heuristic

### local_search.jl
- `delta_relocate(route_a, ia, route_b, jb, ...)`: Evaluate relocate move
- `delta_swap(route_a, ia, route_b, jb, ...)`: Evaluate swap move
- `delta_2opt(route, i, k, ...)`: Evaluate 2-opt move
- `local_search_adaptive(routes, instance, dist, time_left, operator_order, candidates)`: Adaptive local search with operator ordering

### lns.jl
- `random_destroy(routes, num_remove, instance)`: Random customer removal
- `worst_destroy(routes, num_remove, instance, dist)`: Remove customers with lowest removal savings
- `related_destroy(routes, num_remove, instance, dist)`: Remove spatially related customers
- `shaw_destroy(routes, num_remove, instance, dist)`: Remove related customers (distance, time, demand)
- `remove_customers_from_routes!(routes, customer_indices, ...)`: Execute removal
- `greedy_repair!(routes, customer_ids, ...)`: Greedy insertion
- `regret_repair!(routes, customer_ids, ...; k)`: Regret-k insertion
- `lns_iteration(routes, instance, dist, destroy_weights, repair_weights, ...)`: Complete LNS iteration

### vns.jl
- `adaptive_vns(instance, dist, candidates; time_limit)`: Main VNS+LNS algorithm with ALNS-style operator adaptation

### validation.jl
- `validate_solution(instance, solution, dist)`: Check solution feasibility and completeness

### visualization.jl
- `plot_solution(instance, solution; out_path)`: Create visual plot of solution
- `display_solution_results(instance, best_sol, final_scores, elapsed)`: Print detailed solution summary

## Key Features

1. **Modular Design**: Each module has a single responsibility
2. **ALNS Operator Selection**: Roulette wheel selection with adaptive weights
3. **Time-Dependent Travel**: Piecewise travel time calculation
4. **Multi-Product Capacity**: Support for multiple product types
5. **Hybrid Algorithm**: Combines VNS and LNS operators
6. **Comprehensive Validation**: Route feasibility and customer coverage checks

## Usage Example

```julia
# Load all modules
include("main.jl")

# Customize parameters in config.jl or override:
const MY_TIME_LIMIT = 60.0

# Parse instance
instance = parse_grocery_file("path/to/instance.txt")
dist, _ = build_distance_matrix(instance)
candidates = build_candidate_lists(instance, dist, K_NEIGHBORS)

# Solve
best_sol, final_scores, unserved = adaptive_vns(instance, dist, candidates, time_limit=MY_TIME_LIMIT)

# Validate and visualize
is_valid = validate_solution(instance, best_sol, dist)
plot_solution(instance, best_sol, out_path="my_solution.png")
```

## Performance

Tested on `actual_instance1.txt` (10 customers, 2 vehicles):
- Initial solution: 96.47
- Final solution: 89.35 (7.4% improvement)
- Time: 41.6 seconds
- 185,492 iterations
- 1 VNS improvement, 1 LNS improvement

## Operator Statistics

After optimization, operator weights reflect performance:
- **VNS**: swap (12.43) > twoopt (3.85) > relocate (1.0)
- **Destroy**: worst (13.0) > related (12.97) > random (12.26) > shaw (11.17)
- **Repair**: regret3 (13.0) > regret2 (12.80) > greedy (11.57)

Higher weights indicate better performance and higher selection probability.
