# ALNS Implementation Summary

## Overview
The "withoutRL" version now implements **Adaptive Large Neighborhood Search (ALNS)** with no reinforcement learning components. It uses a pure ALNS approach with adaptive scoring for both VNS and LNS operators based on their performance.

## Key Features

### ✅ No Reinforcement Learning
- Completely removed RL bandit mechanisms
- Pure ALNS adaptive scoring system
- Simpler, more transparent adaptation

### ✅ Adaptive Operator Scoring
All operators (both VNS and LNS) use the same ALNS reward system:
- **New Global Best**: +10.0 points
- **Better than Current**: +5.0 points  
- **Accepted (equal cost)**: +2.0 points
- **Rejected (worse)**: +0.5 points

### ✅ Probabilistic Operator Selection
Operators are selected based on their scores using weighted random sampling, not round-robin.

## Implementation Details

### ALNS Reward System

```julia
const REWARD_NEW_GLOBAL_BEST = 10.0  # New best solution found
const REWARD_BETTER = 5.0            # Better than current solution
const REWARD_ACCEPTED = 2.0          # Equal cost (accepted)
const REWARD_REJECTED = 0.5          # Worse solution (rejected)
```

### Adaptive Scoring Mechanism

Each operator maintains:
- **Score**: Accumulated reward points (weighted by 0.95 decay)
- **Attempts**: Number of times selected
- **Average**: Score / Attempts ratio

Selection probability is proportional to current score:
```julia
weights = [scores[op] for op in operators]
selected_op = sample(operators, Weights(weights))
```

### Score Update Formula
```julia
new_score = old_score * 0.95 + reward
```

This creates a **moving average** that:
- Emphasizes recent performance (0.95 decay)
- Rewards successful operators
- Gradually forgets old performance

### Periodic Score Decay
Every 10 iterations, all scores decay to prevent dominance:
```julia
score = max(0.5, score * 0.98)
```

## Operator Sets

### VNS Operators (Local Search)
1. **2-opt**: Reverses sequence segments
2. **Swap**: Exchanges customers between routes
3. **Relocate**: Moves customers between routes

### LNS Destroy Operators
1. **Random**: Randomly removes customers
2. **Worst**: Removes high-cost customers
3. **Related**: Removes spatially close customers
4. **Shaw**: Removes similar customers (location + time + demand)

### LNS Repair Operators
1. **Greedy**: Minimum cost insertion
2. **Regret-2**: Considers 2nd best insertion option
3. **Regret-3**: Considers 3rd best insertion option

## Algorithm Flow

```
Initialize all operator scores to 1.0

Loop until time limit:
    If iteration % 3 == 0:
        # LNS Phase
        Select destroy operator by adaptive weights
        Select repair operator by adaptive weights
        Destroy 15-40% of customers
        Repair using selected operator
        Evaluate solution quality
        Update destroy & repair scores based on outcome
    Else:
        # VNS Phase
        Select VNS operator order by adaptive weights
        Apply shake (perturbation)
        Apply local search
        Evaluate solution quality
        Update VNS operator scores based on outcome
    
    Every 10 iterations:
        Decay all scores (score = max(0.5, score * 0.98))
    
    Every 50 iterations:
        Try vehicle reassignment
```

## Performance Tracking

The algorithm provides detailed performance metrics:

```
=== Optimization Summary (ALNS) ===
VNS improvements: X
LNS improvements: Y
Total iterations: Z

VNS Operator Performance:
  twoopt: score=XX.XX, attempts=N, avg=X.XXX
  swap: score=XX.XX, attempts=N, avg=X.XXX
  relocate: score=XX.XX, attempts=N, avg=X.XXX

LNS Destroy Operator Performance:
  random: score=XX.XX, attempts=N, avg=X.XXX
  worst: score=XX.XX, attempts=N, avg=X.XXX
  related: score=XX.XX, attempts=N, avg=X.XXX
  shaw: score=XX.XX, attempts=N, avg=X.XXX

LNS Repair Operator Performance:
  greedy: score=XX.XX, attempts=N, avg=X.XXX
  regret2: score=XX.XX, attempts=N, avg=X.XXX
  regret3: score=XX.XX, attempts=N, avg=X.XXX
```

## Advantages of ALNS Approach

1. **Simplicity**: No epsilon-greedy exploration or learning rates
2. **Transparency**: Clear reward values show operator effectiveness
3. **Adaptivity**: Automatically focuses on successful operators
4. **Diversity**: Score decay prevents premature convergence
5. **Proven**: ALNS is well-established in VRP literature

## Comparison: ALNS vs RL

| Feature | ALNS (this implementation) | RL Bandit |
|---------|---------------------------|-----------|
| Complexity | Simple | More complex |
| Exploration | Via score decay | Via epsilon parameter |
| Adaptation | Reward-based | Q-learning style |
| Parameters | 4 reward values | Epsilon, alpha, tries |
| Transparency | Very clear | Less intuitive |
| Literature | Extensive VRP use | Emerging approach |

## Running the Code

```bash
cd /home/omar/Documents/VRP-Grocery-update-1/Grocery_vrp_structured
julia main_meta_withoutRL.jl
```

The algorithm will output progress and final operator performance statistics.

## Expected Behavior

- Operators with high average scores were consistently successful
- Operators with low average scores were less effective for this instance
- The algorithm adapts operator selection based on what works best
- LNS and VNS work together to escape local optima and refine solutions
