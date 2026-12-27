import bpy from 'bpy';
import { Vector } from 'mathutils';
const D = bpy.data, C = bpy.context;
// A bright-field studio: a warm white room, black flags beside the frame for the glass's
// edges, the plum fills made neutral, and an etch that reads frosted on white.
export function whiteroom(p = {}) {
  const s = C.scene;
  const w = s.world;
  w.name = 'Whiteroom • f2f1ee';
  const bg = w.node_tree.nodes.get('Background');
  bg.inputs.get('Color').default_value = p.world ?? [0.86, 0.85, 0.82, 1];
  bg.inputs.get('Strength').default_value = p.strength ?? 1.0;
  // Fills tuned for a black room double up in a white one.
  const tone = {
    'III • plum rim': [0.85, 0.85, 0.88], 'Crown • bounce': [0.9, 0.9, 0.9], 'IV • rose bounce': [0.9, 0.88, 0.88],
    'Heel • return': [0.9, 0.9, 0.92], 'Rim • strip': [0.92, 0.92, 0.95],
    'Crystal • left silhouette': [0.9, 0.9, 0.92], 'Crystal • right silhouette': [0.9, 0.9, 0.92],
  };
  for (const [n, c] of Object.entries(tone)) { const o = D.objects.get(n); if (o) o.data.color = c; }
  const scale = p.fill ?? 0.5;
  for (const n of ['Crown • bounce', 'IV • rose bounce', 'Heel • return', 'Heel • streak', 'III • plum rim']) { const o = D.objects.get(n); if (o) o.data.energy = o.data.energy * scale; }
  // Black flags.
  let flagMat = D.materials.get('12 • black flag');
  if (!flagMat) {
    flagMat = D.materials.new('12 • black flag');
    flagMat.use_nodes = true;
    const b = flagMat.node_tree.nodes.get('Principled BSDF');
    b.inputs.get('Base Color').default_value = [0.0, 0.0, 0.0, 1];
    b.inputs.get('Roughness').default_value = 1.0;
    b.inputs.get('Specular IOR Level').default_value = 0.0;
  }
  const studio = D.collections.get('Studio');
  for (const [name, x] of [['Flag • left', -(p.flag_x ?? 2.3)], ['Flag • right', p.flag_x ?? 2.3]]) {
    let o = D.objects.get(name);
    if (!o) {
      const me = D.meshes.new(name);
      const hw = (p.flag_w ?? 0.5), hh = 3.5;
      me.from_pydata([[-hw, 0, -hh], [hw, 0, -hh], [hw, 0, hh], [-hw, 0, hh]], [], [[0, 1, 2, 3]]);
      me.update();
      o = D.objects.new(name, me);
      studio.objects.link(o);
      o.data.materials.append(flagMat);
    }
    o.location = [x, p.flag_y ?? 3.0, 0];
    o.visible_camera = false;
  }
  // Acid etch: frosted grey instead of a glow.
  const etch = D.materials.get('10 • acid etch');
  etch.node_tree.nodes.get('Emission').inputs.get('Strength').default_value = 0.0;
  etch.node_tree.nodes.get('Principled BSDF').inputs.get('Base Color').default_value = p.etch ?? [0.42, 0.41, 0.42, 1];
  return {world: w.name};
}

// A dark card behind the camera, as a photographer shoots through: the front glass reflects
// it instead of the white room, so the blood keeps its depth.
export function camera_card(p = {}) {
  let o = D.objects.get('Card • camera');
  if (!o) {
    const me = D.meshes.new('Card • camera');
    // In the camera's own XY plane, so it faces the jar along the view.
    const hw = 3.0, hh = 3.0;
    me.from_pydata([[-hw, -hh, 0], [hw, -hh, 0], [hw, hh, 0], [-hw, hh, 0]], [], [[0, 1, 2, 3]]);
    me.update();
    o = D.objects.new('Card • camera', me);
    D.collections.get('Studio').objects.link(o);
    let m = D.materials.get('13 • camera card');
    if (!m) {
      m = D.materials.new('13 • camera card');
      m.use_nodes = true;
      const b = m.node_tree.nodes.get('Principled BSDF');
      b.inputs.get('Roughness').default_value = 1.0;
      b.inputs.get('Specular IOR Level').default_value = 0.0;
    }
    o.data.materials.append(m);
  }
  const g = p.grey ?? 0.08;
  D.materials.get('13 • camera card').node_tree.nodes.get('Principled BSDF').inputs.get('Base Color').default_value = [g, g, g, 1];
  const cam = C.scene.camera;
  // Just in front of the camera, square to it, looking at the jar.
  o.location = cam.location.copy();
  o.rotation_euler = cam.rotation_euler.copy();
  o.location = cam.matrix_world.matmul(Vector([0, 0, -(p.dist ?? 2.0)]));
  o.scale = [p.size ?? 1.0, p.size ?? 1.0, 1];
  o.visible_camera = false;
  return o.name;
}

// What reflections see of the room: `glossy` of its strength. Flags above and around the
// set do the same in a real studio, so the blood's surface stays red instead of mirroring
// the white ceiling, while what shows through the glass stays bright.
export function flag_reflections(glossy) {
  const w = C.scene.world;
  const nt = w.node_tree;
  const bg = nt.nodes.get('Background');
  let lp = nt.nodes.get('Light Path'), dim = nt.nodes.get('Reflection strength');
  if (!lp) {
    lp = nt.nodes.new('ShaderNodeLightPath');
    dim = nt.nodes.new('ShaderNodeMath');
    dim.name = 'Reflection strength';
    dim.operation = 'MULTIPLY_ADD';
    nt.links.new(lp.outputs.get('Is Glossy Ray'), dim.inputs[0]);
    nt.links.new(dim.outputs[0], bg.inputs.get('Strength'));
  }
  // strength = is_glossy * (glossy - 1) + 1
  dim.inputs[1].default_value = glossy - 1.0;
  dim.inputs[2].default_value = 1.0;
}
