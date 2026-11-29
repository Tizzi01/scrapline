# Scrapline 3D junkyard props, modelled in Blender with Python (background mode, never a window).
#
#   blender -b --factory-startup --python tools/blender/build_props.py -- <out_dir> [only_file ...]
#
# Every prop is built with bmesh in GODOT coordinates (metres, +Y up, front = -Z) and written as a
# GLB (glTF is +Y up like Godot, so no axis change). One GLB per prop family, one node per variant
# or part. Colours are NOT baked: every corner carries
#   TEXCOORD_0 = (slot, rust mask)      slot = palette index (see SLOTS), rust mask 0..1
#   TEXCOORD_1 = (shade / 2, edge light) shade = painted value (crevices darker, dabs), edge light 0..1
# Godot (scripts/core/prop_art.gd) turns that into vertex colours from the theme, so the theme
# colours, the rust amount and the tint keep working, and every prop stays one shared material.
import bmesh, json, math, os, random, struct, sys
from mathutils import Matrix, Vector, noise

SLOTS = ["MAIN", "MAIN_DARK", "RUST", "RUST_DARK", "RUST_LIGHT", "STEEL", "STEEL_DARK", "RUBBER",
         "GLASS", "WOOD", "WOOD_DARK", "OIL", "CONCRETE", "PAINT2", "DIRT", "SHEEN"]
S = {n: i for i, n in enumerate(SLOTS)}
RUSTS = {S["MAIN"], S["MAIN_DARK"], S["STEEL"], S["STEEL_DARK"], S["PAINT2"], S["RUST_LIGHT"], S["RUST"]}
# the theme sun (high, slightly from the top left: elevation 64, azimuth -35): edge light goes on bevels that face it
SUN = Vector((-0.25, 0.9, -0.36)).normalized()


def rot(x=0.0, y=0.0, z=0.0):
    return (Matrix.Rotation(math.radians(y), 4, "Y") @ Matrix.Rotation(math.radians(x), 4, "X")
            @ Matrix.Rotation(math.radians(z), 4, "Z"))


def at(p, x=0.0, y=0.0, z=0.0, s=None):
    m = Matrix.Translation(Vector(p)) @ rot(x, y, z)
    if s is not None:
        m = m @ Matrix.Diagonal(Vector((s[0], s[1], s[2], 1.0)))
    return m


class B:
    """Collects closed low-poly parts into one bmesh with per-face slot / shade / rust factors."""

    def __init__(self, seed):
        self.master = bmesh.new()
        self.bm = self.master
        self.ml = self._layers(self.master)
        self._use(self.ml)
        self.rng = random.Random(seed)
        self.seed = seed

    @staticmethod
    def _layers(bm):
        L = bm.faces.layers
        return (L.int.new("slot"), L.float.new("shade"), L.float.new("rustk"), L.int.new("edge"))

    def _use(self, ls):
        self.l_slot, self.l_shade, self.l_rust, self.l_edge = ls

    # ---- part bookkeeping: every part is built in its own bmesh, then merged into the master
    def _begin(self):
        self.bm = bmesh.new()
        self.tl = self._layers(self.bm)
        self._use(self.tl)

    def _new(self):
        return list(self.bm.verts), list(self.bm.faces)

    def _commit(self):
        t, m = self.bm, self.master
        vmap = {}
        for v in t.verts:
            vmap[v] = m.verts.new(v.co)
        for f in t.faces:
            g = m.faces.new([vmap[v] for v in f.verts])
            for a, b in zip(self.tl, self.ml):
                g[b] = f[a]
        t.free()
        self.bm = m
        self._use(self.ml)

    def _finish(self, slot, shade, rustk, mat, dent, bevel, keep_slots=False):
        vs, fs = self._new()
        if bevel > 0.0:
            sharp = [e for e in {e for v in vs for e in v.link_edges}
                     if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > math.radians(35)]
            if sharp:
                r = bmesh.ops.bevel(self.bm, geom=sharp, offset=bevel, offset_type="OFFSET", segments=1,
                                    profile=0.5, affect="EDGES", clamp_overlap=True)
                for f in r["faces"]:
                    f[self.l_edge] = 1
                    if keep_slots:
                        # a bevel face takes the slot of a neighbour
                        for e in f.edges:
                            for g in e.link_faces:
                                if g is not f and not g[self.l_edge]:
                                    f[self.l_slot] = g[self.l_slot]
                vs, fs = self._new()
        if dent > 0.0:
            o = Vector((self.rng.uniform(0, 50), self.rng.uniform(0, 50), self.rng.uniform(0, 50)))
            for v in vs:
                v.co += noise.noise_vector(v.co * 2.3 + o) * dent
        if mat is not None:
            bmesh.ops.transform(self.bm, matrix=mat, verts=vs)
        sh = shade if shade is not None else self.rng.uniform(0.9, 1.07)
        for f in fs:
            if not keep_slots:
                f[self.l_slot] = slot
            f[self.l_shade] = sh * (f[self.l_shade] if f[self.l_shade] > 0.0 else 1.0)
            f[self.l_rust] = rustk
        n0, f0 = len(self.master.verts), len(self.master.faces)
        self._commit()
        self.master.verts.ensure_lookup_table()
        self.master.faces.ensure_lookup_table()
        return ([self.master.verts[i] for i in range(n0, len(self.master.verts))],
                [self.master.faces[i] for i in range(f0, len(self.master.faces))])

    # ---- primitives (all closed)
    def box(self, size, mat, slot, bevel=0.0, dent=0.0, shade=None, rustk=1.0, cuts=0):
        self._begin()
        r = bmesh.ops.create_cube(self.bm, size=1.0)
        for v in r["verts"]:
            v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        if cuts:
            vs, _ = self._new()
            es = list({e for v in vs for e in v.link_edges})
            bmesh.ops.subdivide_edges(self.bm, edges=es, cuts=cuts, use_grid_fill=True)
        return self._finish(slot, shade, rustk, mat, dent, bevel)

    def cyl(self, r1, r2, h, segs, mat, slot, bevel=0.0, dent=0.0, shade=None, rustk=1.0):
        """Cylinder / cone along +Y, centred on the origin."""
        self._begin()
        bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2,
                              depth=h, matrix=Matrix.Rotation(math.radians(-90), 4, "X"))
        return self._finish(slot, shade, rustk, mat, dent, bevel)

    def pipe(self, a, b, r, segs, slot, **kw):
        a, b = Vector(a), Vector(b)
        d = b - a
        q = Vector((0, 1, 0)).rotation_difference(d.normalized())
        m = Matrix.Translation((a + b) * 0.5) @ q.to_matrix().to_4x4()
        return self.cyl(r, r, d.length, segs, m, slot, **kw)

    def lathe(self, prof, segs, mat, slot_fn, closed=False, dent=0.0, shade=None, rustk=1.0, radial=None):
        """Revolve (r, y) points around +Y. r == 0 points become poles. closed = profile is a loop."""
        self._begin()
        bm = self.bm
        rings = []
        for k, (r, y) in enumerate(prof):
            if r <= 1e-6:
                rings.append([bm.verts.new((0, y, 0))] * segs)
            else:
                ring = []
                for i in range(segs):
                    a = math.tau * i / segs
                    rr = r * (radial(k, i) if radial else 1.0)
                    ring.append(bm.verts.new((math.cos(a) * rr, y, math.sin(a) * rr)))
                rings.append(ring)
        n = len(prof) if closed else len(prof) - 1
        for k in range(n):
            A, Bn = rings[k], rings[(k + 1) % len(prof)]
            for i in range(segs):
                j = (i + 1) % segs
                q = [A[i], A[j], Bn[j], Bn[i]]
                uq = []
                for v in q:
                    if v not in uq:
                        uq.append(v)
                if len(uq) < 3:
                    continue
                f = bm.faces.new(uq)
                f[self.l_slot] = slot_fn(k, i)
        vs, fs = self._new()
        bmesh.ops.recalc_face_normals(bm, faces=fs)
        return self._finish(0, shade, rustk, mat, dent, 0.0, keep_slots=True)

    def loft(self, rings, slot_fn, cap0, cap1, mat=None, dent=0.0, shade=None, rustk=1.0, bevel=0.0):
        """Closed tube through rings of equal length, capped at both ends."""
        self._begin()
        bm = self.bm
        vs = [[bm.verts.new(p) for p in ring] for ring in rings]
        n = len(rings[0])
        for i in range(len(rings) - 1):
            for j in range(n):
                f = bm.faces.new((vs[i][j], vs[i][(j + 1) % n], vs[i + 1][(j + 1) % n], vs[i + 1][j]))
                f[self.l_slot] = slot_fn(i, j)
        f = bm.faces.new(vs[0])
        f[self.l_slot] = cap0
        f = bm.faces.new(list(reversed(vs[-1])))
        f[self.l_slot] = cap1
        _, fs = self._new()
        bmesh.ops.recalc_face_normals(bm, faces=fs)
        return self._finish(0, shade, rustk, mat, dent, bevel, keep_slots=True)

    def prism(self, outline, y0, y1, slot, mat=None, levels=None, side_slot=None, top=True, bottom=False,
              dent=0.0, shade=None, rustk=1.0):
        """Extrude an x/z outline (counter-clockwise from above) from y0 to y1."""
        ys = levels if levels else [y0, y1]
        rings = [[Vector((p[0], y, p[1])) for p in outline] for y in ys]
        self._begin()
        bm = self.bm
        vs = [[bm.verts.new(p) for p in r] for r in rings]
        n = len(outline)
        for i in range(len(vs) - 1):
            for j in range(n):
                f = bm.faces.new((vs[i][j], vs[i][(j + 1) % n], vs[i + 1][(j + 1) % n], vs[i + 1][j]))
                f[self.l_slot] = side_slot if side_slot is not None else slot
        if top:
            f = bm.faces.new(vs[-1])
            f[self.l_slot] = slot
        if bottom:
            f = bm.faces.new(list(reversed(vs[0])))
            f[self.l_slot] = slot
        _, fs = self._new()
        bmesh.ops.recalc_face_normals(bm, faces=fs)
        if not bottom:
            # open bottom (on the ground): make the walls face out
            c = Vector((sum(p[0] for p in outline) / n, 0, sum(p[1] for p in outline) / n))
            for f in fs:
                m = f.calc_center_median()
                if abs(f.normal.y) < 0.5 and f.normal.dot(Vector((m.x - c.x, 0, m.z - c.z))) < 0:
                    f.normal_flip()
            for f in fs:
                if f.normal.y < -0.5 and f.calc_center_median().y > y0 + 0.01:
                    f.normal_flip()
        return self._finish(0, shade, rustk, mat, dent, 0.0, keep_slots=True)

    def sheet(self, cols, rows, mat, slot, thick=0.015, shade=None, rustk=1.0):
        """A closed thin sheet from a grid of FRONT points cols x rows (list of lists of Vector),
        back side offset by -Z thick."""
        self._begin()
        bm = self.bm
        F = [[bm.verts.new(cols[i][j]) for j in range(rows)] for i in range(len(cols))]
        K = [[bm.verts.new(cols[i][j] - Vector((0, 0, thick))) for j in range(rows)] for i in range(len(cols))]
        nc = len(cols)
        for i in range(nc - 1):
            for j in range(rows - 1):
                bm.faces.new((F[i][j], F[i + 1][j], F[i + 1][j + 1], F[i][j + 1]))
                bm.faces.new((K[i][j + 1], K[i + 1][j + 1], K[i + 1][j], K[i][j]))
        for i in range(nc - 1):
            bm.faces.new((F[i][0], K[i][0], K[i + 1][0], F[i + 1][0]))
            bm.faces.new((F[i + 1][rows - 1], K[i + 1][rows - 1], K[i][rows - 1], F[i][rows - 1]))
        for j in range(rows - 1):
            bm.faces.new((F[0][j + 1], K[0][j + 1], K[0][j], F[0][j]))
            bm.faces.new((F[nc - 1][j], K[nc - 1][j], K[nc - 1][j + 1], F[nc - 1][j + 1]))
        _, fs = self._new()
        bmesh.ops.recalc_face_normals(bm, faces=fs)
        return self._finish(slot, shade, rustk, mat, 0.0, 0.0)

    def blob(self, center, radii, y, slot, shade=1.0, rot0=0.0, sx=1.0):
        """Flat irregular disc facing up (decals). radii: one radius per spoke."""
        self._begin()
        bm = self.bm
        c = bm.verts.new((center[0], y, center[1]))
        n = len(radii)
        ring = []
        for i, r in enumerate(radii):
            a = rot0 + math.tau * i / n
            ring.append(bm.verts.new((center[0] + math.cos(a) * r * sx, y, center[1] + math.sin(a) * r)))
        for i in range(n):
            f = bm.faces.new((c, ring[(i + 1) % n], ring[i]))
            f.normal_update()
            if f.normal.y < 0:
                f.normal_flip()
        return self._finish(slot, shade, 0.0, None, 0.0, 0.0)

    def flat_quad(self, pts, slot, shade=1.0):
        self._begin()
        f = self.bm.faces.new([self.bm.verts.new(p) for p in pts])
        f.normal_update()
        if f.normal.y < 0:
            f.normal_flip()
        return self._finish(slot, shade, 0.0, None, 0.0, 0.0)

    def tf(self, verts, mat):
        bmesh.ops.transform(self.bm, matrix=mat, verts=verts)

    # ---- painting and export data
    def bake(self, rust_low=0.35, streaks=0.0, patch=1.0, edge_wear=0.5, cavity=0.35, flat=False):
        bm = self.bm
        bm.normal_update()
        cav = {}
        for v in bm.verts:
            if not v.link_edges or flat:
                cav[v] = 0.0
                continue
            s = 0.0
            for e in v.link_edges:
                d = e.other_vert(v).co - v.co
                if d.length > 1e-6:
                    s += d.normalized().dot(v.normal)
            cav[v] = s / len(v.link_edges)
        ymin = min((v.co.y for v in bm.verts), default=0.0)
        ymax = max((v.co.y for v in bm.verts), default=1.0)
        hgt = max(0.3, ymax - ymin)
        o = Vector((self.seed * 1.7 % 40, self.seed * 3.1 % 40, self.seed * 0.7 % 40))
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        tris = []
        for f in bm.faces:
            slot = f[self.l_slot]
            n = f.normal.copy()
            corners = []
            for lp in f.loops:
                v = lp.vert
                c = cav[v]
                p = v.co
                sh = f[self.l_shade] if f[self.l_shade] > 0.0 else 1.0
                sh *= 1.0 - cavity * max(0.0, c) * 1.6
                sh *= 1.0 + 0.08 * max(0.0, n.dot(SUN)) * (1.0 if f[self.l_edge] else 0.0)
                hl = 0.0
                if f[self.l_edge]:
                    hl = max(0.0, n.dot(SUN)) * 0.85 + max(0.0, n.y) * 0.2
                elif c < -0.15 and n.y > 0.3:
                    hl = min(1.0, -c) * 0.35
                rm = 0.0
                if slot in RUSTS and f[self.l_rust] > 0.0:
                    pn = noise.noise(p * 1.9 + o) * 0.5 + 0.5
                    pn2 = noise.noise(p * 5.3 + o * 2.0) * 0.5 + 0.5
                    rm = patch * max(0.0, pn * 1.25 - 0.45) + 0.25 * pn2
                    rm += rust_low * max(0.0, 1.0 - (p.y - ymin) / (hgt * 0.45))
                    rm += edge_wear * max(0.0, -c) * 1.2
                    if streaks > 0.0 and abs(n.y) < 0.6:
                        st = noise.noise(Vector((p.x * 7.0, p.y * 0.55, p.z * 7.0)) + o) * 0.5 + 0.5
                        rm += streaks * max(0.0, st - 0.45) * 2.0 * (0.4 + 0.6 * (p.y - ymin) / hgt)
                    rm = min(1.0, max(0.0, rm * f[self.l_rust]))
                corners.append((p.copy(), slot, rm, max(0.0, min(2.0, sh)), min(1.0, hl)))
            tris.append((n, corners))
        return tris


# ------------------------------------------------------------------ GLB writer
def write_glb(path, objects):
    """objects: list of (name, tris) from B.bake(). Non-indexed triangles, flat normals."""
    binb = bytearray()
    views, accs, meshes, nodes = [], [], [], []

    def add(vals, comp, typ, mm=False):
        data = struct.pack("<%df" % len(vals), *vals)
        off = len(binb)
        binb.extend(data)
        while len(binb) % 4:
            binb.append(0)
        views.append({"buffer": 0, "byteOffset": off, "byteLength": len(data)})
        a = {"bufferView": len(views) - 1, "componentType": 5126, "count": len(vals) // comp, "type": typ}
        if mm:
            a["min"] = [min(vals[i::comp]) for i in range(comp)]
            a["max"] = [max(vals[i::comp]) for i in range(comp)]
        accs.append(a)
        return len(accs) - 1

    for name, tris in objects:
        P, N, U0, U1 = [], [], [], []
        for n, corners in tris:
            for (p, slot, rm, sh, hl) in corners:
                P += [p.x, p.y, p.z]
                N += [n.x, n.y, n.z]
                U0 += [(slot + 0.5) / 16.0, rm]
                U1 += [sh * 0.5, hl]
        prim = {"attributes": {"POSITION": add(P, 3, "VEC3", True), "NORMAL": add(N, 3, "VEC3"),
                               "TEXCOORD_0": add(U0, 2, "VEC2"), "TEXCOORD_1": add(U1, 2, "VEC2")}, "mode": 4}
        meshes.append({"name": name, "primitives": [prim]})
        nodes.append({"name": name, "mesh": len(meshes) - 1})
    gl = {"asset": {"version": "2.0", "generator": "scrapline3d tools/blender/build_props.py"},
          "scene": 0, "scenes": [{"nodes": list(range(len(nodes)))}], "nodes": nodes, "meshes": meshes,
          "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": len(binb)}]}
    js = json.dumps(gl, separators=(",", ":")).encode()
    while len(js) % 4:
        js += b" "
    total = 12 + 8 + len(js) + 8 + len(binb)
    with open(path, "wb") as fh:
        fh.write(struct.pack("<III", 0x46546C67, 2, total))
        fh.write(struct.pack("<II", len(js), 0x4E4F534A))
        fh.write(js)
        fh.write(struct.pack("<II", len(binb), 0x004E4942))
        fh.write(binb)


# ------------------------------------------------------------------ props
def tyre_profile():
    return [(0.50, 0.07), (0.57, 0.0), (0.88, 0.0), (1.0, 0.1), (1.0, 0.44), (0.88, 0.54), (0.57, 0.54), (0.50, 0.47)]


def tyre(b, mat, worn=False, segs=16):
    rng = b.rng
    tread = lambda k, i: (0.955 if (i % 2 and k in (3, 4)) else 1.0) * ((1.0 if not worn else (1.0 + 0.04 * math.cos(i * math.tau / segs * 2))))

    def sl(k, i):
        return S["RUBBER"]
    vs, fs = b.lathe(tyre_profile(), segs, mat, sl, closed=True, radial=tread, shade=rng.uniform(0.92, 1.05), rustk=0.0)
    for f in fs:
        # sidewalls a touch lighter, worn tyres get pale scuffs
        if abs(f.normal.y) > 0.7:
            f[b.l_shade] *= 1.08 if not worn else rng.choice([1.0, 1.15, 1.25])
    return vs


def build_tyres():
    out = []
    b = B(11)
    tyre(b, Matrix.Identity(4))
    out.append(("tyre", b.bake(cavity=0.2)))
    b = B(12)
    tyre(b, at((0, 0, 0), y=17, s=(1.0, 0.94, 0.95)), worn=True)
    out.append(("tyre_worn", b.bake(cavity=0.2)))
    # a slumped stack of four, the top one sliding off
    b = B(13)
    h = 0.54 * 0.97
    offs = [(0.0, 0.0, 0, 0), (0.05, -0.03, 2.5, 1.5), (-0.06, 0.04, -2.0, 3.0), (0.16, 0.02, 4.0, 13.0)]
    for i, (dx, dz, rx, rz) in enumerate(offs):
        tyre(b, at((dx, i * h + (0.05 if i == 3 else 0.0), dz), x=rx, y=b.rng.uniform(0, 360), z=rz), worn=(i % 2 == 1))
    out.append(("tyre_stack", b.bake(cavity=0.2)))
    return out


def drum(b, mat, dents=2):
    prof = [(0.0, 0.0), (0.38, 0.0), (0.42, 0.035), (0.42, 0.30), (0.447, 0.32), (0.42, 0.34), (0.42, 0.66),
            (0.447, 0.68), (0.42, 0.70), (0.42, 0.965), (0.435, 1.0), (0.405, 1.0), (0.385, 0.975), (0.0, 0.975)]

    def sl(k, i):
        if k in (3, 4, 6, 7, 9, 10, 11, 12, 0):
            return S["MAIN_DARK"]
        return S["MAIN"]
    vs, fs = b.lathe(prof, 14, None, sl)
    # dents: push the wall in where something hit it
    for _ in range(dents):
        a = b.rng.uniform(0, math.tau)
        y = b.rng.uniform(0.2, 0.85)
        c = Vector((math.cos(a) * 0.42, y, math.sin(a) * 0.42))
        for v in vs:
            d = (v.co - c).length
            if d < 0.3:
                k = (1.0 - d / 0.3) ** 2 * 0.07
                v.co -= Vector((v.co.x, 0, v.co.z)).normalized() * k
    # lid rim crumpled a little
    for v in vs:
        if v.co.y > 0.95:
            v.co.y -= max(0.0, noise.noise(v.co * 6.0 + Vector((b.seed, 0, 0)))) * 0.03
    # bung and vent caps
    b.cyl(0.055, 0.05, 0.05, 6, at((0.2, 0.99, 0.1)), S["STEEL_DARK"], bevel=0.008)
    b.cyl(0.035, 0.035, 0.035, 6, at((-0.22, 0.985, -0.12)), S["STEEL_DARK"])
    if mat is not None:
        b.tf(b.bm.verts[:], mat)


def build_drums():
    out = []
    b = B(21)
    drum(b, at((0, 0, 0), x=1.2, z=-0.8), dents=2)
    out.append(("drum", b.bake(rust_low=0.45, streaks=0.4)))
    b = B(22)
    drum(b, None, dents=3)
    # tipped over: lid toward -X, lying along X, the side it fell on flattened
    b.tf(b.bm.verts[:], Matrix.Translation((0.5, 0.42, 0)) @ rot(z=90) @ Matrix.Translation((0, 0, 0)))
    for v in b.bm.verts:
        if v.co.y < 0.03:
            v.co.y = 0.03 + (v.co.y - 0.03) * 0.2
    out.append(("drum_tipped", b.bake(rust_low=0.2, streaks=0.2)))
    return out


def crate(b, s, mat, broken=False):
    m = mat
    t = 0.1 * s
    h = s * 0.5
    # core box (the boards between the frame)
    b.box((s * 0.93, s * 0.9, s * 0.93), m @ at((0, s * 0.45, 0)), S["MAIN"], bevel=0.0, dent=0.004)
    # top boards with gaps (what the steep camera sees most)
    n = 3
    w = (s * 0.86) / n
    for i in range(n):
        if broken and i == 1:
            b.box((s * 0.55, 0.035 * s, w * 0.9), m @ at((-s * 0.18, s * 0.915, -s * 0.43 + w * (i + 0.5)), y=4, z=-4),
                  S["MAIN"], bevel=0.008, shade=b.rng.uniform(0.95, 1.12))
            continue
        b.box((s * 0.9, 0.035 * s, w * 0.9), m @ at((0, s * 0.915, -s * 0.43 + w * (i + 0.5)), y=b.rng.uniform(-1.5, 1.5)),
              S["MAIN"], bevel=0.008, shade=b.rng.uniform(0.92, 1.12))
    # frame: corner posts, top and bottom beams
    for sx in (-1, 1):
        for sz in (-1, 1):
            b.box((t, s, t), m @ at((sx * (h - t * 0.5), h, sz * (h - t * 0.5))), S["MAIN_DARK"], bevel=0.012 * s)
    for yy in (t * 0.5, s - t * 0.5):
        bv = 0.012 * s if yy > h else 0.0
        for sz in (-1, 1):
            b.box((s, t, t), m @ at((0, yy, sz * (h - t * 0.5))), S["MAIN_DARK"], bevel=bv)
        for sx in (-1, 1):
            b.box((t, t, s - 2 * t), m @ at((sx * (h - t * 0.5), yy, 0)), S["MAIN_DARK"], bevel=bv)
    # diagonal braces on two sides
    L = math.sqrt(2) * (s - 2 * t)
    b.box((L * 0.98, t * 0.75, t * 0.4), m @ at((0, h, h - t * 0.1), z=45), S["MAIN_DARK"])
    b.box((t * 0.4, t * 0.75, L * 0.98), m @ at((-(h - t * 0.1), h, 0), x=-45), S["MAIN_DARK"])
    b.box((t * 0.4, t * 0.75, L * 0.98), m @ at(((h - t * 0.1), h, 0), x=45), S["MAIN_DARK"])


def build_crates():
    out = []
    b = B(31)
    crate(b, 1.0, Matrix.Identity(4))
    out.append(("crate", b.bake(rust_low=0.0, patch=0.0, edge_wear=0.0, cavity=0.3)))
    b = B(32)
    crate(b, 1.0, Matrix.Identity(4))
    crate(b, 0.86, at((0.05, 1.0, -0.04), y=14), broken=True)
    out.append(("crate_stack", b.bake(rust_low=0.0, patch=0.0, edge_wear=0.0, cavity=0.3)))
    return out


def bale(b, seed_slots):
    layers = 5
    lh = 1.0 / layers
    order = seed_slots
    for j in range(layers):
        sl = order[j % len(order)]
        sz = (1.0 + b.rng.uniform(-0.05, 0.04), lh * 1.04, 1.0 + b.rng.uniform(-0.05, 0.04))
        b.box(sz, at((b.rng.uniform(-0.04, 0.04), lh * (j + 0.5), b.rng.uniform(-0.04, 0.04)), y=b.rng.uniform(-4, 4)),
              sl, dent=0.045, cuts=1, shade=b.rng.uniform(0.85, 1.1))
    # bits sticking out: a bumper, a wheel rim, a pipe, a folded panel lip
    b.box((0.75, 0.07, 0.09), at((0.25, 0.33, 0.52), y=-12, z=6), S["STEEL"], bevel=0.015, dent=0.01)
    b.cyl(0.2, 0.2, 0.06, 8, at((-0.52, 0.62, 0.15), z=90, y=8), S["STEEL_DARK"], bevel=0.01)
    b.pipe((0.3, 0.9, -0.3), (0.62, 1.02, -0.55), 0.035, 6, S["RUST"])
    b.box((0.5, 0.03, 0.22), at((-0.2, 1.02, -0.3), x=10, z=-8, y=20), S["PAINT2"], dent=0.02)


def build_bales():
    out = []
    b = B(41)
    bale(b, [S["MAIN"], S["RUST"], S["PAINT2"], S["MAIN_DARK"], S["RUST_LIGHT"]])
    out.append(("bale", b.bake(rust_low=0.2, patch=0.6, edge_wear=0.6)))
    b = B(42)
    bale(b, [S["PAINT2"], S["MAIN"], S["RUST_DARK"], S["MAIN"], S["RUST"]])
    out.append(("bale_b", b.bake(rust_low=0.2, patch=0.6, edge_wear=0.6)))
    return out


# ---- cars
SEDAN = [  # z, ybot, ymid, ybelt, ytop, hw_bot, hw_belt, hw_top, crown, span kind to the next section
    (-2.15, 0.28, 0.45, 0.62, 0.68, 0.90, 0.88, 0.80, 0.00, "body"),
    (-2.02, 0.20, 0.45, 0.70, 0.76, 1.00, 0.98, 0.90, 0.02, "body"),
    (-1.25, 0.20, 0.45, 0.74, 0.82, 1.00, 0.99, 0.92, 0.04, "body"),
    (-0.70, 0.20, 0.46, 0.78, 0.86, 1.00, 0.99, 0.92, 0.04, "wind"),
    (-0.05, 0.20, 0.46, 0.82, 1.17, 1.00, 0.99, 0.74, 0.05, "roof"),
    (0.45, 0.20, 0.46, 0.82, 1.14, 1.00, 0.99, 0.74, 0.05, "roof"),
    (0.90, 0.20, 0.46, 0.82, 1.15, 1.00, 0.99, 0.74, 0.05, "rear"),
    (1.45, 0.20, 0.46, 0.80, 0.90, 1.00, 0.99, 0.90, 0.03, "body"),
    (2.00, 0.22, 0.46, 0.76, 0.84, 0.98, 0.96, 0.88, 0.02, "body"),
    (2.15, 0.30, 0.46, 0.64, 0.70, 0.90, 0.88, 0.82, 0.00, "body"),
]
PICKUP = [
    (-2.22, 0.30, 0.45, 0.64, 0.72, 0.92, 0.90, 0.84, 0.00, "body"),
    (-2.08, 0.22, 0.45, 0.76, 0.84, 1.00, 0.98, 0.92, 0.02, "body"),
    (-1.05, 0.22, 0.46, 0.82, 0.92, 1.00, 0.99, 0.94, 0.03, "body"),
    (-0.55, 0.22, 0.46, 0.86, 0.96, 1.00, 0.99, 0.94, 0.03, "wind"),
    (0.02, 0.22, 0.46, 0.88, 1.40, 1.00, 0.99, 0.80, 0.04, "roof"),
    (0.72, 0.22, 0.46, 0.88, 1.38, 1.00, 0.99, 0.80, 0.04, "rear"),
    (0.80, 0.22, 0.46, 0.60, 0.62, 1.00, 0.99, 0.97, 0.00, "bed"),
    (2.12, 0.22, 0.46, 0.58, 0.60, 1.00, 0.99, 0.97, 0.00, "body"),
    (2.24, 0.30, 0.46, 0.58, 0.62, 0.92, 0.90, 0.86, 0.00, "body"),
]


def car_rings(secs, crush_left=0.0, roof_drop=0.0):
    rings = []
    for (z, yb, ym, ybe, yt, hb, hbe, ht, cr, kind) in secs:
        yt2 = yt - (roof_drop if yt > 1.0 else 0.0)
        ring = [(-hb, yb), (-hb - 0.03, ym), (-hbe, ybe), (-ht, yt2 - crush_left * (1 if yt > 1.0 else 0)),
                (-ht * 0.35, yt2 + cr - crush_left * 0.5 * (1 if yt > 1.0 else 0)), (ht * 0.35, yt2 + cr),
                (ht, yt2), (hbe, ybe), (hb + 0.03, ym), (hb, yb)]
        rings.append([Vector((x, y, z)) for (x, y) in ring])
    return rings


def car_body(b, secs, crush=0.07, crush_left=0.0, roof_drop=0.0):
    kinds = [s[9] for s in secs]

    def sl(i, j):
        k = kinds[i]
        if j == 9:
            return S["STEEL_DARK"]
        if k == "wind" and j in (3, 4, 5):
            return S["GLASS"]
        if k == "rear" and j in (3, 4, 5):
            return S["GLASS"]
        if k == "roof" and j in (2, 6):
            return S["GLASS"]
        if k == "bed" and j in (3, 4, 5):
            return S["RUST_DARK"]
        return S["MAIN"]
    rings = car_rings(secs, crush_left, roof_drop)
    vs, fs = b.loft(rings, sl, S["MAIN"], S["MAIN"], dent=crush, rustk=1.0)
    # a big dent in one door and a sag in the roof
    side = b.rng.choice([-1, 1])
    dz = b.rng.uniform(-0.6, 0.7)
    for v in vs:
        d = Vector((v.co.x - side * 1.0, (v.co.y - 0.5) * 1.4, v.co.z - dz)).length
        if d < 0.7:
            v.co.x -= side * (1.0 - d / 0.7) ** 2 * 0.16
        if v.co.y > 1.0:
            v.co.y -= max(0.0, 0.08 - abs(v.co.z - 0.4) * 0.08)
    return vs


def car_wheels_gone(b, wheelbase=1.3, track=0.86, flat_tyre=True):
    for i, (sx, sz) in enumerate([(-1, -1), (1, -1), (-1, 1), (1, 1)]):
        p = (sx * track, 0.2, sz * wheelbase)
        if flat_tyre and i == 0:
            # one flat tyre still on, squashed
            tyre(b, at((sx * (track + 0.02), 0.32, sz * wheelbase), z=90, s=(0.34, 0.34, 0.34)) @ Matrix.Translation((0, -0.27, 0)), worn=True, segs=10)
            b.cyl(0.2, 0.2, 0.2, 8, at((sx * (track - 0.02), 0.32, sz * wheelbase), z=90), S["STEEL"], bevel=0.02)
        else:
            b.cyl(0.17, 0.15, 0.16, 8, at((sx * (track - 0.05), 0.2, sz * wheelbase), z=90), S["STEEL_DARK"], bevel=0.015)


def car_common(b, front_z, back_z, bumper_w=1.9):
    # underbody filler so the car sits on the ground, bumpers (rear one hanging), lights
    b.box((1.76, 0.22, abs(back_z - front_z) - 0.3), at((0, 0.11, (front_z + back_z) * 0.5)), S["STEEL_DARK"], rustk=0.6)
    b.box((bumper_w, 0.16, 0.14), at((0, 0.36, front_z - 0.03), y=b.rng.uniform(-3, 3)), S["STEEL"], bevel=0.03, dent=0.02)
    b.box((bumper_w, 0.16, 0.14), at((0.12, 0.3, back_z + 0.05), y=-6, z=9), S["STEEL"], bevel=0.03, dent=0.02)
    for sx in (-1, 1):
        b.box((0.3, 0.1, 0.06), at((sx * 0.62, 0.58, front_z + 0.07)), S["GLASS"], bevel=0.01, shade=1.3 if sx < 0 else 0.7)
        b.box((0.22, 0.1, 0.05), at((sx * 0.66, 0.56, back_z - 0.06)), S["RUST_DARK"], bevel=0.01)


def build_cars():
    out = []
    # A: crushed sedan, trunk lid popped up
    b = B(51)
    car_body(b, SEDAN, crush=0.06, crush_left=0.12)
    car_common(b, -2.15, 2.15)
    car_wheels_gone(b)
    b.box((1.72, 0.05, 0.6), at((0.05, 0.98, 1.72), x=-16, y=4), S["MAIN"], bevel=0.015, dent=0.02)
    b.box((0.12, 0.08, 0.1), at((-1.05, 0.85, -0.6), z=-30), S["MAIN_DARK"])  # dangling mirror
    out.append(("car_a", b.bake(rust_low=0.5, edge_wear=0.7)))
    # B: pickup with a tyre in the bed and the tailgate hanging open
    b = B(52)
    car_body(b, PICKUP, crush=0.05, roof_drop=0.06)
    car_common(b, -2.22, 2.24)
    car_wheels_gone(b, wheelbase=1.4, flat_tyre=False)
    for sx in (-1, 1):
        b.box((0.08, 0.34, 1.36), at((sx * 0.95, 0.76, 1.46)), S["MAIN"], bevel=0.02, dent=0.015)
    b.box((1.84, 0.34, 0.07), at((0, 0.42, 2.36), x=62), S["MAIN"], bevel=0.02, dent=0.02)
    tyre(b, at((0.25, 0.62, 1.5), x=8, s=(0.36, 0.36, 0.36)), worn=True, segs=12)
    b.box((0.6, 0.05, 0.4), at((-0.45, 0.64, 1.1), y=20, z=3), S["PAINT2"], dent=0.02)
    out.append(("car_b", b.bake(rust_low=0.5, edge_wear=0.7)))
    # flipped: sedan on its roof, the chassis on top with axles, exhaust and its four wheels up
    b = B(53)
    car_body(b, SEDAN, crush=0.07, roof_drop=0.22)
    car_common(b, -2.15, 2.15)
    for sz in (-1.3, 1.3):
        b.pipe((-0.86, 0.12, sz), (0.86, 0.12, sz), 0.05, 6, S["RUST_DARK"])
        for sx in (-1, 1):
            tyre(b, at((sx * 0.9, 0.12, sz), z=90, s=(0.34, 0.34, 0.34)) @ Matrix.Translation((0, -0.27, 0)), worn=(sx > 0), segs=10)
            b.cyl(0.19, 0.19, 0.2, 7, at((sx * 0.9, 0.12, sz), z=90), S["STEEL"])
    b.pipe((0.0, 0.08, -1.3), (0.0, 0.08, 1.3), 0.045, 6, S["STEEL_DARK"])
    b.pipe((0.45, 0.06, -1.6), (0.45, 0.06, 2.1), 0.035, 6, S["RUST"])
    b.box((0.32, 0.16, 0.6), at((0.45, 0.05, 0.9)), S["RUST"], bevel=0.03)
    b.box((0.9, 0.2, 0.5), at((-0.3, 0.05, 0.55)), S["STEEL_DARK"], bevel=0.03)
    b.tf(b.bm.verts[:], Matrix.Translation((0, 1.0 + 0.0, 0)) @ rot(z=180))
    ymin = min(v.co.y for v in b.bm.verts)
    # sit the roof on the ground (whatever is under y = 0.02 is squashed flat)
    for v in b.bm.verts:
        v.co.y -= ymin
    out.append(("car_flipped", b.bake(rust_low=0.25, edge_wear=0.7)))
    return out


# ---- scrap heaps
def mound(b, rx, h, rz, off=(0, 0), seed_slots=None):
    b._begin()
    bmesh.ops.create_uvsphere(b.bm, u_segments=10, v_segments=6, radius=1.0)
    vs, fs = b._new()
    o = Vector((b.seed, 0.5 * b.seed, 0))
    for v in vs:
        p = v.co.copy()
        p += noise.noise_vector(p * 1.6 + o) * 0.18
        v.co = Vector((p.x * rx + off[0], max(0.0, p.z) * h, p.y * rz + off[1]))
    flat = [f for f in fs if all(v.co.y < 0.001 for v in f.verts)]
    bmesh.ops.delete(b.bm, geom=flat, context="FACES")
    vs, fs = b._new()
    c = Vector((off[0], -0.3 * h, off[1]))
    slots = seed_slots or [S["RUST_DARK"], S["RUST"], S["RUST"], S["RUST_LIGHT"], S["STEEL_DARK"], S["STEEL"],
                           S["DIRT"], S["MAIN_DARK"], S["PAINT2"]]
    for f in fs:
        f.normal_update()
        if f.normal.dot(f.calc_center_median() - c) < 0:
            f.normal_flip()
        f[b.l_slot] = b.rng.choice(slots)
        f[b.l_shade] = b.rng.uniform(0.88, 1.1)
        f[b.l_rust] = 0.6
    b._commit()


def mh(x, z, rx, h, rz):
    k = 1.0 - (x / rx) ** 2 - (z / rz) ** 2
    return h * math.sqrt(max(0.0, k))


def rim(b, mat, r=0.32):
    prof = [(0.06, 0.0), (r * 0.62, 0.0), (r, 0.02), (r * 1.05, 0.05), (r * 1.05, 0.13), (r, 0.16), (r * 0.62, 0.11), (0.06, 0.11)]
    b.lathe(prof, 10, mat, lambda k, i: S["STEEL"], closed=True, rustk=1.2)


def bent_panel(b, mat, w, d, ang, slot):
    b.box((w, 0.035, d), mat @ at((0, 0, d * 0.5)), slot, dent=0.03)
    b.box((w, 0.035, d * 0.7), mat @ at((0, 0, 0)) @ rot(x=-ang) @ at((0, 0, -d * 0.35)), slot, dent=0.03)


def build_heaps():
    out = []
    RX, H, RZ = 1.45, 0.95, 1.35
    # A: tall, pipes bristling, a wheel rim and an I-beam
    b = B(61)
    mound(b, RX, H, RZ)
    mound(b, 0.8, 0.6, 0.7, off=(0.6, -0.5))
    for (x, z, a, l, r, sl) in [(-0.3, 0.2, (40, 10, 30), 1.4, 0.07, "RUST"), (0.4, -0.1, (-35, 60, 20), 1.2, 0.06, "STEEL"),
                                (0.1, 0.5, (20, -40, -50), 1.0, 0.09, "RUST_LIGHT")]:
        y = mh(x, z, RX, H, RZ) * 0.8
        b.cyl(r, r, l, 6, at((x, y, z), x=a[0], y=a[1], z=a[2]), S[sl], bevel=0.01)
    rim(b, at((-0.55, mh(-0.55, -0.35, RX, H, RZ) * 0.8, -0.35), x=-35, z=15))
    y = mh(0.5, 0.45, RX, H, RZ) * 0.85
    beam = at((0.5, y, 0.45), y=30, z=-18)
    b.box((1.3, 0.04, 0.22), beam @ at((0, 0.11, 0)), S["RUST"], dent=0.01)
    b.box((1.3, 0.04, 0.22), beam @ at((0, -0.11, 0)), S["RUST"], dent=0.01)
    b.box((1.3, 0.2, 0.035), beam, S["RUST_DARK"], dent=0.01)
    bent_panel(b, at((-0.25, mh(-0.25, -0.7, RX, H, RZ) * 0.85, -0.7), y=-20, x=-25), 0.8, 0.5, 35, S["PAINT2"])
    bent_panel(b, at((0.2, mh(0.2, 0.0, RX, H, RZ) * 0.95, 0.0), y=70, x=10), 0.6, 0.4, 50, S["MAIN"])
    out.append(("heap_a", b.bake(rust_low=0.3, patch=0.8)))
    # B: flat and wide, a car door, a tyre half buried, a lying drum
    b = B(62)
    RX2, H2, RZ2 = 1.5, 0.7, 1.4
    mound(b, RX2, H2, RZ2)
    door = at((-0.2, mh(-0.2, 0.1, RX2, H2, RZ2) * 0.9, 0.1), y=-25, x=-14, z=6)
    b.box((1.0, 0.07, 0.55), door @ at((0, 0, 0.25)), S["PAINT2"], bevel=0.02, dent=0.02)
    for (px, pz, sx, sz) in [(0, -0.22, 0.9, 0.05), (0, 0.22, 0.9, 0.05), (-0.43, 0, 0.05, 0.45), (0.43, 0, 0.05, 0.45)]:
        b.box((sx, 0.06, sz), door @ at((px, 0.0, -0.33 + pz)), S["PAINT2"], dent=0.01)
    tyre(b, at((0.75, 0.1, -0.5), x=55, y=20, s=(0.42, 0.42, 0.42)), worn=True, segs=12)
    b.cyl(0.3, 0.3, 0.8, 10, at((0.6, 0.25, 0.65), z=90, y=-30), S["MAIN"], bevel=0.02, dent=0.03)
    for (x, z, a, l) in [(-0.6, -0.4, (70, 20, 10), 1.3), (0.2, -0.6, (60, -70, 0), 1.0)]:
        b.cyl(0.06, 0.06, l, 6, at((x, mh(x, z, RX2, H2, RZ2) * 0.8, z), x=a[0], y=a[1], z=a[2]), S["STEEL"], bevel=0.01)
    rim(b, at((-0.75, mh(-0.75, 0.5, RX2, H2, RZ2) * 0.7, 0.5), x=-20), r=0.28)
    out.append(("heap_b", b.bake(rust_low=0.3, patch=0.8)))
    # C: tall and pointy, a radiator, panels, a rim on top, pipes
    b = B(63)
    RX3, H3, RZ3 = 1.3, 1.15, 1.3
    mound(b, RX3, H3, RZ3)
    mound(b, 0.7, 0.5, 0.8, off=(-0.6, 0.55))
    rad = at((0.35, mh(0.35, 0.3, RX3, H3, RZ3) * 0.85, 0.3), y=15, x=-40)
    b.box((0.7, 0.5, 0.08), rad, S["STEEL_DARK"], bevel=0.02, dent=0.01)
    for i in range(4):
        b.box((0.62, 0.035, 0.1), rad @ at((0, -0.18 + i * 0.12, 0.03)), S["STEEL"])
    rim(b, at((-0.1, H3 * 0.92, -0.1), x=-12, z=10), r=0.3)
    bent_panel(b, at((-0.5, mh(-0.5, -0.3, RX3, H3, RZ3) * 0.85, -0.3), y=200, x=-30), 0.9, 0.45, 40, S["MAIN"])
    bent_panel(b, at((0.6, mh(0.6, -0.5, RX3, H3, RZ3) * 0.8, -0.5), y=120, x=-20), 0.7, 0.4, 25, S["PAINT2"])
    for (x, z, a, l, sl) in [(0.0, 0.0, (10, 0, 25), 1.5, "RUST"), (-0.2, 0.3, (-25, 40, -15), 1.2, "STEEL"),
                             (0.3, -0.25, (30, 0, -35), 1.1, "RUST_LIGHT")]:
        b.cyl(0.06, 0.06, l, 6, at((x, mh(x, z, RX3, H3, RZ3) * 0.85, z), x=a[0], y=a[1], z=a[2]), S[sl], bevel=0.01)
    out.append(("heap_c", b.bake(rust_low=0.3, patch=0.8)))
    # loose bits that a heap scatters around its foot (prop export `pieces`)
    b = B(64)
    b.cyl(0.06, 0.06, 1.0, 6, at((0, 0.06, 0), z=90), S["RUST"], bevel=0.01)
    out.append(("bit_pipe", b.bake()))
    b = B(65)
    bent_panel(b, at((0, 0.05, 0), x=-4), 0.7, 0.45, 20, S["PAINT2"])
    out.append(("bit_panel", b.bake()))
    b = B(66)
    rim(b, at((0, 0.0, 0)), r=0.3)
    out.append(("bit_rim", b.bake()))
    return out


# ---- container
def corr(x0, x1, period, depth):
    """Trapezoid corrugation points along x: list of (x, offset)."""
    pts = []
    n = max(1, int(round((x1 - x0) / period)))
    p = (x1 - x0) / n
    for i in range(n):
        x = x0 + i * p
        pts += [(x, 0.0), (x + p * 0.18, depth), (x + p * 0.5, depth), (x + p * 0.68, 0.0)]
    pts.append((x1, 0.0))
    return pts


def build_container():
    b = B(71)
    L, W, Hh = 6.0, 2.45, 2.6
    hl, hw = L * 0.5 - 0.07, W * 0.5 - 0.07
    d = 0.045
    ring = []
    for (x, o) in corr(-hl, hl, 0.36, d):            # south side (z = +hw), west to east
        ring.append((x, hw + o))
    for (z, o) in [(hw - 0.02, 0), (-hw + 0.02, 0)]:   # door end (flat, doors added below)
        ring.append((hl, z))
    for (x, o) in corr(-hl, hl, 0.36, d)[::-1]:      # north side, east to west
        ring.append((x, -hw - o))
    for (z, o) in corr(-hw, hw, 0.36, d):            # back end, north to south
        ring.append((-hl - o, z))
    # dedupe consecutive
    clean = []
    for p in ring:
        if not clean or (abs(clean[-1][0] - p[0]) > 1e-4 or abs(clean[-1][1] - p[1]) > 1e-4):
            clean.append(p)
    if abs(clean[0][0] - clean[-1][0]) < 1e-4 and abs(clean[0][1] - clean[-1][1]) < 1e-4:
        clean.pop()
    b.prism(clean, 0.16, 2.47, S["MAIN"], levels=[0.16, 1.25, 2.47], top=False)
    # roof: five big panels (each a touch higher or lower), rust patches where water sat
    xs = [-hl, -hl + 1.1, -hl + 2.3, hl - 2.3, hl - 1.15, hl]
    for i in range(len(xs) - 1):
        y = 2.47 + b.rng.uniform(-0.012, 0.012) - (0.035 if i == 3 else 0.0)
        b.flat_quad([(xs[i], y, -hw), (xs[i + 1], y, -hw), (xs[i + 1], y, hw), (xs[i], y, hw)], S["MAIN"],
                    shade=b.rng.uniform(0.95, 1.06))
    for (cx, cz, r) in [(0.9, -0.3, 0.42), (-1.6, 0.5, 0.26)]:
        b.blob((cx, cz), smooth_radii(b.rng, 12, r, 0.35), 2.485, S["RUST_DARK"], shade=1.05, sx=1.4)
    # frame: rails, corner posts, castings
    for sz in (-1, 1):
        b.box((L, 0.16, 0.14), at((0, 0.08, sz * (W * 0.5 - 0.07))), S["MAIN_DARK"])
        b.box((L, 0.13, 0.13), at((0, 2.535, sz * (W * 0.5 - 0.065))), S["MAIN_DARK"], bevel=0.02, dent=0.01)
    for sx in (-1, 1):
        b.box((0.13, 0.13, W - 0.26), at((sx * (L * 0.5 - 0.065), 2.535, 0)), S["MAIN_DARK"], bevel=0.02)
        b.box((0.14, 0.16, W - 0.26), at((sx * (L * 0.5 - 0.07), 0.08, 0)), S["MAIN_DARK"])
        for sz in (-1, 1):
            b.box((0.14, 2.6, 0.14), at((sx * (L * 0.5 - 0.07), 1.3, sz * (W * 0.5 - 0.07))), S["MAIN_DARK"])
            for yy in (0.09, 2.53):
                b.box((0.19, 0.17, 0.19), at((sx * (L * 0.5 - 0.06), yy, sz * (W * 0.5 - 0.06))), S["STEEL_DARK"])
    # doors on +X: two leaves, one ajar, locking bars and handles
    for k, sz in enumerate((-1, 1)):
        hinge = Vector((L * 0.5 - 0.06, 0, sz * (W * 0.5 - 0.14)))
        ang = 0.0 if k == 0 else -9.0
        m = Matrix.Translation(hinge) @ rot(y=ang * -sz) @ Matrix.Translation(-hinge)
        zc = sz * (W * 0.25 - 0.06)
        b.box((0.05, 2.26, W * 0.5 - 0.16), m @ at((L * 0.5 - 0.04, 1.3, zc)), S["MAIN"], bevel=0.015)
        for t in (-0.3, 0.25):
            b.cyl(0.024, 0.024, 2.3, 6, m @ at((L * 0.5 - 0.0, 1.3, zc + t * (W * 0.5 - 0.2))), S["STEEL_DARK"])
            b.box((0.05, 0.05, 0.16), m @ at((L * 0.5 + 0.02, 1.15, zc + t * (W * 0.5 - 0.2) - 0.06)), S["STEEL_DARK"])
    return [("container", b.bake(rust_low=0.55, streaks=0.9, patch=0.5, edge_wear=0.6))]


# ---- fence panels (origin = bottom left, run along +X, yard side +Z, sheet behind z = 0)
def fence_sheet(b, w, h, slot, z0=-0.085, period=0.3, depth=0.045, rag=0.06, bend=0.0, x0=0.0, y0=0.0):
    pts = corr(x0, x0 + w, period, depth)
    o = b.rng.uniform(0, 40)
    cols = []
    for (x, off) in pts:
        top = y0 + h + noise.noise(Vector((x * 2.1 + o, 0, 0))) * rag
        t = (x - x0) / w
        bz = 0.0
        if bend > 0.0 and t > 0.72:
            k = (t - 0.72) / 0.28
            top -= k * bend * 0.6
            bz = k * bend
        col = [Vector((x, y0, z0 + off)), Vector((x, y0 + (top - y0) * 0.5, z0 + off + bz * 0.15)), Vector((x, top, z0 + off + bz))]
        cols.append(col)
    return b.sheet(cols, 3, None, slot, thick=0.014)


def fence_frame(b, w, h):
    b.cyl(0.05, 0.045, h + 0.22, 7, at((0.0, (h + 0.22) * 0.5, -0.03)), S["STEEL_DARK"], bevel=0.01)
    b.cyl(0.032, 0.032, 0.05, 6, at((0.0, h + 0.245, -0.03)), S["STEEL_DARK"])
    for yy in (0.38, h - 0.32):
        b.box((w, 0.07, 0.045), at((w * 0.5, yy, -0.02), z=b.rng.uniform(-0.6, 0.6)), S["STEEL_DARK"], bevel=0.01)


def build_fences():
    out = []
    W, Hh = 2.2, 2.5
    b = B(81)
    fence_sheet(b, W, Hh, S["MAIN"], bend=0.25)
    fence_frame(b, W, Hh)
    out.append(("fence_a", b.bake(rust_low=0.45, streaks=1.0, patch=0.6)))
    b = B(82)
    fence_sheet(b, W, Hh, S["MAIN"], rag=0.1)
    fence_sheet(b, 1.05, 1.25, S["PAINT2"], z0=-0.035, x0=1.0, y0=0.15, rag=0.03)
    fence_frame(b, W, Hh)
    out.append(("fence_b", b.bake(rust_low=0.45, streaks=1.0, patch=0.6)))
    b = B(83)
    fence_sheet(b, W, Hh * 0.92, S["MAIN"], rag=0.04)
    board = at((0.95, 0.85, -0.02), z=4)
    b.box((0.9, 1.5, 0.04), board, S["WOOD"], bevel=0.01, dent=0.01, rustk=0.0)
    for yy in (-0.45, 0.45):
        b.box((0.95, 0.12, 0.03), board @ at((0, yy, 0.03)), S["WOOD_DARK"], bevel=0.008, rustk=0.0)
    fence_frame(b, W, Hh * 0.92)
    out.append(("fence_c", b.bake(rust_low=0.45, streaks=1.0, patch=0.6)))
    return out


# ---- light pole (parts: base, shaft (unit height, scaled in Godot), head (at the shaft top), glass)
def build_pole():
    out = []
    b = B(91)
    b.box((0.5, 0.3, 0.5), at((0, 0.15, 0), y=3), S["CONCRETE"], bevel=0.04, dent=0.02, rustk=0.0)
    for (x, z) in [(0.16, 0.16), (-0.16, 0.16), (0.16, -0.16), (-0.16, -0.16)]:
        b.cyl(0.025, 0.025, 0.06, 6, at((x, 0.32, z)), S["STEEL_DARK"])
    b.cyl(0.16, 0.16, 0.05, 8, at((0, 0.32, 0)), S["STEEL_DARK"], bevel=0.01)
    out.append(("base", b.bake(rust_low=0.0, cavity=0.3)))
    b = B(92)
    prof = [(0.0, 0.0), (0.1, 0.0), (0.1, 0.012), (0.085, 0.45), (0.095, 0.46), (0.095, 0.48), (0.08, 0.49), (0.07, 1.0), (0.0, 1.0)]
    b.lathe(prof, 8, None, lambda k, i: S["STEEL"] if k not in (3, 4, 5) else S["STEEL_DARK"])
    out.append(("shaft", b.bake(rust_low=0.35, streaks=0.4, cavity=0.0)))
    b = B(93)
    pts = [Vector((0, -0.08, 0)), Vector((0.05, 0.12, 0)), Vector((0.35, 0.24, 0)), Vector((1.0, 0.2, 0)), Vector((1.08, 0.16, 0))]
    for a, c in zip(pts[:-1], pts[1:]):
        b.pipe(a, c, 0.045, 6, S["STEEL"])
        b.cyl(0.05, 0.05, 0.05, 6, Matrix.Translation(c), S["STEEL"])
    b.cyl(0.085, 0.07, 0.12, 8, at((0, 0.02, 0)), S["STEEL_DARK"], bevel=0.01)
    # cobra head lamp housing
    sec = []
    for (x, hw, yb, yt) in [(0.98, 0.07, 0.1, 0.22), (1.12, 0.13, 0.06, 0.24), (1.42, 0.13, 0.06, 0.22), (1.55, 0.08, 0.09, 0.17)]:
        sec.append([Vector((x, yb, -hw)), Vector((x, yb, hw)), Vector((x, yt, hw * 0.8)), Vector((x, yt, -hw * 0.8))])
    b.loft(sec, lambda i, j: S["STEEL_DARK"], S["STEEL_DARK"], S["STEEL_DARK"], bevel=0.0)
    out.append(("head", b.bake(rust_low=0.0, patch=0.4)))
    b = B(94)
    b.box((0.4, 0.025, 0.2), at((1.27, 0.05, 0)), S["SHEEN"], rustk=0.0)
    out.append(("glass", b.bake(rust_low=0.0, patch=0.0, cavity=0.0, edge_wear=0.0)))
    return out


# ---- ground decals (flat, facing up, no collision)
def smooth_radii(rng, n, r, jag=0.3, stretch=1.0):
    rad = []
    for i in range(n):
        a = math.tau * i / n
        rad.append(r * rng.uniform(1 - jag, 1 + jag * 0.6))
    for _ in range(2):
        rad = [(rad[i - 1] + rad[i] * 2 + rad[(i + 1) % n]) * 0.25 for i in range(n)]
    return rad


def build_decals():
    out = []
    for name, seed in (("a", 101), ("b", 102)):
        b = B(seed)
        rad = smooth_radii(b.rng, 22, 1.0, 0.35)
        b.blob((0, 0), [r * 1.2 + 0.08 for r in rad], 0.006, S["DIRT"], shade=1.0)
        for _ in range(4):
            a = b.rng.uniform(0, math.tau)
            d = b.rng.uniform(1.2, 1.5)
            b.blob((math.cos(a) * d, math.sin(a) * d), smooth_radii(b.rng, 9, b.rng.uniform(0.08, 0.16), 0.3), 0.006, S["DIRT"], shade=0.95)
        out.append((name + "_halo", b.bake(flat=True, rust_low=0.0, cavity=0.0)))
        b = B(seed + 10)
        b.blob((0, 0), rad, 0.012, S["OIL"])
        b.blob((-0.1, 0.06), [r * 0.6 for r in smooth_radii(b.rng, 16, 1.0, 0.25)], 0.0135, S["SHEEN"])
        hl = [0.17 * (0.5 + 0.5 * math.sin(math.pi * i / 9.0)) for i in range(10)]
        b.blob((0.3, -0.25), hl, 0.0145, S["CONCRETE"], rot0=-0.4, sx=1.6)
        for _ in range(3):
            a = b.rng.uniform(0, math.tau)
            d = b.rng.uniform(1.05, 1.3)
            b.blob((math.cos(a) * d, math.sin(a) * d), smooth_radii(b.rng, 8, b.rng.uniform(0.06, 0.12), 0.3), 0.012, S["OIL"])
        out.append((name + "_oil", b.bake(flat=True, rust_low=0.0, cavity=0.0)))
    # stains: a big soak with splatter, and a long drip trail
    b = B(111)
    b.blob((0, 0), smooth_radii(b.rng, 20, 1.0, 0.4), 0.004, S["DIRT"], shade=1.0)
    b.blob((0.2, -0.1), smooth_radii(b.rng, 14, 0.55, 0.35), 0.005, S["DIRT"], shade=0.86)
    for _ in range(7):
        a = b.rng.uniform(0, math.tau)
        d = b.rng.uniform(1.1, 1.7)
        b.blob((math.cos(a) * d, math.sin(a) * d), smooth_radii(b.rng, 7, b.rng.uniform(0.05, 0.14), 0.3), 0.004, S["DIRT"])
    out.append(("stain_a", b.bake(flat=True, rust_low=0.0, cavity=0.0)))
    b = B(112)
    rad = []
    n = 24
    for i in range(n):
        a = math.tau * i / n
        r = 0.42 + 0.16 * math.cos(a * 3.0 + 0.7) * 0.5 + b.rng.uniform(-0.06, 0.06)
        rad.append(r * (1.0 + 0.55 * max(0.0, math.cos(a))))
    for _ in range(2):
        rad = [(rad[i - 1] + rad[i] * 2 + rad[(i + 1) % n]) * 0.25 for i in range(n)]
    b.blob((0, 0), rad, 0.004, S["DIRT"], shade=1.0, sx=2.6)
    b.blob((0.35, 0.05), [r * 0.45 for r in smooth_radii(b.rng, 12, 1.0, 0.3)], 0.005, S["DIRT"], shade=0.88, sx=2.0)
    for k in range(3):
        b.blob((1.75 + k * 0.32, 0.1 * k), smooth_radii(b.rng, 7, 0.1 - k * 0.02, 0.2), 0.004, S["DIRT"])
    out.append(("stain_b", b.bake(flat=True, rust_low=0.0, cavity=0.0)))
    # tyre tracks: two continuous ribbons, 4 m along Z, gauge 1.6, tapering ends, one gap
    b = B(113)
    for gx in (-0.8, 0.8):
        zs = [-2.0 + 0.4 * i for i in range(11)]
        gap = b.rng.randint(3, 6)
        o = b.rng.uniform(0, 10)
        for i in range(len(zs) - 1):
            if i == gap:
                continue
            z0, z1 = zs[i], zs[i + 1]
            def edge(z):
                t = (z + 2.0) / 4.0
                taper = min(1.0, t * 4.0, (1.0 - t) * 4.0)
                w = (0.1 + 0.025 * noise.noise(Vector((z * 1.3 + o, gx, 0)))) * (0.35 + 0.65 * taper)
                return gx + 0.08 * math.sin(z * 0.7), w
            c0, w0 = edge(z0)
            c1, w1 = edge(z1)
            b.flat_quad([(c0 - w0, 0.004, z0), (c0 + w0, 0.004, z0), (c1 + w1, 0.004, z1), (c1 - w1, 0.004, z1)], S["DIRT"], shade=1.0)
    out.append(("tracks", b.bake(flat=True, rust_low=0.0, cavity=0.0)))
    return out


FILES = {
    "tyre": build_tyres, "oil_drum": build_drums, "crate": build_crates, "bale": build_bales,
    "car_shell": build_cars, "scrap_heap": build_heaps, "container": build_container,
    "fence_panel": build_fences, "light_pole": build_pole, "ground_decals": build_decals,
}


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = argv[0] if argv else os.path.join(os.path.dirname(__file__), "..", "..", "art", "props")
    only = set(argv[1:])
    os.makedirs(out_dir, exist_ok=True)
    tj = os.path.join(os.path.dirname(os.path.abspath(__file__)), "tris.json")
    report = json.load(open(tj)) if os.path.exists(tj) else {}
    for fname, fn in FILES.items():
        if only and fname not in only:
            continue
        objs = fn()
        write_glb(os.path.join(out_dir, fname + ".glb"), objs)
        report[fname] = {n: len(t) for n, t in objs}
        print("BUILT %s %s" % (fname, report[fname]))
    with open(tj, "w") as fh:
        json.dump(report, fh, indent=1)
    print("DONE")


main()
