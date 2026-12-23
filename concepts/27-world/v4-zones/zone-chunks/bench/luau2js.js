// Tiny Luau to JavaScript translator for our build scripts (session K). Covers the subset they use; anything else is a clear error.
const KW = new Set('and break do else elseif end false for function if in local nil not or repeat return then true until while continue'.split(' '));
function lex(s) {
  const t = []; let i = 0, line = 1; const push = (k, v) => t.push({ k, v, line });
  while (i < s.length) {
    const c = s[i];
    if (c === '\n') { line++; i++; continue; } if (/\s/.test(c)) { i++; continue; }
    if (s.startsWith('--[[', i)) { const e = s.indexOf(']]', i); line += s.slice(i, e).split('\n').length - 1; i = e + 2; continue; }
    if (s.startsWith('--', i)) { while (i < s.length && s[i] !== '\n') i++; continue; }
    let m = /^(0x[0-9a-fA-F]+|\d+\.?\d*(?:[eE][+-]?\d+)?|\.\d+(?:[eE][+-]?\d+)?)/.exec(s.slice(i, i + 40)); if (m) { push('num', m[0]); i += m[0].length; continue; }
    m = /^[A-Za-z_]\w*/.exec(s.slice(i, i + 80)); if (m) { push(KW.has(m[0]) && m[0] !== 'continue' ? m[0] : 'name', m[0]); i += m[0].length; continue; }
    if (c === '"' || c === "'") { let j = i + 1, v = ''; while (s[j] !== c) { if (s[j] === '\\') { const n = s[j + 1]; v += { n: '\n', t: '\t' }[n] || n; j += 2; } else v += s[j++]; } push('str', v); i = j + 1; continue; }
    const o = ['...', '//=', '..=', '==', '~=', '<=', '>=', '..', '//', '+=', '-=', '*=', '/=', '::'].find(q => s.startsWith(q, i)) || c; push(o, o); i += o.length;
  }
  push('eof'); return t;
}
const PREC = { or: [1, 1], and: [2, 2], '<': [3, 3], '>': [3, 3], '<=': [3, 3], '>=': [3, 3], '~=': [3, 3], '==': [3, 3], '..': [5, 4], '+': [6, 6], '-': [6, 6], '*': [7, 7], '/': [7, 7], '//': [7, 7], '%': [7, 7], '^': [10, 9] };
module.exports = function compile(src, file) {
  const t = lex(src); let p = 0; const pk = () => t[p].k, nx = () => t[p++], fail = m => { throw new Error(`${file}:${t[p].line}: ${m}, got '${t[p].v ?? t[p].k}'`); };
  const is = k => pk() === k && (++p, true), want = k => pk() === k ? nx() : fail(`expected ${k}`);
  const id = n => '$' + n; const scopes = [new Set()]; const declare = n => (scopes[scopes.length - 1].add(n), id(n)); const known = n => scopes.some(s => s.has(n));
  const ref = n => known(n) ? id(n) : `G.g(${JSON.stringify(n)})`;
  const block = (...ends) => { scopes.push(new Set()); let o = ''; while (!ends.includes(pk())) { if (pk() === 'eof') fail('missing end'); o += stat(); } scopes.pop(); return o; };
  const one = e => e.multi ? `S(${e.c})` : e.c;
  function list() { const a = [expr()]; while (is(',')) a.push(expr()); return a; }
  const args = a => a.map((e, i) => i === a.length - 1 && e.multi ? `...M(${e.c})` : one(e)).join(',');
  function func(self) {
    want('('); scopes.push(new Set()); const ps = self ? [declare('self')] : []; let va = false;
    while (pk() !== ')') { if (is('...')) { va = true; break; } ps.push(declare(want('name').v)); if (!is(',')) break; } want(')');
    if (va) ps.push('...$va'); const b = block('end'); want('end'); scopes.pop(); return `(function(${ps.join(',')}){${b}})`;
  }
  function prim() {
    let e; if (is('(')) { const q = expr(); want(')'); e = { c: `(${one(q)})` }; } else if (pk() === 'name') { e = { c: '', lv: null }; const n = nx().v; e = { c: ref(n), lv: known(n) ? { v: id(n) } : { g: n } }; } else fail('expected expression');
    for (;;) {
      const ln = t[p].line;
      if (is('.')) { const n = want('name').v; e = { c: `I(${one(e)},${JSON.stringify(n)},${ln})`, lv: { o: one(e), k: JSON.stringify(n) } }; }
      else if (is('[')) { const q = expr(); want(']'); e = { c: `I(${one(e)},${one(q)},${ln})`, lv: { o: one(e), k: one(q) } }; }
      else if (is(':')) { const n = want('name').v; const a = pk() === '{' || pk() === 'str' ? [atom()] : call(); e = { c: `CM(${[one(e), JSON.stringify(n), ln].concat(a.length ? [args(a)] : []).join(',')})`, multi: true }; }
      else if (pk() === '(') { const a = call(); e = { c: `C(${[one(e), ln].concat(a.length ? [args(a)] : []).join(',')})`, multi: true }; }
      else if (pk() === 'str' || pk() === '{') { const a = [atom()]; e = { c: `C(${one(e)},${ln},${args(a)})`, multi: true }; }
      else return e;
    }
  }
  function call() { want('('); if (is(')')) return []; const a = list(); want(')'); return a; }
  function atom() {
    const k = pk(); if (k === 'num') return { c: String(Number(nx().v)) }; if (k === 'str') return { c: JSON.stringify(nx().v) }; if (k === 'nil') return nx(), { c: 'undefined' }; if (k === 'true' || k === 'false') return nx(), { c: k };
    if (k === '...') return nx(), { c: 'new MR(...$va)', multi: true }; if (k === 'function') return nx(), { c: func() };
    if (k === 'if') { nx(); const c = one(expr()); want('then'); const a = one(expr()); let b; if (pk() === 'elseif') { t[p].k = 'if'; b = one(atom()); } else { want('else'); b = one(expr()); } return { c: `(B(${c})?${a}:${b})` }; }
    if (is('{')) {
      const a = [], h = []; while (pk() !== '}') { if (pk() === '[') { nx(); const q = one(expr()); want(']'); want('='); h.push(`[${q},${one(expr())}]`); } else if (pk() === 'name' && t[p + 1].k === '=') { const n = nx().v; nx(); h.push(`[${JSON.stringify(n)},${one(expr())}]`); } else a.push(expr()); if (!is(',') && !is(';')) break; } want('}');
      return { c: `new T([${args(a)}]${h.length ? `,[${h.join(',')}]` : ''})` };
    }
    return prim();
  }
  function unary() { if (is('not')) return { c: `!B(${one(expr(8))})` }; if (is('-')) return { c: `NEG(${one(expr(8))})` }; if (is('#')) return { c: `LEN(${one(expr(8))})` }; return atom(); }
  const FN = { '+': 'ADD', '-': 'SUB', '*': 'MUL', '/': 'DIV', '%': 'MOD', '//': 'IDIV', '^': 'POW', '..': 'CAT' };
  function expr(min = 0) {
    let l = unary(); for (;;) { const o = pk(), q = PREC[o]; if (!q || q[0] <= min) return l; nx(); const r = expr(o === '..' || o === '^' ? q[1] : q[0]); const a = one(l), b = one(r);
      l = { c: o === 'and' ? `(B(tmp=${a})?${b}:tmp)`.replace(/tmp/g, 'X.t') : o === 'or' ? `OR(${a},()=>${b})` : o === '==' ? `EQ(${a},${b})` : o === '~=' ? `!EQ(${a},${b})` : FN[o] ? `${FN[o]}(${a},${b})` : `(${a}${o}${b})` };
      if (o === 'and') l = { c: `AND(${a},()=>${b})` }; }
  }
  const set = (lv, v) => lv.v ? `${lv.v}=${v};` : lv.g ? `G.s(${JSON.stringify(lv.g)},${v});` : `SET(${lv.o},${lv.k},${v});`;
  function stat() {
    const k = pk(), ln = t[p].line; if (is(';')) return '';
    if (is('local')) {
      if (is('function')) { const n = declare(want('name').v); return `let ${n}=${func()};`; }
      const ns = [want('name').v]; while (is(',')) ns.push(want('name').v); if (!is('=')) return `let ${ns.map(declare).join(',')};`;
      const e = list(); if (ns.length === 1 && e.length === 1) { const v = one(e[0]); return `var ${declare(ns[0])}=${v};`.replace(/^var/, 'let'); }
      const src = e.length === 1 ? `M(${e[0].c})` : `[${args(e)}]`; const again = ns.filter(n => scopes[scopes.length - 1].has(n)); const tmp = `$t${p}`; return `const ${tmp}=${src};` + ns.map((n, i) => { const had = scopes[scopes.length - 1].has(n); return `${had ? '' : 'let '}${declare(n)}=${tmp}[${i}];`; }).join('');
    }
    if (is('if')) { let o = `if(B(${one(expr())})){`; want('then'); o += block('elseif', 'else', 'end') + '}'; while (is('elseif')) { o += `else if(B(${one(expr())})){`; want('then'); o += block('elseif', 'else', 'end') + '}'; } if (is('else')) o += `else{${block('end')}}`; want('end'); return o; }
    if (is('for')) {
      const a = [want('name').v]; if (is('=')) { const f = one(expr()); want(','); const l = one(expr()); const s = is(',') ? one(expr()) : '1'; want('do'); scopes.push(new Set()); const v = declare(a[0]); const b = block('end'); want('end'); scopes.pop(); const q = `$s${p}`, e = `$e${p}`; return `for(let ${v}=${f},${e}=${l},${q}=${s};${q}>0?${v}<=${e}:${v}>=${e};${v}+=${q}){${b}}`; }
      while (is(',')) a.push(want('name').v); want('in'); const it = one(expr()); want('do'); scopes.push(new Set()); const v = a.map(n => n === '_' ? `$_${p}` : declare(n)); const b = block('end'); want('end'); scopes.pop(); return `for(const [${v.join(',')}] of ITER(${it},${ln})){${b}}`;
    }
    if (is('while')) { const c = one(expr()); want('do'); const b = block('end'); want('end'); return `while(B(${c})){${b}}`; } if (is('do')) { const b = block('end'); want('end'); return `{${b}}`; }
    if (is('return')) { if (['end', 'eof', 'else', 'elseif', 'until', ';'].includes(pk())) { is(';'); return 'return;'; } const e = list(); is(';'); return e.length === 1 ? `return ${e[0].c};` : `return new MR(${args(e)});`; }
    if (is('break')) return 'break;'; if (pk() === 'name' && t[p].v === 'continue' && !['=', '.', '(', '['].includes(t[p + 1].k)) { nx(); return 'continue;'; }
    if (is('function')) { let n = want('name').v, lv = { ...(known(n) ? { v: id(n) } : { g: n }) }, c = ref(n), self = false; while (pk() === '.' || pk() === ':') { self = nx().k === ':'; n = want('name').v; lv = { o: c, k: JSON.stringify(n) }; c = `I(${c},${JSON.stringify(n)},${ln})`; } return set(lv, func(self)); }
    const e = prim(); if (pk() === '=' || pk() === ',') { const ls = [e.lv]; while (is(',')) ls.push(prim().lv); want('='); const r = list(); if (ls.length === 1 && r.length === 1) return set(ls[0], one(r[0])); const tmp = `$t${p}`; return `{const ${tmp}=${r.length === 1 ? `M(${r[0].c})` : `[${args(r)}]`};${ls.map((l, i) => set(l, `${tmp}[${i}]`)).join('')}}`; }
    const m = /^(\+|-|\*|\/|\.\.|\/\/)=$/.exec(pk()); if (m) { nx(); const r = one(expr()); return set(e.lv, `${FN[m[1]]}(${e.c},${r})`); }
    if (!e.multi) fail('expected statement'); return e.c + ';';
  }
  let o = ''; while (pk() !== 'eof') o += stat() + '\n'; return o;
};
