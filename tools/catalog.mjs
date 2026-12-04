// Builds Commerce/Professions/Enchanting/Catalog.lua: every Enchanting recipe in WoW Forever, with its slot,
// effect, reagents and the size of its effect ("+9" for Superior Stamina).
//
// The recipe list and reagents come from anvil (github.com/fayedintoyou/anvil), pinned to a commit below:
// anvil builds them from two MIT-licensed Forever addons and audits them against Wowhead's Forever database.
// Effect sizes and reagent names come from Wowhead's Forever tooltips, cached in tools/.cache/.
//
// Run: node tools/catalog.mjs   (Node 20+). Move ANVIL_COMMIT to take a newer list.

import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';

const ANVIL_COMMIT = 'ab40daab0405d81e76e0b683a7e11ffbe01cad77';
const ANVIL = `https://raw.githubusercontent.com/fayedintoyou/anvil/${ANVIL_COMMIT}/src/core`;
const CACHE = new URL('./.cache/wowhead.json', import.meta.url);
const OUT = new URL('../Commerce/Professions/Enchanting/Catalog.lua', import.meta.url);
const USER_AGENT = 'commerce recipe catalog (github.com/fayedintoyou/commerce)';

const json = async (url) => {
  const response = await fetch(url, { headers: { 'user-agent': USER_AGENT } });
  if (!response.ok) throw new Error(`${url}: ${response.status}`);
  return response.json();
};

const cache = existsSync(CACHE) ? JSON.parse(readFileSync(CACHE, 'utf8')) : {};
const saveCache = () => {
  mkdirSync(new URL('./.cache/', import.meta.url), { recursive: true });
  writeFileSync(CACHE, JSON.stringify(cache));
};

async function tooltip(kind, id) {
  const key = `${kind}/${id}`;
  if (key in cache) return cache[key];
  for (let attempt = 0; ; attempt++) {
    const response = await fetch(`https://nether.wowhead.com/forever/tooltip/${kind}/${id}`, {
      headers: { 'user-agent': USER_AGENT },
    });
    if (response.status === 404) return (cache[key] = null);
    if (response.ok) {
      const { name, tooltip: html } = await response.json();
      const text = html.replace(/<[^>]+>/g, ' ').replace(/&nbsp;/g, ' ').replace(/&quot;/g, '"').replace(/\s+/g, ' ');
      return (cache[key] = { name, text });
    }
    if (attempt >= 4) throw new Error(`${key}: ${response.status}`);
    await new Promise((r) => setTimeout(r, 2000 * (attempt + 1)));
  }
}

/** Runs `work` over `items` four at a time, a polite trickle for Wowhead, saving the cache as it goes. */
async function gently(items, work) {
  let next = 0;
  let done = 0;
  await Promise.all(
    Array.from({ length: 4 }, async () => {
      while (next < items.length) {
        await work(items[next++]);
        if (++done % 25 === 0) saveCache();
      }
    }),
  );
  saveCache();
}

const recipes = (await json(`${ANVIL}/recipes.json`)).filter(([, , profession]) => profession === 'enchanting');
const crafting = await json(`${ANVIL}/crafting.json`);
const anvilNames = (await json(`${ANVIL}/wowhead.json`)).items;

// "Enchant 2H Weapon - Superior Impact" -> slot "2h", effect "Superior Impact"
const SLOTS = {
  Bracer: 'bracer', Chest: 'chest', Cloak: 'cloak', Boots: 'boots', Gloves: 'gloves', Shield: 'shield',
  Weapon: 'weapon', '2H Weapon': '2h', 'Off-Hand': 'offhand', Necklace: 'neck',
};

const spells = {};
await gently(recipes, async ([id]) => {
  spells[id] = await tooltip('spell', id);
});

const reagentIds = [...new Set(recipes.flatMap(([id]) => (crafting[id]?.[0] ?? []).map(([item]) => item)))];
const names = {};
await gently(reagentIds.filter((id) => !anvilNames[id]), async (id) => {
  const item = await tooltip('item', id);
  if (item) names[id] = item.name;
});
for (const id of reagentIds) names[id] ??= anvilNames[id];

const lua = (s) => `"${String(s).replace(/\\/g, '\\\\').replace(/"/g, '\\"')}"`;
const lines = [];
let services = 0;
for (const [id, name, , skill, source] of recipes.sort((a, b) => a[0] - b[0])) {
  const [reagents = [], , makes = null] = crafting[id] ?? [];
  const m = /^Enchant (.+?) - (.+)$/.exec(name);
  const slot = m ? SLOTS[m[1]] : null;
  if (m && !slot) throw new Error(`unknown enchant slot in "${name}"`);
  const text = spells[id]?.text ?? '';
  // The effect sentence: "Permanently enchant bracers to give +9 Stamina."
  const effectText = /Permanently [^.]*\./i.exec(text)?.[0]?.trim() ?? null;
  const amount = effectText ? Number(/(\d+)/.exec(effectText.replace(/^Permanently enchant (a )?2H/i, ''))?.[1] ?? NaN) : NaN;
  if (slot) services++;
  const fields = [
    `id=${id}`,
    `name=${lua(name)}`,
    `skill=${skill}`,
    `source=${lua(source)}`,
    slot ? `slot=${lua(slot)}, effect=${lua(m[2])}` : null,
    Number.isFinite(amount) ? `amount=${amount}` : null,
    makes ? `makes=${makes}` : null,
    `reagents={${reagents.map(([item, count]) => `{${item},${count}}`).join(',')}}`,
    effectText ? `text=${lua(effectText)}` : null,
  ].filter(Boolean);
  lines.push(`  {${fields.join(', ')}},`);
}

const itemLines = Object.entries(names)
  .sort(([a], [b]) => Number(a) - Number(b))
  .map(([id, n]) => `  [${id}]=${lua(n ?? '?')},`);

writeFileSync(
  OUT,
  `-- Generated by tools/catalog.mjs from anvil@${ANVIL_COMMIT.slice(0, 7)} and Wowhead's Forever tooltips.
-- Do not edit by hand: change tools/catalog.mjs and run \`node tools/catalog.mjs\`.
local _, ns = ...
ns.Catalogs = ns.Catalogs or {}
ns.Catalogs.enchanting = {
recipes = {
${lines.join('\n')}
},
items = {
${itemLines.join('\n')}
},
}
`,
);
console.log(`${recipes.length} recipes (${services} enchants), ${itemLines.length} reagents -> ${OUT.pathname}`);
