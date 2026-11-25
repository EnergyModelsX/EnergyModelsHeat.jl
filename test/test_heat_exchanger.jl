#! format: off
@testitem "AbstractHeatExchanger" setup = [TestUtils] begin
    # Declare the tested types of `AbstractHeatExchanger` and the assumptions
    el_types = [HeatExchanger, EMH.DirectHeatUpgrade]
    assumptions = [EMH.EqualMassFlows, EMH.DifferentMassFlows]

    # Declare all resources of the case
    power = ResourceCarrier("Power", 0.0)
    gas = ResourceCarrier("Gas", 0.2)
    co2 = ResourceEmit("CO₂", 1.0)
    heat_sur = ResourceHeat("Surplus heat", 100, 60)
    heat_dh = ResourceHeat("District heat", 70, 40)

    """
        hx_case(; kwargs...)

    Create the `Case` and `modeltype` for the `AbstractHeatExchanger` tests.

    The surplus heat source (100 °C supply, 60 °C return) supplies the heat exchanger of type
    `el_type`, and a power source is added for every non-heat input. The district heating
    demand is supplied by the node. The supply temperature `t_dh_hot` of the district heating
    resource (return temperature 40 °C) alternates between 60 °C and 100 °C, so that both the
    plain branch (no upgrade) and the upgrade branch of a `DirectHeatUpgrade` occur, and that
    a `HeatExchanger` can use the surplus heat in the first only. The sink penalties are much
    higher than all costs, so that the demand is always the outflow of the node if possible.
    """
    function hx_case(;
        el_type = HeatExchanger,
        assumption = EMH.DifferentMassFlows,
        delta_t_min = 5,
        t_dh_hot = StrategicProfile([
            OperationalProfile([60, 100, 60, 100, 60]),
            OperationalProfile([100, 60, 60, 100, 60]),
        ]),
        demand = StrategicProfile([
            OperationalProfile([12, 24, 36, 12, 24]),
            OperationalProfile([36, 12, 24, 48, 24]),
        ]),
        cap = FixedProfile(100),
        input = el_type == HeatExchanger ? Dict(heat_sur => 1) :
                Dict(heat_sur => 1, power => 1),
        𝒯 = TwoLevel([1, 2], SimpleTimes([1, 1, 2, 2, 2]); op_per_strat = 8.0),
        modeltype = OperationalModel(
            Dict(co2 => FixedProfile(100)),
            Dict(co2 => FixedProfile(0)),
            co2,
        ),
    )
        heat_use = ResourceHeat("Usable heat", t_dh_hot, FixedProfile(40))
        𝒫 = [power, gas, heat_sur, heat_use, co2]

        # Sources of all non-heat inputs
        𝒫ᵉˣᵗ = [p for p ∈ keys(input) if !EMH.is_heat(p)]
        𝒩ᵉˣᵗ = [
            RefSource(
                "source $i",
                FixedProfile(100),
                FixedProfile(2),
                FixedProfile(0),
                Dict(p => 1),
            ) for (i, p) ∈ enumerate(𝒫ᵉˣᵗ)
        ]
        𝒩 = [
            el_type{assumption,typeof(delta_t_min)}(
                "element",
                cap,
                FixedProfile(0),
                FixedProfile(0),
                input,
                Dict(heat_use => 1),
                ExtensionData[],
                delta_t_min,
            ),
            RefSource(
                "surplus source",
                FixedProfile(100),
                FixedProfile(0.5),
                FixedProfile(0),
                Dict(heat_sur => 1),
            ),
            RefSink(
                "demand",
                demand,
                Dict(:surplus => FixedProfile(100), :deficit => FixedProfile(100)),
                Dict(heat_use => 1),
            ),
            𝒩ᵉˣᵗ...,
        ]
        ℒ = [
            Direct("surplus-element", 𝒩[2], 𝒩[1]),
            Direct("element-demand", 𝒩[1], 𝒩[3]),
            [Direct("source $i-element", n, 𝒩[1]) for (i, n) ∈ enumerate(𝒩ᵉˣᵗ)]...,
        ]
        return Case(𝒯, 𝒫, [𝒩, ℒ]), modeltype
    end

    function hx_model(; kwargs...)
        case, modeltype = hx_case(; kwargs...)
        m = create_model(case, modeltype)
        return m, case, modeltype
    end

    # Test that the fields of an `AbstractHeatExchanger` are correctly checked
    @testset "Check functions" begin
        # Set the global to true to suppress the error message
        EMB.TEST_ENV = true

        @testset "HeatExchanger" begin
            el_type = HeatExchanger

            # Test that the default checks are called through a negative capacity
            # - EMB.check_node_default(n::NetworkNode, 𝒯::TimeStructure, modeltype::EnergyModel, check_timeprofiles::Bool)
            @test_throws AssertionError hx_model(; el_type, cap = FixedProfile(-8))

            # FIXME: a negative `delta_t_min` is not caught, as the type has no check. Replace
            #        by `@test_throws AssertionError hx_model(; el_type, delta_t_min = -5)`
            #        once the check is implemented
            # - EMB.check_node(n::Node, 𝒯::TimeStructure, modeltype::EnergyModel, check_timeprofiles::Bool)
            @test isa(hx_model(; el_type, delta_t_min = -5)[1], JuMP.Model)

            # FIXME: a second input is caught by `only` while creating the model, not by a
            #        check. Replace by `@test_throws AssertionError hx_model(; el_type,
            #        input)` once the check is implemented
            # - EMB.constraints_flow_out(m, n::HeatExchanger{A,T}, 𝒯::TimeStructure, modeltype::EnergyModel)
            input = Dict(heat_sur => 1, power => 1)
            @test_throws ArgumentError hx_model(; el_type, input)
        end

        # Test that the fields of a `DirectHeatUpgrade` are correctly checked
        # - EMB.check_node(n::DirectHeatUpgrade{A,T}, 𝒯::TimeStructure, modeltype::EnergyModel, check_timeprofiles::Bool)
        @testset "DirectHeatUpgrade" begin
            el_type = EMH.DirectHeatUpgrade

            # Test that the default checks are called through a negative capacity
            # - EMB.check_node_default(n::NetworkNode, 𝒯::TimeStructure, modeltype::EnergyModel, check_timeprofiles::Bool)
            @test_throws AssertionError hx_model(; el_type, cap = FixedProfile(-8))

            # Test that an upgrade larger than 1 is detected
            # Sp1: ΔT_min = 70 gives (100 - 100 + 70) / (100 - 40) > 1 in the upgrade periods
            @test_throws AssertionError hx_model(; el_type, delta_t_min = 70)

            # FIXME: a second non-heat input is caught by `only` while creating the model,
            #        not by a check. Replace by `@test_throws AssertionError hx_model(;
            #        el_type, input)` once the check is implemented
            # - EMB.constraints_flow_in(m, n::DirectHeatUpgrade, 𝒯::TimeStructure, modeltype::EnergyModel)
            input = Dict(heat_sur => 1, power => 1, gas => 1)
            @test_throws ArgumentError hx_model(; el_type, input)
        end

        # FIXME: a second heat input or output is caught by `only`, not by a check. Replace
        #        both assertions by `@test_throws AssertionError EMH.pinch_data(n_in)`
        #        and `EMH.pinch_data(n_out)` once the check is implemented
        # - EMH.pinch_data(n::AbstractHeatExchanger)
        heat_other = ResourceHeat("Other heat", 80, 50)
        @testset "Pinch data - $(nameof(el_type))" for el_type ∈ el_types
            n_in = el_type(
                "element",
                FixedProfile(8),
                FixedProfile(1),
                FixedProfile(2),
                Dict(heat_sur => 1, heat_other => 1),
                Dict(heat_dh => 1),
                ExtensionData[],
                5,
            )
            n_out = el_type(
                "element",
                FixedProfile(8),
                FixedProfile(1),
                FixedProfile(2),
                Dict(heat_sur => 1),
                Dict(heat_dh => 1, heat_other => 1),
                ExtensionData[],
                5,
            )
            @test_throws ArgumentError EMH.pinch_data(n_in)
            @test_throws ArgumentError EMH.pinch_data(n_out)
        end

        # Set the global to false to allow for error messages again
        EMB.TEST_ENV = false
    end

    # Test that the utility functions of an `AbstractHeatExchanger` return the correct values
    @testset "Utility functions" begin
        𝒯 = TwoLevel(2, 1, SimpleTimes(2, 1))
        nodes = [
            el_type(
                "element",
                FixedProfile(8),
                FixedProfile(1),
                FixedProfile(2),
                Dict(heat_sur => 1, power => 1),
                Dict(heat_dh => 1),
                ExtensionData[],
                5,
            ) for el_type ∈ el_types
        ]

        @testset "Identification functions" begin
            # Functions of EnergyModelsBase
            @test all(EMB.has_capacity(n) for n ∈ nodes)
            @test all(EMB.has_opex(n) for n ∈ nodes)
            @test all(EMB.has_input(n) for n ∈ nodes)
            @test all(EMB.has_output(n) for n ∈ nodes)
            @test all(!EMB.has_emissions(n) for n ∈ nodes)
        end

        @testset "Extraction functions" begin
            𝒯ᴵⁿᵛ = strategic_periods(𝒯)

            @testset "$(nameof(typeof(n)))" for n ∈ nodes
                # Functions of EnergyModelsBase
                @test EMB.capacity(n) == FixedProfile(8)
                @test all(EMB.capacity(n, t) == 8 for t ∈ 𝒯)
                @test EMB.opex_var(n) == FixedProfile(1)
                @test all(EMB.opex_var(n, t) == 1 for t ∈ 𝒯)
                @test EMB.opex_fixed(n) == FixedProfile(2)
                @test all(EMB.opex_fixed(n, t_inv) == 2 for t_inv ∈ 𝒯ᴵⁿᵛ)
                @test Set(EMB.inputs(n)) == Set([heat_sur, power])
                @test EMB.inputs(n, heat_sur) == 1
                @test EMB.inputs(n, power) == 1
                @test EMB.outputs(n) == [heat_dh]
                @test EMB.outputs(n, heat_dh) == 1
                @test EMB.node_data(n) == ExtensionData[]
            end
        end

        @testset "Pinch data" begin
            # Test that the pinch data is created from the heat resources of the node
            # - EMH.pinch_data(n::AbstractHeatExchanger)
            exp_pd = (T_SH_hot = 100, T_SH_cold = 60, ΔT_min = 5, T_DH_hot = 70, T_DH_cold = 40)
            for n ∈ nodes
                pd = EMH.pinch_data(n)
                @test all(
                    getproperty(pd, f)[t] == exp_pd[f]
                for f ∈ fieldnames(PinchData), t ∈ 𝒯)
            end
        end

        @testset "Dispatch functions" begin
            # Pinch data with (T_SH_hot, T_SH_cold, ΔT_min, T_DH_hot, T_DH_cold) of
            #   1: (100, 60, 5, 70, 40), 2: (100, 60, 5, 100, 40),
            #   3: (100, 40, 5, 100, 40), 4: (100, 40, 5, 70, 40)
            temps = [(100, 60, 70), (100, 60, 100), (100, 40, 100), (100, 40, 70)]
            pds = [
                PinchData(
                    FixedProfile(sh_h),
                    FixedProfile(sh_c),
                    FixedProfile(5),
                    FixedProfile(dh_h),
                    FixedProfile(40),
                ) for (sh_h, sh_c, dh_h) ∈ temps
            ]

            # Test that the fraction of usable surplus heat depends on the assumption
            # 1: equal 30 / 40, different all (T_SH_cold ≥ T_DH_cold + ΔT_min)
            # 2, 3: no direct use as T_DH_hot > T_SH_hot - ΔT_min
            # 4: equal 30 / 60, different (100 - 45) / 60 (T_SH_cold < T_DH_cold + ΔT_min)
            # - EMH.dh_fraction(::Type{EqualMassFlows}, pd, t)
            # - EMH.dh_fraction(::Type{DifferentMassFlows}, pd, t)
            exp_frac = Dict(
                EMH.EqualMassFlows => [3 / 4, 0, 0, 1 / 2],
                EMH.DifferentMassFlows => [1, 0, 0, 11 / 12],
            )
            @test all(
                isapprox(EMH.dh_fraction(A, pd, t), exp_frac[A][i]; atol = TEST_ATOL)
            for A ∈ assumptions, (i, pd) ∈ enumerate(pds), t ∈ 𝒯)

            # Test that the five-temperature methods give the values of pd 1 and 4
            # - EMH.dh_fraction(::Type{EqualMassFlows}, T_SH_hot, T_SH_cold, ΔT_min, T_DH_hot, T_DH_cold)
            # - EMH.dh_fraction(::Type{DifferentMassFlows}, T_SH_hot, T_SH_cold, ΔT_min, T_DH_hot, T_DH_cold)
            @test all(
                isapprox(EMH.dh_fraction(A, 100, 60, 5, 70, 40), exp_frac[A][1]; atol = TEST_ATOL)
            for A ∈ assumptions)
            @test all(
                isapprox(EMH.dh_fraction(A, 100, 40, 5, 70, 40), exp_frac[A][4]; atol = TEST_ATOL)
            for A ∈ assumptions)

            # Test the power per unit of upgraded heat
            # 1, 4: no upgrade as T_DH_hot ≤ T_SH_hot - ΔT_min
            # 2: equal (100 - (40 + 100 - 60)) / 60, different (100 - 100 + 5) / 60
            # 3: both (100 - 100 + 5) / 60 (T_SH_cold < T_DH_cold + ΔT_min)
            # - EMH.dh_upgrade(::Type{EqualMassFlows}, pd, t)
            # - EMH.dh_upgrade(::Type{DifferentMassFlows}, pd, t)
            exp_upg = Dict(
                EMH.EqualMassFlows => [0, 1 / 3, 1 / 12, 0],
                EMH.DifferentMassFlows => [0, 1 / 12, 1 / 12, 0],
            )
            @test all(
                isapprox(EMH.dh_upgrade(A, pd, t), exp_upg[A][i]; atol = TEST_ATOL)
            for A ∈ assumptions, (i, pd) ∈ enumerate(pds), t ∈ 𝒯)

            # Test the upgradeable fraction of the surplus heat
            # 1, 2: all as T_SH_cold ≥ T_DH_cold + ΔT_min
            # 3, 4: (100 - 45) / 60 for both assumptions
            # - EMH.upgradeable_fraction(::Type{EqualMassFlows}, pd, t)
            # - EMH.upgradeable_fraction(::Type{DifferentMassFlows}, pd, t)
            exp_upgradeable = [1, 1, 11 / 12, 11 / 12]
            @test all(
                isapprox(
                    EMH.upgradeable_fraction(A, pd, t),
                    exp_upgradeable[i];
                    atol = TEST_ATOL,
                )
            for A ∈ assumptions, (i, pd) ∈ enumerate(pds), t ∈ 𝒯)

            # Test the share of the upgrade of the equal mass flow assumption
            # 1, 4: upgrade 0 of 0 + fraction, 2, 3: upgrade of upgrade + 0
            # - EMH.upgrade_fraction(pd, t)
            exp_upg_frac = [0, 1, 1, 0]
            @test all(
                isapprox(EMH.upgrade_fraction(pd, t), exp_upg_frac[i]; atol = TEST_ATOL)
            for (i, pd) ∈ enumerate(pds), t ∈ 𝒯)
        end
    end

    # Test that all constructors of an `AbstractHeatExchanger` result in the same node
    @testset "Constructor methods" begin
        args = (
            "element",
            FixedProfile(8),
            FixedProfile(1),
            FixedProfile(2),
            Dict(heat_sur => 1),
            Dict(heat_dh => 1),
            ExtensionData[],
            5,
        )
        @testset "$(nameof(el_type))" for el_type ∈ el_types
            fnames = fieldnames(el_type)
            n_ref = el_type{EMH.DifferentMassFlows,Int}(args...)
            n_def = el_type(args...)

            # Test that the outer constructor selects `DifferentMassFlows`
            @test all(
                getproperty(n_def, field) == getproperty(n_ref, field)
            for field ∈ fnames)
            @test typeof(n_def) == typeof(n_ref)
        end
    end

    # Test that the constraints of an `AbstractHeatExchanger` are correctly implemented
    @testset "Constraint implementation" begin
        function hx_standard_test(m, case)
            # Extract the individual elements
            n = get_nodes(case)[1]
            𝒯 = get_time_struct(case)
            A = first(typeof(n).parameters)
            pd = EMH.pinch_data(n)
            h_sur = only(filter(EMH.is_heat, EMB.inputs(n)))
            h_dh = only(filter(EMH.is_heat, EMB.outputs(n)))

            # Reassign the values of the variables
            var_in = value.(m[:flow_in][n, :, :])
            var_out = value.(m[:flow_out][n, :, :])

            if isa(n, EMH.DirectHeatUpgrade)
                p = only(filter(!EMH.is_heat, EMB.inputs(n)))
                𝒯ᵘᵖ = [t for t ∈ 𝒯 if EMH.dh_upgrade(A, pd, t) > 0]
                𝒯ᵖˡ = [t for t ∈ 𝒯 if EMH.dh_upgrade(A, pd, t) ≤ 0]

                # Test that the power input is linked to the capacity usage
                # - EMB.constraints_flow_in(m, n::DirectHeatUpgrade, 𝒯::TimeStructure, modeltype::EnergyModel)
                @test all(
                    isapprox(
                        var_in[t, p],
                        value(m[:cap_use][n, t]) * EMB.inputs(n, p);
                        atol = TEST_ATOL,
                    )
                for t ∈ 𝒯)

                # Test that the upgrade periods are limited by the power and the upgradeable
                # heat, and that the power is proportional to the outflow
                # - EMB.constraints_flow_out(m, n::DirectHeatUpgrade{A,T}, 𝒯::TimeStructure, modeltype::EnergyModel)
                @test all(
                    var_out[t, h_dh] ≲
                    var_in[t, p] + EMH.upgradeable_fraction(A, pd, t) * var_in[t, h_sur]
                for t ∈ 𝒯ᵘᵖ)
                @test all(
                    isapprox(
                        var_in[t, p],
                        EMH.dh_upgrade(A, pd, t) * var_out[t, h_dh];
                        atol = TEST_ATOL,
                    )
                for t ∈ 𝒯ᵘᵖ)

                # Test that the plain periods are limited by the usable fraction of the heat
                # - EMB.constraints_flow_out(m, n::DirectHeatUpgrade{A,T}, 𝒯::TimeStructure, modeltype::EnergyModel)
                @test all(
                    var_out[t, h_dh] ≲ EMH.dh_fraction(A, pd, t) * var_in[t, h_sur]
                for t ∈ 𝒯ᵖˡ)
            else
                # Test that the available heat is the usable fraction of the surplus heat
                # - EMB.constraints_flow_out(m, n::HeatExchanger{A,T}, 𝒯::TimeStructure, modeltype::EnergyModel)
                @test all(
                    isapprox(
                        var_out[t, h_dh],
                        EMH.dh_fraction(A, pd, t) * var_in[t, h_sur];
                        atol = TEST_ATOL,
                    )
                for t ∈ 𝒯)
            end
        end

        # Create, optimize, and test the model through the standard tests
        hx_optimize = (; kwargs...) -> element_optimize(hx_model, hx_standard_test; kwargs...)

        @testset "Base case" begin
            @testset "HeatExchanger" begin
                m, case, modeltype = hx_optimize(; el_type = HeatExchanger)
                n = get_nodes(case)[1]
                n_sink = get_nodes(case)[3]
                𝒯 = get_time_struct(case)
                heat_use = only(EMB.outputs(n))

                # Test the available heat as the demand in the usable periods
                # Sp1: usable in periods 1, 3, 5 (T_DH_hot = 60 °C), none in 2 and 4
                #      (T_DH_hot = 100 °C > 95 °C)
                # Sp2: usable in periods 2, 3, 5, none in 1 and 4
                # - EMB.constraints_flow_out(m, n::HeatExchanger{A,T}, 𝒯::TimeStructure, modeltype::EnergyModel)
                exp_out = StrategicProfile([
                    OperationalProfile([12, 0, 36, 0, 24]),
                    OperationalProfile([0, 12, 24, 0, 24]),
                ])
                @test all(
                    isapprox(value(m[:flow_out][n, t, heat_use]), exp_out[t]; atol = TEST_ATOL)
                for t ∈ 𝒯)

                # Test the surplus heat as equal to the outflow
                # Sp1-Sp2: fraction 1 as T_SH_cold = 60 °C ≥ T_DH_cold + ΔT_min = 45 °C
                # - EMB.constraints_flow_out(m, n::HeatExchanger{A,T}, 𝒯::TimeStructure, modeltype::EnergyModel)
                @test all(
                    isapprox(value(m[:flow_in][n, t, heat_sur]), exp_out[t]; atol = TEST_ATOL)
                for t ∈ 𝒯)

                # Test the unsupplied demand
                # Sp1: demand of periods 2 and 4 as no heat is available
                # Sp2: demand of periods 1 and 4 as no heat is available
                # - EMB.constraints_flow_out(m, n::HeatExchanger{A,T}, 𝒯::TimeStructure, modeltype::EnergyModel)
                exp_def = StrategicProfile([
                    OperationalProfile([0, 24, 0, 12, 0]),
                    OperationalProfile([36, 0, 0, 48, 0]),
                ])
                @test all(
                    isapprox(value(m[:sink_deficit][n_sink, t]), exp_def[t]; atol = TEST_ATOL)
                for t ∈ 𝒯)

                # Test the objective
                # Sp1: deficit 100 * (24 * 1 + 12 * 2), surplus source
                #      0.5 * (12 * 1 + 36 * 2 + 24 * 2)
                # Sp2: 2 * (deficit 100 * (36 * 1 + 48 * 2) + surplus source
                #      0.5 * (12 * 1 + 24 * 2 + 24 * 2)), duration 2
                @test objective_value(m) ≈ -(4800 + 66 + 2 * (13200 + 54)) atol = TEST_ATOL
            end

            @testset "DirectHeatUpgrade" begin
                m, case, modeltype = hx_optimize(; el_type = EMH.DirectHeatUpgrade)
                n = get_nodes(case)[1]
                𝒯 = get_time_struct(case)
                heat_use = only(EMB.outputs(n))

                # Reassign the values of the variables
                var_in = value.(m[:flow_in][n, :, :])

                # Test that the outflow is the demand
                # Sp1-Sp2: the demand, as the sink penalties exceed all costs; plain branch
                #          for T_DH_hot = 60 °C, upgrade branch for 100 °C > 95 °C
                # - EMB.constraints_flow_out(m, n::DirectHeatUpgrade{A,T}, 𝒯::TimeStructure, modeltype::EnergyModel)
                exp_out = StrategicProfile([
                    OperationalProfile([12, 24, 36, 12, 24]),
                    OperationalProfile([36, 12, 24, 48, 24]),
                ])
                @test all(
                    isapprox(value(m[:flow_out][n, t, heat_use]), exp_out[t]; atol = TEST_ATOL)
                for t ∈ 𝒯)

                # Test the power input
                # Sp1: upgrade 1/12 of the outflow in periods 2 and 4, no power otherwise
                # Sp2: upgrade 1/12 of the outflow in periods 1 and 4, no power otherwise
                # - EMB.constraints_flow_out(m, n::DirectHeatUpgrade{A,T}, 𝒯::TimeStructure, modeltype::EnergyModel)
                fac_pow = StrategicProfile([
                    OperationalProfile([0, 1 / 12, 0, 1 / 12, 0]),
                    OperationalProfile([1 / 12, 0, 0, 1 / 12, 0]),
                ])
                @test all(
                    isapprox(var_in[t, power], fac_pow[t] * exp_out[t]; atol = TEST_ATOL)
                for t ∈ 𝒯)

                # Test the capacity usage
                # Sp1-Sp2: the power input, as the input ratio of the power is 1
                # - EMB.constraints_flow_in(m, n::DirectHeatUpgrade, 𝒯::TimeStructure, modeltype::EnergyModel)
                @test all(
                    isapprox(value(m[:cap_use][n, t]), fac_pow[t] * exp_out[t]; atol = TEST_ATOL)
                for t ∈ 𝒯)

                # Test the surplus heat
                # Sp1: the outflow in the plain periods (fraction 1), 11/12 of it in periods
                #      2 and 4 (the rest is covered by the power)
                # Sp2: the same, with the upgrade periods 1 and 4
                # - EMB.constraints_flow_out(m, n::DirectHeatUpgrade{A,T}, 𝒯::TimeStructure, modeltype::EnergyModel)
                fac_in = StrategicProfile([
                    OperationalProfile([1, 11 / 12, 1, 11 / 12, 1]),
                    OperationalProfile([11 / 12, 1, 1, 11 / 12, 1]),
                ])
                @test all(
                    isapprox(var_in[t, heat_sur], fac_in[t] * exp_out[t]; atol = TEST_ATOL)
                for t ∈ 𝒯)

                # Test the objective
                # Sp1: surplus source 0.5 * (12 * 1 + 22 * 1 + 36 * 2 + 11 * 2 + 24 * 2),
                #      power source 2 * (2 * 1 + 1 * 2)
                # Sp2: 2 * (surplus source 0.5 * (33 * 1 + 12 * 1 + 24 * 2 + 44 * 2
                #      + 24 * 2) + power source 2 * (3 * 1 + 4 * 2)), duration 2
                @test objective_value(m) ≈ -(88 + 8 + 2 * (114.5 + 22)) atol = TEST_ATOL
            end
        end

        # Test that the equal mass flows change the heat inflow and the power input
        @testset "Equal mass flows" begin
            @testset "HeatExchanger" begin
                m, case, modeltype = hx_optimize(;
                    el_type = HeatExchanger,
                    assumption = EMH.EqualMassFlows,
                )
                n = get_nodes(case)[1]
                𝒯 = get_time_struct(case)

                # Test the surplus heat as twice the outflow
                # Sp1-Sp2: fraction (60 - 40) / (100 - 60) = 1/2 in the usable periods
                # - EMB.constraints_flow_out(m, n::HeatExchanger{A,T}, 𝒯::TimeStructure, modeltype::EnergyModel)
                exp_in = StrategicProfile([
                    OperationalProfile([24, 0, 72, 0, 48]),
                    OperationalProfile([0, 24, 48, 0, 48]),
                ])
                @test all(
                    isapprox(value(m[:flow_in][n, t, heat_sur]), exp_in[t]; atol = TEST_ATOL)
                for t ∈ 𝒯)
            end

            @testset "DirectHeatUpgrade" begin
                m, case, modeltype = hx_optimize(;
                    el_type = EMH.DirectHeatUpgrade,
                    assumption = EMH.EqualMassFlows,
                )
                n = get_nodes(case)[1]
                𝒯 = get_time_struct(case)

                # Reassign the values of the variables
                var_in = value.(m[:flow_in][n, :, :])

                # Test the power input
                # Sp1: upgrade 1/3 of the outflow in periods 2 and 4, no power otherwise
                # Sp2: upgrade 1/3 of the outflow in periods 1 and 4, no power otherwise
                # - EMB.constraints_flow_out(m, n::DirectHeatUpgrade{A,T}, 𝒯::TimeStructure, modeltype::EnergyModel)
                exp_pow = StrategicProfile([
                    OperationalProfile([0, 8, 0, 4, 0]),
                    OperationalProfile([12, 0, 0, 16, 0]),
                ])
                @test all(
                    isapprox(var_in[t, power], exp_pow[t]; atol = TEST_ATOL)
                for t ∈ 𝒯)

                # Test the surplus heat
                # Sp1-Sp2: twice the outflow in the plain periods (fraction 1/2), 2/3 of it
                #          in the upgrade periods (the rest is covered by the power)
                # - EMB.constraints_flow_out(m, n::DirectHeatUpgrade{A,T}, 𝒯::TimeStructure, modeltype::EnergyModel)
                exp_in = StrategicProfile([
                    OperationalProfile([24, 16, 72, 8, 48]),
                    OperationalProfile([24, 24, 48, 32, 48]),
                ])
                @test all(
                    isapprox(var_in[t, heat_sur], exp_in[t]; atol = TEST_ATOL)
                for t ∈ 𝒯)
            end
        end
    end
end
