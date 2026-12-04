"""
    EMB.constraints_capacity(m, n::HeatPump, 𝒯::TimeStructure, modeltype::EnergyModel)

Method for creating the constraints on the maximum capacity of a [`HeatPump`](@ref).

It adds in the addition to the constraints of the standard method the lower bound constraints.
"""
function EMB.constraints_capacity(m, n::HeatPump, 𝒯::TimeStructure, modeltype::EnergyModel)
    #Part Load Constraint
    @constraint(m, [t ∈ 𝒯],
        m[:cap_use][n, t] >= (m[:cap_inst][n, t] * cap_lower_bound(n))
    )

    @constraint(m, [t ∈ 𝒯], m[:cap_use][n, t] <= m[:cap_inst][n, t])

    constraints_capacity_installed(m, n, 𝒯, modeltype)
end

"""
    EMB.constraints_flow_in(m, n::HeatPump, 𝒯::TimeStructure, modeltype::EnergyModel)

Method for creating the constraint on the inlet flow to a [`HeatPump`](@ref).

It is utlizing the specified temperature levels, [`heat_in_resource`](@ref) and
[`driving_force_resource`](@ref) for calculating the values.
"""
function EMB.constraints_flow_in(m, n::HeatPump, 𝒯::TimeStructure, modeltype::EnergyModel)
    # Calculate the multiplier
    mult(t) = (t_sink(n, t) - t_source(n, t)) / (eff_carnot(n, t) * (t_sink(n, t) + 273.15))

    # Constraint for the COP - Heat
    @constraint(m, [t ∈ 𝒯],
        m[:flow_in][n, t, heat_in_resource(n)] == m[:cap_use][n, t] * (1 - mult(t))
    )

    # Constraint for the COP - Electricity
    @constraint(m, [t ∈ 𝒯],
        m[:flow_in][n, t, driving_force_resource(n)] == m[:cap_use][n, t] * mult(t)
    )
end

"""
    EMB.constraints_flow_in(m, n::DirectHeatUpgrade, 𝒯::TimeStructure, modeltype::EnergyModel)

Method for creating the constraint on the inlet flow to a [`DirectHeatUpgrade`](@ref).

The constraint is only for power as the proportion of the inputs depends on the need for
upgrade computed from the temperatures of the input/output [`ResourceHeat`](@ref) and the
ΔT_min. The capacity is linked to the power consumption.
"""
function EMB.constraints_flow_in(
    m,
    n::DirectHeatUpgrade,
    𝒯::TimeStructure,
    modeltype::EnergyModel,
)
    # Define capacity by power in
    power = only(filter(!is_heat, inputs(n)))

    # Constraint for the individual input stream connections
    @constraint(m, [t ∈ 𝒯],
        m[:flow_in][n, t, power] == m[:cap_use][n, t] * inputs(n, power)
    )
end

"""
    EMB.constraints_flow_out(m, n::HeatExchanger{A,T}, 𝒯::TimeStructure, modeltype::EnergyModel)

Method for creating the constraint on the outlet flow from a [`HeatExchanger`](@ref).

The flow of available heat energy is calculated from the temperatures in the heat flows
using the function [`dh_fraction`](@ref).
"""
function EMB.constraints_flow_out(
    m,
    n::HeatExchanger{A,T},
    𝒯::TimeStructure,
    modeltype::EnergyModel,
) where {A,T}
    heat_surplus = only(inputs(n))
    heat_available = only(outputs(n))
    pd = pinch_data(n)

    # Available heat output is a fraction `dh_fraction` of heat input
    @constraint(m, [t ∈ 𝒯],
        m[:flow_out][n, t, heat_available] ==
        dh_fraction(A, pd, t) * m[:flow_in][n, t, heat_surplus]
    )
end

"""
    EMB.constraints_flow_out(m, n::DirectHeatUpgrade{A,T}, 𝒯::TimeStructure, modeltype::EnergyModel) where {A,T}

Method for creating the constraint on the outlet flow from a [`DirectHeatUpgrade`](@ref).

The flow of available heat energy is calculated from the temperatures in the heat flows
using the function [`upgradeable_fraction`](@ref), and the heat needed to upgrade to the
required temperature is calculated by the function [`dh_upgrade`](@ref).

!!! note
    The node may dump some of the ingoing heat energy, and the power needed for the upgrade
    is calculated from the resulting energy outflow.
"""
function EMB.constraints_flow_out(
    m,
    n::DirectHeatUpgrade{A,T},
    𝒯::TimeStructure,
    modeltype::EnergyModel,
) where {A,T}
    pd = pinch_data(n)
    # Only allow two inputs, one heat and one other (power)
    power = only(filter(!is_heat, inputs(n)))
    heat_surplus = only(filter(is_heat, inputs(n)))
    # Only allow one output, must be heat
    heat_available = only(filter(is_heat, outputs(n)))

    # Available heat output is a fraction of heat input and the upgrade (using extra power)
    for t ∈ 𝒯
        if dh_upgrade(A, pd, t) > 0
            @constraint(m,
                m[:flow_out][n, t, heat_available] ≤
                m[:flow_in][n, t, power] +
                upgradeable_fraction(A, pd, t) * m[:flow_in][n, t, heat_surplus]
            )
            # Upgrade is powered by power in according to how much is used of the surplus heat in the upgraded flow out
            @constraint(m,
                m[:flow_in][n, t, power] ==
                dh_upgrade(A, pd, t) * m[:flow_out][n, t, heat_available]
            )
        else
            # No need for upgrade, heat can be used directly
            @constraint(m,
                m[:flow_out][n, t, heat_available] ≤
                dh_fraction(A, pd, t) * m[:flow_in][n, t, heat_surplus]
            )
        end
    end
end

"""
    EMB.constraints_level_iterate(
        m,
        n::AbstractTES,
        prev_pers::PreviousPeriods,
        cyclic_pers::CyclicPeriods,
        per,
        _::SimpleTimes,
        modeltype::EnergyModel,
    )

In the case of a [`AbstractTES`](@ref), the lowest level iterator is adjusted as the loss
is dependent on the level at the beginning of the operational period.

It furthermore calls the function [`constraints_rate_bounds`](@ref) for creating potential
limits on the charge and discharge rates that depend on the storage level of the previous
operational period.
"""
function EMB.constraints_level_iterate(
    m,
    n::AbstractTES,
    prev_pers::PreviousPeriods,
    cyclic_pers::CyclicPeriods,
    per,
    _::SimpleTimes,
    modeltype::EnergyModel,
)

    # Iterate through the operational structure
    for (t_prev, t) ∈ withprev(per)
        prev_pers = PreviousPeriods(strat_per(prev_pers), rep_per(prev_pers), t_prev)

        # Extract the previous level
        prev_level = previous_level(m, n, prev_pers, cyclic_pers, modeltype)

        # Mass balance constraint in the storage
        @constraint(m,
            m[:stor_level][n, t] ==
            prev_level + m[:stor_level_Δ_op][n, t] * duration(t) -
            prev_level * heat_loss_factor(n) * duration(t)
        )

        # Potential limits on the charge and discharge rates that depend on the storage level
        # of the previous operational period. They are created here so that they utilize the
        # same previous level as the mass balance, also in the first operational period of a
        # substructure, in which the previous level follows from the cyclic constraint.
        constraints_rate_bounds(m, n, t, prev_level, modeltype)

        # Constraint for avoiding starting below 0 if the previous operational level is
        # nothing
        EMB.constraints_level_bounds(m, n, t, cyclic_pers, modeltype)
    end
end

"""
    EMB.constraints_capacity(
        m,
        n::BoundRateTES,
        𝒯::TimeStructure,
        modeltype::EnergyModel,
    )

Method for creating the constraints on the maximum capacity of a [`BoundRateTES`](@ref)

It adjusts the constraints on the capacity of a [`BoundRateTES`](@ref) to account for the
maximum charge and discharge rates in relation to the installed storage level.
"""
function EMB.constraints_capacity(
    m,
    n::BoundRateTES,
    𝒯::TimeStructure,
    modeltype::EnergyModel,
)
    @constraint(m, [t ∈ 𝒯], m[:stor_level][n, t] ≤ m[:stor_level_inst][n, t])

    # The discharge rate is limited by the installed storage level and the level_discharge multiplier
    @constraint(
        m,
        [t ∈ 𝒯],
        m[:stor_discharge_use][n, t] ≤ m[:stor_level_inst][n, t] * level_discharge(n)
    )
    # The charge rate is limited by the installed storage level and the level_charge multiplier
    @constraint(
        m,
        [t ∈ 𝒯],
        m[:stor_charge_use][n, t] ≤ m[:stor_level_inst][n, t] * level_charge(n)
    )

    constraints_capacity_installed(m, n, 𝒯, modeltype)
end

"""
    EMB.constraints_capacity(m, n::LevelDependentRateTES, 𝒯::TimeStructure, modeltype::EnergyModel)

Method for creating the constraints on the maximum capacity of a [`LevelDependentRateTES`](@ref).

It creates the standard bounds on the level, charge, and discharge capacities. The
state-of-charge dependent limits on the charge and discharge rates are *not* created here, but
in [`constraints_rate_bounds`](@ref), as they require the storage level of the previous
operational period.
"""
function EMB.constraints_capacity(
    m,
    n::LevelDependentRateTES,
    𝒯::TimeStructure,
    modeltype::EnergyModel,
)
    @constraint(m, [t ∈ 𝒯], m[:stor_level][n, t] ≤ m[:stor_level_inst][n, t])
    @constraint(m, [t ∈ 𝒯], m[:stor_charge_use][n, t] ≤ m[:stor_charge_inst][n, t])
    @constraint(m, [t ∈ 𝒯], m[:stor_discharge_use][n, t] ≤ m[:stor_discharge_inst][n, t])

    constraints_capacity_installed(m, n, 𝒯, modeltype)
end

"""
    constraints_rate_bounds(m, n::AbstractTES, t, lvl_prev, modeltype::EnergyModel)

Add the state-of-charge dependent limits on the charge and discharge rates of storage `n` in
operational period `t`, given the storage level `lvl_prev` of the previous operational period.

The function is called from the lowest level iterator of
[`EMB.constraints_level_iterate`](@ref EnergyModelsBase.constraints_level_iterate) so that
`lvl_prev` is the *identical* expression that is used in the storage balance. The limits are
hence also imposed in the first operational period of each substructure, in which `lvl_prev`
is given by the cyclic constraint of the chosen
[`StorageBehavior`](@extref EnergyModelsBase.StorageBehavior).

The default method does not create any constraints, as only a [`LevelDependentRateTES`](@ref)
has level dependent rates.
"""
constraints_rate_bounds(m, n::AbstractTES, t, lvl_prev, modeltype::EnergyModel) = nothing
"""
    constraints_rate_bounds(m, n::LevelDependentRateTES, t, lvl_prev, modeltype::EnergyModel)

When the node is a [`LevelDependentRateTES`](@ref), the limits are created for both the charge
and the discharge rate through the function [`constraints_cap_bounds`](@ref).
"""
function constraints_rate_bounds(
    m,
    n::LevelDependentRateTES,
    t,
    lvl_prev,
    modeltype::EnergyModel,
)
    constraints_cap_bounds(
        m,
        n,
        t,
        lvl_prev,
        m[:stor_charge_use][n, t],
        capacity(charge(n), t),
        charge_bounds(n),
        modeltype,
    )
    constraints_cap_bounds(
        m,
        n,
        t,
        lvl_prev,
        m[:stor_discharge_use][n, t],
        capacity(discharge(n), t),
        discharge_bounds(n),
        modeltype,
    )
end

"""
    constraints_cap_bounds(m, n::LevelDependentRateTES, t, lvl_prev, rate, cap_rate, bounds::StorBounds, modeltype::EnergyModel)

Limit the rate variable `rate` of operational period `t` by the piecewise linear `bounds`
evaluated at the previous storage level `lvl_prev`.

`cap_rate` is the installed charge or discharge capacity in period `t`. As the `bounds` are
normalized, both the level and the rate are scaled with the respective installed capacities.

The method is dispatched on the type of the `bounds`.
"""
function constraints_cap_bounds(
    m,
    n::LevelDependentRateTES,
    t,
    lvl_prev,
    rate,
    cap_rate,
    bounds::StorBounds{ConvexBounds},
    modeltype::EnergyModel,
)
    cap_lvl = capacity(level(n), t)

    # The region described by the bounds is convex. Every segment inequality is hence valid
    # for the full range of the storage level and their intersection reproduces the bounds
    # exactly. No identification of the active segment, and hence no binary variable, is
    # required.
    for i ∈ 1:number_segments(bounds)
        @constraint(m,
            rate ≤
            slopes(bounds, i) * cap_rate / cap_lvl * lvl_prev +
            intercepts(bounds, i) * cap_rate
        )
    end
end
"""
    constraints_cap_bounds(m, n::LevelDependentRateTES, t, lvl_prev, rate, cap_rate, bounds::StorBounds{ConcaveBounds}, modeltype::EnergyModel)

When the region described by the `bounds` is not convex, the active segment is identified
through one binary variable per segment.

The formulation splits the previous storage level into one auxiliary variable per segment.
The auxiliary variable of the active segment equals the previous storage level while all
others are forced to zero. This avoids the introduction of big ``M`` constants and results in
a tighter linear relaxation than a disjunctive formulation.

The binary and auxiliary variables are created within this function and are hence not
registered with a name in the model. This avoids variables indexed by the segment number,
which would differ between the individual nodes.
"""
function constraints_cap_bounds(
    m,
    n::LevelDependentRateTES,
    t,
    lvl_prev,
    rate,
    cap_rate,
    bounds::StorBounds{ConcaveBounds},
    modeltype::EnergyModel,
)
    cap_lvl = capacity(level(n), t)
    n_seg = number_segments(bounds)
    # Binary variables identifying the active segment and auxiliary variables for the
    # previous storage level within the individual segments
    z = @variable(m, [1:n_seg], Bin)
    lvl_seg = @variable(m, [1:n_seg], lower_bound = 0)

    # Exactly one segment of the bounds is active
    @constraint(m, sum(z[i] for i ∈ 1:n_seg) == 1)

    # The previous storage level is assigned to the active segment, and it must be within the
    # level range of said segment
    @constraint(m, sum(lvl_seg[i] for i ∈ 1:n_seg) == lvl_prev)
    @constraint(m, [i ∈ 1:n_seg],
        lvl_seg[i] ≥ cap_lvl * level_points(bounds, i) * z[i]
    )
    @constraint(m, [i ∈ 1:n_seg],
        lvl_seg[i] ≤ cap_lvl * level_points(bounds, i + 1) * z[i]
    )

    # The rate is limited by the segment that is active
    @constraint(m,
        rate ≤ sum(
            slopes(bounds, i) * cap_rate / cap_lvl * lvl_seg[i] +
            intercepts(bounds, i) * cap_rate * z[i] for i ∈ 1:n_seg
        )
    )
end
