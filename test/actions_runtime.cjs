// Execute the Julia-generated script with an instrumented DOM boundary.
// Rendering belongs to the existing browser checks; this checks actions,
// scoping, serialized data and listener reuse without a server or browser.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const fixture = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const listeners = new Map(), searches = [], opened = [], zooms = [];
const row = (name, expanded = false, button = true) => ({
  getAttribute: () => String(expanded),
  querySelector: () => button ? {click: () => opened.push(name)} : null,
  click: () => opened.push(name)
});
const chosen = new Map([
  ['tr[data-htmxo-leaf="own"]', row('own')],
  ['[id="row-legacy"]', row('legacy')],
  ['tr[data-htmxo-leaf="expanded"]', row('expanded', true)],
  ['tr[data-htmxo-leaf="plain"]', row('plain', false, false)]
]);
const other = row('other');
const document = {
  addEventListener(type, fn) {
    if (!listeners.has(type)) listeners.set(type, []);
    listeners.get(type).push(fn);
  },
  querySelector(selector) {
    if (selector === '#chosen') return {querySelector: s => chosen.get(s) || null};
    if (selector === 'tr[data-htmxo-leaf="other"]' || selector === '#row-other') return other;
    if (selector === '[data-region-zoom="a"]') return {click: () => zooms.push('a')};
    return null;
  },
  getElementById(id) { return id === 'row-other' ? other : null; }
};
const window = {htmxoTableSearch: (table, query) => searches.push([table, query])};
const context = vm.createContext({window, document, htmxoTableSearch: window.htmxoTableSearch});
const emit = (type, event) => { for (const fn of listeners.get(type) || []) fn(event); };
const decode = s => s.replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&');

assert(!/<\/script/i.test(fixture.script), 'a route id must not close the embedding script');
vm.runInContext(fixture.script, context);
for (const id of fixture.ids) {
  emit('aov:click', {detail: {id, datum: {name: id}}});
  assert.deepEqual(searches.pop(), ['#chosen', id], `route ${JSON.stringify(id)}`);
}
assert.equal(searches.length, 0);
emit('aov:click', {detail: {id: 'valueOf', datum: {}}}); // not a registered route
assert.equal(searches.length, 0);
for (const [i, link] of fixture.links.entries()) {
  const action = decode(link.match(/data-region-action="([^"]*)"/)[1]);
  const el = {matches: () => true, getAttribute: () => action};
  emit('click', {target: {closest: () => el}, defaultPrevented: true});
  assert.deepEqual(searches.pop(), ['#chosen', fixture.queries[i]]);
  emit('click', {target: {closest: () => el}, defaultPrevented: false});
  assert.equal(searches.length, 0, 'a new-tab navigation does not search the old page');
}
for (const key of ['own', 'legacy', 'expanded', 'plain', 'other']) {
  window.regionExplorerAct({table: '#chosen', open: key});
}
window.regionExplorerAct({table: '#missing', open: 'other'});
assert.deepEqual(opened, ['own', 'legacy', 'plain'], 'explicit table confines row expansion');
window.regionExplorerAct({open: 'other'});
assert.deepEqual(opened, ['own', 'legacy', 'plain', 'other'], 'unscoped actions still search the page');
window.regionExplorerAct({zoom: 'a'});
assert.deepEqual(zooms, ['a']);
vm.runInContext(fixture.update, context);
assert.equal(listeners.get('click').length, 1);
assert.equal(listeners.get('aov:click').length, 1);
emit('aov:click', {detail: {id: 'map', datum: {}}});
assert.deepEqual(searches.pop(), ['#chosen', 'updated']);
emit('aov:click', {detail: {id: '__proto__', datum: {name: 'retained'}}});
assert.deepEqual(searches.pop(), ['#chosen', 'retained']);
console.log(`Action runtime: ${fixture.ids.length} route ids, ${fixture.queries.length} query round-trips, scoped opening and listener reuse passed`);
