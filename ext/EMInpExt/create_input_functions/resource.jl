function EMInp.input_map(::ResourceHeat)
    return OrderedDict{String,Any}(
        "type" => x -> nameof(typeof(x)),
        "temperature_supply" => EMH.t_supply,
        "temperature_return" => EMH.t_return,
    )
end
