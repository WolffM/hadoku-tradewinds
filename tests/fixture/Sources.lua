-- Hand-made sources for the fixture's two recipe items.
Tradewinds_Sources = {
generated = 1000,
credit = "Recipe sources from AllTheThings",
home = "https://github.com/ATTWoWAddon/AllTheThings",
items = {
  [555]={{how="vendor",npcs={9001},side="H",place="The Barrens",cost={{"c",3402,"Merchant's Favor",180}},rep={2587,"Durotar Supply and Logistics",6}},{how="vendor",npcs={9000},side="A",place="Redridge Mountains",cost={{"c",3402,"Merchant's Favor",180}},rep={2586,"Azeroth Commerce Authority",6}},{how="drop",npcs={9002,9003},place="Scholomance"},{how="world"}},
  [556]={{how="vendor",npcs={9004},place="Desolace",cost={{"i",103,60}},limited=true},{how="quest",quest=77,place="Ironforge",event="Feast of Winter Veil"}},
},
learnAt = {
  [9002]=55,
},
stations = {
  [9002]="Fermenter",
},
cooldowns = {
  [9002]=3600,
},
found = {
  [103]=30,
},
-- Zone 1433, 3000 x 2000 yards: Herb Patches (2 Herb A) at its four corners, one up at each;
-- half a Rare Bloom (Herb A and half an Oil O) up in its middle, at skill 200; two Copper
-- Veins up at the top middle (3 Mystery M); a cast's catch of one Mystery M; and skins: four
-- creatures at skill 100 give Cloth C, two at 300 give Potion P.
gathering = {
nodes = {
  ["Herb Patch"]={kind="herb",skill=1,loot={{100,2}}},
  ["Rare Bloom"]={kind="herb",skill=200,loot={{100,1},{103,0.5}}},
  ["Copper Vein"]={kind="ore",skill=1,loot={{105,3}}},
},
places = {
  [1433]={size={1200,800},herb={["Herb Patch"]="100,100,100;900,100,100;900,900,100;100,900,100",["Rare Bloom"]="500,500,50"},ore={["Copper Vein"]="500,100,200"},fish={skill=1,loot={{105,1}}},skin={{100,4,{{108,1}}},{300,2,{{102,1}}}},
    levels={20,30},icon=12345,overlays={{300,200,300,200,{91,92}}},
    walk="ffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffc001fffffffffc001fffffffffc001fffffffffc001fffffffffc001fffffffffc001fffffffffc001fffffffffc001fffffffffc001fffffffffc001fffffffffc001fffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffcffffffffffffc"},
},
},
}
