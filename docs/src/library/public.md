# [Public interface](@id lib-pub)

## [Module](@id lib-pub-module)

```@docs
EnergyModelsHeat
```


## [`Resource` types](@id lib-pub-res-types)

```@docs
EnergyModelsHeat.ResourceHeat
```

## [`Link` types](@id lib-pub-links-types)

```@docs
DHPipe
```

## [`Node` types](@id lib-pub-node-types)

```@docs
HeatPump
ThermalEnergyStorage
BoundRateTES
LevelDependentRateTES
HeatExchanger
EnergyModelsHeat.DirectHeatUpgrade
```

!!! todo "Changes"
    Once exported, remove `EnergyModelsHeat.` in front of `DirectHeatUpgrade`

### [`Data` types](@id lib-pub-data-types)

```@docs
PinchData
```

### [Auxiliary types](@id lib-pub-aux-types)

```@docs
StorBoundsType
ConvexBounds
ConcaveBounds
StorBounds
```

!!! todo "Changes"
    To be added, once docstrings are written:
    - `EqualMassFlows`
    - `DifferentMassFlows`

## [Functions](@id lib-pub-functions)

```@docs
ChargeStorBounds
DischargeStorBounds
visualize_c_rates
```
