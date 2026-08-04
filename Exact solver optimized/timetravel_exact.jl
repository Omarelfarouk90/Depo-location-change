# --- 🔎 Check Asymmetry in Base Distance/Time Matrix ---
function check_asymmetry(dist_time_matrix::Dict{Tuple{Int,Int},Tuple{Float64,Float64}})
    println("\n🔎 Checking for asymmetric distances/times (base matrix)...")
    asymmetric_pairs = []

    for (i, j) in keys(dist_time_matrix)
        if i != j && haskey(dist_time_matrix, (j, i))
            dist_ij, time_ij = dist_time_matrix[(i, j)]
            dist_ji, time_ji = dist_time_matrix[(j, i)]
            if abs(dist_ij - dist_ji) > 1e-6 || abs(time_ij - time_ji) > 1e-6
                push!(asymmetric_pairs, (i, j, dist_ij, dist_ji, time_ij, time_ji))
            end
        end
    end

    if isempty(asymmetric_pairs)
        println("✅ No asymmetry detected — all (i,j) pairs are symmetric.")
    else
        println("⚠️ Detected asymmetric arcs (showing up to 10 examples):")
        for (idx, (i, j, dij, dji, tij, tji)) in enumerate(asymmetric_pairs[1:min(10, length(asymmetric_pairs))])
            println("  • Arc ($i→$j): dist=$dij, time=$tij | reverse ($j→$i): dist=$dji, time=$tji")
        end
        println("Total asymmetric pairs found: ", length(asymmetric_pairs))
    end
end


# --- 🔎 Check Asymmetry in Averaged Time-Dependent Matrix ---
function check_asymmetry_avg(avg_tdd_time_matrix::Dict{Tuple{Int,Int,Int},Float64})
    println("\n🔎 Checking for asymmetric averaged travel times (time-dependent matrix)...")
    asymmetric_pairs = []

    for (i, j, p) in keys(avg_tdd_time_matrix)
        if i != j && haskey(avg_tdd_time_matrix, (j, i, p))
            t_ij = avg_tdd_time_matrix[(i, j, p)]
            t_ji = avg_tdd_time_matrix[(j, i, p)]
            if abs(t_ij - t_ji) > 1e-6
                push!(asymmetric_pairs, (i, j, p, t_ij, t_ji))
            end
        end
    end

    if isempty(asymmetric_pairs)
        println("✅ No asymmetry detected — all averaged travel times are symmetric across directions.")
    else
        println("⚠️ Detected asymmetric averaged arcs (showing up to 10 examples):")
        for (idx, (i, j, p, t_ij, t_ji)) in enumerate(asymmetric_pairs[1:min(10, length(asymmetric_pairs))])
            println("  • Period $p: ($i→$j) = $t_ij, ($j→$i) = $t_ji")
        end
        println("Total asymmetric period-arcs found: ", length(asymmetric_pairs))
    end
end

# --- Time-Dependent Travel Time Calculation (NEW) ---
# These functions are identical to the heuristic solver for consistency.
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
