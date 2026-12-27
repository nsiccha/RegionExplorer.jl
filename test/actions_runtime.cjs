// Execute the Julia-generated script with an instrumented DOM boundary.
// Rendering belongs to the existing browser checks; this checks actions,
// scoping, serialized data and listener reuse without a server or browser.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const fixture = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const listeners = new Map(), searches = [], revealed = [], zooms = [];
const document = {
  addEventListener(type, fn) {
    if (!listeners.has(type)) listeners.set(type, []);
    listeners.get(type).push(fn);
  },
  querySelector(selector) {
    assert.equal(selector, '[data-region-zoom="a"]');
    return {click: () => zooms.push('a')};
  }
};
const window = {
  htmxoTableSearch: (table, query) => searches.push([table, query]),
  htmxoReveal: (key, options) => revealed.push([key, {...options}])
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
// HTMXObjects owns row lookup. Pass the original key and scope even for a missing table.
for (const table of ['#chosen', '#missing', undefined, null]) {
  for (const key of ['Köln 1', 0]) {
    emit('aov:click', {detail: {id: 'open', datum: {table, key}}});
    assert.deepEqual(revealed.splice(0), [[key, {within: table ?? undefined, scroll: false, address: true}]]);
  }
}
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
