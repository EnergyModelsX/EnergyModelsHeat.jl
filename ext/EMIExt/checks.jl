"""
    EMB.check_node_data(n::LevelDependentRateTES, data::InvestmentData, 𝒯, modeltype::AbstractInvestmentModel, check_timeprofiles::Bool)

As [`LevelDependentRateTES`](@ref) nodes cannot utilize investments at the time being, a
separate function is required.

The state-of-charge dependent rate limits scale the storage level with the ratio of the
installed rate and level capacities. If these capacities are variables, the limits would
become bilinear and hence outside the scope of the solvers utilized in the
`EnergyModelsX` framework.

The node can however be utilized within an
[`AbstractInvestmentModel`](@extref EnergyModelsBase.AbstractInvestmentModel) as long as it
does not include investment data itself.

## Checks
- No investment data is allowed
"""
function EMB.check_node_data(
    n::LevelDependentRateTES,
    data::InvestmentData,
    𝒯,
    modeltype::AbstractInvestmentModel,
    check_timeprofiles::Bool,
)
    @assert_or_log(
        !has_investment(n),
        "`InvestmentData` is not allowed for `LevelDependentRateTES` nodes."
    )
end
