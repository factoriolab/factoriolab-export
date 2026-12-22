local recipes = require("recipes")
local state = require("state")
local utils = require("utils")

local entities = {}

local function size(entity)
  local box = entity.collision_box
  if not box then
    return { 0, 0 }
  end

  local left, top, right, bottom = 0, 0, 0, 0
  if box[1] then
    left = box[1][1]
    top = box[1][2]
    right = box[2][1]
    bottom = box[2][2]
  else
    left = box.left_top.x
    top = box.left_top.y
    right = box.right_bottom.x
    bottom = box.right_bottom.y
  end

  if entity.has_flag("placeable-off-grid") then
    return { right - left, bottom - top }
  end

  local width_even = (entity.tile_width % 2) == 0
  local height_even = (entity.tile_height % 2) == 0

  -- Count tile centers occluded by collision box
  local tile_width, tile_height
  if width_even then
    -- Box origin is offset 0.5 from tile centers
    tile_width = math.floor(0.5 - left) + math.floor(0.5 + right)
  else
    -- Add 1 for the box's {0, 0}
    tile_width = 1 + math.floor(-left) + math.floor(right)
  end

  if height_even then
    tile_height = math.floor(0.5 - top) + math.floor(0.5 + bottom)
  else
    tile_height = 1 + math.floor(-top) + math.floor(bottom)
  end

  return { tile_width, tile_height }
end

local function convert_energy(energy)
  return energy and energy ~= 0 and energy / 1000 * 60 or nil
end

function entities.get_usage(entity, quality)
  if entity.type == "fusion-generator" then
    local fluid

    for _, fluidbox in ipairs(entity.fluidbox_prototypes) do
      if fluidbox.filter and fluidbox.production_type == "input" then
        fluid = fluidbox.filter
        break
      end
    end

    if fluid == nil then
      return nil
    end

    local fluid_per_tick = entity.get_fluid_usage_per_tick(quality)
    local joules = fluid.heat_capacity
    local energy = fluid_per_tick * fluid.default_temperature * joules * -1
    return convert_energy(energy)
  elseif entity.type == "generator" then
    local usage = entity.get_max_power_output(quality)
    usage = usage and usage * -1
    return convert_energy(usage)
  else
    local usage = entity.get_max_energy_usage(quality)
    return convert_energy(usage)
  end
end

local function entity_usage(entity, quality)
  return entity.electric_energy_source_prototype and entities.get_usage(entity, quality)
end

local function entity_drain(entity)
  local drain = entity.electric_energy_source_prototype and entity.electric_energy_source_prototype.drain
  return convert_energy(drain)
end

local function entity_burner(entity, quality)
  if entity.type == "fusion-reactor" then
    local fluid

    for _, fluidbox in ipairs(entity.fluidbox_prototypes) do
      if fluidbox.filter and fluidbox.production_type == "output" then
        fluid = fluidbox.filter
        break
      end
    end

    if fluid == nil then
      return nil
    end

    local fluid_per_tick = entity.get_fluid_usage_per_tick(quality)
    local joules = fluid.heat_capacity
    local energy = fluid_per_tick * fluid.default_temperature * joules
    return convert_energy(energy)
  end

  return entity.burner_prototype and entities.get_usage(entity, quality) / entity.burner_prototype.effectivity
end

local function entity_heat(entity, quality)
  return entity.heat_energy_source_prototype and entities.get_usage(entity, quality)
end

function entities.item(entity)
  local sprite = "entity/" .. entity.name
  local item = {
    id = "entity-" .. entity.name,
    icon = sprite,
    types = { entity.type }
  }
  table.insert(state.items_meta, { item = item, sprite = sprite, scale = 2, proto = entity })
  state.item_map[item.id] = item
  return item
end

function entities.beacon(entity)
  local beacon = {
    effectivity = entity.distribution_effectivity,
    modules = utils.modules(entity) or 0,
    range = entity.get_supply_area_distance(),
    usage = entity_usage(entity),
    disallowedEffects = utils.disallowed_effects(entity),
    size = size(entity)
  }

  if next(entity.profile) then
    beacon.profile = entity.profile
  end

  local quality_record = {}
  for name, quality in pairs(state.abnormal_qualities) do
    local variant = {}

    if entity.distribution_effectivity_bonus_per_quality_level then
      variant.effectivity = beacon.effectivity + quality.level * entity.distribution_effectivity_bonus_per_quality_level
    end

    local modules = utils.modules(entity, quality)
    if modules ~= beacon.modules then
      variant.modules = modules
    end

    local range = entity.get_supply_area_distance(name)
    if range ~= beacon.range then
      variant.range = range
    end

    local usage = entity_usage(entity, name)
    if usage ~= beacon.usage then
      variant.usage = usage
    end

    if next(variant) ~= nil then
      quality_record[name] = variant
    end
  end

  if next(quality_record) ~= nil then
    beacon.qualityRecord = quality_record
  end

  return beacon
end

function entities.belt(entity)
  return { itemTypes = { "item" }, speed = entity.belt_speed * 8 * 60 }
end

function entities.pipe(entity)
  local speed_num = entity.get_pumping_speed()
  local pipe = {
    itemTypes = { "fluid" },
    speed = speed_num * 60
  }

  local quality_record = {}
  for name, quality in pairs(state.abnormal_qualities) do
    local variant = {}

    local speed = entity.get_pumping_speed(name)
    if speed ~= speed_num then
      variant.speed = speed * 60
    end

    if next(variant) ~= nil then
      quality_record[name] = variant
    end
  end

  if next(quality_record) ~= nil then
    pipe.qualityRecord = quality_record
  end

  return pipe
end

local function output_fluid(entity)
  for _, fluid_box in ipairs(entity.fluidbox_prototypes) do
    if fluid_box.filter and fluid_box.production_type == "output" then
      return fluid_box.filter.name
    end
  end
end

local function input_fluid(entity)
  for _, fluid_box in ipairs(entity.fluidbox_prototypes) do
    if fluid_box.filter and fluid_box.production_type == "input" then
      return fluid_box.filter.name
    end
  end
end

local function machine_speed(entity, quality)
  if utils.is_crafting_machine(entity) then
    return entity.get_crafting_speed(quality)
  elseif entity.type == "lab" then
    return entity.get_researching_speed(quality) or 1
  elseif entity.type == "mining-drill" then
    return entity.mining_speed or 1
  elseif entity.type == "offshore-pump" then
    return entity.get_pumping_speed(quality) * 60
  elseif entity.type == "boiler"
      or entity.type == "generator"
      or entity.type == "fusion-generator"
      or entity.type == "reactor" then
    if quality then
      local base_usage = entities.get_usage(entity)
      local quality_usage = entities.get_usage(entity, quality)
      return quality_usage / base_usage
    end

    return 1
  elseif entity.type == "fusion-reactor" then
    if quality then
      local base_burner = entity_burner(entity)
      local quality_burner = entity_burner(entity, quality)
      return quality_burner / base_burner
    end

    return 1
  else
    return 1
  end
end

local function machine_fuel_types(entity)
  -- TODO: Handle heat_energy_source_prototype, fluid_energy_source_prototype
  if not entity.burner_prototype or not entity.burner_prototype.fuel_categories then
    return nil
  end

  local fuel_types = {}

  for name, _ in pairs(entity.burner_prototype.fuel_categories) do
    table.insert(fuel_types, name)
  end

  return fuel_types
end

local function machine_pollution(entity, quality)
  local energy_source =
      entity.electric_energy_source_prototype or entity.burner_prototype or entity.heat_energy_source_prototype or
      entity.fluid_energy_source_prototype or
      entity.void_energy_source_prototype
  local usage = entity.get_max_energy_usage(quality)
  local result = energy_source.emissions_per_joule["pollution"] * usage * 60 * 60
  return result > 0 and result or nil
end

local function machine_silo(entity)
  if entity.type ~= "rocket-silo" then
    return nil
  end

  return {
    parts = entity.rocket_parts_required,
    launch = 0
  }
end

local function machine_base_effect(entity)
  if entity.type == "reactor" then
    if entity.burner_prototype and entity.burner_prototype.effectivity ~= 1 then
      return { productivity = entity.burner_prototype.effectivity - 1 }
    end
  end

  return entity.effect_receiver and entity.effect_receiver.base_effect or nil
end

local function machine_ingredient_usage(entity)
  local percent = entity.science_pack_drain_rate_percent
  if not percent or percent == 100 then
    return nil
  end

  return percent / 100
end

local function add_producers(id, categories, type)
  for category, _ in pairs(categories) do
    if not state.producers[type][category] then
      state.producers[type][category] = { id }
    else
      table.insert(state.producers[type][category], id)
    end
  end
end

local function process_producers(entity, item)
  if entity.crafting_categories then
    add_producers(item.id, entity.crafting_categories, "crafting")
  end

  if entity.resource_categories then
    add_producers(item.id, entity.resource_categories, "resource")
    if #entity.fluidbox_prototypes > 0 then
      add_producers(item.id, entity.resource_categories, "resource_fluid")
    end
  end

  if entity.burner_prototype then
    add_producers(item.id, entity.burner_prototype.fuel_categories, "burner")
  end

  if entity.type == "boiler"
      or entity.type == "fusion-generator"
      or entity.type == "fusion-reactor"
      or entity.type == "generator"
      or entity.type == "offshore-pump"
      or entity.type == "reactor"
  then
    state.machines[entity.type][entity.name] = {
      id = item.id,
      input = input_fluid(entity),
      output = output_fluid(entity)
    }
  elseif entity.type == "rocket-silo" then
    -- TODO: Handle silos without fixed part recipes?
    if entity.fixed_recipe then
      local recipe = entity.fixed_recipe
      local out, catalyst, total = recipes.products(recipe.products)
      local part
      local recipe_in = {}
      for item_id, amount in pairs(out) do
        part = item_id
        recipe_in[item_id] = out[item_id] * entity.rocket_parts_required
      end

      if part then
        state.machines.silo[entity.name] = { id = item.id, part = part, recipe_in = recipe_in }
      end
    end
  elseif entity.type == "lab" then
    table.insert(state.machines.lab, item.id)
  end
end

function entities.machine(entity, item)
  local base_speed = machine_speed(entity)

  if base_speed == 0 then
    return nil
  end

  local machine = {
    speed = base_speed,
    modules = utils.modules(entity),
    disallowedEffects = utils.disallowed_effects(entity),
    usage = entity_usage(entity),
    drain = entity_drain(entity),
    burner = entity_burner(entity),
    heat = entity_heat(entity),
    pollution = machine_pollution(entity),
    fuelTypes = machine_fuel_types(entity),
    neighborBonus = entity.neighbour_bonus and entity.neighbour_bonus ~= 0 and entity.neighbour_bonus * 100,
    silo = machine_silo(entity),
    size = size(entity),
    baseEffect = machine_base_effect(entity),
    locations = utils.locations(entity),
    ingredientUsage = machine_ingredient_usage(entity)
  }

  local quality_record = {}
  for name, quality in pairs(state.abnormal_qualities) do
    local variant = {}

    local speed = machine_speed(entity, name)
    if speed ~= machine.speed then
      variant.speed = speed
    end

    local modules = utils.modules(entity, quality)
    if modules ~= machine.modules then
      variant.modules = modules
    end

    local usage = entity_usage(entity, name)
    if usage ~= machine.usage then
      variant.usage = usage
    end

    local burner = entity_burner(entity, name)
    if burner ~= machine.burner then
      variant.burner = burner
    end

    local heat = entity_heat(entity, name)
    if heat ~= machine.heat then
      variant.heat = heat
    end

    local pollution = machine_pollution(entity, name)
    if pollution ~= machine.pollution then
      variant.pollution = pollution
    end

    if next(variant) ~= nil then
      quality_record[name] = variant
    end
  end

  if next(quality_record) ~= nil then
    machine.qualityRecord = quality_record
  end

  process_producers(entity, item)
  if entity.fixed_recipe then
    state.recipes_fixed[entity.fixed_recipe] = true
  end

  return machine
end

function entities.cargo_wagon(entity)
  local wagon = {
    itemTypes = { "item" },
    capacity = entity.get_inventory_size(defines.inventory.cargo_wagon),
    capacityType = "stacks"
  }

  local quality_record = {}
  for name, quality in pairs(state.abnormal_qualities) do
    local variant = {}

    local capacity = entity.get_inventory_size(defines.inventory.cargo_wagon, name)
    if capacity ~= wagon.capacity then
      variant.capacity = capacity
    end

    if next(variant) ~= nil then
      quality_record[name] = variant
    end
  end

  if next(quality_record) ~= nil then
    wagon.qualityRecord = quality_record
  end

  return wagon
end

function entities.fluid_wagon(entity)
  local wagon = {
    itemTypes = { "fluid" },
    capacity = entity.get_fluid_capacity()
  }

  local quality_record = {}
  for name, quality in pairs(state.abnormal_qualities) do
    local variant = {}

    local capacity = entity.get_fluid_capacity(name)
    if capacity ~= wagon.capacity then
      variant.capacity = capacity
    end

    if next(variant) ~= nil then
      quality_record[name] = variant
    end
  end

  if next(quality_record) ~= nil then
    wagon.qualityRecord = quality_record
  end

  return wagon
end

local function inserter_speed(entity, quality)
  local rotations_per_tick = entity.get_inserter_rotation_speed(quality)
  local ticks_per_rotation = math.max(math.floor(1 / rotations_per_tick / 2) * 2, 1)
  local rotations_per_sec = 1 / ticks_per_rotation * 60
  local degrees_per_sec = rotations_per_sec * 360
  return degrees_per_sec
end

function entities.inserter(entity)
  local inserter = {
    speed = inserter_speed(entity),
    stack = entity.inserter_stack_size_bonus,
    category = entity.bulk and "bulk" or nil,
    ignoresBonus = entity.uses_inserter_stack_size_bonus == false and true or nil
  }

  local quality_record = {}
  for name, quality in pairs(state.abnormal_qualities) do
    local variant = {}

    local speed = inserter_speed(entity, name)
    if inserter.speed ~= speed then
      variant.speed = speed
    end

    if next(variant) ~= nil then
      quality_record[name] = variant
    end
  end

  if next(quality_record) ~= nil then
    inserter.qualityRecord = quality_record
  end

  return inserter
end

return entities
