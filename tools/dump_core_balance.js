const fs = require('fs');
const path = require('path');
const root = path.resolve(__dirname, '..');

function read(rel) {
  return JSON.parse(fs.readFileSync(path.join(root, rel), 'utf8'));
}

const roster = read('data/core_specials/roster.json');
const skills = read('data/balance/skills.json');
const ecology = read('data/core_ecology/ecology.json');

console.log('=== SPECIAL ROSTER ===');
for (const [id, r] of Object.entries(roster.roles)) {
  console.log([id, r.name, ...r.stats].join('\t'));
}

console.log('=== SKILL DESCRIPTIONS ===');
const dir = path.join(root, 'skills/data');
for (const f of fs.readdirSync(dir).filter((x) => x.endsWith('.tres')).sort()) {
  const s = fs.readFileSync(path.join(dir, f), 'utf8');
  const m = s.match(/^description = "(.*)"$/m);
  if (m) console.log(f + '\t' + m[1]);
}

console.log('=== ECOLOGY ROLE BANDS ===');
const bands = {};
for (const e of Object.values(ecology.enemies)) {
  const key = e.chapter + '/' + e.role;
  bands[key] = bands[key] || { hp: [], atk: [], power: [] };
  bands[key].hp.push(e.hp);
  bands[key].atk.push(e.attack);
  bands[key].power.push(e.power);
}
for (const [k, v] of Object.entries(bands)) {
  console.log(k, 'hp', Math.min(...v.hp) + '-' + Math.max(...v.hp), 'atk', Math.min(...v.atk) + '-' + Math.max(...v.atk), 'power', Math.min(...v.power) + '-' + Math.max(...v.power));
}
