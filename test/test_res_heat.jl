#! format: off
@testitem "ResourceHeat" setup = [TestUtils] begin
    # Declare the resources of the test
    heat = ResourceHeat("DHheat", FixedProfile(70.0), FixedProfile(30.0))
    power = ResourceCarrier("Power", 0.0)
    co2 = ResourceEmit("CO₂", 1.0)

    # Time structure for the extraction functions
    𝒯 = SimpleTimes(10, 1)

    # Test that the utility functions of a `ResourceHeat` return the correct values
    @testset "Utility functions" begin
        @testset "Identification functions" begin
            # New functions of EnergyModelsHeat
            @test EMH.is_heat(heat)
            @test !any(EMH.is_heat(r) for r ∈ [power, co2])
        end

        @testset "Extraction functions" begin
            # New methods of EnergyModelsHeat for functions of EnergyModelsBase
            @test EMB.co2_int(heat) == 0.0

            # New functions of EnergyModelsHeat
            @test EMH.t_supply(heat) == FixedProfile(70.0)
            @test all(EMH.t_supply(heat, t) == 70.0 for t ∈ 𝒯)
            @test EMH.t_return(heat) == FixedProfile(30.0)
            @test all(EMH.t_return(heat, t) == 30.0 for t ∈ 𝒯)
        end
    end

    # Test that all constructors of a `ResourceHeat` result in the same resource
    @testset "Constructor methods" begin
        fnames = fieldnames(ResourceHeat)

        # Test the form with two numbers
        r_ref = ResourceHeat("DHheat", FixedProfile(70.0), FixedProfile(30.0))
        r_num = ResourceHeat("DHheat", 70.0, 30.0)
        @test all(getproperty(r_num, field) == getproperty(r_ref, field) for field ∈ fnames)
        @test typeof(r_num) == typeof(r_ref)

        # Test the forms with a supply temperature only (profile and number), the return
        # temperature is set to zero
        r_ref = ResourceHeat("DHheat", FixedProfile(70.0), FixedProfile(0))
        r_prof = ResourceHeat("DHheat", FixedProfile(70.0))
        r_num = ResourceHeat("DHheat", 70.0)
        @test all(getproperty(r_prof, field) == getproperty(r_ref, field) for field ∈ fnames)
        @test all(getproperty(r_num, field) == getproperty(r_ref, field) for field ∈ fnames)
        @test all(typeof(r) == typeof(r_ref) for r ∈ [r_prof, r_num])
    end

    # Test that a `ResourceHeat` can be read from and written to input files
    @testset "Input processing" begin
        # Test that the resource is created from the input data
        # - EMInp.create_single_resource(res_type::Type{ResourceHeat}, p_data::Dict, dir_data::String, id, 𝒯::TimeStructure, storyline::AbstractStoryline, case_type::EMInp.AbstractInputCase)
        @testset "Reading" begin
            p_data = Dict(
                "type" => "ResourceHeat",
                "temperature_supply" => 70.0,
                "temperature_return" => 30.0,
            )
            res_type = EMInp.RESOURCE_MAP["ResourceHeat"]
            args = (p_data, "", "DHheat", 𝒯, BaseStoryline(), BaseCase("case"))
            r = EMInp.create_single_resource(res_type, args...)
            fnames = fieldnames(ResourceHeat)
            @test typeof(r) == typeof(heat)
            @test all(getproperty(r, f) == getproperty(heat, f) for f ∈ fnames)
        end

        # Test that the resource is written to and read from input files
        # - EMInp.input_map(::ResourceHeat)
        @testset "Writing" begin
            # Create a case in which a source supplies the heat to a demand
            𝒯ᶜ = TwoLevel(1, 1, SimpleTimes(2, 1))
            src = RefSource(
                "heat source",
                FixedProfile(1),
                FixedProfile(1),
                FixedProfile(0),
                Dict(heat => 1),
            )
            snk = RefSink(
                "heat demand",
                FixedProfile(1),
                Dict(:surplus => FixedProfile(0), :deficit => FixedProfile(10)),
                Dict(heat => 1),
            )
            ℒ = [Direct("source-demand", src, snk)]
            case = Case(𝒯ᶜ, [heat, co2], [[src, snk], ℒ])
            modeltype = OperationalModel(
                Dict(co2 => FixedProfile(10)),
                Dict(co2 => FixedProfile(0)),
                co2,
            )

            # Write the case and read it again
            dir = mktempdir()
            create_input_files(case, modeltype, dir; casename = "case_res")
            case_inp, _ = setup_case(dir, OperationalModel, 𝒯ᶜ, BaseCase("case_res"))
            heat_inp = only(filter(EMH.is_heat, get_products(case_inp)))

            # Compare the resource with the resource of the case
            @test heat_inp.id == "DHheat"
            @test EMH.t_supply(heat_inp) == FixedProfile(70.0)
            @test EMH.t_return(heat_inp) == FixedProfile(30.0)
        end
    end
end
