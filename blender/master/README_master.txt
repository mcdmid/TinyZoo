TINY ZOO ANIMAL MASTER FILE

Every launch animal is in here, one collection per zone (see the Outliner, top right).
Each animal is a small cube marker (an "Empty") named with the animal's game id, for example GardenFrog.
Its blocks are separate objects underneath it: GardenFrog_Eye_1, GardenFrog_Blush_2, GardenFrog_Body_1 ...
Don't rename the animal markers: the name is how the game finds the model.

Finding an animal
  - In the Outliner, open a Zone_ collection, click the animal, then View > Frame Selected.
  - Or type its name in the Outliner's search box.

Editing blocks
  - Click any block in the 3D view (an eye, an ear, a leg) and press G to move it, S to scale, R to rotate.
    Type a number after G / S / R for exact amounts, and X / Y / Z to lock to one direction.
  - To move the whole animal, click its marker in the Outliner (moving it doesn't change the game model).
  - Shift+D duplicates a block. X deletes it.
  - A new block must be parented to the animal: select the new block, then Ctrl+click the animal marker
    in the Outliner, move the mouse into the 3D view and press Ctrl+P > Object.
  - The animal's face points to the front: View > Viewpoint > Front.
  - Recolour faces: select a block, switch to Vertex Paint mode, turn on face selection masking (the cube icon
    at the top), select faces, pick a colour, then Paint > Set Vertex Colors (Shift+K).

Exporting (Claude can do this for you)
  - Save this file (Ctrl+S).
  - Scripting tab > Open > TinyZoo\blender\master\export_master.py > Run Script.
  - Each animal's blocks are joined back into one model. It rewrites art\export\animals\Animals_*.fbx,
    AnimalPalette.png, Animals_setup.lua and the sizes in src\shared\AnimalCatalog.luau.
