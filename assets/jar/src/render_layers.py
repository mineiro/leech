"""Blender 5.3: blender -b jar.blend --python-exit-code 1 -P render_layers.py -- --out ./export

Each layer renders through the same 352 x 440 film gate. The shot in the saved
file is the assembled preview; overrides here are in-memory only. No Pillow,
plug-ins, linked textures or external color profiles are required.
"""
import argparse
from pathlib import Path
import struct
import sys
import tempfile
import zlib

import bpy
import numpy as np


FULL = (0, 0, 352, 440)
RECT = {
    'jar_back': FULL,
    'liquid_blood_base': (66, 380, 220, 32),
    'liquid_blood_col': (66, 124, 220, 272),
    'bubble': (128, 338, 16, 16),
    'liquid_trash_base': (66, 380, 220, 32),
    'liquid_trash_col': (66, 124, 220, 272),
    'liquid_blood_meniscus': (66, 271, 220, 32),
    'liquid_trash_meniscus': (66, 203, 220, 32),
    'jar_stopper': (96, 8, 160, 96),
    'jar_front': FULL,
    'preview': FULL,
}


def device(scene, backend):
    if backend != 'CPU':
        pref = bpy.context.preferences.addons['cycles'].preferences
        for method in (('OPTIX', 'CUDA', 'METAL') if backend == 'AUTO' else [backend]):
            try:
                pref.compute_device_type = method
                pref.refresh_devices()
            except (TypeError, RuntimeError):
                continue
            if any(d.type == method for d in pref.devices):
                for d in pref.devices:
                    d.use = d.type == method
                    if d.use:
                        print('Cycles:', method, d.name, flush=True)
                scene.cycles.device = 'GPU'
                return
        if backend != 'AUTO':
            raise RuntimeError('Requested Cycles device is unavailable: ' + backend)
    scene.cycles.device = 'CPU'
    print('Cycles: CPU', flush=True)


def read_rgba(path):
    # Read the actual display-encoded film; CHANNEL_PACKED avoids associating
    # RGB with alpha again. Blender's first row is at the bottom.
    im = bpy.data.images.load(str(path), check_existing=False)
    try:
        im.alpha_mode = 'CHANNEL_PACKED'
        im.colorspace_settings.name = 'Non-Color'
        assert tuple(im.size) == (352, 440)
        px = np.empty(352 * 440 * 4, dtype=np.float32)
        im.pixels.foreach_get(px)
        return px.reshape(440, 352, 4)[::-1].copy()
    finally:
        bpy.data.images.remove(im)


def write_rgba(path, pixels):
    """Straight, sRGB, 8-bit RGBA. Filter Sub keeps vertical strips compact."""
    def chunk(key, body):
        return (struct.pack('>I', len(body)) + key + body
                + struct.pack('>I', zlib.crc32(key + body)))

    h, w, _ = pixels.shape
    rgba = np.rint(np.clip(pixels, 0, 1) * 255).astype(np.uint8)
    rgba[rgba[:, :, 3] == 0] = 0
    filtered = rgba.copy()
    filtered[:, 1:] -= rgba[:, :-1]
    rows = b''.join(b'\1' + row.tobytes() for row in filtered)
    path.write_bytes(
        b'\x89PNG\r\n\x1a\n'
        + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0))
        + chunk(b'sRGB', b'\0')
        + chunk(b'IDAT', zlib.compress(rows, 9))
        + chunk(b'IEND', b'')
    )


def prepare_strip(name, pixels):
    # Only stabilize ash coverage. Keep every row of the absorbing ruby volume.
    if name == 'liquid_trash_col':
        pixels[..., 3] = pixels[..., 3].mean(axis=0, dtype=np.float64)
    elif name in ('jar_front', 'jar_back', 'preview'):
        # Cycles denoises the associated RGB, but leaves some Monte Carlo
        # variance in film alpha. Only smooth flat, translucent areas. Keep
        # the denoised light energy and preserve all silhouette pixels.
        a = pixels[..., 3]
        windows = np.lib.stride_tricks.sliding_window_view(a, (5, 5))
        area = (2, 3)
        inside = np.s_[2:-2, 2:-2]
        mask = ((windows.max(axis=area) - windows.min(axis=area) < .065)
                & (a[inside] > .05) & (a[inside] < .42))
        smooth = np.where(mask, windows.mean(axis=area), a[inside])
        rgb = pixels[inside][..., :3]
        ratio = np.divide(a[inside], smooth, out=np.ones_like(smooth), where=mask)
        linear = np.where(rgb <= .04045, rgb / 12.92, ((rgb + .055) / 1.055)**2.4)
        linear *= ratio[..., None]
        rgb[:] = np.where(linear <= .0031308, linear*12.92, 1.055*linear**(1/2.4) - .055)
        a[inside] = smooth


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--out', type=Path, default=Path(__file__).resolve().parent.parent)
    parser.add_argument('--device', choices=['AUTO', 'CPU', 'METAL', 'CUDA', 'OPTIX'], default='AUTO')
    parser.add_argument('--samples', type=int, default=1024)
    parser.add_argument('--only', choices=tuple(RECT), nargs='+', default=list(RECT))
    args = parser.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
    args.out = args.out.resolve()
    args.out.mkdir(exist_ok=True, parents=True)
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.render.film_transparent = True
    scene.cycles.film_transparent_glass = True
    scene.cycles.film_transparent_roughness = .25
    scene.render.resolution_percentage = 100
    scene.render.resolution_x, scene.render.resolution_y = FULL[2:]
    scene.render.use_border = False
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    scene.render.image_settings.color_depth = '8'
    scene.cycles.use_denoising = True
    scene.cycles.denoiser = 'OPENIMAGEDENOISE'
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.samples = args.samples
    device(scene, args.device)
    objects = bpy.data.objects
    parts = {k: list(bpy.data.collections[k].objects) for k in RECT if k != 'preview'}
    saved = {ob: (ob.hide_render, ob.location.copy(), ob.scale.copy())
             for group in parts.values() for ob in group}
    reveal = objects['liquid_trash_col'].active_material.node_tree.nodes['Preview cutaway'].outputs[0]
    original = reveal.default_value
    phase = objects['liquid_trash_col'].active_material.node_tree.nodes['Pattern registration'].outputs[0]
    saved_phase = phase.default_value
    base_phase = objects['liquid_trash_base'].active_material.node_tree.nodes['Pattern registration'].outputs[0]
    saved_base_phase = base_phase.default_value
    filepath = scene.render.filepath
    cosine = float(np.cos(np.deg2rad(10)))

    def reset():
        for ob, (hidden, loc, scale) in saved.items():
            ob.hide_render, ob.location, ob.scale = hidden, loc, scale
        reveal.default_value = original
        phase.default_value = saved_phase
        base_phase.default_value = saved_base_phase
        scene.render.filepath = filepath

    try:
        with tempfile.TemporaryDirectory(dir=args.out, prefix='.film-') as scratch:
            for name in args.only:
                reset()
                if name != 'preview':
                    for part, group in parts.items():
                        for ob in group:
                            ob.hide_render = part != name
                    reveal.default_value = 0
                    phase.default_value = 219 - 124
                    base_phase.default_value = 219 - 124
                    if name.endswith('_col'):
                        # Overscan by one ellipse radius plus two pixels at
                        # both ends before taking the exact interior crop.
                        objects[name].location.z = (220-260)/(100*cosine)
                        objects[name].scale.z = (136+18)/(100*cosine)
                        if name == 'liquid_blood_col':
                            # Keep the transmitted light inside the closed volume.
                            lamp = objects['Ruby • transmission card']
                            lamp.location.z = objects[name].location.z
                            lamp.scale.z = objects[name].scale.z - .002
                    if name.endswith('_base'):
                        objects[name].location.z = (220-396)/(100*cosine)
                bpy.context.view_layer.update()
                film = Path(scratch) / (name + '.png')
                scene.render.filepath = str(film)
                bpy.ops.render.render(write_still=True)
                x, y, w, h = RECT[name]
                pixels = read_rgba(film)[y:y+h, x:x+w].copy()
                assert pixels.shape == (h, w, 4) and pixels[..., 3].max() > .2, name
                prepare_strip(name, pixels)
                dest = args.out / film.name
                write_rgba(dest, pixels)
                print(f'Finished {name} ({w}x{h}) at {dest}', flush=True)
    finally:
        reset()


if __name__ == '__main__':
    main()
