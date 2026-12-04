// Arena Elemental: escenario y luchadores en 3D con Three.js.
// Si algo falla (sin WebGL o sin conexión), el juego sigue en 2D.
import * as THREE from 'three';
import {EffectComposer} from 'three/addons/postprocessing/EffectComposer.js';
import {RenderPass} from 'three/addons/postprocessing/RenderPass.js';
import {UnrealBloomPass} from 'three/addons/postprocessing/UnrealBloomPass.js';
import {OutputPass} from 'three/addons/postprocessing/OutputPass.js';

const A = window.ARENA;
if (A) { try { A.set3D(build()); } catch (e) { console.warn('Arena 3D no disponible, se usa 2D:', e); } }

function build() {
  const {G, EL, W, FLOOR} = A;
  const probe = document.createElement('canvas');
  if (!(probe.getContext('webgl2') || probe.getContext('webgl'))) throw new Error('Sin WebGL');

  const stage = document.getElementById('stage');
  const renderer = new THREE.WebGLRenderer({antialias: true, powerPreference: 'high-performance'});
  renderer.setPixelRatio(Math.min(2, devicePixelRatio || 1));
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFSoftShadowMap;
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.05;
  const gl = renderer.domElement;
  gl.className = 'gl';
  stage.insertBefore(gl, stage.firstChild);

  const scene = new THREE.Scene();
  scene.fog = new THREE.Fog(0x6a4866, 25, 150);
  const cam = new THREE.PerspectiveCamera(36, 16 / 9, 0.1, 400);
  cam.position.set(0, 2.3, 11);

  const X = x => (x - W / 2) / 100, Y = y => (FLOOR - y) / 100;
  const rnd = (() => { let s = 7; return () => (s = s * 16807 % 2147483647) / 2147483647; })();
  const colCache = {};
  const getC = h => colCache[h] || (colCache[h] = new THREE.Color(h));

  // ---------- texturas generadas ----------
  const glowTex = (() => {
    const c = document.createElement('canvas'); c.width = c.height = 64;
    const x = c.getContext('2d'), g = x.createRadialGradient(32, 32, 0, 32, 32, 32);
    g.addColorStop(0, 'rgba(255,255,255,1)'); g.addColorStop(.3, 'rgba(255,255,255,.45)'); g.addColorStop(1, 'rgba(255,255,255,0)');
    x.fillStyle = g; x.fillRect(0, 0, 64, 64);
    return new THREE.CanvasTexture(c);
  })();
  const stoneTex = (() => {
    const c = document.createElement('canvas'); c.width = 512; c.height = 256;
    const x = c.getContext('2d');
    x.fillStyle = '#8c8577'; x.fillRect(0, 0, 512, 256);
    for (let i = 0; i < 5000; i++) { const v = 100 + rnd() * 70 | 0; x.fillStyle = `rgba(${v},${v - 6},${v - 16},.25)`; x.fillRect(rnd() * 512, rnd() * 256, 2 + rnd() * 4, 2 + rnd() * 4); }
    x.strokeStyle = 'rgba(40,34,30,.6)'; x.lineWidth = 3;
    for (let r = 0; r < 4; r++) {
      x.beginPath(); x.moveTo(0, r * 64); x.lineTo(512, r * 64); x.stroke();
      for (let k = 0; k < 5; k++) { const xx = (k * 128 + (r % 2) * 64) % 512; x.beginPath(); x.moveTo(xx, r * 64); x.lineTo(xx, r * 64 + 64); x.stroke(); }
    }
    const t = new THREE.CanvasTexture(c);
    t.wrapS = t.wrapT = THREE.RepeatWrapping; t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 4;
    return t;
  })();

  // ---------- cielo al amanecer ----------
  scene.add(new THREE.Mesh(new THREE.SphereGeometry(200, 32, 16), new THREE.ShaderMaterial({
    side: THREE.BackSide, depthWrite: false, fog: false,
    vertexShader: 'varying vec3 vP;void main(){vP=normalize(position);gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}',
    fragmentShader: 'varying vec3 vP;void main(){float h=vP.y;vec3 top=vec3(.012,.02,.07),mid=vec3(.16,.09,.26),hor=vec3(1.,.42,.26);' +
      'vec3 c=h>.06?mix(mid,top,smoothstep(.06,.5,h)):mix(hor,mid,smoothstep(-.06,.06,h));' +
      'vec3 sd=normalize(vec3(.22,.07,-1.));float s=max(dot(vP,sd),0.);c+=vec3(1.,.78,.5)*(pow(s,1400.)*8.+pow(s,40.)*.6+pow(s,5.)*.15);gl_FragColor=vec4(c,1.);}'
  })));
  for (let i = 0; i < 9; i++) {
    const cl = new THREE.Sprite(new THREE.SpriteMaterial({map: glowTex, color: 0xffc8c0, transparent: true, opacity: .16, depthWrite: false, fog: false}));
    cl.scale.set(30 + rnd() * 30, 4 + rnd() * 3, 1);
    cl.position.set(-70 + rnd() * 140, 14 + rnd() * 18, -110);
    scene.add(cl);
  }

  // ---------- montañas ----------
  const mMat = [0x3e3558, 0x2f2a48, 0x221d36].map(c => new THREE.MeshStandardMaterial({color: c, roughness: 1, flatShading: true}));
  const snow = new THREE.MeshStandardMaterial({color: 0xf3d9d2, roughness: .8, flatShading: true});
  for (let L = 0; L < 3; L++) for (let i = 0; i < 10; i++) {
    const s = 8 + rnd() * 8 + L * 4, h = s * (1.0 + rnd() * .7);
    const geo = new THREE.ConeGeometry(s, h, 5 + (rnd() * 4 | 0), 3);
    const p = geo.attributes.position;
    for (let k = 0; k < p.count; k++) if (p.getY(k) < h / 2 - .01) { p.setX(k, p.getX(k) + (rnd() - .5) * s * .25); p.setZ(k, p.getZ(k) + (rnd() - .5) * s * .25); }
    geo.computeVertexNormals();
    const m = new THREE.Mesh(geo, mMat[L]);
    const by = -5 - L * 2;
    m.position.set(-80 + i * 18 + rnd() * 8, h / 2 + by, -42 - L * 20 - rnd() * 8);
    scene.add(m);
    if (L > 0 && rnd() < .7) { const cap = new THREE.Mesh(new THREE.ConeGeometry(s * .3, h * .28, 5, 1), snow); cap.position.set(m.position.x, h + by - h * .14 + .05, m.position.z); scene.add(cap); }
  }
  const ground = new THREE.Mesh(new THREE.PlaneGeometry(400, 400), new THREE.MeshStandardMaterial({color: 0x2a2230, roughness: 1}));
  ground.rotation.x = -Math.PI / 2; ground.position.y = -1.5; ground.receiveShadow = true; scene.add(ground);

  // ---------- plataforma ----------
  stoneTex.repeat.set(3, 1.2);
  const stoneMat = new THREE.MeshStandardMaterial({map: stoneTex, roughness: .85});
  const plat = new THREE.Mesh(new THREE.BoxGeometry(12.4, .7, 5), stoneMat);
  plat.position.set(0, -.35, 0); plat.receiveShadow = plat.castShadow = true; scene.add(plat);
  const trimMat = new THREE.MeshStandardMaterial({color: 0xc4b8a0, roughness: .6});
  const trim = new THREE.Mesh(new THREE.BoxGeometry(12.5, .1, .16), trimMat); trim.position.set(0, -.03, 2.5); trim.receiveShadow = true; scene.add(trim);
  const base = new THREE.Mesh(new THREE.BoxGeometry(13.6, .8, 6.2), new THREE.MeshStandardMaterial({color: 0x4d4741, roughness: .95}));
  base.position.set(0, -1.1, 0); base.receiveShadow = true; scene.add(base);
  const step = new THREE.Mesh(new THREE.BoxGeometry(13, .3, .7), new THREE.MeshStandardMaterial({color: 0x6a625a, roughness: .9}));
  step.position.set(0, -.85, 3.3); step.receiveShadow = true; scene.add(step);

  const rune = new THREE.Group(); rune.position.set(0, .008, 1.4); rune.rotation.x = -Math.PI / 2; scene.add(rune);
  rune.add(new THREE.Mesh(new THREE.RingGeometry(.62, .7, 64), new THREE.MeshBasicMaterial({color: new THREE.Color(1.5, 1.1, .45), transparent: true, opacity: .8})));
  rune.add(new THREE.Mesh(new THREE.RingGeometry(.3, .33, 48), new THREE.MeshBasicMaterial({color: new THREE.Color(1.2, .9, .4), transparent: true, opacity: .6})));
  Object.keys(EL).forEach((k, i) => {
    const a = i / 6 * Math.PI * 2;
    const d = new THREE.Mesh(new THREE.CircleGeometry(.1, 20), new THREE.MeshBasicMaterial({color: getC(EL[k].c).clone().multiplyScalar(1.6)}));
    d.position.set(Math.cos(a) * .48, Math.sin(a) * .48, .001); rune.add(d);
  });

  // ---------- columnas con estandartes y antorchas ----------
  const pilMat = new THREE.MeshStandardMaterial({color: 0x6a6070, map: stoneTex, roughness: .9});
  const torches = [];
  for (const sx of [-1, 1]) {
    const px = sx * 6.7;
    const pil = new THREE.Mesh(new THREE.CylinderGeometry(.42, .5, 5.6, 12), pilMat);
    pil.position.set(px, 2.5, -1.3); pil.castShadow = pil.receiveShadow = true; scene.add(pil);
    for (const [y, h] of [[5.45, .3], [-.1, .4]]) { const b = new THREE.Mesh(new THREE.BoxGeometry(1.25, h, 1.25), pilMat); b.position.set(px, y, -1.3); b.castShadow = b.receiveShadow = true; scene.add(b); }
    (sx < 0 ? ['agua', 'fuego', 'tierra'] : ['aire', 'rayo', 'hielo']).forEach((k, i) => {
      const b = new THREE.Mesh(new THREE.BoxGeometry(.5, .78, .04), new THREE.MeshStandardMaterial({color: EL[k].c, emissive: EL[k].c, emissiveIntensity: .45, roughness: .6}));
      b.position.set(px, 4.5 - i * 1.05, -.82); scene.add(b);
    });
    const flame = new THREE.Sprite(new THREE.SpriteMaterial({map: glowTex, color: new THREE.Color(3, 1.3, .35), transparent: true, blending: THREE.AdditiveBlending, depthWrite: false}));
    flame.position.set(px, 6.0, -1.3); flame.scale.setScalar(1.1); scene.add(flame);
    const light = new THREE.PointLight(0xff8a3a, 14, 10, 2); light.position.set(px, 6.0, -1.0); scene.add(light);
    torches.push({flame, light, seed: rnd() * 10});
  }

  // ---------- luces ----------
  scene.add(new THREE.HemisphereLight(0x9fb0ff, 0x3a2630, 1.0));
  const key = new THREE.DirectionalLight(0xffd6b8, 2.8);
  key.position.set(-5, 9, 8); key.castShadow = true; key.shadow.mapSize.set(2048, 2048);
  Object.assign(key.shadow.camera, {left: -8, right: 8, top: 6, bottom: -5, near: 1, far: 30});
  key.shadow.bias = -.0005; key.shadow.normalBias = .02; scene.add(key);
  const rim = new THREE.DirectionalLight(0xff8f70, 2.4); rim.position.set(5, 5, -9); scene.add(rim);
  const shotLights = [0, 1, 2].map(() => { const l = new THREE.PointLight(0xffffff, 0, 4, 2); scene.add(l); return l; });

  // ---------- brasas flotando ----------
  const EN = 160, ep = new Float32Array(EN * 3);
  for (let i = 0; i < EN; i++) { ep[i * 3] = (rnd() - .5) * 26; ep[i * 3 + 1] = rnd() * 9; ep[i * 3 + 2] = -7 + rnd() * 10; }
  const eg = new THREE.BufferGeometry(); eg.setAttribute('position', new THREE.BufferAttribute(ep, 3));
  const embers = new THREE.Points(eg, new THREE.PointsMaterial({map: glowTex, color: 0xffb080, size: .14, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending}));
  scene.add(embers);

  // ---------- luchadores ----------
  function mkFighter(side) {
    const g = new THREE.Group(), body = new THREE.Group(); g.add(body); body.position.y = .5;
    const skin = new THREE.MeshStandardMaterial({color: 0xe7bf97, roughness: .55});
    const robe = new THREE.MeshStandardMaterial({color: side ? 0x8a2f42 : 0x22707a, roughness: .65});
    const robe2 = new THREE.MeshStandardMaterial({color: side ? 0x5a1e2c : 0x174a52, roughness: .7});
    const dark = new THREE.MeshStandardMaterial({color: 0x2b2118, roughness: .8});
    const hairM = new THREE.MeshStandardMaterial({color: 0x1d1612, roughness: .45});
    const elm = new THREE.MeshStandardMaterial({color: 0xffffff, emissive: 0xffffff, emissiveIntensity: 1.6, roughness: .4});
    const add = (geo, mat, x, y, z, parent = body) => { const m = new THREE.Mesh(geo, mat); m.position.set(x, y, z); m.castShadow = true; parent.add(m); return m; };
    const legL = new THREE.Group(), legR = new THREE.Group();
    legL.position.set(-.08, -.08, 0); legR.position.set(.08, -.08, 0); body.add(legL, legR);
    for (const L of [legL, legR]) { add(new THREE.CapsuleGeometry(.055, .28, 4, 8), dark, 0, -.2, 0, L); add(new THREE.BoxGeometry(.1, .06, .17), dark, 0, -.39, .03, L); }
    add(new THREE.CylinderGeometry(.21, .27, .26, 16), robe2, 0, -.06, 0);
    add(new THREE.CylinderGeometry(.14, .2, .38, 16), robe, 0, .2, 0);
    add(new THREE.TorusGeometry(.19, .032, 8, 24), elm, 0, .03, 0).rotation.x = Math.PI / 2;
    const sashGeo = new THREE.BoxGeometry(.06, .3, .03); sashGeo.translate(0, -.15, 0);
    const sash = add(sashGeo, elm, .08, .02, -.19);
    const armL = new THREE.Group(), armR = new THREE.Group();
    armL.position.set(-.19, .34, 0); armR.position.set(.19, .34, 0); body.add(armL, armR);
    for (const a of [armL, armR]) add(new THREE.CapsuleGeometry(.048, .24, 4, 8), robe, 0, -.15, 0, a);
    add(new THREE.SphereGeometry(.05, 12, 8), skin, 0, -.33, 0, armL);
    const hand = add(new THREE.SphereGeometry(.055, 12, 8), skin, 0, -.34, 0, armR);
    add(new THREE.CylinderGeometry(.045, .05, .08, 8), skin, 0, .43, 0);
    add(new THREE.SphereGeometry(.14, 24, 16), skin, 0, .56, 0);
    add(new THREE.SphereGeometry(.148, 24, 12, 0, Math.PI * 2, 0, Math.PI * .55), hairM, 0, .575, -.012).rotation.x = -.25;
    add(new THREE.SphereGeometry(.065, 12, 10), hairM, 0, .7, -.1);
    add(new THREE.TorusGeometry(.147, .02, 8, 28), elm, 0, .6, 0).rotation.x = Math.PI / 2 - .2;
    for (const ex of [-.05, .05]) add(new THREE.SphereGeometry(.018, 8, 6), hairM, ex, .57, .128);

    const ice = new THREE.Mesh(new THREE.BoxGeometry(.78, 1.38, .78), new THREE.MeshStandardMaterial({color: 0xaeeaff, emissive: 0x2a7fa0, emissiveIntensity: .5, transparent: true, opacity: .45, roughness: .05, metalness: .2}));
    ice.position.y = .68; g.add(ice);
    const stars = new THREE.Group(); stars.position.y = 1.34; g.add(stars);
    for (let i = 0; i < 3; i++) { const s = new THREE.Mesh(new THREE.OctahedronGeometry(.05), new THREE.MeshBasicMaterial({color: new THREE.Color(2, 1.7, .4)})); s.position.set(Math.cos(i * 2.09) * .22, 0, Math.sin(i * 2.09) * .22); stars.add(s); }
    const aura = new THREE.Sprite(new THREE.SpriteMaterial({map: glowTex, color: 0x8ee8ff, transparent: true, opacity: .35, blending: THREE.AdditiveBlending, depthWrite: false}));
    aura.scale.set(1.3, 1.9, 1); aura.position.y = .62; g.add(aura);
    const frost = [0, 1, 2].map(i => { const m = new THREE.Mesh(new THREE.OctahedronGeometry(.045), new THREE.MeshBasicMaterial({color: new THREE.Color(.8, 1.8, 2.2)})); m.position.set(-.14 + i * .14, 1.46, 0); g.add(m); return m; });
    const ring = new THREE.Mesh(new THREE.RingGeometry(.32, .44, 40), new THREE.MeshBasicMaterial({color: 0xffffff, transparent: true, opacity: .5, depthWrite: false, blending: THREE.AdditiveBlending}));
    ring.rotation.x = -Math.PI / 2; ring.position.y = .012; scene.add(ring);
    scene.add(g);
    return {g, body, legL, legR, armL, armR, hand, skin, elm, robe, sash, ice, stars, aura, frost, ring, ec: null};
  }
  const M = [mkFighter(0), mkFighter(1)];

  function poseF(m, f, t, dt) {
    const ec = EL[f.els[f.el]].c;
    if (m.ec !== ec) { m.ec = ec; m.elm.color.set(ec); m.elm.emissive.set(ec); m.ring.material.color.set(ec).multiplyScalar(1.6); }
    m.g.position.set(X(f.x), Y(f.y), 0);
    const tf = f.face > 0 ? 1.1 : -1.1;
    m.g.rotation.y += (tf - m.g.rotation.y) * Math.min(1, dt * 14);
    const air = f.y < FLOOR - 1, run = Math.abs(f.vx) > 20 && !air, ph = t * 15;
    let lL = 0, lR = 0, aL = -.08 + Math.sin(t * 2.2) * .05, aR = aL, by = .5 + Math.sin(t * 2.6) * .012;
    if (run) { lL = Math.sin(ph) * .75; lR = -lL; aL = -Math.sin(ph) * .6; aR = -aL; by = .5 + Math.abs(Math.sin(ph)) * .035; }
    if (air) { lL = -.7; lR = .35; aL = -.9; aR = -.5; }
    const atk = f.anim === 'atk' && f.animT > 0, cast = f.anim === 'cast' && f.animT > 0;
    if (atk) aR = -1.65;
    if (cast) { aR = -1.45; aL = -1.2; }
    m.legL.rotation.x = lL; m.legR.rotation.x = lR; m.armL.rotation.x = aL; m.armR.rotation.x = aR;
    m.hand.material = cast ? m.elm : m.skin; m.hand.scale.setScalar(cast ? 1.7 : 1);
    if (f.dead && !air) { m.body.rotation.x += (1.45 - m.body.rotation.x) * Math.min(1, dt * 8); by = .16; }
    else if (f.dodgeT > 0) m.body.rotation.x = t * 22;
    else m.body.rotation.x = 0;
    m.body.position.y = by;
    m.robe.emissive.setScalar(f.hurt > 0 ? f.hurt * 5 : 0);
    m.sash.rotation.x = .35 + Math.sin(t * 9) * .25 + (run ? .5 : 0);
    const alive = !f.dead;
    m.ice.visible = f.freeze > 0 && alive;
    m.stars.visible = f.stun > 0 && alive; m.stars.rotation.y = t * 6;
    m.aura.visible = f.slow > 0 && alive; m.aura.material.opacity = .25 + .1 * Math.sin(t * 6);
    m.frost.forEach((c, i) => { c.visible = i < f.frost && alive; c.rotation.y = t * 3; });
    const lift = Math.min(1, Math.max(0, (FLOOR - f.y) / 300));
    m.ring.position.x = X(f.x); m.ring.visible = alive; m.ring.material.opacity = .55 * (1 - lift);
    m.ring.scale.setScalar(1 + .06 * Math.sin(t * 5));
  }

  // ---------- proyectiles ----------
  const halo = (c, s) => { const sp = new THREE.Sprite(new THREE.SpriteMaterial({map: glowTex, color: getC(c).clone().multiplyScalar(1.3), transparent: true, blending: THREE.AdditiveBlending, depthWrite: false})); sp.scale.setScalar(s); return sp; };
  function mkShot(e) {
    const o = new THREE.Group(); let core;
    if (e === 'agua') core = new THREE.Mesh(new THREE.SphereGeometry(1, 20, 14), new THREE.MeshStandardMaterial({color: 0x3a9bff, emissive: 0x1c6fe0, emissiveIntensity: 1.6, roughness: .05, metalness: .1, transparent: true, opacity: .9}));
    else if (e === 'fuego') core = new THREE.Mesh(new THREE.SphereGeometry(1, 16, 12), new THREE.MeshBasicMaterial({color: new THREE.Color(4, 1.6, .4)}));
    else if (e === 'tierra') core = new THREE.Mesh(new THREE.DodecahedronGeometry(1, 0), new THREE.MeshStandardMaterial({color: 0x8a5a2b, roughness: .9, flatShading: true, emissive: 0x3a1800, emissiveIntensity: .6}));
    else if (e === 'aire') { core = new THREE.Group(); for (let i = 0; i < 3; i++) { const r = new THREE.Mesh(new THREE.TorusGeometry(.55 + i * .3, .06, 6, 32), new THREE.MeshBasicMaterial({color: new THREE.Color(1.4, 1.7, 1.6), transparent: true, opacity: .75 - i * .18, depthWrite: false})); r.rotation.y = Math.PI / 2; core.add(r); } }
    else if (e === 'rayo') {
      core = new THREE.Mesh(new THREE.IcosahedronGeometry(.6, 0), new THREE.MeshBasicMaterial({color: new THREE.Color(4, 3.6, 1)}));
      const lg = new THREE.BufferGeometry(); lg.setAttribute('position', new THREE.BufferAttribute(new Float32Array(24), 3));
      const ln = new THREE.Line(lg, new THREE.LineBasicMaterial({color: new THREE.Color(3, 2.8, 1)})); o.add(ln); o.userData.line = ln;
    }
    else { core = new THREE.Mesh(new THREE.OctahedronGeometry(1, 0), new THREE.MeshStandardMaterial({color: 0x9ef0ff, emissive: 0x35b8e0, emissiveIntensity: 1.3, roughness: .05, metalness: .4, flatShading: true})); }
    core.traverse(n => { if (n.isMesh) n.castShadow = true; });
    o.add(core); o.userData.core = core;
    const h = halo(EL[e].c, 3); o.add(h); o.userData.halo = h;
    scene.add(o); return o;
  }
  const pools = {};
  const getShot = (e, i) => { const a = pools[e] || (pools[e] = []); while (a.length <= i) a.push(mkShot(e)); return a[i]; };

  // ---------- partículas ----------
  const MAXP = 1500, pg = new THREE.BufferGeometry();
  const pPos = new Float32Array(MAXP * 3), pCol = new Float32Array(MAXP * 3), pSz = new Float32Array(MAXP), pA = new Float32Array(MAXP);
  const attr = (name, arr, n) => { const a = new THREE.BufferAttribute(arr, n); a.setUsage(THREE.DynamicDrawUsage); pg.setAttribute(name, a); return a; };
  const aPos = attr('position', pPos, 3), aCol = attr('pcolor', pCol, 3), aSz = attr('psize', pSz, 1), aA = attr('palpha', pA, 1);
  const pMat = new THREE.ShaderMaterial({
    uniforms: {uScale: {value: 500}}, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending,
    vertexShader: 'attribute vec3 pcolor;attribute float psize;attribute float palpha;varying vec3 vC;varying float vA;uniform float uScale;void main(){vC=pcolor;vA=palpha;vec4 mv=modelViewMatrix*vec4(position,1.);gl_PointSize=psize*uScale/-mv.z;gl_Position=projectionMatrix*mv;}',
    fragmentShader: 'varying vec3 vC;varying float vA;void main(){float d=length(gl_PointCoord-.5);if(d>.5)discard;float a=smoothstep(.5,.0,d);gl_FragColor=vec4(vC*(1.2+a),a*vA);}'
  });
  const pts = new THREE.Points(pg, pMat); pts.frustumCulled = false; scene.add(pts);

  // ---------- posprocesado (brillo) ----------
  const composer = new EffectComposer(renderer);
  composer.addPass(new RenderPass(scene, cam));
  composer.addPass(new UnrealBloomPass(new THREE.Vector2(256, 256), .6, .55, .85));
  composer.addPass(new OutputPass());

  function size() {
    const r = stage.getBoundingClientRect(); if (!r.width || !r.height) return;
    renderer.setSize(r.width, r.height, false); composer.setSize(r.width, r.height);
    cam.aspect = r.width / r.height; cam.updateProjectionMatrix();
    pMat.uniforms.uScale.value = gl.height / (2 * Math.tan(THREE.MathUtils.degToRad(cam.fov / 2)));
  }
  new ResizeObserver(size).observe(stage); size();

  // ---------- cada fotograma ----------
  let t = 0, camX = 0, camZ = 10;
  const v3 = new THREE.Vector3();
  function render(dt) {
    if (!gl.clientWidth) return;
    t += dt;
    const fs = G.f.length === 2 ? G.f : null;
    for (let i = 0; i < 2; i++) { const m = M[i]; m.g.visible = !!fs; m.ring.visible = !!fs; if (fs) poseF(m, fs[i], t, dt); }

    for (const k in pools) for (const o of pools[k]) o.visible = false;
    for (const l of shotLights) l.intensity = 0;
    const idx = {}; let li = 0;
    for (const s of G.shots.concat(G.rshots)) {
      if (s.dead || G.gone.has(s.gid)) continue;
      const i = idx[s.e] = (idx[s.e] || 0); idx[s.e]++;
      const o = getShot(s.e, i), c = o.userData.core, d = s.vx < 0 ? -1 : 1;
      o.visible = true; o.position.set(X(s.x), Y(s.y), 0); o.scale.setScalar(s.r / 100 * 1.15);
      if (s.e === 'tierra') { c.rotation.z -= dt * 6 * d; c.rotation.x += dt * 3; }
      else if (s.e === 'aire') c.rotation.x += dt * 14 * d;
      else if (s.e === 'fuego') c.scale.setScalar(1 + .15 * Math.sin(t * 30 + i));
      else if (s.e === 'hielo') { c.scale.set(1.8 * d, .75, .75); c.rotation.x += dt * 4; }
      else if (s.e === 'rayo') {
        c.rotation.y += dt * 20;
        const p = o.userData.line.geometry.attributes.position;
        for (let k = 0; k < 8; k++) p.setXYZ(k, (-1.6 + k * 3.2 / 7) * d, k === 0 || k === 7 ? 0 : (Math.random() - .5) * 1.3, (Math.random() - .5) * .4);
        p.needsUpdate = true;
      }
      const adv = s.k === 'a';
      o.userData.halo.material.opacity = adv ? 1 : .6;
      o.userData.halo.scale.setScalar((adv ? 4 : 3) * (1 + .1 * Math.sin(t * 20 + i)));
      if (li < shotLights.length) { const L = shotLights[li++]; L.position.copy(o.position); L.color.set(EL[s.e].c); L.intensity = adv ? 9 : 4; }
    }

    const n = Math.min(G.parts.length, MAXP);
    for (let i = 0; i < n; i++) {
      const p = G.parts[i], c = getC(p.c);
      pPos[i * 3] = X(p.x); pPos[i * 3 + 1] = Y(p.y); pPos[i * 3 + 2] = ((i % 7) - 3) * .05;
      pCol[i * 3] = c.r; pCol[i * 3 + 1] = c.g; pCol[i * 3 + 2] = c.b;
      pSz[i] = p.r * 2 / 100 * 1.3; pA[i] = Math.max(0, Math.min(1, p.life / p.max));
    }
    pg.setDrawRange(0, n);
    aPos.needsUpdate = aCol.needsUpdate = aSz.needsUpdate = aA.needsUpdate = true;

    for (let i = 0; i < EN; i++) {
      ep[i * 3 + 1] += dt * (.2 + (i % 3) * .08); ep[i * 3] += Math.sin(t + i) * dt * .1;
      if (ep[i * 3 + 1] > 9) ep[i * 3 + 1] = 0;
    }
    eg.attributes.position.needsUpdate = true;
    rune.rotation.z = t * .25;
    for (const tc of torches) { const f = 1 + .12 * Math.sin(t * 13 + tc.seed) + .08 * Math.sin(t * 29 + tc.seed * 2); tc.flame.scale.setScalar(1.1 * f); tc.light.intensity = 14 * f; }

    let mid = 0, span = 4.6;
    if (fs) { mid = (X(fs[0].x) + X(fs[1].x)) / 2; span = Math.abs(X(fs[0].x) - X(fs[1].x)); }
    const tx = mid * .75, tz = 6.6 + span * .27 + (G.phase === 'count' ? G.count * 1.1 : 0);
    const k = Math.min(1, dt * 3); camX += (tx - camX) * k; camZ += (tz - camZ) * k;
    const sh = G.shake || 0; G.shake = Math.max(0, sh - dt * 1.6);
    cam.position.set(camX + (Math.random() - .5) * sh * .3, 1.75 + camZ * .05 + (Math.random() - .5) * sh * .3, camZ);
    cam.lookAt(camX, .95, 0);
    composer.render(dt);
  }
  function toScreen(x, y) { v3.set(X(x), Y(y), 0).project(cam); return [(v3.x + 1) / 2, (1 - v3.y) / 2]; }
  return {render, toScreen};
}
