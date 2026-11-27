# Character conversion

`models/characters/agent_soldier.glb` (the shared body for every agent and bot) was made from the
supplied Character Creator FBX with `char_export.gd.txt`, run in a scratch Godot project that holds the
original FBX at `res://src/soldier/soldier.fbx` and our old `agent_duelist.glb` at `res://src/agent/`.

It: removes hidden face parts (teeth, tongue, tear lines), simplifies the meshes to ~10k triangles,
shrinks textures and makes the clothes greyscale (so each agent's colours tint them), renames
materials for `AgentVisuals` (Primary = shirt, Secondary = trousers, Hat, Visor = glasses, Skin),
scales it so the eyes sit at the shared head-hitbox height, and retargets our idle / walk / run /
crouch / death animations onto its skeleton (with hands aligned and fingers curled into a grip).

Team armbands and role headgear (visor band, hood + mask, goggles, helmet) are added in-game by
`scripts/agents/agent_visuals.gd`.
