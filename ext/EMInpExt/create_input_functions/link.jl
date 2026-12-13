function EMInp.add_additional_fields!(map::OrderedDict{String,Any}, ::DHPipe)
    map["formulation"] = x -> nameof(typeof(formulation(x)))
    map["capacity"] = capacity
    map["pipeline_length"] = EMH.pipe_length
    map["pipeline_loss_factor"] = EMH.pipe_loss_factor
    map["temperature_ground"] = EMH.t_ground
    map["resource_heat"] = EMH.resource_heat
end
