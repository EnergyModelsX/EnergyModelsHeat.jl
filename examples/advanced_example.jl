using Pkg
# Activate the local environment including EnergyModelsHeat and its dependencies
Pkg.activate(@__DIR__)
# Use dev version if run as part of tests
haskey(ENV, "EMX_TEST") && Pkg.develop(path = joinpath(@__DIR__, ".."))
# Install the dependencies.
Pkg.instantiate()

# Import the required packages
using EnergyModelsBase
using EnergyModelsHeat
using JuMP
using PrettyTables
using TimeStruct
using HiGHS
# Loading `Plots` activates the `visualize_c_rates` plotting extension of EnergyModelsHeat
using Plots

const EMB = EnergyModelsBase
const EMH = EnergyModelsHeat
const TS = TimeStruct

"""
    generate_level_dependent_tes_example()

Generate the data for an example consisting of an electricity source, an electric boiler, a
`LevelDependentRateTES` and a heat demand. The boiler converts electricity to heat,
which can either be delivered directly to the demand or stored in the thermal energy storage.

The storage uses state-of-charge dependent charge and discharge rate limits: charging gets
slower as the storage fills up, and discharging gets slower as it empties. This example
demonstrates the flexibility this provides when the electricity price and the heat demand
vary over the day.
"""
function generate_level_dependent_tes_example()
    @info "Generate case data - LevelDependentRateTES example"

    # Define the different resources and their emission intensity in t CO₂/MWh
    Power = ResourceCarrier("Power", 0.0)
    Heat = ResourceCarrier("Heat", 0.0)
    CO2 = ResourceEmit("CO2", 1.0)
    products = [Power, Heat, CO2]

    # Creation of the time structure with 24 hourly operational periods in a single year
    op_number = 24
    operational_periods = SimpleTimes(op_number, 1)
    T = TwoLevel(1, 1, operational_periods; op_per_strat = op_number)

    # Creation of the model type with global data
    model = OperationalModel(
        Dict(CO2 => FixedProfile(1e6)),     # Emission cap for CO₂ in t/a
        Dict(CO2 => FixedProfile(0)),       # Emission price for CO₂ in €/t
        CO2,                                # CO₂ instance
    )

    # A deterministic daily heat demand (MW) with a morning and an evening peak
    heat_demand = OperationalProfile([
        10, 8, 6, 6, 8, 15, 30, 40, 35, 25, 20, 18,
        18, 20, 22, 25, 30, 40, 45, 40, 30, 22, 16, 12,
    ])
    # A deterministic electricity price (€/MWh) that is cheap at night and expensive at peaks
    el_price = OperationalProfile([
        5, 4, 4, 4, 5, 8, 15, 25, 20, 12, 10, 10,
        10, 10, 12, 15, 20, 30, 35, 28, 18, 12, 8, 6,
    ])

    # Create the individual nodes: an electricity source (1), an electric boiler (2),
    # a heat demand (3) and the thermal energy storage (4).
    nodes = [
        RefSource(
            "electricity source",   # Node id
            FixedProfile(50),       # Installed capacity in MW
            el_price,               # Variable OPEX in €/MWh
            FixedProfile(0),        # Fixed OPEX in €/MW/a
            Dict(Power => 1),       # Output from the node, in this case Power
        ),
        RefNetworkNode(
            "electric boiler",
            FixedProfile(50),               # Installed capacity in MW
            FixedProfile(0),                # Variable OPEX in €/MWh
            FixedProfile(0),                # Fixed OPEX in €/MW/a
            Dict(Power => 1),               # Input resource and corresponding input ratio
            Dict(Heat => 1),                # Output resource and corresponding output ratio
        ),
        RefSink(
            "heat demand",              # Node id
            heat_demand,                # Required demand in MW
            Dict(:surplus => FixedProfile(0), :deficit => FixedProfile(1000)),
            Dict(Heat => 1),            # Energy carrier and corresponding ratio to demand
        ),
        LevelDependentRateTES{CyclicRepresentative}(
            "thermal energy storage",
            StorCap(FixedProfile(30)),      # Installed charge rate in MW
            StorCap(FixedProfile(100)),     # Installed storage capacity in MWh
            StorCap(FixedProfile(40)),      # Installed discharge rate in MW
            Heat,                           # Stored resource
            0.01,                           # Heat loss factor (fraction per period)
            # Breakpoints of the charge curve, as fractions of the installed capacities.
            # Charging slows down as the storage fills up.
            [0.1, 0.5],                     # Storage levels of the breakpoints
            [1.0, 2 / 3],                   # Maximum charge rates at these levels
            # Breakpoints of the discharge curve. Discharging slows down as the storage
            # empties. The levels are given in ascending order, as for the charge curve.
            [0.25, 0.5, 0.75],              # Storage levels of the breakpoints
            [0.375, 0.5, 1.0],              # Maximum discharge rates at these levels
            Dict(Heat => 1),                # Input resource and input ratio
            Dict(Heat => 1),                # Output resource and output ratio
        ),
    ]

    # Connect all nodes for the overall energy/mass balance
    links = [
        Direct("source-boiler", nodes[1], nodes[2], Linear()),
        Direct("boiler-demand", nodes[2], nodes[3], Linear()),
        Direct("boiler-storage", nodes[2], nodes[4], Linear()),
        Direct("storage-demand", nodes[4], nodes[3], Linear()),
    ]

    # Input data structure
    case = Case(T, products, [nodes, links], [[get_nodes, get_links]])
    return case, model
end

"""
    process_level_dependent_tes_results(m, case)

Return a `TimeStruct` table with the storage level of the previous operational period and the
realised charge and discharge rates of the thermal energy storage.

The rate limits of an operational period are evaluated at the storage level of the previous
period. As the node uses `CyclicRepresentative`, the previous level of the first operational
period is the level of the last operational period.
"""
function process_level_dependent_tes_results(m, case)
    # Extract the node, the resource, and the time structure from the data
    tes = get_nodes(case)[4]                        # Extract the thermal energy storage
    Heat = get_products(case)[2]                    # Extract the required resource
    𝒯 = get_time_struct(case)
    periods = collect(𝒯)

    stor_lvl = JuMP.Containers.rowtable(            # Storage level
        value,
        m[:stor_level][tes, periods];
        header = [:t, :level],
    )
    charge = JuMP.Containers.rowtable(              # Charge rate
        value,
        m[:flow_in][tes, periods, Heat];
        header = [:t, :rate],
    )
    discharge = JuMP.Containers.rowtable(           # Discharge rate
        value,
        m[:flow_out][tes, periods, Heat];
        header = [:t, :rate],
    )

    # The rate limits are evaluated at the level of the previous operational period. The
    # storage cycles within the strategic period, so the previous level of the first
    # operational period is the level of the last one.
    prev_level = vcat(stor_lvl[end].level, [con.level for con ∈ stor_lvl[1:(end-1)]])

    # Set up the individual named tuples as a single named tuple
    table = [
        (
            t = repr(con_1.t),
            prev_level = round(lvl, digits = 2),
            charge = round(con_2.rate, digits = 2),
            discharge = round(con_3.rate, digits = 2),
        ) for (con_1, lvl, con_2, con_3) ∈ zip(stor_lvl, prev_level, charge, discharge)
    ]
    return table
end

"""
    plot_level_dependent_tes_results(table, tes, t)

Return a figure with the realised charge and discharge rates plotted against the storage level
of the previous operational period, together with the c-rate curves that bound them.

Including the curves shows directly which of the realised rates are limited by the state of
charge.
"""
function plot_level_dependent_tes_results(table, tes, t)
    # Breakpoints of the c-rate curves, scaled with the installed capacities of period `t`
    cap_lvl = capacity(level(tes), t)
    lvl_c = EMH.level_points(EMH.charge_bounds(tes)) .* cap_lvl
    rate_c = EMH.rate_points(EMH.charge_bounds(tes)) .* capacity(charge(tes), t)
    lvl_d = EMH.level_points(EMH.discharge_bounds(tes)) .* cap_lvl
    rate_d = EMH.rate_points(EMH.discharge_bounds(tes)) .* capacity(discharge(tes), t)

    p = plot(
        layout = (1, 2),
        size = (1200, 550),
        legend = :outertop,
        left_margin = 8Plots.mm,
        bottom_margin = 8Plots.mm,
    )
    plot!(p[1], lvl_c, rate_c; label = "Bound", linewidth = 2, linecolor = :black)
    scatter!(
        p[1],
        [row.prev_level for row ∈ table],
        [row.charge for row ∈ table];
        label = "Realised",
        markercolor = :red,
        xlabel = "Storage level of the previous period [MWh]",
        ylabel = "Charge rate [MW]",
        title = "Charge rate",
    )
    plot!(p[2], lvl_d, rate_d; label = "Bound", linewidth = 2, linecolor = :black)
    scatter!(
        p[2],
        [row.prev_level for row ∈ table],
        [row.discharge for row ∈ table];
        label = "Realised",
        markercolor = :blue,
        xlabel = "Storage level of the previous period [MWh]",
        ylabel = "Discharge rate [MW]",
        title = "Discharge rate",
    )
    return p
end

# Generate the case and model data and run the model
case, model = generate_level_dependent_tes_example()
optimizer = optimizer_with_attributes(
    HiGHS.Optimizer,
    MOI.Silent() => true,
    "mip_rel_gap" => 0.01,
)
m = run_model(case, model, optimizer)

tes = get_nodes(case)[4]
table = process_level_dependent_tes_results(m, case)

@info(
    "Operational periods 1-8:\n" *
    "The storage is charged during the cheap night hours. The charge rate is reduced once the\n" *
    "storage level exceeds the first breakpoint of the charge curve, so filling the storage\n" *
    "takes longer the fuller it already is."
)
pretty_table(table[1:8])

@info(
    "Operational periods 9-16:\n" *
    "The storage covers the end of the morning peak in periods 9 and 10. As the level drops,\n" *
    "the discharge curve reduces the rate that is available, which is why the storage is not\n" *
    "emptied at once. It is recharged during the cheaper midday hours, again at a rate that\n" *
    "declines as it fills up."
)
pretty_table(table[9:16])

@info(
    "Operational periods 17-24:\n" *
    "The evening peak is covered from the storage. The discharge curve bends towards zero as\n" *
    "the storage empties, so the last periods only deliver small amounts. The level is brought\n" *
    "back to its starting value because the node uses `CyclicRepresentative`."
)
pretty_table(table[17:24])

# Inspect the c-rate curves that the chosen breakpoints produce. This is helpful before
# solving a model, as it shows the limits the storage will be subject to.
curves = EMH.visualize_c_rates(tes, first(get_time_struct(case)))

# Compare the realised rates against the curves that bound them
results = plot_level_dependent_tes_results(table, tes, first(get_time_struct(case)))

# Skip the interactive display when the example is run as part of the automated tests
if !haskey(ENV, "EMX_TEST")
    display(curves)
    display(results)
end
