local state = {}

-- The first player, used to request translations and take icons screenshot.
state.player = nil
state.data = {
  version = script.active_mods,
  flags = {
    "fluidCostRatio",
    "maximumFactor",
    "minimumFactor",
    "miningDepletion",
    "miningProductivity",
    "pollution",
    "power",
    "researchSpeed"
  },
  categories = {},
  icons = {},
  items = {},
  recipes = {},
  locations = {},
  defaults = {
    researchedTechnologies = {},
    recipeProductivity = {}
  }
}
-- Optional flags to be added based on data. Record<string, true>
state.flags = {}
-- Icons to be generated during write_icons. { sprite: string, scale: number }[]
state.icons = {}
-- Qualities with level > 0 in this data. Used to generate quality info for entities.
state.abnormal_qualities = {}
-- Meta items. { item: Item, sprite: string, scale: number, proto: Entity }[]
state.items_meta = {}
-- Items used in recipes. Record<string, true>
state.items_used = {}
-- Items removed because they are not needed in the final data. Record<string, true>
state.items_removed = {}
-- Temperatures found for fluids. Record<string, Record<number, true>>
state.fluid_temps = {}
-- Meta recipes. { recipe: Recipe, sprite: string, scale: number, localised_string: string, proto: Entity }[]
state.recipes_meta = {}
-- Recipes that can be enabled in this data set. Record<string, true>
state.recipes_enabled = {}
-- Recipes locked by technologies. Record<string, true>
state.recipes_locked = {}
-- Recipes that are specified as the fixed_recipe of a prototype. Record<string, true>
state.recipes_fixed = {}
-- Producer ids. Record<string, string[]>
state.producers = {
  burner = {},
  crafting = {},
  resource = {},
  resource_fluid = {}
}
state.machines = {
  boiler = {},               -- Record<string, MachineInfo>
  ["fusion-generator"] = {}, -- Record<string, MachineInfo>
  ["fusion-reactor"] = {},   -- Record<string, MachineInfo>
  generator = {},            -- Record<string, MachineInfo>
  lab = {},                  -- string[]
  ["offshore-pump"] = {},    -- Record<string, MachineInfo>
  reactor = {},              -- Record<string, MachineInfo>
  silo = {}                  -- Record<string, SiloInfo>
}
-- Map of item id to item. Record<string, Item>
state.item_map = {}
-- Tick of last log message. number | nil
state.tick = nil
-- Number of entries to process per tick
state.entries_per_tick = 100

for name, quality in pairs(prototypes.quality) do
  if quality.level > 0 then
    state.abnormal_qualities[name] = quality
  end
end

-- Intended for debugging only, should not be used in release
function state.print(message)
  if not state.tick then
    state.tick = game.tick
  end

  local ticks = game.tick - state.tick
  state.tick = game.tick
  state.player.print(message .. " " .. ticks)
end

return state
