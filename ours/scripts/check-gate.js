// Exercises the answer-gate against the real seed data — the one rule the whole
// product rests on. `npm run check` compiles src/backend.ts to .check/ and runs
// this against it.
//
// Photos are resolved by Metro, not node, so the image requires are stubbed.

require.extensions['.jpg'] = (m) => {
  m.exports = { uri: 'stub' };
};

const path = require('path');
const OUT = path.resolve(process.argv[2] || '.check');
const { LocalBackend } = require(OUT + '/backend.js');
const { ME } = require(OUT + '/seed.js');

let fails = 0;
const ok = (name, cond, extra = '') => {
  console.log(`${cond ? 'PASS' : 'FAIL'}  ${name}${extra ? '  — ' + extra : ''}`);
  if (!cond) fails++;
};

(async () => {
  const b = new LocalBackend();
  const q = await b.question('2026-12-17');
  const aud = await b.audience();
  console.log(`\naudience (${aud.length}): ${aud.map((p) => p.id).join(', ')}`);
  console.log(`question: ${q.id} — "${q.text}"\n`);

  ok('daily audience is you + family', aud.length === 6 && aud.some((p) => p.id === ME));

  const before = await b.answers(q.id);
  ok('answers are withheld before you answer', before === null, `got ${JSON.stringify(before)}`);

  const st = await b.status(q.id);
  ok('status still names who answered', st.answeredIds.length > 0, st.answeredIds.join(', '));
  ok('status does not name you yet', !st.answeredIds.includes(ME));

  await b.submit({ questionId: q.id, kind: 'text', text: 'His hands.' });

  const after = await b.answers(q.id);
  ok('answering opens the gate', Array.isArray(after), `${after && after.length} answers`);
  ok('your own answer is in there', !!(after || []).find((a) => a.personId === ME));
  ok('someone is left waiting', (after || []).length < aud.length,
     `${(after || []).length} of ${aud.length}`);
  const voice = (after || []).find((a) => a.kind === 'voice');
  ok('the phone-only answer came back as voice', !!voice && voice.byPhone === true,
     voice ? `"${voice.transcript}"` : 'none');

  const twice = await b.submit({ questionId: q.id, kind: 'text', text: 'different' });
  ok('answering twice is a no-op', twice.text === 'His hands.', `got "${twice.text}"`);

  const past = await b.question('2026-12-10');
  ok('a day you never answered stays shut', (await b.answers(past.id)) === null);

  const r1 = JSON.stringify(await b.status(past.id));
  const r2 = JSON.stringify(await b.status(past.id));
  ok('the same day always reveals the same thing', r1 === r2);

  b.forget();
  ok('forget() re-shuts today', (await b.answers(q.id)) === null);

  const days = new Set();
  for (let d = 1; d <= 14; d++) {
    const qq = await b.question(`2026-12-${String(d).padStart(2, '0')}`);
    days.add(qq.text);
  }
  ok('14 days give 14 different questions', days.size === 14, `${days.size} distinct`);

  console.log(`\n${fails === 0 ? 'all good' : fails + ' failing'}`);
  process.exit(fails === 0 ? 0 : 1);
})();
