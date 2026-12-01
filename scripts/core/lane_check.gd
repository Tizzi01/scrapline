class_name LaneCheck
extends RefCounted
# finds lanes too narrow for a k x k block


static func narrow(free: PackedByteArray, nx: int, nz: int, k: int) -> PackedInt32Array:
	# summed area table
	var sat := PackedInt32Array()
	sat.resize((nx + 1) * (nz + 1))
	for j in nz:
		var row := 0
		for i in nx:
			row += free[j * nx + i]
			sat[(j + 1) * (nx + 1) + i + 1] = sat[j * (nx + 1) + i + 1] + row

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
