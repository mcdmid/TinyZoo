TINY ZOO ANIMAL MASTER FILE

Every launch animal is in here, one collection per zone (see the Outliner, top right).
The object name is the animal's id in the game (for example DaisyMole), so don't rename animals.

Finding an animal
  - In the Outliner, open a Zone_ collection and click the animal, then press Numpad . (or View > Frame Selected).
  - Or type its name in the Outliner's search box.
  - Press Numpad / to look at just that animal; press it again to see everything.

Editing
  - Tab switches between Object Mode and Edit Mode.
  - Move / scale / rotate the whole animal freely: its place in this file is ignored on export.
  - The front of every animal faces -Y (towards you in Front view, Numpad 1).
  - Keep animals made of square blocks to match the style. Extra cubes can be joined in with Ctrl+J.
  - Recolour faces: switch to Vertex Paint mode, turn on face selection masking (the cube icon at the top),
    select faces, pick a colour, then Paint > Set Vertex Colors (Shift+K).
  - New geometry must stay inside the same object (one mesh per animal).

Exporting (Claude can do this for you)
  - Save this file (Ctrl+S).
  - Scripting tab > Open > TinyZoo\blender\master\export_master.py > Run Script.
  - It rewrites art\export\animals\Animals_*.fbx, AnimalPalette.png, Animals_setup.lua and the sizes in
    src\shared\AnimalCatalog.luau. Then import the changed zones into Studio as before.
