"""
    check_heat_exchanger(n::AbstractHeatExchanger, n_other::Int)

Checks the fields shared by all `AbstractHeatExchanger` nodes and returns `true` if the
inputs and outputs are valid, *i.e.*, if the accessors [`heat_in_resource`](@ref) and
[`heat_out_resource`](@ref) (and [`driving_force_resource`](@ref) for `n_other = 1`) can be used.

## Checks
 - The field `delta_t_min` is required to be non-negative.
 - The field `input` is required to contain exactly one [`ResourceHeat`](@ref).
 - The field `input` is required to contain exactly `n_other` resources that are not a
   [`ResourceHeat`](@ref).
 - The field `output` is required to contain exactly one [`ResourceHeat`](@ref).
 - The field `output` is required to contain no resource that is not a [`ResourceHeat`](@ref).
"""
function check_heat_exchanger(n::AbstractHeatExchanger, n_other::Int)
    𝒫ⁱⁿ = inputs(n)
    𝒫ᵒᵘᵗ = outputs(n)
    valid_heat_in = count(is_heat, 𝒫ⁱⁿ) == 1
    valid_other_in = count(!is_heat, 𝒫ⁱⁿ) == n_other
    valid_heat_out = count(is_heat, 𝒫ᵒᵘᵗ) == 1
    valid_other_out = count(!is_heat, 𝒫ᵒᵘᵗ) == 0

    @assert_or_log(n.delta_t_min ≥ 0, "The delta_t_min field must be non-negative.")
    @assert_or_log(
        valid_heat_in,
        "The input field must contain exactly one heat resource."
    )
    @assert_or_log(
        valid_other_in,
        "The number of resources in the input field that are no heat must be $(n_other)."
    )
    @assert_or_log(
        valid_heat_out,
        "The output field must contain exactly one heat resource."
    )
    @assert_or_log(
        valid_other_out,
        "The output field must not contain resources that are no heat."
    )
    return valid_heat_in && valid_other_in && valid_heat_out && valid_other_out
end

"""
    EMB.check_node(n::HeatExchanger, 𝒯, modeltype::EnergyModel, check_timeprofiles::Bool)

This method checks that the *[`HeatExchanger`](@ref)* node is valid.

It reuses the standard checks of a `NetworkNode` node through calling the function
[`EMB.check_node_default`](@extref EnergyModelsBase.check_node_default), but adds an
additional check on the data through the function [`check_heat_exchanger`](@ref).

## Checks
 - The field `cap` is required to be non-negative (similar to the `NetworkNode` check).
 - The value of the field `fixed_opex` is required to be non-negative and
   accessible through a `StrategicPeriod` as outlined in the function
   `check_fixed_opex(n, 𝒯ᴵⁿᵛ, check_timeprofiles)`.
 - The values of the dictionary `input` and `output` are required to be non-negative
   (similar to the `NetworkNode` check).
 - The field `delta_t_min` is required to be non-negative.
 - The field `input` is required to contain exactly one [`ResourceHeat`](@ref).
 - The field `input` is required to contain no resource that is not a [`ResourceHeat`](@ref).
 - The field `output` is required to contain exactly one [`ResourceHeat`](@ref).
 - The field `output` is required to contain no resource that is not a [`ResourceHeat`](@ref).
"""
function EMB.check_node(
    n::HeatExchanger,
    𝒯,
    modeltype::EnergyModel,
    check_timeprofiles::Bool,
)
    EMB.check_node_default(n, 𝒯, modeltype, check_timeprofiles)
    check_heat_exchanger(n, 0)
end

"""
    EMB.check_node(n::DirectHeatUpgrade{A,T}, 𝒯, modeltype::EnergyModel, check_timeprofiles::Bool) where {A,T}

This method checks that the *[`DirectHeatUpgrade`](@ref)* node is valid.

It reuses the standard checks of a `NetworkNode` node through calling the function
[`EMB.check_node_default`](@extref EnergyModelsBase.check_node_default), but adds an
additional check on the data through the function [`check_heat_exchanger`](@ref).

## Checks
 - The field `cap` is required to be non-negative (similar to the `NetworkNode` check).
 - The value of the field `fixed_opex` is required to be non-negative and
   accessible through a `StrategicPeriod` as outlined in the function
   `check_fixed_opex(n, 𝒯ᴵⁿᵛ, check_timeprofiles)`.
 - The values of the dictionary `input` and `output` are required to be non-negative
   (similar to the `NetworkNode` check).
 - The field `delta_t_min` is required to be non-negative.
 - The field `input` is required to contain exactly one [`ResourceHeat`](@ref).
 - The field `input` is required to contain exactly one resource that is not a
   [`ResourceHeat`](@ref).
 - The field `output` is required to contain exactly one [`ResourceHeat`](@ref).
 - The field `output` is required to contain no resource that is not a [`ResourceHeat`](@ref).
 - If `check_timeprofiles` is `true` and the inputs and outputs are valid, the power needed
   for the upgrade is required to be at most 1 per unit of upgraded heat, calculated from
   the temperatures of the [`ResourceHeat`](@ref)s through [`dh_upgrade`](@ref) for all time
   steps ``t ∈ \\mathcal{T}``.
"""
function EMB.check_node(
    n::DirectHeatUpgrade{A,T},
    𝒯,
    modeltype::EnergyModel,
    check_timeprofiles::Bool,
) where {A,T}
    EMB.check_node_default(n, 𝒯, modeltype, check_timeprofiles)

    # The pinch data can only be created from valid inputs and outputs
    if check_heat_exchanger(n, 1) && check_timeprofiles
        pd = EMH.pinch_data(n)
        @assert_or_log(
            all(EMH.dh_upgrade(A, pd, t) ≤ 1 for t ∈ 𝒯),
            "Temperatures must give need for upgrade ≤ 1"
        )
    end
end

"""
    EMB.check_node(n::HeatPump, 𝒯, modeltype::EnergyModel, check_timeprofiles::Bool)

This method checks that the *[`HeatPump`](@ref)* node is valid.

It reuses the standard checks of a `NetworkNode` node through calling the function
[`EMB.check_node_default`](@extref EnergyModelsBase.check_node_default), but adds an
additional check on the data.

## Checks
 - The field `cap` is required to be non-negative (similar to the `NetworkNode` check).
 - The value of the field `fixed_opex` is required to be non-negative and
   accessible through a `StrategicPeriod` as outlined in the function
   `check_fixed_opex(n, 𝒯ᴵⁿᵛ, check_timeprofiles)`.
 - The values of the dictionary `input` and `output` are required to be non-negative
   (similar to the `NetworkNode` check).
 - The field `cap_lower_bound` is required to be in the range ``[0, 1]`` for all time steps
   ``t ∈ \\mathcal{T}``.
 - The field `eff_carnot` is required to be in the range ``(0, 1]`` for all time steps
   ``t ∈ \\mathcal{T}``.
 - The field `t_sink` is required to be greater than or equal to the field `t_source` for
   all time steps ``t ∈ \\mathcal{T}``.
"""
function EMB.check_node(n::HeatPump, 𝒯, modeltype::EnergyModel, check_timeprofiles::Bool)
    EMB.check_node_default(n, 𝒯, modeltype, check_timeprofiles)
    @assert_or_log(
        cap_lower_bound(n) ≤ 1,
        "The cap_lower_bound field must be less or equal to 1."
    )
    @assert_or_log(
        cap_lower_bound(n) ≥ 0,
        "The cap_lower_bound field must be non-negative."
    )
    @assert_or_log(
        all(eff_carnot(n, t) ≤ 1 for t ∈ 𝒯),
        "The eff_carnot field must be less or equal to 1."
    )
    @assert_or_log(
        all(eff_carnot(n, t) > 0 for t ∈ 𝒯),
        "The eff_carnot field must be positive."
    )
    @assert_or_log(
        all(t_sink(n, t) ≥ t_source(n, t) for t ∈ 𝒯),
        "The t_sink field must be greater than or equal to the t_source field."
    )
end

"""
    EMB.check_node(n::AbstractTES{T}, 𝒯, modeltype::EnergyModel, check_timeprofiles::Bool) where {T<:StorageBehavior}

This method checks that nodes of the type AbstractTES are valid.

It reuses the standard checks of a `Storage` node through calling the function
[`EMB.check_node_default`](@extref EnergyModelsBase.check_node_default), but adds an
additional check on the data.

## Checks
- The `TimeProfile` of the field `capacity` in the type in the field `charge` is required
  to be non-negative if the chosen composite type has the field `capacity`.
- The `TimeProfile` of the field `capacity` in the type in the field `level` is required
  to be non-negative`.
- The `TimeProfile` of the field `capacity` in the type in the field `discharge` is required
  to be non-negative if the chosen composite type has the field `capacity`.
- The `TimeProfile` of the field `fixed_opex` is required to be non-negative and
  accessible through a `StrategicPeriod` as outlined in the function
  [`check_fixed_opex(n, 𝒯ᴵⁿᵛ, check_timeprofiles)`] for the chosen composite type .
- The values of the dictionary `input` are required to be non-negative.
- The values of the dictionary `output` are required to be non-negative.
- The value of the field `heat_loss_factor` is required to be in the range ``[0, 1]``.

## Warnings
- The `StorageBehavior` should not be `CyclicStrategic` when using `RepresentativePeriods`.
"""
function EMB.check_node(
    n::AbstractTES{T},
    𝒯,
    modeltype::EnergyModel,
    check_timeprofiles::Bool,
) where {T<:EMB.StorageBehavior}
    EMB.check_node_default(n, 𝒯, modeltype, check_timeprofiles)

    @assert_or_log(
        heat_loss_factor(n) ≥ 0,
        "The heat_loss_factor field must be non-negative."
    )

    @assert_or_log(
        heat_loss_factor(n) ≤ 1,
        "The heat_loss_factor field must be less or equal to 1."
    )

    if (T <: CyclicStrategic) &&
       isa(𝒯, TwoLevel{S,T,U} where {S,T,U<:RepresentativePeriods})
        @warn(
            "Using `CyclicStrategic` with a `$(typeof(n))` and `RepresentativePeriods` " *
            "results in errors for the calculation of the heat loss. It is not advised " *
            "to utilize this `StorageBehavior`. Use instead `CyclicRepresentative`.",
            maxlog = 1
        )
    end
end

"""
    EMB.check_node(n::BoundRateTES{T}, 𝒯, modeltype::EnergyModel, check_timeprofiles::Bool) where {T<:EMB.StorageBehavior}

This method checks that the *[`BoundRateTES`](@ref)* node is valid.

It reuses the standard checks of a `Storage` node through calling the function
[`EMB.check_node_default`](@extref EnergyModelsBase.check_node_default), but adds an
additional check on the data.

## Checks
- The `TimeProfile` of the field `capacity` in the type in the field `charge` is required
  to be non-negative if the chosen composite type has the field `capacity`.
- The `TimeProfile` of the field `capacity` in the type in the field `level` is required
  to be non-negative`.
- The `TimeProfile` of the field `capacity` in the type in the field `discharge` is required
  to be non-negative if the chosen composite type has the field `capacity`.
- The `TimeProfile` of the field `fixed_opex` is required to be non-negative and
  accessible through a `StrategicPeriod` as outlined in the function
  [`check_fixed_opex(n, 𝒯ᴵⁿᵛ, check_timeprofiles)`] for the chosen composite type .
- The values of the dictionary `input` are required to be non-negative.
- The values of the dictionary `output` are required to be non-negative.
- The value of the field `heat_loss_factor` is required to be in the range ``[0, 1]``.
- The value of the field `level_discharge` is required to be non-negative.
- The value of the field `level_charge` is required to be non-negative.

## Warnings
- The `StorageBehavior` should not be `CyclicStrategic` when using `RepresentativePeriods`.
"""
function EMB.check_node(
    n::BoundRateTES{T},
    𝒯,
    modeltype::EnergyModel,
    check_timeprofiles::Bool,
) where {T<:EMB.StorageBehavior}
    EMB.check_node_default(n, 𝒯, modeltype, check_timeprofiles)

    @assert_or_log(
        heat_loss_factor(n) ≥ 0,
        "The heat_loss_factor field must be non-negative."
    )

    @assert_or_log(
        heat_loss_factor(n) ≤ 1,
        "The heat_loss_factor field must be less or equal to 1."
    )

    @assert_or_log(
        level_discharge(n) ≥ 0,
        "The level_discharge field must be non-negative."
    )

    @assert_or_log(
        level_charge(n) ≥ 0,
        "The level_charge field must be non-negative."
    )

    if (T <: CyclicStrategic) &&
       isa(𝒯, TwoLevel{S,T,U} where {S,T,U<:RepresentativePeriods})
        @warn(
            "Using `CyclicStrategic` with a `BoundRateTES` and `RepresentativePeriods` " *
            "results in errors for the calculation of the heat loss. It is not advised " *
            "to utilize this `StorageBehavior`. Use instead `CyclicRepresentative`.",
            maxlog = 1
        )
    end
end

"""
    EMB.check_link(l::DHPipe, 𝒯,  modeltype::EnergyModel, check_timeprofiles::Bool)

This method checks that the *[`DHPipe`](@ref)* link is valid.

## Checks
 - The field `cap` is required to be non-negative.
 - The field `pipe_length` is required to be non-negative.
 - The field `pipe_loss_factor` is required to be non-negative.
 - The supply temperature of the field `resource_heat` is required to be greater than or
   equal to the field `t_ground` for all time steps ``t ∈ \\mathcal{T}``.
"""
function EMB.check_link(l::DHPipe, 𝒯, modeltype::EnergyModel, check_timeprofiles::Bool)
    @assert_or_log(
        all(capacity(l, t) ≥ 0 for t ∈ 𝒯),
        "The capacity must be non-negative."
    )
    @assert_or_log(pipe_length(l) ≥ 0, "The pipeline length must be non-negative.")
    @assert_or_log(
        pipe_loss_factor(l) ≥ 0,
        "The pipeline loss factor must be non-negative."
    )
    @assert_or_log(
        all(t_supply(l, t) ≥ t_ground(l, t) for t ∈ 𝒯),
        "The supply temperature must be greater than or equal to the ground temperature."
    )
end
