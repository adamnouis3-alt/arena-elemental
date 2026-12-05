// Civilisations fixture: runs the top-level world generation of the civilisations WIP
// (site/mundo_razas_wip.html, or the path given as argv[2]) under node with THREE/DOM stubbed (same stub
// as tools/extract_world.mjs), and records what the civ section ("civilizaciones: orcos, elfos, elfos
// oscuros y enanos") produced: CIV table, the 24 civ MOB entries, KINDS, goblin drops with 'moneda',
// civ settlements (CAMPS with c.civ), their tunnels and traps, MARKETS with merchants, the number of
// draws from the territory generator rr=mulberry(31337) and from the world stream rnd.
// Output: data/civ_fixture.json (used by tests/test_civs.gd). The civ MOB/KINDS/ITEMS entries in
// data/reference_tables.json were HAND-ADDED from this output (tools/extract_reference.mjs reads
// reference/mundo.html, which has no civilisations: re-running it drops them; re-add with --tables).
// Usage: node tools/extract_civs.mjs [path/to/mundo_razas_wip.html] [--tables]
import fs from 'node:fs';
import vm from 'node:vm';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const args = process.argv.slice(2);
const writeTables = args.includes('--tables');
const src0 = args.find(a => !a.startsWith('--')) || path.join(root, '../../site/mundo_razas_wip.html');
const html = fs.readFileSync(src0, 'utf8');
const lines = html.split('\n');
const startLine = lines.findIndex(l => l.startsWith('import {mergeGeometries}')) + 1;
const endLine = lines.findIndex(l => l.startsWith('/* ---------- bucle'));
if (startLine <= 0 || endLine < 0) throw new Error('markers not found');
let src = lines.slice(startLine, endLine).join('\n');

const handler = {
  get(t, k) {
    if (k === Symbol.toPrimitive) return () => 0;
    if (k === Symbol.iterator) return function* () {};
    if (k === 'then') return undefined;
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

const ctx = {
  Math, Object, JSON, Array, Number, String, Map, Set, WeakSet, Float32Array, Uint16Array, Uint8Array, Int32Array, Symbol, Error, Infinity, NaN,
  console, setTimeout: () => 0, setInterval: () => 0, requestAnimationFrame: () => 0, performance: {now: () => 0},
  innerWidth: 1280, innerHeight: 720, devicePixelRatio: 1, addEventListener: () => {}, matchMedia: () => ({matches: false}),
  localStorage: {getItem: () => null, setItem: () => {}}, navigator: {}, location: {search: '', href: ''},
  document: U(), window: {}, URL: function () { return {href: ''}; }, Peer: U(),
  THREE: U(), EffectComposer: U(), RenderPass: U(), UnrealBloomPass: U(), OutputPass: U(), ShaderPass: U(), mergeGeometries: () => U(),
};
ctx.window = ctx; ctx.globalThis = ctx;
vm.createContext(ctx);
src = src.replace(/import\.meta\.url/g, "''");
src = src.replace('const rnd=mulberry(20261204);', 'const __r=mulberry(20261204);const rnd=()=>{globalThis.__draws++;return __r()};');
if (!src.includes('const rr=mulberry(31337),MARKETS=[];')) throw new Error('rr marker not found');
src = src.replace('const rr=mulberry(31337),MARKETS=[];', 'const __rr=mulberry(31337),rr=()=>{globalThis.__rrd++;return __rr()},MARKETS=[];globalThis.__rnd0=globalThis.__draws;');
src += `\n;globalThis.__out={
 CIV:JSON.parse(JSON.stringify(CIV)),
 MOB:Object.fromEntries(Object.entries(MOB).filter(([k,v])=>v.civ||k.startsWith('gob_')).map(([k,v])=>[k,JSON.parse(JSON.stringify(v))])),
 KINDS:[...KINDS], moneda:ITEMS.moneda,
 camps:CAMPS.map(c=>({i:c.i,civ:c.civ||null,n:c.n,art:c.art||null,x:c.x,z:c.z,h:c.h,R:c.R,lvl:c.lvl,ga:c.ga,gy:c.gy,
  towers:c.towers.map(t=>({x:t.x,y:t.y,z:t.z})),hall:c.hall,fire:c.fire?{x:c.fire.x,y:c.fire.y,z:c.fire.z}:null,gcols:c.gcols.length,tc:c.tc||null,fc:c.fc||null})),
 tunnels:TUNNELS.map(t=>({x:t.x,z:t.z,y:t.y,ex:t.ex,ez:t.ez,n:t.n,camp:t.camp})),
 traps:TRAPS.map(t=>({x:t.x,z:t.z,y:t.y,lvl:t.lvl})),
 markets:MARKETS.map(m=>({n:m.n,x:m.x,z:m.z,h:m.h,R:m.R,mer:m.mer.map(q=>({race:q.race,n:q.n,x:q.x,z:q.z,y:q.y,ry:q.ry,stock:q.stock}))})),
 removed:{trees:trees.reduce((a,t,i)=>(t.removed||t.on===false?a.push(i):0,a),[]).length},
 cols:(()=>{let n=0;for(const a of grid.values())n+=a.length;return n})(),
 inSafe:[[0,0],[MARKETS[0]?MARKETS[0].x:0,MARKETS[0]?MARKETS[0].z:0]].map(([x,z])=>inSafe(x,z))};`;
ctx.__draws = 0; ctx.__rrd = 0;
vm.runInContext(src, ctx, {filename: 'mundo-razas-world.js'});
const out = ctx.__out;
out.rnd_draws = ctx.__draws;
out.rnd_draws_before_civ = ctx.__rnd0;
out.rr_draws = ctx.__rrd;
out.rr_next = Array.from({length: 2}, () => vm.runInContext('__rr()', ctx) * 4294967296);
out.source = path.basename(src0);
fs.writeFileSync(path.join(root, 'data/civ_fixture.json'), JSON.stringify(out));
console.log('rnd draws', out.rnd_draws, '(before civ', out.rnd_draws_before_civ + ')', 'rr draws', out.rr_draws,
  'camps', out.camps.map(c => (c.civ || 'gob') + '@' + c.x.toFixed(1) + ',' + c.z.toFixed(1)).join(' '),
  'markets', out.markets.map(m => m.n + '@' + m.x.toFixed(1) + ',' + m.z.toFixed(1) + ' mer ' + m.mer.length).join(' '),
  'tunnels', out.tunnels.length, 'traps', out.traps.length, 'cols', out.cols, 'kinds', out.KINDS.length);

if (writeTables) {
  // Appends the civ kinds to data/reference_tables.json (after the Godot-only orco/orco_jefe), adds the
  // 'moneda' drops to the goblins and ITEMS.moneda, and stores CIV for the sim.
  const tp = path.join(root, 'data/reference_tables.json');
  const T = JSON.parse(fs.readFileSync(tp, 'utf8'));
  for (const k of ['gob_gue', 'gob_exp', 'gob_arq', 'gob_cha', 'gob_esc', 'gob_rey']) T.MOB[k].drops = out.MOB[k].drops;
  for (const k of out.KINDS.filter(k => out.MOB[k] && out.MOB[k].civ)) {
    T.MOB[k] = out.MOB[k];
    if (!T.KINDS.includes(k)) T.KINDS.push(k);
  }
  T.ITEMS.moneda = out.moneda;
  T.CIV = out.CIV;
  fs.writeFileSync(tp, JSON.stringify(T, null, 1) + "\n");
  console.log('tables updated: KINDS', T.KINDS.length);
}
