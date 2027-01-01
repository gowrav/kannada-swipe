// Runs the recogniser from web/index.html in Node and writes reference output
// that the Swift tests compare against. Usage: node tools/make-golden.mjs
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const html = readFileSync(join(root, 'web/index.html'), 'utf8');
const from = html.indexOf('const TIERS=');
const to = html.indexOf('// ---------- Interface');
if (from < 0 || to < 0) throw new Error('Could not find the recogniser in web/index.html');
const api = new Function(html.slice(from, to) +
  ';return {TIERS,PHRASES,WORDS,TPL,NEXT,match,route,toKn,typed,spell,POS};')();

const latin = ['girish', 'gireesh', 'namaskara', 'bengaluru', 'kannada', 'shubha', 'habba', 'mane',
  'sante', 'ondu', 'amma', 'kshama', 'raama', 'krishna', 'ganga', 'sampige', 'anna', 'oota', 'aitu',
  'gowri', 'thumba', 'dhanyavada', 'phala', 'jhari', 'xerox', 'quiz', 'a', 'n', 'nk', 'ho', 'shu'];

const golden = {
  tiers: api.TIERS.map(t => t.trim().split(/\s+/)),
  phrases: api.PHRASES.split('|'),
  words: api.WORDS.map(o => ({ w: o.w, f: o.f, sp: o.sp })),
  next: api.NEXT,
  toKn: latin.map(s => [s, api.toKn(s)]),
  typed: latin.map(s => [s, api.typed(s)]),
  // An exact swipe through the key centres of every spelling, with and without a previous word.
  match: api.TPL.map(t => ({ s: t.s, w: t.o.w, plain: api.match(api.route(t.s), ''), afterHosa: api.match(api.route(t.s), 'ಹೊಸ') })),
};
const out = join(root, 'Tests/KannadaSwipeCoreTests/Fixtures/golden.json');
writeFileSync(out, JSON.stringify(golden));
console.log(`${golden.words.length} words, ${golden.match.length} spellings -> ${out}`);
