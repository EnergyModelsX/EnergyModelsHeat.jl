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
end
