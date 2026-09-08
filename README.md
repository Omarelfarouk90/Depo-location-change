# VRP Grocery Solver — Antwerp

[![Julia ≥ 1.8](https://img.shields.io/badge/Julia-%E2%89%A51.8-9558B2?logo=julia)](https://julialang.org/downloads/)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

A research codebase for the **grocery delivery Vehicle Routing Problem (VRP)** in Antwerp, with time-dependent travel times, time windows, multiple depots and multiple vehicle types. The repo provides:

1. A **metaheuristic** based on Adaptive Large Neighborhood Search (ALNS) with a multi-armed-bandit operator selector (VNS + LNS).
2. A **non-RL baseline** metaheuristic with configurable operator-selection mode (`adaptive` / `uniform` / `round_robin`).
3. A **Gurobi-style exact MIP** solver (runs on the open-source HiGHS solver by default) with six optimization profiles and time-dependent arc costs.
4. A **statistical comparison framework** (paired t-tests, Wilcoxon, Cohen's d, power analysis, Bonferroni correction) for comparing operator-selection variants.
5. Utility scripts for OSRM-based realistic travel times and Folium-based map visualizations.

---

## Table of contents

1. [Quick start](#1-quick-start)
2. [Repository layout](#2-repository-layout)
3. [The three root-level entry points](#3-the-three-root-level-entry-points)
4. [Algorithm overview](#4-algorithm-overview)
5. [Solver modules reference](#5-solver-modules-reference)
6. [Configuration reference](#6-configuration-reference)
7. [Input data format](#7-input-data-format)
8. [Sample outputs](#8-sample-outputs)
9. [Outputs and artifacts](#9-outputs-and-artifacts)
10. [Statistical testing framework](#10-statistical-testing-framework)
11. [RL comparison and variants](#11-rl-comparison-and-variants)
12. [Map visualization with OSRM](#12-map-visualization-with-osrm)
13. [Other documentation in this repo](#13-other-documentation-in-this-repo)
14. [Troubleshooting and FAQ](#14-troubleshooting-and-faq)
15. [Reproducibility](#15-reproducibility)
16. [Citing this work](#16-citing-this-work)
17. [Contributing](#17-contributing)
18. [Funding acknowledgment](#18-funding-acknowledgment)

---

## 1. Quick start

### Prerequisites

- **Julia ≥ 1.8**
- The exact entry point uses **HiGHS** (open-source, no license). The `config_exact_optimized.jl` profile names are Gurobi-style for historical reasons, but the runtime solver is HiGHS. If you switch to Gurobi, most profile parameters (`MIPFocus`, `Cuts`, `VarBranch`, `Heuristics`, `RINS`, `SubMIPNodes`, `LazyConstraints`, `NodefileStart`, `GomoryPasses`, `CoverCuts`, `FlowCoverCuts`, `MIRCuts`, `CliqueCuts`, …) are honored; HiGHS silently ignores most of them.
- For OSRM / Folium visualization scripts (optional): Python 3 with `requests` and `folium`.
- A C++ build toolchain is **not** required — all solvers run on pure Julia or pure HiGHS.

### Install

```bash
git clone <your-repo-url>
cd Depo-location-change
julia --project=. -e 'using Pkg; Pkg.instantiate()'
```

`Pkg.instantiate()` installs the exact package versions pinned in `Manifest.toml` (Julia, HiGHS, JuMP, Plots, …). That's the whole setup — no C++ toolchain, no solver license needed.

<details>
<summary>Alternative: install packages manually into your global environment</summary>

```julia
using Pkg
Pkg.add(["DelimitedFiles","Random","Plots","StatsBase","DataStructures","Printf","JSON","JuMP","HiGHS","Dates","Statistics"])
```
</details>

### 30-second run

The repository ships with three self-contained entry points at the root. Each one parses an instance, runs the solver, prints a summary, and writes outputs to `artifacts/`. No additional configuration is required.

```bash
# 1) Metaheuristic with RL-guided operator selection
julia --project=. main_meta_with_LNS.jl

# 2) Metaheuristic without RL (ALNS with configurable operator selection)
julia --project=. main_meta_withoutRL.jl

# 3) Exact MIP solver (HiGHS, auto profile selection, warm start if available)
julia --project=. main_exact_optimized.jl
```

(`--project=.` activates the bundled environment. If you installed the packages globally instead, plain `julia main_meta_with_LNS.jl` works too.)

Each command writes a plot to `artifacts/grocery_solution_heuristic.png` (metaheuristics) and `artifacts/solution_output.json` (read by the exact solver for warm starting). To turn `solution_output.json` into an interactive map with **real road-network routes**, see [§12 Map visualization with OSRM](#12-map-visualization-with-osrm).

### Switching the input instance

The default instance file is hard-coded near the top of each entry point:

| Entry point | Default instance |
|---|---|
| `main_meta_with_LNS.jl` | `data/actual_instance21.txt` |
| `main_meta_withoutRL.jl` | `data/actual_instance16_centerpick.txt` |
| `main_exact_optimized.jl` | `data/actual_instance16.txt` |

To solve a different instance, edit the `PATH = joinpath(@__DIR__, "data", "actual_instance*.txt")` line at the top of the entry point. Instances available in `data/` are listed in [§7](#7-input-data-format).

### What you should see on stdout

`main_meta_with_LNS.jl`:

```
=== VRP Grocery Solver with Hybrid VNS+LNS and RL ===
Instance: actual_instance21.txt
Time limit: ∞ (disabled) | Max iterations: 5000
Insertion method: regret | Vehicle swap: on
Destroy operators: random, worst, related, shaw
Repair operators: greedy, regret2, regret3
Customers: <N>
Vehicles: <M>

Starting optimization...

=== Hybrid VNS+LNS with RL Finished ===
...
```

`main_meta_withoutRL.jl`:

```
=== VRP Grocery Solver with Uniform VNS+LNS (LNS) ===
Instance: actual_instance16_centerpick.txt
Time limit: ∞ (disabled) | Max iterations: 2000
...
Using Uniform Large Neighborhood Search (LNS)
Operators have constant probability of being selected
...
```

`main_exact_optimized.jl`:

```
🚀 VRP EXACT SOLVER - OPTIMIZED 🚀

📊 Analyzing instance...
   Customers: <N>
   Vehicles: <M>
   Depots: <D>

🎯 Selected profile: BALANCED (medium instance)
⏱️  Time limit: 8000s (133.3 min)

📂 Metaheuristic solution found — loading warm start...
```

After the run, the console prints final cost, number of routes, distance, time, solve time, and the MIP status.

---

## 2. Repository layout

```
.
├── main_meta_with_LNS.jl            # Root entry: LNS metaheuristic with RL bandit
├── main_meta_withoutRL.jl           # Root entry: LNS metaheuristic, no RL
├── main_exact_optimized.jl         # Root entry: HiGHS exact solver
├── Project.toml / Manifest.toml     # Pinned Julia environment (Pkg.instantiate)
├── CITATION.cff / LICENSE / README.md / .gitignore
│
├── Metaheuristic_with_LNS+RL/      # Source for main_meta_with_LNS.jl
│   ├── config.jl                   # Constants (TIME_LIMIT, MAX_ITERATIONS, ...)
│   ├── structures.jl               # Data structures
│   ├── travel_time.jl              # Time-dependent travel time
│   ├── parsing.jl                  # Instance parser
│   ├── preprocessing.jl           # Distance matrix, candidate lists
│   ├── rl_bandit.jl                # Multi-armed bandit for operator selection
│   ├── operators.jl                # VNS operators
│   ├── lns_operators.jl           # LNS destroy / repair operators
│   ├── local_search.jl             # Local search
│   ├── adaptive_vns.jl             # Main adaptive VNS+LNS loop
│   └── validation_plot.jl          # Solution validation and plotting
│
├── Metaheursitc_withoutRL/         # Source for main_meta_withoutRL.jl
│   ├── config_norl.jl              # Constants (ADAPTIVE_MODE, OPERATOR_MODE, ...)
│   ├── time_dependent_config_norl.jl
│   ├── tdcalc_norl.jl
│   ├── structures_norl.jl
│   ├── parcing_norl.jl
│   ├── preprocessing_norl.jl
│   ├── operators_norl.jl
│   ├── lns_operators_norl.jl
│   ├── avns_norl.jl                # adaptive_vns for the no-RL variant
│   └── validation_plot_norl.jl
│
├── Metaheuristic/                  # Older single metaheuristic (no LNS) — kept for reference
│
├── Metaheuristich_with_LNS_no_RL/  # Alternative modular re-org (no RL)
│   ├── main.jl
│   └── src/                        # Split into config.jl, types.jl, time_dependent.jl, ...
│
├── Exact solver/                   # Basic exact solver (no profiles) — kept for reference
│
├── Exact solver optimized/          # Source for main_exact_optimized.jl
│   ├── struct_exact.jl
│   ├── parsing_exact.jl
│   ├── timetravel_exact.jl
│   ├── config_exact_optimized.jl   # Six Gurobi-style profiles
│   ├── model_exact_optimized.jl   # solve_vrp_optimized, load_warm_start_from_json
│   ├── model_exact_gurobi.jl      # Gurobi-specific model variant
│   └── gurobi.lic
│
├── Statistical_Analysis/
│   ├── Scripts/                    # statistical_experiment.jl, statistical_analysis.jl,
│   │                              # plot_statistical_results.jl, comprehensive_analysis.jl
│   ├── Data/ / Plots/ / Results/
│   └── ...
│
├── data/                           # All instance files
│   ├── actual_instance1.txt ... actual_instance26.txt
│   ├── actual_instance_pick*.txt
│   ├── Actual_instance_oneside.txt / Actual_instance_rightbank_only.txt
│   ├── actual_instance*_osrm.txt  # OSRM-routed variants
│   ├── backups_before_osrm_fix/   # Pre-OSRM-fix backups
│   ├── generate_instance_*.py     # Instance generator scripts
│   ├── add_depot_costs.py
│   └── visualize_rightbank_locations.py
│
├── scripts/
│   ├── python/                    # analyze_instances.py, visualize_instance16_folium.py,
│   │                              # update_instance_with_osrm.py, quick_visualize.py, etc.
│   └── shell/                    # batch_run_solvers.sh, check_progress*.sh, monitor_experiment.sh
│
├── tests/                         # Test and utility scripts
│   ├── pilot_test.jl             # Minimal end-to-end smoke test
│   ├── test_quick.jl
│   ├── test_depot_choice.jl
│   ├── comprehensive_analysis.jl
│   ├── plot_statistical_results.jl
│   ├── run_instance1_test.jl
│   ├── exact_optimized.jl
│   ├── main_meta.jl
│   ├── main_exact.jl
│   ├── main_exact_gurobi.jl
│   ├── main_meta_with_lnsandvehicle.jl
│   └── ...
│
├── experiment_results/
│   └── consolidated/              # All experiment output directories
│       ├── experiment_results/   # Main ALNS comparison results
│       ├── experiment_results_batched/
│       ├── experiment_results_direct/
│       └── experiment_results_rl_comparison/
│
├── artifacts/                     # Generated outputs
│   ├── logs/                     # *.log files from solver runs
│   ├── outputs/                  # Text output files
│   ├── grocery_solution_heuristic.png
│   ├── grocery_solution_with_vehicle_exploration.png
│   ├── solution_output.json      # Metaheuristic output (warm start for exact)
│   ├── osrm_route_cache.json
│   ├── instance*_real_routes_map.html / instance*_realistic_routes_map.html
│   ├── antwerp_map.html
│   ├── inst16_html.png / inst16_realistic_html.png
│   ├── vrp_map_actual_instance*.html
│   ├── Collection of metaheuristic dataset for operator scores
│   ├── Test statistics.txt
│   └── VRPGrocerySolver*.class   # Legacy Java class files
│
├── docs/                         # Topic-specific documentation
│   ├── README.md                 # This file
│   ├── STATISTICAL_TESTING_README.md
│   ├── QUICK_REFERENCE.md
│   ├── IMPLEMENTATION_SUMMARY.md
│   ├── RL_COMPARISON_GUIDE.md
│   ├── RL_COMPARISON_FINAL_RESULTS.txt
│   ├── AUTO_VISUALIZATION_GUIDE.md
│   ├── OSRM_FIX_SUMMARY.md
│   ├── DEPOT_CAPACITY_IMPLEMENTATION.md
│   ├── DEPOT_COST_IMPLEMENTATION.md
│   ├── CUTTING_PLANES_OPTIMIZATION.md
│   ├── GUROBI_RESULTS_SUMMARY.md
│   ├── WHY_EXACT_SOLVER_FAILS_LARGE_INSTANCES.md
│   ├── ISSUES_FIXED.md
│   ├── LNS_INTEGRATION_SUMMARY.md
│   ├── RIGHT_BANK_INSTANCE_SUMMARY.md
│   ├── exact_solver_README.md
│   ├── metaheuristich_noRL_README.md
│   ├── metaheuristich_noRL_DOCUMENTATION.md
│   ├── statistical_analysis_README.md
│   └── norl_visualization_README.md
│
└── Graphics/
    ├── FWO.png
    └── VLAIO.png
```

---

## 3. The three root-level entry points

### 3.1 `main_meta_with_LNS.jl` — LNS metaheuristic with RL

**What it is.** The primary metaheuristic. Combines Variable Neighborhood Search (relocate, swap, 2-opt) with Large Neighborhood Search (destroy: random / worst / related / shaw; repair: greedy / regret-2 / regret-3) and uses a **multi-armed bandit** to learn which operator to pick at each iteration. Includes cross-vehicle exploration (swap customers between vehicles) and time-dependent travel.

**How to run.**

```bash
julia --project=. main_meta_with_LNS.jl
```

**Under the hood.** Includes (in this order) from `Metaheuristic_with_LNS+RL/`:

```julia
include(joinpath(@__DIR__, "Metaheuristic_with_LNS+RL", "config.jl"))
include(joinpath(@__DIR__, "Metaheuristic_with_LNS+RL", "structures.jl"))
include(joinpath(@__DIR__, "Metaheuristic_with_LNS+RL", "travel_time.jl"))
include(joinpath(@__DIR__, "Metaheuristic_with_LNS+RL", "parsing.jl"))
include(joinpath(@__DIR__, "Metaheuristic_with_LNS+RL", "preprocessing.jl"))
include(joinpath(@__DIR__, "Metaheuristic_with_LNS+RL", "rl_bandit.jl"))
include(joinpath(@__DIR__, "Metaheuristic_with_LNS+RL", "operators.jl"))
include(joinpath(@__DIR__, "Metaheuristic_with_LNS+RL", "lns_operators.jl"))
include(joinpath(@__DIR__, "Metaheuristic_with_LNS+RL", "local_search.jl"))
include(joinpath(@__DIR__, "Metaheuristic_with_LNS+RL", "adaptive_vns.jl"))
include(joinpath(@__DIR__, "Metaheuristic_with_LNS+RL", "validation_plot.jl"))
```

**Key configuration** (in `Metaheuristic_with_LNS+RL/config.jl`):

| Constant | Default | Meaning |
|---|---|---|
| `TIME_LIMIT` | `Inf` | Wall-clock cap (disabled by default; iterations control the run). |
| `MAX_ITERATIONS` | `5000` | Hard cap on iterations. |
| `RANDOM_SEED` | `1800` | Reproducibility. |
| `K_NEIGHBORS` | `3` | Candidate-list size. |
| `BANDIT_EPSILON` | `0.35` | ε-greedy exploration rate. |
| `BANDIT_ALPHA` | `0.15` | Bandit learning rate. |
| `BANDIT_TRIES` | `10` | Bandit initialization trials. |
| `VEHICLE_SWAP_PROBABILITY` | `0.40` | Probability of cross-vehicle swap in the VNS shake. |
| `VEHICLE_REASSIGNMENT_FREQ` | `50` | Iterations between vehicle-type reassignments. |
| `LNS_DESTROY_PCT_MIN` / `MAX` | `0.15` / `0.50` | Fraction of customers removed by LNS. |
| `INITIAL_INSERTION_METHOD` | `"regret"` | `"greedy"` or `"regret"`. |
| `ENABLE_VEHICLE_SWAP` | `true` | Toggle cross-vehicle moves. |
| `ACTIVE_DESTROY_OPERATORS` | `["random","worst","related","shaw"]` | Subset available to the bandit. |
| `ACTIVE_REPAIR_OPERATORS` | `["greedy","regret2","regret3"]` | Subset available to the bandit. |
| `TIME_PERIODS` | 3 periods | Time-of-day segmentation for travel-speed lookup. |
| `TRAVEL_SPEED_MATRIX` | 3×3 matrix | Speed (min/unit) per (arc-category, time-period). |

The time-dependent travel uses the Ichoua et al. (2003) piecewise approach: the matrix above is consulted at each arc traversal based on the current time and arc length.

**Outputs.** Plot at `artifacts/grocery_solution_heuristic.png`, plus `artifacts/solution_output.json` containing the per-route sequences, costs, periods, vehicle ids, and total cost (consumed by the exact solver as a warm start).

### 3.2 `main_meta_withoutRL.jl` — LNS metaheuristic, no RL

**What it is.** Same algorithmic skeleton as §3.1 (VNS + LNS + vehicle exploration + time-dependent travel), but **without** the multi-armed bandit. The selection mode is controlled by a single constant. This script is what the statistical testing framework uses to run fair comparisons between adaptive, uniform, and round-robin operator selection.

**How to run.**

```bash
julia --project=. main_meta_withoutRL.jl
```

**Under the hood.** Includes from `Metaheursitc_withoutRL/` (note the folder name has a typo — "Metaheursitc", not "Metaheuristic"):

```julia
include(joinpath(@__DIR__, "Metaheursitc_withoutRL","config_norl.jl"))
include(joinpath(@__DIR__, "Metaheursitc_withoutRL","time_dependent_config_norl.jl"))
include(joinpath(@__DIR__, "Metaheursitc_withoutRL","tdcalc_norl.jl"))
include(joinpath(@__DIR__, "Metaheursitc_withoutRL","structures_norl.jl"))
include(joinpath(@__DIR__, "Metaheursitc_withoutRL","parcing_norl.jl"))
include(joinpath(@__DIR__, "Metaheursitc_withoutRL","preprocessing_norl.jl"))
include(joinpath(@__DIR__, "Metaheursitc_withoutRL","operators_norl.jl"))
include(joinpath(@__DIR__, "Metaheursitc_withoutRL","lns_operators_norl.jl"))
include(joinpath(@__DIR__, "Metaheursitc_withoutRL","avns_norl.jl"))
include(joinpath(@__DIR__, "Metaheursitc_withoutRL","validation_plot_norl.jl"))
```

**Key configuration** (in `Metaheursitc_withoutRL/config_norl.jl`):

| Constant | Default | Meaning |
|---|---|---|
| `TIME_LIMIT` | `Inf` | Wall-clock cap (disabled by default). |
| `MAX_ITERATIONS` | `2000` | Hard cap on iterations. |
| `RANDOM_SEED` | `1400` | Reproducibility. |
| `K_NEIGHBORS` | `12` | Candidate-list size. |
| `ADAPTIVE_MODE` | `"uniform"` | One of `"adaptive"` (ALNS scoring), `"uniform"` (random), `"round_robin"` (sequential). |
| `OPERATOR_MODE` | `"VNS_LNS"` | `"VNS"`, `"LNS"`, or `"VNS_LNS"`. |
| `VNS_LNS_RATIO` | `(1,1)` | VNS-vs-LNS iteration ratio. |
| `VNS_OPERATORS` | `["twoopt","swap","relocate"]` | Subset of VNS moves. |
| `LNS_DESTROY_OPERATORS` | `["random","worst","related","shaw"]` | Subset of destroy operators. |
| `LNS_REPAIR_OPERATORS` | `["greedy","regret2","regret3"]` | Subset of repair operators. |
| `LNS_DESTROY_PCT_MIN` / `MAX` | `0.45` / `0.75` | Fraction of customers removed. |
| `ENABLE_SHAKING` | `true` | Whether the VNS shake phase runs. |
| `ENABLE_VEHICLE_EXPLORATION` | `true` | Cross-vehicle moves. |
| `VEHICLE_SWAP_PROBABILITY` | `0.95` | Cross-vehicle swap probability. |
| `ENABLE_VEHICLE_REASSIGNMENT` | `true` | Periodic vehicle-type reassignment. |
| `VEHICLE_REASSIGNMENT_FREQ` | `10` | Iterations between reassignments. |
| `INITIAL_SOLUTION_METHOD` | `"greedy"` | `"greedy"` or `"regret"`. |

**When to use which `ADAPTIVE_MODE`.**

- `"adaptive"` — ALNS-style scoring with roulette-wheel selection. The "intelligent" baseline.
- `"uniform"` — Pure random. The "no learning" baseline. Use this for the strictest fairness check.
- `"round_robin"` — Sequential deterministic. The "structured but non-adaptive" baseline.

The statistical framework (`docs/STATISTICAL_TESTING_README.md`) automatically switches this constant between runs.

**Outputs.** Same as §3.1: plot at `artifacts/grocery_solution_heuristic.png`, plus `artifacts/solution_output.json` for warm starting the exact solver.

### 3.3 `main_exact_optimized.jl` — Exact MIP solver

**What it is.** A Mixed-Integer Programming formulation of the same VRP, with time-dependent arc costs, multi-depot and multi-vehicle-type support, and six HiGHS/Gurobi optimization profiles. The bundled entry point uses **HiGHS** (open-source, no license required). The profile names (`Balanced`, `Feasibility`, `Optimality`, `LargeScale`, `Hybrid`, `Memory`) and parameters were originally written for Gurobi and remain compatible with it; HiGHS accepts a subset and silently ignores the rest.

**How to run.**

```bash
julia --project=. main_exact_optimized.jl
```

**Under the hood.** Includes from `Exact solver optimized/`:

```julia
include(joinpath(@__DIR__, "Exact solver optimized", "struct_exact.jl"))
include(joinpath(@__DIR__, "Exact solver optimized", "parsing_exact.jl"))
include(joinpath(@__DIR__, "Exact solver optimized", "timetravel_exact.jl"))
include(joinpath(@__DIR__, "Exact solver optimized", "config_exact_optimized.jl"))
include(joinpath(@__DIR__, "Exact solver optimized", "model_exact_optimized.jl"))
```

**Auto-selected profile and time limit.** The entry point inspects the instance and picks a profile + time budget based on the number of customers:

| Customers | Profile | Time limit (s) |
|---|---|---|
| ≤ 15 | `:optimality` | 600 |
| 16 – 30 | `:balanced` | 1800 |
| 31 – 50 | `:largescale` | 3600 |
| > 50 | `:hybrid` | 7200 |

**Warm start.** If `artifacts/solution_output.json` exists, the exact solver loads it via `load_warm_start_from_json(...)` and passes it as `warm_start_solution=...` to `solve_vrp_optimized(...)`. This typically accelerates the exact solver considerably. The file is produced automatically by either `main_meta_with_LNS.jl` or `main_meta_withoutRL.jl`.

**Public function** (for programmatic use):

```julia
solution = solve_vrp_optimized(
    instance_path;
    time_limit_sec   = 3600,
    profile          = :balanced,        # :balanced, :feasibility, :optimality, :largescale, :hybrid, :memory
    aggressive_cuts  = true,
    branch_strategy  = :pseudo,           # :pseudo, :strong, :auto
    enable_callbacks = false,             # lazy constraint callbacks
    solution_pool_size = 10,
    mip_gap          = 0.01,            # 1% gap
    warm_start_solution = nothing       # or the dict returned by load_warm_start_from_json
)
```

**Profiles** (in `Exact solver optimized/config_exact_optimized.jl`):

| Profile | Symbol | When to use |
|---|---|---|
| Balanced | `:balanced` | Medium instances (10–50 customers), general use. |
| Feasibility | `:feasibility` | Find any feasible solution quickly. Aggressive RINS, large SubMIPNodes. |
| Optimality | `:optimality` | Small instances where proving optimality matters. 0.1% gap. |
| LargeScale | `:largescale` | 50+ customers. Disk-backed node files, 10-solution cap. |
| Hybrid | `:hybrid` | Lazy constraints enabled (`LazyConstraints=1`). |
| Memory | `:memory` | Single thread, conservative presolve, no cuts. |

**Outputs.** No file is written by this entry point; the solution is returned in memory and printed to stdout. To save a result, call `solve_vrp_optimized` from a custom script.

---

## 4. Algorithm overview

### Problem

Given a set of depots, a set of customers (each with multi-product demand, time windows, and a service time), a fleet of vehicles of multiple types (each type with a capacity profile, a per-product capacity, a fixed activation cost, and a per-distance / per-time variable cost), and a time-dependent travel-speed function over the road network of Antwerp, find the minimum-cost set of vehicle routes that:

- start and end at a depot (possibly different for the same route),
- respect the time window of each customer,
- respect the multi-product capacity of each vehicle,
- serve every customer at most once, and
- complete within the operational horizon (split into three time periods — morning rush, mid-day, evening rush — with piecewise-constant travel speeds).

### Metaheuristic (both §3.1 and §3.2)

- **Initial solution.** Greedy insertion or regret-k insertion (configured). All customers are placed on routes that depart from the same depot (single-depot start).
- **Adaptive VNS+LNS loop.** At each iteration, the algorithm picks a neighborhood from a pool of *destroy* operators (random, worst, related, shaw), a *repair* operator (greedy, regret-2, regret-3), and possibly a VNS move (relocate, swap, 2-opt). The combined cost after a local search is compared to the current best; the operator is rewarded/penalized based on the improvement.
- **Operator selection.**
  - In `main_meta_with_LNS.jl`: an **ε-greedy multi-armed bandit** (each operator is an arm) with learning rate `BANDIT_ALPHA` and exploration rate `BANDIT_EPSILON`.
  - In `main_meta_withoutRL.jl`: a configurable mode (`"adaptive"`, `"uniform"`, or `"round_robin"`) implemented in `Metaheursitc_withoutRL/avns_norl.jl`.
- **Vehicle exploration.** With probability `VEHICLE_SWAP_PROBABILITY`, the shake phase swaps customers between routes of *different* vehicles. Every `VEHICLE_REASSIGNMENT_FREQ` iterations, the algorithm considers reassigning customers to a different vehicle type.
- **Time-dependent travel.** Travel time on arc `(i,j)` is computed from `TRAVEL_SPEED_MATRIX[arc_category, time_period]`, where the arc category is determined by `ARC_CATEGORIES_THRESHOLDS` and the time period is determined by the arrival time at `i`.
- **Stopping.** First of `TIME_LIMIT` or `MAX_ITERATIONS` to be hit. Both default to "never" (Inf / 5000 iters for the RL script, 2000 for the no-RL script).

### Exact MIP (main_exact_optimized.jl)

- Time-dependent arc costs are precomputed using the same Ichoua et al. (2003) piecewise formulation.
- Variables encode (vehicle, depot, period) → route assignments plus binary arc-use variables.
- Constraints: flow conservation, vehicle capacity, time windows, period assignment, depot continuity.
- Cutting planes: standard MIP cuts plus optional clique / cover / flow-cover / MIR / network / Gomory cuts (configurable per profile).
- Solution method: branch-and-cut, with optional warm start from a metaheuristic solution.

### Variants

- `Metaheuristich_with_LNS_no_RL/` — a parallel modular re-organization of the no-RL stack, with its own README and documentation in `docs/metaheuristich_noRL_README.md` and `docs/metaheuristich_noRL_DOCUMENTATION.md`. Functionally similar to `Metaheursitc_withoutRL/`.
- `Metaheuristic/` — older single-stack metaheuristic (no LNS). Kept for reference.
- `Exact solver/` — the basic exact solver without the six-profile machinery.

---

## 5. Solver modules reference

This section lists the public functions each module contributes. Names are taken verbatim from the source. Internal helpers are omitted.

### 5.1 `Metaheuristic_with_LNS+RL/` (used by §3.1)

| Module | Public names |
|---|---|
| `config.jl` | `TIME_LIMIT`, `RANDOM_SEED`, `K_NEIGHBORS`, `BANDIT_EPSILON`, `BANDIT_ALPHA`, `BANDIT_TRIES`, `VEHICLE_SWAP_PROBABILITY`, `VEHICLE_REASSIGNMENT_FREQ`, `LNS_DESTROY_PCT_MIN`, `LNS_DESTROY_PCT_MAX`, `MAX_ITERATIONS`, `INITIAL_INSERTION_METHOD`, `ENABLE_VEHICLE_SWAP`, `ACTIVE_DESTROY_OPERATORS`, `ACTIVE_REPAIR_OPERATORS`, `TIME_PERIODS`, `ARC_CATEGORIES_THRESHOLDS`, `TRAVEL_SPEED_MATRIX` |
| `structures.jl` | Data structures for depots, customers, vehicles, routes. |
| `travel_time.jl` | Time-dependent travel time calculations. |
| `parsing.jl` | `parse_grocery_file` |
| `preprocessing.jl` | `build_distance_matrix`, `build_candidate_lists` |
| `rl_bandit.jl` | Multi-armed bandit operator selector. |
| `operators.jl` | VNS operators. |
| `lns_operators.jl` | LNS destroy and repair operators. |
| `local_search.jl` | Local search. |
| `adaptive_vns.jl` | `adaptive_vns` (main loop). |
| `validation_plot.jl` | `validate_solution`, `plot_solution`, `display_solution_results`. |

### 5.2 `Metaheursitc_withoutRL/` (used by §3.2)

| Module | Public names |
|---|---|
| `config_norl.jl` | `TIME_LIMIT`, `RANDOM_SEED`, `K_NEIGHBORS`, `MAX_ITERATIONS`, `ADAPTIVE_MODE`, `OPERATOR_MODE`, `VNS_LNS_RATIO`, `VNS_OPERATORS`, `LNS_DESTROY_OPERATORS`, `LNS_REPAIR_OPERATORS`, `LNS_DESTROY_PCT_MIN`, `LNS_DESTROY_PCT_MAX`, `ENABLE_SHAKING`, `ENABLE_VEHICLE_EXPLORATION`, `VEHICLE_SWAP_PROBABILITY`, `ENABLE_VEHICLE_REASSIGNMENT`, `VEHICLE_REASSIGNMENT_FREQ`, `INITIAL_SOLUTION_METHOD`. |
| `time_dependent_config_norl.jl` | Time-period definitions. |
| `tdcalc_norl.jl` | Time-dependent travel time. |
| `structures_norl.jl` | Data structures. |
| `parcing_norl.jl` | `parse_grocery_file` |
| `preprocessing_norl.jl` | `build_distance_matrix`, `build_candidate_lists` |
| `operators_norl.jl` | VNS operators. |
| `lns_operators_norl.jl` | LNS destroy / repair operators. |
| `avns_norl.jl` | `adaptive_vns` (with mode-aware selection). |
| `validation_plot_norl.jl` | `validate_solution`, `plot_solution`, `display_solution_results`. |

### 5.3 `Exact solver optimized/` (used by §3.3)

| Module | Public names |
|---|---|
| `struct_exact.jl` | Data structures. |
| `parsing_exact.jl` | `parse_instance` |
| `timetravel_exact.jl` | Time-dependent travel time. |
| `config_exact_optimized.jl` | `TIME_PERIODS`, `FINAL_PERIOD_END`, `ARC_CATEGORIES_THRESHOLDS`, `TRAVEL_SPEED_MATRIX`, `GurobiProfile`, `BALANCED_PROFILE`, `FEASIBILITY_PROFILE`, `OPTIMALITY_PROFILE`, `LARGESCALE_PROFILE`, `HYBRID_PROFILE`, `MEMORY_EFFICIENT_PROFILE`, `OPTIMIZATION_PROFILES`, `get_profile`, `apply_profile!`, `configure_cuts!`, `configure_branching!` |
| `model_exact_optimized.jl` | `solve_vrp_optimized`, `load_warm_start_from_json` |

For module-level details in the parallel `Metaheuristich_with_LNS_no_RL/` re-organization, see `docs/metaheuristich_noRL_DOCUMENTATION.md`.

---

## 6. Configuration reference

All run-time parameters live in one of the three config files:

- `Metaheuristic_with_LNS+RL/config.jl` — for `main_meta_with_LNS.jl`.
- `Metaheursitc_withoutRL/config_norl.jl` — for `main_meta_withoutRL.jl`.
- `Exact solver optimized/config_exact_optimized.jl` — for `main_exact_optimized.jl`.

The three files share a few common concepts:

- **Time-dependent travel** uses the same Ichoua et al. (2003) piecewise formulation: arc category (short / medium / long) and time period (3 of them) jointly index a speed. Both metaheuristic configs and the exact config define `TIME_PERIODS`, `ARC_CATEGORIES_THRESHOLDS`, and `TRAVEL_SPEED_MATRIX` with consistent defaults.
- **`K_NEIGHBORS`** is the candidate-list size used by the local search to restrict neighbor exploration. Smaller = more diverse candidates, larger = closer-looking neighbors.
- **Random seed** (`RANDOM_SEED`) is set at config-load time via `Random.seed!(...)`. Re-running the same entry point with the same config and instance reproduces the run.

For the exact solver, the additional layer is the **profile** (see §3.3). Profiles are mutually exclusive: pick one and pass its symbol to `solve_vrp_optimized`.

To use the **Gurobi** solver instead of HiGHS, swap the `using JuMP, HiGHS, ...` line in `main_exact_optimized.jl` for `using JuMP, Gurobi` and ensure your Gurobi license is in place (a sample `gurobi.lic` already lives in `Exact solver optimized/`). The profile parameters translate to Gurobi attributes; HiGHS recognizes a subset and silently ignores the rest.

---

## 7. Input data format

Instances are plain-text files in `data/`. They describe depots, customers, vehicle types, and vehicles. The parser is `parse_grocery_file` in `Metaheuristic_with_LNS+RL/parsing.jl` (and `Metaheursitc_withoutRL/parcing_norl.jl` for the no-RL variant) and `parse_instance` in `Exact solver optimized/parsing_exact.jl`.

The `data/` directory contains:

- `actual_instance1.txt` through `actual_instance26.txt` — 26 main instances.
- `actual_instance16_centerpick.txt`, `actual_instance16_centerpick_osrm.txt` — depot-relocation variants of instance 16.
- `actual_instance17_with_osrm_distances.txt`, `actual_instance17_without OSRM.txt`, `actual_instance*_osrm.txt` — instances whose arc distances have been recomputed via OSRM (see `docs/OSRM_FIX_SUMMARY.md`).
- `actual_instance1_depochoice.txt`, `actual_instance1_depochoice2.txt`, `actual_instance1_limittw.txt` — instance 1 with multi-depot choice and tighter time windows.
- `actual_instance_pick.txt`, `actual_instance_pick_m.txt`, `actual_instance_pick_nm.txt` — "pickup-only" variants.
- `Actual_instance_oneside.txt`, `Actual_instance_rightbank_only.txt` — geographic-restricted instances (right bank of the Scheldt only).
- `Actual_instance_oneside_BACKUP.txt` — backup of the one-side instance.
- Instance generator scripts: `generate_instance_*.py`, `convert_instance_format.py`, `add_depot_costs.py`, `visualize_rightbank_locations.py`, etc.
- `backups_before_osrm_fix/` — pre-OSRM-fix backups of selected instances.
- `rightbank_locations_map.html` — visualization of right-bank locations.

For an overview of the right-bank restriction, see `docs/RIGHT_BANK_INSTANCE_SUMMARY.md`.

To add a new instance, drop a new file in `data/` and change the `PATH` constant in the entry point you want to use.

---

## 8. Sample outputs

Interactive Folium maps are generated to visualize VRP solutions on real road networks. Below are sample outputs from Instance 16:

### `instance16_real_routes_map.html`

[![Instance 16 Real Routes Map](artifacts/inst16_html.png)](artifacts/instance16_real_routes_map.html)

Interactive map showing Instance 16 solution with:
- **2 depots** (green warehouse icons)
- **30 customers** (blue dots, with Customer 16 highlighted in red star)
- **3 vehicle routes** with animated real road routes from OSRM:
  - **Route 1** (red): Vehicle 104, Period 1, Cost: 21.73
  - **Route 2** (blue): Vehicle 105, Period 2, Cost: 11.64
  - **Route 3** (green): Vehicle 102, Period 2, Cost: 12.78
- Layer controls for CartoDB Positron, OpenStreetMap, and Dark Mode tiles
- Animated ant-path routes showing actual road network paths

**To generate your own maps:** See [§12 Map visualization with OSRM](#12-map-visualization-with-osrm).

---

## 9. Outputs and artifacts

After a metaheuristic run, outputs are written to `artifacts/`:

| File | Source | Contents |
|---|---|---|
| `artifacts/grocery_solution_heuristic.png` | `plot_solution(...)` | Visualization of the best routes found. |
| `artifacts/solution_output.json` | `save_solution_json(...)` in `Metaheuristic_with_LNS+RL/validation_plot.jl` (§3.1) and `Metaheursitc_withoutRL/validation_plot_norl.jl` (§3.2) | Per-route cost, period, sequence, vehicle id; plus `total_cost`. Consumed by the exact solver as a warm start. |
| `artifacts/logs/` | Solver log files | Per-instance solver logs. |
| `artifacts/outputs/` | Text outputs | Output text files from solver runs. |

JSON schema (matches `artifacts/solution_output.json`):

```json
{
  "num_routes": 3,
  "routes": [
    {
      "cost": 21.73,
      "period": 1,
      "route_num": 1,
      "sequence": [1, 18, 4, ..., 25, 1],
      "vehicle_id": 104
    }
  ],
  "total_cost": 354.15
}
```

After an exact-solver run there is no on-disk artifact by default — the result is printed to stdout and returned in memory.

Other artifacts that may appear:

- `artifacts/grocery_solution_with_vehicle_exploration.png` — alternative plot emphasizing vehicle swaps.
- `artifacts/*_real_routes_map.html`, `artifacts/*_realistic_routes_map.html` — Folium maps produced by the Python visualization scripts. **See [§12](#12-map-visualization-with-osrm) for how to generate them.**
- `experiment_results/consolidated/` — outputs of the statistical framework (JSON results, summary text, plots, logs).

---

## 10. Statistical testing framework

The framework compares operator-selection variants rigorously. It runs each (instance, variant, replication) combination, then computes:

- Paired t-test (parametric)
- Wilcoxon signed-rank test (non-parametric, primary)
- Cohen's d (effect size)
- Statistical power
- Bonferroni correction (for multiple comparisons)

**Entry points** (in `Statistical_Analysis/Scripts/` — each is a library file; include it and call the entry function):

```bash
# 1) Run experiments (edit run_default_experiment() in the script to choose instances/variants)
julia --project=. -e 'include("Statistical_Analysis/Scripts/statistical_experiment.jl"); run_default_experiment()'

# 2) Analyze an existing results file (t-tests, Wilcoxon, Cohen's d, power, Bonferroni)
julia --project=. -e 'include("Statistical_Analysis/Scripts/statistical_analysis.jl"); analyze_experiment_results()'

# 3) Generate plots (boxplots, convergence curves, significance matrices)
julia --project=. -e 'include("Statistical_Analysis/Scripts/plot_statistical_results.jl"); visualize_experiment_results()'
```

**Quick validation** (5–10 minutes):

```bash
julia --project=. tests/pilot_test.jl
```

**Decision rule** (adaptive is significantly better only if **all** hold):

1. Wilcoxon p-value < 0.05
2. |Cohen's d| ≥ 0.5 (medium effect)
3. Power ≥ 0.80
4. Survives Bonferroni correction

**Full user guide:** `docs/STATISTICAL_TESTING_README.md`
**One-page cheat sheet:** `docs/QUICK_REFERENCE.md`
**What was built and how:** `docs/IMPLEMENTATION_SUMMARY.md`

---

## 11. RL comparison and variants

The `Metaheuristic_with_LNS+RL/` stack replaces the static operator-selection logic of the no-RL variant with a **multi-armed bandit** (ε-greedy Q-learning) that adapts to which destroy/repair operators perform best during the run.

For the experimental setup that compares the RL variant against adaptive / uniform / round-robin baselines, see `docs/RL_COMPARISON_GUIDE.md`. The high-level outcome is summarized in `docs/RL_COMPARISON_FINAL_RESULTS.txt`.

To run the RL variant standalone, use the §3.1 entry point. To reproduce the statistical comparison, use the pipeline in §10 with the variant list `["ALNS_adaptive", "ALNS_uniform", "ALNS_round_robin", "RL_Bandit"]`.

---

## 12. Map visualization with OSRM

The Julia solvers produce a static PNG (`artifacts/grocery_solution_heuristic.png`) and a JSON file (`artifacts/solution_output.json`). To turn those into an **interactive map with real road-network routes** (rather than straight-line segments), the repo ships a Python + Folium toolchain that talks to the public **OSRM** (Open Source Routing Machine) demo server.

There are two stages: (a) optionally **regenerate the instance with OSRM-based distances** so the solver itself sees real travel times, and (b) **render a Folium HTML map** of the resulting routes.

### 12.1 Prerequisites

```bash
pip install folium requests
```

`folium.plugins.AntPath` (animated dashed routes) is included in the standard `folium` package; no extra install is needed.

You also need network access to the public OSRM endpoint:

- Endpoint: `http://router.project-osrm.org`
- Profile used by default: `driving` (cars)
- Public rate limit: ~1 request/second, ≤100 coordinates per request
- For large instances or heavy use, **run a local OSRM server** at `http://localhost:5000` (a faster, unlimited alternative). See the `osrm` Docker images and `docs/OSRM_FIX_SUMMARY.md` for the local setup that was used in this project.

### 12.2 End-to-end workflow (recommended)

```bash
# 1. (Optional) Replace the instance's distance matrix with real road distances
python scripts/python/update_instance_with_osrm.py
# → reads data/actual_instance*.txt, calls OSRM /table, writes *_osrm.txt

# 2. Run the metaheuristic. It writes artifacts/grocery_solution_heuristic.png AND artifacts/solution_output.json
julia --project=. main_meta_withoutRL.jl    # or main_meta_with_LNS.jl

# 3. Render the interactive map
python scripts/python/visualize_instance16_folium.py
# → writes artifacts/instance16_realistic_routes_map.html
```

Open the resulting `.html` in a browser. You get:

- **Depots** as green warehouse icons.
- **Customers** as blue dots, with one **star icon** marking the special `customer_id=16` (configurable inside the script).
- **Real road routes** drawn with `AntPath` (animated marching-ants) — not straight lines.
- A **legend** in the bottom-left showing per-route color, vehicle id, period, and cost.
- A **layer control** in the top-right to toggle between OpenStreetMap, Carto Positron, and Carto Dark Matter tiles.

### 12.3 Scripts you can use directly

All Python scripts live under `scripts/python/`. They are independent — pick the one that matches your use case.

| Script | When to use |
|---|---|
| `scripts/python/update_instance_with_osrm.py` | Re-generate an instance's `DISTANCE_MATRIX` section using real OSRM distances and times. Supports batching for n>100 nodes. Edit the `main()` call at the bottom to choose the input/output file. |
| `scripts/python/visualize_instance16_folium.py` | The richest visualizer. Reads `actual_instance16_centerpick_osrm.txt`, `artifacts/solution_output.json`, queries OSRM `/route` for each leg, caches results in `artifacts/osrm_route_cache.json`, and writes `artifacts/instance16_realistic_routes_map.html`. **Paths are hard-coded** to instance 16; edit the three `r"..."` strings at the top of `create_visualization()` to use a different instance. |
| `scripts/python/quick_visualize.py` | The simplest end-to-end entry point. Default: instance = `data/Actual_instance_oneside.txt`, solution = `artifacts/solution_output.json`. Outputs `vrp_map_<instance_stem>.html` next to the script. Accepts optional CLI args: `python quick_visualize.py [instance_file] [solution_json]`. |
| `scripts/python/visualize_vrp_solution.py` | The full Python API. `VRPVisualizer(instance_file).parse_instance_file() → .parse_solution_from_json(...) → .create_map(out)`. Use this for programmatic / batch use. |
| `scripts/python/folium_OSRM_online.py` | Minimal online demo: hard-coded 12-node Antwerp example, two routes (one `driving`, one `cycling`). Writes `antwerp_osrm_map.html`. Good first sanity check that OSRM is reachable. |
| `scripts/python/folium_OSRM_offline.py` | Same demo, but routing is taken from a pre-cached local file. Useful when offline. |
| `scripts/python/antwerp_map.py` / `scripts/python/antwerp_map_lns+rl.py` | Bare Folium maps without OSRM (just markers + straight lines). Two variants with different coordinate sets. |

### 12.4 Coordinate convention

The instance files store coordinates as `(lon, lat)`. **Folium needs `(lat, lon)`.** All shipped scripts flip the pair before plotting. If you write your own visualizer, watch this: passing `(lon, lat)` to `folium.Map` will place the map at the wrong location (a degree is ~111 km at the equator, ~70 km in Belgium).

### 12.5 OSRM cache

`visualize_instance16_folium.py` keeps a JSON cache of routing responses at `artifacts/osrm_route_cache.json`. On the first run, every leg between two coordinates is fetched from OSRM with a 0.15 s delay to respect the public rate limit. Subsequent runs read from the cache. To force a refresh, delete `artifacts/osrm_route_cache.json`.

### 12.6 Offline / local-OSRM setup

If you run your own OSRM server (recommended for instances > ~50 nodes or for repeated runs), point the scripts at it by editing the base URL:

```python
# scripts/python/update_instance_with_osrm.py
self.osrm_base_url = "http://localhost:5000"

# scripts/python/visualize_instance16_folium.py
url = f"http://localhost:5000/route/v1/{profile}/{coord_str}?overview=full&geometries=geojson"
```

See `docs/OSRM_FIX_SUMMARY.md` for the docker / data-extract steps that were used in this project.

### 12.7 Troubleshooting (OSRM-specific)

**`OSRM error: HTTPSConnectionPool(... Max retries exceeded ...)`** — the public OSRM demo server is down or rate-limiting you. Wait a few minutes, or start a local OSRM server.

**`OSRM request failed: 400 — Number of coordinates exceeds the limit`** — the script is asking OSRM for a route with >100 waypoints. Split the route into ≤100-waypoint legs; the bundled scripts already do this via `get_route_for_sequence` (one leg per arc).

**`Map shows straight lines instead of real roads`** — OSRM is unreachable. Check `artifacts/osrm_route_cache.json` was populated; if the cache has no entries, the script silently falls back to straight-line `PolyLine`s. Also check your network connection and the OSRM endpoint.

**`UnicodeDecodeError` on `artifacts/osrm_route_cache.json`** — the cache was saved with non-UTF-8 characters. Delete it; it will be rebuilt.

**Routes look correct but the map is empty / grey** — the coordinates in the instance file are likely `(0, 0)` placeholders. Re-run `scripts/python/update_instance_with_osrm.py` against an instance with real coordinates.

**Legend shows wrong vehicle id / cost** — `artifacts/solution_output.json` was overwritten by a different run. Re-run the Julia solver to regenerate it.

### 12.8 See also

- `docs/AUTO_VISUALIZATION_GUIDE.md` — older but more verbose walkthrough of the same workflow (focuses on `scripts/python/quick_visualize.py`).
- `docs/OSRM_FIX_SUMMARY.md` — history of the local-OSRM fix that resolved the zero-distance bug in 4 large instances.
- `docs/norl_visualization_README.md` — additional notes specific to the no-RL visualizer.

---

## 13. Other documentation in this repo

All documentation files are consolidated in `docs/`. The table below maps each file to its topic.

| File | Topic |
|---|---|
| `docs/STATISTICAL_TESTING_README.md` | Full user guide for the statistical framework. |
| `docs/QUICK_REFERENCE.md` | One-page cheat sheet for the statistical framework. |
| `docs/IMPLEMENTATION_SUMMARY.md` | What was built and how (statistical framework). |
| `docs/RL_COMPARISON_GUIDE.md` | How the RL bandit variant was compared to baselines. |
| `docs/RL_COMPARISON_FINAL_RESULTS.txt` | Result summary of the RL comparison. |
| `docs/AUTO_VISUALIZATION_GUIDE.md` | Folium / OSRM map generation. |
| `docs/OSRM_FIX_SUMMARY.md` | Bugfix history for zero-distance instances after OSRM routing. |
| `docs/RIGHT_BANK_INSTANCE_SUMMARY.md` | Right-bank-only instance generation. |
| `docs/DEPOT_CAPACITY_IMPLEMENTATION.md` | Multi-depot capacity handling. |
| `docs/DEPOT_COST_IMPLEMENTATION.md` | Per-depot fixed cost. |
| `docs/CUTTING_PLANES_OPTIMIZATION.md` | Cutting-plane strategies in the exact solver. |
| `docs/GUROBI_RESULTS_SUMMARY.md` | Exact-solver benchmark summary. |
| `docs/WHY_EXACT_SOLVER_FAILS_LARGE_INSTANCES.md` | Limits of the MIP approach. |
| `docs/ISSUES_FIXED.md` | Changelog of bug fixes. |
| `docs/LNS_INTEGRATION_SUMMARY.md` | LNS integration notes. |
| `docs/exact_solver_README.md` | Manual for the exact solver (Gurobi-style profiles). |
| `docs/metaheuristich_noRL_README.md` | Entry point for the parallel modular LNS-no-RL re-organization. |
| `docs/metaheuristich_noRL_DOCUMENTATION.md` | Per-module function reference for that re-organization. |
| `docs/statistical_analysis_README.md` | Post-processing and plotting of experiment results. |
| `docs/norl_visualization_README.md` | Visualization for the non-RL variant. |

---

## 14. Troubleshooting and FAQ

**`UndefVarError: PATH not defined` / similar.** An entry point's `PATH` constant points to a file that doesn't exist in `data/`. Either run from the repo root, or edit the `PATH` line at the top of the entry point to point to a real instance.

**`ERROR: LoadError: ArgumentError: ... during warm start`.** The exact solver tried to load `artifacts/solution_output.json` but the file is empty or malformed. Run a metaheuristic entry point first to (re)generate it, or pass `warm_start_solution=nothing` to `solve_vrp_optimized`.

**Exact solver runs for hours without a feasible solution.** Switch to a more aggressive profile (`:feasibility`) and/or lower `mip_gap` (e.g. `0.05`). See `docs/WHY_EXACT_SOLVER_FAILS_LARGE_INSTANCES.md`.

**All routes look like straight lines to the depot, with unrealistically short travel times.** The instance is using Euclidean distances, not road-network distances. Run `scripts/python/update_instance_with_osrm.py` to produce an OSRM-corrected variant, then point the entry point to that file. See `docs/OSRM_FIX_SUMMARY.md`.

**`Gurobi.Error: No Gurobi license found`.** You're running the Gurobi-flavored model. Either install a license at the location expected by the Gurobi.jl package, or switch the entry point to use HiGHS as shown in §3.3.

**Statistical experiment finishes but every comparison has p > 0.05.** Most likely the effect is small or the sample size is too small. Check the power analysis: if power < 0.80, increase the number of replications. If power is adequate and |d| < 0.2, the variants truly perform similarly on your instances.

**Plots are missing or empty after a run.** Ensure `Plots.jl` is installed (`Pkg.add("Plots")`) and that a non-`nothing` `best_sol` was found. If `best_sol === nothing`, the script logs "No complete solution found" and `plot_solution` is called with `nothing`; the PNG may be empty or absent.

**`MethodError: no method matching ...` after editing a config.** Most config fields are typed (`Int`, `Float64`, `String`, `Vector{String}`, `Dict{...}`). Make sure string-valued fields like `INITIAL_INSERTION_METHOD` and `ADAPTIVE_MODE` are quoted.

**Two metaheuristic variants give exactly the same cost across all instances.** Confirm the random seed is varied across replications and that the variants genuinely differ. With `ADAPTIVE_MODE="uniform"` and `OPERATOR_MODE="VNS"`, the no-RL script can be deterministic beyond the seed.

**Python scripts fail with `ModuleNotFoundError: No module named 'folium'`.** Run `pip install folium requests` first. See §12.1.

**Julia scripts fail with `LoadError: could not load library "libgurobi..."`.** Gurobi is not installed or the license is missing. Either install Gurobi and its Julia package, or use HiGHS (the default) instead.

---

## 15. Reproducibility

- **Seeds.** Each entry point sets `Random.seed!(RANDOM_SEED)` from its config at load time. Re-running the same entry point with the same config, same instance, and same `RANDOM_SEED` is fully deterministic up to floating-point order.
- **Config files.** Every parameter documented in §6 lives in a single file per entry point. To freeze a configuration, copy the config to a timestamped location.
- **Warm-start chain.** Running `main_meta_with_LNS.jl` (or `main_meta_withoutRL.jl`) then `main_exact_optimized.jl` gives a deterministic warm start for the exact solver. The metaheuristic solution is fully determined by its config and seed, and is written to `artifacts/solution_output.json` by `save_solution_json(...)` in the corresponding `validation_plot*.jl` module.
- **Instance provenance.** Each instance file is plain text. To regenerate any OSRM-routed instance, run `scripts/python/update_instance_with_osrm.py` with the original file.
- **Experiments.** The statistical framework writes JSON results incrementally. Use the existing files in `experiment_results/consolidated/` as canonical references for previously published numbers.

---

## 16. Citing this work

If you use this software in your research, please cite:

> Elsherif, O., Sörensen, K., Galarza Montenegro, B., & Caris, A. (2025). *Three-Tiered Multi-Armed Bandit Framework for Hybrid VNS-LNS: A Reinforcement Learning Approach to Grocery Delivery Vehicle Routing*. ORBEL 2026.

Machine-readable citation metadata lives in [`CITATION.cff`](CITATION.cff) — GitHub renders it as a "Cite this repository" button on the repo page.

---

## 17. Contributing

Contributions are welcome! Feel free to:

- Open issues for bugs or feature requests
- Submit pull requests to improve the algorithm or documentation
- Share ideas for extending the model to other logistics problems

Please follow standard GitHub contribution guidelines and be respectful in all interactions.

## 18. Funding Acknowledgment

This research is **funded by**:
<img src="./Graphics/FWO.png" width="400" />

**Research Foundation – Flanders (FWO)**
(*Fonds voor Wetenschappelijk Onderzoek – Vlaanderen*)
<img src="./Graphics/VLAIO.png" width="400" />

**Flanders Innovation & Entrepreneurship (VLAIO)**
(*Agentschap Innoveren & Ondernemen*)

*Last updated: 2026.*
