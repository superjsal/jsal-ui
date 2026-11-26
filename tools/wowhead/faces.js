// Reads each boss's model from Wowhead Forever's NPC pages for data/dungeons/wowhead-faces.json: the displayId
// of the page's "View in 3D". Run in the browser on a www.wowhead.com/forever page, after the window.__faces
// line that `python -I tools/build_boss_faces.py --ask` prints (the bosses BossFaces.lua has no face for yet,
// by Wowhead zone, each with the names Wowhead may list it by; a number is an NPC's ID, for a boss its zone's
// page doesn't list). For each zone: its page (its NPCs), then the NPC page of each boss found there. One page
// every 8 seconds, kept in localStorage ("jsalFaces"), so if the site stops to ask for a confirmation, the
// script run again carries on. When done it sends what it read to tools/wowhead/receive.py (start it first,
// writing to a scratch file); `python -I tools/build_boss_faces.py --merge <that file>` folds it in.
// To start afresh: localStorage.removeItem('jsalFaces').
//
// Kept per boss: [the NPC's ID, its displayId], the first of its NPCs whose page has one; [id, 0] where none
// has, and the boss is in `unmatched` where no NPC of its names is on the zone's page.
const grab = (t, id) => {
  let i = t.indexOf("id: '" + id + "'");
  if (i < 0) i = t.indexOf('"id":"' + id + '"');
  if (i < 0) return null;
  const from = t.lastIndexOf('new Listview(', i);
  const next = t.indexOf('new Listview(', i + 5);
  const m = /"?data"?\s*:\s*\[/g; m.lastIndex = from >= 0 ? from : i;
  const r = m.exec(t);
  if (!r || (next > 0 && next < r.index)) return null;
  const s = r.index + r[0].length - 1;
  let d = 0, quoted = false;
  for (let p = s; p < t.length; p++) {
    const c = t[p];
    if (quoted) { if (c === '\\') p++; else if (c === '"') quoted = false; continue; }
    if (c === '"') quoted = true;
    else if (c === '[') d++;
    else if (c === ']') { d--; if (d === 0) { try { return JSON.parse(t.slice(s, p + 1)); } catch (e) { return null; } } }
  }
  return null;
};
// The model the page's "View in 3D" opens: its displayId, written "displayId":5027 or displayId: 5027.
const model = t => { const r = /["']?displayId["']?\s*:\s*(\d+)/.exec(t); return r ? Number(r[1]) : 0; };
const norm = s => s.toLowerCase().replace(/[^a-z0-9]/g, '');
// The pause is timed in a worker: a tab's own timers slow to one a minute in the background, a worker's don't.
const timer = new Worker(URL.createObjectURL(new Blob(['onmessage = e => setTimeout(() => postMessage(0), e.data)'])));
const wait = ms => new Promise(r => { timer.onmessage = r; timer.postMessage(ms); });
async function page(url) {
  const r = await fetch(url);
  const t = await r.text();
  if (r.status !== 200 || t.includes('<title>Human Verification')) throw new Error('blocked at ' + url);
  return t;
}
const FETCHED = new Date().toISOString().slice(0, 10);
window.__facesRead = { done: false, log: [], err: null, unmatched: [], pages: 0 };
(async () => {
  let store;
  try { store = JSON.parse(localStorage.getItem('jsalFaces') || '{}'); } catch (e) { store = {}; }
  store.bosses = store.bosses || {};
  store.zones = store.zones || {};
  store.unmatched = store.unmatched || [];
  const save = () => localStorage.setItem('jsalFaces', JSON.stringify(store));
  try {
    for (const [z, bosses] of Object.entries(window.__faces)) {
      if (store.zones[z]) continue;
      const left = Object.keys(bosses).filter(b => !store.bosses[b]);
      let npcs = [];
      if (left.some(b => bosses[b].some(n => typeof n === 'string'))) {
        npcs = grab(await page('/forever/zone=' + z), 'npcs') || [];
        __facesRead.pages++;
        await wait(8000);
      }
      for (const boss of left) {
        const names = bosses[boss];
        const want = names.filter(n => typeof n === 'string').map(norm);
        const ids = names.filter(n => typeof n === 'number');
        const hits = ids.concat(npcs.filter(n => want.includes(norm(n.name)) && !ids.includes(n.id)).map(n => n.id));
        if (!hits.length) { store.unmatched.push(z + ': ' + boss); __facesRead.unmatched.push(z + ': ' + boss); continue; }
        let got = [hits[0], 0];
        for (const id of hits) {
          const shown = model(await page('/forever/npc=' + id));
          __facesRead.pages++;
          await wait(8000);
          if (shown) { got = [id, shown]; break; }
        }
        store.bosses[boss] = got;
        save();
      }
      store.zones[z] = true;
      save();
      __facesRead.log.push(z);
    }
  } catch (e) { __facesRead.err = String(e); }
  __facesRead.done = true;
  if (__facesRead.err) return;
  location.href = 'http://127.0.0.1:8799/#' + encodeURIComponent(JSON.stringify({ fetched: FETCHED, bosses: store.bosses, unmatched: store.unmatched }));
})();
'started: ' + Object.keys(window.__faces).length + ' zones; watch window.__facesRead'
