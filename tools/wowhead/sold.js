// Reads where each bought piece Wowhead names no vendor for is sold, from Wowhead Forever's item pages, for
// data/gear/wowhead-sold.json ("This item can be purchased in Ironforge (6) and Orgrimmar (2)": the page's
// "Sold by" list, each vendor with the zones it stands in and whose side it is).
// Run in the browser on a www.wowhead.com/forever page, after the window.__soldIds line
// tools/wowhead/sold.py prints. For each item: per zone ID, how many of its vendors stand there (n), and
// whose side they are (side: 1 friendly to the Alliance only, 2 to the Horde only, 0 otherwise).
// One page every 10 seconds; when the site asks for a confirmation the batch stops and sends what it read to
// tools/wowhead/receive.py (start it first, writing to a scratch file), and `sold.py --merge` folds it in.
// Then run tools/build_gear.py.
const wait = ms => new Promise(r => setTimeout(r, ms));
// The page's text, or null when Wowhead has no such item (404); a confirmation page stops the batch.
async function page(url) {
  const r = await fetch(url);
  const t = await r.text();
  if (t.includes('<title>Human Verification')) throw new Error('blocked at ' + url);
  if (r.status === 404) return null;
  if (r.status !== 200) throw new Error('blocked at ' + url);
  return t;
}
const grab = (t, id) => {
  const i = t.indexOf("id: '" + id + "'");
  if (i < 0) return null;
  const m = /data:\s*\[/g; m.lastIndex = i;
  const r = m.exec(t);
  if (!r) return null;
  const s = r.index + r[0].length - 1;
  let d = 0;
  for (let p = s; p < t.length; p++) {
    const c = t[p];
    if (c === '[') d++;
    else if (c === ']') { d--; if (d === 0) { try { return JSON.parse(t.slice(s, p + 1)); } catch (e) { return null; } } }
  }
  return null;
};
const sideOf = react => {
  const a = (react || [])[0], h = (react || [])[1];
  if (a === 1 && h !== 1) return 1;
  if (h === 1 && a !== 1) return 2;
  return 0;
};
// { zones: { zoneID: { n, side } } }, or { none: true } when the page lists no vendor.
function readItem(t) {
  const zones = {};
  for (const o of grab(t, 'sold-by') || []) {
    for (const z of o.location || []) {
      if (!(z > 0)) continue;
      const here = zones[z] || (zones[z] = { n: 0, side: sideOf(o.react) });
      here.n++;
      if (here.side !== sideOf(o.react)) here.side = 0;
    }
  }
  return Object.keys(zones).length ? { zones } : { none: true };
}
const FETCHED = new Date().toLocaleDateString('en-CA');  // the local date, as 2026-11-26
window.__sold = { done: false, read: 0, left: 0, err: null };
(async () => {
  const store = JSON.parse(localStorage.getItem('jsalSoldHeld') || '{}');
  const todo = window.__soldIds.filter(id => !(String(id) in store));
  try {
    while (todo.length) {
      const id = todo.shift();
      __sold.left = todo.length;
      const t = await page('/forever/item=' + id);
      store[id] = t === null ? { missing: true } : readItem(t);
      localStorage.setItem('jsalSoldHeld', JSON.stringify(store));
      __sold.read++;
      if (todo.length) await wait(10000);
    }
  } catch (e) { __sold.err = e.message; }
  __sold.done = true;
  const out = { fetched: FETCHED, items: store };
  if (__sold.err) out.stopped = __sold.err;
  localStorage.removeItem('jsalSoldHeld');
  location.href = 'http://127.0.0.1:8799/#' + encodeURIComponent(JSON.stringify(out));
})();
'started: ' + window.__soldIds.length + ' items; watch window.__sold'
