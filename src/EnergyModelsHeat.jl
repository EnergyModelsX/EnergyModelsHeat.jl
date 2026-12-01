"""
Main module for `EnergyModelsHeat`:
a framework for energy system models with thermal components.

It exports the resource `ResourceHeat`, the structures for DH pipe, heat pump, heat
exchanger, and direct heat upgrade, and the assumptions of the heat exchangers.
"""
module EnergyModelsHeat

using EnergyModelsBase
using JuMP
using TimeStruct

const EMB = EnergyModelsBase
const EMH = EnergyModelsHeat

# Different introduced types
include(joinpath("structures", "resource.jl"))
include(joinpath("structures", "node.jl"))
include(joinpath("structures", "link.jl"))

include("model.jl")
include("constraint_functions.jl")
include("utils.jl")
include("legacy_constructor.jl")

# Custom input validation
include("checks.jl")

# Export the general classes
export ResourceHeat

# Export the different node types
export DHPipe
export HeatPump
export PinchData
export HeatExchanger, DirectHeatUpgrade
export EqualMassFlows, DifferentMassFlows
export AbstractTES, ThermalEnergyStorage, BoundRateTES

end
