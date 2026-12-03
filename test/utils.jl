#! format: off
# Helpers of the element test sets, used through `setup = [TestUtils]` in a `@testitem`
@testsnippet TestUtils begin
    using EnergyModelsBase
    using EnergyModelsInputs
    using EnergyModelsInvestments
    using HiGHS
    using JuMP
    using TimeStruct

    const EMB = EnergyModelsBase
    const EMH = EnergyModelsHeat
    const EMInp = EnergyModelsInputs
    const EMI = EnergyModelsInvestments
    const TS = TimeStruct

    const TEST_ATOL = 1e-6
    const OPTIMIZER = optimizer_with_attributes(HiGHS.Optimizer, MOI.Silent() => true)

    """
        a ≲ b

    Approximate ≤ comparison with absolute tolerance `TEST_ATOL`.
    """
    ≲(a::Real, b::Real) = a ≤ b + TEST_ATOL

    """
        a ≳ b

    Approximate ≥ comparison with absolute tolerance `TEST_ATOL`.
    """
    ≳(a::Real, b::Real) = a + TEST_ATOL ≥ b

    """
        element_optimize(el_mod_fun::Function, el_test_fun::Function; kwargs...)

    Create the model through `el_mod_fun`, optimize it, test the optimization status and run
    the standard tests from `el_test_fun`.

    The `kwargs` are directly forwarded to `el_mod_fun`.
    """
    function element_optimize(el_mod_fun::Function, el_test_fun::Function; kwargs...)
        m, case, modeltype = el_mod_fun(; kwargs...)
        set_optimizer(m, OPTIMIZER)
        optimize!(m)

        @test termination_status(m) == MOI.OPTIMAL
        el_test_fun(m, case)
        return m, case, modeltype
    end
end
