"""Dựng cuộn băng, hộp băng, kệ và tường bằng 3D rồi render ra ảnh cho demo (cách của DEsk).

~/.local/opt/blender/blender -b --factory-startup -P render_assets.py -- desk|wall|all [--quick]

Đơn vị: 1 = 1 cm. Một ngọn đèn bàn ấm chiếu mọi thứ. Ảnh ra ở 2x trong render/,
toạ độ từng thứ trên màn hình (px logic, cửa sổ 1000 x 780) ghi vào render/layout.js.
Cần chạy make_labels.py trước để có tex/label_*.png, tex/spine_*.png.
"""
import json
import math
import os
import sys

import bmesh
import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "render")
ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
WHAT = ARGV[0] if ARGV else "all"
QUICK = "--quick" in ARGV
CASES_ONLY = "--cases" in ARGV   # chỉ render lại ảnh hộp cắt rời (case*.png)
# --only=w_capShelf,shoe : chỉ render các ảnh có tên bắt đầu bằng một trong các tiền tố (layout vẫn ghi đủ)
ONLY = next((a[7:].split(",") for a in ARGV if a.startswith("--only=")), None)
W, H, SCALE = 1000, 780, 2
N_TAPES = 7      # số ô trên kệ
N_ART = 12       # số cuộn có ảnh riêng: 7 cuộn kệ + 5 cuộn hộp giày (BANDS trong make_labels.py)
LAYOUT = {}
# --wide: also render the empty room plates (desk_bg, wall_bg) wider, as *_wide.png, for windows
# wider than 1000x780. The cameras are orthographic, so widening the frame and the ortho scale by
# the same factor leaves the middle 1000 px identical to the normal plate; the room carries on
# WIDE_EXT logical px past each side (wall and desk are made big enough to fill it).
# --spill: re-render only the sprites whose crop was cut at the 1000 px frame, with the crop let out
# sideways (up to WIDE_EXT) through the widened camera; layout.js then gets their full rects (x may be
# negative). The stage shows them whole on top of the wide plates. Implies the wide wall and desk.
SPILL = "--spill" in ARGV
WIDE_PLATES = "--wide" in ARGV           # only then are desk_bg_wide / wall_bg_wide (re)rendered
WIDE = WIDE_PLATES or SPILL              # wide wall, desk and mirrored wood
# after rendering the plates run make_wide_plates.py, which makes their seams with the stage exact
WIDE_EXT = 400
WIDE_NAMES = ("desk_bg", "wall_bg")

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
SC = bpy.context.scene
COLL = SC.collection


# ---------------------------------------------------------------- render setup
def setup_render():
    r = SC.render
    r.engine = "CYCLES"
    r.resolution_x, r.resolution_y = W * SCALE, H * SCALE
    r.resolution_percentage = 100
    r.film_transparent = True
    r.image_settings.file_format = "PNG"
    r.image_settings.color_mode = "RGBA"
    c = SC.cycles
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        for kind in ("OPTIX", "CUDA"):
            try:
                prefs.compute_device_type = kind
                prefs.get_devices()
                if any(d.type == kind for d in prefs.devices):
                    for d in prefs.devices:
                        d.use = d.type == kind
                    c.device = "GPU"
                    break
            except TypeError:
                continue
    except Exception as e:  # noqa: BLE001
        print("GPU off:", e)
    c.samples = 48 if QUICK else 256
    c.use_denoising = True
    c.max_bounces = 8
    c.transmission_bounces = 8
    SC.view_settings.view_transform = "AgX"
    try:
        SC.view_settings.look = "AgX - Medium High Contrast"
    except TypeError:
        try:
            SC.view_settings.look = "Medium High Contrast"
        except TypeError:
            pass
    world = bpy.data.worlds.new("room")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.05, 0.035, 0.024, 1)
    bg.inputs["Strength"].default_value = 0.35
    SC.world = world


# ---------------------------------------------------------------- materials
MATS = {}


def principled(name, base, rough=0.5, spec=0.5, metal=0.0, coat=0.0, trans=0.0, ior=1.5, alpha=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*base, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Specular IOR Level"].default_value = spec
    b.inputs["Metallic"].default_value = metal
    b.inputs["Coat Weight"].default_value = coat
    b.inputs["Transmission Weight"].default_value = trans
    b.inputs["IOR"].default_value = ior
    b.inputs["Alpha"].default_value = alpha
    MATS[name] = m
    return m


def node(m, kind, **inputs):
    n = m.node_tree.nodes.new(kind)
    for k, v in inputs.items():
        n.inputs[k].default_value = v
    return n


def link(m, a, b):
    m.node_tree.links.new(a, b)


def bump(m, height_socket, strength, distance):
    b = m.node_tree.nodes["Principled BSDF"]
    bp = node(m, "ShaderNodeBump", Strength=strength, Distance=distance)
    link(m, height_socket, bp.inputs["Height"])
    link(m, bp.outputs["Normal"], b.inputs["Normal"])
    return bp


def noise(m, scale, detail=4.0, rough=0.6, coord="Object"):
    tc = m.node_tree.nodes.new("ShaderNodeTexCoord")
    nz = node(m, "ShaderNodeTexNoise", Scale=scale, Detail=detail, Roughness=rough)
    link(m, tc.outputs[coord], nz.inputs["Vector"])
    return nz


def lin(c):
    """sRGB 0..255 sang tuyến tính."""
    def f(v):
        v /= 255
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    return tuple(f(x) for x in c)


def tex(m, path, plane="xy", noncolor=False):
    """Node ảnh theo toạ độ Generated của vật (0..1 theo khung bao), mặt phẳng xy hoặc xz; chưa nối vào đâu."""
    im = bpy.data.images.load(path, check_existing=True)
    if noncolor:
        im.colorspace_settings.name = "Non-Color"
    tc = m.node_tree.nodes.new("ShaderNodeTexCoord")
    sep = m.node_tree.nodes.new("ShaderNodeSeparateXYZ")
    com = m.node_tree.nodes.new("ShaderNodeCombineXYZ")
    link(m, tc.outputs["Generated"], sep.inputs[0])
    link(m, sep.outputs["X"], com.inputs["X"])
    link(m, sep.outputs["Y" if plane == "xy" else "Z"], com.inputs["Y"])
    tx = m.node_tree.nodes.new("ShaderNodeTexImage")
    tx.image = im
    tx.extension = "EXTEND"
    tx.interpolation = "Cubic"
    link(m, com.outputs[0], tx.inputs["Vector"])
    return tx


def math_node(m, op, a, b):
    n = m.node_tree.nodes.new("ShaderNodeMath")
    n.operation = op
    for k, v in enumerate((a, b)):
        if isinstance(v, (int, float)):
            n.inputs[k].default_value = v
        else:
            link(m, v, n.inputs[k])
    return n.outputs[0]


def rough_from(m, socket, lo, hi):
    """Roughness = lo + (hi - lo) * socket."""
    b = m.node_tree.nodes["Principled BSDF"]
    link(m, math_node(m, "ADD", math_node(m, "MULTIPLY", socket, hi - lo), lo), b.inputs["Roughness"])


def overlay_colour(m, fac_socket, colour):
    """Trộn màu nền hiện có của vật về phía colour theo fac (bụi bám)."""
    b = m.node_tree.nodes["Principled BSDF"]
    inp = b.inputs["Base Color"]
    mix = node(m, "ShaderNodeMix")
    mix.data_type = "RGBA"
    if inp.links:
        src = inp.links[0].from_socket
        m.node_tree.links.remove(inp.links[0])
        link(m, src, mix.inputs["A"])
    else:
        mix.inputs["A"].default_value = inp.default_value[:]
    mix.inputs["B"].default_value = (*colour, 1)
    link(m, fac_socket, mix.inputs["Factor"])
    link(m, mix.outputs["Result"], inp)


def wood_mat(name, scale, offset, dust=0.0):
    """Gỗ từ tex/desk_*.png, chiếu kiểu hộp theo toạ độ vật (cm) để mặt nào cũng có vân."""
    m = principled(name, (1, 1, 1), rough=0.4, spec=0.5, coat=0.25)
    tc = m.node_tree.nodes.new("ShaderNodeTexCoord")
    mp = node(m, "ShaderNodeMapping")
    mp.inputs["Scale"].default_value = scale
    mp.inputs["Location"].default_value = offset
    link(m, tc.outputs["Object"], mp.inputs["Vector"])
    # mặt hướng lên lấy (x, y), mặt đứng lấy (x, z): vân luôn chạy theo trục x
    sep = m.node_tree.nodes.new("ShaderNodeSeparateXYZ")
    link(m, mp.outputs[0], sep.inputs[0])
    geo = m.node_tree.nodes.new("ShaderNodeNewGeometry")
    gsep = m.node_tree.nodes.new("ShaderNodeSeparateXYZ")
    link(m, geo.outputs["Normal"], gsep.inputs[0])
    is_up = math_node(m, "GREATER_THAN", math_node(m, "ABSOLUTE", gsep.outputs["Z"], 0), 0.5)
    vmix = node(m, "ShaderNodeMix")
    vmix.data_type = "FLOAT"
    link(m, is_up, vmix.inputs["Factor"])
    link(m, sep.outputs["Z"], vmix.inputs["A"])
    link(m, sep.outputs["Y"], vmix.inputs["B"])
    uv = m.node_tree.nodes.new("ShaderNodeCombineXYZ")
    link(m, sep.outputs["X"], uv.inputs["X"])
    link(m, vmix.outputs["Result"], uv.inputs["Y"])
    b = m.node_tree.nodes["Principled BSDF"]
    out = {}
    for key, f, nc in (("alb", "desk_albedo.png", False), ("rough", "desk_rough.png", True)):
        im = bpy.data.images.load(os.path.join(HERE, "tex", f), check_existing=True)
        if nc:
            im.colorspace_settings.name = "Non-Color"
        tx = m.node_tree.nodes.new("ShaderNodeTexImage")
        tx.image = im
        # the wide plates see past the one 24 cm tile: mirror it there so the grain carries on
        # without a seam (the middle stays inside the first tile, so it is unchanged)
        tx.extension = "MIRROR" if WIDE else "REPEAT"
        link(m, uv.outputs[0], tx.inputs["Vector"])
        out[key] = tx
    link(m, out["alb"].outputs["Color"], b.inputs["Base Color"])
    link(m, out["rough"].outputs["Color"], b.inputs["Roughness"])
    bump(m, out["rough"].outputs["Color"], 0.08, 0.004)
    if dust:
        # bụi chỉ đọng trên mặt hướng lên
        geo = m.node_tree.nodes.new("ShaderNodeNewGeometry")
        sep = m.node_tree.nodes.new("ShaderNodeSeparateXYZ")
        link(m, geo.outputs["Normal"], sep.inputs[0])
        up = math_node(m, "GREATER_THAN", sep.outputs["Z"], 0.6)
        nz = noise(m, 90, 4, 0.8)
        speck = m.node_tree.nodes.new("ShaderNodeMapRange")
        speck.inputs["From Min"].default_value = 0.58
        speck.inputs["From Max"].default_value = 0.72
        link(m, nz.outputs[0], speck.inputs["Value"])
        fac = math_node(m, "MULTIPLY", math_node(m, "ADD", math_node(m, "MULTIPLY", speck.outputs[0], 0.6), 0.07 * dust), up)
        overlay_colour(m, fac, lin((150, 140, 128)))
    return m


def image_tex(m, path, plane="xy", alpha=False, noncolor=False):
    """Ảnh phủ theo toạ độ Generated của vật (0..1 theo khung bao), mặt phẳng xy hoặc xz."""
    im = bpy.data.images.load(path, check_existing=True)
    if noncolor:
        im.colorspace_settings.name = "Non-Color"
    tc = m.node_tree.nodes.new("ShaderNodeTexCoord")
    sep = m.node_tree.nodes.new("ShaderNodeSeparateXYZ")
    com = m.node_tree.nodes.new("ShaderNodeCombineXYZ")
    link(m, tc.outputs["Generated"], sep.inputs[0])
    link(m, sep.outputs["X"], com.inputs["X"])
    link(m, sep.outputs["Y" if plane == "xy" else "Z"], com.inputs["Y"])
    tx = m.node_tree.nodes.new("ShaderNodeTexImage")
    tx.image = im
    tx.extension = "CLIP"
    tx.interpolation = "Cubic"
    link(m, com.outputs[0], tx.inputs["Vector"])
    b = m.node_tree.nodes["Principled BSDF"]
    link(m, tx.outputs["Color"], b.inputs["Base Color"])
    if alpha:
        link(m, tx.outputs["Alpha"], b.inputs["Alpha"])
    return tx


def make_materials():
    # nhựa đen vỏ băng: bóng vừa, vân khuôn đúc li ti, chỗ trầy thì nhám hơn
    m = principled("shell", lin((14, 13, 15)), rough=0.3, spec=0.55)
    nz = noise(m, 60, 6, 0.7)
    bump(m, nz.outputs[0], 0.18, 0.004)
    wear = bpy.data.images.load(os.path.join(HERE, "shell_wear.png"), check_existing=True)
    tc = m.node_tree.nodes.new("ShaderNodeTexCoord")
    tx = m.node_tree.nodes.new("ShaderNodeTexImage")
    tx.image = wear
    link(m, tc.outputs["Generated"], tx.inputs["Vector"])
    mr = node(m, "ShaderNodeMapRange")
    mr.inputs["To Min"].default_value = 0.26
    mr.inputs["To Max"].default_value = 0.62
    link(m, tx.outputs["Alpha"], mr.inputs["Value"])
    smudge = tex(m, os.path.join(HERE, "tex", "shell_smudge.png"), noncolor=True)
    sm = m.node_tree.nodes.new("ShaderNodeSeparateColor")
    link(m, smudge.outputs["Color"], sm.inputs[0])
    link(m, math_node(m, "ADD", mr.outputs[0], math_node(m, "MULTIPLY", sm.outputs["Red"], 0.24)),
         m.node_tree.nodes["Principled BSDF"].inputs["Roughness"])
    overlay_colour(m, math_node(m, "MULTIPLY", sm.outputs["Green"], 0.3), lin((110, 104, 96)))

    # nhựa trong của hộp: xước mảnh làm mờ chỗ này chỗ kia
    m = principled("clear", (1, 1, 1), rough=0.03, spec=0.5, trans=1.0, ior=1.49)
    rough_from(m, tex(m, os.path.join(HERE, "shell_wear.png"), "xz").outputs["Alpha"], 0.03, 0.4)
    # kính cửa sổ băng: ngả vàng chút, vân tay và xước
    m = principled("smoke", lin((236, 226, 202)), rough=0.05, trans=1.0, ior=1.49)
    sm = m.node_tree.nodes.new("ShaderNodeSeparateColor")
    link(m, tex(m, os.path.join(HERE, "tex", "shell_smudge.png"), noncolor=True).outputs["Color"], sm.inputs[0])
    rough_from(m, sm.outputs["Red"], 0.04, 0.34)
    m = principled("hub", lin((228, 220, 200)), rough=0.38, spec=0.5)
    # khối băng từ: mờ satin, vòng quấn li ti
    m = principled("pack", lin((70, 40, 22)), rough=0.34, spec=0.5)
    wv = node(m, "ShaderNodeTexWave", Scale=70.0, Distortion=4.0, Detail=3.0)
    wv.wave_type = "RINGS"
    tc = m.node_tree.nodes.new("ShaderNodeTexCoord")
    link(m, tc.outputs["Object"], wv.inputs["Vector"])
    bump(m, wv.outputs["Fac"], 0.12, 0.003)
    principled("inner", lin((8, 8, 9)), rough=0.6)
    principled("screw", lin((170, 168, 160)), rough=0.32, metal=1.0)
    principled("hole", (0.0, 0.0, 0.0), rough=0.9)
    m = principled("paper", lin((241, 232, 212)), rough=0.85, spec=0.3)
    bump(m, noise(m, 40, 5, 0.7).outputs[0], 0.12, 0.003)

    # mặt bàn gỗ cũ: vân, mạch ván, vết cốc nước, xước, bụi (tex/desk_*.png, 24 x 20 cm)
    wood_mat("wood", (1 / 24, 1 / 20, 1 / 20), (0.5, 0.5, 0.5))
    # tấm kệ: lấy phần ván trên của cùng texture, thêm bụi đọng trên mặt
    wood_mat("shelfwood", (1 / 24, 1 / 37.5, 1 / 20), (0.2, 0.75, 0.5), dust=1.0)

    # tường vữa sơn kem ngả vàng: màu từ tex/wall_albedo.png (lỗ đinh, vết giấy cũ, nứt)
    m = principled("plaster", (1, 1, 1), rough=0.92, spec=0.3)
    image_tex(m, os.path.join(HERE, "tex", "wall_albedo.png"), plane="xz")
    nz = noise(m, 3.0, 8, 0.7)
    bump(m, nz.outputs[0], 0.35, 0.05)

    principled("bracket", lin((40, 38, 36)), rough=0.4, metal=1.0)
    for n in ("polaroid_a", "polaroid_b", "sticky_y", "sticky_p"):
        m = principled(n, (1, 1, 1), rough=0.6 if n.startswith("pol") else 0.9, spec=0.3 if n.startswith("pol") else 0.2)
        image_tex(m, os.path.join(HERE, "tex", n + ".png"), plane="xz")
        bump(m, noise(m, 30, 5).outputs[0], 0.1, 0.003)
    m = principled("scrap", (1, 1, 1), rough=0.85, spec=0.3)
    image_tex(m, os.path.join(HERE, "tex", "scrap.png"), plane="xz", alpha=True)
    bump(m, noise(m, 40, 5).outputs[0], 0.12, 0.003)
    principled("card", lin((30, 24, 20)), rough=0.6)
    principled("pinhead", lin((222, 176, 108)), rough=0.25, spec=0.6)
    principled("pinmetal", lin((190, 190, 190)), rough=0.25, metal=1.0)
    principled("sticker", lin((214, 92, 62)), rough=0.55)
    m = principled("kraft", lin((200, 164, 116)), rough=0.92, spec=0.2)
    bump(m, noise(m, 50, 6, 0.7).outputs[0], 0.15, 0.002)
    principled("pinred", lin((196, 40, 36)), rough=0.22, spec=0.6, coat=0.4)
    # màng co bọc băng mới: hơi đục sữa (ít khuếch tán trắng), nhăn li ti như giấy bóng kính
    # (nếp gãy sắc từ Voronoi khoảng cách tới cạnh, toạ độ bị nhiễu bẻ cong)
    m = principled("wrap", (0.95, 0.95, 0.93), rough=0.05, trans=0.82, ior=1.45)
    tc = m.node_tree.nodes.new("ShaderNodeTexCoord")
    nz = node(m, "ShaderNodeTexNoise", Scale=1.2, Detail=3.0)
    link(m, tc.outputs["Object"], nz.inputs["Vector"])
    mixv = node(m, "ShaderNodeMix")
    mixv.data_type = "VECTOR"
    mixv.inputs["Factor"].default_value = 0.35
    link(m, tc.outputs["Object"], mixv.inputs[4])
    link(m, nz.outputs["Color"], mixv.inputs[5])
    vz = node(m, "ShaderNodeTexVoronoi", Scale=2.4)
    vz.feature = "DISTANCE_TO_EDGE"
    link(m, mixv.outputs[1], vz.inputs["Vector"])
    crease = node(m, "ShaderNodeMapRange")
    crease.inputs["From Min"].default_value = 0.0
    crease.inputs["From Max"].default_value = 0.08
    link(m, vz.outputs["Distance"], crease.inputs["Value"])
    bump(m, crease.outputs["Result"], 0.45, 0.01)
    principled("tear", lin((190, 36, 34)), rough=0.3, spec=0.6)
    principled("tear_old", lin((176, 96, 70)), rough=0.6, spec=0.3)
    # màng để lâu không bóc: ngả vàng, đục hơn, bụi bám làm mờ phản chiếu
    m = principled("wrap_old", (0.9, 0.8, 0.58), rough=0.32, trans=0.55, ior=1.45)
    dust = noise(m, 9.0, 6, 0.75)
    rr = node(m, "ShaderNodeMapRange")
    rr.inputs["To Min"].default_value = 0.25
    rr.inputs["To Max"].default_value = 0.6
    link(m, dust.outputs[0], rr.inputs["Value"])
    link(m, rr.outputs["Result"], m.node_tree.nodes["Principled BSDF"].inputs["Roughness"])
    # thùng giấy đựng giày: các-tông xanh bạc màu, nắp cùng màu
    m = principled("shoebox", lin((150, 92, 70)), rough=0.8, spec=0.25)
    bump(m, noise(m, 30, 6, 0.7).outputs[0], 0.12, 0.003)
    m = principled("shoebox_in", lin((176, 146, 106)), rough=0.9, spec=0.2)
    bump(m, noise(m, 30, 6, 0.7).outputs[0], 0.12, 0.003)
    principled("price", lin((244, 156, 72)), rough=0.55)
    principled("tray", lin((20, 19, 20)), rough=0.28, spec=0.55)
    for n in ("clear", "smoke", "wrap", "wrap_old"):
        see_through_shadows(MATS[n])


def see_through_shadows(m):
    """Nhựa trong: tia bóng đổ đi xuyên qua (Cycles không tính caustics nên
    không có cái này thì bên trong hộp tối om)."""
    nt = m.node_tree
    out = nt.nodes["Material Output"]
    b = nt.nodes["Principled BSDF"]
    lp = nt.nodes.new("ShaderNodeLightPath")
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(lp.outputs["Is Shadow Ray"], mix.inputs["Fac"])
    nt.links.new(b.outputs[0], mix.inputs[1])
    nt.links.new(tr.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])


def label_mat(kind, i):
    name = f"{kind}_{i}"
    if name in MATS:
        return MATS[name]
    m = principled(name, (1, 1, 1), rough=0.8, spec=0.3)
    image_tex(m, os.path.join(HERE, "tex", f"{kind}_{i}.png"), plane="xy" if kind == "label" else "xz")
    bump(m, noise(m, 40, 5).outputs[0], 0.1, 0.003)
    return m


def tape_mat(name, path):
    m = principled(name, (1, 1, 1), rough=0.75, spec=0.3)
    image_tex(m, path, plane="xz", alpha=True)
    return m


# ---------------------------------------------------------------- shapes
def obj(name, bm, mat, loc=(0, 0, 0), smooth=False):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    COLL.objects.link(o)
    o.location = loc
    me.materials.append(MATS[mat] if isinstance(mat, str) else mat)
    if smooth:
        me.shade_smooth()
    return o


def box(name, size, mat, loc=(0, 0, 0), bevel=0.0, seg=3):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    o = obj(name, bm, mat, loc)
    if bevel > 0:
        md = o.modifiers.new("bevel", "BEVEL")
        md.width = bevel
        md.segments = seg
        md.limit_method = "NONE"
        o.data.shade_smooth()
        o.modifiers.new("ws", "WEIGHTED_NORMAL")
    return o


def sheet(name, size, thick, mat, curl=0.0, corner=0.0, curl_from=0.28, nx=40, nz=48):
    """Tờ giấy dựng đứng (mặt phẳng xz). Giấy chỉ uốn được theo một chiều (mặt khả triển):
    cong theo cả hai chiều là dáng của nhựa, túi nilon. Nên mỗi chỗ cong là một mặt trụ:
    curl: phần dưới (curl_from tính từ đáy) uốn ra khỏi tường quanh trục ngang;
    corner: góc dưới phải gấp vểnh quanh trục chéo, cạnh tam giác góc dài corner_len cm."""
    w, h = size
    a = min(w, h) * 0.32          # cỡ góc vểnh
    z_line = -h / 2 + curl_from * h
    bm = bmesh.new()
    rows = []
    for j in range(nz + 1):
        z = -h / 2 + h * j / nz
        t = max(0.0, (z_line - z) / (curl_from * h)) if curl_from > 0 else 0.0
        row = []
        for i in range(nx + 1):
            x = -w / 2 + w * i / nx
            s = (x - z) - (w / 2 + h / 2 - a)        # > 0 trong tam giác góc dưới phải
            u = max(0.0, s / a)
            y = -curl * t * t - corner * u * u
            row.append(bm.verts.new((x, y, z)))
        rows.append(row)
    for j in range(nz):
        for i in range(nx):
            bm.faces.new((rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i]))
    o = obj(name, bm, mat)
    sol = o.modifiers.new("sol", "SOLIDIFY")
    sol.thickness = thick
    sol.offset = 0.0
    o.data.shade_smooth()
    return o


def cyl(name, r, h, mat, loc=(0, 0, 0), n=64, r2=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=n, radius1=r, radius2=r if r2 is None else r2, depth=h)
    o = obj(name, bm, mat, loc)
    o.data.shade_smooth()
    o.data.set_sharp_from_angle(angle=math.radians(40))
    return o


def cut(target, cutter, solver="EXACT"):
    md = target.modifiers.new("cut_" + cutter.name, "BOOLEAN")
    md.operation = "DIFFERENCE"
    md.solver = solver
    md.object = cutter
    # vật cắt phải còn trong cảnh render (hide_render sẽ làm boolean mất toán hạng),
    # nên chỉ tắt mọi tia nhìn thấy nó
    cutter.name = "cutter_" + cutter.name.removeprefix("cutter_")
    for a in ("visible_camera", "visible_diffuse", "visible_glossy", "visible_transmission",
              "visible_volume_scatter", "visible_shadow"):
        setattr(cutter, a, False)
    # cắt trước khi vát cạnh
    target.modifiers.move(len(target.modifiers) - 1, 0)
    return target


def cutters_of(tag):
    return [o for o in SC.objects if o.name.startswith(f"cutter_{tag}_")]


def parent(children, p):
    for c in children:
        c.parent = p


def empty(name, loc=(0, 0, 0)):
    e = bpy.data.objects.new(name, None)
    COLL.objects.link(e)
    e.location = loc
    return e


def area_light(name, loc, target, size, power, colour=(1.0, 0.8, 0.6)):
    li = bpy.data.lights.new(name, "AREA")
    li.shape = "DISK"
    li.size = size
    li.energy = power
    li.color = colour
    o = bpy.data.objects.new(name, li)
    COLL.objects.link(o)
    o.location = loc
    d = Vector(target) - Vector(loc)
    o.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    return o


def ortho_camera(name, loc, rot, width_cm):
    cd = bpy.data.cameras.new(name)
    cd.type = "ORTHO"
    cd.ortho_scale = width_cm
    cd.sensor_fit = "HORIZONTAL"
    cd.clip_start, cd.clip_end = 0.1, 2000
    o = bpy.data.objects.new(name, cd)
    COLL.objects.link(o)
    o.location = loc
    o.rotation_euler = rot
    SC.camera = o
    return o


def to_px(p):
    """Điểm 3D sang px logic (gốc trên-trái)."""
    v = world_to_camera_view(SC, SC.camera, Vector(p))
    return (v.x * W, (1 - v.y) * H)


def render(name, crop=None):
    """crop = (x0, y0, x1, y1) px logic; ảnh ra chỉ phần đó. Trả về khung đã dùng."""
    r = SC.render
    if crop and SPILL:
        x0, y0, x1, y1 = [round(v) for v in crop]
        y0, y1 = max(0, y0), min(H, y1)
        if x0 >= 0 and x1 <= W:
            return [x0, y0, x1 - x0, y1 - y0]          # never touched the frame: as before
        x0, x1 = max(-WIDE_EXT, x0), min(W + WIDE_EXT, x1)
        if ONLY and not any(name.startswith(o) for o in ONLY):
            return [x0, y0, x1 - x0, y1 - y0]
        WW = W + 2 * WIDE_EXT
        cam = SC.camera.data
        scale0 = cam.ortho_scale
        r.resolution_x = WW * SCALE
        cam.ortho_scale = scale0 * WW / W
        r.use_border = True
        r.use_crop_to_border = True
        r.border_min_x, r.border_max_x = (x0 + WIDE_EXT) / WW, (x1 + WIDE_EXT) / WW
        r.border_min_y, r.border_max_y = 1 - y1 / H, 1 - y0 / H
        r.filepath = os.path.join(OUT, name + ".png")
        bpy.ops.render.render(write_still=True)
        r.resolution_x = W * SCALE
        cam.ortho_scale = scale0
        print("rendered spill", name, [x0, y0, x1 - x0, y1 - y0], flush=True)
        return [x0, y0, x1 - x0, y1 - y0]
    if crop:
        x0, y0, x1, y1 = [round(v) for v in crop]
        x0, y0 = max(0, x0), max(0, y0)
        x1, y1 = min(W, x1), min(H, y1)
        r.use_border = True
        r.use_crop_to_border = True
        r.border_min_x, r.border_max_x = x0 / W, x1 / W
        r.border_min_y, r.border_max_y = 1 - y1 / H, 1 - y0 / H
        rect = [x0, y0, x1 - x0, y1 - y0]
    else:
        r.use_border = False
        r.use_crop_to_border = False
        rect = [0, 0, W, H]
    if CASES_ONLY and not name.startswith("case"):
        return rect
    if ONLY and not any(name.startswith(o) for o in ONLY):
        return rect
    if SPILL and not crop and not (WIDE_PLATES and name in WIDE_NAMES):
        return [0, 0, W, H]                   # --spill touches only the cut sprites
    if WIDE_PLATES and not crop and name in WIDE_NAMES:
        cam = SC.camera.data
        scale0 = cam.ortho_scale
        r.resolution_x = (W + 2 * WIDE_EXT) * SCALE
        cam.ortho_scale = scale0 * (W + 2 * WIDE_EXT) / W
        r.filepath = os.path.join(OUT, name + "_wide.png")
        bpy.ops.render.render(write_still=True)
        r.resolution_x = W * SCALE
        cam.ortho_scale = scale0
        print("rendered", name + "_wide", flush=True)
        return rect
    r.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)
    print("rendered", name, rect, flush=True)
    return rect


def only(visible):
    """Chỉ những vật trong visible hiện khi render (đèn, camera giữ nguyên)."""
    keep = set(visible)
    for o in SC.objects:
        if o.type in ("LIGHT", "CAMERA", "EMPTY"):
            continue
        if o.name.startswith("cutter"):
            o.hide_render = False
            continue
        o.hide_render = o not in keep


def reset_flags(objs):
    for o in objs:
        o.is_shadow_catcher = False
        o.is_holdout = False


def bbox_px(objs, margin=(0, 0, 0, 0)):
    xs, ys = [], []
    for o in objs:
        for c in o.bound_box:
            x, y = to_px(o.matrix_world @ Vector(c))
            xs.append(x)
            ys.append(y)
    l, t, r, b = margin
    return (min(xs) - l, min(ys) - t, max(xs) + r, max(ys) + b)


# ---------------------------------------------------------------- the cassette
CW, CH, CT = 10.2, 6.35, 1.2          # rộng, cao, dày
HUB_DX, HUB_Y = 2.125, 0.5            # tâm hai trục quấn so với tâm băng
WIN_W, WIN_H = 6.6, 2.1


LABEL_ROT = [-0.9, 0.6, -0.4, 1.1, -1.3, 0.3, -0.7]     # độ, dán tay nên lệch
LABEL_DX = [0.05, -0.06, 0.02, 0.07, -0.03, 0.04, -0.05]


PACK_MAX, PACK_MIN = 2.05, 1.25     # bán kính khối băng đầy / gần hết (lõi trục 1.0)


def cassette(tag, label_i, loc=(0, 0, 0), packs=(PACK_MAX, 1.3)):
    """Cuộn băng nằm ngửa mặt A lên trên, tâm ở loc, mặt bàn ở z = loc.z."""
    parts = []
    z0 = CT / 2
    shell = box(f"{tag}_shell", (CW, CH, CT), "shell", (0, 0, z0), bevel=0.07)
    parts.append(shell)
    # cửa sổ xuyên hai nửa vỏ, bo tròn kiểu sân vận động
    win = box(f"cutter_{tag}_win", (WIN_W, WIN_H, CT * 3), "inner", (0, HUB_Y, z0), bevel=WIN_H * 0.49, seg=10)
    cut(shell, win)
    # khe ghi chống xoá ở mép trên: một bên còn lẫy, một bên đã bẻ
    notch = box(f"cutter_{tag}_tab", (0.75, 0.5, 0.5), "inner", (-3.9, CH / 2, CT - 0.1))
    cut(shell, notch)
    # rãnh đầu từ ở mép dưới
    for x, wdt in ((-3.15, 0.8), (-1.1, 0.75), (1.1, 0.75), (3.15, 0.8)):
        cut(shell, box(f"cutter_{tag}_head{x}", (wdt, 0.5, CT * 0.7), "inner", (x, -CH / 2, z0)))
    # phần hình thang nổi ở dưới
    bm = bmesh.new()
    y0, y1 = -CH / 2 + 0.02, -CH / 2 + 1.3
    pts = [(-4.0, y0), (4.0, y0), (3.2, y1), (-3.2, y1)]
    vb = [bm.verts.new((x, y, CT - 0.02)) for x, y in pts]
    vt = [bm.verts.new((x, y, CT + 0.06)) for x, y in pts]
    bm.faces.new(vt)
    bm.faces.new(list(reversed(vb)))
    for a in range(4):
        b = (a + 1) % 4
        bm.faces.new((vb[a], vb[b], vt[b], vt[a]))
    trap = obj(f"{tag}_trap", bm, "shell")
    md = trap.modifiers.new("bevel", "BEVEL")
    md.width, md.segments = 0.03, 2
    parts.append(trap)
    for x, r in ((-2.6, 0.13), (2.6, 0.13), (-1.35, 0.17), (1.35, 0.17)):
        parts.append(cyl(f"{tag}_trhole{x}", r, 0.02, "hole", (x, -CH / 2 + 0.6, CT + 0.06)))
    # nhãn giấy dán, khoét lỗ theo cửa sổ
    lab = box(f"{tag}_label", (9.0, 4.4, 0.012), label_mat("label", label_i),
              (LABEL_DX[label_i % 7], -1.55 + 2.2, CT + 0.006))
    lab.rotation_euler = (0, 0, math.radians(LABEL_ROT[label_i % 7]))
    cut(lab, box(f"cutter_{tag}_labwin", (WIN_W + 0.12, WIN_H + 0.12, 1), "inner", (0, HUB_Y, CT), bevel=(WIN_H + 0.12) * 0.49, seg=10),
        solver="MANIFOLD")   # nhãn mỏng và dán lệch: EXACT có khi không khoét được
    parts.append(lab)
    # hai tấm nhựa trong ở cửa sổ (trên và dưới)
    for zz, nm in ((CT - 0.06, "wtop"), (0.06, "wbot")):
        pane = box(f"{tag}_{nm}", (WIN_W + 0.3, WIN_H + 0.3, 0.05), "smoke", (0, HUB_Y, zz), bevel=(WIN_H + 0.3) * 0.49, seg=10)
        parts.append(pane)
    # đáy trong tối giữa hai nửa (chỉ ngoài vùng cửa sổ)
    # trục quấn: khối băng nâu + bánh răng trắng có răng hướng vào trong
    hubs = []
    for side, pr in ((-1, packs[0]), (1, packs[1])):
        hx = side * HUB_DX
        pk = cyl(f"{tag}_pack{side}", pr, 0.62, "pack", (hx, HUB_Y, z0))
        cut(pk, cyl(f"cutter_{tag}_packhole{side}", 1.0, 2, "inner", (hx, HUB_Y, z0)))
        parts.append(pk)
        hub = hub_mesh(f"{tag}_hub{side}", (hx, HUB_Y, z0))
        parts.extend(hub)
        hubs.append((hx, hub))
    # ốc vít ở bốn góc và giữa dưới
    for x, y in ((-4.72, 2.72), (4.72, 2.72), (-4.72, -2.72), (4.72, -2.72), (0, -2.45)):
        parts.extend(screw(f"{tag}_screw{x}_{y}", (x, y, CT + (0.06 if y == -2.45 else 0))))
    root = empty(f"{tag}_root", loc)
    parent(parts + cutters_of(tag), root)
    return root, parts, hubs


def hub_mesh(name, loc):
    ring = cyl(name, 1.0, 0.6, "hub", loc)
    cut(ring, cyl("cutter_" + name + "_hole", 0.46, 2, "inner", loc))
    teeth = []
    for k in range(6):
        a = k * math.pi / 3
        t = box(f"{name}_t{k}", (0.12, 0.2, 0.56), "hub",
                (loc[0] + math.cos(a) * 0.38, loc[1] + math.sin(a) * 0.38, loc[2]))
        t.rotation_euler = (0, 0, a + math.pi / 2)
        teeth.append(t)
    # gờ vòng nhỏ trên mặt bánh răng
    rim = cyl(name + "_rim", 0.72, 0.64, "hub", loc)
    cut(rim, cyl("cutter_" + name + "_rimhole", 0.62, 2, "inner", loc))
    return [ring, rim] + teeth


def screw(name, loc):
    head = cyl(name, 0.16, 0.05, "screw", loc, n=32)
    head.modifiers.new("b", "BEVEL").width = 0.02
    a = box("cutter_" + name + "_a", (0.2, 0.04, 0.1), "inner", (loc[0], loc[1], loc[2] + 0.04))
    b = box("cutter_" + name + "_b", (0.04, 0.2, 0.1), "inner", (loc[0], loc[1], loc[2] + 0.04))
    # mỗi con vít vặn một góc khác nhau
    turn = (sum(map(ord, name)) * 37 % 90) * math.pi / 180
    a.rotation_euler = (0, 0, turn)
    b.rotation_euler = (0, 0, turn)
    cut(head, a)
    cut(head, b)
    # lỗ lõm quanh ốc
    return [head]


# ---------------------------------------------------------------- desk scene
DPPC = 46                             # px logic / cm trên bàn
DESK_W, DESK_H = W / DPPC, H / DPPC
# bố cục bàn (px logic): hộp mở dở góc trên trái, băng dưới trái, J-card mở phẳng bên phải
CASS_PX = (282, 594)
CASE_PX, CASE_ROT = (128, 118), 8.0            # độ, chiều QML (thuận kim đồng hồ)
JC_PX, JC_ROT = (700, 398), 3.0
JC_FRONT, JC_SPINE, JC_FLAP, JC_H = 6.5, 1.3, 1.6, 10.2   # khớp make_labels.py


def px_w(p):
    """px logic trên bàn sang toạ độ thế giới (camera nhìn thẳng xuống, tâm ảnh ở gốc)."""
    return ((p[0] - W / 2) / DPPC, -(p[1] - H / 2) / DPPC)


def open_case(tag):
    """Hộp Norelco mở bật ra nằm phẳng: nửa đáy có khay khói và hai trục, nửa nắp rỗng
    (J-card đã được rút ra). Bản lề dọc theo trục y tại x = 0."""
    L, D = 10.9, 6.9
    parts = []
    base = box(f"{tag}_base", (D, L, 1.15), "clear", (-D / 2 - 0.04, 0, 0.575), bevel=0.08)
    cut(base, box(f"cutter_{tag}_bin", (D - 0.22, L - 0.22, 1.2), "inner", (-D / 2 - 0.04, 0, 0.575 + 0.12)))
    parts.append(base)
    tray = box(f"{tag}_tray", (D - 0.5, L - 0.5, 0.14), "tray", (-D / 2 - 0.04, 0, 0.2), bevel=0.04, seg=2)
    parts.append(tray)
    for yy in (-HUB_DX, HUB_DX):
        sp = cyl(f"{tag}_spindle{yy}", 0.34, 0.75, "tray", (-D / 2 + 0.3, yy, 0.6), n=32, r2=0.3)
        parts.append(sp)
        for k in range(6):
            t = box(f"{tag}_tooth{yy}_{k}", (0.1, 0.16, 0.7), "tray",
                    (-D / 2 + 0.3 + math.cos(k * math.pi / 3) * 0.34, yy + math.sin(k * math.pi / 3) * 0.34, 0.6))
            t.rotation_euler = (0, 0, k * math.pi / 3)
            parts.append(t)
    # gờ giữ băng giữa hai trục
    parts.append(box(f"{tag}_rib", (0.5, 1.6, 0.5), "tray", (-D / 2 + 0.3, 0, 0.45), bevel=0.05, seg=2))
    lid = box(f"{tag}_lid", (D, L, 0.5), "clear", (D / 2 + 0.04, 0, 0.25), bevel=0.06)
    cut(lid, box(f"cutter_{tag}_lin", (D - 0.2, L - 0.2, 0.6), "inner", (D / 2 + 0.04, 0, 0.25 + 0.1)))
    parts.append(lid)
    # hai móc giữ J-card trong nắp
    for yy in (-L / 2 + 1.2, L / 2 - 1.2):
        parts.append(box(f"{tag}_clip{yy}", (0.3, 0.9, 0.3), "clear", (D - 0.25, yy, 0.25), bevel=0.04, seg=2))
    # bản lề
    for yy in (-L / 2 + 0.5, L / 2 - 0.5):
        h = cyl(f"{tag}_hinge{yy}", 0.16, 0.7, "clear", (0, yy, 0.3), n=24)
        h.rotation_euler = (math.radians(90), 0, 0)
        parts.append(h)
    pivot = empty(f"{tag}_pivot")
    for o in parts + cutters_of(tag):
        o.parent = pivot
    x, y = px_w(CASE_PX)
    pivot.location = (x, y, 0)
    pivot.rotation_euler = (0, 0, math.radians(-CASE_ROT + 90))   # cạnh dài nằm ngang
    return parts


def jcard_sheet(name, mat):
    """J-card mở phẳng mặt trong lên: ba tấm phẳng nối ở hai nếp gấp. Nếp gấp làm gáy
    và vạt hơi vểnh như vừa rút ra khỏi hộp (mỗi tấm phẳng nên giấy không phồng).
    Gốc toạ độ ở tâm mặt bìa."""
    xs = [0.0, JC_FRONT, JC_FRONT + JC_SPINE, JC_FRONT + JC_SPINE + JC_FLAP]
    zs = [0.0, 0.0, 0.16, 0.62]
    bm = bmesh.new()
    cols = []
    nx = 24
    for k in range(3):
        for j in range(nx + (1 if k == 2 else 0)):
            t = j / nx
            cols.append((xs[k] + (xs[k + 1] - xs[k]) * t, zs[k] + (zs[k + 1] - zs[k]) * t))
    rows = []
    for yy in (0.0, JC_H):
        rows.append([bm.verts.new((x - JC_FRONT / 2, yy - JC_H / 2, z)) for x, z in cols])
    for j in range(len(cols) - 1):
        bm.faces.new((rows[0][j], rows[0][j + 1], rows[1][j + 1], rows[1][j]))
    o = obj(name, bm, mat)
    sol = o.modifiers.new("sol", "SOLIDIFY")
    sol.thickness = 0.03
    sol.offset = 1.0
    o.data.set_sharp_from_angle(angle=math.radians(5))
    x, y = px_w(JC_PX)
    o.location = (x, y, 0.0)
    o.rotation_euler = (0, 0, math.radians(-JC_ROT))
    return o


def desk_scene():
    setup_render()
    make_materials()
    ortho_camera("desk_cam", (0, 0, 60), (0, 0, 0), DESK_W)
    desk = box("desk", (60 if WIDE else 24, 20, 2), "wood", (0, 0, -1))
    # đèn bàn phía trên bên trái: bóng đổ về dưới phải
    area_light("lamp", (-15, 15, 24), (-1, 1, 0), 9, 15000)
    area_light("fill", (30, -30, 40), (0, 0, 0), 30, 1500, (0.7, 0.75, 0.9))
    out = {"ppc": DPPC, "tapes": []}

    # nền bàn trống
    only([desk])
    reset_flags([desk])
    render("desk_bg")

    # hộp mở dở: render cùng mặt bàn rồi cắt khung, QML hiện dần lên trên desk_bg
    case = open_case("oc")
    bpy.context.view_layer.update()
    only(case + [desk])
    out["caseRect"] = render("desk_case", bbox_px(case, (24, 24, 56, 56)))
    # chỉ riêng hộp (nền trong suốt): QML làm sáng đúng hình hộp khi rê chuột
    desk.hide_render = True
    render("case_desk_hi", out["caseRect"][:2] + [out["caseRect"][0] + out["caseRect"][2], out["caseRect"][1] + out["caseRect"][3]])
    desk.hide_render = False
    for p in case:
        p.hide_render = True

    # J-card mở phẳng cho từng cuộn
    jrect = None
    for i in range(N_ART):
        m = principled(f"jcard_{i}", (1, 1, 1), rough=0.82, spec=0.3)
        image_tex(m, os.path.join(HERE, "tex", f"jcard_{i}.png"), plane="xy")
        bump(m, noise(m, 40, 5).outputs[0], 0.1, 0.003)
        jc = jcard_sheet(f"jc{i}", m)
        bpy.context.view_layer.update()
        if jrect is None:
            jrect = bbox_px([jc], (20, 20, 46, 46))
            c = to_px(jc.matrix_world @ Vector((0, 0, 0)))
            out["jcard"] = {"cx": c[0], "cy": c[1], "w": JC_FRONT * DPPC, "h": JC_H * DPPC, "rot": JC_ROT}
        only([jc, desk])
        if i == 0 or not QUICK:
            out["jcardRect"] = render(f"jcard_{i}", jrect)
        bpy.data.objects.remove(jc, do_unlink=True)

    cx, cy = px_w(CASS_PX)
    out["body"] = list(CASS_PX)
    for i in range(N_ART):
        root, parts, hubs = cassette(f"c{i}", i, (cx, cy, 0))
        bpy.context.view_layer.update()
        if i == 0:
            rect = bbox_px(parts, (30, 24, 56, 56))
            out["rect"] = rect
            out["hubs"] = [list(to_px((cx + hx, cy + HUB_Y, CT))) for hx, _ in hubs]
        out["tapes"].append({"labelCenter": list(to_px((cx + LABEL_DX[i % 7], cy + 0.65, CT))), "labelRot": -LABEL_ROT[i % 7],
                             "labelW": 9.0 * DPPC, "labelH": 4.4 * DPPC})
        only(parts + [desk])
        # khối băng nâu không nằm trong ảnh vỏ: QML vẽ riêng để nó quay và vơi/đầy theo tiến độ nghe
        packs = [p for p in parts if "_pack" in p.name]
        for p in packs:
            p.hide_render = True
        desk.is_shadow_catcher = True
        if i == 0 or not QUICK:
            got = render(f"cassette_{i}", out["rect"])
            # khung bị cắt ở mép ảnh thì ghi lại khung thật, không QML kéo giãn ảnh
            out["rect"] = [got[0], got[1], got[0] + got[2], got[1] + got[3]]
        if i == 0:
            # bánh răng riêng để QML xoay: vỏ băng thành holdout để giữ bóng đổ lên bánh răng
            hub_parts = hubs[0][1]
            for p in parts:
                p.is_holdout = p not in hub_parts
                # kính cửa sổ nằm đè lên bánh răng: ẩn hẳn, không thì nó đục lỗ mất bánh răng
                if p.name.endswith(("_wtop", "_wbot")):
                    p.is_holdout = False
                    p.hide_render = True
            desk.is_shadow_catcher = False
            desk.is_holdout = True
            hx, hy = out["hubs"][0]
            r = 1.05 * DPPC
            out["hubRect"] = render("hub", (hx - r, hy - r, hx + r, hy + r))
            reset_flags(parts + [desk])
            # một khối băng (bên trái, bán kính lớn nhất) đứng riêng; QML co theo bán kính và cắt theo
            # khung cửa sổ. Ánh sáng giữ yên, chỉ lớp vân quấn (tex/pack_grain.png) quay theo trục
            only([packs[0]])
            pr = PACK_MAX * DPPC
            out["packRect"] = render("pack", (hx - pr - 6, hy - pr - 6, hx + pr + 6, hy + pr + 6))
            out["packR"] = pr
            out["packMin"] = PACK_MIN * DPPC
            wc = to_px((cx, cy + HUB_Y, CT))
            out["window"] = {"cx": wc[0], "cy": wc[1], "w": WIN_W * DPPC, "h": WIN_H * DPPC}
        for p in parts:
            p.hide_render = True
        for p in parts + cutters_of(f"c{i}"):
            bpy.data.objects.remove(p, do_unlink=True)
        bpy.data.objects.remove(root, do_unlink=True)
    LAYOUT["desk"] = out


# ---------------------------------------------------------------- bàn thu băng (phía người gửi)
# Chép 1:1 từ ảnh chụp đồ thật: bìa trắng TDK D60 mở phẳng (make_blank.py), băng trắng còn nguyên
# cuộn bên trái, bút bi thân lục giác trong kiểu Cristal (nắp cắm ngược ra đuôi khi viết), tập giấy note 7.6 cm.
# Hộp mở dở góc trên trái và nền bàn dùng lại desk_case.png, desk_bg.png của desk_scene.
REC_JC = (10.2, 8.7, 1.04, 2.27)       # rộng, cao, đáy nắp, đáy gáy (cm), khớp make_blank.py
REC_JC_PX, REC_JC_ROT = (712, 262), -2.5
REC_PEN_PX, REC_PEN_ROT = (935, 556), 8.0      # tâm bút lúc nằm yên, góc QML (đuôi chúc xuống phải)
REC_PAD_PX, REC_PAD_ROT = (850, 790), -6.0
REC_HOLD_TILT, REC_HOLD_AZ = 55.0, 50.0          # bút đang viết: nghiêng so với giấy, hướng thân (độ dưới trục ngang, về phải)
BLANK = 12                                    # nhãn băng trắng tex/label_12.png


def rec_jcard(name, mat):
    """Bìa mở phẳng nằm ngang như ảnh chụp: mặt kẻ dòng dưới, gáy giữa, nắp trên hơi vểnh ở hai nếp gấp."""
    w, h, head, spine = REC_JC
    ys = [0.0, h - spine, h - head, h]          # từ mép dưới lên
    zs = [0.0, 0.0, 0.08, 0.34]
    bm = bmesh.new()
    rows = []
    ny = 20
    for k in range(3):
        for j in range(ny + (1 if k == 2 else 0)):
            t = j / ny
            rows.append((ys[k] + (ys[k + 1] - ys[k]) * t, zs[k] + (zs[k + 1] - zs[k]) * t))
    cols = []
    for xx in (0.0, w):
        cols.append([bm.verts.new((xx - w / 2, y - h / 2, z)) for y, z in rows])
    for j in range(len(rows) - 1):
        bm.faces.new((cols[0][j], cols[1][j], cols[1][j + 1], cols[0][j + 1]))
    o = obj(name, bm, mat)
    sol = o.modifiers.new("sol", "SOLIDIFY")
    sol.thickness = 0.03
    sol.offset = 1.0
    o.data.set_sharp_from_angle(angle=math.radians(5))
    return o


def rot_x(o):
    """cyl() dựng theo trục z; xoay nằm dọc trục x."""
    o.rotation_euler = (0, math.radians(90), 0)
    return o


def lathe_x(name, profile, mat, loc=(0, 0, 0), n=48, cap=True):
    """Tiện tròn một đường sinh [(x, r), ...] quanh trục X trong toạ độ cục bộ (0, 0, 0)."""
    bm = bmesh.new()
    rings = []
    for x, r in profile:
        ring = [bm.verts.new((x, r * math.cos(2 * math.pi * k / n), r * math.sin(2 * math.pi * k / n))) for k in range(n)]
        rings.append(ring)
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for k in range(n):
            k2 = (k + 1) % n
            bm.faces.new((r0[k], r0[k2], r1[k2], r1[k]))
    if cap:
        if profile[0][1] > 1e-4:
            bm.faces.new(rings[0][::-1])
        if profile[-1][1] > 1e-4:
            bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = obj(name, bm, mat, loc, smooth=True)
    o.data.set_sharp_from_angle(angle=math.radians(48))
    return o


def coil_spring_x(name, x0, x1, r_helix, r_wire, turns, mat, loc=(0, 0, 0), seg_turn=18, seg_wire=8):
    """Lò xo dây thép xoắn 3D thật dọc trục X (nằm trong đầu nón trong suốt)."""
    bm = bmesh.new()
    steps = max(16, int(turns * seg_turn))
    rings = []
    dx = (x1 - x0) / steps
    for i in range(steps + 1):
        u = i / steps
        ang = 2 * math.pi * turns * u
        cx = x0 + (x1 - x0) * u
        cy = r_helix * math.cos(ang)
        cz = r_helix * math.sin(ang)
        # tiếp tuyến và pháp tuyến hướng tâm
        tx = x1 - x0
        ty = -r_helix * 2 * math.pi * turns * math.sin(ang)
        tz = r_helix * 2 * math.pi * turns * math.cos(ang)
        T = Vector((tx, ty, tz)).normalized()
        N = Vector((0, math.cos(ang), math.sin(ang))).normalized()
        B = T.cross(N).normalized()
        N = B.cross(T).normalized()
        c = Vector((cx, cy, cz))
        ring = []
        for j in range(seg_wire):
            phi = 2 * math.pi * j / seg_wire
            p = c + r_wire * (math.cos(phi) * N + math.sin(phi) * B)
            ring.append(bm.verts.new(p))
        rings.append(ring)
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for j in range(seg_wire):
            j2 = (j + 1) % seg_wire
            bm.faces.new((r0[j], r0[j2], r1[j2], r1[j]))
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return obj(name, bm, mat, loc, smooth=True)


def curved_label_x(name, x0, x1, r, ang_deg, span_deg, mat, loc=(0, 0, 0), nx=2, na=24):
    """Miếng tem giấy dán ôm cong mặt trụ thân bút, UV 0..1 đọc xuôi từ mũi sang đuôi."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    a0 = math.radians(ang_deg - span_deg / 2)
    a1 = math.radians(ang_deg + span_deg / 2)
    grid = []
    for ix in range(nx + 1):
        u = ix / nx
        x = x0 + (x1 - x0) * u
        col = []
        for ia in range(na + 1):
            v = ia / na
            a = a0 + (a1 - a0) * v
            col.append(bm.verts.new((x, r * math.cos(a), r * math.sin(a))))
        grid.append(col)
    for ix in range(nx):
        for ia in range(na):
            f = bm.faces.new((grid[ix][ia], grid[ix + 1][ia], grid[ix + 1][ia + 1], grid[ix][ia + 1]))
            uvs = ((ix / nx, 1 - ia / na), ((ix + 1) / nx, 1 - ia / na),
                   ((ix + 1) / nx, 1 - (ia + 1) / na), (ix / nx, 1 - (ia + 1) / na))
            for loop, uv in zip(f.loops, uvs):
                loop[uv_layer].uv = uv
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return obj(name, bm, mat, loc, smooth=True)


def clear_clip_x(name, mat, loc=(0, 0, 0), R=0.43, roll_deg=14.0):
    """Cài áo nhựa trong suốt dáng Thiên Long TL-027: nối vòng cổ đuôi, uốn cong mượt ra phía mũi."""
    bm = bmesh.new()
    # Dựng kẹp trong mặt phẳng X-Z (hướng +Z), sau đó xoay quanh X tới góc roll_deg để thấy rõ dáng kẹp
    # Điểm (x, z_out, half_w, thick) từ chân đuôi ra đầu kẹp
    pts = [
        (13.28, R + 0.02, 0.16, 0.11),
        (13.15, R + 0.17, 0.165, 0.10),
        (12.75, R + 0.24, 0.17, 0.095),
        (11.90, R + 0.24, 0.165, 0.09),
        (10.85, R + 0.21, 0.155, 0.085),
        (9.95, R + 0.15, 0.14, 0.08),
        (9.52, R + 0.06, 0.125, 0.085),
        (9.38, R + 0.11, 0.095, 0.065),
    ]
    rings = []
    for x, zc, hw, th in pts:
        # Tiết diện bo tròn 8 điểm
        ht = th / 2
        prof = [
            (hw, ht * 0.45), (hw * 0.72, ht), (-hw * 0.72, ht), (-hw, ht * 0.45),
            (-hw, -ht * 0.45), (-hw * 0.72, -ht), (hw * 0.72, -ht), (hw, -ht * 0.45),
        ]
        rings.append([bm.verts.new((x, py, zc + pz)) for py, pz in prof])
    m = len(rings[0])
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for k in range(m):
            k2 = (k + 1) % m
            bm.faces.new((r0[k], r0[k2], r1[k2], r1[k]))
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = obj(name, bm, mat, loc, smooth=True)
    o.rotation_euler = (math.radians(roll_deg), 0, 0)
    return o


PEN_R = 0.43
PEN_LEN = 14.35


def pen(tag, clear_mat="pen_clear", clip_mat="pen_clear_clip"):
    """Bút bi Thiên Long TL-027 rep 1:1 theo ảnh chụp cận cảnh (dài ~14.45 cm, ngòi ở x = 0, thân dọc +x):
    - Đầu bi 0.5mm + ngòi đồng vàng nằm gọn trong miệng ống trong suốt dày
    - Đầu nắm tay trong suốt thuôn tròn có 9 đốt khía tròn + lò xo 2 đoạn có vòng thép hãm giữa
    - Lõi ruột trắng mảnh có dải xanh dương xoắn dài chạy xuyên từ đầu ngòi lên tới khớp xanh
    - Thân nhựa thành kép trong veo pha lê, tem mã vạch trắng logo TL đen ('Bút bi - 0.5 mm MỰC XANH')
    - Cài áo nhựa trong suốt, cơ chế bấm xanh dương bên trong + nút bấm xanh có chụp đĩa trong trên đỉnh."""
    R = PEN_R
    loc = (0, 0, R)
    parts = []

    # 1. Viên bi 0.5mm thép bóng + đầu ngòi đồng vàng đặc trưng TL-027
    bm_ball = bmesh.new()
    bmesh.ops.create_uvsphere(bm_ball, u_segments=16, v_segments=12, radius=0.026)
    parts.append(obj(f"{tag}_ball", bm_ball, "pen_steel", (0.026, 0, R), smooth=True))

    nib_prof = [
        (0.030, 0.028), (0.08, 0.044), (0.48, 0.112),
        (0.52, 0.125), (0.76, 0.128), (0.80, 0.118),
    ]
    parts.append(lathe_x(f"{tag}_nib", nib_prof, "pen_brass", loc, n=36))

    # 2. Lõi ruột trắng mảnh với dải xoắn xanh dương thanh thoát chạy XUYÊN TỪ ĐẦU NGÒI qua lò xo lên tận x=10.6
    core_prof = [
        (0.76, 0.118), (0.95, 0.132), (10.55, 0.138), (10.75, 0.125),
    ]
    parts.append(lathe_x(f"{tag}_core", core_prof, "pen_spiral", loc, n=48))

    # 3. Lò xo kim loại 3D 2 đoạn + vòng thép hãm ở giữa (chi tiết nhận diện cực nét trong ảnh close-up!)
    parts.append(coil_spring_x(f"{tag}_spring1", 0.85, 1.72, 0.185, 0.020, 5.5, "pen_steel", loc))
    parts.append(lathe_x(f"{tag}_ring", [(1.70, 0.165), (1.74, 0.215), (2.00, 0.215), (2.04, 0.165)], "pen_steel", loc, n=36))
    parts.append(coil_spring_x(f"{tag}_spring2", 2.02, 2.95, 0.185, 0.020, 5.5, "pen_steel", loc))

    # 4. Cơ chế chốt bấm xanh dương đậm trong thân đuôi + nút bấm xanh dương + chụp đĩa trong suốt trên đỉnh
    plunger_prof = [
        (9.35, 0.155), (9.80, 0.205), (10.65, 0.255), (13.42, 0.255),
        (13.45, 0.228), (14.32, 0.225), (14.38, 0.205), (14.40, 0.001),
    ]
    parts.append(lathe_x(f"{tag}_clicker", plunger_prof, "pen_blue", loc, n=48))
    # Chụp đĩa tròn trong suốt đặc trưng trên đỉnh nút bấm TL-027 (viền gờ trong suốt ôm quanh đầu nút xanh)
    top_disc = [
        (14.23, 0.228), (14.26, 0.288), (14.38, 0.290), (14.43, 0.262), (14.43, 0.215), (14.37, 0.215),
    ]
    parts.append(lathe_x(f"{tag}_topdisc", top_disc, clip_mat, loc, n=48, cap=False))

    # 5. Vỏ nhựa pha lê thành kép (dày 0.075 cm): miệng tròn gọn ở mũi, 9 đốt khía nắm tay, khớp ren nối thân,
    #    thân trụ trong suốt thẳng đẹp tới vòng cổ đuôi
    shell_prof = [
        (0.46, 0.195), (0.50, 0.228), (0.72, 0.275), (1.12, 0.345),
    ]
    n_ribs = 9
    x_r0, x_r1 = 1.24, 3.68
    for i in range(n_ribs):
        u0 = i / n_ribs
        u1 = (i + 0.25) / n_ribs
        u2 = (i + 0.72) / n_ribs
        for u, dr in ((u0, -0.012), (u1, 0.005), (u2, 0.005)):
            x = x_r0 + (x_r1 - x_r0) * u
            r = 0.355 + (R - 0.355) * u
            shell_prof.append((x, r + dr))
    shell_prof += [
        (3.82, R - 0.008), (3.92, R + 0.006), (4.05, R),
        (12.95, R - 0.004), (13.02, R + 0.014), (13.42, R + 0.012), (13.46, R - 0.015),
    ]
    shell = lathe_x(f"{tag}_shell", shell_prof, clear_mat, loc, n=56, cap=False)
    sol = shell.modifiers.new("wall", "SOLIDIFY")
    sol.thickness = 0.072
    sol.offset = -1.0
    parts.append(shell)

    # 6. Cài áo nhựa pha lê trong suốt (nhô sắc nét ở mép trên-phải)
    parts.append(clear_clip_x(f"{tag}_clip", clip_mat, loc, R=R, roll_deg=-58.0))

    # 7. Tem nhãn giấy trắng mã vạch + Logo TL đen trên nền trắng ('Bút bi - 0.5 mm MỰC XANH')
    parts.append(curved_label_x(f"{tag}_label", 9.65, 13.05, R + 0.006, ang_deg=98.0, span_deg=60.0, mat="pen_label", loc=loc))

    return parts


def sticky_pad(tag):
    """Tập giấy note vàng 7.6 x 7.6 cm dày ~0.9 cm: mép xếp lớp, tờ trên cùng hơi lệch."""
    parts = [box(f"{tag}_stack", (7.6, 7.6, 0.86), "pad_side", (0, 0, 0.43), bevel=0.03, seg=2)]
    top = box(f"{tag}_top", (7.6, 7.6, 0.012), "pad_top", (0.05, -0.04, 0.866))
    top.rotation_euler = (0, 0, math.radians(0.8))
    parts.append(top)
    return parts


def clear_plastic_mat(name, rim_lo=0.0, rim_hi=0.22, spec_mul=0.42, shadow_trans=0.74,
                      rim_col=(166, 172, 178), rim_pow=4.0, rim_blend=0.28, inner_fade_val=0.78, ior=1.36):
    """Nhựa trong pha lê không màu chuẩn TL-027 (không khúc xạ):
    - Chỉ lớp mặt trước ngoài bắt phản xạ & viền pha lê, các lớp thành sau (Transparent Depth > 0) giảm
      để tránh 4 lớp chồng nhau thành màu khói đục.
    - Tâm thân trong suốt sạch sẽ, 2 mép thành ống có viền khối nhựa & vệt sáng strip sắc nét."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")

    lw = nt.nodes.new("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = rim_blend
    rim_curve = math_node(m, "POWER", lw.outputs["Facing"], rim_pow)
    rim_fac = node(m, "ShaderNodeMapRange", **{"To Min": rim_lo, "To Max": rim_hi})
    link(m, rim_curve, rim_fac.inputs["Value"])

    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    tr.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)

    rim_bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    rim_bsdf.inputs["Base Color"].default_value = (*lin(rim_col), 1.0)
    rim_bsdf.inputs["Roughness"].default_value = 0.06
    rim_bsdf.inputs["Specular IOR Level"].default_value = 0.9
    rim_bsdf.inputs["Coat Weight"].default_value = 1.0
    rim_bsdf.inputs["Coat Roughness"].default_value = 0.015

    gl = nt.nodes.new("ShaderNodeBsdfGlossy")
    gl.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)
    gl.inputs["Roughness"].default_value = 0.016

    mix_rim = nt.nodes.new("ShaderNodeMixShader")
    link(m, rim_fac.outputs["Result"], mix_rim.inputs["Fac"])
    link(m, tr.outputs[0], mix_rim.inputs[1])
    link(m, rim_bsdf.outputs[0], mix_rim.inputs[2])

    fres = node(m, "ShaderNodeFresnel", IOR=ior)
    mix_spec = nt.nodes.new("ShaderNodeMixShader")
    link(m, math_node(m, "MULTIPLY", fres.outputs[0], spec_mul), mix_spec.inputs["Fac"])
    link(m, mix_rim.outputs[0], mix_spec.inputs[1])
    link(m, gl.outputs[0], mix_spec.inputs[2])

    lp = nt.nodes.new("ShaderNodeLightPath")
    is_inner = math_node(m, "GREATER_THAN", lp.outputs["Transparent Depth"], 0.5)
    inner_fade = math_node(m, "MULTIPLY", is_inner, inner_fade_val)
    mix_depth = nt.nodes.new("ShaderNodeMixShader")
    link(m, inner_fade, mix_depth.inputs["Fac"])
    link(m, mix_spec.outputs[0], mix_depth.inputs[1])
    link(m, tr.outputs[0], mix_depth.inputs[2])

    tr_sh = nt.nodes.new("ShaderNodeBsdfTransparent")
    tr_sh.inputs["Color"].default_value = (shadow_trans, shadow_trans, shadow_trans, 1.0)
    mix_sh = nt.nodes.new("ShaderNodeMixShader")
    link(m, lp.outputs["Is Shadow Ray"], mix_sh.inputs["Fac"])
    link(m, mix_depth.outputs[0], mix_sh.inputs[1])
    link(m, tr_sh.outputs[0], mix_sh.inputs[2])
    link(m, mix_sh.outputs[0], out.inputs["Surface"])
    MATS[name] = m
    return m


def tl027_spiral_mat(name):
    """Lõi ruột trắng tinh có dải xoắn ốc xanh dương mảnh chạy dài xuyên thân (chuẩn ảnh close-up TL-027)."""
    m = principled(name, (1, 1, 1), rough=0.18, spec=0.6, coat=0.5)
    tc = m.node_tree.nodes.new("ShaderNodeTexCoord")
    sep = m.node_tree.nodes.new("ShaderNodeSeparateXYZ")
    link(m, tc.outputs["Object"], sep.inputs[0])
    # 2 dải xoắn sắc nét, bước xoắn thanh thoát chạy dọc ruột trắng
    theta = math_node(m, "ARCTAN2", sep.outputs["Z"], sep.outputs["Y"])
    phase = math_node(m, "ADD", math_node(m, "MULTIPLY", theta, 2.0), math_node(m, "MULTIPLY", sep.outputs["X"], 1.55))
    wave = math_node(m, "SINE", phase, 0.0)
    mask = node(m, "ShaderNodeMapRange", **{"From Min": 0.48, "From Max": 0.56, "To Min": 0.0, "To Max": 1.0})
    link(m, wave, mask.inputs["Value"])
    mix = node(m, "ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.inputs["A"].default_value = (*lin((248, 249, 252)), 1)   # trắng sữa sáng
    mix.inputs["B"].default_value = (*lin((10, 48, 214)), 1)     # xanh dương Thiên Long đậm rực
    link(m, mask.outputs["Result"], mix.inputs["Factor"])
    link(m, mix.outputs["Result"], m.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    return m


def make_pen_materials():
    """Vật liệu bút bi Thiên Long TL-027 (dùng chung cho bàn thu và bộ băng+bút đặt trên kệ)."""
    principled("pen_steel", lin((224, 228, 234)), rough=0.12, metal=1.0)
    principled("pen_brass", lin((222, 178, 84)), rough=0.16, metal=1.0)
    clear_plastic_mat("pen_clear", rim_lo=0.0, rim_hi=0.22, spec_mul=0.40, shadow_trans=0.74)
    clear_plastic_mat("pen_clear_clip", rim_lo=0.02, rim_hi=0.34, spec_mul=0.56, shadow_trans=0.68)
    # Vật liệu riêng cho bút đang cầm viết trên nền giấy kem sáng & trên kệ gỗ sáng: thành ống dày rõ nét,
    # nhưng bóng đổ qua vỏ trong suốt cực nhẹ (0.86) để chỉ lõi/ngòi/nút bấm tạo bóng mảnh tự nhiên như ngoài đời
    clear_plastic_mat("pen_clear_hold", rim_lo=0.02, rim_hi=0.62, spec_mul=0.58, shadow_trans=0.86,
                      rim_col=(118, 128, 142), rim_pow=2.6, rim_blend=0.34, inner_fade_val=0.62, ior=1.45)
    clear_plastic_mat("pen_clear_clip_hold", rim_lo=0.08, rim_hi=0.72, spec_mul=0.70, shadow_trans=0.82,
                      rim_col=(128, 138, 152), rim_pow=2.2, rim_blend=0.38, inner_fade_val=0.55, ior=1.48)
    principled("pen_tube", lin((225, 230, 234)), rough=0.12, spec=0.5, alpha=0.22)
    principled("pen_ink", lin((14, 38, 165)), rough=0.22, spec=0.5)
    principled("pen_blue", lin((12, 52, 216)), rough=0.18, spec=0.70, coat=0.65)
    tl027_spiral_mat("pen_spiral")
    m_lbl = principled("pen_label", (1, 1, 1), rough=0.34, spec=0.45, coat=0.12)
    im_lbl = bpy.data.images.load(os.path.join(HERE, "tex", "tl027_label.png"), check_existing=True)
    tc_lbl = m_lbl.node_tree.nodes.new("ShaderNodeTexCoord")
    tx_lbl = m_lbl.node_tree.nodes.new("ShaderNodeTexImage")
    tx_lbl.image = im_lbl
    tx_lbl.extension = "CLIP"
    tx_lbl.interpolation = "Cubic"
    link(m_lbl, tc_lbl.outputs["UV"], tx_lbl.inputs["Vector"])
    link(m_lbl, tx_lbl.outputs["Color"], m_lbl.node_tree.nodes["Principled BSDF"].inputs["Base Color"])


def record_scene():
    setup_render()
    make_materials()
    make_pen_materials()
    m = principled("pad_side", lin((240, 214, 96)), rough=0.85, spec=0.2)
    wv = node(m, "ShaderNodeTexWave", Scale=260.0, Distortion=1.5, Detail=2.0)
    wv.bands_direction = "Z"
    bump(m, wv.outputs["Fac"], 0.2, 0.002)
    m = principled("pad_top", (1, 1, 1), rough=0.9, spec=0.2)
    image_tex(m, os.path.join(HERE, "tex", "sticky_y.png"), plane="xy")
    bump(m, noise(m, 30, 5).outputs[0], 0.1, 0.003)

    ortho_camera("rec_cam", (0, 0, 60), (0, 0, 0), DESK_W)
    desk = box("desk", (40, 40, 2), "wood", (0, 0, -1))
    area_light("lamp", (-15, 15, 24), (-1, 1, 0), 9, 15000)
    area_light("fill", (30, -30, 40), (0, 0, 0), 30, 1500, (0.7, 0.75, 0.9))
    desk.is_shadow_catcher = True
    out = {"ppc": DPPC}

    # bìa trắng nằm ngang: một bản cho mỗi ngôn ngữ (chữ in trên bìa theo ngôn ngữ app)
    w, h = REC_JC[0], REC_JC[1]
    out["jcard"] = {"cx": REC_JC_PX[0], "cy": REC_JC_PX[1], "w": w * DPPC, "h": h * DPPC, "rot": REC_JC_ROT,
                    "head": REC_JC[2] * DPPC, "spine": REC_JC[3] * DPPC}
    for lang in ("vi", "en"):
        m = principled(f"jcard_blank_{lang}", (1, 1, 1), rough=0.8, spec=0.3)
        image_tex(m, os.path.join(HERE, "tex", f"jcard_blank_{lang}.png"), plane="xy")
        bump(m, noise(m, 40, 5).outputs[0], 0.08, 0.003)
        jc = rec_jcard(f"rjc_{lang}", m)
        x, y = px_w(REC_JC_PX)
        jc.location = (x, y, 0)
        jc.rotation_euler = (0, 0, math.radians(-REC_JC_ROT))
        bpy.context.view_layer.update()
        only([jc, desk])
        out["jcardRect"] = render(f"rec_jcard_{lang}", bbox_px([jc], (20, 20, 46, 46)))
        jc.hide_render = True

    # băng trắng mới: cuộn đầy bên trái (chưa thu gì), cuộn phải chỉ còn lõi
    cx, cy = px_w(CASS_PX)
    root, parts, hubs = cassette("rc", BLANK, (cx, cy, 0), packs=(PACK_MAX, 1.06))
    bpy.context.view_layer.update()
    only(parts + [desk])
    out["cassRect"] = render("rec_cassette", bbox_px(parts, (30, 24, 56, 56)))
    out["label"] = {"cx": to_px((cx + LABEL_DX[BLANK % 7], cy + 0.65, CT))[0],
                    "cy": to_px((cx + LABEL_DX[BLANK % 7], cy + 0.65, CT))[1],
                    "rot": -LABEL_ROT[BLANK % 7], "w": 9.0 * DPPC, "h": 4.4 * DPPC}
    for p in parts:
        p.hide_render = True

    # 2 dải đèn strip hẹp studio (chỉ visible_glossy) tạo đường sáng pha lê sắc mảnh dọc thân nhựa & gờ khía
    # mà KHÔNG phủ màng trắng mờ lên giữa thân bút; nền glossy trung tính tối nhẹ để thép/nhựa giữ tương phản thật.
    m_soft = bpy.data.materials.new("pen_softbox")
    m_soft.use_nodes = True
    m_soft.node_tree.nodes.clear()
    em = m_soft.node_tree.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)
    em.inputs["Strength"].default_value = 4.8
    out_s = m_soft.node_tree.nodes.new("ShaderNodeOutputMaterial")
    link(m_soft, em.outputs[0], out_s.inputs["Surface"])
    softboxes = []
    for name_sb, loc_sb, rot_sb, sz_sb in (
        ("sb_top", (0, 10, 18), (math.radians(-30), 0, 0), (36, 2.2, 0.2)),
        ("sb_bot", (0, -11, 16), (math.radians(34), 0, 0), (36, 1.8, 0.2)),
        ("sb_side", (-12, 0, 16), (0, math.radians(36), 0), (2.2, 34, 0.2)),
    ):
        sb = box(name_sb, sz_sb, m_soft, loc_sb)
        sb.rotation_euler = rot_sb
        sb.visible_camera = False
        sb.visible_diffuse = False
        sb.visible_shadow = False
        sb.visible_transmission = False
        sb.visible_volume_scatter = False
        sb.visible_glossy = True
        softboxes.append(sb)
    # Thế giới riêng cho tia glossy trong lúc render bút: xám lạnh trung tính vừa (không nâu bẩn, không trắng bệt)
    w_nt = SC.world.node_tree
    w_bg = w_nt.nodes["Background"]
    w_out = w_nt.nodes["World Output"]
    w_lp = w_nt.nodes.new("ShaderNodeLightPath")
    w_gl = w_nt.nodes.new("ShaderNodeBackground")
    w_gl.inputs["Color"].default_value = (0.48, 0.50, 0.53, 1.0)
    w_gl.inputs["Strength"].default_value = 0.72
    w_mix = w_nt.nodes.new("ShaderNodeMixShader")
    w_nt.links.new(w_lp.outputs["Is Glossy Ray"], w_mix.inputs["Fac"])
    w_nt.links.new(w_bg.outputs[0], w_mix.inputs[1])
    w_nt.links.new(w_gl.outputs[0], w_mix.inputs[2])
    w_nt.links.new(w_mix.outputs[0], w_out.inputs["Surface"])
    # Dùng mặt hứng bóng phẳng lì không vân gỗ khi render bút để bóng đổ trên tờ giấy J-card & giấy note
    # mịn màng tự nhiên (không in sọc vân gỗ thô vào bóng bút!)
    m_flat_catch = principled("shadow_flat", (0.5, 0.5, 0.5), rough=1.0, spec=0.0)
    desk_orig_mat = desk.data.materials[0]
    desk.data.materials[0] = m_flat_catch
    desk.visible_glossy = False

    # bút và tập note: dựng giữa khung để không bị mép ảnh cắt, QML đặt về chỗ nằm và cầm lên viết.
    # Ghi lại vị trí ngòi trong ảnh để QML đưa ngòi tới đúng dòng đang viết.
    pp = pen("pn")
    pv = empty("pn_root")
    for p in pp + cutters_of("pn"):
        p.parent = pv
    pv.location = (-PEN_LEN / 2, 0, 0)
    pv.rotation_euler = (0, 0, math.radians(-REC_PEN_ROT))
    bpy.context.view_layer.update()
    only(pp + [desk] + softboxes)
    prect = render("rec_pen", bbox_px(pp, (24, 24, 40, 40)))
    tip = to_px(pv.matrix_world @ Vector((0, 0, PEN_R)))
    ctr = to_px(pv.matrix_world @ Vector((PEN_LEN / 2, 0, PEN_R)))
    out["pen"] = {"rect": prect, "tip": [tip[0] - prect[0], tip[1] - prect[1]], "mid": [ctr[0] - prect[0], ctr[1] - prect[1]],
                  "rest": list(REC_PEN_PX), "rot": REC_PEN_ROT}
    for p in pp:
        p.hide_render = True

    # bút đang cầm viết: tay phải cầm thì bút dựng xiên chừng 55 độ so với mặt giấy, thân chĩa về phía tay
    # (xuống phải trên màn). Gắn 2 dải đèn strip song song với trục bút nghiêng để tạo 2 đường chỉ sáng
    # pha lê sắc nét dọc suốt thân nhựa và các đốt khía cầm khi viết trên nền giấy kem sáng.
    pp = pen("ph", clear_mat="pen_clear_hold", clip_mat="pen_clear_clip_hold")
    pv = empty("ph_root")
    hold_strips = []
    for name_hs, loc_hs, rot_hs, sz_hs in (
        ("hs_hi1", (7.0, 5.2, 6.5), (math.radians(-38), 0, 0), (20.0, 1.35, 0.15)),
        ("hs_hi2", (7.0, -5.8, 5.5), (math.radians(44), 0, 0), (20.0, 1.05, 0.15)),
    ):
        hs = box(name_hs, sz_hs, m_soft, loc_hs)
        hs.rotation_euler = rot_hs
        hs.visible_camera = False
        hs.visible_diffuse = False
        hs.visible_shadow = False
        hs.visible_transmission = False
        hs.visible_volume_scatter = False
        hs.visible_glossy = True
        hs.parent = pv
        hold_strips.append(hs)
    for p in pp + cutters_of("ph"):
        p.parent = pv
    pv.rotation_euler = (0, math.radians(-REC_HOLD_TILT), math.radians(-REC_HOLD_AZ))
    bpy.context.view_layer.update()
    tipw = pv.matrix_world @ Vector((0, 0, PEN_R))          # tâm viên bi ở đầu ngòi
    pv.location = (-tipw.x, -tipw.y, 0.02 - tipw.z)
    bpy.context.view_layer.update()
    # Hạ nền glossy xuống trung tính đậm vừa để 2 vệt strip trắng nổi bật sắc nét trên thành nhựa,
    # đồng thời mở rộng nguồn đèn chính + tăng đèn fill để bóng bút nghiêng trên giấy kem tan mềm tự nhiên (không đen kịt thô)
    w_gl.inputs["Color"].default_value = (0.28, 0.31, 0.36, 1.0)
    w_gl.inputs["Strength"].default_value = 0.55
    lamp_obj = bpy.data.objects["lamp"]
    fill_obj = bpy.data.objects["fill"]
    lamp_sz_orig, fill_en_orig = lamp_obj.data.size, fill_obj.data.energy
    lamp_obj.data.size = 16.0
    fill_obj.data.energy = 5200.0
    only(pp + [desk] + hold_strips)
    hrect = render("rec_pen_hold", bbox_px(pp, (24, 24, 260, 260)))
    lamp_obj.data.size = lamp_sz_orig
    fill_obj.data.energy = fill_en_orig
    tip = to_px(pv.matrix_world @ Vector((0, 0, PEN_R)))
    out["penHold"] = {"rect": hrect, "tip": [tip[0] - hrect[0], tip[1] - hrect[1]], "tilt": REC_HOLD_TILT, "az": REC_HOLD_AZ}
    for p in pp + softboxes + hold_strips:
        p.hide_render = True
    desk.data.materials[0] = desk_orig_mat
    desk.visible_glossy = True
    w_nt.links.new(w_bg.outputs[0], w_out.inputs["Surface"])

    pad = sticky_pad("pd")
    pr = empty("pd_root")
    for p in pad:
        p.parent = pr
    pr.rotation_euler = (0, 0, math.radians(-REC_PAD_ROT))
    bpy.context.view_layer.update()
    only(pad + [desk])
    drect = render("rec_pad", bbox_px(pad, (24, 24, 40, 40)))
    c = to_px((0, 0, 0.87))
    out["pad"] = {"rect": drect, "mid": [c[0] - drect[0], c[1] - drect[1]], "rest": list(REC_PAD_PX), "side": 7.6 * DPPC,
                  "rot": REC_PAD_ROT}
    LAYOUT["record"] = out


# ---------------------------------------------------------------- wall + shelf scene
WPPC = 18
WALL_W, WALL_H = W / WPPC, H / WPPC
TILT = math.radians(8)
SHELF_Z = 4.2                         # mặt trên tấm kệ
CASE = (1.7, 6.9, 10.9)               # dày, sâu, cao của hộp băng đứng
CASE_X0, CASE_GAP = 4.0, 2.25
CASE_FRONT_Y = -12.5
TIP_FRAMES = 6          # số khung ảnh render sẵn cho nhịp ngả
TIP_DEG = 0.0           # góc ngả thêm khi rút ra (0: rút thẳng)
# rê chuột: hộp rút ra chừng này cm. Đã thử 1.0 / 1.2 / 1.8 cm, có và không nhấc: rút sâu thì thành nhựa
# trong nhìn xuyên vào khe tối giữa hai hộp, chân và mép trái đen sầm; 1 cm là vừa đủ thấy mà vẫn sáng
PULL_CM = float(os.environ.get("NUTSTY_PULL", "1.0"))
LIFT_CM = float(os.environ.get("NUTSTY_LIFT", "0"))   # nhấc hộp khỏi mặt kệ khi rút


CASE_DX = [0.0, 0.08, -0.05, 0.03, -0.06, 0.05, -0.02]
CASE_TWIST = [0.8, -1.5, 0.5, -0.8, 1.6, -0.4, 1.1]      # độ, hộp xếp không thẳng hàng


def norelco(tag, i, x, wrapped, old=False):
    """Hộp băng nhựa trong đứng trên kệ, gáy J-card quay ra ngoài."""
    w, d, h = CASE
    x += CASE_DX[i]
    cx, cy, cz = x + w / 2, CASE_FRONT_Y + d / 2, SHELF_Z + h / 2
    parts = []
    outer = box(f"{tag}_case", (w, d, h), "clear", (cx, cy, cz), bevel=0.08)
    cut(outer, box(f"cutter_{tag}_inner", (w - 0.24, d - 0.24, h - 0.24), "inner", (cx, cy, cz)))
    parts.append(outer)
    # gáy J-card ngay sau thành trước
    sp = box(f"{tag}_spine", (1.32, 0.02, 10.3), label_mat("spine", i), (cx, CASE_FRONT_Y + 0.16, cz))
    parts.append(sp)
    # mặt J-card ôm theo một bên hông
    parts.append(box(f"{tag}_jside", (0.02, d - 0.34, 10.3), "paper", (cx + w / 2 - 0.16, cy, cz)))
    # cuộn băng nằm bên trong
    parts.append(box(f"{tag}_tape", (1.2, 6.35, 10.2), "shell", (cx - 0.1, cy + 0.12, cz), bevel=0.06))
    if wrapped:
        wm = "wrap_old" if old else "wrap"
        parts.append(box(f"{tag}_wrap", (w + 0.06, d + 0.06, h + 0.06), wm, (cx, cy, cz), bevel=0.1))
        # dải xé đỏ chạy vòng dưới màng, sát đầu hộp: nhìn là biết băng chưa bóc
        tz = cz + h / 2 - 0.55
        parts.append(box(f"{tag}_tear", (w + 0.075, d + 0.075, 0.22), "tear_old" if old else "tear", (cx, cy, tz), bevel=0.03, seg=1))
        # đường hàn màng chạy dọc mép gáy: lớp màng gấp đôi nên đục hơn
        parts.append(box(f"{tag}_seam", (0.22, 0.02, h + 0.05), wm, (cx + w / 2 - 0.2, cy - d / 2 - 0.045, cz)))
    pivot = empty(f"{tag}_pivot", (cx, cy, SHELF_Z))
    for o in parts + cutters_of(tag):
        o.location = Vector(o.location) - pivot.location
        o.parent = pivot
    pivot.rotation_euler = (0, 0, math.radians(CASE_TWIST[i]))
    return parts, sp


def wall_scene():
    setup_render()
    make_materials()
    make_pen_materials()
    tape_a = tape_mat("masking", os.path.join(HERE, "tape.png"))
    tape_b = tape_mat("masking_b", os.path.join(HERE, "tape_b.png"))
    # camera nhìn thẳng vào tường, chúi xuống 8 độ để thấy mặt kệ
    dist = 120
    cz = WALL_H / 2
    loc = (WALL_W / 2, -dist * math.cos(TILT), cz + dist * math.sin(TILT))
    ortho_camera("wall_cam", loc, (math.pi / 2 - TILT, 0, 0), WALL_W)
    wall = box("wall", (150 if WIDE else 80, 1, 70), "plaster", (WALL_W / 2, 0.5, WALL_H / 2))
    # đèn bàn nhỏ ở trên bên trái, sát tường: vùng sáng ấm rồi tối dần ra mép
    area_light("lamp", (WALL_W * 0.26, -22, WALL_H + 9), (WALL_W * 0.42, 0, WALL_H * 0.5), 7, 52000)
    area_light("fill", (WALL_W * 0.85, -90, 15), (WALL_W / 2, 0, WALL_H / 2), 40, 5000, (0.65, 0.72, 0.9))

    # tấm kệ gỗ + hai ke sắt
    plank = box("plank", (WALL_W - 3, 15, 2.2), "shelfwood", (WALL_W / 2, -7.5, SHELF_Z - 1.1), bevel=0.15)
    brackets = []
    for x in (8, WALL_W - 8):
        brackets.append(box(f"brk_v{x}", (0.5, 0.5, 9), "bracket", (x, -0.25, SHELF_Z - 2.2 - 4.5), bevel=0.05))
        brackets.append(box(f"brk_h{x}", (0.5, 11, 0.5), "bracket", (x, -5.5, SHELF_Z - 2.45), bevel=0.05))
        b = box(f"brk_d{x}", (0.4, 12, 0.4), "bracket", (x, -4.2, SHELF_Z - 6.4), bevel=0.05)
        b.rotation_euler = (math.radians(-36), 0, 0)
        brackets.append(b)

    items, holes, texts = [], {}, {}
    groups = {}            # mảng trên tường -> các vật của nó; app chỉ hiện mảng nào có dữ liệu

    def group(name, start):
        groups[name] = items[start:]

    def on_wall(o, x, z, rot=0.0, lift=0.0, depth=0.0):
        o.location = (x, -depth, z)
        o.rotation_euler = (math.radians(lift), math.radians(rot), 0)
        items.append(o)
        return o

    def paper_item(name, size, mat, x, z, rot, lift=2.0, thick=0.03, curl=0.0, corner=0.0, curl_from=0.28):
        if curl or corner:
            o = sheet(name, size, thick, mat, curl, corner, curl_from)
        else:
            o = box(name, (size[0], thick, size[1]), mat, (0, 0, 0), bevel=0.01, seg=1)
        o["thick"] = thick
        # mép trên áp tường, mép dưới hơi tách ra (giấy dán bằng băng keo ở trên)
        return on_wall(o, x, z, rot, -lift, thick / 2 + 0.02 + size[1] / 2 * math.sin(math.radians(lift)))

    def quad_px(o, w, h, inset=0.0):
        """Tâm, cỡ và góc xoay (px logic) của vùng w x h cm ở giữa vật o trên mặt tường."""
        bpy.context.view_layer.update()
        mw = o.matrix_world
        c = to_px(mw @ Vector((0, -0.05, inset)))
        a = to_px(mw @ Vector((-w / 2, -0.05, inset)))
        b = to_px(mw @ Vector((w / 2, -0.05, inset)))
        ang = math.degrees(math.atan2(b[1] - a[1], b[0] - a[0]))
        return {"cx": c[0], "cy": c[1], "w": w * WPPC, "h": h * WPPC * math.cos(TILT), "rot": ang}

    def holdout_photo(name, host, w, h, dz):
        ph = box(name, (w, 0.004, h), "card", (0, 0, 0))
        ph.parent = host
        ph.location = (0, -host.get("thick", 0.06) / 2 - 0.004, dz)
        ph.is_holdout = True
        items.append(ph)
        return ph

    def strip(name, x, z, length, rot, mat=None, depth=0.09):
        o = box(name, (length, 0.01, 1.5), mat or tape_a, (0, 0, 0))
        return on_wall(o, x, z, rot, 0, depth)

    # nhóm 1: ba bài nghe nhiều nhất (polaroid 8.8 x 10.7, ảnh 7.9 x 7.9)
    tops = [(6.6, 33.6, -3.0), (16.0, 33.0, 2.2), (25.4, 33.8, -1.2)]
    for k, (x, z, r) in enumerate(tops):
        g0 = len(items)
        p = paper_item(f"pol{k}", (8.8, 10.7), "polaroid_" + "aba"[k], x, z, r, lift=(0.8, 0.5, 1.1)[k], thick=0.08)
        holdout_photo(f"pol{k}_ph", p, 7.9, 7.9, 1.0)
        strip(f"pol{k}_tape", x + 0.2 * k, z + 5.3, 4.4, r + 4 - 3 * k, tape_b, depth=0.24)
        holes[f"top{k}"] = quad_px(p, 7.9, 7.9, 1.0)
        texts[f"top{k}"] = quad_px(p, 7.9, 2.2, -4.0)
        group(f"top{k}", g0)
    g0 = len(items)
    strip("cap_top", 10.5, 40.6, 9.5, -2.0)
    texts["capTop"] = quad_px(items[-1], 9.0, 1.5)
    group("capTop", g0)

    # nhóm 2: album nghe trọn nhiều nhất, bìa cứng ghim 2 đinh
    g0 = len(items)
    alb = paper_item("album", (11.5, 11.5), "card", 38.0, 32.8, 1.2, lift=0.8, thick=0.25)
    holdout_photo("album_ph", alb, 11.4, 11.4, 0)
    holes["album"] = quad_px(alb, 11.4, 11.4)
    pins = []
    for k, dx in enumerate((-4.6, 4.6)):
        hd = cyl(f"pin{k}", 0.42, 0.5, "pinhead", (0, 0, 0), r2=0.34)
        hd.rotation_euler = (math.radians(90), 0, 0)
        bpy.context.view_layer.update()
        p = alb.matrix_world @ Vector((dx, -0.4, 4.6))
        hd.location = (p.x, -0.55, p.z)
        items.append(hd)
        pins.append(hd)
    strip("cap_album", 38.0, 40.6, 9.8, 1.5)
    texts["capAlbum"] = quad_px(items[-1], 9.4, 1.5)
    group("album", g0)

    # nhóm 3: nghệ sĩ nghe nhiều nhất (polaroid lớn)
    g0 = len(items)
    art = paper_item("artist", (9.6, 11.8), "polaroid_b", 49.6, 32.9, 2.4, lift=0.9, thick=0.08)
    holdout_photo("artist_ph", art, 8.6, 8.9, 1.1)
    holes["artist"] = quad_px(art, 8.6, 8.9, 1.1)
    texts["artist"] = quad_px(art, 8.6, 2.0, -4.6)
    strip("artist_tape", 49.4, 38.9, 3.6, -6, tape_b, depth=0.26)
    strip("cap_artist", 49.0, 41.3, 7.8, 2.5)
    texts["capArtist"] = quad_px(items[-1], 7.2, 1.5)
    group("artist", g0)

    # hàng dưới: hai câu lyric trên giấy note
    for k, (x, z, r, m) in enumerate(((6.0, 21.4, 2.0, "sticky_y"), (14.9, 21.0, -2.5, "sticky_p"))):
        # dải keo trên cùng dính phẳng vào tường, phần dưới uốn ra một chiều
        g0 = len(items)
        s = paper_item(f"sticky{k}", (7.6, 7.6), m, x, z, r, lift=0.0, thick=0.006,
                       curl=(0.16, 0.1)[k], curl_from=0.6)
        texts[f"lyric{k}"] = quad_px(s, 7.0, 6.4)
        group(f"lyric{k}", g0)

    # mới tìm ra tuần này: polaroid nhỏ + sticker đỏ
    for k, (x, z, r) in enumerate(((27.4, 20.6, -2.0), (35.2, 20.9, 2.6))):
        g0 = len(items)
        p = paper_item(f"new{k}", (7.0, 8.5), "polaroid_" + "ab"[k], x, z, r, lift=(0.6, 1.0)[k], thick=0.08)
        holdout_photo(f"new{k}_ph", p, 6.2, 6.2, 0.8)
        holes[f"new{k}"] = quad_px(p, 6.2, 6.2, 0.8)
        texts[f"new{k}"] = quad_px(p, 6.2, 1.6, -3.25)
        # ghim bấm mũ dẹt nhựa đỏ găm góc ảnh; chữ "mới" in trắng trên mặt mũ như nhãn hiệu (QML viết)
        bpy.context.view_layer.update()
        q = p.matrix_world @ Vector((2.75, -0.1, 3.45))
        cap = cyl(f"new{k}_pin_cap", 0.95, 0.3, "pinred", (q.x, -0.5, q.z), n=64, r2=0.9)
        cap.rotation_euler = (math.radians(90), 0, 0)
        md = cap.modifiers.new("bevel", "BEVEL")
        md.width, md.segments = 0.08, 3
        items.append(cap)
        neck = cyl(f"new{k}_pin_neck", 0.32, 0.4, "pinred", (q.x, -0.18, q.z), n=32, r2=0.38)
        neck.rotation_euler = (math.radians(90), 0, 0)
        items.append(neck)
        c = to_px((q.x, -0.66, q.z))
        texts[f"sticker{k}"] = {"cx": c[0], "cy": c[1], "w": 1.6 * WPPC, "h": 1.6 * WPPC, "rot": (-12.0, 9.0)[k]}
        group(f"new{k}", g0)
    g0 = len(items)
    strip("cap_new", 27.5, 26.2, 8.4, -1.5)
    texts["capNew"] = quad_px(items[-1], 8.0, 1.5)
    group("capNew", g0)

    # tổng tháng: mẩu giấy vở xé
    g0 = len(items)
    scrap = paper_item("scrap", (9.4, 6.6), "scrap", 48.6, 21.0, -1.8, lift=0.5, thick=0.01, corner=0.45)
    texts["month"] = quad_px(scrap, 8.4, 5.8)
    strip("scrap_tape", 48.6, 24.2, 4.0, 3, tape_b, depth=0.16)
    group("month", g0)

    # nhãn kệ trên mép trước tấm kệ
    g0 = len(items)
    shelf_cap = box("cap_shelf", (8.0, 0.01, 1.4), tape_a, (0, 0, 0))
    shelf_cap.location = (36.0, -15.02, SHELF_Z - 1.0)
    shelf_cap.rotation_euler = (0, math.radians(-1.0), 0)
    items.append(shelf_cap)
    texts["capShelf"] = quad_px(shelf_cap, 7.6, 1.4)
    group("capShelf", g0)

    room = [wall, plank] + brackets
    holdouts = [o for o in items if o.name.endswith("_ph")]
    new = [i < 2 for i in range(N_TAPES)]       # hai cuộn đầu mới gửi, còn bọc màng

    # hộp giày đựng băng cũ khi kệ đầy: thân mở miệng + nắp đặt lệch, đứng cuối kệ
    BX, BW, BD, BH = 44.0, 15.5, 10.0, 7.6
    by = -1.2 - BD / 2
    body = box("shoe_body", (BW, BD, BH), "shoebox", (BX, by, SHELF_Z + BH / 2), bevel=0.12)
    cut(body, box("cutter_shoe_in", (BW - 0.5, BD - 0.5, BH), "inner", (BX, by, SHELF_Z + BH / 2 + 0.3)))
    inner = box("shoe_inner", (BW - 0.52, BD - 0.52, 0.2), "shoebox_in", (BX, by, SHELF_Z + 0.4))
    lid = box("shoe_lid", (BW + 0.5, BD + 0.5, 2.6), "shoebox", (0, 0, 0), bevel=0.12)
    cut(lid, box("cutter_shoe_lid", (BW + 0.1, BD + 0.1, 2.6), "inner", (0, 0, -0.35)))
    lid.location = (BX - 0.35, by + 0.1, SHELF_Z + BH - 0.95 + 0.12)
    lid.rotation_euler = (0, math.radians(-0.8), math.radians(1.0))
    label = box("shoe_label", (6.4, 0.03, 2.6), "paper", (BX + 1.6, by - BD / 2 - 0.03, SHELF_Z + BH * 0.42))
    label.rotation_euler = (0, math.radians(-2.0), 0)
    shoe = [body, inner, label]

    # mẩu phiếu viết tay dựng ở ô trống khi băng hết hạn đã gửi trả (đặt ở ô 0, QML dời sang ô khác)
    slip = sheet("slip", (2.7, 3.6), 0.02, "paper", curl=0.1, curl_from=0.5)
    slip.location = (CASE_X0 + 0.1, CASE_FRONT_Y - 1.4, SHELF_Z + 1.95)
    slip.rotation_euler = (math.radians(-12), math.radians(5), 0)

    # bộ "thu băng tặng bạn" đặt gọn bên trái chỗ bé Leo đứng khi mở hộp giày (x≈355..545 px),
    # cuộn băng lùi về sau (y=-5.6) còn bút bi đặt hẳn phía trước sát mép kệ (y=-12.6, lệch +7°) để chừa khe hở >3 cm không xuyên nhau
    wb_root, wb_parts, _ = cassette("wb", BLANK, (0, 0, 0), packs=(PACK_MAX, 1.06))
    wb_root.rotation_mode = "XYZ"
    wb_root.rotation_euler = (math.radians(73), 0, math.radians(6))
    wb_root.location = (25.0, -5.6, SHELF_Z + CH / 2 * math.sin(math.radians(73)) + 0.02)

    wp_parts = pen("wp", clear_mat="pen_clear_hold", clip_mat="pen_clear_clip_hold")
    wp_spin = empty("wp_spin")
    for p in wp_parts + cutters_of("wp"):
        p.location = (p.location.x, p.location.y, p.location.z - PEN_R)
        p.parent = wp_spin
    wp_spin.rotation_euler = (math.radians(-58), 0, 0)       # xoay quanh đúng trục thân bút để tem & kẹp hướng ra camera
    wp_root = empty("wp_root")
    wp_spin.parent = wp_root
    wp_root.rotation_euler = (0, 0, math.radians(7))         # nằm gọn phía trước mặt băng, cách vỏ băng >3 cm
    wp_root.location = (19.6, -12.6, SHELF_Z + PEN_R + 0.01)
    rec_kit = wb_parts + wp_parts

    def build(i, wrapped, old=False):
        tag = f"case{i}{'w' if wrapped else ''}{'o' if old else ''}"
        parts, sp = norelco(tag, i, CASE_X0 + i * CASE_GAP, wrapped, old)
        return parts, sp

    default = [build(i, new[i]) for i in range(N_TAPES)]
    alt = [build(i, not new[i]) for i in range(N_TAPES)]
    aged = {i: build(i, True, True) for i in range(N_TAPES) if new[i]}
    every = [p for ps, _ in default + alt for p in ps] + [p for ps, _ in aged.values() for p in ps]
    bpy.context.view_layer.update()
    catch = [wall, plank]

    def show(extra, scene=True, deco=False):
        only((room if scene else []) + (items if deco else []) + extra)
        reset_flags(room + items + every + shoe + [lid, slip] + rec_kit)
        for h in holdouts:
            h.is_holdout = True

    def sprite(name, objs, margin=(14, 14, 30, 30)):
        """Vật riêng trên nền trong suốt, tường và kệ chỉ hứng bóng."""
        show(objs + catch)
        for c in catch:
            c.is_shadow_catcher = True
        r = render(name, bbox_px(objs, margin))
        for c in catch:
            c.is_shadow_catcher = False
        return r

    # tường + kệ trống trơn: không giấy dán, không hộp. Giấy và hộp ghép đè theo dữ liệu
    show([])
    render("wall_bg")
    # dãy hộp xếp từ trái: shelf<n> là n hộp đầu (hộp còn bọc màng như mặc định)
    allp = [p for ps, _ in default + alt for p in ps]
    # khung rộng: bóng và ánh hắt của dãy hộp lan khá xa, cắt sát là thấy đường đứt
    shelf_crop = bbox_px(allp, (70, 34, 80, 40))
    for n in range(N_TAPES + 1):
        if QUICK and n not in (0, 2, N_TAPES):
            continue
        show([p for ps, _ in default[:n] for p in ps])
        render(f"shelf{n}", shelf_crop)

    # từng mảng trên tường: ảnh rời, app hiện mảng nào có dữ liệu
    gr = {}
    for name, objs in groups.items():
        gr[name] = sprite(f"w_{name}", objs)

    # bộ băng trắng + bút bi đặt giữa kệ: lối vào bàn thu băng tặng bạn
    rec_kit_rect = sprite("wall_rec", rec_kit, (36, 40, 40, 24))
    rec_kit_tape = list(bbox_px(wb_parts))
    # chiếu chính xác dòng kẻ đầu tiên trên nhãn băng (ngay cạnh ô [A], phía trên cửa sổ) ra toạ độ px logic
    lp_a = to_px(wb_root.matrix_world @ Vector((-3.1, 2.12, CT + 0.03)))
    lp_b = to_px(wb_root.matrix_world @ Vector((4.1, 2.12, CT + 0.03)))
    rec_kit_line = [lp_a[0], lp_a[1], lp_b[0], lp_b[1]]

    # hộp giày: thân và nắp tách rời để nhấc nắp
    shoe_rect = sprite("shoe", shoe + [lid], (14, 14, 80, 46))
    # nhấc nắp: thân hộp (lộ lòng hộp) và nắp trơn không bóng, cùng camera nên đặt đúng chỗ
    body_rect_px = bbox_px(shoe + [lid], (14, 14, 80, 46))
    show(shoe + catch)
    for c in catch:
        c.is_shadow_catcher = True
    body_rect = render("shoe_body", body_rect_px)
    for c in catch:
        c.is_shadow_catcher = False
    # thân lúc đóng: nắp tắt với camera nhưng vẫn đổ bóng lên thân và tường. Nhấc nắp thì hoà sang shoe_body
    lid.visible_camera = False
    lid.visible_glossy = False
    show(shoe + [lid] + catch)
    for c in catch:
        c.is_shadow_catcher = True
    closed_rect = render("shoe_closed", body_rect_px)
    for c in catch:
        c.is_shadow_catcher = False
    lid.visible_camera = True
    lid.visible_glossy = True
    # nắp: mọi thứ khác là holdout (vẫn chiếu sáng, chỉ trong suốt với camera) nên nắp sáng y như trong ảnh nguyên hộp
    show(shoe + [lid])
    for o in room + shoe:
        o.is_holdout = True
    lid_rect = render("shoe_lid", bbox_px([lid], (4, 4, 4, 4)))
    bpy.context.view_layer.update()
    rim = to_px((BX, by - BD / 2, SHELF_Z + BH))
    bpy.context.view_layer.update()
    shoe_text = quad_px(label, 6.0, 2.3)
    others_all = [p for ps, _ in default for p in ps]
    # phiếu gửi trả: chỉ phiếu, hộp các ô bên cạnh vẫn hứng bóng
    show([slip] + catch)
    for c in catch:
        c.is_shadow_catcher = True
    slip_rect = render("slip", bbox_px([slip], (10, 10, 22, 22)))
    for c in catch:
        c.is_shadow_catcher = False
    bpy.context.view_layer.update()
    slip_text = quad_px(slip, 2.5, 3.2)

    # mỗi chỗ trên kệ: ba mảnh ảnh đè lên nền (trống / hộp trần / hộp còn màng)
    # và hai ảnh hộp cắt rời để nhấc lên, bay xuống bàn
    cases = []
    for i in range(N_TAPES):
        if QUICK and i > 1:
            break
        others = [p for j, (ps, _) in enumerate(default) if j != i for p in ps]
        plain = (alt if new[i] else default)[i][0]
        wrap = (default if new[i] else alt)[i][0]
        old = aged[i][0] if i in aged else None
        # hộp hàng xóm là holdout: vẫn chắn sáng, đổ bóng, nhưng điểm ảnh của chúng trong suốt.
        # ảnh vá ô chỉ chứa hộp này + tường/kệ quanh nó, hàng xóm thật (bóc màng, ố vàng...) lộ ra từ ảnh nền
        def hold(extra):
            show(others + extra)
            for o in others:
                o.is_holdout = True

        # holdout nhìn qua nhựa trong (khúc xạ) cũng ra đen: màu lấy từ lượt hàng xóm hiện thật,
        # kênh alpha lấy từ lượt hàng xóm là holdout (_m). make_cutouts.py ghép hai lượt lại
        def slot_render(name, extra):
            hold(extra)
            r = render(name + "_m", crop)
            show(others + extra)
            render(name, crop)
            return r
        pv = Vector((0, CASE_FRONT_Y, SHELF_Z))

        def tilt(parts, u):
            # rút hộp ra phía mình u (0..1) quãng PULL_CM; gáy vẫn quay ra ngoài, đọc được.
            # không ngả: gáy ngả xuống là quay khỏi đèn, tối sầm khác hẳn hàng xóm
            deg = TIP_DEG * u
            T = (Matrix.Translation((0, -PULL_CM * u, LIFT_CM * u)) @ Matrix.Translation(pv)
                 @ Matrix.Rotation(math.radians(deg), 4, "X") @ Matrix.Translation(-pv))
            keep = [o.matrix_world.copy() for o in parts]
            for o in parts:
                o.matrix_world = T @ o.matrix_world
            bpy.context.view_layer.update()
            return keep

        def untilt(parts, keep):
            for o, m in zip(parts, keep):
                o.matrix_world = m
            bpy.context.view_layer.update()
        # khung ô phủ cả tư thế ngả hẳn để hộp ngả không tràn ra ngoài ảnh
        k = tilt(plain, 1)
        tb = bbox_px(plain)
        untilt(plain, k)
        rb = bbox_px(plain + wrap)
        crop = (min(rb[0], tb[0]) - 12, min(rb[1], tb[1]) - 16, max(rb[2], tb[2]) + 40, max(rb[3], tb[3]) + 22)
        entry = {"spine": list(bbox_px([default[i][1]])), "new": new[i]}
        entry["slot"] = slot_render(f"slot{i}_empty", [])
        slot_render(f"slot{i}_plain", plain)
        slot_render(f"slot{i}_wrap", wrap)
        cut_rect = bbox_px(plain + wrap, (3, 3, 3, 3))
        show(plain, scene=False)
        entry["cut"] = render(f"case{i}", cut_rect)
        show(wrap, scene=False)
        render(f"case{i}w", cut_rect)
        if old:
            slot_render(f"slot{i}_old", old)
            show(old, scene=False)
            render(f"case{i}o", cut_rect)
        # rê chuột: hộp rút ra phía mình. Như ảnh động sản phẩm của Apple, mỗi tư thế
        # render sẵn trọn vẹn (hộp, bóng tiếp xúc, bóng đổ lên tường) rồi QML lật khung theo nhịp ngả
        entry["tipSpine"] = []
        for f in range(1, TIP_FRAMES + 1):
            u = f / TIP_FRAMES
            sp = default[i][1]
            for tag, parts in (("plain", plain), ("wrap", wrap), ("old", old)):
                if not parts:
                    continue
                k = tilt(parts, u)
                slot_render(f"slot{i}_{tag}_t{f}", parts)
                untilt(parts, k)
            k = tilt([sp], u)
            entry["tipSpine"].append(list(bbox_px([sp])))
            untilt([sp], k)
        # cuộn khác đứng ở ô này (kéo thả sắp xếp kệ, lôi từ hộp giày lên): chỉ khác giấy gáy, hình học
        # giữ nguyên nên alpha dùng lại slot{i}_plain*_m (make_cutouts.py), ở đây chỉ render lượt màu
        spo = next(p for p in plain if p.name.endswith("_spine"))
        mat0 = spo.data.materials[0]
        for a in range(N_ART):
            if a == i:
                continue
            spo.data.materials[0] = label_mat("spine", a)
            for f in range(TIP_FRAMES + 1):
                k = tilt(plain, f / TIP_FRAMES) if f else None
                show(others + plain)
                render(f"slot{i}_a{a}" + (f"_t{f}" if f else ""), crop)
                if k:
                    untilt(plain, k)
        spo.data.materials[0] = mat0
        cases.append(entry)
    LAYOUT["wall"] = {"ppc": WPPC, "holes": holes, "texts": texts, "cases": cases, "groups": gr,
                      "shelfRect": shelf_crop, "colW": CASE_GAP * WPPC,
                      "recKit": {"rect": rec_kit_rect, "tape": rec_kit_tape, "line": rec_kit_line},
                      "shoe": {"rect": shoe_rect, "text": shoe_text, "body": body_rect, "lid": lid_rect, "rimY": rim[1]},
                      "slip": {"rect": slip_rect, "text": slip_text, "slot0x": CASE_X0, "gap": CASE_GAP * WPPC},
                      "shelfTop": to_px((WALL_W / 2, -15, SHELF_Z))[1]}


# ---------------------------------------------------------------- main
os.makedirs(OUT, exist_ok=True)
if WHAT in ("desk", "all"):
    desk_scene()
if WHAT in ("record", "all"):
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    record_scene()
if WHAT in ("wall", "all"):
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    wall_scene()

path = os.path.join(OUT, "layout.js")
old = {}
if os.path.exists(path):
    with open(path, encoding="utf-8") as f:
        txt = f.read()
    try:
        old = json.loads(txt[txt.index("{"):txt.rindex("}") + 1])
    except ValueError:
        old = {}
old.update(LAYOUT)
with open(path, "w", encoding="utf-8") as f:
    f.write(".pragma library\n// Sinh bởi render_assets.py: toạ độ px logic của từng thứ đã render.\nvar L = ")
    f.write(json.dumps(old, indent=1))
    f.write(";\n")
print("done", WHAT)
