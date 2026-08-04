# Time-dependent travel functions

function get_arc_category(distance::Float64)::Int
    if distance < ARC_CATEGORIES_THRESHOLDS[1]
        return 1
    elseif distance < ARC_CATEGORIES_THRESHOLDS[2]
        return 2
    else
        return 3
    end
end

function get_time_period(time::Float64)::Int
    for (p, (start_t, end_t)) in TIME_PERIODS
        if start_t <= time < end_t
            return p
        end
    end
    time < TIME_PERIODS[1][1] && return 1
    return length(TIME_PERIODS)
end

function calculate_piecewise_travel_time(dist::Float64, departure_time::Float64)::Float64
    if dist <= 1e-9 return 0.0 end
    arc_cat = get_arc_category(dist)
    current_time = departure_time
    remaining_dist = dist
    while remaining_dist > 1e-9
        current_period = get_time_period(current_time)
        speed = TRAVEL_SPEED_MATRIX[(arc_cat, current_period)]
        period_start, period_end = TIME_PERIODS[current_period]
        effective_period_end = (current_period == length(TIME_PERIODS)) ? Inf : period_end
        time_to_travel_remaining = remaining_dist / speed
        if current_time + time_to_travel_remaining <= effective_period_end
            current_time += time_to_travel_remaining
            remaining_dist = 0.0
            break
        else
            dist_in_period = speed * (effective_period_end - current_time)
            remaining_dist -= dist_in_period
            current_time = effective_period_end
        end
    end
    return current_time - departure_time
end
