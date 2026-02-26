Create a single-file `webxr.html` in the same directory as `index.html`.
This is a WebXR-enabled 360° panoramic tour viewer for a cleanroom, sharing
the same assets (scenes.json, images/, machine-descriptions/) as the existing
desktop viewer. No build step — self-contained HTML with all JS inline.

═══════════════════════════════════════════════
TECH STACK
═══════════════════════════════════════════════
- A-Frame 1.4.2 from CDN: https://aframe.io/releases/1.4.2/aframe.min.js
- No additional libraries
- Must work: desktop mouse, mobile gyroscope, VR headset (Quest via WebXR)

═══════════════════════════════════════════════
DATA SOURCE: scenes.json (fetch at runtime)
═══════════════════════════════════════════════
{
  "ui": { "title": "Cleanroom Tour", "subtitle": "..." },
  "settings": { "hfov": 105, "sceneFadeDuration": 900 },
  "scenes": [
    {
      "id": "gowning",
      "title": "Gowning Room",
      "panorama": "images/select/scene 0 - gowning room/IMG_20251212_114538_00_003.jpg",
      "initialView": { "pitch": -2, "yaw": 5, "hfov": 105 },
      "hotspots": [
        {
          "type": "scene",
          "label": "Go to Wet Lab",
          "pitch": -5.43,
          "yaw": -107,
          "targetSceneId": "wetlab-1"
        },
        {
          "type": "machine",
          "label": "E-beam Evaporator",
          "pitch": -17.53,
          "yaw": -35.51,
          "targetSceneId": "ebd-2",
          "htmlFile": "machine-descriptions/e-beam-evaporator.html"
        }
      ]
    }
  ]
}

Machine hotspots may also have optional targetPitch, targetYaw, targetHfov
(ignore these in WebXR — the initialView of the target scene is used instead).

═══════════════════════════════════════════════
MACHINE DESCRIPTION HTML FORMAT (machine-descriptions/*.html)
═══════════════════════════════════════════════
Each file is an HTML fragment (no <html>/<body> tags):
  <h3>Machine Title</h3>
  <img src="machine-descriptions/images/EBL_1.jpeg" ...>
  <p><strong>Process Description:</strong> Long text...</p>
  <ul><li>...</li></ul>
  ...more p, ul, ol, li elements, more img tags

Image paths are relative to the project root (same as webxr.html).
Parse with DOMParser to extract content for the 3D info card.

═══════════════════════════════════════════════
COORDINATE MATH: Pannellum pitch/yaw → A-Frame 3D position
═══════════════════════════════════════════════
Hotspots use pitch/yaw in degrees (Pannellum convention).
Convert to 3D world position on a sphere of radius 10:

  function pitchYawToPosition(pitch, yaw, radius = 10) {
    const pr = pitch * Math.PI / 180;
    const yr = yaw * Math.PI / 180;
    return {
      x: radius * Math.cos(pr) * Math.sin(-yr),
      y: radius * Math.sin(pr),
      z: -radius * Math.cos(pr) * Math.cos(yr)
    };
  }

The camera sits at the origin (0, 0, 0) inside the sphere looking at -Z.
Yaw=0 in Pannellum corresponds to the image center, which faces -Z in A-Frame.

═══════════════════════════════════════════════
A-FRAME SCENE STRUCTURE
═══════════════════════════════════════════════
<a-scene
  background="color: #10181f"
  webxr="requiredFeatures: local-floor; optionalFeatures: bounded-floor"
  vr-mode-ui="enabled: true"
>
  <a-assets id="assets">
    <!-- Dynamically add <img> elements here for panorama preloading -->
  </a-assets>

  <!-- Panorama sphere -->
  <a-sky id="sky" src=""></a-sky>

  <!-- Fade overlay: small inside-facing sphere at camera rig origin -->
  <!-- Used to fade to black during scene transitions -->
  <a-entity id="rig" position="0 0 0">
    <a-sphere
      id="fade-sphere"
      radius="0.5"
      material="color: #000000; opacity: 0; side: back; shader: flat; transparent: true"
    ></a-sphere>

    <a-camera id="cam" look-controls wasd-controls="enabled: false" position="0 0 0">
      <!-- Gaze cursor with fuse dwell -->
      <a-cursor
        id="cursor"
        fuse="true"
        fuse-timeout="1500"
        raycaster="objects: .interactive; far: 20"
        geometry="primitive: ring; radiusInner: 0.014; radiusOuter: 0.02"
        material="color: white; shader: flat; opacity: 0.9"
        animation__fusing="
          property: scale;
          startEvents: fusing;
          easing: easeInCubic;
          dur: 1500;
          from: 1 1 1;
          to: 0.1 0.1 0.1"
        animation__mouseleave="
          property: scale;
          startEvents: mouseleave;
          easing: easeInCubic;
          dur: 200;
          to: 1 1 1"
        animation__click="
          property: scale;
          startEvents: click;
          easing: easeInCubic;
          dur: 150;
          from: 0.1 0.1 0.1;
          to: 1 1 1"
      ></a-cursor>
    </a-camera>
  </a-entity>

  <!-- Container for dynamically created hotspot entities -->
  <a-entity id="hotspot-container"></a-entity>

  <!-- Scene title HUD: floating label at upper front of sphere -->
  <a-entity id="scene-hud" position="0 3.2 -6" visible="false">
    <a-plane
      width="6" height="0.55"
      color="#10181f" opacity="0.72"
      shader="flat"
    ></a-plane>
    <a-text
      id="hud-text"
      value=""
      align="center"
      color="#f5f2ec"
      width="5.5"
      position="0 0 0.01"
      font="monoid"
    ></a-text>
  </a-entity>

  <!-- Machine info card (hidden until a machine hotspot is activated) -->
  <a-entity id="info-card" visible="false" position="0 0 -3">
    <!-- Card background -->
    <a-plane
      id="card-bg"
      width="2.2" height="2.8"
      color="#1a2530" opacity="0.95"
      shader="flat"
    ></a-plane>

    <!-- Title -->
    <a-text
      id="card-title"
      value=""
      align="center"
      color="#e15a1c"
      width="2"
      wrap-count="28"
      font="monoid"
      anchor="center"
      position="0 1.2 0.02"
    ></a-text>

    <!-- Hero image (set src dynamically; hidden if no image) -->
    <a-image
      id="card-image"
      width="2" height="0.9"
      position="0 0.45 0.02"
      visible="false"
    ></a-image>

    <!-- Body text -->
    <a-text
      id="card-body"
      value=""
      align="left"
      color="#e8e0d0"
      width="1.9"
      wrap-count="38"
      line-height="1.5"
      position="-0.95 -0.2 0.02"
    ></a-text>

    <!-- Divider line -->
    <a-plane
      width="2" height="0.01"
      color="#e15a1c" opacity="0.5"
      position="0 -1.18 0.02"
    ></a-plane>

    <!-- Close button -->
    <a-entity
      id="card-close"
      class="interactive"
      position="0 -1.3 0.02"
    >
      <a-plane
        width="0.9" height="0.28"
        color="#e15a1c" opacity="0.85"
        shader="flat"
      ></a-plane>
      <a-text
        value="✕  Close"
        align="center"
        color="#ffffff"
        width="0.8"
        position="0 0 0.01"
      ></a-text>
    </a-entity>
  </a-entity>

</a-scene>

═══════════════════════════════════════════════
HOTSPOT VISUAL DESIGN
═══════════════════════════════════════════════

SCENE HOTSPOT (type: "scene"):
  - Outer glowing ring: <a-torus> radius=0.22, radius-tubular=0.012,
    color=#e15a1c, opacity=0.8, animation: rotate around Y forever
  - Inner sphere: <a-sphere> radius=0.12, color=#ffffff, opacity=0.85
  - Pulse animation on inner sphere: scale 1→1.15→1, duration 1600ms, loop
  - Label <a-text>: white, width=3, position 0.4 below sphere,
    wrapped in a dark <a-plane> for readability,
    always faces camera (use look-at="[camera]" on a wrapper entity)
  - Class "interactive" on the outer wrapper entity

MACHINE HOTSPOT (type: "machine"):
  - Sphere: <a-sphere> radius=0.15, color=#0f7a8b, opacity=0.88
  - "i" label on sphere surface: <a-text> value="i", color=white,
    position 0 0 0.16, align=center, width=0.5
  - Label <a-text>: teal (#0f7a8b), same backing plane as scene label,
    always faces camera
  - No rotation animation, subtle opacity pulse (0.88 ↔ 1.0)
  - Class "interactive" on wrapper entity

Both hotspot types:
  - On mouseenter: scale to 1.2 1.2 1.2 (300ms ease)
  - On mouseleave: scale back to 1 1 1 (300ms ease)
  - Entity ID: "hs-{index}" for tracking

═══════════════════════════════════════════════
JAVASCRIPT: STATE & LOGIC
═══════════════════════════════════════════════

const state = {
  data: null,           // parsed scenes.json
  currentSceneId: null,
  transitioning: false,
  infoCardOpen: false
};

// ── Initialization ──────────────────────────
On DOMContentLoaded (or A-Frame 'loaded' event), fetch scenes.json.
On success: call loadScene(data.scenes[0].id, true).
On failure: show error message in scene.

// ── loadScene(sceneId, initial = false) ─────
If state.transitioning and not initial: return.
state.transitioning = true.

1. If not initial: fade out (animate fade-sphere opacity 0→1, 600ms)
2. Wait 700ms (fade completes + buffer)
3. closeInfoCard()
4. Clear #hotspot-container (removeChild all children)
5. Set <a-sky src> to encodeURI(scene.panorama)
   (Use encodeURI, not encodeURIComponent — preserves slashes)
6. Apply scene initialView to camera look-controls:
   - Set look-controls' pitchObject and yawObject rotation, OR
   - Use camera.setAttribute('rotation', {x: pitch, y: -yaw, z: 0})
   NOTE: Pannellum yaw=0 is -Z in A-Frame; yaw mapping is rotation.y = -yaw
7. Update HUD: set #hud-text value to scene.title, make #scene-hud visible
8. Render hotspots for this scene
9. Fade back in (animate fade-sphere opacity 1→0, 600ms) after a 200ms delay
10. After fade-in completes: state.transitioning = false
11. state.currentSceneId = sceneId

For initial load: skip fade out, set sky src directly, then fade in once.

// ── renderHotspots(scene) ────────────────────
Clear #hotspot-container.
For each hotspot in scene.hotspots:
  const pos = pitchYawToPosition(hotspot.pitch, hotspot.yaw, 10);
  Create wrapper entity at pos, add class "interactive".
  Attach data attributes: data-type, data-target, data-label, data-htmlfile.
  Build child entities per hotspot type (see visual design above).
  Attach event listeners:
    wrapper.addEventListener('click', handleHotspotClick);
    wrapper.addEventListener('fusing', handleHotspotFusing);
    wrapper.addEventListener('mouseenter', () => wrapper.setAttribute('scale', '1.2 1.2 1.2'));
    wrapper.addEventListener('mouseleave', () => wrapper.setAttribute('scale', '1 1 1'));
  Append to #hotspot-container.

// ── handleHotspotClick(e) ────────────────────
const el = e.currentTarget;
const type = el.dataset.type;
if (type === 'scene') {
  loadScene(el.dataset.target);
} else if (type === 'machine') {
  openMachineCard({ label: el.dataset.label, htmlFile: el.dataset.htmlfile });
}

// ── openMachineCard(hotspot) ─────────────────
if (state.infoCardOpen) closeInfoCard();

const card = document.getElementById('info-card');
const title = document.getElementById('card-title');
const image = document.getElementById('card-image');
const body  = document.getElementById('card-body');

// Position card in front of camera
const cam = document.getElementById('cam');
const camWorldDir = new THREE.Vector3();
cam.object3D.getWorldDirection(camWorldDir);
const camWorldPos = new THREE.Vector3();
cam.object3D.getWorldPosition(camWorldPos);
const cardPos = camWorldPos.clone().add(camWorldDir.multiplyScalar(3));
card.setAttribute('position', `${cardPos.x} ${cardPos.y} ${cardPos.z}`);
// Make card face camera
card.object3D.lookAt(camWorldPos);

title.setAttribute('value', hotspot.label || 'Machine Info');

if (!hotspot.htmlFile) {
  image.setAttribute('visible', 'false');
  body.setAttribute('value', 'No description available.');
  card.setAttribute('visible', 'true');
  state.infoCardOpen = true;
  return;
}

// Fetch and parse HTML
fetch(hotspot.htmlFile)
  .then(r => r.ok ? r.text() : Promise.reject(r.status))
  .then(html => {
    const doc = new DOMParser().parseFromString(html, 'text/html');

    // Extract h3 title (use hotspot.label if h3 matches)
    const h3 = doc.querySelector('h3');
    if (h3) title.setAttribute('value', h3.textContent.trim());

    // Extract first image
    const img = doc.querySelector('img');
    if (img && img.src) {
      // img.src from DOMParser might be absolute (blob://...) — use getAttribute
      const imgSrc = img.getAttribute('src');
      image.setAttribute('src', imgSrc);
      image.setAttribute('visible', 'true');
      // Shift card body down to make room
      body.setAttribute('position', '-0.95 -0.55 0.02');
    } else {
      image.setAttribute('visible', 'false');
      body.setAttribute('position', '-0.95 0.1 0.02');
    }

    // Extract all text from p and li elements
    const textNodes = Array.from(doc.querySelectorAll('p, li'));
    const lines = textNodes.map(el => {
      const text = el.textContent.trim().replace(/\s+/g, ' ');
      return el.tagName === 'LI' ? `• ${text}` : text;
    }).filter(t => t.length > 0);

    // Truncate to avoid overflowing card (A-Frame text has no scroll)
    // Keep first ~600 chars of combined text
    let combined = lines.join('\n');
    if (combined.length > 600) combined = combined.slice(0, 597) + '…';
    body.setAttribute('value', combined);

    card.setAttribute('visible', 'true');
    state.infoCardOpen = true;
  })
  .catch(() => {
    image.setAttribute('visible', 'false');
    body.setAttribute('value', 'Unable to load description.');
    card.setAttribute('visible', 'true');
    state.infoCardOpen = true;
  });

// ── closeInfoCard() ──────────────────────────
document.getElementById('info-card').setAttribute('visible', 'false');
state.infoCardOpen = false;

// Close button handler:
document.getElementById('card-close').addEventListener('click', closeInfoCard);
document.getElementById('card-close').addEventListener('fusing', closeInfoCard);

// ── animateFade(from, to, dur) ───────────────
// Helper: animate fade-sphere opacity
function animateFade(from, to, dur) {
  return new Promise(resolve => {
    const sphere = document.getElementById('fade-sphere');
    sphere.setAttribute('animation', {
      property: 'material.opacity',
      from, to, dur,
      easing: 'easeInOutQuad'
    });
    setTimeout(resolve, dur);
  });
}

═══════════════════════════════════════════════
INITIAL CAMERA ORIENTATION
═══════════════════════════════════════════════
When loading a scene, apply initialView.pitch and initialView.yaw:
  camera.setAttribute('rotation', {
    x: initialView.pitch,
    y: -initialView.yaw,   // Pannellum yaw to A-Frame Y rotation
    z: 0
  });

This must be applied AFTER the look-controls component initialises,
otherwise look-controls resets it. Use a short setTimeout(fn, 50) or
listen for 'componentinitialized' event on the camera.

═══════════════════════════════════════════════
LOADING STATE
═══════════════════════════════════════════════
While scenes.json is being fetched, show a centered loading indicator:
  <a-text id="loading-text"
    value="Loading Cleanroom Tour…"
    align="center"
    color="#f5f2ec"
    width="5"
    position="0 0 -4"
  ></a-text>
Remove or hide this once first scene is loaded.

═══════════════════════════════════════════════
BRAND COLOURS (for reference)
═══════════════════════════════════════════════
--accent-orange:  #e15a1c
--accent-teal:    #0f7a8b
--accent-gold:    #f3b43f
--ink-dark:       #10181f
--paper-cream:    #f5f2ec
--card-bg:        #1a2530

═══════════════════════════════════════════════
IMPORTANT NOTES & EDGE CASES
═══════════════════════════════════════════════
1. panorama paths may contain spaces (e.g. "images/select/scene 0 - gowning room/...")
   Always use encodeURI() (not encodeURIComponent) when setting src attributes.

2. DOMParser with 'text/html' will make img.src absolute using document.baseURI.
   Always use img.getAttribute('src') to get the original relative path.

3. A-Frame look-controls overrides camera rotation on init. Apply initialView
   rotation inside a setTimeout(..., 100) after loading scene, or use the
   look-controls 'initialPosition' workaround.

4. The fade-sphere radius 0.5 is inside the user's head — this is intentional
   for VR fade. The sphere uses side: back so it's visible from inside.

5. For VR controllers: A-Frame's default controller raycaster will NOT target
   .interactive entities unless you explicitly configure it. Add this to the
   <a-scene>:
     <a-entity laser-controls="hand: right"
       raycaster="objects: .interactive; far: 20; showLine: true"
     ></a-entity>
     <a-entity laser-controls="hand: left"
       raycaster="objects: .interactive; far: 20; showLine: true"
     ></a-entity>

6. A-Frame text component uses SDF fonts by default. No special font loading
   needed. Remove font="monoid" from the template above — use default or
   font="mozillavr" which is bundled with A-Frame.

7. The info card should NOT be a child of the camera (it would move with head
   rotation). Position it in world space in front of the camera's look direction
   at the moment of opening.

8. Image asset caching: A-Frame caches textures. Do not add the same panorama
   to <a-assets> multiple times. Track which images have been added.

9. All hotspot entities should be removed and re-created on scene change
   (do not try to update in place).

10. Test on desktop first (mouse drag to look, click to activate hotspots).
    VR mode is entered via the VR button A-Frame adds automatically.