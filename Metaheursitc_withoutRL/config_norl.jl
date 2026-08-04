const TIME_LIMIT = Inf  # Disabled; stop by iterations only
const RANDOM_SEED = 1400
Random.seed!(RANDOM_SEED)
const K_NEIGHBORS = 12

# ========== Stopping Criterion ==========
# 0 = use TIME_LIMIT only; >0 = stop after N iterations
const MAX_ITERATIONS = 2000

# ========== Adaptive Operator Selection Mode ==========
# "adaptive" (ALNS scoring), "uniform" (random), "round_robin" (sequential)
const ADAPTIVE_MODE = "uniform"

# ========== Operator Mode ==========
# "VNS"      → VNS operators only
# "LNS"      → LNS operators only
# "VNS_LNS"  → combined using VNS_LNS_RATIO
const OPERATOR_MODE = "VNS_LNS"
const VNS_LNS_RATIO = (1, 1)  # (vns_count, lns_count) e.g. (2,1) or (1,1)

# ========== VNS Operator Selection ==========
# Subset of: "twoopt", "swap", "relocate"
const VNS_OPERATORS = ["twoopt", "swap", "relocate"]

# ========== LNS Operator Selection ==========
# Destroy subset of: "random", "worst", "related", "shaw"
const LNS_DESTROY_OPERATORS = ["random", "worst", "related", "shaw"]
# Repair subset of: "greedy", "regret2", "regret3"
const LNS_REPAIR_OPERATORS = ["greedy", "regret2", "regret3"]
const LNS_DESTROY_PCT_MIN = 0.45
const LNS_DESTROY_PCT_MAX = 0.75

# ========== Shaking ==========
const ENABLE_SHAKING = true  # false = skip shake perturbation, go straight to local search

# ========== Vehicle Exploration ==========
const ENABLE_VEHICLE_EXPLORATION = true  # false = only intra-route VNS; true = also allow inter-route moves (swap/relocate between routes)
const VEHICLE_SWAP_PROBABILITY = 0.95
const ENABLE_VEHICLE_REASSIGNMENT = true  # false = skip periodic vehicle type reassignment
const VEHICLE_REASSIGNMENT_FREQ = 10

# ========== Initial Solution ==========
# "greedy" or "regret"
const INITIAL_SOLUTION_METHOD = "greedy"
