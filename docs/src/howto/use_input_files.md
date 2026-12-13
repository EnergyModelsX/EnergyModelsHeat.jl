# [Use input files](@id how_to-inp)

`EnergyModelsHeat` includes an extension for [`EnergyModelsInputs`](https://energymodelsx.github.io/EnergyModelsInputs.jl/stable/), which reads the resources, links, and nodes of `EnergyModelsHeat` from YAML and CSV input files and writes them to input files.
The extension is loaded if both `EnergyModelsHeat` and `EnergyModelsInputs` are loaded.
The example `district_heating_input.jl` in the folder *[`examples`](https://github.com/EnergyModelsX/EnergyModelsHeat.jl/tree/main/examples)* reads the case of the example `district_heating.jl` from the input files in the folder `examples/data/district_heating`.

The fields are described in tables with the columns and kinds explained in the *[introduction to the field reference](@extref EnergyModelsInputs fields-intro)* of `EnergyModelsInputs`.
The YAML snippets on this page show the entries of individual elements within the keys `techs` and `links` of a case file and within the file `resources.yml`.

## Index

```@contents
Pages = [
    "use_input_files.md",
]
Depth = 2:3
```

## [`ResourceHeat`](@id how_to-inp-ResourceHeat)

Resources are defined in the file `resources.yml`.
The individual fields of a [`ResourceHeat`](@ref) are described in more detail on its *[resource page](@ref resources-ResourceHeat)*.
A `ResourceHeat` has no CO₂ intensity.

| Field | Parameter | Description |
| :--- | :--- | :--- |
| `type` | `-` | Type of the resource given as the name of the composite type, here `ResourceHeat`. **Kind:** `enum(RESOURCE_MAP)` |
| `temperature_supply` | `t_supply` | Supply temperature of the heat in °C. **Kind:** `profile` |
| `temperature_return` | `t_return` | Return temperature of the heat in °C. **Kind:** `profile` |

```yaml
HeatHT:
  type: ResourceHeat
  temperature_supply: 80
  temperature_return: 30
```

## [`DHPipe`](@id how_to-inp-DHPipe)

Links are defined in the case file.
The individual fields of a [`DHPipe`](@ref) link are described in more detail on its *[link page](@ref links-DHPipe)*.
A `DHPipe` transports heat between two nodes and includes heat losses depending on the length of the pipe and the ground temperature.

| Field | Parameter | Description |
| :--- | :--- | :--- |
| `type` | `-` | Type of the link given as the name of the composite type, here `DHPipe`. **Kind:** `enum(LINK_MAP)` |
| `from` | `from` | Id of the node from which the heat flows into the link. **Kind:** `id(node)` |
| `to` | `to` | Id of the node to which the heat flows out of the link. **Kind:** `id(node)` |
| `capacity` | `cap` | Heat transport capacity of the pipe in each operational period. **Kind:** `profile` **Restrictions:** non-negative in all operational periods. |
| `pipeline_length` | `pipe_length` | Length of the pipe in m. **Kind:** `number` **Restrictions:** non-negative. |
| `pipeline_loss_factor` | `pipe_loss_factor` | Heat loss factor of the pipe in W m⁻¹ K⁻¹. **Kind:** `number` **Restrictions:** non-negative. |
| `temperature_ground` | `t_ground` | Temperature of the ground in °C. **Kind:** `profile` |
| `resource_heat` | `resource_heat` | Id of the transported heat resource. **Kind:** `id(resource)` **Restrictions:** a `ResourceHeat`. |
| `formulation` | `formulation` | Formulation of the link given as the name of the composite type. The implemented string is [`Linear`](@extref EnergyModelsBase.Linear). **Kind:** `enum(LINK_MAP)` |
| `additional_data` | `data` | Extension data of the link as keys of `EXTDATA_MAP`. The implemented string is `InvestmentData` (if `EnergyModelsInvestments` is loaded). `EmissionsData` is not supported. **Kind:** `[string]` **Optional:** an empty array or a missing field results in no extension data. |

```yaml
dh_pipe:
  type: DHPipe
  from: heat_source
  to: heat_pump
  capacity: 10
  pipeline_length: 1000
  pipeline_loss_factor: 0.2
  temperature_ground: 5
  resource_heat: HeatHT
  formulation: Linear
```

## [`HeatPump`](@id how_to-inp-HeatPump)

The individual fields of a [`HeatPump`](@ref) node are described in more detail on its *[nodal page](@ref nodes-HeatPump)*.
A `HeatPump` node calculates its coefficient of performance from the source and sink temperatures and the Carnot efficiency.
The input resources are hence given by the fields `resource_heat` and `resource_driving_force` and not through a field `input`.

| Field | Parameter | Description |
| :--- | :--- | :--- |
| `type` | `-` | Type of the node given as the name of the composite type, here `HeatPump`. **Kind:** `enum(NODE_MAP)` |
| `capacity` | `cap` | Installed heating capacity of the node in each operational period. **Kind:** `profile` **Restrictions:** non-negative in all operational periods. |
| `minimum_load` | `cap_lower_bound` | Minimum load of the node as fraction of the installed capacity. The node cannot be turned off if the value is larger than 0. **Kind:** `number` **Restrictions:** in the range [0, 1]. |
| `temperature_source` | `t_source` | Temperature of the heat source, that is, of the resource `resource_heat`, in °C. **Kind:** `profile` |
| `temperature_sink` | `t_sink` | Temperature of the heat sink, that is, of the output heat, in °C. **Kind:** `profile` **Restrictions:** larger than or equal to `temperature_source` in all operational periods. |
| `carnot_efficiency` | `eff_carnot` | Carnot efficiency, that is, the ratio between the real and the Carnot coefficient of performance. **Kind:** `profile` **Restrictions:** in the range (0, 1] in all operational periods. |
| `resource_heat` | `input_heat` | Id of the low temperature heat input resource. **Kind:** `id(resource)` |
| `resource_driving_force` | `driving_force` | Id of the driving force resource, *e.g.*, electricity. **Kind:** `id(resource)` |
| `OPEX_variable` | `opex_var` | Variable operating expense per unit of capacity utilization. **Kind:** `profile` |
| `OPEX_fixed` | `opex_fixed` | Fixed operating expense per unit of installed capacity in each strategic period. **Kind:** `profile` **Restrictions:** non-negative in all strategic periods and without variations within a strategic period, that is, no operational, scenario, or representative variations. |
| `output` | `output` | Output resources of the node with their conversion values relative to the capacity utilization. **Kind:** `{id: number}` **Restrictions:** non-negative values. |
| `additional_data` | `data` | Extension data of the node as keys of `EXTDATA_MAP`. The implemented strings are `EmissionsData` and `InvestmentData` (if `EnergyModelsInvestments` is loaded). **Kind:** `[string]` **Restrictions:** at most one emission data type. **Optional:** an empty array or a missing field results in no extension data. |

```yaml
heat_pump:
  type: HeatPump
  capacity: 10
  minimum_load: 0
  temperature_source: 30
  temperature_sink: 80
  carnot_efficiency: 0.5
  resource_heat: HeatLT
  resource_driving_force: Power
  OPEX_variable: 0
  OPEX_fixed: 0
  output: {HeatHT: 1}
```

## [Heat exchanger nodes](@id how_to-inp-hx)

`EnergyModelsHeat` introduces two node types for using surplus heat in district heating, [`HeatExchanger`](@ref) and [`DirectHeatUpgrade`](@ref).
They differ in the upgrade of surplus heat that is too cold for the district heating by a driving force.
Both node types are parametric types with the assumption on the mass flows of the two circuits and the number type of the minimum temperature approach as type parameters.
The individual fields are described in more detail on their *[nodal page](@ref nodes-HeatExchanger)*.

The type [`PinchData`](@ref) is not given in the input files.
It is derived by [`pinch_data`](@ref EnergyModelsHeat.pinch_data) from the heat resources and the minimum temperature approach of the node.

### [Heat exchanger assumptions](@id how_to-inp-hx-assumptions)

The field `assumptions_type` selects the assumption on the mass flows of the two circuits through the mapping `ASSUMPTIONS_MAP` of the extension.
The implemented strings are `DifferentMassFlows` for [`DifferentMassFlows`](@ref) and `EqualMassFlows` for [`EqualMassFlows`](@ref).
`DifferentMassFlows` is used if the field is not provided, as in the constructors of the node types.

### [`HeatExchanger`](@id how_to-inp-HeatExchanger)

A `HeatExchanger` node converts surplus heat into heat for district heating.

| Field | Parameter | Description |
| :--- | :--- | :--- |
| `type` | `-` | Type of the node given as the name of the composite type, here `HeatExchanger`. **Kind:** `enum(NODE_MAP)` |
| `assumptions_type` | `-` | Assumption on the mass flows of the two circuits given as the name of the composite type, as described in the Section *[Heat exchanger assumptions](@ref how_to-inp-hx-assumptions)*. **Kind:** `enum(ASSUMPTIONS_MAP)` **Optional:** `DifferentMassFlows` is used if the field is not provided. |
| `capacity` | `cap` | Installed capacity of the node in each operational period. **Kind:** `profile` **Restrictions:** non-negative in all operational periods. |
| `OPEX_variable` | `opex_var` | Variable operating expense per unit of capacity utilization. **Kind:** `profile` |
| `OPEX_fixed` | `opex_fixed` | Fixed operating expense per unit of installed capacity in each strategic period. **Kind:** `profile` **Restrictions:** non-negative in all strategic periods and without variations within a strategic period, that is, no operational, scenario, or representative variations. |
| `input` | `input` | Input resources of the node with their conversion values relative to the capacity utilization. **Kind:** `{id: number}` **Restrictions:** non-negative values and exactly one resource, the surplus heat as `ResourceHeat`. |
| `output` | `output` | Output resources of the node with their conversion values. **Kind:** `{id: number}` **Restrictions:** non-negative values and exactly one resource, the heat of the district heating as `ResourceHeat`. |
| `delta_T_min` | `delta_t_min` | Minimum temperature approach of the heat exchanger in °C. The number type of the value is the second type parameter of the node. **Kind:** `number` **Restrictions:** non-negative. |
| `additional_data` | `data` | Extension data of the node as keys of `EXTDATA_MAP`. The implemented strings are `EmissionsData` and `InvestmentData` (if `EnergyModelsInvestments` is loaded). **Kind:** `[string]` **Restrictions:** at most one emission data type. **Optional:** an empty array or a missing field results in no extension data. |

```yaml
heat_exchanger:
  type: HeatExchanger
  capacity: 10
  OPEX_variable: 0
  OPEX_fixed: 0
  input: {HeatHT: 1}
  output: {HeatLT: 1}
  delta_T_min: 5
```

### [`DirectHeatUpgrade`](@id how_to-inp-DirectHeatUpgrade)

A `DirectHeatUpgrade` node converts surplus heat into heat for district heating and upgrades surplus heat that is too cold for the district heating by a driving force, *e.g.*, electricity.
The input of the driving force is given by the capacity utilization.

| Field | Parameter | Description |
| :--- | :--- | :--- |
| `type` | `-` | Type of the node given as the name of the composite type, here `DirectHeatUpgrade`. **Kind:** `enum(NODE_MAP)` |
| `assumptions_type` | `-` | Assumption on the mass flows of the two circuits given as the name of the composite type, as described in the Section *[Heat exchanger assumptions](@ref how_to-inp-hx-assumptions)*. **Kind:** `enum(ASSUMPTIONS_MAP)` **Optional:** `DifferentMassFlows` is used if the field is not provided. |
| `capacity` | `cap` | Installed capacity of the node in each operational period. **Kind:** `profile` **Restrictions:** non-negative in all operational periods. |
| `OPEX_variable` | `opex_var` | Variable operating expense per unit of capacity utilization. **Kind:** `profile` |
| `OPEX_fixed` | `opex_fixed` | Fixed operating expense per unit of installed capacity in each strategic period. **Kind:** `profile` **Restrictions:** non-negative in all strategic periods and without variations within a strategic period, that is, no operational, scenario, or representative variations. |
| `input` | `input` | Input resources of the node with their conversion values. The conversion value of the driving force is relative to the capacity utilization, while the conversion value of the surplus heat is not considered. **Kind:** `{id: number}` **Restrictions:** non-negative values and exactly two resources, the surplus heat as `ResourceHeat` and the driving force as another resource. |
| `output` | `output` | Output resources of the node with their conversion values. **Kind:** `{id: number}` **Restrictions:** non-negative values and exactly one resource, the heat of the district heating as `ResourceHeat`. |
| `delta_T_min` | `delta_t_min` | Minimum temperature approach of the heat exchanger in °C. The number type of the value is the second type parameter of the node. **Kind:** `number` **Restrictions:** non-negative. |
| `additional_data` | `data` | Extension data of the node as keys of `EXTDATA_MAP`. The implemented strings are `EmissionsData` and `InvestmentData` (if `EnergyModelsInvestments` is loaded). **Kind:** `[string]` **Restrictions:** at most one emission data type. **Optional:** an empty array or a missing field results in no extension data. |

```yaml
heat_upgrade:
  type: DirectHeatUpgrade
  capacity: 10
  OPEX_variable: 0
  OPEX_fixed: 0
  input: {HeatLT: 1, Power: 0.2}
  output: {HeatHT: 1}
  delta_T_min: 5
```

## [Thermal energy storage nodes](@id how_to-inp-TES)

`EnergyModelsHeat` introduces two node types for thermal energy storage, [`ThermalEnergyStorage`](@ref) and [`BoundRateTES`](@ref).
They differ in their approach for including `charge` and `discharge` capacities.
Both node types include heat losses relative to the storage level.
The storage behavior and the storage capacities are described in the Section *[Storage element fields](@extref EnergyModelsInputs fields-shared-stor)* of `EnergyModelsInputs`.

!!! note "Storage behavior"
    The thermal energy storage node types are designed for the cyclic storage behaviors.
    `AccumulatingEmissions` should not be used with these node types.
    `CyclicStrategic` results in a wrong calculation of the heat losses in combination with representative periods, use instead `CyclicRepresentative`.

### [`ThermalEnergyStorage`](@id how_to-inp-ThermalEnergyStorage)

The individual fields of a [`ThermalEnergyStorage`](@ref) node are described in more detail on its *[nodal page](@ref nodes-TES)*.
A `ThermalEnergyStorage` node has a `charge`, a `level`, and a `discharge` capacity.
The storage parameter type of the `level` capacity must include a capacity, while the `charge` and `discharge` capacities can use any storage parameter type.

| Field | Parameter | Description |
| :--- | :--- | :--- |
| `type` | `-` | Type of the node given as the name of the composite type, here `ThermalEnergyStorage`. **Kind:** `enum(NODE_MAP)` |
| `storage_behavior` | `-` | Storage behavior of the node given as the name of the composite type, as described in the Section *[Storage behavior](@extref EnergyModelsInputs fields-shared-stor-behav)* of `EnergyModelsInputs`. **Kind:** `enum(STORAGEBEHAVIOR_MAP)` |
| `charge_parameters_type` | `-` | Storage parameter type of the `charge` capacity given as the name of the composite type. The implemented strings are `StorCap`, `StorCapOpex`, `StorCapOpexVar`, `StorCapOpexFixed`, and `StorOpexVar`. **Kind:** `enum(STORAGEPARAMETERS_MAP)` |
| `charge_capacity` | `capacity` | Installed charge capacity. **Kind:** `profile` **Restrictions:** non-negative in all operational periods. **Required for:** `StorCap`, `StorCapOpex`, `StorCapOpexVar`, and `StorCapOpexFixed` as `charge_parameters_type`. |
| `charge_OPEX_variable` | `opex_var` | Variable operating expense per unit charged into the storage. **Kind:** `profile` **Required for:** `StorCapOpex`, `StorCapOpexVar`, and `StorOpexVar` as `charge_parameters_type`. |
| `charge_OPEX_fixed` | `opex_fixed` | Fixed operating expense per unit of installed charge capacity in each strategic period. **Kind:** `profile` **Restrictions:** non-negative in all strategic periods and without variations within a strategic period, that is, no operational, scenario, or representative variations. **Required for:** `StorCapOpex` and `StorCapOpexFixed` as `charge_parameters_type`. |
| `level_parameters_type` | `-` | Storage parameter type of the `level` capacity given as the name of the composite type. The implemented strings are `StorCap`, `StorCapOpex`, `StorCapOpexVar`, and `StorCapOpexFixed`. **Kind:** `enum(STORAGEPARAMETERS_MAP)` |
| `level_capacity` | `capacity` | Installed storage capacity. **Kind:** `profile` **Restrictions:** non-negative in all operational periods. |
| `level_OPEX_variable` | `opex_var` | Variable operating expense per unit stored in the storage. **Kind:** `profile` **Required for:** `StorCapOpex` and `StorCapOpexVar` as `level_parameters_type`. |
| `level_OPEX_fixed` | `opex_fixed` | Fixed operating expense per unit of installed storage capacity in each strategic period. **Kind:** `profile` **Restrictions:** non-negative in all strategic periods and without variations within a strategic period, that is, no operational, scenario, or representative variations. **Required for:** `StorCapOpex` and `StorCapOpexFixed` as `level_parameters_type`. |
| `discharge_parameters_type` | `-` | Storage parameter type of the `discharge` capacity given as the name of the composite type. The implemented strings are `StorCap`, `StorCapOpex`, `StorCapOpexVar`, `StorCapOpexFixed`, and `StorOpexVar`. **Kind:** `enum(STORAGEPARAMETERS_MAP)` **Optional:** the discharge is unlimited and without costs if the field is not provided. |
| `discharge_capacity` | `capacity` | Installed discharge capacity. **Kind:** `profile` **Restrictions:** non-negative in all operational periods. **Required for:** `StorCap`, `StorCapOpex`, `StorCapOpexVar`, and `StorCapOpexFixed` as `discharge_parameters_type`. |
| `discharge_OPEX_variable` | `opex_var` | Variable operating expense per unit discharged from the storage. **Kind:** `profile` **Required for:** `StorCapOpex`, `StorCapOpexVar`, and `StorOpexVar` as `discharge_parameters_type`. |
| `discharge_OPEX_fixed` | `opex_fixed` | Fixed operating expense per unit of installed discharge capacity in each strategic period. **Kind:** `profile` **Restrictions:** non-negative in all strategic periods and without variations within a strategic period, that is, no operational, scenario, or representative variations. **Required for:** `StorCapOpex` and `StorCapOpexFixed` as `discharge_parameters_type`. |
| `resource_stored` | `stor_res` | Id of the stored resource. **Kind:** `id(resource)` **Restrictions:** included in both `input` and `output`. |
| `heat_loss_factor` | `heat_loss_factor` | Heat loss relative to the storage level within a duration of 1 of an operational period. **Kind:** `number` **Restrictions:** in the range [0, 1]. |
| `input` | `input` | Input resources of the node with their conversion values relative to the charge capacity utilization. The conversion value of the stored resource is not considered. **Kind:** `{id: number}` **Restrictions:** non-negative values and includes the stored resource. |
| `output` | `output` | Output resources of the node. The conversion values are not considered. **Kind:** `{id: number}` **Restrictions:** non-negative values and includes the stored resource. |
| `additional_data` | `data` | Extension data of the node as keys of `EXTDATA_MAP`. The implemented string is `StorageInvestmentData` (if `EnergyModelsInvestments` is loaded). **Kind:** `[string]` **Optional:** an empty array or a missing field results in no extension data. |

```yaml
thermal_storage:
  type: ThermalEnergyStorage
  storage_behavior: CyclicRepresentative
  charge_parameters_type: StorCap
  charge_capacity: 10
  level_parameters_type: StorCap
  level_capacity: 100
  resource_stored: HeatHT
  heat_loss_factor: 0.01
  input: {HeatHT: 1}
  output: {HeatHT: 1}
```

### [`BoundRateTES`](@id how_to-inp-BoundRateTES)

The individual fields of a [`BoundRateTES`](@ref) node are described in more detail on its *[nodal page](@ref nodes-TES)*.
A `BoundRateTES` node has only a `level` capacity.
Its storage parameter type must include a capacity.
The maximum charge and discharge rates are given relative to the installed level capacity.

| Field | Parameter | Description |
| :--- | :--- | :--- |
| `type` | `-` | Type of the node given as the name of the composite type, here `BoundRateTES`. **Kind:** `enum(NODE_MAP)` |
| `storage_behavior` | `-` | Storage behavior of the node given as the name of the composite type, as described in the Section *[Storage behavior](@extref EnergyModelsInputs fields-shared-stor-behav)* of `EnergyModelsInputs`. **Kind:** `enum(STORAGEBEHAVIOR_MAP)` |
| `level_parameters_type` | `-` | Storage parameter type of the `level` capacity given as the name of the composite type. The implemented strings are `StorCap`, `StorCapOpex`, `StorCapOpexVar`, and `StorCapOpexFixed`. **Kind:** `enum(STORAGEPARAMETERS_MAP)` |
| `level_capacity` | `capacity` | Installed storage capacity. **Kind:** `profile` **Restrictions:** non-negative in all operational periods. |
| `level_OPEX_variable` | `opex_var` | Variable operating expense per unit stored in the storage. **Kind:** `profile` **Required for:** `StorCapOpex` and `StorCapOpexVar` as `level_parameters_type`. |
| `level_OPEX_fixed` | `opex_fixed` | Fixed operating expense per unit of installed storage capacity in each strategic period. **Kind:** `profile` **Restrictions:** non-negative in all strategic periods and without variations within a strategic period, that is, no operational, scenario, or representative variations. **Required for:** `StorCapOpex` and `StorCapOpexFixed` as `level_parameters_type`. |
| `resource_stored` | `stor_res` | Id of the stored resource. **Kind:** `id(resource)` **Restrictions:** included in both `input` and `output`. |
| `heat_loss_factor` | `heat_loss_factor` | Heat loss relative to the storage level within a duration of 1 of an operational period. **Kind:** `number` **Restrictions:** in the range [0, 1]. |
| `charge_to_level_capacity_ratio` | `level_charge` | Ratio between the maximum charge rate and the installed level capacity with the unit 1/duration of 1 of an operational period. **Kind:** `number` **Restrictions:** non-negative. |
| `discharge_to_level_capacity_ratio` | `level_discharge` | Ratio between the maximum discharge rate and the installed level capacity with the unit 1/duration of 1 of an operational period. **Kind:** `number` **Restrictions:** non-negative. |
| `input` | `input` | Input resources of the node with their conversion values relative to the charge rate. The conversion value of the stored resource is not considered. **Kind:** `{id: number}` **Restrictions:** non-negative values and includes the stored resource. |
| `output` | `output` | Output resources of the node. The conversion values are not considered. **Kind:** `{id: number}` **Restrictions:** non-negative values and includes the stored resource. |
| `additional_data` | `data` | Extension data of the node as keys of `EXTDATA_MAP`. The implemented string is `StorageInvestmentData` (if `EnergyModelsInvestments` is loaded). **Kind:** `[string]` **Optional:** an empty array or a missing field results in no extension data. |

```yaml
bound_rate_storage:
  type: BoundRateTES
  storage_behavior: CyclicRepresentative
  level_parameters_type: StorCap
  level_capacity: 100
  resource_stored: HeatHT
  heat_loss_factor: 0.01
  charge_to_level_capacity_ratio: 0.1
  discharge_to_level_capacity_ratio: 0.1
  input: {HeatHT: 1}
  output: {HeatHT: 1}
```

## [Extend the extension](@id how_to-inp-ext)

A new type of a package that builds on `EnergyModelsHeat` requires its own extension for `EnergyModelsInputs`, as described in the Section *[Extend to work with other packages](@extref EnergyModelsInputs ext-gen)* of `EnergyModelsInputs`.
The extension can use the mapping and the methods of the extension of `EnergyModelsHeat`, if both packages and `EnergyModelsInputs` are loaded:

```julia
const EMHeatInpExt = Base.get_extension(EnergyModelsHeat, :EMInpExt)
EMHeatInpExt.ASSUMPTIONS_MAP # The mapping of the heat exchanger assumptions
```

A new subtype of [`HeatExchangerAssumptions`](@ref EnergyModelsHeat.HeatExchangerAssumptions) is added to `ASSUMPTIONS_MAP` within the function `__init__` of the new extension.
It can then be used in the field `assumptions_type` of the existing heat exchanger nodes.
A new node type with the fields of an existing node type of `EnergyModelsHeat` still requires its own method of the function `create_single_node` of `EnergyModelsInputs`, as the methods of the extension dispatch on the individual types.
