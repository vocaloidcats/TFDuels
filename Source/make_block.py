"""Writes block.glb: a W x D m block, H m thick, top face at height 0. 
Usage: make_block.py out.glb top|sides [W D H]
Two files because the mod cooker breaks the second material slot of a mesh. "sides" has the bottom too."""
import json, struct, sys
out = sys.argv[1]
W, D, H = (float(a) for a in sys.argv[3:6]) if len(sys.argv) >= 6 else (40.0, 40.0, 5.0)
TILE = 4.0  # metres per texture repeat
x, z = W / 2, D / 2
# (normal, u axis, v axis, centre, half-u, half-v); u cross v == normal, so winding is CCW from outside
faces = [((0,1,0),(1,0,0),(0,0,-1),(0,0,0),x,z), ((0,-1,0),(1,0,0),(0,0,1),(0,-H,0),x,z),
         ((1,0,0),(0,0,-1),(0,1,0),(x,-H/2,0),z,H/2), ((-1,0,0),(0,0,1),(0,1,0),(-x,-H/2,0),z,H/2),
         ((0,0,1),(1,0,0),(0,1,0),(0,-H/2,z),x,H/2), ((0,0,-1),(-1,0,0),(0,1,0),(0,-H/2,-z),x,H/2)]
faces = faces[:1] if sys.argv[2] == "top" else faces[1:]
pos, nrm, uv, idx = [], [], [], []
for n, u, v, c, hu, hv in faces:
    cross = (u[1]*v[2]-u[2]*v[1], u[2]*v[0]-u[0]*v[2], u[0]*v[1]-u[1]*v[0])
    assert cross == n, (n, cross)
    b = len(pos)
    for su, sv in ((-1,-1),(1,-1),(1,1),(-1,1)):
        pos.append(tuple(c[i] + u[i]*su*hu + v[i]*sv*hv for i in range(3)))
        nrm.append(n)
        uv.append(((su+1)*hu/TILE, (1-sv)*hv/TILE))
    idx += [b, b+1, b+2, b, b+2, b+3]
pack = lambda rows: b"".join(struct.pack("<%df" % len(r), *r) for r in rows)
parts = [pack(pos), pack(nrm), pack(uv), struct.pack("<%dH" % len(idx), *idx)]
views, off = [], 0
for i, p in enumerate(parts):
    views.append({"buffer": 0, "byteOffset": off, "byteLength": len(p), "target": 34963 if i == 3 else 34962}); off += len(p)
blob = b"".join(parts); blob += b"\0" * (-len(blob) % 4)
acc = [{"bufferView": 0, "componentType": 5126, "count": len(pos), "type": "VEC3",
        "min": [min(p[i] for p in pos) for i in range(3)], "max": [max(p[i] for p in pos) for i in range(3)]},
       {"bufferView": 1, "componentType": 5126, "count": len(pos), "type": "VEC3"},
       {"bufferView": 2, "componentType": 5126, "count": len(pos), "type": "VEC2"},
       {"bufferView": 3, "componentType": 5123, "count": len(idx), "type": "SCALAR"}]
g = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": "Block"}],
     "materials": [{"name": "Block"}],
     "meshes": [{"name": "Block", "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3, "material": 0}]}],
     "buffers": [{"byteLength": len(blob)}], "bufferViews": views, "accessors": acc}
j = json.dumps(g).encode(); j += b" " * (-len(j) % 4)
with open(out, "wb") as f:
    f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(j) + len(blob)))
    f.write(struct.pack("<I4s", len(j), b"JSON") + j + struct.pack("<I4s", len(blob), b"BIN\0") + blob)
print("block bounds (m):", acc[0]["min"], acc[0]["max"])