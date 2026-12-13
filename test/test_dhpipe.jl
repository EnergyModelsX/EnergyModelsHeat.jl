#! format: off
@testitem "DHPipe" setup = [TestUtils] begin
    # Declare all resources of the case
    heat = ResourceHeat("DHheat", FixedProfile(70.0), FixedProfile(30.0))
    co2 = ResourceEmit("CO₂", 0.0)

    """
        pipe_case(; kwargs...)

    Create the `Case` and `modeltype` for the `DHPipe` tests. The pipe connects a heat
    source to a heat sink whose demand varies between the operational periods. The pipe
    capacity is below the demand plus the heat loss in one operational period of each
    strategic period, so that the sink experiences a deficit of different size.
    """
    function pipe_case(;
        𝒯 = TwoLevel([1, 2], SimpleTimes([1, 2, 2, 1]); op_per_strat = 6.0),
        cap = FixedProfile(0.8),
        pipe_length = 1000.0,
        pipe_loss_factor = 0.25e-6,
        t_ground = FixedProfile(10.0),
        demand = StrategicProfile([
            OperationalProfile([0.2, 0.8, 0.4, 0.3]),
            OperationalProfile([0.3, 0.5, 0.82, 0.6]),
        ]),
        data = ExtensionData[],
        modeltype = OperationalModel(
            Dict(co2 => FixedProfile(10)),
            Dict(co2 => FixedProfile(0)),
            co2,
        ),
    )
        # Define the different resources
        𝒫 = [heat, co2]

        # Create the nodes
        𝒩 = [
            RefSource(
                "heat source",
                FixedProfile(0.85),
                FixedProfile(10),
                FixedProfile(0),
                Dict(heat => 1),
            ),
            RefSink(
                "heat demand",
                demand,
                Dict(:surplus => FixedProfile(0), :deficit => FixedProfile(1e6)),
                Dict(heat => 1),
            ),
        ]

        # Connect the nodes
        ℒ = [
            DHPipe(
                "DH pipe",
                𝒩[1],
                𝒩[2],
                cap,
                pipe_length,
                pipe_loss_factor,
                t_ground,
                heat,
                data,
            ),
        ]

        # Input data structure
        case = Case(𝒯, 𝒫, [𝒩, ℒ])

        return case, modeltype
    end

    function pipe_model(; kwargs...)
        case, modeltype = pipe_case(; kwargs...)
        m = create_model(case, modeltype)
        return m, case, modeltype
    end

    # Test that the fields of a `DHPipe` are correctly checked
    # - EMB.check_link(l::DHPipe, 𝒯::TimeStructure, modeltype::EnergyModel, check_timeprofiles::Bool)
    @testset "Check functions" begin
        # Set the global to true to suppress the error message
        EMB.TEST_ENV = true

        # Test that a negative capacity in a later operational period is caught
        cap = OperationalProfile([0.8, 0.8, -0.1, 0.8])
        @test_throws AssertionError pipe_model(; cap)

        # Test that a negative pipe length is caught
        @test_throws AssertionError pipe_model(; pipe_length = -0.4)

        # Test that a negative pipe loss factor is caught
        @test_throws AssertionError pipe_model(; pipe_loss_factor = -0.4)

        # Test that a ground temperature above the supply temperature in a later strategic
        # period is caught
        t_ground = StrategicProfile([10.0, 80.0])
        @test_throws AssertionError pipe_model(; t_ground)

        # Set the global to false to allow for error messages again
        EMB.TEST_ENV = false
    end

    # Test that the utility functions of a `DHPipe` return the correct values
    @testset "Utility functions" begin
        # Extract the pipe and the time structure for the indexed extraction functions
        case, modeltype = pipe_case()
        pipe = get_links(case)[1]
        𝒯 = get_time_struct(case)

        @testset "Identification functions" begin
            # New methods of EnergyModelsHeat for functions of EnergyModelsBase
            @test has_capacity(pipe)
        end

        @testset "Extraction functions" begin
            # Functions of EnergyModelsBase
            @test formulation(pipe) == Linear()

            # New methods of EnergyModelsHeat for functions of EnergyModelsBase
            @test capacity(pipe) == FixedProfile(0.8)
            @test all(capacity(pipe, t) == 0.8 for t ∈ 𝒯)
            @test link_data(pipe) == ExtensionData[]
            @test inputs(pipe) == [heat]
            @test outputs(pipe) == [heat]

            # New functions of EnergyModelsHeat
            @test EMH.pipe_length(pipe) == 1000.0
            @test EMH.pipe_loss_factor(pipe) == 0.25e-6
            @test EMH.resource_heat(pipe) == heat
            @test EMH.t_ground(pipe) == FixedProfile(10.0)
            @test all(EMH.t_ground(pipe, t) == 10.0 for t ∈ 𝒯)
            @test EMH.t_supply(pipe) == FixedProfile(70.0)
            @test all(EMH.t_supply(pipe, t) == 70.0 for t ∈ 𝒯)
        end
    end

    # Test that all constructors of a `DHPipe` result in the same link
    @testset "Constructor methods" begin
        case, modeltype = pipe_case()
        src, snk = get_nodes(case)
        args = (
            "DH pipe",
            src,
            snk,
            FixedProfile(0.8),
            1000.0,
            0.25e-6,
            FixedProfile(10.0),
            heat,
        )
        fnames = fieldnames(DHPipe)

        # Create the reference link through the inner constructor and test the constructors
        # without the field `data`, without the field `formulation`, and without both
        l_ref = DHPipe(args..., Linear(), ExtensionData[])
        l_form = DHPipe(args..., Linear())
        l_data = DHPipe(args..., ExtensionData[])
        l_def = DHPipe(args...)
        @test all(getproperty(l_form, field) == getproperty(l_ref, field) for field ∈ fnames)
        @test all(getproperty(l_data, field) == getproperty(l_ref, field) for field ∈ fnames)
        @test all(getproperty(l_def, field) == getproperty(l_ref, field) for field ∈ fnames)
    end

    # Test that the constraints of a `DHPipe` are correctly implemented
    @testset "Constraint implementation" begin
        function pipe_standard_test(m, case)
            # Extract the individual elements
            pipe = get_links(case)[1]
            𝒯 = get_time_struct(case)

            # Reassign the values of the variables
            var_loss = value.(m[:dh_pipe_loss][pipe, :])
            var_in = value.(m[:link_in][pipe, :, :])

            # Test that the loss variable is declared for the pipe and all periods
            # - EMB.variables_link(m, ℒˢᵘᵇ::Vector{<:DHPipe}, 𝒯::TimeStructure, modeltype::EnergyModel)
            @test axes(m[:dh_pipe_loss])[1] == [pipe]
            @test collect(axes(m[:dh_pipe_loss])[2]) == collect(𝒯)

            # Test that the output of the pipe is the input minus the loss
            # - EMB.create_link(m, l::DHPipe, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel)
            @test all(
                value(m[:link_out][pipe, t, heat]) ≈ var_in[t, heat] - var_loss[t]
            for t ∈ 𝒯)

            # Test that the loss is given by the temperature difference, not by the flow
            # - EMB.create_link(m, l::DHPipe, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel)
            @test all(
                var_loss[t] ≈
                    EMH.pipe_length(pipe) * EMH.pipe_loss_factor(pipe) *
                    (EMH.t_supply(pipe, t) - EMH.t_ground(pipe, t))
            for t ∈ 𝒯)

            # Test that the input of the pipe is limited by the installed capacity
            # - EMB.create_link(m, l::DHPipe, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel)
            @test all(var_in[t, heat] ≲ value(m[:link_cap_inst][pipe, t]) for t ∈ 𝒯)
        end

        # Create, optimize, and test the model through the standard tests
        pipe_optimize =
            (; kwargs...) -> element_optimize(pipe_model, pipe_standard_test; kwargs...)

        @testset "Base case" begin
            m, case, modeltype = pipe_optimize()
            snk = get_nodes(case)[2]
            pipe = get_links(case)[1]
            𝒯 = get_time_struct(case)

            # Test the loss of the pipe
            # Sp1-Sp2: 1000 m * 0.25e-6 W/(m K) * (70 - 10) K = 0.015 in all periods
            # - EMB.create_link(m, l::DHPipe, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel)
            @test all(
                isapprox(value(m[:dh_pipe_loss][pipe, t]), 0.015; atol = TEST_ATOL)
            for t ∈ 𝒯)

            # Test the flow into the pipe
            # Sp1: demand [0.2, 0.8, 0.4, 0.3] plus loss, limited to 0.8 in period 2
            # Sp2: demand [0.3, 0.5, 0.82, 0.6] plus loss, limited to 0.8 in period 3
            # - EMB.create_link(m, l::DHPipe, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel)
            exp_val = StrategicProfile([
                OperationalProfile([0.215, 0.8, 0.415, 0.315]),
                OperationalProfile([0.315, 0.515, 0.8, 0.615]),
            ])
            @test all(
                isapprox(value(m[:link_in][pipe, t, heat]), exp_val[t]; atol = TEST_ATOL)
            for t ∈ 𝒯)

            # Test the flow out of the pipe
            # Sp1-Sp2: flow into the pipe minus the loss, the demand except in the period
            #          with the limited capacity
            # - EMB.create_link(m, l::DHPipe, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel)
            exp_val = StrategicProfile([
                OperationalProfile([0.2, 0.785, 0.4, 0.3]),
                OperationalProfile([0.3, 0.5, 0.785, 0.6]),
            ])
            @test all(
                isapprox(value(m[:link_out][pipe, t, heat]), exp_val[t]; atol = TEST_ATOL)
            for t ∈ 𝒯)

            # Test the deficit of the sink
            # Sp1: capacity exhausted in period 2, deficit 0.8 - 0.785
            # Sp2: capacity exhausted in period 3, deficit 0.82 - 0.785
            # - EMB.create_link(m, l::DHPipe, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel)
            exp_val = StrategicProfile([
                OperationalProfile([0, 0.015, 0, 0]),
                OperationalProfile([0, 0, 0.035, 0]),
            ])
            @test all(
                isapprox(value(m[:sink_deficit][snk, t]), exp_val[t]; atol = TEST_ATOL)
            for t ∈ 𝒯)

            # Test the objective
            # Sp1: 10 * (0.215 + 2 * 0.8 + 2 * 0.415 + 0.315) + 1e6 * 2 * 0.015 = 30029.6
            # Sp2: 2 * (10 * (0.315 + 2 * 0.515 + 2 * 0.8 + 0.615) + 1e6 * 2 * 0.035)
            #      = 2 * 70035.6, duration 2
            @test objective_value(m) ≈ -(30029.6 + 2 * 70035.6) atol = TEST_ATOL
        end

        @testset "Time-dependent ground temperature" begin
            # Create and optimize the model with a ground temperature varying per period
            t_ground = StrategicProfile([
                OperationalProfile([10.0, 30.0, 50.0, 10.0]),
                OperationalProfile([50.0, 10.0, 30.0, 70.0]),
            ])
            m, case, modeltype = pipe_optimize(; t_ground)
            pipe = get_links(case)[1]
            𝒯 = get_time_struct(case)

            # Test the loss of the pipe
            # Sp1: 2.5e-4 * (70 - [10, 30, 50, 10]) = [0.015, 0.010, 0.005, 0.015]
            # Sp2: 2.5e-4 * (70 - [50, 10, 30, 70]) = [0.005, 0.015, 0.010, 0]
            # - EMB.create_link(m, l::DHPipe, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel)
            exp_val = StrategicProfile([
                OperationalProfile([0.015, 0.010, 0.005, 0.015]),
                OperationalProfile([0.005, 0.015, 0.010, 0]),
            ])
            @test all(
                isapprox(value(m[:dh_pipe_loss][pipe, t]), exp_val[t]; atol = TEST_ATOL)
            for t ∈ 𝒯)

            # Test the flow into the pipe
            # Sp1: demand [0.2, 0.8, 0.4, 0.3] plus loss, limited to 0.8 in period 2
            # Sp2: demand [0.3, 0.5, 0.82, 0.6] plus loss, limited to 0.8 in period 3
            # - EMB.create_link(m, l::DHPipe, 𝒯::TimeStructure, 𝒫, modeltype::EnergyModel)
            exp_val = StrategicProfile([
                OperationalProfile([0.215, 0.8, 0.405, 0.315]),
                OperationalProfile([0.305, 0.515, 0.8, 0.6]),
            ])
            @test all(
                isapprox(value(m[:link_in][pipe, t, heat]), exp_val[t]; atol = TEST_ATOL)
            for t ∈ 𝒯)
        end

        @testset "Investments" begin
            # Create and optimize the model with `SingleInvData` in the data of the pipe and
            # a time-dependent ground temperature
            inv_modeltype = InvestmentModel(
                Dict(co2 => FixedProfile(10)),
                Dict(co2 => FixedProfile(0)),
                co2,
                0.0,
            )
            capex = StrategicProfile([2000, 1000])
            inv_data = SingleInvData(
                capex,              # capex [€/kW]
                FixedProfile(2),    # max installed capacity [kW]
                FixedProfile(0.5),  # initial capacity [kW]
                ContinuousInvestment(FixedProfile(0), FixedProfile(2)), # investment mode
            )
            t_ground = StrategicProfile([
                OperationalProfile([10.0, 30.0, 50.0, 10.0]),
                OperationalProfile([50.0, 10.0, 30.0, 70.0]),
            ])
            data = ExtensionData[inv_data]
            m, case, modeltype = pipe_optimize(; t_ground, data, modeltype = inv_modeltype)
            pipe = get_links(case)[1]
            𝒯 = get_time_struct(case)
            𝒯ᴵⁿᵛ = strategic_periods(𝒯)

            # Test the investment variables
            # Sp1: demand 0.8 plus loss 0.010 in period 2 requires 0.81, the initial
            #      capacity of the investment data (0.5) replaces that of the pipe
            # Sp2: demand 0.82 plus loss 0.010 in period 3 requires 0.83, the additional
            #      0.02 is added in Sp2 instead of Sp1 due to the lower capex
            # - EMB.link_data(l::DHPipe)
            exp_add = StrategicProfile([0.31, 0.02])
            exp_inst = StrategicProfile([0.81, 0.83])
            @test all(
                isapprox(value(m[:link_cap_add][pipe, t_inv]), exp_add[t_inv]; atol = TEST_ATOL)
            for t_inv ∈ 𝒯ᴵⁿᵛ)
            @test all(
                isapprox(value(m[:link_cap_inst][pipe, t]), exp_inst[t]; atol = TEST_ATOL)
            for t ∈ 𝒯)
            @test all(
                isapprox(
                    value(m[:link_cap_capex][pipe, t_inv]),
                    capex[t_inv] * exp_add[t_inv];
                    atol = TEST_ATOL,
                )
            for t_inv ∈ 𝒯ᴵⁿᵛ)

            # Test the objective
            # Sp1: 10 * (0.215 + 2 * 0.81 + 2 * 0.405 + 0.315) + 2000 * 0.31 = 649.6
            # Sp2: 2 * 10 * (0.305 + 2 * 0.515 + 2 * 0.83 + 0.6) + 1000 * 0.02 = 91.9
            @test objective_value(m) ≈ -(649.6 + 91.9) atol = TEST_ATOL
        end
    end

    # Test that a `DHPipe` can be read from and written to input files
    @testset "Input processing" begin
        # Test that the link is created from the input data with the id `from-to`
        # - EMInp.create_single_link(link_type::Type{DHPipe}, from::EMB.Node, to::EMB.Node, link_data::Dict, case_data::AbstractCaseData, storyline::AbstractStoryline, modeltype::EnergyModel)
        @testset "Reading" begin
            case, modeltype = pipe_case()
            src, snk = get_nodes(case)
            case_data = EMInp.CaseData(get_time_struct(case), get_products(case), modeltype)
            pipe_data = Dict(
                "type" => "DHPipe",
                "from" => "heat source",
                "to" => "heat demand",
                "formulation" => "Linear",
                "capacity" => 0.8,
                "pipeline_length" => 1000.0,
                "pipeline_loss_factor" => 0.25e-6,
                "temperature_ground" => 10.0,
                "resource_heat" => "DHheat",
            )
            args = (src, snk, pipe_data, case_data, BaseStoryline(), modeltype)
            pipe = EMInp.create_single_link(EMInp.LINK_MAP["DHPipe"], args...)

            # Compare the pipe with the pipe of the case
            l_ref = get_links(case)[1]
            @test pipe.id == "heat source-heat demand"
            @test all(
                getproperty(pipe, f) == getproperty(l_ref, f)
            for f ∈ fieldnames(DHPipe) if f ≠ :id)
        end

        # Test that the link is written to and read from input files
        # - EMInp.add_additional_fields!(map::OrderedDict{String,Any}, ::DHPipe)
        @testset "Writing" begin
            # Write the case and read it again
            case, modeltype = pipe_case()
            𝒯 = get_time_struct(case)
            dir = mktempdir()
            create_input_files(case, modeltype, dir; casename = "case_pipe")
            case_inp, _ = setup_case(dir, OperationalModel, 𝒯, BaseCase("case_pipe"))
            pipe = only(get_links(case_inp))

            # Compare the pipe with the pipe of the case
            @test isa(pipe, DHPipe)
            @test (pipe.from.id, pipe.to.id) == ("heat source", "heat demand")
            @test formulation(pipe) == Linear()
            @test capacity(pipe) == FixedProfile(0.8)
            @test link_data(pipe) == ExtensionData[]
            @test EMH.pipe_length(pipe) == 1000.0
            @test EMH.pipe_loss_factor(pipe) == 0.25e-6
            @test EMH.resource_heat(pipe) == heat
            @test EMH.t_ground(pipe) == FixedProfile(10.0)
        end
    end
end
