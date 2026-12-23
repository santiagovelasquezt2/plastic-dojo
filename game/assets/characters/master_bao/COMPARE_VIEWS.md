# Master Bao selector capture

The [standing reference](../../../../research/spec/frames/characters/fighter_wraps.jpg) is the right panel of G 40.75. Use the front camera in the showcase. The selector card and lights belong to that scene only. The separate [face](../../../../research/spec/frames/characters/tang_face.jpg), [turn](../../../../research/spec/frames/characters/tang_turn.jpg), [profile](../../../../research/spec/frames/characters/tang_side.jpg) and [rear](../../../../research/spec/frames/characters/tang_back.jpg) views show the raised-arm trailer pose and different lighting.

The [generator](../../../tools/blender/build_master_bao.py) writes a self-contained GLB and two procedural paint maps here. Keep the import sidecar so Godot uses embedded textures and preserves the hand-tuned topology. The [character scene](../../../scenes/characters/master_bao.tscn) loads this version. Build from the worktree root with Blender 4.3, NumPy, Pillow and Godot 4.8.

```bash
set -e
blender --background --threads 2 --python-exit-code 1 --python game/tools/blender/build_master_bao.py
d=/workspace/plastic-dojo-rebuild/compare/master_bao/v5
mkdir -p "$d"
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 LP_NUM_THREADS=2
./play.sh --headless --import > "$d/import.log" 2>&1
grep -Ei 'error|warning' "$d/import.log" | head
for hz in 60 120; do
 ./play.sh --headless --fixed-fps "$hz" --script res://tests/master_bao_test.gd > "$d/test-$hz.log" 2>&1 || { cat "$d/test-$hz.log"; exit 1; }
 cat "$d/test-$hz.log"
done
xvfb-run -a ./play.sh --rendering-driver opengl3 --audio-driver Dummy --fixed-fps 60 --script res://tools/render_shot.gd -- --scene res://scenes/characters/master_bao_showcase.tscn --out "$d/front.png" --frames 5 --width 1600 --height 900
ffmpeg -loglevel error -y -i "$d/front.png" -vf "crop=640:900:480:0,scale=320:450:flags=lanczos" -frames:v 1 "$d/front-crop.png"
ffmpeg -loglevel error -y -i research/spec/frames/characters/fighter_wraps.jpg -vf crop=320:450:320:0 -frames:v 1 "$d/selector.png"
python3 game/tools/make_compare.py --ref "$d/selector.png" --ours "$d/front-crop.png" --out "$d/master_bao_front_v5.png" --title "Master Bao Front v5 · Compatibility" --panel-width 960
```

The front image uses twice the native sampling rate. The center crop maps to the same 320 × 450 pixels as the reference. Check the crown, beard tip, belt, knees and toes against y = 83, 189, 223, 315 and 417. The visible brow line, central nose, two ears and frontal belt identify this view. Pitch and lens are estimates from the projected proportions. No camera metadata is available.

See the [review log](../../../../research/review/fighter_faces_v5.md) for the iteration history.
