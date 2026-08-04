"""
Initialize a neighbor bandit for candidate-based move selection.

Allocates per-node score and count vectors sized to each candidate list and
stores the exploration rate (`epsilon`) and learning rate (`alpha`). Returns a
`NeighborBandit` ready for epsilon-greedy sampling and updates.
"""
function init_bandit(candidates::Vector{Vector{Int}}; epsilon=BANDIT_EPSILON, alpha=BANDIT_ALPHA)
    n = length(candidates)
    scores = [zeros(Float64, max(1, length(candidates[i]))) for i in 1:n]
    counts = [zeros(Int, length(scores[i])) for i in 1:n]
    return NeighborBandit(scores, counts, epsilon, alpha)
end

"""
Select a candidate neighbor for a given node using epsilon-greedy choice.

With probability `epsilon`, pick a random candidate; otherwise pick a
max-scoring candidate (ties broken randomly). Returns `(candidate, idx)` where
`idx` is the position in the candidate list for updating the bandit.
"""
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

"""
Update the neighbor bandit score for a chosen candidate.

Applies an exponential moving average update using `alpha` and increments the
selection count. A zero index is treated as a no-op.
"""
function update_bandit!(bandit::NeighborBandit, u_idx::Int, idx::Int, reward::Float64)
    if idx == 0 return end
    bandit.counts[u_idx][idx] += 1
    q = bandit.scores[u_idx][idx]
    bandit.scores[u_idx][idx] = q + bandit.alpha * (reward - q)
end

# ===========================
# OPERATOR BANDIT for LNS
# ===========================

mutable struct OperatorBandit
    operators::Vector{String}
    scores::Dict{String, Float64}
    counts::Dict{String, Int}
    epsilon::Float64
    alpha::Float64
end

"""
Initialize a bandit over operator names for LNS selection.

All operators start with score 1.0 and count 0, using `epsilon` for exploration
and `alpha` for score updates.
"""
function init_operator_bandit(operators::Vector{String}; epsilon=BANDIT_EPSILON, alpha=BANDIT_ALPHA)
    scores = Dict(op => 1.0 for op in operators)
    counts = Dict(op => 0 for op in operators)
    return OperatorBandit(operators, scores, counts, epsilon, alpha)
end

"""
Select an operator name with epsilon-greedy sampling.

Randomly explores with probability `epsilon`; otherwise returns a best-scoring
operator with random tie-breaking.
"""
function select_operator(bandit::OperatorBandit)
    if rand() < bandit.epsilon
        return rand(bandit.operators)
    else
        # Select operator with highest score
        best_score = maximum(values(bandit.scores))
        best_ops = [op for op in bandit.operators if bandit.scores[op] == best_score]
        return rand(best_ops)
    end
end

"""
Update the operator bandit after an LNS iteration.

Increments the operator count and adjusts its score toward the observed reward
using the configured learning rate.
"""
function update_operator_bandit!(bandit::OperatorBandit, operator::String, reward::Float64)
    bandit.counts[operator] += 1
    q = bandit.scores[operator]
    bandit.scores[operator] = q + bandit.alpha * (reward - q)
end