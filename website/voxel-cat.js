const MAX_HALF_DEPTH = 3;

function filled(rows, x, y) {
  return rows[y]?.[x] === "#";
}

function halfDepth(rows, x, y) {
  for (let radius = 1; radius < MAX_HALF_DEPTH; radius += 1) {
    for (let dx = -radius; dx <= radius; dx += 1) {
      const dy = radius - Math.abs(dx);
      if (!filled(rows, x + dx, y + dy) || !filled(rows, x + dx, y - dy)) return radius;
    }
  }
  return MAX_HALF_DEPTH;
}

export function voxelsFor(rows) {
  const voxels = [];
  rows.forEach((row, y) => {
    [...row].forEach((cell, x) => {
      if (cell !== "#") return;
      const half = halfDepth(rows, x, y);
      for (let z = -half + 1; z < half; z += 1) voxels.push([x - rows[0].length / 2, rows.length / 2 - y, z]);
    });
  });
  return voxels;
}

export async function startVoxelCat(canvas) {
  const THREE = await import("three");
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true });
  renderer.setPixelRatio(Math.min(devicePixelRatio, 2));

  const scene = new THREE.Scene();
  const camera = new THREE.PerspectiveCamera(32, 4 / 3, 0.1, 500);
  camera.position.set(0, 6, 76);
  camera.lookAt(0, 0, 0);

  scene.add(new THREE.HemisphereLight(0xffffff, 0x303846, 2.2));
  const sun = new THREE.DirectionalLight(0xffffff, 1.8);
  sun.position.set(20, 40, 30);
  scene.add(sun);

  const material = new THREE.MeshStandardMaterial({ roughness: 0.65 });
  const mesh = new THREE.InstancedMesh(new THREE.BoxGeometry(0.94, 0.94, 0.94), material, 6000);
  const group = new THREE.Group();
  group.add(mesh);
  group.rotation.y = -0.55;
  scene.add(group);

  const matrix = new THREE.Matrix4();
  const draw = () => renderer.render(scene, camera);

  const recolor = () => {
    const dark = matchMedia("(prefers-color-scheme: dark)").matches;
    material.color.set(dark ? 0xdfe4ee : 0x3a404c);
    draw();
  };

  const show = (rows) => {
    const voxels = voxelsFor(rows);
    voxels.forEach(([x, y, z], index) => mesh.setMatrixAt(index, matrix.makeTranslation(x, y, z)));
    mesh.count = voxels.length;
    mesh.instanceMatrix.needsUpdate = true;
    draw();
  };

  const turn = (yaw, pitch) => {
    group.rotation.y += yaw;
    group.rotation.x = Math.min(Math.max(group.rotation.x + pitch, -0.6), 0.6);
    draw();
  };

  let last = null;
  canvas.addEventListener("pointerdown", (event) => {
    last = [event.clientX, event.clientY];
    canvas.setPointerCapture(event.pointerId);
  });
  canvas.addEventListener("pointermove", (event) => {
    if (!last) return;
    turn((event.clientX - last[0]) * 0.01, (event.clientY - last[1]) * 0.01);
    last = [event.clientX, event.clientY];
  });
  ["pointerup", "pointercancel"].forEach((name) => canvas.addEventListener(name, () => (last = null)));
  canvas.addEventListener("keydown", (event) => {
    const moves = { ArrowLeft: [-0.2, 0], ArrowRight: [0.2, 0], ArrowUp: [0, -0.1], ArrowDown: [0, 0.1] };
    if (!moves[event.key]) return;
    event.preventDefault();
    turn(...moves[event.key]);
  });

  new ResizeObserver(() => {
    const { width, height } = canvas.getBoundingClientRect();
    renderer.setSize(width, height, false);
    camera.aspect = width / height;
    camera.updateProjectionMatrix();
    draw();
  }).observe(canvas);

  recolor();
  return { show, recolor };
}
