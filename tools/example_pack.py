"""Builds packs/example-pack.zip: an original skinned bird, animation and synth sounds (MIT)."""
import io, json, math, random, struct, wave, zipfile
from pathlib import Path

def mesh():
    pos, col, joint, weight, idx = [], [], [], [], []
    def tri(points, color, joints):
        for p, j in zip(points, joints):
            idx.append(len(pos)); pos.append(p); col.append(color)
            joint.append((j, 0, 0, 0)); weight.append((1.0, 0.0, 0.0, 0.0))
    body, edge, head = (0.10, 0.85, 0.45, 0.95), (0.70, 1.0, 0.85, 0.8), (1.0, 0.80, 0.25, 1.0)
    nose, tail, top, low = (0, 0, .55), (0, 0, -.55), (0, .16, .05), (0, -.12, .05)
    for side in (-1, 1):
        flank = (side * .15, 0, .05)
        for a, b in ((nose, top), (top, tail), (tail, low), (low, nose)):
            tri([a, flank, b], body, [0, 0, 0])
        j = 1 if side < 0 else 2
        root_a, root_b = (side * .12, .02, .22), (side * .12, .02, -.20)
        for n in range(5):  # separate primary feathers
            tip = (side * (1.15 - n * .12), .12 - n * .02, .10 - n * .20)
            back = (side * (.62 - n * .05), .03, -.08 - n * .11)
            tri([root_a, tip, back], edge if n % 2 else body, [0, j, j])
            tri([root_a, back, root_b], body, [0, j, 0])
        tri([(0, .02, -.45), (side * .28, 0, -.85), (0, 0, -.62)], edge, [0, 0, 0])
    tri([(-.06, .03, .50), (0, -.02, .72), (.06, .03, .50)], head, [0, 0, 0])
    return pos, col, joint, weight, idx

def glb():
    pos, col, joint, weight, idx = mesh()
    blob, views, accessors = bytearray(), [], []
    def add(fmt, rows, kind, component, extra=None):
        while len(blob) % 4: blob.append(0)
        start = len(blob)
        for row in rows: blob.extend(struct.pack("<" + fmt, *row))
        views.append({"buffer": 0, "byteOffset": start, "byteLength": len(blob) - start})
        accessors.append({"bufferView": len(views) - 1, "componentType": component, "count": len(rows), "type": kind, **(extra or {})})
        return len(accessors) - 1
    p = add("3f", pos, "VEC3", 5126, {"min": [min(v[i] for v in pos) for i in range(3)], "max": [max(v[i] for v in pos) for i in range(3)]})
    c = add("4f", col, "VEC4", 5126)
    j = add("4H", joint, "VEC4", 5123)
    w = add("4f", weight, "VEC4", 5126)
    ix = add("H", [(i,) for i in idx], "SCALAR", 5123)
    identity = (1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
    inverse = add("16f", [identity] * 3, "MAT4", 5126)
    times = [0, .09, .18, .27, .36]
    time = add("f", [(t,) for t in times], "SCALAR", 5126, {"min": [0], "max": [.36]})
    samplers, channels = [], []
    for node, sign in ((3, -1), (4, 1)):
        quats = [(0, 0, math.sin(sign * a / 2), math.cos(a / 2)) for a in (0, .65, 0, -.55, 0)]
        out = add("4f", quats, "VEC4", 5126)
        samplers.append({"input": time, "output": out, "interpolation": "LINEAR"})
        channels.append({"sampler": len(samplers) - 1, "target": {"node": node, "path": "rotation"}})
    doc = {"asset": {"version": "2.0", "generator": "AimBridge example"}, "scene": 0,
        "scenes": [{"nodes": [0, 1]}],
        "nodes": [{"name": "Bird", "mesh": 0, "skin": 0}, {"name": "Armature", "children": [2]},
            {"name": "root", "children": [3, 4]}, {"name": "wing_l"}, {"name": "wing_r"}],
        "skins": [{"joints": [2, 3, 4], "inverseBindMatrices": inverse}],
        "materials": [{"doubleSided": True, "alphaMode": "BLEND", "emissiveFactor": [0.05, 0.35, 0.2],
            "pbrMetallicRoughness": {"metallicFactor": 0, "roughnessFactor": 0.6}}],
        "meshes": [{"primitives": [{"attributes": {"POSITION": p, "COLOR_0": c, "JOINTS_0": j, "WEIGHTS_0": w}, "indices": ix, "material": 0}]}],
        "animations": [{"name": "fly", "samplers": samplers, "channels": channels}],
        "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    text = json.dumps(doc).encode()
    text += b" " * (-len(text) % 4)
    blob += b"\0" * (-len(blob) % 4)
    total = 12 + 8 + len(text) + 8 + len(blob)
    return struct.pack("<III", 0x46546C67, 2, total) + struct.pack("<II", len(text), 0x4E4F534A) + text + struct.pack("<II", len(blob), 0x004E4942) + bytes(blob)

def sound(seconds, start, end, noise, flutter=0, loop=False):
    rng, rate, phase = random.Random(int(start)), 22050, 0.0
    frames = int(rate * seconds)
    data = bytearray()
    for i in range(frames):
        t = i / frames
        phase += math.tau * (start + (end - start) * t) / rate
        v = math.sin(phase) * (1 - noise) + rng.uniform(-1, 1) * noise
        if flutter: v *= max(0, math.sin(math.tau * flutter * i / rate)) ** 2
        v *= min(1, t * 30, (1 - t) * 30) if loop else min(1, i / 100) * (1 - t) ** 1.5
        data += struct.pack("<h", int(v * 9000))
    out = io.BytesIO()
    with wave.open(out, "wb") as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(rate); f.writeframes(bytes(data))
    return out.getvalue()

sounds = {"cast": sound(.35, 500, 1400, .05), "fly": sound(.5, 900, 900, .5, 12, True),
    "charge": sound(.3, 700, 1900, .02), "burst": sound(.5, 1500, 200, .55)}
manifest = {"format": "aimbridge-pack/1", "id": "aimbridge-example", "name": "AimBridge 示例包", "version": "1.0.0",
    "author": "AimBridge", "source": "tools/example_pack.py 生成的原创内容", "license": "MIT",
    "skills": {"kite": {"model": "kite/bird.glb", "sounds": {k: f"kite/{k}.wav" for k in sounds},
        "params": {"scale": 1.0}, "burst": "#7dffc0"}}}
path = Path(__file__).resolve().parents[1] / "packs/example-pack.zip"
with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
    z.writestr("pack.json", json.dumps(manifest, ensure_ascii=False, indent=2))
    z.writestr("kite/bird.glb", glb())
    for name, data in sounds.items(): z.writestr(f"kite/{name}.wav", data)
print(path)
