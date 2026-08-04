
# --- Time-Dependent Model Configuration (Based on Ichoua et al., 2003) ---
# This section is identical to the heuristic solver for consistency.
const TIME_PERIODS = Dict(
    1 => (480.0, 600.0),  # Morning Rush (8:00 - 10:00)
    2 => (600.0, 960.0),  # Mid-day (10:00 - 16:00)
    3 => (960.0, 1140.0) # Evening Rush (16:00 - 19:00)
)

# const TIME_PERIODS = Dict(
#     1 => (480.0, 1140.0),  # Morning Rush (8:00 - 10:00)
#     2 => (1140.0,2140.0),  # Mid-day (10:00 - 16:00)
#     3 => (2140.0,3140.0) # Evening Rush (16:00 - 19:00)
# )
const FINAL_PERIOD_END = 1140.0

const ARC_CATEGORIES_THRESHOLDS = Dict(
    1 => 25.0, # Category 1: Short trips (< 25 units)
    2 => 50.0  # Category 2: Medium trips (25-50 units)
)

const TRAVEL_SPEED_MATRIX = Dict(
    (1, 1) => 0.55, (1, 2) => 0.98, (1, 3) => 0.94,
    (2, 1) => 0.90, (2, 2) => 1.2, (2, 3) => 0.98,
    (3, 1) => 1.3, (3, 2) => 1.3, (3, 3) => 1.3
)
