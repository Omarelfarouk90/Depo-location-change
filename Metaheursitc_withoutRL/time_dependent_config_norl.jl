
# --- Time-Dependent Model Configuration (Based on Ichoua et al., 2003) ---
# Time is in minutes from midnight. 8:00 AM = 480.
const TIME_PERIODS = Dict(
    1 => (480.0, 600.0),  # Morning Rush (8:00 - 10:00)
    2 => (600.0, 960.0),  # Mid-day (10:00 - 16:00)
    3 => (960.0, 1140.0) # Evening Rush (16:00 - 19:00)
)
const FINAL_PERIOD_END = 1140.0

# Define arc categories by distance to simulate different road types (local, arterial, highway)
const ARC_CATEGORIES_THRESHOLDS = Dict(
    1 => 25.0, # Category 1: Short trips (< 25 units)
    2 => 50.0  # Category 2: Medium trips (25-50 units)
               # Category 3: Long trips (> 50 units)
)

# Define travel speed (distance units per minute) for each [ArcCategory, TimePeriod]
# Speeds are lower during rush hours.
# ⚠️ FIXED: Updated to match exact_optimized.jl and main_meta_with_LNS.jl speeds
const TRAVEL_SPEED_MATRIX = Dict(
    # Arc Category 1 (e.g., city streets)
    (1, 1) => 0.55, # Slow during morning rush
    (1, 2) => 0.98, # Faster mid-day
    (1, 3) => 0.94, # Slowest during evening rush
    # Arc Category 2 (e.g., arterial roads)
    (2, 1) => 0.90,
    (2, 2) => 1.2,
    (2, 3) => 0.98,
    # Arc Category 3 (e.g., highways)
    (3, 1) => 1.3,
    (3, 2) => 1.3,
    (3, 3) => 1.3
)

# const TRAVEL_SPEED_MATRIX = Dict(
#     (1, 1) => 0.5, (1, 2) => 0.8, (1, 3) => 0.4,
#     (2, 1) => 0.9, (2, 2) => 1.2, (2, 3) => 0.8,
#     (3, 1) => 1.3, (3, 2) => 1.8, (3, 3) => 1.2
# )
