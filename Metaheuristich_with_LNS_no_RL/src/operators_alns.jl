# ALNS-style roulette wheel operator selection

mutable struct OperatorWeights
    operators::Vector{String}
    weights::Dict{String, Float64}
    scores::Dict{String, Float64}  # Cumulative scores for tracking
    uses::Dict{String, Int}        # Usage counts
    reaction_factor::Float64       # How fast weights adapt (0-1)
end

function init_operator_weights(operators::Vector{String}; reaction_factor=0.1)
    weights = Dict(op => 1.0 for op in operators)
    scores = Dict(op => 0.0 for op in operators)
    uses = Dict(op => 0 for op in operators)
    return OperatorWeights(operators, weights, scores, uses, reaction_factor)
end

function select_operator_roulette(op_weights::OperatorWeights)
    total_weight = sum(values(op_weights.weights))
    if total_weight <= 0.0
        return rand(op_weights.operators)
    end
    r = rand() * total_weight
    cumulative = 0.0
    for op in op_weights.operators
        cumulative += op_weights.weights[op]
        if r <= cumulative
            return op
        end
    end
    return op_weights.operators[end]
end

function update_operator_weights!(op_weights::OperatorWeights, operator::String, score::Float64)
    op_weights.uses[operator] += 1
    op_weights.scores[operator] += score
    
    # ALNS-style weight update: new_weight = old_weight * (1 - r) + score * r
    old_weight = op_weights.weights[operator]
    op_weights.weights[operator] = old_weight * (1 - op_weights.reaction_factor) + score * op_weights.reaction_factor
    
    # Ensure minimum weight
    op_weights.weights[operator] = max(0.1, op_weights.weights[operator])
end

function select_candidate_for_simple(candidates::Vector{Vector{Int}}, u_idx::Int)
    cand_list = candidates[u_idx]
    if isempty(cand_list)
        return nothing
    end
    return rand(cand_list)
end
