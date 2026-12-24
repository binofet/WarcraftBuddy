-- dungeon/camp.lua asks for "field" as its neighbours in dungeon/ do; from
-- raid.lua that is looked for here. The same one, so that what it has seen of
-- the ground is kept once.
return include("dungeon/field")
