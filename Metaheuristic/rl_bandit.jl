function init_bandit(candidates::Vector{Vector{Int}}; epsilon=BANDIT_EPSILON, alpha=BANDIT_ALPHA)
    n = length(candidates)
    scores = [zeros(Float64, max(1, length(candidates[i]))) for i in 1:n]
    counts = [zeros(Int, length(scores[i])) for i in 1:n]
    return NeighborBandit(scores, counts, epsilon, alpha)
end

function select_candidate_for(bandit::NeighborBandit, candidates::Vector{Vector{Int}}, u_idx::Int)
    cand_list = candidates[u_idx]
    if isempty(cand_list)
        return (nothing, 0)
    end
    scores_vec = bandit.scores[u_idx]
    if rand() < bandit.epsilon
        idx = rand(1:length(cand_list))
    else
        maxval = maximum(scores_vec)
        max_indices = findall(x -> x == maxval, scores_vec)
        idx = rand(max_indices)
    end
    return (cand_list[idx], idx)
end

function update_bandit!(bandit::NeighborBandit, u_idx::Int, idx::Int, reward::Float64)
    if idx == 0 return end
    bandit.counts[u_idx][idx] += 1
    q = bandit.scores[u_idx][idx]
    bandit.scores[u_idx][idx] = q + bandit.alpha * (reward - q)
end