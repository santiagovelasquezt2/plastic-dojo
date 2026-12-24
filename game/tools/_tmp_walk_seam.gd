extends SceneTree
const Motion = preload("res://scripts/physics/motion_keypose_v2.gd")
func _initialize():
	for t0 in [12.0, 24.0]:
		var a = Motion.walk(t0 - 0.001).targets()
		var b = Motion.walk(t0).targets()
		var d := []
		for i in a.size(): d.append(snappedf(b[i]-a[i], .1))
		print("walk seam ", t0, " ", d)
	for t in range(0, 26):
		var tg = Motion.walk(t).targets()
		var r := []
		for i in [5,6,9,10,3,4,7,8]: r.append(snappedf(tg[i], 1))
		print(t, " ", r)
	var rs = Motion.RUN
	for t0 in [20.0]:
		var a = Motion.sample(rs, Motion.loop_tick(rs, t0 - 0.001)).targets()
		var b = Motion.sample(rs, Motion.loop_tick(rs, t0)).targets()
		var d := []
		for i in a.size(): d.append(snappedf(b[i]-a[i], .1))
		print("run seam ", d)
	quit()
