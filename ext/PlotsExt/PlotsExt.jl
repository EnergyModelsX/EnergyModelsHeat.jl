"""
Package extension of `EnergyModelsHeat` providing the implementation of
[`visualize_c_rates`](@ref EnergyModelsHeat.visualize_c_rates).

The extension is only loaded once the `Plots` package is available (declared as a weak
dependency of `EnergyModelsHeat`). This keeps plotting out of the core package, consistent
with the convention in the `EnergyModelsX` ecosystem of not adding plotting dependencies to
the technology packages.
"""
module PlotsExt

using EnergyModelsBase
using EnergyModelsHeat
using Plots
using TimeStruct

const EMB = EnergyModelsBase
const EMH = EnergyModelsHeat
const TS = TimeStruct

include("calculate.jl")
include("visualize.jl")

end
