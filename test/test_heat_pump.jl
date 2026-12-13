#! format: off
@testitem "HeatPump" setup = [TestUtils] begin
    # Declare all resources of the case
    power = ResourceCarrier("Power", 0.0)
    heat_sur = ResourceCarrier("Heat_surplus", 0.0)
    heat_use = ResourceCarrier("Heat_usable", 0.0)
    co2 = ResourceEmit("CO₂", 1.0)

    """
        hp_case(; kwargs...)

    Create the `Case` and `modeltype` for the `HeatPump` tests. The heat pump (variable OPEX
    of 1, fixed OPEX of 2) is supplied by a surplus heat source (capacity of 2, price of 2)
    and a power source (capacity of 1, price of 5 and 20 in the two strategic periods) and
    serves a heat demand with a finite deficit penalty of 10 and a surplus penalty of 4. The
    default source temperature of 29.475 °C leads to a COP of 3, *i.e.*, to a use of the
    heat pump of up to 3, which both sources can supply, at a cost of 4 and 9 per unit of
    use (including its variable OPEX). The lower capacity bound of 0.2 forces a use of at
    least 0.6, *i.e.*, a surplus of the sink in the first operational period of the first
    strategic period.
    """
    function hp_case(;
        𝒯 = TwoLevel([1, 2], SimpleTimes([1, 1, 2, 2, 2]); op_per_strat = 8.0),
        cap = FixedProfile(3),
        cap_lower_bound = 0.2,
        t_source = FixedProfile(29.475),  # source temperature that leads to a COP of 3
        t_sink = FixedProfile(90),
        eff_carnot = FixedProfile(0.5),
        data = ExtensionData[],
        modeltype = OperationalModel(
            Dict(co2 => FixedProfile(10)),
            Dict(co2 => FixedProfile(0)),
            co2,
        ),
    )
        # Define the different resources
        𝒫 = [power, heat_sur, heat_use, co2]

        # Create the nodes
        𝒩 = [
            RefSource(
                "surplus heat source",
                FixedProfile(2),
                FixedProfile(2),
                FixedProfile(0),
                Dict(heat_sur => 1),
            ),
            RefSource(
                "power source",
                FixedProfile(1),
                StrategicProfile([5, 20]),
                FixedProfile(0),
                Dict(power => 1),
            ),
            HeatPump(
                "heat pump",
                cap,
                cap_lower_bound,
                t_source,
                t_sink,
                eff_carnot,
                heat_sur,
                power,
                FixedProfile(1),
                FixedProfile(2),
                Dict(heat_use => 1),
                data,
            ),
            RefSink(
                "heat demand",
                StrategicProfile([
                    OperationalProfile([0.3, 2, 3, 4, 2]),
                    OperationalProfile([1, 1.5, 2, 3.5, 1.5]),
                ]),
                Dict(:surplus => FixedProfile(4), :deficit => FixedProfile(10)),
                Dict(heat_use => 1),
            ),
        ]

        # Connect all nodes
        ℒ = [
            Direct("surplus heat source-heat pump", 𝒩[1], 𝒩[3]),
            Direct("power source-heat pump", 𝒩[2], 𝒩[3]),
            Direct("heat pump-heat demand", 𝒩[3], 𝒩[4]),
        ]

        # Input data structure
        case = Case(𝒯, 𝒫, [𝒩, ℒ])

        return case, modeltype
    end

    function hp_model(; kwargs...)
        case, modeltype = hp_case(; kwargs...)
        m = create_model(case, modeltype)
        return m, case, modeltype
    end

    # Test that the fields of a `HeatPump` are correctly checked
    # - EMB.check_node(n::HeatPump, 𝒯::TimeStructure, modeltype::EnergyModel, check_timeprofiles::Bool)
    @testset "Check functions" begin
        # Set the global to true to suppress the error message
        EMB.TEST_ENV = true

        # Test that the default checks are called through a negative capacity
        @test_throws AssertionError hp_model(; cap = FixedProfile(-3))

        # Test that a wrong lower capacity bound is caught by the checks
        @test_throws AssertionError hp_model(; cap_lower_bound = -0.4)
        @test_throws AssertionError hp_model(; cap_lower_bound = 1.2)

        # Test that a Carnot efficiency of 0 in a later period is caught by the checks
        eff_carnot = OperationalProfile([0.5, 0.5, 0, 0.5, 0.5])
        @test_throws AssertionError hp_model(; eff_carnot)

        # Test that a Carnot efficiency above 1 in a later period is caught by the checks
        eff_carnot = OperationalProfile([0.5, 0.5, 1.2, 0.5, 0.5])
        @test_throws AssertionError hp_model(; eff_carnot)

        # Test that a source temperature above the sink temperature in a later period is
        # caught by the checks
        t_source = OperationalProfile([29.475, 29.475, 100, 29.475, 29.475])
        @test_throws AssertionError hp_model(; t_source)

        # Set the global to false to allow for error messages again
        EMB.TEST_ENV = false
    end

    # Test that the utility functions of a `HeatPump` return the correct values
    @testset "Utility functions" begin
        # Extract the node and the time structure for the indexed extraction functions
        case, modeltype = hp_case()
        hp = get_nodes(case)[3]
        𝒯 = get_time_struct(case)
        𝒯ᴵⁿᵛ = strategic_periods(𝒯)

        # Create a heat pump without a lower capacity bound
        case_nothing, _ = hp_case(; cap_lower_bound = nothing)
        hp_nothing = get_nodes(case_nothing)[3]

        @testset "Identification functions" begin
            # Functions of EnergyModelsBase
            @test EMB.has_capacity(hp)
            @test EMB.has_opex(hp)
            @test EMB.has_input(hp)
            @test EMB.has_output(hp)
            @test !EMB.has_emissions(hp)
        end

        @testset "Extraction functions" begin
            # Functions of EnergyModelsBase
            @test capacity(hp) == FixedProfile(3)
            @test all(capacity(hp, t) == 3 for t ∈ 𝒯)
            @test opex_var(hp) == FixedProfile(1)
            @test all(opex_var(hp, t) == 1 for t ∈ 𝒯)
            @test opex_fixed(hp) == FixedProfile(2)
            @test all(opex_fixed(hp, t_inv) == 2 for t_inv ∈ 𝒯ᴵⁿᵛ)
            @test outputs(hp) == ResourceCarrier[heat_use]
            @test outputs(hp, heat_use) == 1
            @test node_data(hp) == ExtensionData[]

            # New methods of EnergyModelsHeat for functions of EnergyModelsBase
            @test inputs(hp) == Resource[heat_sur, power]
            @test inputs(hp, heat_sur) == 1
            @test inputs(hp, power) == 1

            # New functions of EnergyModelsHeat
            @test EMH.eff_carnot(hp) == FixedProfile(0.5)
            @test all(EMH.eff_carnot(hp, t) == 0.5 for t ∈ 𝒯)
            @test EMH.t_sink(hp) == FixedProfile(90)
            @test all(EMH.t_sink(hp, t) == 90 for t ∈ 𝒯)
            @test EMH.t_source(hp) == FixedProfile(29.475)
            @test all(EMH.t_source(hp, t) == 29.475 for t ∈ 𝒯)
            @test EMH.cap_lower_bound(hp) == 0.2
            @test EMH.cap_lower_bound(hp_nothing) == 0
            @test EMH.heat_in_resource(hp) == heat_sur
            @test EMH.driving_force_resource(hp) == power
        end
    end

    # Test that all constructors of a `HeatPump` result in the same node
    @testset "Constructor methods" begin
        args = (
            "heat pump",
            FixedProfile(3),
            0.2,
            FixedProfile(29.475),
            FixedProfile(90),
            FixedProfile(0.5),
            heat_sur,
            power,
            FixedProfile(0),
            FixedProfile(0),
            Dict(heat_use => 1),
        )
        fnames = fieldnames(HeatPump)

        # Create the reference node through the inner constructor and test the constructor
        # without the field `data`
        n_ref = HeatPump(args..., ExtensionData[])
        n_def = HeatPump(args...)
        @test all(getproperty(n_def, field) == getproperty(n_ref, field) for field ∈ fnames)
    end

    # Test that the constraints of a `HeatPump` are correctly implemented
    @testset "Constraint implementation" begin
        function hp_standard_test(m, case)
            # Extract the individual elements
            n = get_nodes(case)[3]
            𝒯 = get_time_struct(case)

            # Reassign the values of the variables
            var_use = value.(m[:cap_use][n, :])
            var_inst = value.(m[:cap_inst][n, :])
            var_in = value.(m[:flow_in][n, :, :])

            # Test that the usage is limited by the installed capacity and its lower bound
            # - EMB.constraints_capacity(m, n::HeatPump, 𝒯::TimeStructure, modeltype::EnergyModel)
            @test all(var_use[t] ≲ var_inst[t] for t ∈ 𝒯)
            @test all(var_use[t] ≳ EMH.cap_lower_bound(n) * var_inst[t] for t ∈ 𝒯)

            # Test that the inflows are the shares of the usage given by the multiplier
            # - EMB.constraints_flow_in(m, n::HeatPump, 𝒯::TimeStructure, modeltype::EnergyModel)
            mult(t) =
                (EMH.t_sink(n, t) - EMH.t_source(n, t)) /
                (EMH.eff_carnot(n, t) * (EMH.t_sink(n, t) + 273.15))
            @test all(
                isapprox(var_in[t, power], var_use[t] * mult(t); atol = TEST_ATOL)
            for t ∈ 𝒯)
            @test all(
                isapprox(var_in[t, heat_sur], var_use[t] * (1 - mult(t)); atol = TEST_ATOL)
            for t ∈ 𝒯)
        end

        # Create, optimize, and test the model through the standard tests
        hp_optimize =
            (; kwargs...) -> element_optimize(hp_model, hp_standard_test; kwargs...)

        @testset "Base case" begin
            m, case, modeltype = hp_optimize()
            n = get_nodes(case)[3]
            sink = get_nodes(case)[4]
            𝒯 = get_time_struct(case)

            # Test that the installed capacity is fixed to the capacity of the node
            # - EMB.constraints_capacity(m, n::HeatPump, 𝒯::TimeStructure, modeltype::EnergyModel)
            @test all(is_fixed(m[:cap_inst][n, t]) for t ∈ 𝒯)
            @test all(value(m[:cap_inst][n, t]) == 3 for t ∈ 𝒯)

            # Test the capacity usage
            # Sp1: cost 4 < deficit penalty 10, demand followed up to the capacity 3, lower
            #      bound 0.6 above the demand in period 1
            # Sp2: cost 9 < deficit penalty 10, demand followed up to the capacity 3
            # - EMB.constraints_capacity(m, n::HeatPump, 𝒯::TimeStructure, modeltype::EnergyModel)
            exp_use = StrategicProfile([
                OperationalProfile([0.6, 2, 3, 3, 2]),
                OperationalProfile([1, 1.5, 2, 3, 1.5]),
            ])
            @test all(
                isapprox(value(m[:cap_use][n, t]), exp_use[t]; atol = TEST_ATOL)
            for t ∈ 𝒯)

            # Test the inflows
            # Sp1-Sp2: multiplier (90 - 29.475) / (0.5 * (90 + 273.15)) = 1/3 (COP 3), power
            #          is the usage times the multiplier, surplus heat the rest
            # - EMB.constraints_flow_in(m, n::HeatPump, 𝒯::TimeStructure, modeltype::EnergyModel)
            mult = (90 - 29.475) / (0.5 * (90 + 273.15))
            exp_frac = Dict(power => mult, heat_sur => 1 - mult)
            @test all(
                isapprox(
                    value(m[:flow_in][n, t, p]),
                    exp_use[t] * exp_frac[p];
                    atol = TEST_ATOL,
                )
            for t ∈ 𝒯, p ∈ [power, heat_sur])

            # Test the surplus and deficit of the sink
            # Sp1: surplus 0.6 - 0.3 from the lower bound, deficit 4 - 3 in period 4
            # Sp2: deficit 3.5 - 3 in period 4
            # - EMB.constraints_capacity(m, n::HeatPump, 𝒯::TimeStructure, modeltype::EnergyModel)
            exp_val = StrategicProfile([
                OperationalProfile([0.3, 0, 0, 0, 0]),
                OperationalProfile([0, 0, 0, 0, 0]),
            ])
            @test all(
                isapprox(value(m[:sink_surplus][sink, t]), exp_val[t]; atol = TEST_ATOL)
            for t ∈ 𝒯)
            exp_val = StrategicProfile([
                OperationalProfile([0, 0, 0, 1, 0]),
                OperationalProfile([0, 0, 0, 0.5, 0]),
            ])
            @test all(
                isapprox(value(m[:sink_deficit][sink, t]), exp_val[t]; atol = TEST_ATOL)
            for t ∈ 𝒯)

            # Test the objective
            # Cost Sp1: usage 4 * (0.6 + 2 + 3 * 2 + 3 * 2 + 2 * 2) = 74.4, sink
            #           0.3 * 4 * 1 + 1 * 10 * 2 = 21.2, fixed OPEX 2 * 3 = 6
            # Cost Sp2: 2 * (usage 9 * (1 + 1.5 + 2 * 2 + 3 * 2 + 1.5 * 2) = 139.5, sink
            #           0.5 * 10 * 2 = 10, fixed OPEX 2 * 3 = 6), weighted with the
            #           strategic duration 2
            @test objective_value(m) ≈ -(74.4 + 21.2 + 6 + 2 * (139.5 + 10 + 6))
        end

        @testset "Time-dependent COP" begin
            # Create and optimize the model with a source temperature varying per period
            t_source = OperationalProfile([29.475, 44.60625, -0.7875, 29.475, 44.60625])
            m, case, modeltype = hp_optimize(; t_source)
            n = get_nodes(case)[3]
            𝒯 = get_time_struct(case)

            # Test the capacity usage
            # Sp1: cost below the deficit penalty 10, demand followed up to the limit of the
            #      sources (period 3: power capacity 1 at COP 2), lower bound 0.6 in period 1
            # Sp2: as Sp1, but only the lower bound 0.6 in period 3, as the cost 12 per unit
            #      at COP 2 exceeds the deficit penalty 10
            # - EMB.constraints_capacity(m, n::HeatPump, 𝒯::TimeStructure, modeltype::EnergyModel)
            exp_use = StrategicProfile([
                OperationalProfile([0.6, 2, 2, 3, 2]),
                OperationalProfile([1, 1.5, 0.6, 3, 1.5]),
            ])
            @test all(
                isapprox(value(m[:cap_use][n, t]), exp_use[t]; atol = TEST_ATOL)
            for t ∈ 𝒯)

            # Test the inflows
            # Sp1-Sp2: power is the usage times the multiplier, surplus heat the rest
            # - EMB.constraints_flow_in(m, n::HeatPump, 𝒯::TimeStructure, modeltype::EnergyModel)
            mult(t) = (90 - t_source[t]) / (0.5 * (90 + 273.15))
            exp_frac = Dict(power => mult, heat_sur => t -> 1 - mult(t))
            @test all(
                isapprox(
                    value(m[:flow_in][n, t, p]),
                    exp_use[t] * exp_frac[p](t);
                    atol = TEST_ATOL,
                )
            for t ∈ 𝒯, p ∈ [power, heat_sur])
        end

        @testset "Investments" begin
            # Create the investment model and the investment data without an initial
            # capacity and with a potential above the maximum use of 3
            inv_modeltype = InvestmentModel(
                Dict(co2 => FixedProfile(10)),
                Dict(co2 => FixedProfile(0)),
                co2,
                0.0,
            )
            inv_data = SingleInvData(
                FixedProfile(35),
                FixedProfile(20),
                ContinuousInvestment(FixedProfile(0), FixedProfile(20)),
            )
            data = ExtensionData[inv_data]
            m, case, modeltype = hp_optimize(;
                cap = FixedProfile(0),
                data,
                modeltype = inv_modeltype,
            )
            n = get_nodes(case)[3]
            𝒯 = get_time_struct(case)
            𝒯ᴵⁿᵛ = strategic_periods(𝒯)

            # Test the investment variables
            # Capex 35 per unit against the savings of a unit of capacity: use saves
            # 10 - 4 = 6 in Sp1 and (10 - 9) * 2 = 2 in Sp2 (duration 2) where the demand
            # exceeds the capacity, the lower bound costs 0.2 * (4 + 4) = 1.6 in period 1
            # of Sp1 above 1.5
            # Capacity 1.5 to 2: periods 2 to 5 of Sp1 (duration 7) and 3 and 4 of Sp2
            #                    (duration 4), 6 * 7 - 1.6 + 2 * 4 = 48.4 > 35
            # Capacity 2 to 3: periods 3 and 4 of Sp1 (duration 4) and 4 of Sp2 (duration 2),
            #                  6 * 4 - 1.6 + 2 * 2 = 26.4 < 35
            # Sp1: investment of 2, capex 35 * 2 = 70
            # Sp2: no investment, the capacity of Sp1 remains
            # - EMB.constraints_capacity(m, n::HeatPump, 𝒯::TimeStructure, modeltype::EnergyModel)
            exp_val = StrategicProfile([2, 0])
            @test all(
                isapprox(value(m[:cap_add][n, t_inv]), exp_val[t_inv]; atol = TEST_ATOL)
            for t_inv ∈ 𝒯ᴵⁿᵛ)
            @test all(isapprox(value(m[:cap_inst][n, t]), 2; atol = TEST_ATOL) for t ∈ 𝒯)
            exp_val = StrategicProfile([35 * 2, 0])
            @test all(
                isapprox(value(m[:cap_capex][n, t_inv]), exp_val[t_inv]; atol = TEST_ATOL)
            for t_inv ∈ 𝒯ᴵⁿᵛ)

            # Test that the lower bound applies to the invested capacity
            # Sp1: capacity 2 in periods 2 to 5 (demand 2, 3, 4, 2), lower bound
            #      0.2 * 2 = 0.4 above the demand 0.3 in period 1
            # Sp2: demand followed up to the capacity 2
            # - EMB.constraints_capacity(m, n::HeatPump, 𝒯::TimeStructure, modeltype::EnergyModel)
            exp_val = StrategicProfile([
                OperationalProfile([0.4, 2, 2, 2, 2]),
                OperationalProfile([1, 1.5, 2, 2, 1.5]),
            ])
            @test all(
                isapprox(value(m[:cap_use][n, t]), exp_val[t]; atol = TEST_ATOL)
            for t ∈ 𝒯)

            # Test the objective
            # Cost Sp1: usage 4 * (0.4 + 2 + 3 * 4) = 57.6, surplus 0.1 * 4 = 0.4, deficit
            #           10 * (1 * 2 + 2 * 2) = 60, fixed OPEX 2 * 2 = 4
            # Cost Sp2: 2 * (usage 9 * (1 + 1.5 + 2 * 2 + 2 * 2 + 1.5 * 2) = 121.5, deficit
            #           10 * 1.5 * 2 = 30, fixed OPEX 2 * 2 = 4), weighted with the
            #           strategic duration 2
            # Capex: 70
            @test objective_value(m) ≈ -(57.6 + 0.4 + 60 + 4 + 2 * (121.5 + 30 + 4) + 70)
        end
    end

    # Test that a `HeatPump` can be read from and written to input files
    @testset "Input processing" begin
        # Test that the node is created from the input data
        # - EMInp.create_single_node(node_type::Type{HeatPump}, id, node_data::Dict, case_data::AbstractCaseData, storyline::AbstractStoryline, modeltype::EnergyModel)
        @testset "Reading" begin
            case, modeltype = hp_case()
            case_data = EMInp.CaseData(get_time_struct(case), get_products(case), modeltype)
            hp_data = Dict(
                "type" => "HeatPump",
                "capacity" => 3,
                "minimum_load" => 0.2,
                "temperature_source" => 29.475,
                "temperature_sink" => 90,
                "carnot_efficiency" => 0.5,
                "resource_heat" => "Heat_surplus",
                "resource_driving_force" => "Power",
                "OPEX_variable" => 1,
                "OPEX_fixed" => 2,
                "output" => Dict("Heat_usable" => 1),
            )
            args = ("heat pump", hp_data, case_data, BaseStoryline(), modeltype)
            hp = EMInp.create_single_node(EMInp.NODE_MAP["HeatPump"], args...)

            # Compare the heat pump with the heat pump of the case
            n_ref = get_nodes(case)[3]
            fnames = fieldnames(HeatPump)
            @test all(getproperty(hp, f) == getproperty(n_ref, f) for f ∈ fnames)
        end

        # Test that the node is written to and read from input files
        # - EMInp.input_map(node::HeatPump)
        @testset "Writing" begin
            # Write the case and read it again
            case, modeltype = hp_case()
            𝒯 = get_time_struct(case)
            dir = mktempdir()
            create_input_files(case, modeltype, dir; casename = "case_hp")
            case_inp, _ = setup_case(dir, OperationalModel, 𝒯, BaseCase("case_hp"))
            hp = only(filter(x -> isa(x, HeatPump), get_nodes(case_inp)))

            # Compare the heat pump with the heat pump of the case
            @test capacity(hp) == FixedProfile(3)
            @test opex_var(hp) == FixedProfile(1)
            @test opex_fixed(hp) == FixedProfile(2)
            @test Dict(p => outputs(hp, p) for p ∈ outputs(hp)) == Dict(heat_use => 1)
            @test node_data(hp) == ExtensionData[]
            @test EMH.cap_lower_bound(hp) == 0.2
            @test EMH.t_source(hp) == FixedProfile(29.475)
            @test EMH.t_sink(hp) == FixedProfile(90)
            @test EMH.eff_carnot(hp) == FixedProfile(0.5)
            @test EMH.heat_in_resource(hp) == heat_sur
            @test EMH.driving_force_resource(hp) == power
        end
    end
end
