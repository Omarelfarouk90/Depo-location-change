# Time dependent configuration and input file path
#const PATH = "grocery_instance_50ors1.txt"
const TIME_LIMIT = Inf  # Disabled; stop by iterations only
const RANDOM_SEED = 1800
Random.seed!(RANDOM_SEED)

const K_NEIGHBORS = 3  #  reduced to 3 for more diverse candidate selection
const BANDIT_EPSILON = 0.35  # set to 0.35 for more exploration
const BANDIT_ALPHA = 0.15  # Increased from 0.11 for faster learning
const BANDIT_TRIES = 10

# Vehicle exploration parameters
const VEHICLE_SWAP_PROBABILITY = 0.40  # Probability of swapping customers between different vehicles
const VEHICLE_REASSIGNMENT_FREQ = 50  # Perform vehicle reassignment every N iterations
const LNS_DESTROY_PCT_MIN = 0.15  # Increased from 0.10 for more aggressive destruction
const LNS_DESTROY_PCT_MAX = 0.50  # Increased from 0.30 for more aggressive destruction

# New configuration options
const MAX_ITERATIONS = 5000          # Max iterations (used alongside TIME_LIMIT; stop at whichever comes first)
const INITIAL_INSERTION_METHOD = "regret"    # "greedy" or "regret" — initial solution construction
const ENABLE_VEHICLE_SWAP = true             # Toggle cross-vehicle swap in VNS shake phase

# Select which destroy/repair operators are active in LNS (bandit learns within this subset)
const ACTIVE_DESTROY_OPERATORS = ["random", "worst", "related", "shaw"]
const ACTIVE_REPAIR_OPERATORS = ["greedy", "regret2", "regret3"]

const TIME_PERIODS = Dict(
    1 => (480.0, 600.0),
    2 => (600.0, 960.0),
    3 => (960.0, 1140.0)
)
const ARC_CATEGORIES_THRESHOLDS = Dict(1 => 25.0, 2 => 50.0)
const TRAVEL_SPEED_MATRIX = Dict(
    (1, 1) => 0.55, (1, 2) => 0.98, (1, 3) => 0.94,
    (2, 1) => 0.90, (2, 2) => 1.2, (2, 3) => 0.98,
    (3, 1) => 1.3,  (3, 2) => 1.3, (3, 3) => 1.3
)
