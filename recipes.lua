local state = require("state")

local recipes = {}

function recipes.ingredients(recipe)
  local ingredients = {}

  local fluid_temp_options = {}
  for _, ingredient in ipairs(recipe.ingredients) do
    local id = ingredient.type .. "-" .. ingredient.name
    ingredients[id] = ingredient.amount

    if ingredient.type == "fluid" then
      fluid_temp_options[ingredient.name] = {}
      if ingredient.temperature then
        fluid_temp_options[ingredient.name][ingredient.temperature] = true
      else
        for temp, _ in pairs(state.fluid_temps[ingredient.name]) do
          if (not ingredient.minimum_temperature or temp >= ingredient.minimum_temperature) and (not ingredient.maximum_temperature or temp <= ingredient.maximum_temperature) then
            fluid_temp_options[ingredient.name][temp] = true
          end
        end
      end
    end
  end

  if next(fluid_temp_options) == nil then
    return { { ingredients = ingredients, ids = {} } }
  end

  local in_options = { { ingredients = ingredients, ids = {} } }
  for name, temps in pairs(fluid_temp_options) do
    local default_temp = prototypes.fluid[name].default_temperature
    local old = in_options
    in_options = {}
    for temp, _ in pairs(temps) do
      for _, opt in ipairs(old) do
        if temp == default_temp then
          table.insert(in_options, opt)
        else
          local altered = {}
          local old_id = "fluid-" .. name
          local new_id = old_id .. "-" .. temp

          for key, value in pairs(opt.ingredients) do
            if key == old_id then
              altered[new_id] = value
            else
              altered[key] = value
            end
          end

          local ids = {}
          for _, id in pairs(opt.ids) do
            table.insert(ids, id)
          end

          table.insert(ids, new_id)
          table.insert(in_options, { ingredients = altered, ids = ids, temp = temp })
        end
      end
    end
  end

  return in_options
end

function recipes.included(recipe)
  if
      not state.recipes_fixed[recipe.name] and recipe.enabled == false and
      (not state.recipes_locked[recipe.name] or recipe.hidden)
  then
    return false
  end

  if #recipe.ingredients == 0 and #recipe.products == 0 then
    return false
  end

  return true
end

function recipes.products(products)
  local result = {}
  local catalyst
  local total = 0

  for _, product in ipairs(products) do
    local id = product.type .. "-" .. product.name
    if product.type == "fluid" and product.temperature and product.temperature ~= prototypes.fluid[product.name].default_temperature then
      id = id .. "-" .. product.temperature
    end

    local amount = product.amount
    if not amount then
      amount = (product.amount_max + product.amount_min) / 2
    end

    if product.independent_probability then
      amount = amount * product.independent_probability
    end

    if product.shared_probability then
      amount = amount * (product.shared_probability.max - product.shared_probability.min)
    end

    if product.extra_count_fraction then
      amount = amount + product.extra_count_fraction
    end

    if not result[id] then
      result[id] = 0
    end

    result[id] = result[id] + amount
    total = total + amount

    if product.ignored_by_productivity then
      if not catalyst then
        catalyst = {}
      end

      if not catalyst[id] then
        catalyst[id] = 0
      end

      catalyst[id] = catalyst[id] + product.ignored_by_productivity
    end
  end

  return result, catalyst, total
end

function recipes.store_used_items(recipe)
  for id, _ in pairs(recipe["in"]) do
    state.items_used[id] = true
  end

  for id, _ in pairs(recipe["out"]) do
    state.items_used[id] = true
  end
end

function recipes.add_value(entity, key, value)
  if not entity[key] then
    entity[key] = value
  else
    entity[key] = entity[key] + value
  end
end

function recipes.as_percentage(entity)
  local total = 0
  for _, value in pairs(entity) do
    total = total + value
  end

  local result = {}
  for key, value in pairs(entity) do
    result[key] = value / total
  end

  return result
end

return recipes
