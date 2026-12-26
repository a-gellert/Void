"""
Void Clash 3D — Blender model generator.

Builds the complete low-poly model set with the game's palette-UV convention and
exports self-contained glTF 2.0 files into assets/models/.

Usage (headless):
    "D:/Programs/Blender/blender.exe" --background --factory-startup \
        --python tools/blender/gen_models.py

Coordinate convention:
    * Game forward is -Z, up is +Y (glTF, as loaded by Defold).
    * Blender is Z-up and glTF export converts (x, y, z) -> (x, z, -y),
      so models are authored with the nose along +Y and up along +Z.
    * Hull faces use palette cells (0..3, row 0) so the 24 skin packs recolor
      the whole hull via skin_offset. Mechanical parts use rows 8/9/10 and
      emissive parts use row 14.
"""

import bpy
import bmesh
import base64
import json
import math
import os
import struct
from mathutils import Euler, Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_DIR = os.path.join(ROOT, "assets", "models")
PREVIEW_DIR = os.environ.get("VOID_PREVIEW_DIR", os.path.join(ROOT, "docs", "model_previews"))
SEED = 20261113
_rng_state = SEED


def rnd():
    global _rng_state
    _rng_state = (_rng_state * 16807) % 2147483647
    return _rng_state / 2147483647


# ---------------------------------------------------------------------------
# Palette (kept in sync with tools/gen_assets.js)
# ---------------------------------------------------------------------------
SKINS = [
    ("#247BFF", "#F2F7FF", "#17225A", "#1DF2FF"),
    ("#C9243F", "#FFD9E0", "#2A1420", "#FF2A4B"),
    ("#00BFA5", "#E7FFF9", "#0F2E33", "#64FFDA"),
    ("#FFB81C", "#FFF6D9", "#3A2A0E", "#FFF099"),
    ("#8E24AA", "#F3E5F5", "#1F1429", "#EA80FC"),
    ("#2ECC71", "#D7FFE4", "#123524", "#69F0AE"),
    ("#ECEFF1", "#FFFFFF", "#26324A", "#26C6DA"),
    ("#3A3F52", "#8A97B0", "#141829", "#FF2A4B"),
    ("#F45B7A", "#FFE4EA", "#2D1820", "#FF80AB"),
    ("#D81B60", "#FCE4EC", "#24111B", "#00E5FF"),
    ("#D4A373", "#FAEDCD", "#2B2218", "#FFB703"),
    ("#1E3A8A", "#93C5FD", "#0F172A", "#38BDF8"),
    ("#7CB342", "#F0F4C3", "#1C2412", "#C6FF00"),
    ("#5E35B1", "#D1C4E9", "#17112B", "#7C4DFF"),
    ("#EC407A", "#F8BBD0", "#29121C", "#FF4081"),
    ("#8D6E63", "#D7CCC8", "#221A17", "#FFAB40"),
    ("#00ACC1", "#E0F7FA", "#10282E", "#18FFFF"),
    ("#BF360C", "#FFCCBC", "#26120B", "#FF6E40"),
    ("#26A69A", "#E0F2F1", "#132927", "#A7FFEB"),
    ("#FB8C00", "#FFE0B2", "#2B1B08", "#FFAB00"),
    ("#3949AB", "#C5CAE9", "#121730", "#536DFE"),
    ("#558B2F", "#DCEDC8", "#1B2413", "#B2FF59"),
    ("#FDD835", "#FFFDE7", "#2B260C", "#FFFF00"),
    ("#BA68C8", "#F3E5F5", "#241529", "#E040FB"),
]

ROW8 = ["#CFE0FF", "#607D9B", "#2C3654", "#FFC107", "#E8F2FF", "#171E33", "#1DF2FF", "#FF2A4B"]
ROW9 = ["#3A4258", "#4C5670", "#2A3044", "#1A1F30", "#66728C", "#8794AC", "#3B3450", "#1DF2FF"]
ROW10 = ["#252A3D", "#3A4054", "#C9243F", "#FF2A4B", "#CFE0FF", "#FFB81C", "#1DF2FF", "#0E1124"]
ROW14 = [
    "#1DF2FF", "#FF3D2E", "#54F5A8", "#FFCC33", "#FF8C1A", "#D65CFF", "#FFFFFF",
    "#247BFF", "#FF2A4B", "#33F5A6", "#FF4FB8", "#FFF099",
]


def _srgb_to_linear(c):
    c = c / 255.0
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def _hex_rgb(h):
    h = h.lstrip("#")
    return (_srgb_to_linear(int(h[0:2], 16)),
            _srgb_to_linear(int(h[2:4], 16)),
            _srgb_to_linear(int(h[4:6], 16)))


def cell_color(col, row):
    if 0 <= row <= 5 and 0 <= col <= 15:
        skin = row * 4 + col // 4
        part = col % 4
        return _hex_rgb(SKINS[skin][part])
    table = {8: ROW8, 9: ROW9, 10: ROW10, 14: ROW14, 15: ROW14}
    if row in table and 0 <= col < len(table[row]):
        return _hex_rgb(table[row][col])
    return (0.12, 0.15, 0.19)


# ---------------------------------------------------------------------------
# Mesh builder
# ---------------------------------------------------------------------------
class Model:
    """Accumulates verts/faces with a palette cell per face."""

    def __init__(self, name):
        self.name = name
        self.verts = []
        self.faces = []
        self.cells = []
        self.face_uvs = []
        self.smooth = False

    def vert(self, p):
        self.verts.append((float(p[0]), float(p[1]), float(p[2])))
        return len(self.verts) - 1

    def face(self, idx, cell, uvs=None):
        if len(idx) < 3:
            return
        self.faces.append(tuple(idx))
        self.cells.append(cell)
        self.face_uvs.append(uvs)

    def quad(self, a, b, c, d, cell):
        self.face([a, b, c, d], cell)

    def _pt(self, p, center, rot):
        v = Vector(p)
        if rot is not None:
            m = Euler(rot, "XYZ").to_matrix()
            v = m @ v
        if center is not None:
            v = v + Vector(center)
        return v

    def add_raw(self, verts, faces, cells, center=None, rot=None):
        base = len(self.verts)
        for p in verts:
            self.vert(self._pt(p, center, rot))
        for f, c in zip(faces, cells):
            self.face([base + i for i in f], c)

    def box(self, center, size, cell, rot=None, cells=None):
        sx, sy, sz = (size[0] * 0.5, size[1] * 0.5, size[2] * 0.5)
        v = [(-sx, -sy, -sz), (sx, -sy, -sz), (sx, sy, -sz), (-sx, sy, -sz),
             (-sx, -sy, sz), (sx, -sy, sz), (sx, sy, sz), (-sx, sy, sz)]
        f = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4),
             (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        cells = cells or {}
        cs = [cells.get(k, cell) for k in ("bottom", "top", "front", "right", "back", "left")]
        self.add_raw(v, f, cs, center, rot)

    def loft(self, sections, cell, cells=None, cap_cells=None, rot=None, center=None):
        """Octagonal loft along +Y. sections: (y, half_w, half_h, z_offset)."""
        cells = cells or {}
        side = cells.get("side", cell)
        top = cells.get("top", side)
        bottom = cells.get("bottom", side)
        ring = []
        for (y, w, h, z) in sections:
            pts = [
                (w, y, z), (w * 0.72, y, z + h * 0.72), (0, y, z + h),
                (-w * 0.72, y, z + h * 0.72), (-w, y, z),
                (-w * 0.72, y, z - h * 0.72), (0, y, z - h),
                (w * 0.72, y, z - h * 0.72),
            ]
            ring.append([self.vert(self._pt(p, center, rot)) for p in pts])
        edge_cells = [side, top, top, side, side, bottom, bottom, side]
        for i in range(len(ring) - 1):
            a, b = ring[i], ring[i + 1]
            for k in range(8):
                n = (k + 1) % 8
                self.quad(a[k], a[n], b[n], b[k], edge_cells[k])
        cap_cells = cap_cells or {}
        front = [ring[0][i] for i in range(7, -1, -1)]
        back = ring[-1]
        self.face(front, cap_cells.get("front", side))
        self.face(back, cap_cells.get("back", side))

    def wing(self, x_in, x_out, yf_in, yb_in, yf_out, yb_out, z, thickness,
             cell, dihedral=0.0, cells=None, mirror=False):
        """Slab wing in the XY plane. Top/bottom + four edge faces."""
        cells = cells or {}
        top = cells.get("top", cell)
        bottom = cells.get("bottom", cell)
        edge = cells.get("edge", cell)
        tip = cells.get("tip", edge)
        t = thickness * 0.5
        zo = z + dihedral
        if mirror:
            x_in, x_out = -x_in, -x_out
        vi = [
            self.vert((x_in, yf_in, z + t)), self.vert((x_in, yb_in, z + t)),
            self.vert((x_out, yb_out, zo + t)), self.vert((x_out, yf_out, zo + t)),
            self.vert((x_in, yf_in, z - t)), self.vert((x_in, yb_in, z - t)),
            self.vert((x_out, yb_out, zo - t)), self.vert((x_out, yf_out, zo - t)),
        ]
        if x_out > x_in:
            self.quad(vi[0], vi[1], vi[2], vi[3], top)
            self.quad(vi[7], vi[6], vi[5], vi[4], bottom)
            self.quad(vi[0], vi[3], vi[7], vi[4], edge)  # leading
            self.quad(vi[1], vi[2], vi[6], vi[5], edge)  # trailing
            self.quad(vi[3], vi[2], vi[6], vi[7], tip)
        else:
            self.quad(vi[3], vi[2], vi[1], vi[0], top)
            self.quad(vi[4], vi[5], vi[6], vi[7], bottom)
            self.quad(vi[4], vi[7], vi[3], vi[0], edge)
            self.quad(vi[5], vi[6], vi[2], vi[1], edge)
            self.quad(vi[7], vi[6], vi[2], vi[3], tip)

    def fin(self, x, y_front, y_back, z_bottom, z_top, thickness, cell, cells=None, mirror=False):
        """Vertical stabiliser slab (thickness along X)."""
        cells = cells or {}
        side = cells.get("side", cell)
        edge = cells.get("edge", cell)
        t = thickness * 0.5
        if mirror:
            x = -x
        v = [
            self.vert((x - t, y_front, z_bottom)), self.vert((x - t, y_back, z_bottom)),
            self.vert((x - t, y_back, z_top)), self.vert((x - t, y_front, z_top)),
            self.vert((x + t, y_front, z_bottom)), self.vert((x + t, y_back, z_bottom)),
            self.vert((x + t, y_back, z_top)), self.vert((x + t, y_front, z_top)),
        ]
        self.quad(v[0], v[1], v[2], v[3], side)
        self.quad(v[7], v[6], v[5], v[4], side)
        self.quad(v[0], v[4], v[5], v[1], edge)
        self.quad(v[1], v[5], v[6], v[2], edge)
        self.quad(v[2], v[6], v[7], v[3], edge)
        self.quad(v[3], v[7], v[4], v[0], edge)

    def panel(self, x_attach, y_front, y_back, z_bottom, z_top, thickness, roll,
              cell, frame_cell, mirror=False):
        """Canted flat panel (TIE-style wing) in the YZ plane, rolled around Y."""
        span = y_front - y_back
        zc = (z_bottom + z_top) * 0.5
        pts = [
            (y_front, zc),
            (y_front - 0.34 * span, z_top),
            (y_back + 0.34 * span, z_top),
            (y_back, zc),
            (y_back + 0.34 * span, z_bottom),
            (y_front - 0.34 * span, z_bottom),
        ]
        t = thickness * 0.5
        verts = []
        for x in (-t, t):
            for (y, z) in pts:
                verts.append((x, y, z))
        faces = [(0, 1, 2, 3, 4, 5), (11, 10, 9, 8, 7, 6)]
        for i in range(6):
            j = (i + 1) % 6
            faces.append((i, j, 6 + j, 6 + i))
        cells = [cell, cell] + [frame_cell] * 6
        side = -1 if mirror else 1
        self.add_raw(verts, faces, cells,
                     center=(side * x_attach, 0.0, 0.0),
                     rot=(0.0, side * roll, 0.0))

    def box_between(self, p1, p2, width, height, cell, cells=None):
        """Rectangular beam between two points (for struts and pylons)."""
        a, b = Vector(p1), Vector(p2)
        d = b - a
        length = d.length
        if length < 1e-5:
            return
        q = Vector((0, 1, 0)).rotation_difference(d.normalized())
        self.box(((a + b) * 0.5), (width, length, height), cell,
                 rot=q.to_euler(), cells=cells)

    def cylinder(self, center, r1, r2, length, seg, cell, axis="Y", rot=None,
                 caps=True, cap_cell=None, cap_cell_back=None):
        """Tapered cylinder. r1 at -axis end, r2 at +axis end."""
        base_rot = {"Y": (0, 0, 0), "Z": (-math.pi / 2, 0, 0), "X": (0, 0, math.pi / 2)}[axis]
        rm = Euler(base_rot, "XYZ").to_matrix()
        if rot is not None:
            rm = Euler(rot, "XYZ").to_matrix() @ rm
        m = rm
        c = Vector(center)
        h = length * 0.5
        rings = []
        for y, r in ((-h, r1), (h, r2)):
            ring = []
            for i in range(seg):
                a = 2 * math.pi * i / seg
                p = Vector((math.cos(a) * r, y, math.sin(a) * r))
                ring.append(self.vert(c + m @ p))
            rings.append(ring)
        for i in range(seg):
            n = (i + 1) % seg
            self.quad(rings[0][i], rings[0][n], rings[1][n], rings[1][i], cell)
        if caps:
            self.face(list(reversed(rings[0])), cap_cell if cap_cell is not None else cell)
            self.face(rings[1], cap_cell_back if cap_cell_back is not None else (cap_cell if cap_cell is not None else cell))

    def sphere(self, center, radius, seg_u, seg_v, cell, noise=0.0, seed=0.0,
               scale=(1, 1, 1), cells=None, jitter=0.0):
        cells = cells or {}
        c = Vector(center)

        def surface(phi, theta):
            r = radius
            if noise:
                n = (0.62 * math.sin(theta * 3 + seed)
                     + 0.28 * math.cos(phi * 4 + seed * 1.7)
                     + 0.22 * math.sin(theta * 5 + phi * 2 + seed * 0.6))
                r *= 1.0 + noise * n
            if jitter:
                r *= 1.0 + jitter * (rnd() - 0.5) * 2.0
            return self.vert(c + Vector((
                math.sin(phi) * math.cos(theta) * r * scale[0],
                math.sin(phi) * math.sin(theta) * r * scale[1],
                math.cos(phi) * r * scale[2])))

        top = surface(0.0, 0.0)
        bottom = surface(math.pi, 0.0)
        grid = []
        for iv in range(1, seg_v):
            phi = math.pi * iv / seg_v
            ring = [surface(phi, 2 * math.pi * iu / seg_u) for iu in range(seg_u)]
            grid.append(ring)
        top_col = cells.get("top", cell)
        side_col = cells.get("side", cell)
        bottom_col = cells.get("bottom", cell)
        for iu in range(seg_u):
            n = (iu + 1) % seg_u
            self.face([top, grid[0][iu], grid[0][n]], top_col)
            self.face([bottom, grid[-1][n], grid[-1][iu]], bottom_col)
        for iv in range(len(grid) - 1):
            col = top_col if iv < len(grid) * 0.32 else (bottom_col if iv > len(grid) * 0.68 else side_col)
            for iu in range(seg_u):
                n = (iu + 1) % seg_u
                a, b, cc, d = grid[iv][iu], grid[iv][n], grid[iv + 1][n], grid[iv + 1][iu]
                self.quad(a, b, cc, d, col)

    def uv_sphere(self, center, radius, seg_u, seg_v, cell,
                  cells_by_row=None, texture=False, scale=(1, 1, 1)):
        """Smooth-shaded UV sphere.

        Palette planets use cell-center UVs with a different cell per latitude
        row; textured planets get a continuous equirectangular UV map with a
        duplicated seam so the texture can wrap cleanly.
        """
        c = Vector(center)
        rows = []
        for iv in range(1, seg_v):
            phi = math.pi * iv / seg_v
            rr = math.sin(phi) * radius
            yy = math.cos(phi) * radius
            row = []
            for iu in range(seg_u + 1):
                theta = 2.0 * math.pi * iu / seg_u
                p = Vector((math.cos(theta) * rr * scale[0],
                            yy * scale[1],
                            math.sin(theta) * rr * scale[2]))
                row.append(self.vert(c + p))
            rows.append(row)
        top = self.vert(c + Vector((0, radius * scale[1], 0)))
        bottom = self.vert(c + Vector((0, -radius * scale[1], 0)))
        self.smooth = True

        def row_cell(iv):
            if not cells_by_row:
                return cell
            idx = int((iv - 1) / max(1, seg_v - 2) * len(cells_by_row))
            return cells_by_row[min(len(cells_by_row) - 1, max(0, idx))]

        for iu in range(seg_u):
            u0, u1 = max(0.001, iu / seg_u), min(0.999, (iu + 1) / seg_u)
            v1 = 1.0 / seg_v
            uvs = [((iu + 0.5) / seg_u, 0.002), (u0, v1), (u1, v1)] if texture else None
            self.face([top, rows[0][iu], rows[0][iu + 1]], row_cell(1), uvs)
        for iv in range(len(rows) - 1):
            for iu in range(seg_u):
                u0, u1 = max(0.001, iu / seg_u), min(0.999, (iu + 1) / seg_u)
                v0, v1 = (iv + 1) / seg_v, (iv + 2) / seg_v
                uvs = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)] if texture else None
                self.face([rows[iv][iu], rows[iv][iu + 1],
                           rows[iv + 1][iu + 1], rows[iv + 1][iu]],
                          row_cell(iv + 1), uvs)
        for iu in range(seg_u):
            u0, u1 = max(0.001, iu / seg_u), min(0.999, (iu + 1) / seg_u)
            v1 = 1.0 - 1.0 / seg_v
            uvs = [((iu + 0.5) / seg_u, 0.998), (u1, v1), (u0, v1)] if texture else None
            self.face([bottom, rows[-1][iu + 1], rows[-1][iu]],
                      row_cell(seg_v - 1), uvs)

    def planet_ring(self, center, inner, outer, seg, cell, rot=None, texture=False):
        """Flat double-sided annulus; UV u = angle, v = inner->outer."""
        c = Vector(center)
        m = Euler(rot, "XYZ").to_matrix() if rot is not None else Matrix.Identity(3)
        vi, vo = [], []
        for iu in range(seg + 1):
            a = 2.0 * math.pi * iu / seg
            d = Vector((math.cos(a), math.sin(a), 0.0))
            vi.append(self.vert(c + m @ (d * inner)))
            vo.append(self.vert(c + m @ (d * outer)))
        for iu in range(seg):
            u0, u1 = max(0.001, iu / seg), min(0.999, (iu + 1) / seg)
            uvs = [(u0, 0.002), (u1, 0.002), (u1, 0.998), (u0, 0.998)] if texture else None
            self.face([vi[iu], vi[iu + 1], vo[iu + 1], vo[iu]], cell, uvs)

    def torus(self, center, major, minor, seg_major, seg_minor, cell, axis="Z",
              noise=0.0, seed=0.0, cells=None):
        cells = cells or {}
        c = Vector(center)
        base_rot = {"Z": (0, 0, 0), "Y": (math.pi / 2, 0, 0), "X": (0, math.pi / 2, 0)}[axis]
        m = Euler(base_rot, "XYZ").to_matrix()
        rings = []
        for i in range(seg_major):
            a = 2 * math.pi * i / seg_major
            ring = []
            for j in range(seg_minor):
                b = 2 * math.pi * j / seg_minor
                mr = major
                tr = minor
                if noise:
                    n = math.sin(a * 3 + seed) * 0.5 + math.sin(a * 7 + b * 2 + seed * 2) * 0.3
                    tr = minor * (1.0 + noise * n)
                    mr = major + minor * noise * 0.25 * math.cos(a * 5 + seed)
                r = mr + tr * math.cos(b)
                p = Vector((r * math.cos(a), r * math.sin(a), tr * math.sin(b)))
                ring.append(self.vert(c + m @ p))
            rings.append(ring)
        for i in range(seg_major):
            ni = (i + 1) % seg_major
            col = cells.get("side", cell)
            for j in range(seg_minor):
                nj = (j + 1) % seg_minor
                self.quad(rings[i][j], rings[ni][j], rings[ni][nj], rings[i][nj], col)

    def annulus(self, center, inner, outer, thickness, seg, cell, rot=None):
        """Flat ring (planet ring / halo) around the Z axis."""
        t = thickness * 0.5
        rings = []
        for r, z in ((inner, -t), (outer, -t), (outer, t), (inner, t)):
            ring = []
            for i in range(seg):
                a = 2 * math.pi * i / seg
                ring.append(self.vert(self._pt((math.cos(a) * r, math.sin(a) * r, z), center, rot)))
            rings.append(ring)
        for i in range(seg):
            n = (i + 1) % seg
            self.quad(rings[3][i], rings[2][i], rings[2][n], rings[3][n], cell)  # top
            self.quad(rings[0][i], rings[1][i], rings[1][n], rings[0][n], cell)  # bottom
            self.quad(rings[1][i], rings[2][i], rings[2][n], rings[1][n], cell)  # outer
            self.quad(rings[0][i], rings[3][i], rings[3][n], rings[0][n], cell)  # inner

    def beam(self, p1, p2, radius, seg, cell, r2=None):
        a, b = Vector(p1), Vector(p2)
        d = b - a
        length = d.length
        if length < 1e-5:
            return
        q = Vector((0, 1, 0)).rotation_difference(d.normalized())
        self.cylinder((a + b) * 0.5, radius, radius if r2 is None else r2,
                      length, seg, cell, rot=q.to_euler())

    def crystal(self, center, radius, height, seg, cell, rot=None):
        c = Vector(center)
        top = self.vert(self._pt((0, 0, height * 0.5), c, rot))
        bot = self.vert(self._pt((0, 0, -height * 0.5), c, rot))
        mid = []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            mid.append(self.vert(self._pt((math.cos(a) * radius, math.sin(a) * radius, 0), c, rot)))
        for i in range(seg):
            n = (i + 1) % seg
            self.face([top, mid[i], mid[n]], cell)
            self.face([bot, mid[n], mid[i]], cell)

    def billboard(self, center, tangent, bitangent, size, cell, inward, size2=None, uv=False,
                  cell_uv=False):
        c = Vector(center)
        t = Vector(tangent).normalized() * size
        b = Vector(bitangent).normalized() * (size if size2 is None else size2)
        n = Vector(inward).normalized()
        # Orient winding so the face points along n.
        p0 = c - t - b
        p1 = c + t - b
        p2 = c + t + b
        p3 = c - t + b
        normal = (p1 - p0).cross(p2 - p0)
        if normal.dot(n) < 0:
            p0, p1, p2, p3 = p0, p3, p2, p1
        uvs = None
        if uv:
            uvs = [(0.01, 0.01), (0.99, 0.01), (0.99, 0.99), (0.01, 0.99)]
        elif cell_uv:
            # Corners of the palette cell: lets the star shader draw a
            # procedural flare inside each cell instead of a flat square.
            u0 = (cell[0] + 0.03) / 16.0
            u1 = (cell[0] + 0.97) / 16.0
            v0 = 1.0 - (cell[1] + 0.97) / 16.0
            v1 = 1.0 - (cell[1] + 0.03) / 16.0
            uvs = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
        a = self.vert(p0); b2 = self.vert(p1); c2 = self.vert(p2); d = self.vert(p3)
        self.face([a, b2, c2, d], cell, uvs)
        # Double-sided: the star dome is viewed from the inside and culling is on.
        # New vertices are required, otherwise mesh.validate() drops the duplicate face.
        a = self.vert(p0); b2 = self.vert(p1); c2 = self.vert(p2); d = self.vert(p3)
        self.face([d, c2, b2, a], cell, uvs)


# ---------------------------------------------------------------------------
# Preview colours (linear corner colours for Workbench)
# ---------------------------------------------------------------------------
def _build_object(model, mats):
    mesh = bpy.data.meshes.new(model.name)
    mesh.from_pydata(model.verts, [], model.faces)
    mesh.validate(verbose=False)
    mesh.update()
    if len(mesh.polygons) != len(model.cells):
        raise RuntimeError("%s: face count mismatch %d != %d" %
                           (model.name, len(mesh.polygons), len(model.cells)))

    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()

    uv = mesh.uv_layers.new(name="UVMap")
    col = mesh.color_attributes.new(name="Col", type="BYTE_COLOR", domain="CORNER")
    face_uvs = model.face_uvs
    if len(face_uvs) != len(model.cells):
        face_uvs = [None] * len(model.cells)
    for poly, cell, fuvs in zip(mesh.polygons, model.cells, face_uvs):
        poly.use_smooth = model.smooth
        cu = ((cell[0] + 0.5) / 16.0, 1.0 - (cell[1] + 0.5) / 16.0)
        rgba = cell_color(cell[0], cell[1]) + (1.0,)
        for k, li in enumerate(poly.loop_indices):
            uv.data[li].uv = fuvs[k] if (fuvs is not None and k < len(fuvs)) else cu
            col.data[li].color = rgba

    mat = bpy.data.materials.get("default")
    if mat is None:
        mat = bpy.data.materials.new("default")
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            bsdf.inputs["Base Color"].default_value = (0.55, 0.6, 0.7, 1.0)
            bsdf.inputs["Roughness"].default_value = 0.55
            bsdf.inputs["Metallic"].default_value = 0.35
        mat.diffuse_color = (0.45, 0.52, 0.65, 1.0)
    mesh.materials.append(mat)

    obj = bpy.data.objects.new(model.name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def export_model(model):
    obj = _build_object(model, None)
    bpy.context.view_layer.objects.active = obj
    for o in bpy.context.view_layer.objects:
        if o.select_get():
            o.select_set(False)
    obj.select_set(True)

    glb_path = os.path.join(OUT_DIR, model.name + ".glb")
    gltf_path = os.path.join(OUT_DIR, model.name + ".gltf")
    bpy.ops.export_scene.gltf(
        filepath=glb_path, export_format="GLB", use_selection=True,
        export_apply=True, export_yup=True, export_materials="EXPORT",
        export_texcoords=True, export_normals=True, export_vertex_color="NONE",
        export_cameras=False, export_lights=False, export_animations=False,
        export_skins=False, export_extras=False, export_tangents=False,
        export_morph=False, export_attributes=False, export_shared_accessors=False,
    )

    with open(glb_path, "rb") as f:
        data = f.read()
    magic, ver, total = struct.unpack_from("<III", data, 0)
    if magic != 0x46546C67:
        raise RuntimeError("not a GLB: " + glb_path)
    off, gltf, binchunk = 12, None, None
    while off < total:
        clen, ctype = struct.unpack_from("<II", data, off)
        payload = data[off + 8: off + 8 + clen]
        if ctype == 0x4E4F534A:
            gltf = json.loads(payload.decode("utf-8").rstrip("\x00 "))
        elif ctype == 0x004E4942:
            binchunk = payload
        off += 8 + clen
    if binchunk is not None:
        gltf["buffers"][0]["uri"] = ("data:application/octet-stream;base64,"
                                     + base64.b64encode(binchunk).decode("ascii"))
        gltf["buffers"][0]["byteLength"] = len(binchunk)
    gltf["asset"]["generator"] = "VoidClash3D-Blender"
    with open(gltf_path, "w", encoding="utf-8") as f:
        json.dump(gltf, f, separators=(",", ":"))
    try:
        os.remove(glb_path)
    except OSError:
        pass

    bpy.data.objects.remove(obj, do_unlink=True)
    tris = sum(max(0, len(f) - 2) for f in model.faces)
    print("MODEL %-22s verts=%4d tris=%4d faces=%4d" %
          (model.name, len(model.verts), tris, len(model.faces)))
    return model.name


# ---------------------------------------------------------------------------
# Reusable parts
# ---------------------------------------------------------------------------
def nozzle(m, x, y, z, r, cell_body, cell_glow, depth=0.55, seg=10, axis="Y"):
    """Engine bell: outer shell plus an emissive plug."""
    m.cylinder((x, y, z), r, r * 1.18, depth, seg, cell_body, axis=axis)
    if axis == "Y":
        m.cylinder((x, y - depth * 0.45, z), r * 0.68, r * 0.42, 0.06, seg,
                   cell_glow, axis=axis)
    elif axis == "Z":
        m.cylinder((x, y, z - depth * 0.45), r * 0.68, r * 0.42, 0.06, seg,
                   cell_glow, axis=axis)


def greeble_row(m, x0, x1, y, z, n, cell_a, cell_b, w=0.32, h=0.18, d=0.22):
    for i in range(n):
        t = i / max(1, n - 1)
        m.box((x0 + (x1 - x0) * t, y, z), (w, d, h), cell_a if i % 2 else cell_b)


def panel_lines(m, x, y, z, sx, sy, sz, cell):
    m.box((x, y, z), (sx, sy, sz), cell)


# ---------------------------------------------------------------------------
# Ships (nose +Y, skin cells 0..3 row 0)
# ---------------------------------------------------------------------------
HULL = (0, 0)       # base
LIGHT = (1, 0)      # highlight
DARK = (2, 0)       # shadow
GLOW = (3, 0)       # accent / engine


def ship_wasp():
    """A-wing style interceptor: arrow hull, big twin engines, wingtip guns."""
    m = Model("ship_wasp")
    m.loft([
        (3.00, 0.045, 0.045, 0.00),
        (2.55, 0.16, 0.12, 0.02),
        (1.75, 0.38, 0.24, 0.06),
        (0.75, 0.52, 0.32, 0.08),
        (-0.35, 0.56, 0.34, 0.04),
        (-1.45, 0.48, 0.30, 0.00),
        (-2.35, 0.38, 0.25, 0.00),
        (-2.85, 0.30, 0.20, 0.00),
    ], HULL, cells={"top": LIGHT, "bottom": DARK},
        cap_cells={"front": GLOW, "back": DARK})
    # Bubble canopy
    m.loft([
        (1.35, 0.22, 0.09, 0.40),
        (0.65, 0.30, 0.16, 0.48),
        (-0.20, 0.20, 0.10, 0.42),
    ], DARK, cells={"top": LIGHT, "side": DARK},
        cap_cells={"front": LIGHT, "back": DARK})
    # Broad A-wing side wedges
    for mir in (False, True):
        m.wing(0.42, 3.20, 0.95, -1.55, -0.10, -2.45, 0.04, 0.18, HULL,
               dihedral=-0.18, mirror=mir,
               cells={"top": LIGHT, "bottom": DARK, "edge": DARK, "tip": GLOW})
        m.wing(0.65, 2.15, 0.45, -1.25, -0.15, -1.95, 0.23, 0.08, DARK,
               dihedral=-0.10, mirror=mir,
               cells={"top": HULL, "bottom": DARK, "tip": GLOW})
        m.fin(0.86, -1.45, -2.80, 0.12, 0.98, 0.10, DARK, mirror=mir,
              cells={"side": HULL, "edge": GLOW})
        # Wing-root laser, aligned with the ships_db muzzle offsets
        m.cylinder((1.40 if not mir else -1.40, 1.10, 0.04), 0.10, 0.075, 1.70, 8, DARK, axis="Y")
        m.cylinder((1.40 if not mir else -1.40, 1.98, 0.04), 0.075, 0.035, 0.20, 8, GLOW, axis="Y")
    # Twin engine nacelles, A-wing style
    for x in (-0.95, 0.95):
        m.loft([
            (0.55, 0.30, 0.28, 0.00),
            (-0.45, 0.38, 0.34, 0.00),
            (-2.25, 0.34, 0.30, 0.00),
            (-2.75, 0.26, 0.24, 0.00),
        ], HULL, cells={"top": LIGHT, "bottom": DARK},
            cap_cells={"front": DARK, "back": DARK})
        nozzle(m, x, -2.95, 0.00, 0.30, DARK, GLOW, depth=0.75)
        m.box((x, -0.6, 0.31), (0.36, 1.5, 0.08), DARK)
    # Spine and vents
    m.box((0, -0.75, 0.43), (0.20, 2.1, 0.09), LIGHT)
    for x in (-0.34, 0.34):
        m.box((x, -1.65, 0.30), (0.10, 0.55, 0.10), GLOW)
    greeble_row(m, -0.28, 0.28, 2.12, 0.06, 3, DARK, LIGHT)
    # Layered armour plating, intake grilles and an asymmetric sensor pod.
    for y in (-2.05, -1.35, -0.65, 0.05, 0.75, 1.45):
        m.box((0, y, 0.315), (0.44, 0.52, 0.055), LIGHT)
        m.box((0, y + 0.26, 0.345), (0.30, 0.08, 0.025), DARK)
    for mir in (False, True):
        x = -0.50 if mir else 0.50
        m.box((x, -1.15, 0.02), (0.12, 1.25, 0.20), DARK)
        for k in range(4):
            m.box((x * 1.16, -1.55 + k * 0.30, 0.02), (0.05, 0.15, 0.17), GLOW)
        m.box((2.05 if not mir else -2.05, -0.65, 0.18), (1.35, 0.10, 0.045), LIGHT)
    m.box((2.55, -1.00, 0.20), (0.42, 0.52, 0.06), DARK)
    m.box((0, -2.15, -0.18), (0.52, 0.95, 0.10), DARK)
    m.beam((0.30, -1.55, 0.40), (0.72, -2.15, 0.92), 0.022, 3, DARK)
    m.sphere((0.72, -2.15, 0.92), 0.06, 5, 3, GLOW)
    return m


def ship_phantom():
    """TIE Interceptor style stealth interceptor: ball pod + canted dagger panels."""
    m = Model("ship_phantom")
    # Central cockpit pod
    m.sphere((0, 0.55, 0), 0.86, 10, 6, HULL, scale=(0.92, 1.18, 0.92),
             cells={"top": LIGHT, "side": HULL, "bottom": DARK})
    m.box((0, 1.30, 0.10), (0.60, 0.16, 0.38), DARK,
          cells={"front": GLOW, "top": LIGHT})
    # Rear engine housing
    m.loft([
        (0.15, 0.62, 0.58, 0.0),
        (-0.85, 0.56, 0.52, 0.0),
        (-1.70, 0.42, 0.40, 0.0),
        (-2.15, 0.30, 0.30, 0.0),
    ], DARK, cells={"top": HULL, "bottom": DARK},
        cap_cells={"front": DARK, "back": DARK})
    # Canted dagger panels (visible from the chase camera)
    for mir in (False, True):
        m.panel(1.92, 2.25, -2.25, -1.45, 1.45, 0.13, 0.95,
                DARK, LIGHT, mirror=mir)
        # Frame ribs
        m.panel(2.12, 1.55, -1.55, -0.95, 0.95, 0.06, 0.95,
                HULL, GLOW, mirror=mir)
        # Pylons from pod to panel
        m.box_between((0.55 if not mir else -0.55, 0.0, 0.0),
                      (1.85 if not mir else -1.85, 0.0, 0.0),
                      0.24, 0.24, DARK)
        # Guns aligned with the 2 muzzle offsets
        m.cylinder((1.40 if not mir else -1.40, 1.05, 0.02), 0.09, 0.06, 1.55, 8, DARK, axis="Y")
        m.cylinder((1.40 if not mir else -1.40, 1.88, 0.02), 0.06, 0.03, 0.18, 8, GLOW, axis="Y")
    for x in (-0.34, 0.34):
        nozzle(m, x, -1.88, 0.0, 0.22, DARK, GLOW, depth=0.45)
    # Tail spine
    m.box((0, -1.45, 0.5), (0.16, 1.35, 0.25), HULL)
    # Cockpit window strips, dorsal armour ribs and rear heat vents.
    for y in (0.92, 1.10, 1.28):
        m.box((0, y, 0.20), (0.40, 0.06, 0.06), GLOW)
    for y in (-0.35, -0.70, -1.05, -1.40):
        m.box((0, y, 0.48), (0.62, 0.10, 0.055), LIGHT)
        m.box((0, y - 0.03, 0.52), (0.34, 0.04, 0.025), DARK)
    for x in (-0.24, 0.24):
        m.box((x, -1.62, 0.28), (0.10, 0.42, 0.10), GLOW)
    # Wing ribs and a small asymmetric sensor fin.
    for mir in (False, True):
        bx = 2.00 if not mir else -2.00
        for k in range(4):
            m.box((bx, 1.55 - k * 0.95, 0.22), (0.18, 0.07, 0.05), LIGHT,
                  rot=(0.0, 0.0, 0.18 * (1 if not mir else -1)))
        m.box((bx * 1.08, -0.35, 0.16), (0.34, 0.62, 0.055), DARK)
    m.beam((-0.35, -0.25, 0.48), (-0.62, -0.85, 1.02), 0.020, 3, DARK)
    m.sphere((-0.62, -0.85, 1.02), 0.055, 5, 3, GLOW)
    return m


def ship_falcon():
    """X-wing style fighter: four S-foils, wingtip cannons, astromech dome."""
    m = Model("ship_falcon")
    m.loft([
        (2.95, 0.06, 0.06, 0.00),
        (2.45, 0.26, 0.20, 0.02),
        (1.65, 0.50, 0.34, 0.06),
        (0.55, 0.72, 0.46, 0.08),
        (-0.55, 0.78, 0.48, 0.04),
        (-1.65, 0.66, 0.40, 0.00),
        (-2.45, 0.52, 0.34, 0.00),
        (-2.85, 0.40, 0.28, 0.00),
    ], HULL, cells={"top": LIGHT, "bottom": DARK},
        cap_cells={"front": GLOW, "back": DARK})
    # Cockpit canopy
    m.loft([
        (1.15, 0.26, 0.10, 0.42),
        (0.50, 0.34, 0.18, 0.52),
        (-0.35, 0.22, 0.11, 0.45),
    ], DARK, cells={"top": LIGHT, "side": DARK},
        cap_cells={"front": LIGHT, "back": DARK})
    # Astromech dome
    m.sphere((0, -0.45, 0.48), 0.30, 8, 4, LIGHT, scale=(1.0, 1.0, 1.0))
    m.box((0, -0.45, 0.52), (0.18, 0.18, 0.08), GLOW)
    # Four S-foils: upper/lower pairs make the classic X from the front
    for mir in (False, True):
        for upper in (True, False):
            z0 = 0.30 if upper else 0.02
            dih = 1.16 if upper else -1.16
            m.wing(0.55, 3.45, 1.00, -1.55, 0.35, -2.15, z0, 0.15, HULL,
                   dihedral=dih, mirror=mir,
                   cells={"top": LIGHT, "bottom": DARK, "edge": DARK, "tip": GLOW})
            # Root fairing
            m.box((0.62 if not mir else -0.62, -0.25, z0), (0.55, 2.4, 0.55), DARK)
            # Wingtip cannon pod
            tx = 3.18 if not mir else -3.18
            tz = z0 + dih * 0.92
            m.box((tx, 0.25, tz), (0.34, 1.5, 0.26), DARK)
            m.cylinder((tx, 1.15, tz), 0.11, 0.075, 1.7, 8, DARK, axis="Y")
            m.cylinder((tx, 2.02, tz), 0.075, 0.035, 0.20, 8, GLOW, axis="Y")
            m.box((tx, -0.55, tz), (0.22, 0.55, 0.18), HULL)
    # Twin engines
    for x in (-0.85, 0.85):
        m.box((x, -2.45, 0.02), (0.62, 0.75, 0.52), DARK)
        nozzle(m, x, -2.95, 0.02, 0.30, DARK, GLOW, depth=0.65)
    # Dorsal spine and hull greebles
    m.box((0, -1.15, 0.50), (0.26, 2.0, 0.10), LIGHT)
    for x in (-0.42, 0.42):
        m.box((x, -1.95, 0.33), (0.12, 0.65, 0.10), GLOW)
    greeble_row(m, -0.35, 0.35, 2.05, 0.05, 3, DARK, LIGHT)
    # Nose armour, S-foil panel lines and engine intake grilles.
    for y in (1.95, 1.55, 1.15):
        m.box((0, y, 0.28), (0.34, 0.28, 0.055), LIGHT)
        m.box((0, y - 0.02, 0.31), (0.20, 0.05, 0.025), DARK)
    for mir in (False, True):
        sx = 1.0 if not mir else -1.0
        for upper in (True, False):
            z0 = 0.30 if upper else 0.02
            dih = 1.16 if upper else -1.16
            for k in range(3):
                m.box((sx * (1.55 + k * 0.62), -0.35 - k * 0.28, z0 + dih * (0.22 + k * 0.18)),
                      (0.10, 1.05, 0.045), DARK, rot=(0.0, 0.0, 0.0))
        # Engine intake louvres.
        for k in range(4):
            m.box((sx * 0.85, -2.28, -0.14 + k * 0.10), (0.46, 0.16, 0.035), GLOW)
    # Proton torpedo bay and astromech panel detailing.
    m.box((0, -0.15, -0.44), (0.70, 1.15, 0.12), DARK)
    m.box((0, 0.25, -0.50), (0.38, 0.40, 0.055), GLOW)
    m.box((0, -0.78, 0.47), (0.20, 0.20, 0.055), DARK)
    m.box((0, -0.78, 0.52), (0.08, 0.08, 0.03), GLOW)
    return m


def ship_raptor():
    """Y-wing style heavy fighter: long armoured body, twin nacelles, cross wing."""
    m = Model("ship_raptor")
    # Long central fuselage
    m.loft([
        (3.35, 0.08, 0.08, 0.00),
        (2.85, 0.28, 0.22, 0.02),
        (2.05, 0.50, 0.36, 0.04),
        (1.05, 0.68, 0.48, 0.06),
        (-0.15, 0.74, 0.52, 0.04),
        (-1.45, 0.62, 0.44, 0.00),
        (-2.55, 0.50, 0.36, 0.00),
        (-3.15, 0.38, 0.28, 0.00),
    ], HULL, cells={"top": LIGHT, "bottom": DARK},
        cap_cells={"front": GLOW, "back": DARK})
    # Cockpit
    m.loft([
        (2.15, 0.28, 0.12, 0.36),
        (1.35, 0.36, 0.20, 0.46),
        (0.55, 0.24, 0.12, 0.41),
    ], DARK, cells={"top": LIGHT}, cap_cells={"front": LIGHT, "back": DARK})
    # Twin engine nacelles on pylons
    for x in (-1.95, 1.95):
        m.box((x, -1.45, -0.02), (0.82, 3.4, 0.72), HULL,
              cells={"top": LIGHT, "bottom": DARK})
        m.cylinder((x, -3.05, -0.02), 0.35, 0.28, 0.85, 8, DARK, axis="Y")
        nozzle(m, x, -3.45, -0.02, 0.34, DARK, GLOW, depth=0.55)
        m.box_between((0.72 if x > 0 else -0.72, -1.0, 0.0),
                      (x - (0.2 if x > 0 else -0.2), -1.0, 0.0),
                      0.30, 0.30, DARK)
    # Broad cross wing
    for mir in (False, True):
        m.wing(0.75, 3.70, 0.65, -1.55, 0.20, -2.15, 0.02, 0.22, HULL,
               dihedral=0.02, mirror=mir,
               cells={"top": LIGHT, "bottom": DARK, "edge": DARK, "tip": GLOW})
        m.wing(0.95, 2.60, 0.35, -1.25, 0.05, -1.65, 0.18, 0.10, DARK,
               dihedral=0.0, mirror=mir,
               cells={"top": HULL, "bottom": DARK, "tip": GLOW})
        # Wingtip guns
        tx = 3.35 if not mir else -3.35
        m.cylinder((tx, 0.55, 0.02), 0.12, 0.08, 2.3, 8, DARK, axis="Y")
        m.cylinder((tx, 1.72, 0.02), 0.08, 0.04, 0.22, 8, GLOW, axis="Y")
        # Missile pods
        m.box((2.65 if not mir else -2.65, -0.85, -0.28),
              (0.55, 1.35, 0.38), DARK)
        for k in (-0.35, 0.35):
            m.cylinder((2.65 if not mir else -2.65 + k * 0.0, 0.0 + k, -0.34),
                       0.055, 0.055, 1.0, 6, GLOW, axis="Y")
        # Tail fin
        m.fin(1.45, -2.45, -3.35, 0.10, 1.05, 0.12, DARK, mirror=mir,
              cells={"side": HULL, "edge": GLOW})
    # Dorsal turret
    m.sphere((0, -0.65, 0.80), 0.36, 8, 4, LIGHT)
    m.box((0, -0.65, 1.0), (0.55, 0.55, 0.28), DARK)
    for x in (-0.17, 0.17):
        m.cylinder((x, 0.05, 0.98), 0.055, 0.04, 0.9, 6, DARK, axis="Y")
        m.cylinder((x, 0.62, 0.98), 0.04, 0.02, 0.12, 6, GLOW, axis="Y")
    # Spine armour
    m.box((0, -1.3, 0.55), (0.34, 2.4, 0.10), LIGHT)
    greeble_row(m, -0.5, 0.5, -2.2, 0.35, 5, DARK, LIGHT)
    # Heavy nose plating, side pods and exposed missile tubes.
    for y in (2.55, 2.15, 1.70):
        m.box((0, y, 0.46), (0.52, 0.30, 0.06), LIGHT)
        m.box((0, y - 0.02, 0.50), (0.26, 0.06, 0.03), DARK)
    for mir in (False, True):
        sx = 1.0 if not mir else -1.0
        m.box((sx * 0.62, 0.55, 0.02), (0.22, 1.4, 0.36), DARK,
              cells={"top": LIGHT, "bottom": DARK})
        for k in range(3):
            m.box((sx * 0.62, 0.95 - k * 0.38, 0.22), (0.12, 0.16, 0.06), GLOW)
        m.box((sx * 2.65, -0.85, -0.28), (0.60, 1.42, 0.40), HULL)
        for k in (-0.36, 0.36):
            m.cylinder((sx * 2.65, k, -0.36), 0.075, 0.075, 1.35, 6, DARK, axis="Y")
            m.cylinder((sx * 2.65, k - 0.72, -0.36), 0.065, 0.04, 0.18, 6, GLOW, axis="Y")
        # Engine cowling rings.
        for k in range(3):
            m.torus((sx * 1.95, -2.95 + k * 0.35, -0.02), 0.36, 0.045, 10, 4, LIGHT, axis="Y")
    # Dorsal turret housing detail.
    m.box((0, -0.65, 0.88), (0.62, 0.62, 0.16), DARK)
    m.box((0, -0.30, 0.94), (0.20, 0.24, 0.08), GLOW)
    return m


def ship_bastion():
    """Star Destroyer style wedge frigate: triangular hull, bridge tower, hangar."""
    m = Model("ship_bastion")
    m.loft([
        (4.35, 0.55, 0.30, 0.00),
        (3.80, 1.20, 0.45, 0.02),
        (2.40, 2.25, 0.65, 0.06),
        (0.60, 3.35, 0.85, 0.08),
        (-1.30, 4.10, 1.00, 0.06),
        (-3.10, 4.35, 1.10, 0.02),
        (-4.35, 4.10, 1.05, 0.00),
    ], HULL, cells={"top": LIGHT, "bottom": DARK},
        cap_cells={"front": DARK, "back": DARK})
    # Raised stern superstructure / bridge tower
    m.box((0, -2.55, 1.30), (2.6, 3.0, 0.9), HULL,
          cells={"top": LIGHT, "bottom": DARK, "front": DARK, "back": DARK})
    m.box((0, -2.2, 1.95), (1.15, 1.7, 0.55), LIGHT,
          cells={"top": LIGHT, "front": DARK, "back": DARK})
    m.box((0, -1.9, 2.30), (0.7, 0.7, 0.22), DARK)
    # Twin shield globes
    for x in (-1.15, 1.15):
        m.sphere((x, -3.05, 2.1), 0.26, 8, 4, GLOW)
        m.cylinder((x, -3.05, 1.75), 0.12, 0.12, 0.5, 6, DARK, axis="Z")
    # Side trenches / armour rails
    for x in (-3.55, 3.55):
        m.box((x, -1.1, 0.12), (0.45, 4.4, 0.35), DARK)
        for i in range(4):
            m.box((x, 1.4 - i * 1.1, 0.55), (0.25, 0.55, 0.16), GLOW)
    # Hangar bay (dark recess with glow)
    m.box((0, -0.75, -0.88), (2.6, 2.6, 0.16), DARK)
    m.box((0, -0.75, -0.94), (1.8, 1.8, 0.08), GLOW)
    # Main railgun
    m.box((0, 3.55, 0.20), (0.55, 1.8, 0.40), DARK)
    m.cylinder((0, 4.40, 0.18), 0.18, 0.12, 1.5, 10, HULL, axis="Y")
    m.cylinder((0, 4.58, 0.18), 0.13, 0.13, 0.12, 10, GLOW, axis="Y")
    # Engine block + nozzles
    m.box((0, -4.30, 0.0), (6.8, 0.9, 1.5), DARK)
    for x in (-2.2, 0.0, 2.2):
        nozzle(m, x, -4.85, 0.0, 0.55 if x == 0 else 0.45, DARK, GLOW, depth=0.65)
    # Turbolaser turrets
    for x in (-1.4, 1.4):
        m.box((x, 1.1, 0.75), (0.8, 0.8, 0.35), DARK)
        m.cylinder((x, 1.55, 0.82), 0.07, 0.05, 0.8, 6, DARK, axis="Y")
        m.cylinder((x, 1.98, 0.82), 0.05, 0.025, 0.12, 6, GLOW, axis="Y")
    greeble_row(m, -2.0, 2.0, -2.0, 1.52, 6, DARK, LIGHT)
    # Dense armoured surface: panel grid, trench lights, bridge windows and
    # railgun accelerator coils make the frigate read as a capital warship.
    for y in (1.85, 1.05, 0.25, -0.55, -1.35):
        for x in (-2.25, -0.75, 0.75, 2.25):
            w = 0.86 if abs(x) < 1.0 else 0.68
            m.box((x, y, 0.56), (w, 0.66, 0.05), LIGHT if x > 0 else HULL)
            m.box((x, y + 0.24, 0.60), (w * 0.62, 0.08, 0.025), DARK)
    for mir in (False, True):
        sx = 1.0 if not mir else -1.0
        for k in range(6):
            m.box((sx * 3.56, 1.55 - k * 0.55, 0.32), (0.16, 0.22, 0.10), GLOW)
        # Bridge windows.
        for k in range(4):
            m.box((sx * 1.10, -1.55 - k * 0.28, 1.62), (0.07, 0.18, 0.08), GLOW)
        # Hangar bay frames.
        m.box((sx * 1.38, -0.75, -0.84), (0.10, 2.35, 0.10), LIGHT)
    # Railgun accelerator rings.
    for k in range(4):
        m.torus((0, 3.82 + k * 0.26, 0.18), 0.22, 0.045, 10, 4, GLOW, axis="Y")
    # Antenna mast and sensor globes.
    m.beam((0, -3.35, 1.45), (0, -3.70, 2.55), 0.035, 4, DARK)
    m.sphere((0, -3.70, 2.55), 0.08, 5, 3, GLOW)
    for x in (-0.75, 0.75):
        m.box((x, 2.55, 0.70), (0.42, 0.55, 0.22), DARK)
        m.sphere((x, 2.72, 0.82), 0.09, 5, 3, GLOW)
    return m


def ship_aegis():
    """Nebulon-B style support frigate: long spine, hammerhead, lateral pods."""
    m = Model("ship_aegis")
    # Main spine
    m.box((0, -1.1, 0.0), (1.0, 5.2, 0.9), HULL,
          cells={"top": LIGHT, "bottom": DARK, "front": DARK, "back": DARK})
    # Forward hammerhead command section
    m.loft([
        (4.55, 0.65, 0.30, 0.04),
        (3.85, 1.65, 0.55, 0.08),
        (3.10, 1.95, 0.62, 0.02),
        (2.45, 1.10, 0.45, 0.00),
    ], HULL, cells={"top": LIGHT, "bottom": DARK},
        cap_cells={"front": DARK, "back": DARK})
    m.box((0, 3.85, 0.56), (1.8, 0.55, 0.28), LIGHT)
    for x in (-0.9, 0.0, 0.9):
        m.box((x, 4.12, 0.60), (0.55, 0.10, 0.22), GLOW)
    # Forward bridge / sensor
    m.box((0, 2.9, 0.55), (1.1, 1.0, 0.45), HULL)
    m.sphere((0, 2.9, 0.78), 0.28, 8, 4, GLOW)
    # Lateral shield pods on pylons
    for x in (-2.0, 2.0):
        m.box((x, -0.8, 0.0), (1.2, 2.5, 1.0), HULL,
              cells={"top": LIGHT, "bottom": DARK})
        m.box_between((0.55 if x > 0 else -0.55, -0.8, 0.0),
                      (x - (0.6 if x > 0 else -0.6), -0.8, 0.0),
                      0.26, 0.26, DARK)
        m.torus((x, -0.8, 0.0), 0.62, 0.10, 12, 4, GLOW, axis="X")
        m.sphere((x, -1.85, 0.0), 0.24, 6, 3, LIGHT)
    # Rear engine block and nozzles
    m.box((0, -4.0, 0.0), (3.4, 1.5, 1.5), DARK,
          cells={"top": HULL, "bottom": DARK, "front": DARK, "back": DARK})
    for x in (-1.05, 0.0, 1.05):
        nozzle(m, x, -4.85, 0.0, 0.36 if x else 0.45, DARK, GLOW, depth=0.6)
    # Twin railguns
    for x in (-0.55, 0.55):
        m.box((x, 3.55, 0.12), (0.32, 1.5, 0.30), DARK)
        m.cylinder((x, 4.38, 0.12), 0.13, 0.09, 1.2, 8, HULL, axis="Y")
        m.cylinder((x, 4.55, 0.12), 0.10, 0.10, 0.10, 8, GLOW, axis="Y")
    # Fins / antennae
    for mir in (False, True):
        m.fin(1.25, -3.25, -4.15, 0.10, 0.95, 0.12, DARK, mirror=mir,
              cells={"side": HULL, "edge": GLOW})
        m.beam((1.6 if not mir else -1.6, 2.0, 0.35),
               (2.3 if not mir else -2.3, 1.5, 0.9), 0.06, 4, DARK)
    greeble_row(m, -0.8, 0.8, -2.35, 0.5, 5, DARK, LIGHT)
    # Spinal ribs, hammerhead windows and pod detailing.
    for y in (1.55, 0.55, -0.45, -1.45, -2.45):
        m.box((0, y, 0.48), (1.06, 0.16, 0.08), LIGHT)
        m.box((0, y - 0.02, 0.53), (0.50, 0.05, 0.03), DARK)
    for k in range(5):
        m.box((-1.35 + k * 0.675, 3.98, 0.62), (0.34, 0.08, 0.10), GLOW)
    for mir in (False, True):
        sx = 1.0 if not mir else -1.0
        m.box((sx * 2.0, -0.80, 0.58), (1.04, 1.75, 0.055), LIGHT)
        for k in range(4):
            m.box((sx * 2.0, -1.35 + k * 0.38, 0.62), (0.60, 0.10, 0.025), DARK)
        for k in range(3):
            m.box((sx * 2.0, -2.10 + k * 0.20, -0.18), (0.62, 0.08, 0.18), GLOW)
        # Railgun accelerator coils.
        for k in range(4):
            m.torus((sx * 0.55, 3.92 + k * 0.22, 0.12), 0.17, 0.035, 10, 4, GLOW, axis="Y")
    m.beam((0.20, 2.55, 0.62), (0.52, 2.05, 1.45), 0.025, 4, DARK)
    m.sphere((0.52, 2.05, 1.45), 0.065, 5, 3, GLOW)
    return m


# ---------------------------------------------------------------------------
# Enemy hulls
# ---------------------------------------------------------------------------
def ship_drone():
    """TIE fighter style pirate drone: ball cockpit, twin canted solar panels."""
    m = Model("drone")
    # Cockpit ball
    m.sphere((0, 0.0, 0.0), 1.00, 10, 6, (1, 8), noise=0.04, seed=1.7,
             cells={"top": (0, 8), "side": (1, 8), "bottom": (2, 8)})
    # Front viewport
    m.box((0, 0.95, 0.10), (0.58, 0.14, 0.42), (5, 8),
          cells={"front": (6, 8), "top": (0, 8)})
    # Twin hexagonal panels
    for mir in (False, True):
        m.panel(1.82, 2.00, -2.00, -1.48, 1.48, 0.12, 0.86,
                (2, 8), (0, 8), mirror=mir)
        m.panel(2.00, 1.45, -1.45, -1.02, 1.02, 0.06, 0.86,
                (5, 8), (6, 8), mirror=mir)
        m.box_between((0.62 if not mir else -0.62, 0.0, 0.0),
                      (1.72 if not mir else -1.72, 0.0, 0.0),
                      0.22, 0.22, (1, 8))
        # Chin guns
        m.cylinder((0.32 if not mir else -0.32, 1.00, -0.25), 0.07, 0.045, 0.85, 6, (5, 8), axis="Y")
        m.cylinder((0.32 if not mir else -0.32, 1.45, -0.25), 0.045, 0.02, 0.12, 6, (6, 8), axis="Y")
    # Twin ion engines
    for x in (-0.32, 0.32):
        nozzle(m, x, -1.12, 0.0, 0.22, (5, 8), (0, 14), depth=0.42)
    # Top hatch
    m.box((0, -0.25, 0.98), (0.45, 0.55, 0.12), (0, 8))
    # Cockpit window strips, hull rivets and a pirate sensor spike.
    for y in (0.82, 0.94, 1.06):
        m.box((0, y, 0.28), (0.46, 0.05, 0.07), (6, 8))
    for mir in (False, True):
        sx = 1.0 if not mir else -1.0
        for k in range(3):
            m.box((sx * 0.48, -0.50 + k * 0.38, 0.72), (0.16, 0.16, 0.055), (0, 8))
        m.box((sx * 0.32, 0.62, -0.66), (0.15, 0.55, 0.12), (5, 8))
        m.torus((sx * 0.32, -1.02, 0.0), 0.24, 0.035, 10, 4, (6, 14), axis="Y")
    m.beam((-0.20, -0.10, 0.98), (-0.40, -0.62, 1.42), 0.022, 3, (5, 8))
    m.sphere((-0.40, -0.62, 1.42), 0.055, 5, 3, (0, 14))
    return m


def ship_kamikaze():
    """TIE bomber style kamikaze: heavy pod, canted panels, red warhead."""
    m = Model("kamikaze")
    # Central bomb pod
    m.loft([
        (1.70, 0.18, 0.18, 0.00),
        (1.25, 0.52, 0.45, 0.02),
        (0.45, 0.82, 0.72, 0.02),
        (-0.55, 0.86, 0.76, 0.00),
        (-1.35, 0.62, 0.55, 0.00),
        (-1.75, 0.40, 0.38, 0.00),
    ], (2, 8), cells={"top": (1, 8), "bottom": (5, 8)},
        cap_cells={"front": (5, 8), "back": (5, 8)})
    # Red warhead core and cage
    m.sphere((0, 1.05, 0.0), 0.52, 8, 4, (8, 14))
    m.torus((0, 1.05, 0.0), 0.68, 0.10, 12, 4, (6, 8), axis="Y")
    for k in range(4):
        a = math.pi * 0.5 * k + math.pi / 4
        m.beam((math.cos(a) * 0.56, 1.05, math.sin(a) * 0.56),
               (math.cos(a) * 0.92, 0.72, math.sin(a) * 0.92), 0.055, 4, (0, 8))
    # Canted bomber panels
    for mir in (False, True):
        m.panel(1.62, 1.75, -1.75, -1.28, 1.28, 0.16, 0.72,
                (5, 8), (0, 8), mirror=mir)
        m.panel(1.82, 1.22, -1.22, -0.82, 0.82, 0.07, 0.72,
                (2, 8), (3, 14), mirror=mir)
        m.box_between((0.55 if not mir else -0.55, 0.0, 0.0),
                      (1.55 if not mir else -1.55, 0.0, 0.0),
                      0.24, 0.24, (2, 8))
        # Bomb racks
        m.box((0.95 if not mir else -0.95, -0.75, -0.62), (0.55, 1.5, 0.30), (2, 8))
        m.cylinder((0.95 if not mir else -0.95, 0.15, -0.62), 0.08, 0.06, 1.15, 6, (1, 8), axis="Y")
    # Twin engines with red exhaust
    for x in (-0.34, 0.34):
        nozzle(m, x, -1.72, 0.0, 0.26, (5, 8), (1, 14), depth=0.45)
    # Spikes for a pirate silhouette
    for k in range(4):
        a = math.pi * 0.5 * k
        m.cylinder((math.cos(a) * 0.92, 0.1, math.sin(a) * 0.92),
                   0.10, 0.02, 0.75, 5, (0, 8),
                   rot=(math.pi / 2, 0, -a + math.pi / 2))
    # Warhead cage braces, bomb rack locks and armour ribs.
    for k in range(4):
        a = math.pi * 0.5 * k + math.pi / 4
        m.beam((math.cos(a) * 0.30, 1.28, math.sin(a) * 0.30),
               (math.cos(a) * 0.78, 0.92, math.sin(a) * 0.78), 0.045, 4, (5, 8))
    for mir in (False, True):
        sx = 1.0 if not mir else -1.0
        m.box((sx * 0.95, -0.75, -0.62), (0.58, 1.55, 0.10), (0, 8))
        for k in range(3):
            m.box((sx * 1.22, -1.25 + k * 0.48, -0.62), (0.12, 0.14, 0.08), (4, 14))
        for k in range(3):
            m.box((sx * 0.52, -1.10 + k * 0.55, 0.30), (0.18, 0.30, 0.055), (1, 8))
    m.beam((0.24, -0.55, 0.76), (0.55, -1.15, 1.22), 0.025, 3, (5, 8))
    m.sphere((0.55, -1.15, 1.22), 0.06, 5, 3, (1, 14))
    return m


def ship_freighter():
    m = Model("freighter")
    # Spine
    m.box((0, 0, 0), (4.0, 26.0, 3.2), (1, 9),
          cells={"top": (4, 9), "bottom": (2, 9), "front": (2, 9), "back": (0, 9),
                 "left": (0, 9), "right": (0, 9)})
    # Prow
    m.loft([
        (16.0, 1.0, 0.8, 0.2),
        (14.5, 1.8, 1.5, 0.2),
        (13.0, 2.0, 1.7, 0.0),
    ], (2, 9), cells={"top": (4, 9), "bottom": (0, 9)},
        cap_cells={"front": (1, 9), "back": (2, 9)})
    # Bridge
    m.box((0, 6.5, 2.7), (3.0, 3.8, 2.0), (1, 9),
          cells={"top": (4, 9), "front": (5, 9), "bottom": (2, 9)})
    m.box((0, 7.7, 3.8), (1.6, 1.8, 0.5), (4, 9))
    for x in (-1.25, 0.0, 1.25):
        m.box((x, 8.55, 3.35), (0.65, 0.12, 0.4), (0, 14))
    # Containers
    cont_cells = [(3, 8), (7, 9), (2, 10), (3, 8), (6, 8), (4, 9)]
    for i in range(6):
        z = -9.0 + i * 3.2
        c = cont_cells[i]
        for x in (-3.45, 3.45):
            m.box((x, z, 0.0), (2.8, 2.9, 2.8), c,
                  cells={"top": (4, 9), "bottom": (2, 9)})
            for k in (-0.9, 0.0, 0.9):
                m.box((x + (2.85 if x > 0 else -2.85), z + k, 0.0), (0.10, 0.18, 2.5), (0, 9))
    # Upper cargo pods
    for i in range(3):
        y = -6.0 + i * 4.2
        m.box((0, y, 2.35), (2.6, 3.4, 1.4), (6, 8) if i == 1 else (0, 9),
              cells={"top": (5, 8) if i == 1 else (4, 9), "bottom": (2, 9)})
    # Side fuel tanks
    for x in (-2.9, 2.9):
        m.cylinder((x, 10.2, -0.2), 0.9, 0.9, 9.0, 10, (5, 9), axis="Y")
        m.sphere((x, 14.7, -0.2), 0.9, 8, 4, (4, 9), scale=(1, 0.7, 1))
    # Engines
    for x in (-1.7, 1.7):
        m.box((x, -13.0, 0.0), (2.1, 2.8, 2.1), (2, 9))
        nozzle(m, x, -14.55, 0.0, 0.72, (0, 9), (0, 14), depth=0.5, seg=10)
    # Radiators / greebles
    for x in (-4.9, 4.9):
        m.box((x, -8.5, 0.3), (0.12, 5.2, 2.4), (2, 9))
        for k in range(4):
            m.box((x + (0.08 if x > 0 else -0.08), -10.5 + k * 1.3, 0.3), (0.06, 0.16, 2.2), (4, 9))
    for i in range(5):
        m.box((0, -11.5 + i * 0.6, 2.0), (3.4, 0.3, 0.2), (4, 9))
    # Container locks, bridge windows, hull ribs and engine cowling rings.
    for i in range(6):
        z = -9.0 + i * 3.2
        for x in (-3.45, 3.45):
            m.box((x, z + 1.38, 0.0), (2.6, 0.10, 2.6), (0, 9))
            m.box((x, z - 1.38, 0.0), (2.6, 0.10, 2.6), (0, 9))
    for x in (-1.10, 0.0, 1.10):
        m.box((x, 8.54, 2.78), (0.55, 0.10, 0.24), (0, 14))
    for y in (-10.5, -7.5, -4.5, -1.5, 1.5, 4.5):
        m.box((0, y, 1.62), (4.10, 0.16, 0.10), (4, 9))
        m.box((0, y, -1.62), (4.10, 0.16, 0.10), (2, 9))
    for x in (-1.7, 1.7):
        for k in range(3):
            m.torus((x, -14.0 + k * 0.30, 0.0), 0.74, 0.06, 12, 4, (4, 9), axis="Y")
    for x in (-2.9, 2.9):
        m.box((x, 10.2, 0.72), (0.24, 6.0, 0.10), (4, 9))
    return m


# ---------------------------------------------------------------------------
# Dreadnought pieces
# ---------------------------------------------------------------------------
def dreadnought_hull():
    m = Model("dreadnought_hull")
    m.loft([
        (65.0, 2.0, 2.0, 0.0),
        (58.0, 7.0, 5.0, 0.0),
        (44.0, 13.0, 8.0, 0.5),
        (22.0, 19.0, 11.0, 1.0),
        (-2.0, 22.0, 13.0, 1.5),
        (-28.0, 20.0, 12.0, 1.0),
        (-50.0, 17.0, 10.0, 0.5),
        (-64.0, 13.0, 8.0, 0.0),
    ], (1, 10), cells={"top": (4, 10), "bottom": (0, 10)},
        cap_cells={"front": (2, 10), "back": (0, 10)})
    # Armoured side wings
    for x in (-27.0, 27.0):
        m.loft([
            (30.0, 2.0, 6.0, 0.0),
            (16.0, 5.0, 8.0, 0.0),
            (-30.0, 5.0, 8.0, 0.0),
            (-44.0, 3.0, 6.0, 0.0),
        ], (2, 10), cells={"top": (1, 10), "bottom": (0, 10)},
            cap_cells={"front": (2, 10), "back": (0, 10)})
        for i in range(5):
            m.box((x, 18.0 - i * 11.0, 7.4), (7.0, 4.0, 0.8), (4, 10))
        for i in range(4):
            m.box((x, 10.0 - i * 9.5, -6.6), (6.0, 3.0, 0.8), (0, 10))
    # Command citadel
    m.box((0, -22.0, 14.0), (17.0, 28.0, 9.0), (1, 10),
          cells={"top": (4, 10), "bottom": (0, 10), "front": (2, 10)})
    m.box((0, -21.0, 19.4), (11.0, 17.0, 2.4), (5, 10))
    m.box((0, -19.0, 21.4), (6.0, 8.0, 1.6), (6, 10))
    for x in (-5.2, 5.2):
        m.box((x, -13.0, 16.5), (0.4, 6.0, 1.2), (6, 14))
    # Shield generator globes on the command tower
    for x in (-5.8, 5.8):
        m.sphere((x, -21.0, 23.6), 2.1, 8, 4, (4, 10),
                 cells={"top": (4, 10), "side": (0, 10), "bottom": (2, 10)})
        m.cylinder((x, -21.0, 21.4), 0.9, 0.9, 1.6, 6, (0, 10), axis="Z")
    # Stern hangar bay glow
    m.box((0, -50.0, -6.8), (10.0, 12.0, 0.5), (6, 14))
    m.box((0, -50.0, -6.4), (7.0, 9.0, 0.3), (0, 10))
    # Prow blade / ram
    m.box((0, 57.0, 0.0), (5.0, 16.0, 2.6), (2, 10))
    m.box((0, 62.0, 0.0), (1.8, 10.0, 1.2), (3, 10))
    # Engine block and nozzles
    m.box((0, -62.0, 1.0), (25.0, 5.0, 12.0), (0, 10))
    for i, x in enumerate((-18.0, -9.0, 0.0, 9.0, 18.0)):
        nozzle(m, x, -66.0, 0.5, 2.5 if i == 2 else 2.0, (2, 10), (6, 10), depth=4.0, seg=10)
    # Gribbles: turret bases, vents, antennae
    for x in (-14.0, 14.0):
        for y in (-32.0, 18.0):
            m.cylinder((x, y, 8.0), 4.5, 3.8, 1.2, 8, (0, 10), axis="Z")
    for i in range(8):
        m.box((0, 40.0 - i * 8.0, 12.8 if i < 4 else 13.8), (6.0, 2.0, 0.3), (4, 10))
    for x in (-10.0, 10.0):
        m.beam((x, -12.0, 14.0), (x * 1.5, -30.0, 24.0), 0.35, 5, (1, 10))
        m.sphere((x * 1.5, -30.0, 24.0), 0.7, 6, 3, (6, 14))
    for x in (-20.0, 20.0):
        for i in range(3):
            m.box((x, 30.0 - i * 6.0, -3.8), (1.5, 3.0, 0.6), (6, 14))
    # Red hazard stripes
    for i in range(6):
        m.box((0, 30.0 - i * 9.0, 8.0), (2.0, 0.8, 0.3), (3, 10))
    return m


def dreadnought_gen():
    m = Model("dreadnought_gen")
    m.sphere((0, 0, 0), 4.4, 10, 6, (1, 10), noise=0.05, seed=3.0,
             cells={"top": (4, 10), "side": (1, 10), "bottom": (0, 10)})
    m.torus((0, 0, 0), 4.55, 0.32, 16, 5, (6, 14), axis="Z",
            cells={"side": (6, 14)})
    m.cylinder((0, 0, -5.0), 2.2, 1.2, 2.0, 8, (2, 10), axis="Z")
    for k in range(4):
        a = math.pi * 0.5 * k + math.pi / 4
        m.beam((math.cos(a) * 3.8, math.sin(a) * 3.8, -3.0),
               (math.cos(a) * 5.6, math.sin(a) * 5.6, -0.8), 0.35, 5, (0, 10))
        m.sphere((math.cos(a) * 5.7, math.sin(a) * 5.7, -0.7), 0.55, 6, 3, (3, 10))
    m.box((0, 0, 4.6), (3.0, 3.0, 1.2), (2, 10))
    return m


def dreadnought_turret():
    m = Model("dreadnought_turret")
    m.cylinder((0, 0, -1.2), 3.4, 3.9, 2.2, 10, (0, 10), axis="Z")
    m.box((0, 0, 0.8), (5.2, 5.8, 3.2), (2, 10),
          cells={"top": (4, 10), "bottom": (0, 10), "front": (1, 10)})
    m.sphere((0, 1.6, 1.4), 1.7, 8, 4, (1, 10), scale=(1.2, 1.1, 0.8))
    for x in (-1.15, 1.15):
        m.cylinder((x, 4.8, 1.2), 0.55, 0.42, 7.0, 8, (1, 10), axis="Y")
        m.cylinder((x, 8.2, 1.2), 0.42, 0.34, 0.35, 8, (6, 14), axis="Y")
    m.box((0, 3.0, 2.0), (3.2, 2.2, 1.6), (4, 10))
    m.box((0, -1.8, 1.9), (2.4, 2.4, 0.6), (6, 14))
    return m


def dreadnought_reactor():
    m = Model("dreadnought_reactor")
    m.sphere((0, 0, 0), 7.6, 12, 7, (6, 14), noise=0.05, seed=6.0,
             cells={"top": (3, 14), "side": (0, 14), "bottom": (8, 14)})
    for axis, maj in (("Z", 8.0), ("Y", 8.0)):
        m.torus((0, 0, 0), maj, 0.45, 20, 5, (8, 14), axis=axis)
    m.cylinder((0, 0, -8.2), 3.0, 1.5, 3.0, 10, (6, 14), axis="Z")
    for k in range(6):
        a = math.pi / 3 * k
        m.box((math.cos(a) * 8.6, math.sin(a) * 8.6, 0), (0.9, 0.9, 5.0), (0, 14),
              rot=(0, 0, a))
    return m


# ---------------------------------------------------------------------------
# Asteroids, station, beacon, gate
# ---------------------------------------------------------------------------
def asteroid_01():
    m = Model("asteroid_01")
    m.sphere((0, 0, 0), 1.0, 11, 7, (0, 9), noise=0.24, seed=1.3, jitter=0.05,
             cells={"top": (5, 9), "side": (1, 9), "bottom": (2, 9)})
    for k in range(4):
        a = math.pi * 0.5 * k + 0.7
        m.sphere((math.cos(a) * 0.86, math.sin(a) * 0.7, 0.30),
                 0.22, 5, 3, (4, 9), noise=0.2, seed=k + 2)
    # Bright cyan crystal outcroppings, the readable "ore" highlight of the rock.
    for k in range(3):
        a = 2 * math.pi * k / 3 + 0.25
        m.crystal((math.cos(a) * 0.70, math.sin(a) * 0.66, 0.64),
                  0.14, 0.52, 5, (0, 14), rot=(0.35, 0.2, a))
        m.crystal((math.cos(a) * 0.78, math.sin(a) * 0.58, -0.42),
                  0.08, 0.30, 4, (0, 14), rot=(-0.4, 0.1, a + 0.4))
    return m


def asteroid_02():
    m = Model("asteroid_02")
    m.sphere((0, 0, 0), 1.0, 9, 6, (2, 9), noise=0.30, seed=3.7, jitter=0.06,
             cells={"top": (4, 9), "side": (0, 9), "bottom": (3, 9)})
    for k in range(3):
        a = 2 * math.pi / 3 * k
        m.sphere((math.cos(a) * 0.75, 0.15, math.sin(a) * 0.55), 0.26, 5, 3,
                 (5, 9), noise=0.18, seed=8 + k)
    for k in range(4):
        a = 2 * math.pi * k / 4 + 0.9
        m.crystal((math.cos(a) * 0.70, math.sin(a) * 0.68, 0.48),
                  0.11 + 0.03 * (k % 2), 0.46 + 0.14 * (k % 3), 4, (0, 14),
                  rot=(0.45 * math.cos(a), 0.45 * math.sin(a), a))
    return m


def asteroid_03():
    m = Model("asteroid_03")
    m.sphere((0, 0, 0), 1.0, 10, 6, (3, 9), noise=0.26, seed=9.1, jitter=0.07,
             cells={"top": (5, 9), "side": (2, 9), "bottom": (1, 9)})
    # Emissive crystal vein facets.
    for k in range(6):
        a = math.pi * 0.36 * k + 0.4
        m.crystal((math.cos(a) * 0.72, math.sin(a) * 0.70, 0.55),
                  0.11, 0.58, 4, (0, 14), rot=(0.3, 0.0, a))
        m.crystal((math.cos(a) * 0.62, math.sin(a) * 0.58, -0.48),
                  0.07, 0.30, 4, (0, 14), rot=(-0.35, 0.2, a))
    return m


def asteroid_04():
    """Volcanic foundry rock: black basalt crust split by hot lava veins."""
    m = Model("asteroid_04")
    m.sphere((0, 0, 0), 1.0, 11, 7, (2, 10), noise=0.30, seed=12.7, jitter=0.06,
             cells={"top": (1, 9), "side": (0, 10), "bottom": (3, 9)})
    # Layered crust plates.
    for k in range(7):
        a = 2 * math.pi * k / 7 + 0.3
        m.box((math.cos(a) * 0.63, math.sin(a) * 0.58, 0.42 + 0.1 * (k % 2)),
              (0.42, 0.32, 0.14), (1, 9), rot=(0.25 * (k % 2), 0.15 * k, a))
    # Glowing fissures crawling over the surface.
    for k in range(9):
        a = 2 * math.pi * k / 9 + 0.15
        r = 0.86 + 0.08 * math.sin(k * 2.1)
        x, y, z = math.cos(a) * r, math.sin(a) * r, 0.18 * math.sin(k * 1.7)
        m.box((x, y, z), (0.10, 0.46, 0.055), (4, 14),
              rot=(0.55 * math.sin(a), 0.55 * math.cos(a), a))
        m.box((x * 0.55, y * 0.55, z + 0.55), (0.07, 0.34, 0.04), (4, 14),
              rot=(0.25, 0.2, a + 0.6))
    # Crater rims and ember chips.
    for k in range(4):
        a = 2 * math.pi * k / 4 + 0.6
        m.torus((math.cos(a) * 0.48, math.sin(a) * 0.48, 0.56), 0.19, 0.035, 10, 4,
                (2, 9), axis="Z")
        m.crystal((math.cos(a) * 0.72, math.sin(a) * 0.62, -0.55), 0.09, 0.30, 4, (4, 14))
    return m


def asteroid_05():
    """Ice reef rock: blue cryo crust with luminous crystal splinters."""
    m = Model("asteroid_05")
    m.sphere((0, 0, 0), 1.0, 10, 6, (7, 9), noise=0.27, seed=15.3, jitter=0.07,
             cells={"top": (6, 9), "side": (7, 9), "bottom": (0, 9)})
    for k in range(8):
        a = 2 * math.pi * k / 8 + 0.25
        phi = 0.45 + 0.34 * (k % 3)
        x = math.cos(a) * math.sin(phi) * 0.88
        y = math.sin(a) * math.sin(phi) * 0.84
        z = math.cos(phi) * 0.72
        m.crystal((x, y, z), 0.10 + 0.035 * (k % 3), 0.42 + 0.10 * (k % 4), 4, (0, 14),
                  rot=(0.5 * math.cos(a), 0.5 * math.sin(a), a))
        m.crystal((x * 1.02, y * 1.02, z * 1.02), 0.16, 0.26, 4, (7, 9),
                  rot=(0.5 * math.cos(a), 0.5 * math.sin(a), a))
    for k in range(3):
        a = 2 * math.pi * k / 3 + 0.4
        m.torus((math.cos(a) * 0.44, math.sin(a) * 0.44, 0.50), 0.20, 0.03, 10, 4,
                (6, 9), axis="Z")
    return m


def asteroid_hollow():
    m = Model("asteroid_hollow")
    m.torus((0, 0, 0), 1.0, 0.36, 18, 8, (2, 9), axis="Z",
            noise=0.28, seed=5.5, cells={"side": (2, 9)})
    # Rock chips and icy highlights around the rim
    for k in range(9):
        a = 2 * math.pi * k / 9 + 0.2
        r = 1.0 + 0.36 * (0.7 + 0.3 * math.sin(k * 2.3))
        m.sphere((math.cos(a) * r, math.sin(a) * r, 0.1 * math.sin(k)),
                 0.14 + 0.05 * (k % 3), 5, 3, (5, 9), noise=0.25, seed=k + 11)
    for k in range(5):
        a = 2 * math.pi * k / 5 + 0.35
        m.crystal((math.cos(a) * 1.18, math.sin(a) * 1.18, 0.30),
                  0.10, 0.52, 4, (0, 14), rot=(0.3, 0.2, a))
    return m


def station_core():
    m = Model("station_core")
    # Main torus habitat ring (matches the collision torus: major 26, minor 3.5)
    m.torus((0, 0, 0), 26.0, 3.5, 32, 8, (1, 9), axis="Z",
            cells={"side": (1, 9)})
    # Ring panelling and windows
    for k in range(16):
        a = 2 * math.pi * k / 16
        x, y = math.cos(a) * 26.0, math.sin(a) * 26.0
        m.box((x, y, 0.0), (7.0, 5.0, 8.0), (0, 9),
              rot=(0, 0, a), cells={"top": (4, 9), "bottom": (2, 9)})
        m.box((x * 1.14, y * 1.14, 0.0), (0.9, 3.2, 1.1), (0, 14), rot=(0, 0, a))
        m.box((x, y, 1.20), (3.6, 4.6, 0.20), (3, 14), rot=(0, 0, a))
        m.box((x, y, -1.20), (3.6, 4.6, 0.20), (3, 14), rot=(0, 0, a))
    # Central spindle
    m.cylinder((0, 0, 0), 8.0, 8.0, 30.0, 14, (1, 9), axis="Z")
    m.cylinder((0, 0, 16.0), 8.0, 3.5, 4.0, 14, (4, 9), axis="Z")
    m.cylinder((0, 0, -16.0), 8.0, 3.5, 4.0, 14, (4, 9), axis="Z")
    m.sphere((0, 0, 18.4), 2.1, 8, 4, (6, 14), scale=(1.0, 1.0, 0.55))
    m.sphere((0, 0, -18.4), 2.1, 8, 4, (6, 14), scale=(1.0, 1.0, 0.55))
    for k in range(6):
        a = 2 * math.pi * k / 6
        m.box((math.cos(a) * 8.0, math.sin(a) * 8.0, 0.0), (2.2, 2.2, 13.0), (2, 9),
              rot=(0, 0, a))
        m.box((math.cos(a) * 8.9, math.sin(a) * 8.9, 0.0), (0.35, 1.2, 7.0), (6, 14),
              rot=(0, 0, a))
    # Spokes to the ring
    for k in range(4):
        a = math.pi * 0.5 * k + math.pi / 4
        m.beam((math.cos(a) * 8.0, math.sin(a) * 8.0, 0),
               (math.cos(a) * 24.0, math.sin(a) * 24.0, 0), 1.35, 6, (4, 9))
        m.beam((math.cos(a) * 10.0, math.sin(a) * 10.0, 1.2),
               (math.cos(a) * 22.0, math.sin(a) * 22.0, 1.2), 0.4, 4, (5, 9))
    # Docking arms and solar panels (kept inside the 26 m collision ring)
    for k in range(4):
        a = math.pi * 0.5 * k
        x, y = math.cos(a) * 25.0, math.sin(a) * 25.0
        m.box((x, y, 0.0), (8.0, 2.6, 2.6), (2, 9), rot=(0, 0, a))
        m.box((x * 1.12, y * 1.12, 0.0), (3.0, 6.0, 1.0), (3, 14), rot=(0, 0, a))
        m.box((x * 1.12, y * 1.12, 4.0), (2.0, 8.0, 0.5), (5, 9), rot=(0, 0, a))
        for j in range(4):
            m.box((x * 1.12 + math.cos(a + math.pi / 2) * (-2.4 + j * 1.6),
                   y * 1.12 + math.sin(a + math.pi / 2) * (-2.4 + j * 1.6), 4.3),
                  (0.8, 0.5, 0.2), (4, 9))
    # Bridge / antennas
    m.box((0, 0, 12.0), (7.0, 7.0, 4.0), (1, 9),
          cells={"top": (4, 9), "front": (5, 9)})
    m.box((0, 0, 14.2), (4.0, 4.0, 1.0), (5, 9))
    for k in range(4):
        a = math.pi * 0.5 * k
        m.beam((math.cos(a) * 3.0, math.sin(a) * 3.0, 14.5),
               (math.cos(a) * 5.5, math.sin(a) * 5.5, 20.0), 0.18, 4, (4, 9))
        m.sphere((math.cos(a) * 5.5, math.sin(a) * 5.5, 20.0), 0.4, 6, 3, (6, 14))
    return m


def beacon():
    m = Model("beacon")
    # Faceted energy core
    m.sphere((0, 0, 0), 3.2, 8, 5, (6, 14), noise=0.08, seed=2.2,
             cells={"top": (6, 14), "side": (0, 14), "bottom": (7, 14)})
    # Outer cage ring
    m.torus((0, 0, 0), 6.2, 0.55, 24, 6, (3, 14), axis="Z")
    m.torus((0, 0, 0), 6.2, 0.55, 24, 6, (0, 14), axis="X")
    m.torus((0, 0, 0), 6.2, 0.55, 24, 6, (0, 14), axis="Y")
    # Spires
    for k in range(6):
        a = math.pi / 3 * k
        p = Vector((math.cos(a) * 4.1, math.sin(a) * 4.1, 0.0))
        m.beam(p, p + Vector((math.cos(a) * 1.6, math.sin(a) * 1.6, 4.0)), 0.22, 4, (6, 14))
        m.sphere(p + Vector((math.cos(a) * 1.6, math.sin(a) * 1.6, 4.0)), 0.34, 6, 3, (0, 14))
    m.cylinder((0, 0, -4.2), 0.3, 0.3, 2.2, 5, (6, 14), axis="Z")
    return m


def ring_gate():
    m = Model("ring_gate")
    m.torus((0, 0, 0), 9.0, 0.60, 32, 7, (6, 14), axis="Z")
    for k in range(4):
        a = math.pi * 0.5 * k + math.pi / 4
        x, y = math.cos(a) * 10.4, math.sin(a) * 10.4
        m.box((x, y, 0.0), (1.4, 1.4, 2.0), (3, 14), rot=(0, 0, a))
        m.box((x, y, 1.25), (1.0, 1.0, 0.35), (6, 14), rot=(0, 0, a))
        m.cylinder((x * 1.10, y * 1.10, 0.0), 0.22, 0.10, 1.8, 5, (6, 14),
                   rot=(math.pi / 2, 0, -a))
    # Inner tick marks
    for k in range(8):
        a = math.pi * 0.25 * k
        m.box((math.cos(a) * 8.1, math.sin(a) * 8.1, 0.0), (0.9, 0.22, 0.10), (6, 14),
              rot=(0, 0, a))
    return m


# ---------------------------------------------------------------------------
# Hangar bay: a circular panoramic dock around the previewed ship.
# Only visible in the menu; the battle disables both components.
# ---------------------------------------------------------------------------
def hangar_bay():
    m = Model("hangar_bay")
    floor_z = -3.6
    # Compact launch deck under the ship, not a solid room floor. The open
    # lattice around it keeps the nebula and planet visible below the frame.
    m.cylinder((0, 0, floor_z), 10.0, 10.0, 0.8, 28, (2, 9), axis="Z", cap_cell=(2, 9))
    m.torus((0, 0, floor_z + 0.45), 9.8, 0.18, 36, 4, (4, 9), axis="Z")
    m.torus((0, 0, floor_z + 0.46), 7.0, 0.12, 30, 4, (1, 9), axis="Z")
    m.torus((0, 0, floor_z + 0.62), 4.0, 0.10, 28, 4, (4, 9), axis="Z")
    m.torus((0, 0, floor_z + 0.40), 24.5, 0.50, 40, 5, (2, 9), axis="Z")
    for k in range(4):
        a = math.pi * 0.5 * k + math.pi / 4
        m.beam((math.cos(a) * 10.0, math.sin(a) * 10.0, floor_z + 0.40),
               (math.cos(a) * 24.5, math.sin(a) * 24.5, floor_z + 0.40), 0.45, 5, (2, 9))

    # Ten structural pillars with vertical cyan light strips. The bays between
    # them stay open so the nebula and giant planet read through the hangar.
    n = 10
    radius = 24.5
    for k in range(n):
        a = 2 * math.pi * k / n
        x, y = math.cos(a) * radius, math.sin(a) * radius
        m.box((x, y, 5.2), (1.8, 3.0, 17.6), (2, 9), rot=(0, 0, a),
              cells={"top": (4, 9), "bottom": (1, 9)})
        ix, iy = math.cos(a) * (radius - 1.65), math.sin(a) * (radius - 1.65)
        m.box((ix, iy, 4.3), (0.14, 0.32, 7.2), (4, 9), rot=(0, 0, a))
        m.box((ix, iy, 10.5), (0.20, 0.45, 0.55), (0, 14), rot=(0, 0, a))
        m.box((ix, iy, -2.0), (0.40, 1.1, 0.55), (4, 9), rot=(0, 0, a))

        # Segmented window header / sill between neighbouring pillars.
        am = a + math.pi / n
        px, py = math.cos(am) * 25.0, math.sin(am) * 25.0
        span = 2 * radius * math.sin(math.pi / n) - 2.1
        m.box((px, py, 13.1), (1.2, span, 1.0), (1, 9), rot=(0, 0, am))
        m.box((px, py, -1.8), (1.0, span, 1.1), (2, 9), rot=(0, 0, am))
        bx, by = math.cos(am) * (radius - 1.0), math.sin(am) * (radius - 1.0)
        m.box((bx, by, 12.45), (0.22, span - 1.0, 0.24), (4, 9), rot=(0, 0, am))

        # Ceiling spoke.
        m.beam((math.cos(a) * 19.0, math.sin(a) * 19.0, 14.0),
               (math.cos(a) * 24.0, math.sin(a) * 24.0, 14.0), 0.30, 4, (2, 9))

    # Ceiling ring and central light hub.
    m.torus((0, 0, 14.0), 24.6, 1.0, 40, 6, (2, 9), axis="Z")
    m.torus((0, 0, 13.2), 20.0, 0.28, 36, 4, (4, 9), axis="Z")
    m.cylinder((0, 0, 15.2), 4.6, 5.4, 1.6, 20, (1, 9), axis="Z", cap_cell=(4, 9))
    m.torus((0, 0, 14.4), 4.8, 0.22, 24, 4, (4, 9), axis="Z")
    m.sphere((0, 0, 15.9), 1.1, 8, 4, (0, 14))

    # Outer catwalk with railing, visible behind the camera orbit.
    m.torus((0, 0, 0.2), 21.4, 0.40, 40, 5, (0, 9), axis="Z")
    m.torus((0, 0, 1.6), 21.4, 0.12, 40, 4, (4, 9), axis="Z")
    for k in range(20):
        a = 2 * math.pi * k / 20
        m.box((math.cos(a) * 21.4, math.sin(a) * 21.4, 1.1), (0.16, 0.16, 1.4), (4, 9),
              rot=(0, 0, a))

    return m


def hangar_holo():
    m = Model("hangar_holo")
    z = -2.92
    # Holographic launch pad on the deck.
    # Dark glass deck with cyan light lines; only the small centre disc glows.
    m.cylinder((0, 0, z), 7.6, 7.6, 0.22, 36, (2, 9), axis="Z", cap_cell=(2, 9))
    m.cylinder((0, 0, z + 0.08), 5.8, 5.8, 0.28, 36, (6, 8), axis="Z", cap_cell=(1, 9))
    m.cylinder((0, 0, z + 0.14), 3.4, 3.4, 0.32, 28, (6, 8), axis="Z", cap_cell=(0, 14))
    for r in (3.7, 5.2, 6.6, 7.6):
        m.torus((0, 0, z + 0.30), r, 0.050, 36, 4, (0, 14), axis="Z")
    for k in range(16):
        a = 2 * math.pi * k / 16
        m.box((math.cos(a) * 5.5, math.sin(a) * 5.5, z + 0.30),
              (0.06, 3.4, 0.035), (6, 8), rot=(0, 0, a))
    # Four short vertical light columns.
    for k in range(4):
        a = 2 * math.pi * k / 4 + math.pi / 4
        m.cylinder((math.cos(a) * 7.2, math.sin(a) * 7.2, z + 1.2),
                   0.05, 0.05, 2.4, 5, (0, 14), axis="Z")
    # A faint horizontal halo ring around the hull.
    m.torus((0, 0, 0.45), 4.3, 0.06, 28, 4, (0, 14), axis="Z")
    m.torus((0, 0, 0.45), 5.1, 0.035, 28, 4, (6, 8), axis="Z")
    return m


# ---------------------------------------------------------------------------
# Arena landmarks (new battle locations)
# ---------------------------------------------------------------------------
def crystal_spire():
    """Ice/crystal reef cluster: a fractured rock base with a tall glowing spire."""
    m = Model("crystal_spire")
    m.sphere((0, 0, -0.28), 1.0, 10, 5, (2, 9), noise=0.32, seed=4.3, jitter=0.05,
             scale=(1.18, 1.18, 0.50),
             cells={"top": (1, 9), "side": (0, 9), "bottom": (3, 9)})
    # Main spire with glowing tip and energy bands.
    m.crystal((0, 0, 0.20), 0.42, 2.55, 6, (7, 9))
    m.crystal((0, 0, 1.34), 0.12, 0.34, 5, (0, 14))
    for z, r in ((0.20, 0.40), (0.62, 0.29), (0.98, 0.18)):
        m.torus((0, 0, z), r + 0.035, 0.035, 10, 4, (0, 14), axis="Z")
    # Secondary shards of different heights and lean.
    specs = [
        (0.68, 0.28, 0.04, 0.24, 1.62, 5, 0.20, 0.24),
        (-0.62, 0.34, 0.02, 0.23, 1.42, 5, -0.22, -0.18),
        (0.26, -0.68, 0.06, 0.22, 1.72, 5, 0.16, 0.34),
        (-0.38, -0.58, -0.02, 0.19, 1.18, 5, -0.18, 0.26),
        (0.82, -0.18, 0.10, 0.17, 1.02, 4, 0.26, -0.22),
        (-0.78, -0.12, 0.08, 0.17, 1.10, 4, -0.24, 0.18),
    ]
    for (x, y, z, r, h, seg, rx, ry) in specs:
        m.crystal((x, y, z), r, h, seg, (7, 9), rot=(rx, ry, 0.0))
    # Floating luminous splinters.
    for k in range(5):
        a = 2 * math.pi * k / 5 + 0.4
        m.crystal((math.cos(a) * 0.72, math.sin(a) * 0.66, 1.05 + 0.16 * (k % 2)),
                  0.055, 0.32, 4, (0, 14), rot=(0.5 * math.cos(a), 0.5 * math.sin(a), 0.0))
    return m


def mining_rig():
    """Industrial mining platform: truss tower, drill pods, tanks and solar wings."""
    m = Model("mining_rig")
    m.cylinder((0, 0, -0.05), 0.62, 0.40, 4.5, 12, (1, 9), axis="Z")
    m.cylinder((0, 0, 2.28), 0.38, 0.20, 0.42, 12, (4, 9), axis="Z")
    m.sphere((0, 0, 2.62), 0.22, 8, 4, (6, 14))
    for z, r in ((-1.55, 0.92), (-0.85, 0.74), (1.22, 0.70)):
        m.cylinder((0, 0, z), r, r, 0.48, 10, (2, 9), axis="Z")
    m.torus((0, 0, 0.52), 2.16, 0.24, 20, 6, (4, 9), axis="Z")
    m.torus((0, 0, -1.92), 1.36, 0.18, 16, 5, (2, 9), axis="Z")
    m.sphere((0, 0, -2.20), 0.50, 8, 4, (6, 14))
    for k in range(4):
        a = math.pi * 0.5 * k + math.pi / 4
        dx, dy = math.cos(a), math.sin(a)
        m.beam((dx * 0.55, dy * 0.55, 0.52), (dx * 2.42, dy * 2.42, 0.52), 0.18, 6, (1, 9))
        m.box((dx * 2.52, dy * 2.52, 0.52), (0.74, 0.74, 0.58), (2, 9), rot=(0, 0, a),
              cells={"top": (4, 9), "bottom": (3, 9)})
        m.cylinder((dx * 2.52, dy * 2.52, -0.22), 0.34, 0.08, 1.24, 8, (4, 9), axis="Z")
        m.cylinder((dx * 2.52, dy * 2.52, -0.86), 0.11, 0.02, 0.22, 6, (6, 14), axis="Z")
        m.cylinder((dx * 1.38, dy * 1.38, 0.92), 0.28, 0.28, 0.88, 8, (5, 9), axis="Z")
        m.sphere((dx * 1.38, dy * 1.38, 1.40), 0.12, 6, 3, (6, 14))
        m.box((dx * 2.92, dy * 2.92, 1.30), (1.85, 0.09, 0.72), (0, 9), rot=(0, 0, a))
        m.box((dx * 3.34, dy * 3.34, 1.30), (1.05, 0.10, 0.50), (3, 14), rot=(0, 0, a))
    for k in range(4):
        a = math.pi * 0.5 * k
        m.beam((math.cos(a) * 0.52, math.sin(a) * 0.52, -2.20),
               (math.cos(a) * 1.10, math.sin(a) * 1.10, 0.30), 0.07, 5, (4, 9))
        m.box((math.cos(a) * 2.16, math.sin(a) * 2.16, 0.72), (0.32, 0.32, 0.46), (6, 14),
              rot=(0, 0, a))
    return m


def derelict_hull():
    """Broken capital-ship hull: bow, snapped keel, exposed ribs and reactor leak."""
    m = Model("derelict_hull")
    m.loft([
        (5.20, 0.10, 0.08, 0.0),
        (4.60, 0.55, 0.34, 0.0),
        (3.45, 1.02, 0.60, 0.0),
        (1.70, 1.30, 0.80, 0.0),
        (0.25, 1.22, 0.70, 0.0),
    ], (2, 9), cells={"top": (4, 9), "bottom": (3, 9), "side": (2, 9)},
        cap_cells={"front": (5, 9), "back": (0, 9)})
    m.loft([
        (-1.65, 1.08, 0.60, 0.0),
        (-3.05, 1.22, 0.72, 0.0),
        (-4.85, 0.94, 0.54, 0.0),
        (-6.30, 0.68, 0.36, 0.0),
        (-7.05, 0.40, 0.20, 0.0),
    ], (1, 9), cells={"top": (4, 9), "bottom": (3, 9), "side": (1, 9)},
        cap_cells={"front": (9, 9), "back": (0, 9)})
    # Snapped superstructure between the two sections.
    for k in range(4):
        x = -1.05 + k * 0.70
        m.box((x, -0.70, 0.18 + 0.12 * (k % 2)), (0.34, 1.25, 0.18), (4, 9),
              rot=(0.18 * (k % 2), 0.12 * k, 0.0))
        m.box((x * 0.92, -0.70, -0.45), (0.22, 1.05, 0.55), (3, 9),
              rot=(0.10 * k, 0.0, 0.0))
    # Exposed ribs / keel.
    for y in (-0.65, -2.20, -3.55, -4.95):
        m.beam((-1.35, y, 0.05), (1.35, y, 0.05), 0.065, 5, (4, 10))
        m.beam((0, y, -0.80), (0, y, 0.86), 0.055, 5, (5, 10))
    m.beam((0, 0.6, -0.78), (0, -6.6, -0.52), 0.05, 5, (5, 10))
    # Bridge tower and antenna.
    m.box((0, 2.35, 0.92), (1.05, 1.35, 0.52), (2, 10),
          cells={"top": (4, 9), "front": (5, 9)})
    m.box((0, 2.55, 1.28), (0.62, 0.72, 0.30), (1, 9))
    m.beam((0.30, 2.30, 1.42), (0.62, 1.90, 2.10), 0.045, 4, (4, 9))
    m.sphere((0.62, 1.90, 2.10), 0.09, 5, 3, (6, 14))
    # Windows / running lights along the bow.
    for k in range(7):
        y = 4.05 - k * 0.52
        m.box((0.82, y, 0.34), (0.10, 0.22, 0.07), (6, 14), rot=(0, 0, 0.05 * k))
        m.box((-0.82, y, 0.34), (0.10, 0.22, 0.07), (6, 14), rot=(0, 0, -0.05 * k))
    # Reactor rupture and leaking coolant.
    m.sphere((0.92, -1.35, 0.12), 0.30, 7, 4, (6, 14), noise=0.25, seed=3.1)
    m.beam((0.92, -1.35, 0.12), (1.45, -2.10, 0.42), 0.055, 5, (0, 14), r2=0.01)
    m.box((-0.95, -2.55, 0.25), (0.10, 1.55, 0.34), (0, 10), rot=(0, 0, 0.10))
    # Stern engine bells and missing engine.
    nozzle(m, -0.48, -7.02, 0.10, 0.28, (1, 9), (6, 14))
    nozzle(m, 0.48, -7.02, -0.10, 0.24, (1, 9), (2, 14))
    # Scattered debris still drifting with the wreck.
    for k in range(7):
        a = 2 * math.pi * k / 7
        m.sphere((math.cos(a) * 1.85, -0.8 - (k % 3) * 0.9, math.sin(a) * 1.05 - 0.1),
                 0.14 + 0.06 * (k % 3), 5, 3, (5, 9), noise=0.3, seed=k + 1)
    return m


def jump_gate():
    """Precursor jump gate: huge segmented ring with an emissive inner aperture.

    Authored upright (ring lies in the game X/Y plane, fly-through along Z).
    """
    m = Model("jump_gate")
    m.torus((0, 0, 0), 4.60, 0.52, 36, 8, (1, 9), axis="Y",
            cells={"side": (1, 9)})
    m.torus((0, 0, 0), 3.62, 0.16, 36, 5, (0, 14), axis="Y")
    m.torus((0, 0, 0), 5.35, 0.10, 36, 4, (0, 14), axis="Y")
    for k in range(12):
        a = 2 * math.pi * k / 12
        x, z = math.cos(a) * 4.60, math.sin(a) * 4.60
        m.box((x, 0.0, z), (1.10, 1.26, 0.82), (4, 9), rot=(0, -a, 0),
              cells={"top": (5, 9), "bottom": (2, 9)})
        m.box((x * 1.14, 0.0, z * 1.14), (0.46, 0.56, 0.52), (6, 14), rot=(0, -a, 0))
        m.box((x * 0.88, 0.0, z * 0.88), (0.30, 0.40, 0.30), (3, 9), rot=(0, -a, 0))
    for k in range(4):
        a = math.pi * 0.5 * k
        dx, dz = math.cos(a), math.sin(a)
        m.beam((dx * 3.15, 0.0, dz * 3.15), (dx * 6.85, 0.0, dz * 6.85), 0.28, 6, (2, 9))
        m.box((dx * 6.85, 0.0, dz * 6.85), (1.15, 2.25, 1.15), (3, 9), rot=(0, -a, 0))
        m.box((dx * 6.90, 0.0, dz * 6.90), (0.52, 1.25, 0.52), (6, 14), rot=(0, -a, 0))
        m.beam((dx * 4.6, 1.1, dz * 4.6), (dx * 5.9, 1.1, dz * 5.9), 0.10, 5, (4, 9))
    for k in range(8):
        a = math.pi * 0.25 * k
        dx, dz = math.cos(a), math.sin(a)
        m.box((dx * 3.02, 0.0, dz * 3.02), (0.60, 0.24, 0.24), (3, 9), rot=(0, -a, 0))
        m.sphere((dx * 2.55, 0.0, dz * 2.55), 0.15, 6, 3, (6, 14))
    return m


def monolith():
    """Alien monolith cluster: tapered black obelisks with glowing seams and shards."""
    m = Model("monolith")
    specs = [
        (0.0, 0.0, 0.0, 0.58, 3.85, 4, 0.0, 0.0),
        (-0.98, 0.42, -0.22, 0.38, 2.62, 4, 0.10, -0.14),
        (0.86, 0.54, -0.36, 0.34, 2.20, 4, -0.12, 0.18),
        (0.18, -0.96, -0.28, 0.30, 1.82, 4, 0.16, 0.08),
    ]
    for (x, y, z, r, h, seg, rx, ry) in specs:
        m.cylinder((x, y, z), r, r * 0.55, h, seg, (2, 10), axis="Z", rot=(rx, ry, 0.0))
        m.crystal((x, y, z + h * 0.5 - 0.04), r * 0.82, r * 1.30, 4, (0, 14),
                  rot=(rx, ry, math.pi * 0.25))
        m.torus((x, y, z + h * 0.18), r * 0.86, 0.030, 4, 4, (6, 14), axis="Z")
        m.torus((x, y, z - h * 0.18), r * 0.94, 0.026, 4, 4, (6, 14), axis="Z")
    # Central glyph seam (front and side face).
    m.box((0, -0.55, 0.65), (0.10, 0.05, 2.10), (0, 14))
    m.box((0.54, 0, 0.65), (0.05, 0.10, 2.10), (0, 14))
    m.box((0, 0, 1.98), (0.16, 0.16, 0.16), (0, 14), rot=(0.0, 0.0, math.pi * 0.25))
    # Rubble and broken shards around the base.
    for k in range(6):
        a = 2 * math.pi * k / 6
        m.sphere((math.cos(a) * 1.45, math.sin(a) * 1.30, -1.05),
                 0.20 + 0.05 * (k % 3), 5, 3, (3, 9), noise=0.3, seed=k + 4)
    for k in range(4):
        a = 2 * math.pi * k / 4 + 0.5
        m.crystal((math.cos(a) * 1.05, math.sin(a) * 0.95, 1.35 + 0.2 * (k % 2)),
                  0.075, 0.52, 4, (0, 14), rot=(0.6 * math.sin(a), 0.6 * math.cos(a), 0.0))
    return m


def comet_core():
    """Cryo comet nucleus with crater rings and a streaking ice tail."""
    m = Model("comet_core")
    m.sphere((0, 0, 0), 1.0, 11, 7, (0, 9), noise=0.36, seed=6.7, jitter=0.06,
             scale=(1.05, 1.48, 0.92),
             cells={"top": (1, 9), "side": (0, 9), "bottom": (3, 9)})
    for k in range(10):
        a = 2 * math.pi * k / 10
        phi = 0.55 + (k % 3) * 0.34
        x = math.cos(a) * math.sin(phi) * 0.94
        y = math.sin(a) * math.sin(phi) * 1.30
        z = math.cos(phi) * 0.82
        m.crystal((x, y, z), 0.09 + (k % 3) * 0.03, 0.34 + (k % 4) * 0.10, 3, (7, 9),
                  rot=(0.4 * math.cos(a), 0.4 * math.sin(a), a))
    for (cx, cy, cz, r) in ((0.40, 0.72, 0.50, 0.26), (-0.48, -0.35, 0.52, 0.22),
                            (0.12, -0.88, -0.38, 0.30), (-0.35, 0.62, -0.58, 0.18)):
        m.torus((cx, cy, cz), r, 0.045, 10, 4, (2, 9), axis="Z")
    # Frozen sublimation jets trailing along -Y (game +Z).
    for k in range(7):
        a = 2 * math.pi * k / 7
        ox, oz = math.cos(a) * 0.34, math.sin(a) * 0.28
        m.beam((ox, -1.35, oz), (ox * 2.25, -4.55 - (k % 3) * 0.55, oz * 2.10),
               0.15, 5, (0, 14), r2=0.015)
    for k in range(5):
        a = 2 * math.pi * k / 5 + 0.3
        m.crystal((math.cos(a) * 1.55, 0.15 * (k % 2), math.sin(a) * 1.15),
                  0.07, 0.55, 4, (0, 14), rot=(0.3, 0.0, a))
    return m


# ---------------------------------------------------------------------------
# Projectiles, VFX, trail, pickup, star dome
# ---------------------------------------------------------------------------
def projectile_laser():
    m = Model("projectile_laser")
    m.loft([
        (2.1, 0.05, 0.05, 0.0),
        (1.2, 0.16, 0.16, 0.0),
        (-1.4, 0.18, 0.18, 0.0),
        (-2.1, 0.10, 0.10, 0.0),
    ], (6, 14), cells={"side": (0, 14)}, cap_cells={"front": (6, 14), "back": (0, 14)})
    m.box((0, 0, 0), (0.12, 3.4, 0.12), (6, 14))
    return m


def projectile_plasma():
    """Interceptor needle: very thin high-rate plasma dart with a hot white core."""
    m = Model("projectile_plasma")
    m.loft([
        (2.55, 0.025, 0.025, 0.0),
        (1.65, 0.095, 0.095, 0.0),
        (0.30, 0.130, 0.130, 0.0),
        (-1.45, 0.095, 0.095, 0.0),
        (-2.20, 0.030, 0.030, 0.0),
    ], (0, 14), cells={"side": (0, 14), "top": (6, 14), "bottom": (0, 14)},
        cap_cells={"front": (6, 14), "back": (0, 14)})
    # White-hot axis and two thin stabiliser fins.
    m.box((0, 0.15, 0), (0.055, 4.4, 0.055), (6, 14))
    for side in (-1, 1):
        m.box((side * 0.20, -1.25, 0), (0.16, 1.0, 0.035), (0, 14),
              rot=(0.0, 0.0, 0.22 * side))
    return m


def projectile_kinetic():
    """Fighter tracer: short fat kinetic bolt with a hot ring and rear flare."""
    m = Model("projectile_kinetic")
    m.loft([
        (1.65, 0.06, 0.06, 0.0),
        (1.05, 0.22, 0.22, 0.0),
        (0.10, 0.26, 0.26, 0.0),
        (-0.95, 0.21, 0.21, 0.0),
        (-1.45, 0.10, 0.10, 0.0),
    ], (3, 14), cells={"side": (3, 14), "top": (6, 14), "bottom": (4, 14)},
        cap_cells={"front": (6, 14), "back": (4, 14)})
    m.torus((0, 0.10, 0), 0.24, 0.035, 10, 4, (6, 14), axis="Y")
    m.cylinder((0, -1.45, 0), 0.20, 0.05, 0.55, 8, (4, 14), axis="Y")
    for k in range(4):
        a = math.pi * 0.5 * k + math.pi / 4
        m.box((math.cos(a) * 0.26, -0.85, math.sin(a) * 0.26), (0.26, 0.65, 0.035),
              (3, 14), rot=(0, 0, a))
    return m


def projectile_railgun():
    """Frigate railgun lance: long white-hot spear with segmented energy rings."""
    m = Model("projectile_railgun")
    m.loft([
        (3.55, 0.035, 0.035, 0.0),
        (2.65, 0.11, 0.11, 0.0),
        (1.30, 0.18, 0.18, 0.0),
        (-0.35, 0.16, 0.16, 0.0),
        (-2.30, 0.11, 0.11, 0.0),
        (-3.45, 0.045, 0.045, 0.0),
    ], (0, 14), cells={"side": (0, 14), "top": (6, 14), "bottom": (0, 14)},
        cap_cells={"front": (6, 14), "back": (0, 14)})
    m.box((0, 0.10, 0), (0.075, 6.5, 0.075), (6, 14))
    for y in (1.8, 0.2, -1.4, -2.7):
        m.torus((0, y, 0), 0.23, 0.035, 12, 4, (6, 14), axis="Y")
    for side in (-1, 1):
        m.box((side * 0.30, 0.15, 0), (0.10, 4.6, 0.06), (0, 14))
        m.box((side * 0.42, -1.65, 0), (0.22, 1.2, 0.04), (0, 14),
              rot=(0.0, 0.0, 0.16 * side))
    return m


def projectile_missile():
    m = Model("projectile_missile")
    m.loft([
        (1.2, 0.04, 0.04, 0.0),
        (0.7, 0.18, 0.18, 0.0),
        (-0.7, 0.22, 0.22, 0.0),
        (-1.2, 0.16, 0.16, 0.0),
    ], (4, 14), cells={"top": (6, 14), "side": (4, 14), "bottom": (1, 14)},
        cap_cells={"front": (6, 14), "back": (4, 14)})
    for k in range(4):
        a = math.pi * 0.5 * k + math.pi / 4
        m.box((math.cos(a) * 0.30, -0.85, math.sin(a) * 0.30), (0.55, 0.5, 0.08),
              (4, 14), rot=(0, 0, a))
    m.cylinder((0, -1.28, 0), 0.13, 0.05, 0.5, 6, (6, 14), axis="Y")
    return m


def vfx_sphere():
    m = Model("vfx_sphere")
    m.sphere((0, 0, 0), 1.0, 12, 8, (6, 14))
    return m


def vfx_ring():
    """Triple-axis shockwave cage for explosions and heavy railgun impacts."""
    m = Model("vfx_ring")
    for axis in ("X", "Y", "Z"):
        m.torus((0, 0, 0), 1.0, 0.045, 28, 4, (6, 14), axis=axis)
    return m


def engine_trail():
    m = Model("engine_trail")
    m.loft([
        (3.00, 0.40, 0.40, 0.0),
        (1.10, 0.22, 0.22, 0.0),
        (-1.30, 0.075, 0.075, 0.0),
        (-3.00, 0.014, 0.014, 0.0),
    ], (6, 14), cells={"side": (6, 14)},
        cap_cells={"front": (6, 14), "back": (6, 14)})
    return m


def pickup_crystal():
    m = Model("pickup_crystal")
    m.crystal((0, 0, 0), 0.55, 1.7, 6, (6, 14))
    m.crystal((0, 0, 0), 0.34, 2.2, 6, (6, 14), rot=(0.4, 0.2, 0.3))
    m.torus((0, 0, 0), 0.75, 0.05, 12, 4, (6, 14), axis="Z")
    m.torus((0, 0, 0), 0.75, 0.05, 12, 4, (6, 14), axis="X")
    return m


def star_dome():
    """Deep star field with a dense galactic band, colour temperature variety and bright flares."""
    m = Model("star_dome")
    R = 750.0

    def add_star(center, size, cell, flare=False):
        p = Vector(center)
        up = Vector((0, 0, 1)) if abs(p.normalized().z) < 0.94 else Vector((1, 0, 0))
        tangent = up.cross(p).normalized()
        bitangent = p.normalized().cross(tangent).normalized()
        m.billboard(p, tangent, bitangent, size, cell, inward=-p, cell_uv=True)
        if flare:
            m.billboard(p, tangent, bitangent, size * 1.9, cell, inward=-p, size2=size * 0.30,
                        cell_uv=True)
            m.billboard(p, tangent, bitangent, size * 0.30, cell, inward=-p, size2=size * 1.9,
                        cell_uv=True)

    def pick_cell():
        r = rnd()
        if r < 0.58:
            return (6, 14)  # white
        if r < 0.76:
            return (0, 14)  # cyan
        if r < 0.88:
            return (3, 14)  # gold
        if r < 0.96:
            return (7, 14)  # blue
        if r < 0.985:
            return (8, 14)  # red
        return (5, 14)      # violet

    # Background sphere: Fibonacci distribution.
    n_bg = 520
    for i in range(n_bg):
        t = (i + 0.5) / n_bg
        phi = math.acos(1 - 2 * t)
        theta = math.pi * (1 + math.sqrt(5)) * i
        nx = math.sin(phi) * math.cos(theta)
        ny = math.cos(phi)
        nz = math.sin(phi) * math.sin(theta)
        size = 0.9 + rnd() * 1.9
        if i % 73 == 0:
            size = 3.8 + rnd() * 1.8
        add_star(Vector((nx * R, ny * R, nz * R)), size, pick_cell(), flare=(i % 73 == 0))

    # Dense galactic band around a tilted great circle.
    gn = Vector((0.35, 0.88, 0.32)).normalized()
    gu = Vector((0, 0, 1)).cross(gn).normalized()
    gv = gn.cross(gu).normalized()
    n_band = 420
    for i in range(n_band):
        a = rnd() * math.pi * 2
        lat = (rnd() - 0.5) * 0.17 * R
        p = (gu * math.cos(a) + gv * math.sin(a)) * R + gn * lat
        size = 0.8 + rnd() * 1.6
        if i % 53 == 0:
            size = 3.4 + rnd() * 1.6
        add_star(p, size, pick_cell(), flare=(i % 53 == 0))

    # Colourful cluster knots inside the band.
    for k in range(8):
        a = math.pi * 2 * k / 8 + 0.37
        base = (gu * math.cos(a) + gv * math.sin(a)) * R
        for j in range(18):
            off = gu * ((rnd() - 0.5) * 180) + gv * ((rnd() - 0.5) * 120) + gn * ((rnd() - 0.5) * 90)
            add_star(base + off, 1.0 + rnd() * 2.8, pick_cell())
    return m


def sky_planets():
    """Smooth distant ice/red worlds, their rings and the giant's moons."""
    m = Model("sky_planets")
    C = Vector((200.0, 620.0, 100.0))
    I = Vector((470.0, 430.0, -70.0))
    D = Vector((120.0, -560.0, 250.0))

    # Ice world: high-resolution smooth sphere with subtle latitude bands.
    m.uv_sphere(I, 55.0, 40, 20, (4, 8), cells_by_row=[
        (4, 8), (6, 8), (0, 8), (1, 8), (2, 8), (1, 8), (4, 8),
    ])
    m.planet_ring(I, 69.0, 81.0, 96, (6, 8), rot=(0.25, 0.0, -0.18))

    # Red desert world.
    m.uv_sphere(D, 43.0, 36, 18, (2, 10), cells_by_row=[
        (4, 10), (3, 10), (2, 10), (0, 10), (2, 10), (3, 10), (4, 10),
    ])

    # Small moons with smooth silhouettes.
    for pos, r, cell in (
        ((C.x + 158, C.y + 70, C.z + 38), 16.0, (5, 8)),
        ((C.x + 196, C.y - 96, C.z - 26), 8.0, (1, 8)),
        ((D.x - 82, D.y + 38, D.z - 16), 7.0, (4, 9)),
    ):
        m.uv_sphere(pos, r, 16, 8, cell)
    return m


def sky_planet_giant():
    """Smooth textured gas giant (equirectangular UVs; texture: planet_giant.png)."""
    m = Model("sky_planet_giant")
    C = Vector((200.0, 620.0, 100.0))
    m.uv_sphere(C, 92.0, 64, 32, (4, 8), texture=True)
    return m


def sky_planet_rings():
    """Transparent tilted ring system (texture: planet_rings.png)."""
    m = Model("sky_planet_rings")
    C = Vector((200.0, 620.0, 100.0))
    m.planet_ring(C, 100.0, 230.0, 160, (3, 14),
                  rot=(0.46, 0.10, 0.22), texture=True)
    return m


def sky_nebula_sphere():
    """Seamless equirectangular nebula dome (texture: nebula_soft.png)."""
    m = Model("sky_nebula_sphere")
    m.uv_sphere((0, 0, 0), 900.0, 64, 32, (5, 14), texture=True)
    return m


def sky_sun():
    """A bright distant sun with a gold corona and a stylised 3D flare."""
    m = Model("sky_sun")
    # Game (550, 220, -380), just inside the 750 m star shell.
    S = Vector((550.0, 380.0, 220.0))
    m.sphere(S, 24.0, 14, 8, (6, 14),
             cells={"top": (3, 14), "side": (6, 14), "bottom": (3, 14)})
    m.torus((S.x, S.y, S.z), 34.0, 1.4, 36, 5, (3, 14), axis="Z",
            cells={"side": (3, 14)})
    m.box((S.x, S.y, S.z), (130.0, 1.4, 1.4), (3, 14), rot=(0.0, 0.1, 0.0))
    m.box((S.x, S.y, S.z), (1.4, 1.4, 130.0), (6, 14), rot=(0.1, 0.0, 0.0))
    m.box((S.x, S.y, S.z), (1.4, 130.0, 1.4), (0, 14), rot=(0.0, 0.2, 0.0))
    return m


def sky_nebula():
    """Soft translucent nebula wisps along the galactic band (emissive material, low tint alpha)."""
    m = Model("sky_nebula")
    R = 735.0
    gn = Vector((0.35, 0.88, 0.32)).normalized()
    gu = Vector((0, 0, 1)).cross(gn).normalized()
    gv = gn.cross(gu).normalized()
    cells = [(0, 14), (5, 14), (7, 14), (6, 14), (3, 14)]
    for cluster in range(7):
        a = math.pi * 2 * cluster / 7 + 0.21
        center = (gu * math.cos(a) + gv * math.sin(a)) * R
        for j in range(10):
            off = gu * ((rnd() - 0.5) * 180) + gv * ((rnd() - 0.5) * 120) + gn * ((rnd() - 0.5) * 90)
            p = center + off
            p = p.normalized() * R
            up = Vector((0, 0, 1)) if abs(p.normalized().z) < 0.94 else Vector((1, 0, 0))
            tangent = up.cross(p).normalized()
            bitangent = p.normalized().cross(tangent).normalized()
            # Rotate the quad slightly around its normal for organic overlap.
            rot = rnd() * math.pi
            tr = tangent * math.cos(rot) + bitangent * math.sin(rot)
            br = -tangent * math.sin(rot) + bitangent * math.cos(rot)
            s1 = 18.0 + rnd() * 38.0
            s2 = 10.0 + rnd() * 20.0
            m.billboard(p, tr, br, s1, cells[(cluster + j) % len(cells)], inward=-p, size2=s2, uv=True)
    return m


def tier_wings_t2():
    m = Model("tier_wings_t2")
    for mir in (False, True):
        m.wing(2.45, 4.35, 0.30, -2.20, 0.80, -2.60, 0.32, 0.16, (0, 8),
               dihedral=0.06, mirror=mir,
               cells={"top": (4, 8), "bottom": (2, 8), "edge": (1, 8), "tip": (3, 8)})
        m.box((3.55, -1.10, 0.40), (0.18, 1.0, 0.16), (6, 8))
    return m


def tier_arms_t3():
    m = Model("tier_arms_t3")
    for mir in (False, True):
        x = -2.65 if mir else 2.65
        m.box((x, 0.10, -0.20), (0.32, 2.4, 0.32), (1, 8),
              cells={"top": (4, 8), "bottom": (2, 8)})
        m.cylinder((x, 1.40, -0.20), 0.19, 0.12, 0.7, 8, (2, 8), axis="Y")
        m.cylinder((x, 1.80, -0.20), 0.15, 0.05, 0.16, 8, (6, 8), axis="Y")
    m.box((0, 0.20, 0.80), (0.55, 1.7, 0.22), (1, 8),
          cells={"top": (4, 8), "bottom": (2, 8)})
    m.box((0, 1.05, 0.93), (0.30, 0.25, 0.10), (6, 8))
    return m


def tier_thrusters_t4():
    m = Model("tier_thrusters_t4")
    for x in (-1.25, 1.25):
        m.cylinder((x, -2.15, 0.35), 0.52, 0.65, 1.7, 10, (1, 8), axis="Y")
        m.cylinder((x, -3.05, 0.35), 0.58, 0.28, 0.12, 10, (6, 8), axis="Y")
        m.box((x, -2.2, 0.85), (0.35, 1.2, 0.18), (4, 8))
    return m


def tier_core_t5():
    m = Model("tier_core_t5")
    m.box((0, -0.55, 0.64), (0.42, 2.5, 0.16), (6, 14))
    m.box((0, -0.55, 0.74), (0.16, 2.1, 0.08), (0, 14))
    for x in (-3.45, 3.45):
        m.box((x, 1.45, 0.22), (0.16, 1.25, 0.16), (6, 14))
        m.sphere((x, 2.10, 0.22), 0.15, 6, 3, (6, 14))
    m.torus((0, -2.2, 0.35), 1.3, 0.08, 14, 4, (6, 14), axis="Y")
    return m


MODELS = [
    ship_wasp, ship_phantom, ship_falcon, ship_raptor, ship_bastion, ship_aegis,
    ship_drone, ship_kamikaze, ship_freighter,
    dreadnought_hull, dreadnought_gen, dreadnought_turret, dreadnought_reactor,
    asteroid_01, asteroid_02, asteroid_03, asteroid_04, asteroid_05, asteroid_hollow,
    # station_core and the crate_* models come from tools/gen_props.js (Node, no Blender needed)
    beacon, ring_gate,
    hangar_bay, hangar_holo,
    crystal_spire, mining_rig, derelict_hull, jump_gate, monolith, comet_core,
    projectile_laser, projectile_plasma, projectile_kinetic, projectile_railgun,
    projectile_missile, vfx_sphere, vfx_ring, engine_trail, pickup_crystal,
    star_dome, sky_planets, sky_planet_giant, sky_planet_rings, sky_nebula_sphere, sky_sun,
    tier_wings_t2, tier_arms_t3, tier_thrusters_t4, tier_core_t5,
]


# ---------------------------------------------------------------------------
# Preview sheets
# ---------------------------------------------------------------------------
def make_previews(built):
    """Arrange every model on a normalized grid and render two Workbench sheets."""
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    scene = bpy.context.scene
    # Remove camera/lights that might exist.
    for o in list(scene.objects):
        if o.type in {"CAMERA", "LIGHT"}:
            bpy.data.objects.remove(o, do_unlink=True)

    groups = {
        "ships": [o for o in built if o.name.startswith("ship_") or o.name in
                  {"drone", "kamikaze", "freighter"}],
        "environment": [o for o in built if not (o.name.startswith("ship_") or o.name.startswith("sky_") or o.name in
                        {"drone", "kamikaze", "freighter"})],
    }
    for sheet_name, objs in groups.items():
        # Detach from any previous preview arrangement.
        for o in built:
            o.hide_render = True
        cols = 5 if sheet_name == "ships" else 6
        rows = math.ceil(len(objs) / cols)
        cell_w = 4.2
        cell_h = 4.2
        for i, o in enumerate(objs):
            o.hide_render = False
            # Fit object into a 3.2 unit cell using its local bounds.
            bb = [Vector(c) for c in o.bound_box]
            mn = Vector((min(v.x for v in bb), min(v.y for v in bb), min(v.z for v in bb)))
            mx = Vector((max(v.x for v in bb), max(v.y for v in bb), max(v.z for v in bb)))
            size = max(mx.x - mn.x, mx.y - mn.y, mx.z - mn.z, 0.001)
            s = 3.0 / size
            o.scale = (s, s, s)
            cx = (i % cols - (cols - 1) * 0.5) * cell_w
            cy = ((rows - 1) * 0.5 - i // cols) * cell_h
            o.location = (cx, cy, 0.0)
            o.rotation_euler = (math.radians(24), 0.0, math.radians(-35))
        # Camera: orthographic looking at the grid.
        res_x = 1800
        res_y = 700 if sheet_name == "ships" else 900
        scene.render.resolution_x = res_x
        scene.render.resolution_y = res_y
        cam_data = bpy.data.cameras.new("PreviewCam_" + sheet_name)
        cam = bpy.data.objects.new("PreviewCam_" + sheet_name, cam_data)
        scene.collection.objects.link(cam)
        cam_data.type = "ORTHO"
        cam_data.ortho_scale = max(cols * cell_w, rows * cell_h * res_x / res_y) * 1.12
        target = Vector((0, 0, 0))
        cam.location = Vector((0, 0, 30))
        cam.rotation_euler = (0, 0, 0)
        scene.camera = cam
        scene.render.engine = "BLENDER_WORKBENCH"
        scene.display.shading.light = "STUDIO"
        scene.display.shading.studio_light = "paint.sl"
        scene.display.shading.color_type = "VERTEX"
        scene.display.shading.show_shadows = True
        scene.display.shading.show_cavity = True
        scene.display.shading.cavity_type = "WORLD"
        scene.display.shading.curvature_ridge_factor = 1.2
        scene.display.shading.curvature_valley_factor = 1.0
        scene.display.shading.background_type = "VIEWPORT"
        scene.display.shading.background_color = (0.035, 0.045, 0.075)
        scene.render.film_transparent = False
        scene.render.image_settings.file_format = "JPEG"
        scene.render.image_settings.quality = 86
        scene.render.filepath = os.path.join(PREVIEW_DIR, "models_" + sheet_name + ".jpg")
        bpy.ops.render.render(write_still=True)
        scene.collection.objects.unlink(cam)
        print("PREVIEW", scene.render.filepath)
    # Ship close-up sheet from a gameplay-like three-quarter angle.
    for o in built:
        o.hide_render = True
    ship_keys = ["ship_wasp", "ship_phantom", "ship_falcon", "ship_raptor", "ship_bastion", "ship_aegis"]
    objs = [bpy.data.objects[k] for k in ship_keys]
    cols = 3
    rows = 2
    for i, o in enumerate(objs):
        o.hide_render = False
        bb = [Vector(c) for c in o.bound_box]
        mn = Vector((min(v.x for v in bb), min(v.y for v in bb), min(v.z for v in bb)))
        mx = Vector((max(v.x for v in bb), max(v.y for v in bb), max(v.z for v in bb)))
        size = max(mx.x - mn.x, mx.y - mn.y, mx.z - mn.z, 0.001)
        s = 5.0 / size
        o.scale = (s, s, s)
        o.location = ((i % cols - 1.0) * 6.0, (0.5 - i // cols) * 5.0, 0.0)
        o.rotation_euler = (0.0, 0.0, math.radians(30))
    cam_data = bpy.data.cameras.new("PreviewCam_hero")
    cam = bpy.data.objects.new("PreviewCam_hero", cam_data)
    scene.collection.objects.link(cam)
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 21.5
    cam.location = (0, -18, 26)
    target = Vector((0, 0, 0))
    d = target - cam.location
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    scene.render.resolution_x = 1800
    scene.render.resolution_y = 1200
    scene.render.image_settings.file_format = "JPEG"
    scene.render.image_settings.quality = 86
    scene.render.filepath = os.path.join(PREVIEW_DIR, "models_hero.jpg")
    bpy.ops.render.render(write_still=True)
    print("PREVIEW", scene.render.filepath)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    # Headless runs start from factory settings. The MCP session keeps Blender
    # alive (its socket server must survive), so clear objects in place instead
    # of resetting the whole application.
    if os.environ.get("VOID_KEEP_SCENE") == "1":
        for obj in list(bpy.data.objects):
            bpy.data.objects.remove(obj, do_unlink=True)
    else:
        bpy.ops.wm.read_factory_settings(use_empty=True)
    built = []
    names = []
    for fn in MODELS:
        model = fn()
        if model is None:
            continue
        name = export_model(model)
        names.append(name)
        # export_model removes the object, so keep a preview copy.
        obj = _build_object(model, None)
        obj.hide_render = True
        built.append(obj)
    print("GENERATED", len(names), "models:", ", ".join(names))
    if os.environ.get("VOID_NO_PREVIEWS") != "1":
        make_previews(built)


if __name__ == "__main__":
    main()
