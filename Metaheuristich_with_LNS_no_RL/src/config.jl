# Configuration constants for VRP Grocery Solver

const TIME_LIMIT = 40.0
const RANDOM_SEED = 1134

const K_NEIGHBORS = 7

const TIME_PERIODS = Dict(
    1 => (480.0, 600.0),   # Morning Rush
    2 => (600.0, 960.0),   # Mid-day
    3 => (960.0, 1140.0)   # Evening Rush
)

const ARC_CATEGORIES_THRESHOLDS = Dict(1 => 25.0, 2 => 50.0)

const TRAVEL_SPEED_MATRIX = Dict(
    (1, 1) => 0.55, (1, 2) => 0.98, (1, 3) => 0.94,
    (2, 1) => 0.90, (2, 2) => 1.2,  (2, 3) => 0.98,
    (3, 1) => 1.3,  (3, 2) => 1.3,  (3, 3) => 1.3
)
