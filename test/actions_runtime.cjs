// Execute the Julia-generated script with an instrumented DOM boundary.
// Rendering belongs to the existing browser checks; this checks actions,
// scoping, serialized data and listener reuse without a server or browser.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const fixture = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const listeners = new Map(), searches = [], opened = [], zooms = [];
const row = (name, expanded = false, button = true) => {
  const self = {getAttribute: () => String(expanded), click: () => opened.push(name)};
  return {...self, querySelector: () => button ? self : null};
};
// A row of `explorer_table`; its button opens and closes it as HTMXObjects' does.
const tableRow = ({row, button}) => {
  const state = {...button};
  const control = {
    getAttribute: name => state[name] ?? null,
    click: () => { state['aria-expanded'] = String(state['aria-expanded'] !== 'true'); }
  };
  return {
    getAttribute: name => row[name] ?? null,
    querySelector: selector => /^(button)?\[(data-htmxo-detail-toggle|aria-controls)\]$/.test(selector) ? control : null,
    isOpen: () => state['aria-expanded'] === 'true'
  };
};
const revealed = [];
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
    if (selector === 'tr[data-htmxo-leaf="other"]' || selector === '[id="row-other"]') return other;
    if (selector === '[data-region-zoom="a"]') return {click: () => zooms.push('a')};
    return chosen.get(selector) || null;
  },
  getElementById(id) { return this.querySelector(`[id="${id}"]`); }
};
const window = {
  htmxoTableSearch: (table, query) => searches.push([table, query]),
  htmxoMdReveal: target => revealed.push([target, target.isOpen && target.isOpen()])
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
for (const key of ['own', 'legacy', 'expanded', 'plain', 'other']) {
  window.regionExplorerAct({table: '#chosen', open: key});
}
window.regionExplorerAct({table: '#missing', open: 'other'});
assert.deepEqual(opened, ['own', 'legacy', 'plain'], 'explicit table confines row expansion');
window.regionExplorerAct({open: 'other'});
assert.deepEqual(opened, ['own', 'legacy', 'plain', 'other'], 'unscoped actions still search the page');
// Another click on the same mark leaves its row open, and a closed group
// around the row opens before it.
for (const written of fixture.rows) for (const table of ['#chosen', undefined]) {
  const opens = tableRow(written), {key} = written, leaf = written.row['data-htmxo-leaf'];
  chosen.set(leaf === undefined ? `[id="${written.row.id}"]` : `tr[data-htmxo-leaf="${leaf}"]`, opens);
  assert(!opens.isOpen(), `the row ${key} starts closed`);
  revealed.length = 0;
  for (const time of ['first', 'second', 'third']) {
    window.regionExplorerAct({table, open: key});
    assert(opens.isOpen(), `the row ${key} is open after the ${time} click (table: ${table})`);
  }
  assert.deepEqual(revealed, [[opens, false], [opens, true], [opens, true]], `the group around the row ${key} opens first`);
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
