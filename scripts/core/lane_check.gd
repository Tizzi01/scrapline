class_name LaneCheck
extends RefCounted
## Layout rule helper (tests and tools/dev/map_ascii.gd): on a grid of free / blocked spots for the.
## Player's centre, a free spot is "wide" when some k x k block of free spots contains it.
## With a 0.25 m grid and k = 9 the block spans 2 m of centre positions, so the lane between prop.
## Surfaces is at least 2 m and 2 x 0.38 m (player radius) = 2.76 m, about the 3 m rule.


## Indices of free spots that no all-free k x k block covers.
static func narrow(free: PackedByteArray, nx: int, nz: int, k: int) -> PackedInt32Array:
	# Summed-area table of free spots.
	var sat := PackedInt32Array()
	sat.resize((nx + 1) * (nz + 1))
	for j in nz:
		var row := 0
		for i in nx:
			row += free[j * nx + i]
			sat[(j + 1) * (nx + 1) + i + 1] = sat[j * (nx + 1) + i + 1] + row
	# Mark every block that is fully free (2D difference array).
	var diff := PackedInt32Array()
	diff.resize((nx + 1) * (nz + 1))
	for j in nz - k + 1:
		for i in nx - k + 1:
			var s := sat[(j + k) * (nx + 1) + i + k] - sat[j * (nx + 1) + i + k] - sat[(j + k) * (nx + 1) + i] + sat[j * (nx + 1) + i]
			if s == k * k:
				diff[j * (nx + 1) + i] += 1
				diff[j * (nx + 1) + i + k] -= 1
				diff[(j + k) * (nx + 1) + i] -= 1
				diff[(j + k) * (nx + 1) + i + k] += 1
	var out := PackedInt32Array()
	var acc := PackedInt32Array()
	acc.resize((nx + 1) * (nz + 1))
	for j in nz:
		for i in nx:
			var v := diff[j * (nx + 1) + i]
			if i > 0:
				v += acc[j * (nx + 1) + i - 1]
			if j > 0:
				v += acc[(j - 1) * (nx + 1) + i]
			if i > 0 and j > 0:
				v -= acc[(j - 1) * (nx + 1) + i - 1]
			acc[j * (nx + 1) + i] = v
			if free[j * nx + i] == 1 and v <= 0:
				out.append(j * nx + i)
	return out
