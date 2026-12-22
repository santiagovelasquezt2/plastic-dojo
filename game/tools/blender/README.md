# Plastic Dojo model build

Run these commands from this folder. The Blender build needs no external assets.
It overwrites the 19 GLBs and three preview PNGs. It also renders the two title fighters to `assets/ui/title_duel.png`.

```sh
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python-exit-code 1 --python build.py
```

Append `-- fighters`, `-- props` or `-- arena` to regenerate one group.
Append `-- title` to rebuild only the transparent title artwork from the fighter GLBs.
Use `-- previews` to render all three views from the saved GLBs.
Add `lineup`, `weapons` or `courtyard` after `previews` for a single view.

The builder checks closed solids and outward winding before export.
It then checks the exported triangles, normals and embedded PNG.
Run the Godot check in an empty project to bypass the game import cache.

```sh
check_dir="$(mktemp -d "$PWD/.check.XXXXXX")"
printf 'config_version=5\n' > "$check_dir/project.godot"
godot --headless --path "$check_dir" --log-file "$check_dir/check.log" --script "$PWD/verify.gd" -- "$(cd ../.. && pwd)"
```

## Integration

Use identity transforms at the segment centers. The hats share the head origin.
The head and boots face +X. The bone and shaft axes run along Y.
The palm is at the negative Y end of the forearm. The shuriken lies in XY.

Override the `PlayerColor` surfaces on the torso, upper arm and upper leg.
Keep the printed head material. The shader also accepts the face map through
`albedo_texture` with white `albedo_color`. Use individual shader materials per
player to isolate Chi and hit effects.

Place the courtyard at the world origin. Keep the scene's existing colliders,
lights and camera. The GLB only supplies meshes. The Cycles preview uses a
fixed focus distance. For live focus blur, the camera needs its own
`CameraAttributesPractical` with distances adjusted for camera zoom.
