function check_instance(filepath)
    lines = readlines(filepath)
    
    # Find sections
    customer_start = 0
    dist_start = 0
    for (i, line) in enumerate(lines)
        if occursin("CUSTOMERS", line)
            customer_start = i
        elseif occursin("DISTANCE_MATRIX", line)
            dist_start = i
        end
    end
    
    if customer_start == 0 || dist_start == 0
        println("  ERROR: Could not find sections")
        return
    end
    
    # Parse customers
    customers = Dict{Int, Tuple{Float64,Float64}}()
    for i in (customer_start+2):(dist_start-1)  # skip header and blank lines
        i > length(lines) && break
        line = strip(lines[i])
        isempty(line) && continue
        parts = split(line)
        length(parts) < 3 && continue
        id = parse(Int, parts[1])
        x = parse(Float64, parts[2])
        y = parse(Float64, parts[3])
        customers[id] = (x, y)
    end
    
    # Find co-located customers
    seen_coords = Dict{Tuple{Float64,Float64}, Vector{Int}}()
    for (id, coord) in customers
        push!(get!(seen_coords, coord, Int[]), id)
    end
    
    colocated = filter(kv -> length(kv[2]) > 1, seen_coords)
    if !isempty(colocated)
        println("  CO-LOCATED CUSTOMERS:")
        for (coord, ids) in colocated
            println("    Coord ($(coord[1]), $(coord[2])): IDs $ids")
        end
    end
    
    # Parse distance matrix entries
    entries = Vector{Tuple{Int,Int,Float64,Float64}}()
    seen_pairs = Set{Tuple{Int,Int}}()
    duplicates = Vector{Tuple{Int,Int,Int}}()  # (from, to, count)
    pair_count = Dict{Tuple{Int,Int}, Int}()
    
    for i in (dist_start+2):length(lines)
        i > length(lines) && break
        line = strip(lines[i])
        isempty(line) && continue
        parts = split(line)
        length(parts) < 4 && continue
        
        from_id = parse(Int, parts[1])
        to_id = parse(Int, parts[2])
        dist = parse(Float64, parts[3])
        time = parse(Float64, parts[4])
        
        pair = (from_id, to_id)
        pair_count[pair] = get(pair_count, pair, 0) + 1
        push!(entries, (from_id, to_id, dist, time))
    end
    
    # Check for duplicates
    has_duplicates = false
    for (pair, count) in pair_count
        if count > 1
            has_duplicates = true
            println("  DUPLICATE: $pair appears $count times")
        end
    end
    
    # Check for missing entries (for co-located customers)
    if !isempty(colocated)
        # Build set of expected pairs
        all_ids = sort(collect(keys(customers)))
        depot_ids = filter(id -> id <= 1, all_ids)
        customer_ids = filter(id -> id >= 2, all_ids)
        
        expected = Set{Tuple{Int,Int}}()
        for from_id in all_ids
            for to_id in all_ids
                if from_id != to_id
                    push!(expected, (from_id, to_id))
                end
            end
        end
        
        actual = Set(keys(pair_count))
        missing = setdiff(expected, actual)
        if !isempty(missing)
            # Group by from_id for reporting
            missing_by_from = Dict{Int, Vector{Int}}()
            for (f, t) in missing
                push!(get!(missing_by_from, f, Int[]), t)
            end
            println("  MISSING ENTRIES ($(length(missing)) total):")
            for f in sort(collect(keys(missing_by_from)))
                println("    From $f: missing to $(sort(missing_by_from[f]))")
            end
        end
    end
    
    has_issues = has_duplicates || (!isempty(colocated) && !isempty(missing))
    if !has_issues
        println("  OK - No issues found")
    end
    println()
end

# Check all instance files
import Glob
files = sort(Glob.glob("data/actual_instance*.txt"))
for f in files
    println("=== $f ===")
    try
        check_instance(f)
    catch e
        println("  ERROR: $e")
        println()
    end
end
