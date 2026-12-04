module EMIExt

using EnergyModelsBase
using EnergyModelsHeat
using EnergyModelsInvestments
using JuMP
using TimeStruct

const EMB = EnergyModelsBase
const EMH = EnergyModelsHeat
const EMI = EnergyModelsInvestments
const TS = TimeStruct

include("checks.jl")

end
