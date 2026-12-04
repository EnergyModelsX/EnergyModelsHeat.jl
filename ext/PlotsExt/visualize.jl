"""
    EnergyModelsHeat.visualize_c_rates(n::LevelDependentRateTES)
    EnergyModelsHeat.visualize_c_rates(n::LevelDependentRateTES, t)

Implementation of [`visualize_c_rates`](@ref EnergyModelsHeat.visualize_c_rates) provided
through the `Plots` extension of `EnergyModelsHeat`.
"""
function EMH.visualize_c_rates(n::EMH.LevelDependentRateTES)
    lvl_c, rate_c = calculate_charge_curve(n)
    lvl_d, rate_d = calculate_discharge_curve(n)
    return plot_c_rates(
        lvl_c,
        rate_c,
        lvl_d,
        rate_d,
        "Storage level (fraction of the installed capacity)",
        "Rate (fraction of the installed capacity)",
    )
end
function EMH.visualize_c_rates(n::EMH.LevelDependentRateTES, t)
    lvl_c, rate_c = calculate_charge_curve(n, t)
    lvl_d, rate_d = calculate_discharge_curve(n, t)
    return plot_c_rates(lvl_c, rate_c, lvl_d, rate_d, "Storage level", "Rate")
end

"""
    plot_c_rates(lvl_c, rate_c, lvl_d, rate_d, xlabel, ylabel)

Returns the plot of the charge and discharge curves given by their breakpoints.

The breakpoints are marked so that the user can identify the provided input, and the layout
reserves sufficient space for the axis labels.
"""
function plot_c_rates(lvl_c, rate_c, lvl_d, rate_d, xlabel, ylabel)
    p = plot(
        lvl_c,
        rate_c;
        label = "Maximum charge rate",
        xlabel,
        ylabel,
        linewidth = 2,
        marker = :circle,
        markersize = 3,
        legend = :outertop,
        legend_columns = 2,
        ylims = (0, 1.05 * maximum(vcat(rate_c, rate_d))),
        size = (800, 550),
        left_margin = 5Plots.mm,
        bottom_margin = 5Plots.mm,
        title = "Theoretical c-rate curves",
    )
    plot!(
        p,
        lvl_d,
        rate_d;
        label = "Maximum discharge rate",
        linewidth = 2,
        marker = :diamond,
        markersize = 3,
    )
    return p
end
