@testmodule TESTestData begin
    using HiGHS
    using JuMP

    using EnergyModelsBase
    using EnergyModelsHeat
    using TimeStruct

    # Define the different resources and their emission intensity in tCO2/MWh
    power    = ResourceCarrier("Power", 0.0)
    heat_use = ResourceCarrier("Heat_usable", 0.0)
    co2      = ResourceEmit("CO₂", 1.0)

    function tes_test_case(;
        type = ThermalEnergyStorage,
        level_cap = FixedProfile(20),
        level_opex = FixedProfile(0.8),
        charge_cap = FixedProfile(10),
        charge_opex = FixedProfile(0.5),
        discharge_cap = FixedProfile(5),
        discharge_opex = FixedProfile(0.2),
        stor_res = heat_use,
        heat_loss_factor = 0.05,
        input = Dict(heat_use => 1),
        output = Dict(heat_use => 1),
        level_charge = 0.125,
        level_discharge = 0.25,
        levels_charge = [0.1, 0.5, 0.9],
        rates_charge = [1.0, 0.7, 0.4],
        levels_discharge = [0.1, 0.5, 0.9],
        rates_discharge = [0.2, 0.6, 1.0],
        supply_cap = FixedProfile(0.7),
        oper = SimpleTimes(4, 2),
        data = ExtensionData[],
        modeltype = OperationalModel(
            Dict(co2 => FixedProfile(10)),
            Dict(co2 => FixedProfile(0)),
            co2,
        ),
    )
        # Creation of the products vector
        𝒫 = [power, heat_use, co2]

        # Creation of the time structure
        𝒯 = TwoLevel(2, 1, oper; op_per_strat = 8)

        if type <: ThermalEnergyStorage
            tes = type(
                "TES",
                StorCapOpexFixed(charge_cap, charge_opex),
                StorCapOpexFixed(level_cap, level_opex),
                StorCapOpexFixed(discharge_cap, discharge_opex),
                stor_res,
                heat_loss_factor,
                input,
                output,
            )
        elseif type <: BoundRateTES
            tes = type(
                "TES",
                StorCapOpexFixed(level_cap, level_opex),
                stor_res,
                heat_loss_factor,
                level_charge,
                level_discharge,
                input,
                output,
            )
        elseif type <: LevelDependentRateTES
            tes = type(
                "TES",
                StorCap(charge_cap),
                StorCap(level_cap),
                StorCap(discharge_cap),
                stor_res,
                heat_loss_factor,
                levels_charge,
                rates_charge,
                levels_discharge,
                rates_discharge,
                input,
                output,
                data,
            )
        end

        # Create the test nodes
        𝒩 = [
            RefSource(
                "surplus heat source",
                supply_cap,
                FixedProfile(0),
                FixedProfile(0),
                Dict(heat_use => 1),
            ),
            tes,
            RefSink(
                "heat demand",
                OperationalProfile([0.2, 0.2, 0.4, 1.6]),
                Dict(:surplus => FixedProfile(0), :deficit => FixedProfile(1e6)),
                Dict(heat_use => 1),
            ),
        ]

        # Connect all nodes with the availability node for the overall energy/mass balance
        ℒ = [
            Direct("source-TES", 𝒩[1], 𝒩[2]),
            Direct("source-demand", 𝒩[1], 𝒩[3]),
            Direct("TES-demand", 𝒩[2], 𝒩[3]),
        ]

        # Input data structure and modeltype creation
        case = Case(𝒯, 𝒫, [𝒩, ℒ])
        optimizer = optimizer_with_attributes(HiGHS.Optimizer, MOI.Silent() => true)
        m = create_model(case, modeltype)
        set_optimizer(m, optimizer)
        return m, case, modeltype
    end
end

@testitem "ThermalEnergyStorage" setup = [TESTestData] begin
    using JuMP
    using EnergyModelsBase
    using TimeStruct
    const EMH = EnergyModelsHeat

    # Create the case and modeltype
    m, case, modeltype = TESTestData.tes_test_case()
    optimize!(m)

    # Extract the individual elements and resources
    tes = get_nodes(case)[2]
    heat_use = get_products(case)[2]
    𝒯 = get_time_struct(case)
    𝒯ᴵⁿᵛ = strategic_periods(𝒯)
    lvl = value.(m[:stor_level][tes, :])

    @testset "ThermalEnergyStorage - Utility functions" begin
        # Test the EMB extraction functions
        @test charge(tes) == StorCapOpexFixed(FixedProfile(10), FixedProfile(0.5))
        @test level(tes) == StorCapOpexFixed(FixedProfile(20), FixedProfile(0.8))
        @test discharge(tes) == StorCapOpexFixed(FixedProfile(5), FixedProfile(0.2))
        @test storage_resource(tes) == heat_use
        @test inputs(tes) == [heat_use]
        @test outputs(tes) == [heat_use]
        @test node_data(tes) == ExtensionData[]

        # Test the EMHEat extraction functions
        @test EMH.heat_loss_factor(tes) == 0.05
    end

    @testset "ThermalEnergyStorage - Constructor" begin
        tes_1 = ThermalEnergyStorage{CyclicRepresentative}(
            "TES",
            StorCapOpexFixed(FixedProfile(10), FixedProfile(0.5)),
            StorCapOpexFixed(FixedProfile(20), FixedProfile(0.8)),
            StorOpexVar(FixedProfile(0)),
            heat_use,
            0.05,
            Dict(heat_use => 1),
            Dict(heat_use => 1),
            ExtensionData[],
        )
        tes_2 = ThermalEnergyStorage{CyclicRepresentative}(
            "TES",
            StorCapOpexFixed(FixedProfile(10), FixedProfile(0.5)),
            StorCapOpexFixed(FixedProfile(20), FixedProfile(0.8)),
            StorOpexVar(FixedProfile(0)),
            heat_use,
            0.05,
            Dict(heat_use => 1),
            Dict(heat_use => 1),
        )
        tes_3 = ThermalEnergyStorage(
            "TES",
            StorCapOpexFixed(FixedProfile(10), FixedProfile(0.5)),
            StorCapOpexFixed(FixedProfile(20), FixedProfile(0.8)),
            StorOpexVar(FixedProfile(0)),
            heat_use,
            0.05,
            Dict(heat_use => 1),
            Dict(heat_use => 1),
            ExtensionData[],
        )
        tes_4 = ThermalEnergyStorage{CyclicRepresentative}(
            "TES",
            StorCapOpexFixed(FixedProfile(10), FixedProfile(0.5)),
            StorCapOpexFixed(FixedProfile(20), FixedProfile(0.8)),
            heat_use,
            0.05,
            Dict(heat_use => 1),
            Dict(heat_use => 1),
            ExtensionData[],
        )
        tes_5 = ThermalEnergyStorage{CyclicRepresentative}(
            "TES",
            StorCapOpexFixed(FixedProfile(10), FixedProfile(0.5)),
            StorCapOpexFixed(FixedProfile(20), FixedProfile(0.8)),
            heat_use,
            0.05,
            Dict(heat_use => 1),
            Dict(heat_use => 1),
        )
        tes_6 = ThermalEnergyStorage(
            "TES",
            StorCapOpexFixed(FixedProfile(10), FixedProfile(0.5)),
            StorCapOpexFixed(FixedProfile(20), FixedProfile(0.8)),
            heat_use,
            0.05,
            Dict(heat_use => 1),
            Dict(heat_use => 1),
            ExtensionData[],
        )
        for field ∈ fieldnames(ThermalEnergyStorage)
            @test getproperty(tes_1, field) == getproperty(tes_2, field)
            @test getproperty(tes_1, field) == getproperty(tes_3, field)
            @test getproperty(tes_1, field) == getproperty(tes_4, field)
            @test getproperty(tes_1, field) == getproperty(tes_5, field)
            @test getproperty(tes_1, field) == getproperty(tes_6, field)
        end
    end

    @testset "ThermalEnergyStorage - Constraints-level" begin
        # Test that the loss is correctly included
        # - EMB.constraints_level_iterate(m, n::AbstractThermalEnergyStor, ...)
        # Test that the level balance is correct in the first periods
        @test all(
            isapprox(
                lvl[t],
                lvl[t_prev] +
                value.(m[:stor_level_Δ_op][tes, t]) * duration(t) -
                lvl[t_prev] * EMH.heat_loss_factor(tes) * duration(t);
                atol = 1e-6) for
            t_inv ∈ 𝒯ᴵⁿᵛ for (t_prev, t) ∈ withprev(t_inv) if !isnothing(t_prev)
        )

        # Test that the level balance is correct in the subsequent periods
        @test all(
            isapprox(
                lvl[t],
                lvl[last(t_inv)] +
                value.(m[:stor_level_Δ_op][tes, t]) * duration(t) -
                lvl[last(t_inv)] * EMH.heat_loss_factor(tes) * duration(t);
                atol = 1e-6) for
            t_inv ∈ 𝒯ᴵⁿᵛ for (t_prev, t) ∈ withprev(t_inv) if isnothing(t_prev)
        )

        # Test that the total loss is correct
        heat_stored = sum(lvl[t] * duration(t) for t ∈ 𝒯)
        heat_in = sum(value.(m[:flow_in][tes, t, heat_use]) * duration(t) for t ∈ 𝒯)
        heat_out = sum(value.(m[:flow_out][tes, t, heat_use]) * duration(t) for t ∈ 𝒯)
        @test heat_stored * EMH.heat_loss_factor(tes) ≈ heat_in - heat_out
        @test heat_in - heat_out ≈ 0.83456 atol = 1e-3
    end
end

@testitem "BoundRateTES" setup = [TESTestData] begin
    using JuMP
    using EnergyModelsBase
    using TimeStruct
    const EMH = EnergyModelsHeat

    # Create the case and modeltype
    type = BoundRateTES
    level_cap = FixedProfile(2)
    supply_cap = OperationalProfile([0.4, 0.7, 1.0, 0.7])
    m, case, modeltype = TESTestData.tes_test_case(; type, level_cap)
    optimize!(m)

    # Extract the individual elements and resources
    tes = get_nodes(case)[2]
    heat_use = get_products(case)[2]
    𝒯 = get_time_struct(case)
    𝒯ᴵⁿᵛ = strategic_periods(𝒯)
    lvl = value.(m[:stor_level][tes, :])

    @testset "BoundRateTES - Utility functions" begin
        # Test the EMB extraction functions
        @test level(tes) == StorCapOpexFixed(FixedProfile(2), FixedProfile(0.8))
        @test storage_resource(tes) == heat_use
        @test inputs(tes) == [heat_use]
        @test outputs(tes) == [heat_use]
        @test node_data(tes) == ExtensionData[]

        # Test the EMHEat extraction functions
        @test EMH.heat_loss_factor(tes) == 0.05
        @test EMH.level_charge(tes) == 0.125
        @test EMH.level_discharge(tes) == 0.25
    end

    @testset "BoundRateTES - Constructor" begin
        tes_1 = BoundRateTES{CyclicRepresentative}(
            "TES",
            StorCapOpexFixed(FixedProfile(20), FixedProfile(0.8)),
            heat_use,
            0.2,
            0.25,
            0.05,
            Dict(heat_use => 1),
            Dict(heat_use => 1),
            ExtensionData[],
        )
        tes_2 = BoundRateTES{CyclicRepresentative}(
            "TES",
            StorCapOpexFixed(FixedProfile(20), FixedProfile(0.8)),
            heat_use,
            0.2,
            0.25,
            0.05,
            Dict(heat_use => 1),
            Dict(heat_use => 1),
        )
        tes_3 = BoundRateTES(
            "TES",
            StorCapOpexFixed(FixedProfile(20), FixedProfile(0.8)),
            heat_use,
            0.2,
            0.25,
            0.05,
            Dict(heat_use => 1),
            Dict(heat_use => 1),
            ExtensionData[],
        )
        for field ∈ fieldnames(BoundRateTES)
            @test getproperty(tes_1, field) == getproperty(tes_2, field)
            @test getproperty(tes_1, field) == getproperty(tes_3, field)
        end
    end

    @testset "BoundRateTES - Constraints-level" begin
        # Test that the loss is correctly included
        # - EMB.constraints_level_iterate(m, n::AbstractThermalEnergyStor, ...)
        # Test that the level balance is correct in the first periods
        @test all(
            isapprox(
                lvl[t],
                lvl[t_prev] +
                value.(m[:stor_level_Δ_op][tes, t]) * duration(t) -
                lvl[t_prev] * EMH.heat_loss_factor(tes) * duration(t);
                atol = 1e-6) for
            t_inv ∈ 𝒯ᴵⁿᵛ for (t_prev, t) ∈ withprev(t_inv) if !isnothing(t_prev)
        )

        # Test that the level balance is correct in the subsequent periods
        @test all(
            isapprox(
                lvl[t],
                lvl[last(t_inv)] +
                value.(m[:stor_level_Δ_op][tes, t]) * duration(t) -
                lvl[last(t_inv)] * EMH.heat_loss_factor(tes) * duration(t);
                atol = 1e-6) for
            t_inv ∈ 𝒯ᴵⁿᵛ for (t_prev, t) ∈ withprev(t_inv) if isnothing(t_prev)
        )

        # Test that the total loss is correct
        heat_stored = sum(lvl[t] * duration(t) for t ∈ 𝒯)
        heat_in = sum(value.(m[:flow_in][tes, t, heat_use]) * duration(t) for t ∈ 𝒯)
        heat_out = sum(value.(m[:flow_out][tes, t, heat_use]) * duration(t) for t ∈ 𝒯)
        @test heat_stored * EMH.heat_loss_factor(tes) ≈ heat_in - heat_out
        @test heat_in - heat_out ≈ 0.39780 atol = 1e-3

        # Test that the capacity limits are enforced
        # - EMB.constraints_capacity(m, n::BoundRateTES, 𝒯::TimeStructure, modeltype::EnergyModel)
        @test all(lvl[t] ≤ capacity(level(tes), t) - 0.5 for t ∈ 𝒯)
        @test all(value.(m[:stor_level_inst][tes, t]) ≈ capacity(level(tes), t) for t ∈ 𝒯)

        @test all(
            value.(m[:stor_charge_use][tes, t]) ≤ capacity(level(tes), t) * 0.125 + 1e-6
            for
            t ∈ 𝒯
        )
        @test sum(value.(m[:stor_charge_use][tes, t]) ≈ 0.25 for t ∈ 𝒯) == 4

        @test all(
            value.(m[:stor_discharge_use][tes, t]) ≤ capacity(level(tes), t) * 0.25 + 1e-6
            for t ∈ 𝒯
        )
        @test sum(value.(m[:stor_discharge_use][tes, t]) ≈ 0.5 for t ∈ 𝒯) == 2
    end
end

@testitem "LevelDependentRateTES" setup = [TESTestData] begin
    using JuMP
    using EnergyModelsBase
    using TimeStruct
    const EMH = EnergyModelsHeat

    # Create the case and modeltype
    type = LevelDependentRateTES
    m, case, modeltype = TESTestData.tes_test_case(; type)
    optimize!(m)

    # Extract the individual elements and resources
    tes = get_nodes(case)[2]
    heat_use = get_products(case)[2]
    𝒯 = get_time_struct(case)
    𝒯ᴵⁿᵛ = strategic_periods(𝒯)
    lvl = value.(m[:stor_level][tes, :])

    @testset "LevelDependentRateTES - Utility functions" begin
        # Test the EMB extraction functions
        @test charge(tes) == StorCap(FixedProfile(10))
        @test level(tes) == StorCap(FixedProfile(20))
        @test discharge(tes) == StorCap(FixedProfile(5))
        @test storage_resource(tes) == heat_use
        @test inputs(tes) == [heat_use]
        @test outputs(tes) == [heat_use]
        @test node_data(tes) == ExtensionData[]

        # Test the EMHEat extraction functions
        @test EMH.heat_loss_factor(tes) == 0.05
        @test EMH.level_points(EMH.charge_bounds(tes)) == [0.0, 0.1, 0.5, 0.9, 1.0]
        @test EMH.rate_points(EMH.charge_bounds(tes)) == [1.0, 1.0, 0.7, 0.4, 0.0]
        @test EMH.level_points(EMH.discharge_bounds(tes)) == [0.0, 0.1, 0.5, 0.9, 1.0]
        @test EMH.rate_points(EMH.discharge_bounds(tes)) == [0.0, 0.2, 0.6, 1.0, 1.0]
    end

    @testset "LevelDependentRateTES - Constructor" begin
        bounds_c = ChargeStorBounds([0.1, 0.5, 0.9], [1.0, 0.7, 0.4])
        bounds_d = DischargeStorBounds([0.1, 0.5, 0.9], [0.2, 0.6, 1.0])
        tes_1 = LevelDependentRateTES{CyclicRepresentative}(
            "TES",
            StorCap(FixedProfile(10)),
            StorCap(FixedProfile(20)),
            StorCap(FixedProfile(5)),
            heat_use,
            0.05,
            bounds_c,
            bounds_d,
            Dict(heat_use => 1),
            Dict(heat_use => 1),
            ExtensionData[],
        )
        tes_2 = LevelDependentRateTES{CyclicRepresentative}(
            "TES",
            StorCap(FixedProfile(10)),
            StorCap(FixedProfile(20)),
            StorCap(FixedProfile(5)),
            heat_use,
            0.05,
            bounds_c,
            bounds_d,
            Dict(heat_use => 1),
            Dict(heat_use => 1),
        )
        tes_3 = LevelDependentRateTES(
            "TES",
            StorCap(FixedProfile(10)),
            StorCap(FixedProfile(20)),
            StorCap(FixedProfile(5)),
            heat_use,
            0.05,
            bounds_c,
            bounds_d,
            Dict(heat_use => 1),
            Dict(heat_use => 1),
            ExtensionData[],
        )
        for field ∈ fieldnames(LevelDependentRateTES)
            @test getproperty(tes_1, field) == getproperty(tes_2, field)
            @test getproperty(tes_1, field) == getproperty(tes_3, field)
        end

        # The convenience constructor creates the identical bounds from the breakpoints
        tes_4 = LevelDependentRateTES(
            "TES",
            StorCap(FixedProfile(10)),
            StorCap(FixedProfile(20)),
            StorCap(FixedProfile(5)),
            heat_use,
            0.05,
            [0.1, 0.5, 0.9],
            [1.0, 0.7, 0.4],
            [0.1, 0.5, 0.9],
            [0.2, 0.6, 1.0],
            Dict(heat_use => 1),
            Dict(heat_use => 1),
        )
        for (bnd_4, bnd) ∈ (
            (EMH.charge_bounds(tes_4), bounds_c),
            (EMH.discharge_bounds(tes_4), bounds_d),
        )
            @test typeof(bnd_4) == typeof(bnd)
            @test EMH.level_points(bnd_4) == EMH.level_points(bnd)
            @test EMH.rate_points(bnd_4) == EMH.rate_points(bnd)
            @test EMH.slopes(bnd_4) == EMH.slopes(bnd)
            @test EMH.intercepts(bnd_4) == EMH.intercepts(bnd)
        end
    end

    @testset "LevelDependentRateTES - Constraints-level" begin
        # Test that the loss is correctly included in the first periods
        @test all(
            isapprox(
                lvl[t],
                lvl[t_prev] +
                value.(m[:stor_level_Δ_op][tes, t]) * duration(t) -
                lvl[t_prev] * EMH.heat_loss_factor(tes) * duration(t);
                atol = 1e-6) for
            t_inv ∈ 𝒯ᴵⁿᵛ for (t_prev, t) ∈ withprev(t_inv) if !isnothing(t_prev)
        )

        # Test that the total loss is correct
        heat_stored = sum(lvl[t] * duration(t) for t ∈ 𝒯)
        heat_in = sum(value.(m[:flow_in][tes, t, heat_use]) * duration(t) for t ∈ 𝒯)
        heat_out = sum(value.(m[:flow_out][tes, t, heat_use]) * duration(t) for t ∈ 𝒯)
        @test heat_stored * EMH.heat_loss_factor(tes) ≈ heat_in - heat_out
    end

    @testset "LevelDependentRateTES - Constraints-capacity" begin
        # No binary variables are created, as both curves describe a convex region
        @test num_constraints(m, VariableRef, MOI.ZeroOne) == 0

        # The installed capacities are respected
        @test all(value.(m[:stor_level][tes, t]) ≤ capacity(level(tes), t) + 1e-6 for t ∈ 𝒯)
        @test all(
            value.(m[:stor_charge_use][tes, t]) ≤ capacity(charge(tes), t) + 1e-6 for
            t ∈ 𝒯
        )
        @test all(
            value.(m[:stor_discharge_use][tes, t]) ≤ capacity(discharge(tes), t) + 1e-6 for
            t ∈ 𝒯
        )

        # The used charge and discharge rates never exceed the c-rate curve evaluated at the
        # storage level of the previous operational period. The check covers **every**
        # operational period, including the first one of each substructure, in which the
        # previous level follows from the cyclic constraint of `CyclicRepresentative`, that
        # is the level of the last operational period of the same strategic period.
        prev_level(t_prev, t_inv) = isnothing(t_prev) ? lvl[last(t_inv)] : lvl[t_prev]

        @test all(
            value(m[:stor_charge_use][tes, t]) ≤
            EMH.bound_value(
                EMH.charge_bounds(tes),
                prev_level(t_prev, t_inv) / capacity(level(tes), t),
            ) * capacity(charge(tes), t) + 1e-6 for
            t_inv ∈ 𝒯ᴵⁿᵛ for (t_prev, t) ∈ withprev(t_inv)
        )
        @test all(
            value(m[:stor_discharge_use][tes, t]) ≤
            EMH.bound_value(
                EMH.discharge_bounds(tes),
                prev_level(t_prev, t_inv) / capacity(level(tes), t),
            ) * capacity(discharge(tes), t) + 1e-6 for
            t_inv ∈ 𝒯ᴵⁿᵛ for (t_prev, t) ∈ withprev(t_inv)
        )
    end
end

# Test that the level dependent rate bounds are correctly created for both shapes of the
# c-rate curves
# - EMH.constraints_cap_bounds(m, n::LevelDependentRateTES, t, lvl_prev, rate, cap_rate, bounds::StorBounds, modeltype::EnergyModel)
@testitem "LevelDependentRateTES - Bound shapes" setup = [TESTestData] begin
    using JuMP
    using EnergyModelsBase
    using TimeStruct
    const EMH = EnergyModelsHeat

    type = LevelDependentRateTES

    # A curve whose rate declines ever more steeply describes a convex region and hence
    # requires no binary variables, while a curve that drops steeply and then flattens out
    # describes a non-convex region and requires one binary variable per segment.
    conv_c = ChargeStorBounds([0.5], [0.6])
    conc_c = ChargeStorBounds([0.1, 0.5], [0.5, 0.45])
    @test isa(conv_c, StorBounds{ConvexBounds})
    @test isa(conc_c, StorBounds{ConcaveBounds})
    @test EMH.number_bin(conv_c) == 0
    @test EMH.number_bin(conc_c) == EMH.number_segments(conc_c)

    for (levels_charge, rates_charge) ∈ (([0.5], [0.6]), ([0.1, 0.5], [0.5, 0.45]))
        m, case, modeltype = TESTestData.tes_test_case(;
            type,
            levels_charge,
            rates_charge,
            levels_discharge = [0.5],
            rates_discharge = [0.8],
        )
        optimize!(m)
        @test termination_status(m) == MOI.OPTIMAL

        tes = get_nodes(case)[2]
        𝒯 = get_time_struct(case)
        𝒯ᴵⁿᵛ = strategic_periods(𝒯)
        lvl = Dict(t => value(m[:stor_level][tes, t]) for t ∈ 𝒯)

        # Binary variables are only created if the curve requires them
        @test num_constraints(m, VariableRef, MOI.ZeroOne) ==
              EMH.number_bin(EMH.charge_bounds(tes)) * length(collect(𝒯))

        # The charge rate respects the curve in **every** operational period, including the
        # first one of each strategic period, in which the previous level follows from the
        # cyclic constraint
        prev_level(t_prev, t_inv) = isnothing(t_prev) ? lvl[last(t_inv)] : lvl[t_prev]
        @test all(
            value(m[:stor_charge_use][tes, t]) ≤
            EMH.bound_value(
                EMH.charge_bounds(tes),
                prev_level(t_prev, t_inv) / capacity(level(tes), t),
            ) * capacity(charge(tes), t) + 1e-6 for
            t_inv ∈ 𝒯ᴵⁿᵛ for (t_prev, t) ∈ withprev(t_inv)
        )
    end
end

# Test that the c-rate curves are both respected and reachable, for a curve that requires
# binary variables and for one that does not. The discharge capacity is small, so that the
# storage can only cover the demand peak if it keeps a high level. Without the curve, the
# model would discharge the peak from a low level. With a too tight curve, the realised rate
# would stay below the curve.
# - EMH.constraints_cap_bounds(m, n::LevelDependentRateTES, t, lvl_prev, rate, cap_rate, bounds::StorBounds, modeltype::EnergyModel)
@testitem "LevelDependentRateTES - Binding limits" setup = [TESTestData] begin
    using JuMP
    using EnergyModelsBase
    using TimeStruct
    const EMH = EnergyModelsHeat

    for (levels_discharge, rates_discharge, bound_type) ∈ (
        ([0.5], [0.8], ConvexBounds),
        ([0.5], [0.1], ConcaveBounds),
    )
        m, case, modeltype = TESTestData.tes_test_case(;
            type = LevelDependentRateTES,
            heat_loss_factor = 0.01,
            discharge_cap = FixedProfile(1),
            levels_discharge,
            rates_discharge,
        )
        optimize!(m)
        @test termination_status(m) == MOI.OPTIMAL

        tes = get_nodes(case)[2]
        𝒯 = get_time_struct(case)
        @test isa(EMH.discharge_bounds(tes), StorBounds{bound_type})

        # Bound on the discharge rate evaluated at the level of the previous period
        lvl = Dict(t => value(m[:stor_level][tes, t]) for t ∈ 𝒯)
        bound(t_prev, t_inv, t) =
            EMH.bound_value(
                EMH.discharge_bounds(tes),
                (isnothing(t_prev) ? lvl[last(t_inv)] : lvl[t_prev]) /
                capacity(level(tes), t),
            ) * capacity(discharge(tes), t)
        rate_bound = [
            (value(m[:stor_discharge_use][tes, t]), bound(t_prev, t_inv, t)) for
            t_inv ∈ strategic_periods(𝒯) for (t_prev, t) ∈ withprev(t_inv)
        ]

        # The discharge rate never exceeds the curve
        @test all(rate ≤ b + 1e-6 for (rate, b) ∈ rate_bound)
        # The curve is reachable: in at least one period the rate is exactly on the curve
        @test any(b > 1e-3 && isapprox(rate, b; atol = 1e-6) for (rate, b) ∈ rate_bound)
    end
end

# Test that a LevelDependentRateTES can be used within an `InvestmentModel` as long as it does
# not include investment data, and that investment data is rejected
# - EMB.check_node_data(n::LevelDependentRateTES, data::InvestmentData, 𝒯, modeltype::AbstractInvestmentModel, check_timeprofiles::Bool)
@testitem "LevelDependentRateTES - Investments" setup = [TESTestData] begin
    using JuMP
    using EnergyModelsBase
    using EnergyModelsInvestments
    using TimeStruct
    const EMH = EnergyModelsHeat

    co2 = TESTestData.co2
    modeltype = InvestmentModel(
        Dict(co2 => FixedProfile(10)),
        Dict(co2 => FixedProfile(0)),
        co2,
        0.07,
    )

    # Without investment data, the node keeps its own variables and constraints instead of
    # falling back to the methods of a standard storage node
    m, case, _ = TESTestData.tes_test_case(;
        type = LevelDependentRateTES,
        modeltype,
        levels_discharge = [0.5],
        rates_discharge = [0.1],
    )
    optimize!(m)
    @test termination_status(m) == MOI.OPTIMAL
    tes = get_nodes(case)[2]
    @test num_constraints(m, VariableRef, MOI.ZeroOne) ==
          EMH.number_bin(EMH.discharge_bounds(tes)) * length(collect(get_time_struct(case)))
    @test EMH.number_bin(EMH.discharge_bounds(tes)) > 0

    # Investment data is rejected by the checks of the `EnergyModelsInvestments` extension
    EnergyModelsBase.TEST_ENV = true
    inv_data = [
        StorageInvData(
            level = NoStartInvData(
                FixedProfile(10),
                FixedProfile(50),
                ContinuousInvestment(FixedProfile(0), FixedProfile(50)),
                UnlimitedLife(),
            ),
        ),
    ]
    @test_throws AssertionError TESTestData.tes_test_case(;
        type = LevelDependentRateTES,
        modeltype,
        data = inv_data,
    )
    EnergyModelsBase.TEST_ENV = false
end
