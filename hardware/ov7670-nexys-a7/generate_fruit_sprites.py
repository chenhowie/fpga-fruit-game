"""Generate original rotating fruit sprites with Blender's CPU renderer.

Run blender -b --factory-startup -t 4 -P generate_fruit_sprites.py -- fruit_sprites.mem
"""
from collections import Counter
import math
from pathlib import Path
import sys
import tempfile

import bpy
from mathutils import Vector


def material(name, color, roughness):
    item = bpy.data.materials.new(name)
    item.diffuse_color = (*color, 1)
    item.use_nodes = True
    bsdf = item.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    bsdf.inputs["Roughness"].default_value = roughness
    return item


def mesh(kind):
    if kind == 0:
        colors = ((0.47, 0.008, 0.025), (0.34, 0.004, 0.016), (0.64, 0.015, 0.037))
        roughness = 0.23
    elif kind == 1:
        colors = ((0.99, 0.21, 0.009), (1.0, 0.28, 0.012), (0.82, 0.145, 0.006))
        roughness = 0.52
    else:
        colors = ((0.048, 0.27, 0.013), (0.22, 0.55, 0.027), (0.011, 0.11, 0.009))
        roughness = 0.41
    bpy.ops.mesh.primitive_uv_sphere_add(segments=64, ring_count=32)
    obj = bpy.context.object
    for i, color in enumerate(colors):
        obj.data.materials.append(material(f"Skin {kind}.{i}", color, roughness))
    for face in obj.data.polygons:
        p = face.center
        longitude = math.atan2(p.z, p.x)
        if kind == 2:
            stripe = math.sin(7 * longitude + 2.3 * p.y + 0.5 * math.sin(11 * p.y))
            face.material_index = 1 if stripe > 0.66 else 2 if stripe < -0.68 else 0
        elif kind == 1:
            face.material_index = 1 if face.index % 9 == 0 else 2 if face.index % 13 == 0 else 0
        else:
            face.material_index = 1 if math.cos(longitude + p.y) < -0.25 else 0
        face.use_smooth = True
    for v in obj.data.vertices:
        p = v.co
        if kind == 0:
            p.x *= 0.98 + 0.08 * p.y
            p.y *= 0.96
        elif kind == 1:
            p.y *= 0.97
        else:
            p.y *= 0.91
    return obj


def aim(obj, point):
    obj.rotation_euler = (Vector(point) - obj.location).to_track_quat("-Z", "Y").to_euler()


def rgb(value):
    return (value >> 8, (value >> 4) & 15, value & 15)


def pack_palette(lines, path):
    texels, palette = [], []
    for kind in range(3):
        pixels = [int(word, 16) for line in lines[256 * kind:256 * (kind + 1)] for word in line.split()]
        counts = Counter(word & 0xfff for word in pixels if word)
        bins = [list(counts)]
        while len(bins) < 31:
            ranges = [max(max(rgb(c)[axis] for c in colors) - min(rgb(c)[axis] for c in colors)
                          for axis in range(3)) for colors in bins]
            index = max(range(len(bins)), key=lambda i: ranges[i] * sum(counts[c] for c in bins[i]))
            colors = bins.pop(index)
            if len(colors) < 2:
                bins.insert(index, colors)
                break
            axis = max(range(3), key=lambda j: max(rgb(c)[j] for c in colors) - min(rgb(c)[j] for c in colors))
            colors.sort(key=lambda c: rgb(c)[axis])
            middle_weight = sum(counts[c] for c in colors) / 2
            accumulated = 0
            split = 1
            for i, color in enumerate(colors[:-1], 1):
                accumulated += counts[color]
                split = i
                if accumulated >= middle_weight:
                    break
            bins.extend((colors[:split], colors[split:]))
        levels = [0]
        for colors in bins:
            weight = sum(counts[c] for c in colors)
            channels = [round(sum(rgb(c)[axis] * counts[c] for c in colors) / weight) for axis in range(3)]
            levels.append((channels[0] << 8) | (channels[1] << 4) | channels[2])
        indices = {color: min(range(1, len(levels)), key=lambda i: sum((a-b)**2 for a,b in zip(rgb(color),rgb(levels[i]))))
                   for color in counts}
        for i in range(0, len(pixels), 32):
            texels.append(" ".join(f"{indices[word & 0xfff] if word else 0:02x}" for word in pixels[i:i+32]))
        palette.extend(levels + [0] * (32-len(levels)))
    Path(path).write_text("\n".join(texels) + "\n")
    Path(path).with_name("fruit_sprite_palette.mem").write_text("\n".join(f"{c:03x}" for c in palette) + "\n")



def main(path):
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 8
    scene.cycles.use_denoising = False
    scene.render.resolution_x = scene.render.resolution_y = 32
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "Standard"
    scene.world.color = (0.20, 0.20, 0.20)
    bpy.ops.object.camera_add(location=(0, 0, 6))
    scene.camera = bpy.context.object
    aim(scene.camera, (0, 0, 0))
    scene.camera.data.type = "ORTHO"
    scene.camera.data.ortho_scale = 2.06
    for location, power, size in (((-3, 4, 5), 420, 3), ((4, 1, 3), 95, 5), ((1, -2, 5), 35, 5)):
        bpy.ops.object.light_add(type="AREA", location=location)
        light = bpy.context.object
        light.data.energy = power
        light.data.shape = "DISK"
        light.data.size = size
        aim(light, (0, 0, 0))
    scene.render.image_settings.file_format = "OPEN_EXR"
    scene.render.image_settings.color_mode = "RGBA"
    lines = []
    with tempfile.TemporaryDirectory() as directory:
        for kind in range(3):
            obj = mesh(kind)
            for view in range(8):
                obj.rotation_euler = (0.15 * math.sin(view * math.pi / 4), view * math.pi / 4, 0)
                temporary = str(Path(directory) / "frame.exr")
                scene.render.filepath = temporary
                bpy.ops.render.render(write_still=True)
                image = bpy.data.images.load(temporary, check_existing=False)
                pixels = list(image.pixels[:])
                bpy.data.images.remove(image)
                for row in range(31, -1, -1):
                    output = []
                    for col in range(32):
                        start = 4 * (32 * row + col)
                        rgba = pixels[start:start + 4]
                        if rgba[3] < 0.45:
                            output.append("0000")
                        else:
                            channels = [round(15 * min(1, max(0, c / rgba[3])) ** (1 / 2.2)) for c in rgba[:3]]
                            output.append(f"1{channels[0]:x}{channels[1]:x}{channels[2]:x}")
                    lines.append(" ".join(output))
            bpy.data.objects.remove(obj, do_unlink=True)
    pack_palette(lines, path)


if __name__ == "__main__":
    main(sys.argv[sys.argv.index("--") + 1])
