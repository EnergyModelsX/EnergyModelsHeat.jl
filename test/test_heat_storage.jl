#! format: off
@testitem "AbstractTES" setup = [TestUtils] begin
    # Declare all resources of the case
    heat = ResourceCarrier("Heat", 0.0)
    co2  = ResourceEmit("CO₂", 1.0)

    # Declare the tested types of `AbstractTES`
    el_types = [ThermalEnergyStorage, BoundRateTES]

    # Declare the operational structure of the cases, the demand profiles of the two
    # strategic periods, and the representative periods of the check of the warning
    oper  = SimpleTimes([1, 1, 2, 2, 2])
    dem_a = [2, 2, 2, 2, 4.0]
    dem_b = [2, 2, 2, 2, 4.5]
    reps  = RepresentativePeriods(2, 16, [0.5, 0.5], [oper, oper])

    # Declare the investment model used in the investment test
    inv_modeltype = InvestmentModel(
        Dict(co2 => FixedProfile(100)),
        Dict(co2 => FixedProfile(0)),
        co2,
        0.0,
    )

    """
        tes_node(el_type; kwargs...)

    Create a node of the type `el_type` with the same values for the shared fields. The
    `ThermalEnergyStorage` has a charge capacity of 10 and a discharge capacity of 5, the
    `BoundRateTES` the rate factors `level_charge` and `level_discharge`.
    """
    function tes_node(
        el_type;
        level_cap = FixedProfile(20),
        heat_loss_factor = 0.1,
        level_charge = 0.125,
        level_discharge = 0.25,
        data = ExtensionData[],
    )
        level_par = StorCapOpexFixed(level_cap, FixedProfile(0.8))
        if el_type <: ThermalEnergyStorage
            return el_type(
                "TES",
                StorCapOpexFixed(FixedProfile(10), FixedProfile(0.5)),
                level_par,
                StorCapOpexFixed(FixedProfile(5), FixedProfile(0.2)),
                heat,
                heat_loss_factor,
                Dict(heat => 1),
                Dict(heat => 1),
                data,
            )
        else
            return el_type(
                "TES",
                level_par,
                heat,
                heat_loss_factor,
                level_charge,
                level_discharge,
                Dict(heat => 1),
                Dict(heat => 1),
                data,
            )
        end
    end

    """
        tes_case(; kwargs...)

    Create the `Case` and `modeltype` for the `AbstractTES` tests. A source with a capacity
    of 3 and a price of 1 supplies a demand that exceeds the capacity by 1 (strategic
    period 1) or 1.5 (strategic period 2) in the last operational period. The deficit
    penalty of 100 exceeds all costs of the source, so that the `TES` covers the peak if
    possible. The source never supplies more than required, and a `TES` that is charged as
    late as possible has a unique solution, as the loss of 0.1 of the level per period of
    duration 1 is paid with the source.
    """
    function tes_case(;
        el_type = ThermalEnergyStorage,
        𝒯 = TwoLevel([1, 2], oper; op_per_strat = 8.0),
        demand = StrategicProfile([OperationalProfile(dem_a), OperationalProfile(dem_b)]),
        level_cap = FixedProfile(20),
        heat_loss_factor = 0.1,
        level_charge = 0.125,
        level_discharge = 0.25,
        data = ExtensionData[],
        modeltype = OperationalModel(
            Dict(co2 => FixedProfile(100)),
            Dict(co2 => FixedProfile(0)),
            co2,
        ),
    )
        𝒫 = [heat, co2]
        𝒩 = [
            RefSource(
                "heat source",
                FixedProfile(3),
                FixedProfile(1),
                FixedProfile(0),
                Dict(heat => 1),
            ),
            tes_node(
                el_type;
                level_cap,
                heat_loss_factor,
                level_charge,
                level_discharge,
                data,
            ),
            RefSink(
                "heat demand",
                demand,
                Dict(:surplus => FixedProfile(0), :deficit => FixedProfile(100)),
                Dict(heat => 1),
            ),
        ]
        ℒ = [
            Direct("source-TES", 𝒩[1], 𝒩[2]),
            Direct("source-demand", 𝒩[1], 𝒩[3]),
            Direct("TES-demand", 𝒩[2], 𝒩[3]),
        ]
        return Case(𝒯, 𝒫, [𝒩, ℒ]), modeltype
    end

    function tes_model(; kwargs...)
        case, modeltype = tes_case(; kwargs...)
        m = create_model(case, modeltype)
        return m, case, modeltype
    end

    # Test that the fields of an `AbstractTES` are correctly checked
    @testset "Check functions" begin
        # Set the global to true to suppress the error message
        EMB.TEST_ENV = true

        # Declare the time structure and the demand with representative periods and the
        # message of the warning, which contains the type of a `ThermalEnergyStorage`
        𝒯 = TwoLevel(1, 1, reps; op_per_strat = 16.0)
        demand = RepresentativeProfile([
            OperationalProfile(dem_a),
            OperationalProfile(dem_b),
        ])
        warn_msg(el_type) =
            "Using `CyclicStrategic` with a `$(el_type)` and " *
            "`RepresentativePeriods` results in errors for the calculation of the heat " *
            "loss. It is not advised to utilize this `StorageBehavior`. Use instead " *
            "`CyclicRepresentative`."

        # - EMB.check_node(n::AbstractTES{T}, 𝒯::TimeStructure, modeltype::EnergyModel, check_timeprofiles::Bool)
        @testset "AbstractTES" begin
            el_type = ThermalEnergyStorage

            # Test that the default checks are called through a negative level capacity
            # - EMB.check_node_default(n::Storage, 𝒯::TimeStructure, modeltype::EnergyModel, check_timeprofiles::Bool)
            @test_throws AssertionError tes_model(; el_type, level_cap = FixedProfile(-20))

            # Test that a negative heat loss factor is caught
            @test_throws AssertionError tes_model(; el_type, heat_loss_factor = -0.1)

            # Test that a heat loss factor above 1 is caught
            @test_throws AssertionError tes_model(; el_type, heat_loss_factor = 1.1)

            # Test that the warning for `CyclicStrategic` and `RepresentativePeriods`
            # is thrown
            el_cyc = el_type{CyclicStrategic}
            @test_logs (:warn, warn_msg(el_cyc)) tes_model(; el_type = el_cyc, 𝒯, demand)
        end

        # - EMB.check_node(n::BoundRateTES{T}, 𝒯::TimeStructure, modeltype::EnergyModel, check_timeprofiles::Bool)
        @testset "BoundRateTES" begin
            el_type = BoundRateTES

            # Test that the default checks are called through a negative level capacity
            # - EMB.check_node_default(n::Storage, 𝒯::TimeStructure, modeltype::EnergyModel, check_timeprofiles::Bool)
            @test_throws AssertionError tes_model(; el_type, level_cap = FixedProfile(-20))

            # Test that a negative heat loss factor is caught
            @test_throws AssertionError tes_model(; el_type, heat_loss_factor = -0.1)

            # Test that a heat loss factor above 1 is caught
            @test_throws AssertionError tes_model(; el_type, heat_loss_factor = 1.1)

            # Test that a negative charge or discharge rate factor is caught
            @test_throws AssertionError tes_model(; el_type, level_charge = -0.1)
            @test_throws AssertionError tes_model(; el_type, level_discharge = -0.1)

            # Test that the warning for `CyclicStrategic` and `RepresentativePeriods`
            # is thrown
            el_cyc = el_type{CyclicStrategic}
            @test_logs (:warn, warn_msg(el_cyc)) tes_model(; el_type = el_cyc, 𝒯, demand)
        end

        # Set the global to false to allow for error messages again
        EMB.TEST_ENV = false
    end

    # Test that the utility functions of an `AbstractTES` return the correct values
    @testset "Utility functions" begin
        # Create the nodes and a time structure for the indexed extraction functions
        𝒯 = TwoLevel(2, 1, SimpleTimes(5, 1))
        nodes = [tes_node(el_type) for el_type ∈ el_types]
        n_tes, n_bnd = nodes

        @testset "Identification functions" begin
            # Functions of EnergyModelsBase
            @test all(!EMB.has_capacity(n) for n ∈ nodes)
            @test all(EMB.has_opex(n) for n ∈ nodes)
            @test all(EMB.has_input(n) for n ∈ nodes)
            @test all(EMB.has_output(n) for n ∈ nodes)
            @test all(!EMB.has_emissions(n) for n ∈ nodes)
            @test all(EMB.has_level_OPEX_fixed(n) for n ∈ nodes)
            @test all(!EMB.has_level_OPEX_var(n) for n ∈ nodes)
            @test all(has_charge(n) == isa(n, ThermalEnergyStorage) for n ∈ nodes)
            @test all(EMB.has_charge_cap(n) == isa(n, ThermalEnergyStorage) for n ∈ nodes)
            @test all(
                EMB.has_charge_OPEX_fixed(n) == isa(n, ThermalEnergyStorage)
            for n ∈ nodes)
            @test all(!EMB.has_charge_OPEX_var(n) for n ∈ nodes)
            @test all(has_discharge(n) == isa(n, ThermalEnergyStorage) for n ∈ nodes)
            @test all(
                EMB.has_discharge_cap(n) == isa(n, ThermalEnergyStorage)
            for n ∈ nodes)
            @test all(
                EMB.has_discharge_OPEX_fixed(n) == isa(n, ThermalEnergyStorage)
            for n ∈ nodes)
            @test all(!EMB.has_discharge_OPEX_var(n) for n ∈ nodes)
        end

        @testset "Extraction functions" begin
            𝒯ᴵⁿᵛ = strategic_periods(𝒯)

            @testset "$(nameof(typeof(n)))" for n ∈ nodes
                # Functions of EnergyModelsBase
                @test level(n) == StorCapOpexFixed(FixedProfile(20), FixedProfile(0.8))
                @test capacity(level(n)) == FixedProfile(20)
                @test all(capacity(level(n), t) == 20 for t ∈ 𝒯)
                @test opex_fixed(level(n)) == FixedProfile(0.8)
                @test all(opex_fixed(level(n), t_inv) == 0.8 for t_inv ∈ 𝒯ᴵⁿᵛ)
                @test storage_resource(n) == heat
                @test inputs(n) == [heat]
                @test inputs(n, heat) == 1
                @test outputs(n) == [heat]
                @test outputs(n, heat) == 1
                @test node_data(n) == ExtensionData[]

                # New functions of EnergyModelsHeat
                @test EMH.heat_loss_factor(n) == 0.1
            end

            # Functions of EnergyModelsBase for a single type
            @test charge(n_tes) == StorCapOpexFixed(FixedProfile(10), FixedProfile(0.5))
            @test all(capacity(charge(n_tes), t) == 10 for t ∈ 𝒯)
            @test opex_fixed(charge(n_tes)) == FixedProfile(0.5)
            @test all(opex_fixed(charge(n_tes), t_inv) == 0.5 for t_inv ∈ 𝒯ᴵⁿᵛ)
            @test discharge(n_tes) == StorCapOpexFixed(FixedProfile(5), FixedProfile(0.2))
            @test all(capacity(discharge(n_tes), t) == 5 for t ∈ 𝒯)
            @test opex_fixed(discharge(n_tes)) == FixedProfile(0.2)
            @test all(opex_fixed(discharge(n_tes), t_inv) == 0.2 for t_inv ∈ 𝒯ᴵⁿᵛ)

            # New functions of EnergyModelsHeat for a single type
            @test EMH.level_charge(n_bnd) == 0.125
            @test EMH.level_discharge(n_bnd) == 0.25
        end
    end

    # Test that all constructors of an `AbstractTES` result in the same node
    @testset "Constructor methods" begin
        level_par = StorCapOpexFixed(FixedProfile(20), FixedProfile(0.8))
        charge_par = StorCapOpexFixed(FixedProfile(10), FixedProfile(0.5))
        discharge_par = StorCapOpexFixed(FixedProfile(5), FixedProfile(0.2))
        in_out = (Dict(heat => 1), Dict(heat => 1))
        args = Dict(
            ThermalEnergyStorage =>
                ("TES", charge_par, level_par, discharge_par, heat, 0.1, in_out...),
            BoundRateTES => ("TES", level_par, heat, 0.1, 0.125, 0.25, in_out...),
        )
        is_equal(n, n_ref) =
            all(getproperty(n, f) == getproperty(n_ref, f) for f ∈ fieldnames(typeof(n_ref)))

        # Create the reference node through the inner constructor and test the
        # constructors with and without the field `data` and with and without the type
        # parameter for both types
        @testset "$(nameof(el_type))" for el_type ∈ el_types
            n_ref = el_type{CyclicRepresentative}(args[el_type]..., ExtensionData[])
            n_nod = el_type{CyclicRepresentative}(args[el_type]...)
            n_def = el_type(args[el_type]..., ExtensionData[])
            n_def_nod = el_type(args[el_type]...)
            @test all(typeof(n) == typeof(n_ref) for n ∈ [n_def, n_def_nod])
            @test all(is_equal(n, n_ref) for n ∈ [n_nod, n_def, n_def_nod])
        end

        # Test that the legacy constructors without the `discharge` parameter warn and
        # insert a `discharge` without a capacity
        @testset "Legacy constructors" begin
            args_leg = ("TES", charge_par, level_par, heat, 0.1, in_out...)
            n_ref = ThermalEnergyStorage{CyclicRepresentative}(
                "TES",
                charge_par,
                level_par,
                StorOpexVar(FixedProfile(0)),
                heat,
                0.1,
                in_out...,
                ExtensionData[],
            )
            msg = r"The used implementation of a `ThermalEnergyStorage` will be"

            n_leg = @test_logs (:warn, msg) ThermalEnergyStorage{CyclicRepresentative}(
                args_leg...,
            )
            @test is_equal(n_leg, n_ref)

            n_leg = @test_logs (:warn, msg) ThermalEnergyStorage{CyclicRepresentative}(
                args_leg...,
                ExtensionData[],
            )
            @test is_equal(n_leg, n_ref)

            n_leg = @test_logs (:warn, msg) ThermalEnergyStorage(
                args_leg...,
                ExtensionData[],
            )
            @test typeof(n_leg) == typeof(n_ref)
            @test is_equal(n_leg, n_ref)
        end
    end

    # Test that the constraints of an `AbstractTES` are correctly implemented
    @testset "Constraint implementation" begin
        function tes_standard_test(m, case)
            # Extract the individual elements
            n = get_nodes(case)[2]
            𝒯 = get_time_struct(case)
            𝒯ᴵⁿᵛ = strategic_periods(𝒯)

            # Reassign the values of the variables
            var_Δ_op = value.(m[:stor_level_Δ_op][n, :])
            var_level = value.(m[:stor_level][n, :])
            var_charge = value.(m[:stor_charge_use][n, :])
            var_discharge = value.(m[:stor_discharge_use][n, :])
            var_level_inst = value.(m[:stor_level_inst][n, :])

            # Test that the change in the level includes the loss of the level at the start
            # of the period, which is the previous level or the cyclic level of the
            # strategic period
            # - EMB.constraints_level_aux(m, n::AbstractTES, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel)
            # - EMB.constraints_level_iterate(m, n::AbstractTES, prev_pers::PreviousPeriods, cyclic_pers::CyclicPeriods, per, _::SimpleTimes, modeltype::EnergyModel)
            @test all(
                isapprox(
                    var_Δ_op[t],
                    var_charge[t] - var_discharge[t] -
                        var_level[something(t_prev, last(t_inv))] *
                        EMH.heat_loss_factor(n);
                    atol = TEST_ATOL,
                )
            for t_inv ∈ 𝒯ᴵⁿᵛ for (t_prev, t) ∈ withprev(t_inv))

            # Test that the level balance accounts for the duration of the period
            # - EMB.constraints_level_iterate(m, n::AbstractTES, prev_pers::PreviousPeriods, cyclic_pers::CyclicPeriods, per, _::SimpleTimes, modeltype::EnergyModel)
            @test all(
                isapprox(
                    var_level[t],
                    var_level[something(t_prev, last(t_inv))] + var_Δ_op[t] * duration(t);
                    atol = TEST_ATOL,
                )
            for t_inv ∈ 𝒯ᴵⁿᵛ for (t_prev, t) ∈ withprev(t_inv))

            # Test that the rates and the level of a `BoundRateTES` are bounded by the
            # installed level
            # - EMB.constraints_capacity(m, n::BoundRateTES, 𝒯::TimeStructure, modeltype::EnergyModel)
            if isa(n, BoundRateTES)
                @test all(var_level[t] ≲ var_level_inst[t] for t ∈ 𝒯)
                @test all(
                    var_discharge[t] ≲ var_level_inst[t] * EMH.level_discharge(n)
                for t ∈ 𝒯)
                @test all(var_charge[t] ≲ var_level_inst[t] * EMH.level_charge(n) for t ∈ 𝒯)
            end
        end

        # Create, optimize, and test the model through the standard tests
        tes_optimize = (; kwargs...) -> element_optimize(tes_model, tes_standard_test; kwargs...)

        # Declare the expected values of the base case, which are the same for both types
        # Charge, Sp1: peak 1 in period 5 needs level 2 / 0.8 = 2.5 in period 4 (0.25 lost
        #      in the duration 2 beside the discharge), the spare capacity 1 charges
        #      2 in period 4, the rest (2.5 - 2) / 0.8 = 0.625 of period 3 is
        #      charged with 0.3125 in the duration 2
        # Charge, Sp2: peak 1.5 needs level 3 / 0.8 = 3.75 in period 4, period 4 charges 1,
        #      period 3 (3.75 - 2) / 0.8 = 2.1875 with 1, period 2 the rest
        #      (2.1875 - 2) / 0.8 = 0.234375 with 0.234375 in the duration 1
        exp_charge = StrategicProfile([
            OperationalProfile([0, 0, 0.3125, 1, 0]),
            OperationalProfile([0, 0.234375, 1, 1, 0]),
        ])
        # Discharge, Sp1: peak 4 - 3 = 1 discharged in period 5
        # Discharge, Sp2: peak 4.5 - 3 = 1.5 discharged in period 5
        exp_discharge = StrategicProfile([
            OperationalProfile([0, 0, 0, 0, 1]),
            OperationalProfile([0, 0, 0, 0, 1.5]),
        ])
        # Level, Sp1: l3 = 0.3125 * 2, l4 = 0.625 + (1 - 0.0625) * 2,
        #      l5 = 2.5 - (1 + 0.25) * 2
        # Level, Sp2: l2 = 0.234375, l3 = 0.234375 + (1 - 0.0234375) * 2,
        #      l4 = 2.1875 + (1 - 0.21875) * 2, l5 = 3.75 - (1.5 + 0.375) * 2
        exp_level = StrategicProfile([
            OperationalProfile([0, 0, 0.625, 2.5, 0]),
            OperationalProfile([0, 0.234375, 2.1875, 3.75, 0]),
        ])
        # Change of the level, Sp1: 0.3125, 1 - 0.1 * 0.625, -1 - 0.1 * 2.5
        # Change of the level, Sp2: 0.234375, 1 - 0.1 * 0.234375, 1 - 0.1 * 2.1875,
        #      -1.5 - 0.1 * 3.75
        exp_Δ_op = StrategicProfile([
            OperationalProfile([0, 0, 0.3125, 0.9375, -1.25]),
            OperationalProfile([0, 0.234375, 0.9765625, 0.78125, -1.875]),
        ])
        # Heat lost, Sp1: charge 0.3125 * 2 + 1 * 2 minus discharge 1 * 2
        # Heat lost, Sp2: charge 0.234375 + 1 * 2 + 1 * 2 minus discharge 1.5 * 2
        exp_loss = StrategicProfile([0.625, 1.234375])
        # Cost of the source, Sp1: demand covered, 2 * (1 + 1 + 2 + 2) + 3 * 2 + 2.625 at
        #      price 1
        # Cost of the source, Sp2: demand covered, 2 * (1 + 1 + 2 + 2) + 3 * 2 + 4.234375
        #      at price 1
        exp_opex = StrategicProfile([20.625, 22.234375])

        @testset "Base case - $(nameof(el_type))" for el_type ∈ el_types
            m, case, modeltype = tes_optimize(; el_type)
            src, n, snk = get_nodes(case)
            𝒯 = get_time_struct(case)
            𝒯ᴵⁿᵛ = strategic_periods(𝒯)

            # Test that the installed level is fixed to the level capacity of the node
            # - EMB.constraints_capacity(m, n::BoundRateTES, 𝒯::TimeStructure, modeltype::EnergyModel)
            if el_type == BoundRateTES
                @test all(is_fixed(m[:stor_level_inst][n, t]) for t ∈ 𝒯)
                @test all(value(m[:stor_level_inst][n, t]) == 20 for t ∈ 𝒯)
            end

            # Test the charging of the storage
            # - EMB.constraints_level_iterate(m, n::AbstractTES, prev_pers::PreviousPeriods, cyclic_pers::CyclicPeriods, per, _::SimpleTimes, modeltype::EnergyModel)
            @test all(
                isapprox(value(m[:stor_charge_use][n, t]), exp_charge[t]; atol = TEST_ATOL)
            for t ∈ 𝒯)

            # Test the discharging of the storage
            # - EMB.constraints_level_iterate(m, n::AbstractTES, prev_pers::PreviousPeriods, cyclic_pers::CyclicPeriods, per, _::SimpleTimes, modeltype::EnergyModel)
            @test all(
                isapprox(
                    value(m[:stor_discharge_use][n, t]),
                    exp_discharge[t];
                    atol = TEST_ATOL,
                )
            for t ∈ 𝒯)

            # Test the level at the end of the periods
            # - EMB.constraints_level_iterate(m, n::AbstractTES, prev_pers::PreviousPeriods, cyclic_pers::CyclicPeriods, per, _::SimpleTimes, modeltype::EnergyModel)
            @test all(
                isapprox(value(m[:stor_level][n, t]), exp_level[t]; atol = TEST_ATOL)
            for t ∈ 𝒯)

            # Test the change of the level
            # - EMB.constraints_level_iterate(m, n::AbstractTES, prev_pers::PreviousPeriods, cyclic_pers::CyclicPeriods, per, _::SimpleTimes, modeltype::EnergyModel)
            @test all(
                isapprox(value(m[:stor_level_Δ_op][n, t]), exp_Δ_op[t]; atol = TEST_ATOL)
            for t ∈ 𝒯)

            # Test the heat lost in the storage
            # - EMB.constraints_level_iterate(m, n::AbstractTES, prev_pers::PreviousPeriods, cyclic_pers::CyclicPeriods, per, _::SimpleTimes, modeltype::EnergyModel)
            @test all(
                isapprox(
                    sum(
                        (
                            value(m[:flow_in][n, t, heat]) - value(m[:flow_out][n, t, heat])
                        ) * scale_op_sp(t_inv, t)
                    for t ∈ t_inv),
                    exp_loss[t_inv];
                    atol = TEST_ATOL,
                )
            for t_inv ∈ 𝒯ᴵⁿᵛ)

            # Test the deficit and the cost of the source
            # - EMB.constraints_level_iterate(m, n::AbstractTES, prev_pers::PreviousPeriods, cyclic_pers::CyclicPeriods, per, _::SimpleTimes, modeltype::EnergyModel)
            @test all(
                isapprox(value(m[:sink_deficit][snk, t]), 0; atol = TEST_ATOL)
            for t ∈ 𝒯)
            @test all(
                isapprox(value(m[:opex_var][src, t_inv]), exp_opex[t_inv]; atol = TEST_ATOL)
            for t_inv ∈ 𝒯ᴵⁿᵛ)

            # Test the objective
            # Sp1: source 20.625, fixed OPEX 0.8 * 20 (+ 0.5 * 10 + 0.2 * 5 for the TES)
            # Sp2: 2 * (source 22.234375 + fixed OPEX), duration 2
            # ThermalEnergyStorage: 20.625 + 22 + 2 * (22.234375 + 22) = 131.09375
            # BoundRateTES: 20.625 + 16 + 2 * (22.234375 + 16) = 113.09375
            exp_obj = Dict(ThermalEnergyStorage => -131.09375, BoundRateTES => -113.09375)
            @test objective_value(m) ≈ exp_obj[el_type] atol = TEST_ATOL
        end

        @testset "BoundRateTES" begin
            el_type = BoundRateTES

            @testset "Rate and level bounds" begin
                # Create and optimize the model with level 2, rates 0.4 * 2 = 0.8 and
                # 0.25 * 2 = 0.5, and a demand above the source in periods 4 and 5
                m, case, modeltype = tes_optimize(;
                    el_type,
                    demand = OperationalProfile([2, 2, 2, 4, 4]),
                    level_cap = FixedProfile(2),
                    level_charge = 0.4,
                    level_discharge = 0.25,
                )
                n = get_nodes(case)[2]
                𝒯 = get_time_struct(case)

                # Test that the charge rate is bounded
                # Sp1-Sp2: maximum rate 0.8 in period 3, period 2 charges
                #          (2 - 2 * 0.8) / 0.8 = 0.5 for the level 2 in period 3
                # - EMB.constraints_capacity(m, n::BoundRateTES, 𝒯::TimeStructure, modeltype::EnergyModel)
                exp_val = OperationalProfile([0, 0.5, 0.8, 0, 0])
                @test all(
                    isapprox(value(m[:stor_charge_use][n, t]), exp_val[t]; atol = TEST_ATOL)
                for t ∈ 𝒯)

                # Test that the level is bounded
                # Sp1-Sp2: level 2 in period 3, 2 - (0.5 + 0.2) * 2 = 0.6 in period 4 after
                #          the discharge 0.5 and the loss 0.2
                # - EMB.constraints_capacity(m, n::BoundRateTES, 𝒯::TimeStructure, modeltype::EnergyModel)
                exp_val = OperationalProfile([0, 0.5, 2, 0.6, 0])
                @test all(
                    isapprox(value(m[:stor_level][n, t]), exp_val[t]; atol = TEST_ATOL)
                for t ∈ 𝒯)

                # Test that the discharge rate is bounded
                # Sp1-Sp2: maximum rate 0.5 in period 4, the level 0.6 is discharged in
                #          period 5 with 0.6 / 2 - 0.06 = 0.24
                # - EMB.constraints_capacity(m, n::BoundRateTES, 𝒯::TimeStructure, modeltype::EnergyModel)
                exp_val = OperationalProfile([0, 0, 0, 0.5, 0.24])
                @test all(
                    isapprox(
                        value(m[:stor_discharge_use][n, t]),
                        exp_val[t];
                        atol = TEST_ATOL,
                    )
                for t ∈ 𝒯)
            end

            @testset "Investments" begin
                # Create and optimize the model with investments in the level of a
                # `BoundRateTES`, a unit of level discharges 0.4 and avoids the deficit
                # 0.4 * 2 * 100 = 80 for a capex of 50
                inv_data = StorageInvData(
                    level = NoStartInvData(
                        FixedProfile(50),
                        FixedProfile(10),
                        ContinuousInvestment(FixedProfile(0), FixedProfile(10)),
                    ),
                )
                data = ExtensionData[inv_data]
                m, case, modeltype = tes_optimize(;
                    el_type,
                    level_cap = FixedProfile(2),
                    level_charge = 1.0,
                    level_discharge = 1.0,
                    data,
                    modeltype = inv_modeltype,
                )
                n = get_nodes(case)[2]
                𝒯 = get_time_struct(case)
                𝒯ᴵⁿᵛ = strategic_periods(𝒯)

                # Test the investment in the level, which avoids the deficit
                # Sp1: level 2.5 for the discharge of 1, addition 0.5 to the initial level 2
                # Sp2: level 3.75 for the discharge of 1.5, addition 1.25 to the level of Sp1
                # - EMB.constraints_capacity(m, n::BoundRateTES, 𝒯::TimeStructure, modeltype::EnergyModel)
                exp_val = StrategicProfile([0.5, 1.25])
                @test all(
                    isapprox(
                        value(m[:stor_level_add][n, t_inv]),
                        exp_val[t_inv];
                        atol = TEST_ATOL,
                    )
                for t_inv ∈ 𝒯ᴵⁿᵛ)
                exp_val = StrategicProfile([2.5, 3.75])
                @test all(
                    isapprox(value(m[:stor_level_inst][n, t]), exp_val[t]; atol = TEST_ATOL)
                for t ∈ 𝒯)
                exp_val = StrategicProfile([50 * 0.5, 50 * 1.25])
                @test all(
                    isapprox(
                        value(m[:stor_level_capex][n, t_inv]),
                        exp_val[t_inv];
                        atol = TEST_ATOL,
                    )
                for t_inv ∈ 𝒯ᴵⁿᵛ)

                # Test the objective
                # Sp1: source 20.625, fixed OPEX 0.8 * 2.5, capex 25
                # Sp2: 2 * (source 22.234375 + fixed OPEX 0.8 * 3.75), duration 2,
                #      capex 62.5 not weighted
                @test objective_value(m) ≈ -(20.625 + 2 + 25 + 2 * (22.234375 + 3) + 62.5)
            end
        end
    end

    # Test that an `AbstractTES` can be read from and written to input files
    @testset "Input processing" begin
        # Declare the input data of the nodes of the case
        level_data = Dict(
            "storage_behavior" => "CyclicRepresentative",
            "level_parameters_type" => "StorCapOpexFixed",
            "level_capacity" => 20,
            "level_OPEX_fixed" => 0.8,
            "resource_stored" => "Heat",
            "heat_loss_factor" => 0.1,
            "input" => Dict("Heat" => 1),
            "output" => Dict("Heat" => 1),
        )
        tes_data = Dict(
            ThermalEnergyStorage => Dict(
                "type" => "ThermalEnergyStorage",
                "charge_parameters_type" => "StorCapOpexFixed",
                "charge_capacity" => 10,
                "charge_OPEX_fixed" => 0.5,
                "discharge_parameters_type" => "StorCapOpexFixed",
                "discharge_capacity" => 5,
                "discharge_OPEX_fixed" => 0.2,
                level_data...,
            ),
            BoundRateTES => Dict(
                "type" => "BoundRateTES",
                "charge_to_level_capacity_ratio" => 0.125,
                "discharge_to_level_capacity_ratio" => 0.25,
                level_data...,
            ),
        )

        # Declare the fields that differ between the types
        type_fields = Dict(
            ThermalEnergyStorage => [:charge, :discharge],
            BoundRateTES => [:level_charge, :level_discharge],
        )

        # Test that the nodes are created from the input data
        # - EMInp.create_single_node(node_type::Type{ThermalEnergyStorage}, id, node_data::Dict, case_data::AbstractCaseData, storyline::AbstractStoryline, modeltype::EnergyModel)
        # - EMInp.create_single_node(node_type::Type{BoundRateTES}, id, node_data::Dict, case_data::AbstractCaseData, storyline::AbstractStoryline, modeltype::EnergyModel)
        @testset "Reading - $(nameof(el_type))" for el_type ∈ el_types
            case, modeltype = tes_case(; el_type)
            case_data = EMInp.CaseData(get_time_struct(case), get_products(case), modeltype)
            node_type = EMInp.NODE_MAP[string(nameof(el_type))]
            args = (tes_data[el_type], case_data, BaseStoryline(), modeltype)
            n = EMInp.create_single_node(node_type, "TES", args...)

            # Compare the node with the node of the case
            n_ref = get_nodes(case)[2]
            fnames = fieldnames(el_type)
            @test typeof(n) == typeof(n_ref)
            @test all(getproperty(n, f) == getproperty(n_ref, f) for f ∈ fnames)
        end

        # Test that the discharge of a `ThermalEnergyStorage` is unlimited and without costs
        # if no discharge parameters are given
        # - EMInp.create_single_node(node_type::Type{ThermalEnergyStorage}, id, node_data::Dict, case_data::AbstractCaseData, storyline::AbstractStoryline, modeltype::EnergyModel)
        @testset "Reading without discharge" begin
            case, modeltype = tes_case()
            case_data = EMInp.CaseData(get_time_struct(case), get_products(case), modeltype)
            data_nodis = filter(
                p -> !startswith(first(p), "discharge"),
                tes_data[ThermalEnergyStorage],
            )
            args = ("TES", data_nodis, case_data, BaseStoryline(), modeltype)
            n = EMInp.create_single_node(ThermalEnergyStorage, args...)
            @test discharge(n) == StorOpexVar(FixedProfile(0))
        end

        # Test that the nodes are written to and read from input files
        # - EMInp.add_additional_fields!(map::OrderedDict{String,Any}, ::ThermalEnergyStorage)
        # - EMInp.add_additional_fields!(map::OrderedDict{String,Any}, ::BoundRateTES)
        @testset "Writing - $(nameof(el_type))" for el_type ∈ el_types
            # Write the case and read it again
            case, modeltype = tes_case(; el_type)
            𝒯 = get_time_struct(case)
            dir = mktempdir()
            create_input_files(case, modeltype, dir; casename = "case_tes")
            case_inp, _ = setup_case(dir, OperationalModel, 𝒯, BaseCase("case_tes"))
            n = only(filter(x -> isa(x, AbstractTES), get_nodes(case_inp)))

            # Compare the node with the node of the case
            n_ref = get_nodes(case)[2]
            @test typeof(n) == typeof(n_ref)
            @test level(n) == level(n_ref)
            @test storage_resource(n) == heat
            @test Dict(p => inputs(n, p) for p ∈ inputs(n)) == Dict(heat => 1)
            @test Dict(p => outputs(n, p) for p ∈ outputs(n)) == Dict(heat => 1)
            @test node_data(n) == ExtensionData[]
            @test EMH.heat_loss_factor(n) == 0.1

            # Compare the fields of a single type
            @test all(getproperty(n, f) == getproperty(n_ref, f) for f ∈ type_fields[el_type])
        end
    end
end
#! format: on
