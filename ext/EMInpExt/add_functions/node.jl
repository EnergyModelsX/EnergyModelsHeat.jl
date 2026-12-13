function EMInp.create_single_node(
    node_type::Type{HeatPump},
    id,
    node_data::Dict,
    case_data::AbstractCaseData,
    storyline::AbstractStoryline,
    modeltype::EnergyModel,
)
    # Extract the time structure and the resources
    𝒯 = get_time_struct(case_data)
    𝒫 = get_products(case_data)
    dir_data = data_path(case_data)

    # Create the node
    return node_type(
        id,
        time_profile(node_data["capacity"], 𝒯, dir_data),
        node_data["minimum_load"],
        time_profile(node_data["temperature_source"], 𝒯, dir_data),
        time_profile(node_data["temperature_sink"], 𝒯, dir_data),
        time_profile(node_data["carnot_efficiency"], 𝒯, dir_data),
        match_resource(node_data["resource_heat"], 𝒫),
        match_resource(node_data["resource_driving_force"], 𝒫),
        time_profile(node_data["OPEX_variable"], 𝒯, dir_data),
        time_profile(node_data["OPEX_fixed"], 𝒯, dir_data),
        resource_dict(Dict(node_data["output"]), 𝒫),
        create_data(node_type, node_data, case_data, modeltype),
    )
end
function EMInp.create_single_node(
    node_type::Union{Type{HeatExchanger},Type{DirectHeatUpgrade}},
    id,
    node_data::Dict,
    case_data::AbstractCaseData,
    storyline::AbstractStoryline,
    modeltype::EnergyModel,
)
    # Extract the time structure and the resources
    𝒯 = get_time_struct(case_data)
    𝒫 = get_products(case_data)
    dir_data = data_path(case_data)

    # Extract the assumption of the heat exchanger, `DifferentMassFlows` if not specified
    if haskey(node_data, "assumptions_type")
        assumption = map_type(ASSUMPTIONS_MAP, node_data, "assumptions_type")
    else
        assumption = DifferentMassFlows
    end

    # Create the node
    delta_t_min = node_data["delta_T_min"]
    return node_type{assumption,typeof(delta_t_min)}(
        id,
        time_profile(node_data["capacity"], 𝒯, dir_data),
        time_profile(node_data["OPEX_variable"], 𝒯, dir_data),
        time_profile(node_data["OPEX_fixed"], 𝒯, dir_data),
        resource_dict(Dict(node_data["input"]), 𝒫),
        resource_dict(Dict(node_data["output"]), 𝒫),
        create_data(node_type, node_data, case_data, modeltype),
        delta_t_min,
    )
end
function EMInp.create_single_node(
    node_type::Type{ThermalEnergyStorage},
    id,
    node_data::Dict,
    case_data::AbstractCaseData,
    storyline::AbstractStoryline,
    modeltype::EnergyModel,
)
    # Extract the time structure and the resources
    𝒯 = get_time_struct(case_data)
    𝒫 = get_products(case_data)
    dir_data = data_path(case_data)

    # Create the storage parameters, the discharge is unlimited if it is not specified
    if haskey(node_data, "discharge_parameters_type")
        discharge_par = get_stor_params("discharge", node_data, dir_data, 𝒯, storyline)
    else
        discharge_par = StorOpexVar(FixedProfile(0))
    end

    # Create the node
    stor_behavior = map_type(STORAGEBEHAVIOR_MAP, node_data, "storage_behavior")
    return ThermalEnergyStorage{stor_behavior}(
        id,
        get_stor_params("charge", node_data, dir_data, 𝒯, storyline),
        get_stor_params("level", node_data, dir_data, 𝒯, storyline),
        discharge_par,
        match_resource(node_data["resource_stored"], 𝒫),
        node_data["heat_loss_factor"],
        resource_dict(Dict(node_data["input"]), 𝒫),
        resource_dict(Dict(node_data["output"]), 𝒫),
        create_data(node_type, node_data, case_data, modeltype),
    )
end
function EMInp.create_single_node(
    node_type::Type{BoundRateTES},
    id,
    node_data::Dict,
    case_data::AbstractCaseData,
    storyline::AbstractStoryline,
    modeltype::EnergyModel,
)
    # Extract the time structure and the resources
    𝒯 = get_time_struct(case_data)
    𝒫 = get_products(case_data)
    dir_data = data_path(case_data)

    # Create the node
    stor_behavior = map_type(STORAGEBEHAVIOR_MAP, node_data, "storage_behavior")
    return BoundRateTES{stor_behavior}(
        id,
        get_stor_params("level", node_data, dir_data, 𝒯, storyline),
        match_resource(node_data["resource_stored"], 𝒫),
        node_data["heat_loss_factor"],
        node_data["charge_to_level_capacity_ratio"],
        node_data["discharge_to_level_capacity_ratio"],
        resource_dict(Dict(node_data["input"]), 𝒫),
        resource_dict(Dict(node_data["output"]), 𝒫),
        create_data(node_type, node_data, case_data, modeltype),
    )
end
