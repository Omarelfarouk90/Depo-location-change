# --- Time-Dependent Travel Time Calculation (NEW) ---
"""
Determines the category of an arc based on its distance.
"""
function get_arc_category(distance::Float64)::Int
    if distance < ARC_CATEGORIES_THRESHOLDS[1]
        return 1
    elseif distance < ARC_CATEGORIES_THRESHOLDS[2]
        return 2
    else
        return 3
    end
end

"""
Finds the time period corresponding to a given departure time.
"""
function get_time_period(time::Float64)::Int
    for (p, (start_t, end_t)) in TIME_PERIODS
        if start_t <= time < end_t
            return p
        end
    end
    # If outside defined periods, assume it falls into the nearest one or a default
    time < TIME_PERIODS[1][1] && return 1
    return length(TIME_PERIODS) # Assume last period if time is late
end

"""
Calculates travel time between two nodes based on a piecewise constant speed profile.
This function implements the logic from Ichoua et al. (2003), ensuring FIFO property.
"""
function calculate_piecewise_travel_time(dist::Float64, departure_time::Float64)::Float64
    if dist <= 1e-9 return 0.0 end

    arc_cat = get_arc_category(dist)
    
    current_time = departure_time
    remaining_dist = dist
    
    while remaining_dist > 1e-9
        current_period = get_time_period(current_time)
        speed = TRAVEL_SPEED_MATRIX[(arc_cat, current_period)]
        
        period_start, period_end = TIME_PERIODS[current_period]
        
        # If the period is the last one, it has no defined end for this calculation
        effective_period_end = (current_period == length(TIME_PERIODS)) ? Inf : period_end

        time_to_travel_remaining = remaining_dist / speed
        
        if current_time + time_to_travel_remaining <= effective_period_end
            # Trip finishes within the current time period
            current_time += time_to_travel_remaining
            remaining_dist = 0.0
            break
        else
            # Trip extends into the next time period
            dist_in_period = speed * (effective_period_end - current_time)
            remaining_dist -= dist_in_period
            current_time = effective_period_end
        end
    end
    
    return current_time - departure_time
end
