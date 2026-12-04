"""
    calculate_charge_curve(n::LevelDependentRateTES)
    calculate_charge_curve(n::LevelDependentRateTES, t)

Returns the breakpoints `(levels, rates)` of the curve limiting the charge rate of `n`.

Without an operational period, the curve is returned in the normalized coordinates of the
[`StorBounds`](@ref EnergyModelsHeat.StorBounds), that is both the levels and the rates are
fractions within ``[0, 1]``. If an operational period `t` is provided, the curve is scaled
with the installed level and charge capacities of that period.

As the curve is piecewise linear, its breakpoints describe it exactly and no sampling of
intermediate points is required.
"""
function calculate_charge_curve(n::EMH.LevelDependentRateTES)
    bounds = EMH.charge_bounds(n)
    return EMH.level_points(bounds), EMH.rate_points(bounds)
end
function calculate_charge_curve(n::EMH.LevelDependentRateTES, t)
    levels, rates = calculate_charge_curve(n)
    return levels .* capacity(level(n), t), rates .* capacity(charge(n), t)
end

"""
    calculate_discharge_curve(n::LevelDependentRateTES)
    calculate_discharge_curve(n::LevelDependentRateTES, t)

Returns the breakpoints `(levels, rates)` of the curve limiting the discharge rate of `n`.

Without an operational period, the curve is returned in the normalized coordinates of the
[`StorBounds`](@ref EnergyModelsHeat.StorBounds), that is both the levels and the rates are
fractions within ``[0, 1]``. If an operational period `t` is provided, the curve is scaled
with the installed level and discharge capacities of that period.

As the curve is piecewise linear, its breakpoints describe it exactly and no sampling of
intermediate points is required.
"""
function calculate_discharge_curve(n::EMH.LevelDependentRateTES)
    bounds = EMH.discharge_bounds(n)
    return EMH.level_points(bounds), EMH.rate_points(bounds)
end
function calculate_discharge_curve(n::EMH.LevelDependentRateTES, t)
    levels, rates = calculate_discharge_curve(n)
    return levels .* capacity(level(n), t), rates .* capacity(discharge(n), t)
end
