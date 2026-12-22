local iterate_collection = require("iterate-collection")
local process_categories = require("process-categories")
local entities = require("entities")
local recipes = require("recipes")
local state = require("state")
local technologies = require("technologies")
local utils = require("utils")

return function()
  local function process_item_recipes(name, proto)
    if proto.parameter then
      return
    end

    if #proto.rocket_launch_products > 0 then
      -- Rocket launch recipes
      local product_proto = utils.first_product_proto(proto.rocket_launch_products)
      local out, catalyst, total = recipes.products(proto.rocket_launch_products)
      local first_out = next(out)
      local item = state.item_map[first_out]
      local id = "item-" .. name

      for entity_name, info in pairs(state.machines.silo) do
        local recipe_in = { [id] = 1 }
        for item_id, amount in pairs(info.recipe_in) do
          if not recipe_in[item_id] then
            recipe_in[item_id] = 0
          end

          recipe_in[item_id] = recipe_in[item_id] + amount
        end

        local recipe = {
          id = info.id .. "-" .. id .. "-launch",
          icon = item.icon,
          time = 40.6,
          ["in"] = recipe_in,
          out = out,
          catalyst = catalyst,
          part = info.part,
          producers = { info.id }
        }

        recipes.store_used_items(recipe)
        table.insert(
          state.recipes_meta,
          {
            recipe = recipe,
            localised_name = { "factoriolab-export.launch-item", proto.localised_name },
            proto = product_proto
          }
        )
      end
    end

    if proto.spoil_result then
      -- Spoil recipes
      local item = state.item_map["item-" .. proto.spoil_result.name]
      local recipe = {
        id = name .. "-spoil",
        icon = item.icon,
        time = 1,
        ["in"] = { ["item-" .. name] = 1 },
        out = { [item.id] = 1 }
      }

      recipes.store_used_items(recipe)
      table.insert(
        state.recipes_meta,
        {
          recipe = recipe,
          localised_name = { "factoriolab-export.x-from-y", proto.spoil_result.localised_name, proto.localised_name },
          proto = proto.spoil_result
        }
      )
    end

    if
        proto.plant_result and proto.plant_result.mineable_properties.minable and
        proto.plant_result.mineable_properties.products
    then
      -- Agriculture recipes
      local product_proto = utils.first_product_proto(proto.plant_result.mineable_properties.products)
      local out, catalyst, total = recipes.products(proto.plant_result.mineable_properties.products)
      local first_out = next(out)
      local item = state.item_map[first_out]
      local sprite = "entity/" .. proto.plant_result.name
      table.insert(state.icons, { sprite = sprite, scale = 2 })
      local recipe = {
        id = proto.plant_result.name .. "-harvest",
        icon = sprite,
        time = proto.plant_result.growth_ticks / 60,
        ["in"] = { ["item-" .. name] = 1 },
        out = out,
        catalyst = catalyst,
        cost = 100 / total,
        locations = utils.locations(proto.plant_result),
        flags = { "showCount" }
      }

      recipes.store_used_items(recipe)
      table.insert(
        state.recipes_meta,
        {
          recipe = recipe,
          localised_name = { "factoriolab-export.harvest-item", proto.plant_result.localised_name },
          proto = product_proto
        }
      )
    end
  end

  local function process_entity_recipes(name, proto)
    if proto.parameter then
      return
    end

    if proto.type == "resource" then
      -- Resource recipes
      if proto.mineable_properties.minable and proto.mineable_properties.products then
        local product_proto = utils.first_product_proto(proto.mineable_properties.products)
        local out, catalyst, total = recipes.products(proto.mineable_properties.products)
        local first_out = next(out)
        local item = state.item_map[first_out]

        local producers = state.producers.resource[proto.resource_category] or {}
        local recipe_in = {}
        if proto.mineable_properties.required_fluid and proto.mineable_properties.fluid_amount then
          recipe_in["fluid-" .. proto.mineable_properties.required_fluid] = proto.mineable_properties.fluid_amount
          producers = state.producers.resource_fluid[proto.resource_category]
        end

        local locations = {}
        for surface_name, surface_proto in pairs(prototypes.space_location) do
          if utils.has_resource(surface_proto, name) then
            table.insert(locations, surface_name)
          end
        end

        if item and #locations > 0 and #producers > 0 and total > 0 then
          local recipe = {
            id = name .. "-mining",
            icon = item.icon,
            time = proto.mineable_properties.mining_time,
            ["in"] = recipe_in,
            out = out,
            catalyst = catalyst,
            producers = producers,
            cost = 100 / total,
            flags = { "mining" },
            locations = locations
          }

          if proto.infinite_resource then
            table.insert(recipe.flags, "infinite")
          end

          recipes.store_used_items(recipe)
          table.insert(
            state.recipes_meta,
            {
              recipe = recipe,
              localised_name = { "factoriolab-export.mining-item", proto.localised_name },
              proto = product_proto
            }
          )
        end
      end
    elseif proto.type == "reactor" then
      local info = state.machines.reactor[name]
      local heat = entities.get_usage(proto)
      if proto.burner_prototype and proto.burner_prototype.effectivity ~= 1 then
        heat = heat / proto.burner_prototype.effectivity
      end

      local recipe = {
        id = name .. "-react",
        icon = "virtual-signal/signal-thermometer-red",
        category = "power",
        row = 1,
        time = 1,
        ["in"] = {},
        out = { ["heat"] = heat },
        producers = { info.id }
      }
      recipes.store_used_items(recipe)
      table.insert(state.recipes_meta, {
        recipe = recipe,
        proto = proto,
      })
    elseif proto.type == "fusion-generator" then
      local info = state.machines["fusion-generator"][name]
      local usage = proto.get_fluid_usage_per_tick() * 60
      local recipe_in = {
        ["fluid-" .. info.input] = usage
      }
      local recipe_out = {
        ["fluid-" .. info.output] = usage * (proto.effectivity or 1)
      }

      local recipe = {
        id = name .. "-generate",
        icon = "virtual-signal/signal-lightning",
        category = "power",
        row = 2,
        time = 1,
        ["in"] = recipe_in,
        out = recipe_out,
        producers = { info.id }
      }
      recipes.store_used_items(recipe)
      table.insert(state.recipes_meta, {
        recipe = recipe,
        proto = proto,
      })
    elseif proto.type == "generator" then
      local info = state.machines["generator"][name]
      if info.input and state.fluid_temps[info.input] then
        local fluid = prototypes.fluid[info.input]
        local usage = proto.get_fluid_usage_per_tick() * 60
        for temp, _ in pairs(state.fluid_temps[info.input]) do
          local diff = temp - fluid.default_temperature
          if diff > 0 and temp <= proto.maximum_temperature then
            local fluid_temp = info.input
            if temp ~= fluid.default_temperature then
              fluid_temp = fluid_temp .. "-" .. temp
            end

            local recipe_in = {
              ["fluid-" .. fluid_temp] = usage
            }

            local recipe_out = {}
            if info.output then
              recipe_out[info.output] = usage
            end

            local recipe = {
              id = name .. "-" .. fluid_temp .. "-generate",
              icon = "virtual-signal/signal-lightning",
              category = "power",
              row = 2,
              time = 1,
              ["in"] = recipe_in,
              out = recipe_out,
              producers = { info.id }
            }
            recipes.store_used_items(recipe)

            if temp == proto.maximum_temperature then
              table.insert(state.recipes_meta, {
                recipe = recipe,
                proto = proto,
              })
            else
              recipe.iconText = temp .. "°"
              recipe.usageFactor = diff / (proto.maximum_temperature - fluid.default_temperature)

              table.insert(state.recipes_meta, {
                recipe = recipe,
                localised_name = { "factoriolab-export.fluid-temp", proto.localised_name, temp },
                proto = proto,
              })
            end
          end
        end
      end
    end
  end

  local function process_fluid_recipes(name, proto)
    if proto.parameter then
      return
    end

    local item = state.item_map["fluid-" .. name]

    -- Offshore pump recipes
    local locations = {}
    for surface_name, surface_proto in pairs(prototypes.space_location) do
      if utils.has_ocean(surface_proto, name) then
        table.insert(locations, surface_name)
      end
    end

    if #locations > 0 then
      local producers = {}
      for _, info in pairs(state.machines["offshore-pump"]) do
        if not info.output or info.output == name then
          table.insert(producers, info.id)
        end
      end

      if #producers > 0 then
        local recipe = {
          id = name .. "-pump",
          icon = item.icon,
          time = 1,
          ["in"] = {},
          out = { [item.id] = 1 },
          producers = producers,
          locations = locations
        }

        recipes.store_used_items(recipe)
        table.insert(
          state.recipes_meta,
          {
            recipe = recipe,
            localised_name = { "factoriolab-export.offshore-pump-item", proto.localised_name },
            proto = proto
          }
        )
      end
    end

    -- Boiler recipes
    for boiler_name, info in pairs(state.machines.boiler) do
      if info.output == name and info.input then
        local input_id = "fluid-" .. info.input
        local boiler = prototypes.entity[boiler_name]
        local input = prototypes.fluid[info.input]
        local temp_diff = boiler.target_temperature - input.default_temperature
        local input_joules = input.heat_capacity
        local output_joules = proto.heat_capacity
        local energy_reqd = temp_diff * input_joules / 1000
        local output_fluid = input_joules / output_joules
        local boiler_power = entities.get_usage(boiler)
        local speed = boiler_power / energy_reqd
        local out_id = "fluid-" .. name
        if boiler.target_temperature ~= proto.default_temperature then
          out_id = out_id .. "-" .. boiler.target_temperature
        end

        local out_item = state.item_map[out_id]

        local recipe = {
          id = boiler_name .. "-" .. name .. "-boil",
          icon = out_item.icon,
          time = 1,
          ["in"] = { [input_id] = speed },
          out = { [out_id] = output_fluid * speed },
          producers = { info.id }
        }

        recipes.store_used_items(recipe)
        table.insert(
          state.recipes_meta,
          {
            recipe = recipe,
            localised_name = { "factoriolab-export.x-from-y-in", prototypes.fluid[name].localised_name, prototypes.fluid[info.input].localised_name, prototypes.entity[boiler_name].localised_name },
            proto = proto
          }
        )
      end
    end

    -- Fusion reactor recipes
    for reactor_name, info in pairs(state.machines["fusion-reactor"]) do
      if info.output == name then
        local reactor = prototypes.entity[reactor_name]
        local usage = reactor.get_fluid_usage_per_tick() * 60
        local recipe_in = {
          ["fluid-" .. info.input] = usage
        }
        local recipe_out = {
          ["fluid-" .. info.output] = usage * (reactor.effectivity or 1)
        }

        local recipe = {
          id = reactor_name .. "-react",
          icon = item.icon,
          category = "power",
          row = 0,
          time = 1,
          ["in"] = recipe_in,
          out = recipe_out,
          producers = { info.id }
        }

        recipes.store_used_items(recipe)
        table.insert(
          state.recipes_meta,
          {
            recipe = recipe,
            localised_name = { "factoriolab-export.x-from-y-in", prototypes.fluid[name].localised_name, prototypes.fluid[info.input].localised_name, prototypes.entity[reactor_name].localised_name },
            proto = proto
          }
        )
      end
    end
  end

  local function process_recipe(name, proto)
    if proto.parameter or not recipes.included(proto) then
      return
    end

    local sprite = "recipe/" .. name
    local out, catalyst = recipes.products(proto.products)

    local producer_map = {}
    local function add_category(category)
      local producers = state.producers.crafting[category]
      if not producers then
        return
      end

      for _, producer in ipairs(producers) do
        producer_map[producer] = true
      end
    end

    local recycling = false
    for _, category in ipairs(proto.categories) do
      if category == "recycling" then
        recycling = true
      end
      add_category(category)
    end

    local producers = {}
    for producer, _ in pairs(producer_map) do
      table.insert(producers, producer)
    end

    local in_options = recipes.ingredients(proto)

    for _, opt in pairs(in_options) do
      local recipe_id = name
      for _, fluid_id in pairs(opt.ids) do
        recipe_id = recipe_id .. "-" .. fluid_id
        technologies.add_recipe_alias(name, recipe_id)
      end

      local recipe = {
        id = recipe_id,
        icon = sprite,
        time = proto.energy,
        ["in"] = opt.ingredients,
        out = out,
        catalyst = catalyst,
        disallowedEffects = utils.disallowed_effects(proto),
        locations = utils.locations(proto)
      }

      local flags = {}
      if recycling then
        table.insert(flags, "recycling")
      else
        recipes.store_used_items(recipe)
      end

      if state.recipes_locked[name] then
        table.insert(flags, "locked")
      end

      if next(producers) then
        recipe.producers = producers
      end

      if next(flags) then
        recipe.flags = flags
      end

      if opt.temp then
        recipe.iconText = opt.temp .. "°"
        table.insert(state.recipes_meta,
          {
            recipe = recipe,
            localised_name = { "factoriolab-export.fluid-temp", proto.localised_name, opt.temp },
            sprite =
                sprite,
            scale = 2,
            proto = proto
          })
      else
        table.insert(state.recipes_meta, { recipe = recipe, sprite = sprite, scale = 2, proto = proto })
      end

      local forceRecipe = state.player.force.recipes[name]
      if (forceRecipe and forceRecipe.productivity_bonus > 0) then
        state.data.defaults.recipeProductivity[recipe.id] = forceRecipe.productivity_bonus * 100
      end
    end
  end

  iterate_collection(
    prototypes.recipe,
    process_recipe,
    function()
      iterate_collection(
        prototypes.item,
        process_item_recipes,
        function()
          iterate_collection(
            prototypes.entity,
            process_entity_recipes,
            function()
              iterate_collection(prototypes.fluid, process_fluid_recipes, process_categories)
            end
          )
        end
      )
    end
  )
end
