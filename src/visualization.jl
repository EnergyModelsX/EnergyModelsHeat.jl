"""
    visualize_c_rates(n::LevelDependentRateTES)
    visualize_c_rates(n::LevelDependentRateTES, t)

Plot the *theoretical* maximum charge and discharge rate curves of a
[`LevelDependentRateTES`](@ref) as a function of the storage level, so that the user can
inspect the curves their input produces before solving a model.

The curves are extracted from the [`StorBounds`](@ref) of the node. Without an operational
period, they are plotted in normalized coordinates, that is both the storage level and the
rates are given as fractions of the installed capacities. If an operational period `t` is
provided, the curves are scaled with the installed capacities of that period.

!!! note "Limits from the storage balance"
    The plotted curves are the limits created in
    [`constraints_cap_bounds`](@ref). The charge and discharge rates are in addition limited
    by the storage balance, that is by the free capacity of the storage and by the stored
    energy. These limits are not included in the plot.

!!! note "Plotting extension"
    `visualize_c_rates` is provided through a package extension that is only loaded once the
    `Plots` package is available. Run `using Plots` before calling this function.
"""
function visualize_c_rates end
