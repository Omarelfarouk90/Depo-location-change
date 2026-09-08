#!/bin/bash

###############################################################################
# VRP Solver Batch Runner - Simple and Robust
# Runs both solvers on all 20 instances
###############################################################################

set -e

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Directories
DATA_DIR="./data"
RESULTS_DIR="./experiment_results/consolidated/results"
TEMP_DIR="./temp_results"

mkdir -p "$RESULTS_DIR" "$TEMP_DIR"

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}  VRP SOLVER BATCH RUNNER${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""

###############################################################################
# Create Meta solver wrapper
###############################################################################
cat > "$TEMP_DIR/solve_meta.jl" << 'METAJL'
using DelimitedFiles, Random, Plots, StatsBase, DataStructures, Printf

instance_file = ARGS[1]

include("../../Metaheuristic_with_LNS+RL/config.jl")
include("../../Metaheuristic_with_LNS+RL/structures.jl")
include("../../Metaheuristic_with_LNS+RL/travel_time.jl")
include("../../Metaheuristic_with_LNS+RL/parsing.jl")
include("../../Metaheuristic_with_LNS+RL/preprocessing.jl")
include("../../Metaheuristic_with_LNS+RL/rl_bandit.jl")
include("../../Metaheuristic_with_LNS+RL/operators.jl")
include("../../Metaheuristic_with_LNS+RL/lns_operators.jl")
include("../../Metaheuristic_with_LNS+RL/local_search.jl")
include("../../Metaheuristic_with_LNS+RL/adaptive_vns.jl")
include("../../Metaheuristic_with_LNS+RL/validation_plot.jl")

try
    instance = parse_grocery_file(instance_file)
    dist, _ = build_distance_matrix(instance)
    candidates = build_candidate_lists(instance, dist, K_NEIGHBORS)
    
    t0 = time()
    best_sol, final_scores, unserved_customers = adaptive_vns(instance, dist, candidates, time_limit=TIME_LIMIT)
    elapsed = time() - t0
    
    if best_sol !== nothing
        final_cost = solution_cost(best_sol, instance)
        used_routes = filter(r -> length(r.seq) > 2, best_sol)
        num_routes = length(used_routes)
        println("RESULT|$(final_cost)|$(num_routes)|$(elapsed)")
    else
        println("RESULT|ERROR|0|$(elapsed)")
    end
catch e
    println("RESULT|ERROR|0|0")
end
METAJL

###############################################################################
# Create Exact solver wrapper
###############################################################################
cat > "$TEMP_DIR/solve_exact.jl" << 'EXACTJL'
using JuMP, Gurobi, Printf

instance_file = ARGS[1]

include("../../Exact solver optimized/struct_exact.jl")
include("../../Exact solver optimized/parsing_exact.jl")
include("../../Exact solver optimized/timetravel_exact.jl")
include("../../Exact solver optimized/config_exact_optimized.jl")
include("../../Exact solver optimized/model_exact_optimized.jl")

try
    vehicle_types, depots, customers, vehicles, dist_time_matrix = parse_instance(instance_file)
    num_customers = length(customers)
    
    profile = if num_customers <= 15
        "optimality"
    elseif num_customers <= 25
        "balanced"
    else
        "feasibility"
    end
    
    t0 = time()
    solution, solve_status = solve_vrp_optimized(instance_file, profile)
    elapsed = time() - t0
    
    if solution !== nothing && haskey(solution, "total_cost")
        total_cost = solution["total_cost"]
        num_routes = length(solution["routes"])
        println("RESULT|$(total_cost)|$(num_routes)|$(elapsed)")
    else
        println("RESULT|ERROR|0|$(elapsed)")
    end
catch e
    println("RESULT|ERROR|0|0")
end
EXACTJL

echo "Wrappers created"
echo ""

###############################################################################
# Process each instance
###############################################################################

declare -A META_COSTS META_ROUTES META_TIMES
declare -A EXACT_COSTS EXACT_ROUTES EXACT_TIMES
declare -A CUST_COUNT

for i in {1..20}; do
    INST_FILE="$DATA_DIR/actual_instance${i}.txt"
    
    if [[ ! -f "$INST_FILE" ]]; then
        continue
    fi
    
    echo -e "${BLUE}[${i}/20] Processing instance${i}${NC}"
    
    # Get customer count
    CUST=$(sed -n '/^CUSTOMERS :/,/^DISTANCE_MATRIX :/p' "$INST_FILE" | grep -c "^[0-9]" || echo "0")
    CUST_COUNT[$i]=$CUST
    echo "  Customers: $CUST"
    
    # Run Meta solver
    echo "  • Running meta solver..."
    META_LOG="$TEMP_DIR/meta_${i}.log"
    timeout 300 julia "$TEMP_DIR/solve_meta.jl" "$INST_FILE" > "$META_LOG" 2>&1 || true
    
    META_LINE=$(grep "^RESULT|" "$META_LOG" | tail -1)
    if [[ -n "$META_LINE" ]]; then
        META_COST=$(echo "$META_LINE" | cut -d'|' -f2)
        META_ROUTES=$(echo "$META_LINE" | cut -d'|' -f3)
        META_TIME=$(echo "$META_LINE" | cut -d'|' -f4)
    else
        META_COST="ERROR"
        META_ROUTES="0"
        META_TIME="0"
    fi
    META_COSTS[$i]="$META_COST"
    META_ROUTES[$i]="$META_ROUTES"
    META_TIMES[$i]="$META_TIME"
    
    echo "    Cost: $META_COST, Routes: $META_ROUTES, Time: $META_TIME"
    
    # Run Exact solver
    echo "  • Running exact solver..."
    EXACT_LOG="$TEMP_DIR/exact_${i}.log"
    timeout 300 julia "$TEMP_DIR/solve_exact.jl" "$INST_FILE" > "$EXACT_LOG" 2>&1 || true
    
    EXACT_LINE=$(grep "^RESULT|" "$EXACT_LOG" | tail -1)
    if [[ -n "$EXACT_LINE" ]]; then
        EXACT_COST=$(echo "$EXACT_LINE" | cut -d'|' -f2)
        EXACT_ROUTES=$(echo "$EXACT_LINE" | cut -d'|' -f3)
        EXACT_TIME=$(echo "$EXACT_LINE" | cut -d'|' -f4)
    else
        EXACT_COST="ERROR"
        EXACT_ROUTES="0"
        EXACT_TIME="0"
    fi
    EXACT_COSTS[$i]="$EXACT_COST"
    EXACT_ROUTES[$i]="$EXACT_ROUTES"
    EXACT_TIMES[$i]="$EXACT_TIME"
    
    echo "    Cost: $EXACT_COST, Routes: $EXACT_ROUTES, Time: $EXACT_TIME"
    echo ""
    
    # Copy logs to results
    cp "$META_LOG" "$RESULTS_DIR/instance${i}_meta.log"
    cp "$EXACT_LOG" "$RESULTS_DIR/instance${i}_exact.log"
done

###############################################################################
# Generate Results Table
###############################################################################

echo -e "${YELLOW}======================================${NC}"
echo -e "${YELLOW}  GENERATING RESULTS TABLES${NC}"
echo -e "${YELLOW}======================================${NC}"
echo ""

TABLE="$RESULTS_DIR/results_table.txt"

cat > "$TABLE" << 'TABLEHEADER'
================================================================================
                  COMPREHENSIVE VRP SOLVER RESULTS
                        All Instances Summary
================================================================================

Instance  Customers   Meta Cost    Meta Routes   Meta Time(s)  Exact Cost   Exact Routes  Exact Time(s)
================================================================================
TABLEHEADER

for i in {1..20}; do
    if [[ -n "${CUST_COUNT[$i]}" ]]; then
        printf "%-9s %-12s %-12s %-13s %-13s %-12s %-13s %-13s\n" \
            "Inst $i" "${CUST_COUNT[$i]}" "${META_COSTS[$i]}" "${META_ROUTES[$i]}" "${META_TIMES[$i]}" \
            "${EXACT_COSTS[$i]}" "${EXACT_ROUTES[$i]}" "${EXACT_TIMES[$i]}" >> "$TABLE"
    fi
done

echo "" >> "$TABLE"
cat "$TABLE"

# Create CSV
CSV="$RESULTS_DIR/results.csv"
cat > "$CSV" << 'CSVHEADER'
Instance,Customers,Meta_Cost,Meta_Routes,Meta_Time_s,Exact_Cost,Exact_Routes,Exact_Time_s
CSVHEADER

for i in {1..20}; do
    if [[ -n "${CUST_COUNT[$i]}" ]]; then
        printf "instance_%02d,%s,%s,%s,%s,%s,%s,%s\n" \
            "$i" "${CUST_COUNT[$i]}" "${META_COSTS[$i]}" "${META_ROUTES[$i]}" "${META_TIMES[$i]}" \
            "${EXACT_COSTS[$i]}" "${EXACT_ROUTES[$i]}" "${EXACT_TIMES[$i]}" >> "$CSV"
    fi
done

###############################################################################
# Final Summary
###############################################################################

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}  BATCH COMPLETE${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo "📊 Results:"
echo "   Table:  $TABLE"
echo "   CSV:    $CSV"
echo "   Logs:   $RESULTS_DIR/instance*_meta.log"
echo "           $RESULTS_DIR/instance*_exact.log"
echo ""
