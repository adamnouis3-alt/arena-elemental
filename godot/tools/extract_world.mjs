// Runs the reference's top-level world generation (mundo.html, from the first line after the imports up to
// the goblin-AI section) under node with a permissive stub for THREE.js and the DOM, and records what the
// seeded `rnd` stream produced: ruins, golem spots, trees, cacti, rocks/ores, bushes, flowers count,
// lairs, village, chests, goblin camps, tunnels/traps, the number of rnd() draws and the next values.
// Output: data/world_fixture.json (used by tests/test_worldgen.gd).
// Usage: node tools/extract_world.mjs
import fs from 'node:fs';
import vm from 'node:vm';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const html = fs.readFileSync(path.join(root, 'reference/mundo.html'), 'utf8');
const lines = html.split('\n');
const startLine = lines.findIndex(l => l.startsWith("import {mergeGeometries}")) + 1;
const endMarker = process.argv[2] || '/* ---------- bucle';
const endLine = lines.findIndex(l => l.startsWith(endMarker));
if (startLine <= 0 || endLine < 0) throw new Error('markers not found');
let src = lines.slice(startLine, endLine).join('\n');

// A value that absorbs any use: property get, call, construct, iteration, arithmetic (-> 0).
const handler = {
  get(t, k) {
    if (k === Symbol.toPrimitive) return () => 0;
    if (k === Symbol.iterator) return function* () {};
    if (k === 'then') return undefined; // not a thenable
    if (k === 'length' || k === 'count') return 0;
    if (!(k in t)) t[k] = U();
    return t[k];
  },
  set(t, k, v) { t[k] = v; return true; },
  apply() { return U(); },
  construct() { return U(); },
  ownKeys() { return []; },
  getOwnPropertyDescriptor() { return undefined; },
};
function U() { const f = function () {}; return new Proxy(f, handler); }

let draws = 0;
const ctx = {
  Math, Object, JSON, Array, Number, String, Map, Set, WeakSet, Float32Array, Uint16Array, Uint8Array, Int32Array, Symbol, Error, Infinity, NaN,
  console, setTimeout: () => 0, setInterval: () => 0, requestAnimationFrame: () => 0, performance: {now: () => 0},
  innerWidth: 1280, innerHeight: 720, devicePixelRatio: 1, addEventListener: () => {}, matchMedia: () => ({matches: false}),
  localStorage: {getItem: () => null, setItem: () => {}}, navigator: {}, location: {search: '', href: ''},
  document: U(), window: {}, URL: function () { return {href: ''}; }, Peer: U(),
  THREE: U(), GLTFLoader: function () { return {loadAsync: () => ({then: () => ({catch: () => {}})})}; },
  EffectComposer: U(), RenderPass: U(), UnrealBloomPass: U(), OutputPass: U(), ShaderPass: U(), mergeGeometries: () => U(),
};
ctx.window = ctx; ctx.globalThis = ctx;
vm.createContext(ctx);
// instrument rnd: count draws; expose generation results at the end
src = src.replace(/import\.meta\.url/g, "''");
src = src.replace('const rnd=mulberry(20261204);', 'const __r=mulberry(20261204);const rnd=()=>{globalThis.__draws++;return __r()};');
src += `\n;globalThis.__out={ruins,golemSpots,trees:trees.map(t=>({x:t.x,z:t.z,h:t.h,s:t.s,k:t.k})),cacti:cacti.map(c=>({x:c.x,z:c.z})),
 rocks:rockData.map(r=>({x:r.x,z:r.z,s:r.s,ore:r.ore||null})),bushes:bushes.map(b=>({x:b.x,z:b.z})),
 golems:ents.filter(o=>o.kind==='golem').map(o=>({id:o.id,x:o.home.x,z:o.home.z,col:o.col,rot:o.g.rotation&&typeof o.g.rotation.y==='number'?o.g.rotation.y:null,wob:o.wob})),
 lairs:typeof LAIRS!=='undefined'?LAIRS.map(L=>({k:L.k,x:L.x,z:L.z})):null,
 village:typeof VILLAGE!=='undefined'&&VILLAGE?{x:VILLAGE.x,z:VILLAGE.z,fx:VILLAGE.fx,fz:VILLAGE.fz,ax:VILLAGE.ax,az:VILLAGE.az}:null,
 chests:typeof CHESTS!=='undefined'?CHESTS.map(c=>({i:c.i,x:c.x,z:c.z})):null,
 camps:typeof CAMPS!=='undefined'?CAMPS.map(c=>({n:c.n,x:c.x,z:c.z,R:c.R,lvl:c.lvl})):null,
 ents:ents.map(o=>({id:o.id,kind:o.kind,x:o.g.position.x,z:o.g.position.z,lvl:o.lvl,rar:o.rar,hp:o.hp})),
 cols:(()=>{let n=0;for(const a of grid.values())n+=a.length;return n})()};`;
ctx.__draws = 0;
vm.runInContext(src, ctx, {filename: 'mundo-world.js'});
const out = ctx.__out;
out.draws = ctx.__draws;
out.next = Array.from({length: 4}, () => ctx.__draws >= 0 ? vm.runInContext('__r()', ctx) * 4294967296 : 0);
out.source_lines = [startLine + 1, endLine];
fs.writeFileSync(path.join(root, 'data/world_fixture.json'), JSON.stringify(out));
console.log('rnd draws', out.draws, 'ruins', out.ruins.length, 'golemSpots', out.golemSpots.length, 'trees', out.trees.length, 'cacti', out.cacti.length,
  'rocks', out.rocks.length, 'ores', out.rocks.filter(r => r.ore).length, 'bushes', out.bushes.length, 'lairs', out.lairs && out.lairs.length,
  'village', !!out.village, 'chests', out.chests && out.chests.length, 'camps', out.camps && out.camps.length, 'ents', out.ents.length, 'cols', out.cols);
