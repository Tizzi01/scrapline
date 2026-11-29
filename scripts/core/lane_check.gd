class_name LaneCheck
extends RefCounted
# Layout rule helper for tests and map_ascii: finds lanes that are too narrow.
# A free spot is "wide" when some all-free k x k block contains it.


# Indices of free spots that no all-free k x k block covers.
static func narrow(free: PackedByteArray, nx: int, nz: int, k: int) -> PackedInt32Array:
	# Summed-area table of free spots.
	var sat := PackedInt32Array()
	sat.resize((nx + 1) * (nz + 1))
	for j in nz:
		var row := 0
		for i in nx:
			row += free[j * nx + i]
			sat[(j + 1) * (nx + 1) + i + 1] = sat[j * (nx + 1) + i + 1] + row

	# Mark every fully free block (2D difference array).
	var diff := PackedInt32Array()
	diff.resize((nx + 1) * (nz + 1))
	for j in nz - k + 1:
		for i in nx - k + 1:
			var s := (sat[(j + k) * (nx + 1) + i + k] - sat[j * (nx + 1) + i + k]
					- sat[(j + k) * (nx + 1) + i] + sat[j * (nx + 1) + i])
			if s == k * k:
				diff[j * (nx + 1) + i] += 1
				diff[j * (nx + 1) + i + k] -= 1
				diff[(j + k) * (nx + 1) + i] -= 1
				diff[(j + k) * (nx + 1) + i + k] += 1

	# Prefix-sum the marks back, free spots with no cover are narrow.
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
