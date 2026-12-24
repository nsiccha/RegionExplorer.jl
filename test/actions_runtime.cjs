// Execute the Julia-generated script with an instrumented DOM boundary.
// Rendering belongs to the existing browser checks; this checks actions,
// scoping, serialized data and listener reuse without a server or browser.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const fixture = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const listeners = new Map(), searches = [], revealed = [], zooms = [];
// Opening a row is HTMXObjects' `htmxoReveal`; this checks which row it is given.
const row = name => ({name});
const chosen = new Map([['tr[data-htmxo-leaf="own"]', row('own')]]);
for (const {key, row: written} of fixture.rows) {
  const leaf = written['data-htmxo-leaf'];
  chosen.set(leaf === undefined ? `[id="${written.id}"]` : `tr[data-htmxo-leaf="${leaf}"]`, row(key));
}
const other = row('other');
const document = {
  addEventListener(type, fn) {
    if (!listeners.has(type)) listeners.set(type, []);
    listeners.get(type).push(fn);
  },
  querySelector(selector) {
    if (selector === '#chosen') return {querySelector: s => chosen.get(s) || null};
    if (selector === 'tr[data-htmxo-leaf="other"]' || selector === '[id="row-other"]') return other;
    if (selector === '[data-region-zoom="a"]') return {click: () => zooms.push('a')};
    return chosen.get(selector) || null;
  },
  getElementById(id) { return this.querySelector(`[id="${id}"]`); }
};
const opening = [];
const window = {
  htmxoTableSearch: (table, query) => searches.push([table, query]),
  htmxoReveal: (target, options) => { revealed.push(target.name); opening.push({...options}); }
};
const context = vm.createContext({window, document, ...window});
const emit = (type, event) => { for (const fn of listeners.get(type) || []) fn(event); };
assert(!/<\/script/i.test(fixture.script), 'a route id must not close the embedding script');
vm.runInContext(fixture.script, context);
for (const id of fixture.ids) {
  emit('aov:click', {detail: {id, datum: {name: id}}});
  assert.deepEqual(searches.pop(), ['#chosen', id], `route ${JSON.stringify(id)}`);
}
assert.equal(searches.length, 0);
emit('aov:click', {detail: {id: 'valueOf', datum: {}}}); // not a registered route
assert.equal(searches.length, 0);
for (const [i, action] of fixture.actions.entries()) {
  const el = {matches: () => true, getAttribute: () => action};
  emit('click', {target: {closest: () => el}, defaultPrevented: true});
  assert.deepEqual(searches.pop(), ['#chosen', fixture.queries[i]]);
  emit('click', {target: {closest: () => el}, defaultPrevented: false});
  assert.equal(searches.length, 0, 'a new-tab navigation does not search the old page');
}
const keys = ['own', ...fixture.rows.map(r => r.key)];
for (const key of [...keys, 'other']) window.regionExplorerAct({table: '#chosen', open: key});
window.regionExplorerAct({table: '#missing', open: 'other'});
assert.deepEqual(revealed.splice(0), keys, 'explicit table confines row expansion');
for (const key of [...keys, 'other', 'missing']) window.regionExplorerAct({open: key});
assert.deepEqual(revealed.splice(0), [...keys, 'other'], 'unscoped actions still search the page');
// A chart click leaves the page where it is and puts the row's link in the address.
for (const options of opening) assert.deepEqual(options, {scroll: false, address: true});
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
