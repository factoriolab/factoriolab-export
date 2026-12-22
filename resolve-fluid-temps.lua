local iterate_collection = require("iterate-collection")
local process_technologies = require("process-technologies")
local items = require("items")

return function()
  local function process_entity(name, proto)
    if proto.parameter then
      return
    end

    if (proto.type == "boiler" or proto.name == "fusion-reactor") and proto.target_temperature then
      local fluid
      for _, fluidbox in ipairs(proto.fluidbox_prototypes) do
        if fluidbox.filter then
          if fluidbox.production_type == "input" then
            if not fluid then
              fluid = fluidbox.filter
            end
          else
            fluid = fluidbox.filter
            break
          end
        end
      end

      if fluid then
        items.add_temp(fluid.name, proto.target_temperature)
      end
    end
  end

  local function process_recipe(name, proto)
    if proto.parameter then
      return
    end

    for _, ingredient in ipairs(proto.ingredients) do
      if ingredient.type == "fluid" then
        if ingredient.minimum_temperature ~= nil then
          items.add_temp(ingredient.name, ingredient.minimum_temperature)
        end

        if ingredient.maximum_temperature ~= nil then
          items.add_temp(ingredient.name, ingredient.maximum_temperature)
        end

        if ingredient.temperature ~= nil then
          items.add_temp(ingredient.name, ingredient.temperature)
        end
      end
    end

    for _, product in ipairs(proto.products) do
      if product.type == "fluid" and product.temperature then
        items.add_temp(product.name, product.temperature)
      end
    end
  end

  iterate_collection(
    prototypes.recipe,
    process_recipe,
    function()
      iterate_collection(prototypes.entity, process_entity, process_technologies)
    end
  )
end
