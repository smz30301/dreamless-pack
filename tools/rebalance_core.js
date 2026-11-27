// Core campaign balance pass: player 40-80 HP, enemies by role/chapter,
// direct damage numbers (medium basic attack 8-10), +/-5 individual HP.
// Run from dog-dungeon/: node tools/rebalance_core.js
const fs = require('fs');
const path = require('path');

const root = path.resolve(__dirname, '..');
const stamp = new Date().toISOString().replace(/[-:T]/g, '').slice(0, 14);
const backupDir = path.join(root, '..', 'backups', 'balance_rebalance_' + stamp);
fs.mkdirSync(backupDir, { recursive: true });

const files = [
  'data/core_specials/roster.json',
  'data/core_specials/balance.json',
  'data/core_ecology/ecology.json',
  'data/core_demo/arenas.json',
  'data/balance/skills.json',
];

for (const rel of files) {
  const target = path.join(backupDir, rel.replace(/[\\/]/g, '__'));
  fs.copyFileSync(path.join(root, rel), target);
}

function read(rel) {
  return JSON.parse(fs.readFileSync(path.join(root, rel), 'utf8'));
}
function write(rel, value) {
  fs.writeFileSync(path.join(root, rel), JSON.stringify(value, null, '\t') + '\n', 'utf8');
}

// ---------- 1. Player special roster ----------
// HP 40-80; attack 7-11 so a medium unit's basic hit is 8-10.
const roster = read('data/core_specials/roster.json');
const rosterStats = {
  IRON_JAW: [72, 11, 3, 1, 4],
  MIND_GAP: [44, 7, 6, 8, 4],
  HALBERD: [70, 10, 4, 2, 5],
  SHADOW: [50, 10, 9, 1, 4],
  ROCK_TAMER: [58, 9, 5, 3, 5],
  BONE_PRIEST: [44, 7, 5, 8, 5],
  ASH_MEDIC: [50, 7, 5, 7, 6],
  ASH_FIRE: [68, 10, 4, 4, 4],
  DEMOLITION: [56, 9, 4, 4, 5],
  PENDULUM: [42, 7, 6, 7, 6],
  THUNDER: [62, 8, 5, 7, 4],
  CARTER: [55, 8, 6, 3, 5],
};
for (const [id, stats] of Object.entries(rosterStats)) {
  if (!roster.roles[id]) throw new Error('missing roster role ' + id);
  roster.roles[id].stats = stats;
}

// ---------- 2. Special-skill formulas ----------
// Purpose-built damage bands: single 12-18, AoE 8-12, heals 10-13.
const formula = (base, scaling) => ({ formula_type: 'attribute_scaled', base_damage: base, scaling });
const fixed = (base = 0) => ({ formula_type: 'fixed', base_damage: base, scaling: {} });
const skillFormulas = {
  p3_throw: formula(5, { attack_power: 0.9 }),
  p3_crush: formula(6, { attack_power: 1.1 }),
  p3_psychic_throw: formula(5, { spell_power: 1.0 }),
  p3_gravity: formula(5, { spell_power: 1.0 }),
  p3_thrust: formula(5, { attack_power: 0.9 }),
  p3_sweep: formula(3, { attack_power: 0.7 }),
  p3_stance: formula(2, { attack_power: 0.6 }),
  p3_draw: formula(3, { agility: 0.9 }),
  p3_crescent: formula(3, { attack_power: 0.4, agility: 0.4 }),
  p3_finisher: formula(4, { agility: 1.0 }),
  p3_pet_raid: formula(5, { attack_power: 0.9 }),
  p3_pet_duet: formula(4, { attack_power: 0.9 }),
  p3_order_bone: formula(3, { spell_power: 0.6 }),
  p3_sacrifice: formula(6, { spell_power: 1.0 }),
  p3_injection: formula(5, { spell_power: 1.2 }),
  p3_scissors: formula(4, { attack_power: 0.9 }),
  p3_dressing: formula(3, { spell_power: 1.0 }),
  p3_water_cannon: formula(4, { attack_power: 0.7 }),
  p3_water_fan: formula(3, { spell_power: 0.7 }),
  p3_water_ring: formula(4, { attack_power: 0.8 }),
  p3_detonate: formula(6, { attack_power: 1.0 }),
  p3_mark: formula(2, { spell_power: 0.5 }),
  p3_bolt: formula(6, { spell_power: 1.1 }),
  p3_chain: formula(5, { spell_power: 1.0 }),
};
for (const [id, f] of Object.entries(skillFormulas)) {
  if (!roster.skills[id]) throw new Error('missing special skill ' + id);
  roster.skills[id].formula = f;
}
for (const id of ['p3_hook', 'p3_lift', 'p3_pet_guard', 'p3_summon', 'p3_mine', 'p3_blast_guard', 'p3_delay', 'p3_echo', 'p3_advance']) {
  if (!roster.skills[id]) throw new Error('missing utility skill ' + id);
  roster.skills[id].formula = fixed(0);
}

// ---------- 3. Core multipliers and pet/bone/item values ----------
const balance = read('data/core_specials/balance.json');
balance.normal_hp = 5.0;
balance.legacy_damage = 1.0;
balance.enemy_damage = 1.0;
balance.healing = 1.0;
balance.guard = 3.0;
balance.bleeding = 6;
balance.hazard = 3.0;
balance.healing_floor = 8;
balance.pet_hp = [40, 60, 44];
balance.pet_atk = [10, 10, 14];
balance.bone_hp = 24;
balance.bone_attack = 9;
balance.hp = {
  EN01: 46, EN02: 32, EN03: 28, EN04: 34, EN05: 40, EN06: 44, EN07: 26,
  EN08: 84, EN09: 78, EN10: 34, EN11: 38, EN12: 36, EN13: 50, EN14: 46,
  EN15: 32, EN16: 90, B01: 160, B02: 240, BROOD: 24,
};

// ---------- 4. Ecology enemies (chapter 1 25-55, chapter 2 48-84, elites 84-100) ----------
const ecology = read('data/core_ecology/ecology.json');
const ecologyStats = {
  EC01: [46, 10, 12], EC02: [42, 9, 11], EC03: [38, 9, 11], EC04: [45, 10, 12],
  EC05: [55, 10, 12], EC06: [28, 7, 9], EC07: [32, 8, 10], EC08: [26, 8, 10],
  EC09: [27, 7, 9], EC10: [34, 8, 10], EC11: [32, 9, 11], EC12: [34, 9, 11],
  EC13: [30, 8, 10], EC14: [31, 9, 11], EC15: [40, 8, 10], EC16: [42, 8, 10],
  EC17: [84, 12, 14], EC18: [46, 9, 11], EC19: [88, 13, 15], EC20: [52, 10, 12],
  EC21: [54, 9, 11], EC22: [50, 8, 10], EC23: [56, 9, 11], EC24: [48, 8, 10],
  EC25: [60, 9, 11], EC26: [78, 11, 13], EC27: [82, 11, 13], EC28: [80, 12, 14],
  EC29: [74, 11, 13], EC30: [92, 13, 15], EC31: [60, 9, 11], EC32: [64, 9, 11],
  EC33: [52, 10, 12], EC34: [54, 10, 12], EC35: [58, 10, 12], EC36: [58, 10, 12],
  EC37: [96, 14, 16], EC38: [54, 10, 12], EC39: [60, 10, 12], EC40: [100, 14, 16],
};
for (const [id, [hp, attack, power]] of Object.entries(ecologyStats)) {
  if (!ecology.enemies[id]) throw new Error('missing ecology enemy ' + id);
  ecology.enemies[id].hp = hp;
  ecology.enemies[id].attack = attack;
  ecology.enemies[id].power = power;
}
ecology.summons.EC_WISP.hp = 24;
ecology.summons.EC_WISP.attack = 8;
ecology.summons.EC_SHELL.hp = 30;
ecology.summons.EC_SHELL.attack = 9;

// ---------- 5. Legacy two-chapter arena table (used when ecology is off) ----------
const arenas = read('data/core_demo/arenas.json');
const arenaStats = {
  EN01: [46, 9], EN02: [32, 8], EN03: [28, 7], EN04: [34, 8], EN05: [40, 8],
  EN06: [44, 9], EN07: [26, 7], EN08: [84, 12], EN09: [78, 11], EN10: [34, 8],
  EN11: [38, 8], EN12: [36, 8], EN13: [50, 8], EN14: [46, 9], EN15: [32, 8],
  EN16: [90, 13], B01: [160, 16], B02: [240, 18], BROOD: [24, 6],
};
for (const [id, [hp, attack]] of Object.entries(arenaStats)) {
  if (!arenas.enemies[id]) throw new Error('missing arena enemy ' + id);
  arenas.enemies[id][1] = hp;
  arenas.enemies[id][2] = attack;
}

// ---------- 6. Regular skill formulas ----------
const skillDoc = read('data/balance/skills.json');
const regularFormulas = {
  'res://skills/data/heavy_blow.tres::effect_0': formula(4, { attack_power: 0.9 }),
  'res://skills/data/cleave.tres::effect_0': formula(3, { attack_power: 0.6 }),
  'res://skills/data/execute.tres::effect_0': formula(5, { attack_power: 1.0 }),
  'res://skills/data/backstab.tres::effect_0': formula(4, { attack_power: 0.5, agility: 0.4 }),
  'res://skills/data/pounce.tres::effect_1': formula(3, { attack_power: 0.4, agility: 0.4 }),
  'res://skills/data/battering_ram.tres::e0': formula(3, { attack_power: 0.4, agility: 0.4 }),
  'res://skills/data/shield_bash.tres::effect_2': formula(3, { attack_power: 0.7 }),
  'res://skills/data/guard_breaker.tres::effect_1': formula(4, { attack_power: 0.8 }),
  'res://skills/data/follow_through.tres::effect_2': formula(4, { attack_power: 0.7 }),
  'res://skills/data/overrun.tres::effect_1': formula(4, { attack_power: 0.8 }),
  'res://skills/data/ambush.tres::effect_3': formula(4, { attack_power: 0.5, agility: 0.3 }),
  'res://skills/data/hamstring.tres::effect_1': formula(3, { attack_power: 0.7 }),
  'res://skills/data/arcane_bolt.tres::effect_0': formula(3, { spell_power: 1.0 }),
  'res://skills/data/gravity_grip.tres::effect_0': formula(2, { spell_power: 0.6 }),
  'res://skills/data/arcane_burst.tres::effect_0': formula(3, { spell_power: 0.7 }),
  'res://skills/data/chain_spark.tres::effect_1': formula(3, { spell_power: 0.7 }),
  'res://skills/data/chain_spark.tres::effect_3': formula(2, { spell_power: 0.4 }),
};
for (const [p, f] of Object.entries(regularFormulas)) {
  if (!skillDoc.damage_formulas[p]) throw new Error('missing regular formula ' + p);
  skillDoc.damage_formulas[p] = f;
}

// Non-damage effects use resource amount + existing scaling terms.
const amounts = {
  'res://skills/data/mend.tres::effect_0': 6,
  'res://skills/data/fortifying_hymn.tres::effect_1': 6,
};
for (const [p, amount] of Object.entries(amounts)) {
  const row = skillDoc.resources.find((r) => r.path === p);
  if (!row) throw new Error('missing skill effect ' + p);
  row.values.amount = amount;
}

// ---------- 7. Keep visible text in sync ----------
function replaceInFile(rel, pairs) {
  const file = path.join(root, rel);
  let text = fs.readFileSync(file, 'utf8');
  for (const [from, to] of pairs) {
    if (!text.includes(from)) throw new Error('text not found in ' + rel + ': ' + from);
    text = text.split(from).join(to);
  }
  fs.writeFileSync(file, text, 'utf8');
}
replaceInFile('skills/data/bodyguard.tres', [['2 点', '6 点']]);
replaceInFile('skills/data/mend.tres', [['基础 2', '基础 6']]);
replaceInFile('skills/data/fortifying_hymn.tres', [['基础 1', '基础 6']]);

for (const [rel, value] of [
  ['data/core_specials/roster.json', roster],
  ['data/core_specials/balance.json', balance],
  ['data/core_ecology/ecology.json', ecology],
  ['data/core_demo/arenas.json', arenas],
  ['data/balance/skills.json', skillDoc],
]) {
  write(rel, value);
}

const summary = {
  generated_at: new Date().toISOString(),
  backup_dir: backupDir,
  player_specials: rosterStats,
  enemy_ecology: ecologyStats,
  note: 'Core run uses direct values; legacy prototype data untouched.',
};
const reportDir = path.join(root, '..', 'reports', 'balance_v1');
fs.mkdirSync(reportDir, { recursive: true });
fs.writeFileSync(path.join(reportDir, 'rebalance_input.json'), JSON.stringify(summary, null, 2) + '\n', 'utf8');
console.log('WROTE', reportDir);
console.log('BACKUP', backupDir);
