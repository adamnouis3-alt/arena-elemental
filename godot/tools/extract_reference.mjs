// Extracts data tables and deterministic algorithms VERBATIM from reference/mundo.html,
// evaluates them with node's vm (no THREE, no DOM) and writes JSON used by Godot tests:
//   data/reference_tables.json  - MOB, TAME, MOUNT, WPN, ITEMS, RARS, RECIPES, PIECES, QUESTS...
//   data/parity_fixtures.json   - terrain H/ground/biome/slope samples, mulberry32 sequence,
//                                 mob stat formulas (level x rarity) evaluated with the reference code.
// Usage: node tools/extract_reference.mjs   (run from the project root)
import fs from 'node:fs';
import vm from 'node:vm';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const html = fs.readFileSync(path.join(root, 'reference/mundo.html'), 'utf8');

// Return the source of one statement that starts at `start`, ending at the first ';' at depth 0.
function statementAt(src, start) {
  let depth = 0, i = start, q = null, tplDepth = [];
  for (; i < src.length; i++) {
    const c = src[i];
    if (q) {
      if (c === '\\') { i++; continue; }
      if (q === '`' && c === '$' && src[i + 1] === '{') { tplDepth.push(depth); depth++; q = null; i++; continue; }
      if (c === q) q = null;
      continue;
    }
    if (c === '"' || c === "'" || c === '`') { q = c; continue; }
    if (c === '(' || c === '[' || c === '{') depth++;
    else if (c === ')' || c === ']' || c === '}') {
      depth--;
      if (tplDepth.length && depth === tplDepth[tplDepth.length - 1]) { tplDepth.pop(); q = '`'; }
    } else if (c === ';' && depth === 0) return src.slice(start, i + 1);
  }
  throw new Error('unterminated statement at ' + start);
}
function stmt(name, prefix = 'const ') {
  const k = html.indexOf(prefix + name + '=');
  if (k < 0) throw new Error('not found: ' + name);
  return statementAt(html, k);
}
function between(a, b) {
  const i = html.indexOf(a), j = html.indexOf(b, i);
  if (i < 0 || j < 0) throw new Error('markers not found: ' + a + ' / ' + b);
  return html.slice(i, j);
}

// 1) data block (EL..uid) and terrain noise block, verbatim.
const dataBlock = between('const EL={', 'const uid=');
const terrainBlock = between('/* ---------- terreno (ruido) ---------- */', '/* ---------- motor ---------- */');
// 2) individual tables.
const tableNames = ['MOB', 'KINDS', 'TAME', 'MOUNT', 'RARS', 'RAR_W', 'TIERS', 'ESS', 'FUSE', 'FEL', 'ATK', 'PIECES',
  'RECIPES', 'QUESTS', 'USE', 'SP', 'CONTRACT_K', 'DAY', 'GOBS', 'LABEL', 'FB'];
const extra = {};
for (const n of tableNames) extra[n] = stmt(n);
// MOB drops patch on the following line (MOB.arana.drops=...)
const mobPatchStart = html.indexOf('MOB.arana.drops=');
const mobPatch = html.slice(mobPatchStart, html.indexOf('\n', mobPatchStart));

// Player formulas (one statement each, verbatim)
const formulas = [stmt('MHP'), stmt('xpNeed'), stmt('wMul'), stmt('lvMul')].join('\n');

const ctx = {Math, Object, JSON, console, P: {lvl: 1, bonus: {hp: 0, pet: 0, fly: 0}, food: 0, hp: 0, water: 0, mp: 0, eq: {baculo: 'aprendiz'}}};
vm.createContext(ctx);
const prog = [dataBlock, terrainBlock, extra.MOB, mobPatch, ...tableNames.filter(n => n !== 'MOB').map(n => extra[n]), formulas,
  // expose to the context
  'globalThis.__T={EL,KEYS,ITEMS,WPN,STF,WDESC,EQUIP,MOB,KINDS,TAME,MOUNT,RARS,RAR_W,FUS_W,TIERS,ESS,FUSE,FEL,ATK,PIECES,RECIPES,QUESTS,SP,CONTRACT_K,DAY,GOBS,LABEL,FB,' +
  'USE:Object.fromEntries(Object.entries(USE).map(([k,v])=>[k,{b:v.b,m:v.m,f:v.f.toString()}]))};',
  'globalThis.__F={H,ground,biome,slopeAt,temp,desW,snoW,fbm,vnoise,hash,ridge,mulberry,smooth,clamp,lerp,wrapA,MHP,MMP,xpNeed,maxPets,lvMul,S,HALF,PLAZA,PLAZA_Y};'
].join('\n');
vm.runInContext(prog, ctx, {filename: 'mundo-extract.js'});
const T = ctx.__T, F = ctx.__F;

// --- mob stat formula, taken verbatim from mkMob ---
const mkSrc = html.slice(html.indexOf('function mkMob('), html.indexOf('const WOLF_GALLOP'));
const hpExpr = /const hp=(Math\.round\([^;]*\));/.exec(mkSrc)[1];
const dmExpr = /dm:(def\.dmg\*\(def\.boss\?1:\(1\+\(L-1\)\*\.07\)\*RR\.dmg\))/.exec(mkSrc)[1];
const xpExpr = /xpv:(Math\.round\(def\.xp\*\(def\.boss\?1:\(1\+\(L-1\)\*\.15\)\*RR\.xp\)\))/.exec(mkSrc)[1];
const statFn = new Function('def', 'L', 'RR', `return {hp:${hpExpr},dm:${dmExpr},xpv:${xpExpr}}`);

// --- fixtures ---
const fx = {source_commit: fs.readFileSync(path.join(root, 'reference/commit.txt'), 'utf8').trim(), terrain: [], noise: [], mulberry: {}, mob_stats: [], player: {}};
const r = F.mulberry(12345); // fixed sampler for sample points (independent of game seed)
const pts = [[0, 0], [8, 0], [0, 8], [25.9, 0], [26.1, 0], [40, -40], [100, 100], [-150, 75], [200, -210], [-300, -300], [310, 5], [-5, 315], [123.456, -98.765]];
for (let i = 0; i < 60; i++) pts.push([+((r() - .5) * 640).toFixed(3), +((r() - .5) * 640).toFixed(3)]);
for (const [x, z] of pts) fx.terrain.push({x, z, H: F.H(x, z), ground: F.ground(x, z), biome: F.biome(x, z), slope: F.slopeAt(x, z), temp: F.temp(x, z)});
for (const [x, y] of [[0, 0], [.5, .5], [1.25, -3.75], [-7.3, 2.2], [1000.1, -2000.7], [-0.0001, 0.0001]]) fx.noise.push({x, y, hash: F.hash(Math.floor(x), Math.floor(y)), vnoise: F.vnoise(x, y), fbm: F.fbm(x, y), fbm3: F.fbm(x, y, 3), ridge: F.ridge(x, y)});
for (const seed of [20261204, 12345, 0, -1]) { const g = F.mulberry(seed); fx.mulberry[seed] = Array.from({length: 16}, () => g() * 4294967296); } // exact u32 (JSON float parsing in Godot is not bit-exact)
for (const kind of ['lobo', 'jabali', 'ciervo', 'oso', 'arana', 'escorpion', 'espectro', 'gob_gue', 'alfa'])
  for (const L of [1, 2, 5, 10, 25, 60]) for (let ri = 0; ri < T.RARS.length; ri++)
    fx.mob_stats.push({kind, L, rar: ri, ...statFn(T.MOB[kind], L, T.RARS[ri])});
for (const lvl of [1, 2, 4, 5, 10, 15, 50, 199]) { ctx.P.lvl = lvl; fx.player[lvl] = {MHP: F.MHP(), xpNeed: F.xpNeed(lvl), maxPets: F.maxPets(), MMP: F.MMP(), lvMul: F.lvMul()}; }
// --- melee parameters, taken verbatim from meleeHit (the `let reach=...` and `if(big){...}` statements) ---
const mhSrc = html.slice(html.indexOf('function meleeHit('), html.indexOf('const slashG='));
const letStmt = /let reach=[^;]*;/.exec(mhSrc)[0];
const bigStmt = (() => { const i = mhSrc.indexOf("if(big){if(T==='espada'"); let d = 0;
  for (let k = mhSrc.indexOf('{', i); k < mhSrc.length; k++) { if (mhSrc[k] === '{') d++; else if (mhSrc[k] === '}' && --d === 0) return mhSrc.slice(i, k + 1); } })();
const meleeFn = new Function('WPN', 'wid', 'mu', 'big', `const W=WPN[wid]||WPN.puno,T=W.t,m={mu};${letStmt}${bigStmt}return {reach,arc,dmg,push,lift}`);
fx.melee = [];
for (const wid of Object.keys(T.WPN)) for (const big of [false, true]) for (const mu of [1, 1.06, 1 + 49 * .06])
  fx.melee.push({w: wid, big, mu, ...meleeFn(T.WPN, wid, mu, big)});
// --- pet bite damage (updateMobs, tamed branch), verbatim expression ---
const umSrc = html.slice(html.indexOf('function updateMobs('), html.indexOf('function updateBoss('));
const petExpr = /hurt\(best,(TAME\[o\.kind\]\.dmg\*[^,]*),''/.exec(umSrc)[1];
const petFn = new Function('TAME', 'o', 'w', `return ${petExpr}`);
fx.pet_dmg = [];
for (const kind of Object.keys(T.TAME)) for (const lvl of [1, 5, 30]) for (const pb of [0, 1])
  fx.pet_dmg.push({kind, lvl, pb, dmg: petFn(T.TAME, {kind}, {lvl, pb})});
// --- taming / mounting thresholds, read from findTarget and nearPet ---
const ftSrc = html.slice(html.indexOf('function findTarget('), html.indexOf('const LABEL='));
const npSrc = stmt('nearPet');
fx.tame_rules = {
  hp_frac: +/o\.hp>o\.max\*([.\d]+)/.exec(ftSrc)[1],
  dist: +/if\(d<([.\d]+)&&d<bd\)\{bd=d;best=\{k:'tame'/.exec(ftSrc)[1],
  mount_dist: +/\)<([.\d]+)&&Math\.abs\(o\.g\.position\.y-P\.pos\.y\)<([.\d]+)/.exec(npSrc)[1],
  mount_dy: +/\)<([.\d]+)&&Math\.abs\(o\.g\.position\.y-P\.pos\.y\)<([.\d]+)/.exec(npSrc)[2],
  tame_scale: +/sc=\(def\.sc\|\|1\)\*([.\d]+)/.exec(html.slice(html.indexOf('function tameEnt(')))[1],
  tame_xp: +/gainXP\((\d+)\);qEvent\('tame'\)/.exec(html)[1],
};
const extraSrc = {melee: letStmt + bigStmt, pet_dmg: petExpr};
fx.constants = {S: F.S, HALF: F.HALF, PLAZA: F.PLAZA, PLAZA_Y: F.PLAZA_Y};
fx.formula_source = {mob_hp: hpExpr, mob_dm: dmExpr, mob_xpv: xpExpr, player: formulas, ...extraSrc};

fs.mkdirSync(path.join(root, 'data'), {recursive: true});
fs.writeFileSync(path.join(root, 'data/reference_tables.json'), JSON.stringify(T, null, 1));
fs.writeFileSync(path.join(root, 'data/parity_fixtures.json'), JSON.stringify(fx, null, 1));
console.log('tables:', Object.keys(T).length, 'terrain samples:', fx.terrain.length, 'mob stat rows:', fx.mob_stats.length);
