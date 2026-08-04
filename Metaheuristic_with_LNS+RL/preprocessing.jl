"""
Build dense distance and travel-time matrices from the instance dictionary.

Uses the `node_map` to translate external node IDs into matrix indices and
fills the distance and time matrices from `dist_time_matrix`. Returns
`dist, time_matrix` as square matrices sized to `all_nodes`.
"""
function build_distance_matrix(instance)
    n = length(instance["all_nodes"])
    dist = zeros(n, n)
    time_matrix = zeros(n, n)
    node_map = instance["node_map"]
    for (from_id, to_data) in instance["dist_time_matrix"]
        !haskey(node_map, from_id) && continue
        i = node_map[from_id]
        for (to_id, (d, t)) in to_data
            !haskey(node_map, to_id) && continue
            j = node_map[to_id]
            dist[i, j] = d
            time_matrix[i, j] = t
        end
    end
    return dist, time_matrix
end

"""
Construct k-nearest candidate lists for each customer node.

For each customer, compute distances to all other customers, sort by distance,
and keep the first `k` neighbors. Returns a vector of neighbor index lists that
align with `all_nodes` indices.
"""
function build_candidate_lists(instance, dist, k)
    n = length(instance["all_nodes"])
    candidates = [Int[] for _ in 1:n]
    node_map = instance["node_map"]
    customer_nodes = [c for c in instance["all_nodes"] if c.id in keys(instance["customers"])]
    for node_i in customer_nodes
        i = node_map[node_i.id]
        dists_to_i = Tuple{Float64, Int}[]
        for node_j in customer_nodes
            j = node_map[node_j.id]
            if i != j
                push!(dists_to_i, (dist[i, j], j))
            end
        end
        sort!(dists_to_i)
        candidates[i] = [j for (d, j) in dists_to_i[1:min(k, end)]]
    end
    return candidates
end