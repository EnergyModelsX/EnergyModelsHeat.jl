function EMInp.input_map(node::HeatPump)
    map = OrderedDict{String,Any}(
        "type" => x -> nameof(typeof(x)),
    )
    EMInp.add_capacity_field!(map, node)
    EMInp.add_opex_fields!(map, node)
    map["minimum_load"] = x -> x.cap_lower_bound
    map["temperature_source"] = EMH.t_source
    map["temperature_sink"] = EMH.t_sink
    map["carnot_efficiency"] = EMH.eff_carnot
    map["resource_heat"] = EMH.heat_in_resource
    map["resource_driving_force"] = EMH.driving_force_resource
    map["output"] = output_dict

    return map
end

function EMInp.add_additional_fields!(
    map::OrderedDict{String,Any},
    ::BoundRateTES,
)
    map["heat_loss_factor"] = EMH.heat_loss_factor
    map["charge_to_level_capacity_ratio"] = EMH.level_charge
    map["discharge_to_level_capacity_ratio"] = EMH.level_discharge
end
function EMInp.add_additional_fields!(
    map::OrderedDict{String,Any},
    ::EMH.AbstractHeatExchanger,
)
    map["assumptions_type"] = x -> nameof(first(typeof(x).parameters))
    map["delta_T_min"] = x -> x.delta_t_min
end
function EMInp.add_additional_fields!(
    map::OrderedDict{String,Any},
    ::ThermalEnergyStorage,
)
    map["heat_loss_factor"] = EMH.heat_loss_factor
end
