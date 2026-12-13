module EMInpExt

using EnergyModelsBase
using EnergyModelsHeat
using EnergyModelsInputs
using EnergyModelsInputs: AbstractCaseData, map_type, output_dict
using EnergyModelsInputs: LINK_MAP, NODE_MAP, STORAGEBEHAVIOR_MAP
using EnergyModelsInputs.OrderedCollections: OrderedDict
using TimeStruct

const EMB = EnergyModelsBase
const EMH = EnergyModelsHeat
const EMInp = EnergyModelsInputs

include(joinpath("add_functions", "link.jl"))
include(joinpath("add_functions", "node.jl"))
include(joinpath("add_functions", "resource.jl"))
include(joinpath("create_input_functions", "link.jl"))
include(joinpath("create_input_functions", "node.jl"))
include(joinpath("create_input_functions", "resource.jl"))

const ASSUMPTIONS_MAP = Dict{String,Any}()

function __init__()
    EMInp.RESOURCE_MAP["ResourceHeat"] = ResourceHeat

    NODE_MAP["HeatPump"] = HeatPump
    NODE_MAP["HeatExchanger"] = HeatExchanger
    NODE_MAP["DirectHeatUpgrade"] = DirectHeatUpgrade
    NODE_MAP["ThermalEnergyStorage"] = ThermalEnergyStorage
    NODE_MAP["BoundRateTES"] = BoundRateTES

    LINK_MAP["DHPipe"] = DHPipe

    ASSUMPTIONS_MAP["DifferentMassFlows"] = DifferentMassFlows
    ASSUMPTIONS_MAP["EqualMassFlows"] = EqualMassFlows
end

end
