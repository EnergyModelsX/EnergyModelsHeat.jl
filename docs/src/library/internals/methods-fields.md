# [Methods - Accessing fields](@id lib-int-met_field)

## [Index](@id lib-int-met_field-idx)

```@index
Pages = ["methods-fields.md"]
```

## [`DHPipe`](@id lib-int-met_field-dhpipe)

```@docs
EMH.pipe_length
EMH.pipe_loss_factor
EMH.t_ground
EMH.resource_heat
EMH.t_supply
```

## [`HeatPump`](@id lib-int-met_field-heatpump)

```@docs
EMH.eff_carnot
EMH.t_sink
EMH.t_source
EMH.cap_lower_bound
EMH.heat_in_resource(::HeatPump)
EMH.driving_force_resource(::HeatPump)
```

## [`ThermalEnergyStorage`](@id lib-int-met_field-thermalenergystorage)

```@docs
EMH.heat_loss_factor
EMH.level_discharge
EMH.level_charge
```

## [`HeatExchanger`](@id lib-int-met_field-heatexchanger)

```@docs
EMH.heat_in_resource(::EMH.AbstractHeatExchanger)
EMH.heat_out_resource(::EMH.AbstractHeatExchanger)
EMH.driving_force_resource(::EMH.DirectHeatUpgrade)
```

## [`PinchData`](@id lib-int-met_field-pinchdata)
