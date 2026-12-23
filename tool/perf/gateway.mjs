// Gateway local de medição.
//
// Fica entre o app (no aparelho, por `adb reverse`) e um PostgreSQL local com
// as migrações deste repositório. Faz o papel de três peças do Supabase:
//
//   /auth/v1  — sessão de mentira: qualquer senha entra, o JWT é local
//   /rest/v1  — o subconjunto do PostgREST que o app usa, com o papel
//               `authenticated` e as claims, então a RLS vale de verdade
//   /__perf   — rede simulada, registro das chamadas e coleta de resultados
//
// Existe por dois motivos: medir com volume e latência repetíveis, e nunca
// gravar nem migrar nada no projeto real. Não usa pacote nenhum de fora.
//
//   node tool/perf/gateway.mjs            (porta 54321, banco `perf`)

import http from 'node:http';
import net from 'node:net';
import zlib from 'node:zlib';
import fs from 'node:fs';
import { createHmac, randomUUID } from 'node:crypto';

const PORTA = Number(process.env.PERF_PORTA ?? 54321);
const PG = { host: '127.0.0.1', port: Number(process.env.PERF_PG_PORTA ?? 55432) };
let BANCO = process.env.PERF_BANCO ?? 'perf';
const SAIDA = process.env.PERF_SAIDA ?? 'perf-resultados.jsonl';
const SEGREDO_LOCAL = 'gateway-local-de-medicao';
const MAX_LINHAS = 1000; // o corte padrão do PostgREST no Supabase

// ── rede simulada ────────────────────────────────────────────────────────────
//
// `boa` é a mediana medida no SM-A115M contra o projeto real (us-west-2), 24
// chamadas em série na mesma conexão, em 22/12/2026: 0,29 s. A `cauda` repete
// a distribuição daquelas 24 amostras, em que 1 a cada 4 passou de 0,8 s
// porque a borda abriu conexão nova até a origem.
const AMOSTRAS = [919, 921, 265, 281, 363, 827, 273, 1061, 294, 301, 290, 278,
  323, 253, 234, 243, 271, 297, 236, 1160, 256, 247, 926];
const PERFIS = {
  zero: { base: 0, kbps: Infinity, conexao: 0 },
  boa: { base: 285, kbps: 10000, conexao: 85 },
  cauda: { amostras: AMOSTRAS, kbps: 10000, conexao: 85 },
  '3g': { base: 700, kbps: 1600, conexao: 600 },
  offline: { offline: true },
};
let perfil = process.env.PERF_REDE ?? 'boa';
let sorteio = 0;
/** Falhas pedidas pelo teste: `[{metodo, caminho, vezes, status}]`. */
let falhas = [];
let plano = {};
const resultados = [];
/** Responde ao aparelho que terminou os passos e espera os próximos. */
let esperandoPassos = null;

const espera = (ms) => new Promise((r) => setTimeout(r, ms));

function atrasoDe(bytes, conexaoNova) {
  const p = PERFIS[perfil];
  const base = p.amostras ? p.amostras[sorteio++ % p.amostras.length] : p.base;
  const banda = p.kbps === Infinity ? 0 : (bytes * 8) / p.kbps;
  return base + banda + (conexaoNova ? p.conexao : 0);
}

// ── cliente PostgreSQL mínimo (protocolo 3, autenticação trust) ──────────────

class Conexao {
  constructor(banco) {
    this.banco = banco;
    this.fila = Promise.resolve();
    this.buffer = Buffer.alloc(0);
  }

  async abrir() {
    this.s = net.connect(PG.port, PG.host);
    this.s.setNoDelay(true);
    await new Promise((ok, erro) => {
      this.s.once('connect', ok);
      this.s.once('error', erro);
    });
    this.s.on('error', () => { this.morta = true; });
    this.s.on('close', () => { this.morta = true; });
    this.s.on('data', (d) => this.ler(d));
    const corpo = Buffer.from(
      `user\0postgres\0database\0${this.banco}\0client_encoding\0UTF8\0\0`);
    const cab = Buffer.alloc(8);
    cab.writeInt32BE(corpo.length + 8, 0);
    cab.writeInt32BE(196608, 4);
    const pronta = this.esperar();
    this.s.write(Buffer.concat([cab, corpo]));
    await pronta;
    return this;
  }

  esperar() {
    return new Promise((ok, erro) => {
      this.pendente = { ok, erro, linhas: [], falha: null };
    });
  }

  ler(d) {
    this.buffer = this.buffer.length ? Buffer.concat([this.buffer, d]) : d;
    while (this.buffer.length >= 5) {
      const tam = this.buffer.readInt32BE(1);
      if (this.buffer.length < tam + 1) return;
      const tipo = String.fromCharCode(this.buffer[0]);
      const corpo = this.buffer.subarray(5, tam + 1);
      this.buffer = this.buffer.subarray(tam + 1);
      const p = this.pendente;
      if (tipo === 'D' && p) {
        const n = corpo.readInt16BE(0);
        const linha = [];
        for (let i = 0, o = 2; i < n; i++) {
          const t = corpo.readInt32BE(o);
          o += 4;
          if (t < 0) linha.push(null);
          else { linha.push(corpo.toString('utf8', o, o + t)); o += t; }
        }
        p.linhas.push(linha);
      } else if (tipo === 'E' && p) {
        const f = {};
        for (let o = 0; corpo[o]; ) {
          const c = String.fromCharCode(corpo[o]);
          const fim = corpo.indexOf(0, o + 1);
          f[c] = corpo.toString('utf8', o + 1, fim);
          o = fim + 1;
        }
        p.falha ??= f;
      } else if (tipo === 'Z' && p) {
        this.pendente = null;
        if (p.falha) p.erro(p.falha); else p.ok(p.linhas);
      }
    }
  }

  consultar(sql) {
    const vez = this.fila.then(() => {
      const corpo = Buffer.from(`${sql}\0`);
      const cab = Buffer.alloc(5);
      cab.write('Q', 0);
      cab.writeInt32BE(corpo.length + 4, 1);
      const r = this.esperar();
      this.s.write(Buffer.concat([cab, corpo]));
      return r;
    });
    this.fila = vez.catch(() => {});
    return vez;
  }

  fechar() { this.s?.end(); this.morta = true; }
}

let livres = [];
let abertas = 0;
const esperando = [];

async function comConexao(f) {
  let c = livres.pop();
  while (c?.morta) { abertas--; c = livres.pop(); }
  if (!c) {
    if (abertas < 10) { abertas++; c = await new Conexao(BANCO).abrir(); }
    else c = await new Promise((r) => esperando.push(r));
  }
  try { return await f(c); }
  finally {
    const prox = esperando.shift();
    if (prox) prox(c); else livres.push(c);
  }
}

const lit = (v) => (v === null || v === undefined)
  ? 'null' : `'${String(v).replaceAll("'", "''")}'`;
const id = (n) => `"${String(n).replaceAll('"', '""')}"`;

// ── PostgREST mínimo ─────────────────────────────────────────────────────────

const OPS = {
  eq: '=', neq: '<>', gt: '>', gte: '>=', lt: '<', lte: '<=',
  like: 'like', ilike: 'ilike', cs: '@>', cd: '<@', ov: '&&',
};

function listaDe(texto) {
  const itens = [];
  const re = /"((?:[^"\\]|\\.)*)"|([^,]+)/g;
  for (const m of texto.matchAll(re)) {
    itens.push(m[1] !== undefined ? m[1].replace(/\\(.)/g, '$1') : m[2]);
  }
  return itens;
}

function condicao(coluna, expr) {
  let nega = false;
  if (expr.startsWith('not.')) { nega = true; expr = expr.slice(4); }
  const ponto = expr.indexOf('.');
  const op = expr.slice(0, ponto);
  const valor = expr.slice(ponto + 1);
  let sql;
  if (op === 'is') {
    if (!/^(null|true|false|unknown)$/i.test(valor)) throw { M: `is.${valor}` };
    sql = `${coluna} is ${valor}`;
  } else if (op === 'in') {
    const itens = listaDe(valor.replace(/^\(|\)$/g, ''));
    sql = itens.length
      ? `${coluna} in (${itens.map(lit).join(',')})` : 'false';
  } else if (OPS[op]) {
    const v = op === 'like' || op === 'ilike' ? valor.replaceAll('*', '%') : valor;
    sql = `${coluna} ${OPS[op]} ${lit(v)}`;
  } else {
    throw { C: 'PGRST100', M: `operador desconhecido: ${op}` };
  }
  return nega ? `not (${sql})` : sql;
}

/** Quebra em vírgulas de fora dos parênteses. */
function quebrar(texto) {
  const partes = [];
  let nivel = 0;
  let atual = '';
  for (const c of texto) {
    if (c === '(') nivel++;
    if (c === ')') nivel--;
    if (c === ',' && nivel === 0) { partes.push(atual); atual = ''; }
    else atual += c;
  }
  if (atual.trim()) partes.push(atual);
  return partes.map((p) => p.trim());
}

function logica(tabela, texto, juncao) {
  const partes = quebrar(texto.replace(/^\(|\)$/g, ''));
  return `(${partes.map((p) => {
    const m = /^(or|and)(\(.*\))$/.exec(p);
    if (m) return logica(tabela, m[2], m[1]);
    const i = p.indexOf('.');
    return condicao(`${tabela}.${id(p.slice(0, i))}`, p.slice(i + 1));
  }).join(` ${juncao} `)})`;
}

let relacoes = null;
async function chavesEstrangeiras() {
  if (relacoes) return relacoes;
  const r = await comConexao((c) => c.consultar(
    `select conrelid::regclass::text, a.attname, confrelid::regclass::text, b.attname
       from pg_constraint k
       join pg_attribute a on a.attrelid = conrelid and a.attnum = conkey[1]
       join pg_attribute b on b.attrelid = confrelid and b.attnum = confkey[1]
      where contype = 'f' and connamespace = 'public'::regnamespace`));
  relacoes = r.map(([de, coluna, para, alvo]) => ({ de, coluna, para, alvo }));
  return relacoes;
}

/** As colunas do `select=`, com embeds de um nível para dentro. */
async function colunasDe(tabela, apelido, texto) {
  const colunas = [];
  const exigidas = [];
  for (const p of quebrar(texto || '*')) {
    const m = /^(?:([\w]+):)?([\w]+)(!inner)?\((.*)\)$/s.exec(p);
    if (!m) {
      const [nome, alvo] = p.includes(':') ? p.split(':').reverse() : [p, null];
      colunas.push(nome === '*' ? `${apelido}.*`
        : `${apelido}.${id(nome)}${alvo ? ` as ${id(alvo)}` : ''}`);
      continue;
    }
    const [, alias, rel, interna, dentro] = m;
    const fks = await chavesEstrangeiras();
    const praLa = fks.find((f) => f.de === tabela && f.para === rel);
    const praCa = fks.find((f) => f.de === rel && f.para === tabela);
    const sub = `${apelido}_${rel}`;
    const { colunas: cols } = await colunasDe(rel, sub, dentro);
    const liga = praLa
      ? `${sub}.${id(praLa.alvo)} = ${apelido}.${id(praLa.coluna)}`
      : `${sub}.${id(praCa.coluna)} = ${apelido}.${id(praCa.alvo)}`;
    const consulta = `select ${cols.join(', ')} from public.${id(rel)} ${sub} where ${liga}`;
    colunas.push(praLa
      ? `(select row_to_json(x) from (${consulta}) x) as ${id(alias ?? rel)}`
      : `(select coalesce(json_agg(x), '[]') from (${consulta}) x) as ${id(alias ?? rel)}`);
    if (interna) exigidas.push(`exists (${consulta})`);
  }
  return { colunas, exigidas };
}

const RESERVADOS = new Set(['select', 'order', 'limit', 'offset', 'on_conflict', 'columns']);

function filtrosDe(params, tabela) {
  const conds = [];
  for (const [k, v] of params) {
    if (RESERVADOS.has(k)) continue;
    if (k === 'or' || k === 'and') conds.push(logica(tabela, v, k));
    else conds.push(condicao(`${tabela}.${id(k)}`, v));
  }
  return conds;
}

function ordemDe(params, apelido) {
  const o = params.get('order');
  if (!o) return '';
  return ` order by ${o.split(',').map((p) => {
    const [col, ...mod] = p.split('.');
    return `${apelido}.${id(col)}${mod.includes('desc') ? ' desc' : ' asc'}${
      mod.includes('nullsfirst') ? ' nulls first'
        : mod.includes('nullslast') ? ' nulls last' : ''}`;
  }).join(', ')}`;
}

function sessao(req) {
  const token = (req.headers.authorization ?? '').replace(/^Bearer /i, '');
  try {
    const c = JSON.parse(Buffer.from(token.split('.')[1], 'base64url'));
    if (c.sub) return { papel: 'authenticated', claims: c };
  } catch { /* a chave anônima não é um JWT nosso */ }
  return { papel: 'anon', claims: { role: 'anon' } };
}

function naTransacao(req, sql, leitura) {
  const { papel, claims } = sessao(req);
  return comConexao(async (c) => {
    try {
      const linhas = await c.consultar(
        `begin${leitura ? ' read only' : ''}; set local role ${papel}; `
        + `select set_config('request.jwt.claims', ${lit(JSON.stringify(claims))}, true); `
        + `${sql}; commit`);
      return linhas.slice(1); // a primeira é a do set_config
    } catch (e) {
      await c.consultar('rollback').catch(() => {});
      throw e;
    }
  });
}

const STATUS_DO_ERRO = (c) => c === '42501' ? 403
  : c?.startsWith('23') ? 409 : c === '42P01' || c === '42883' ? 404 : 400;

function umaSo(req, texto, n) {
  if (!(req.headers.accept ?? '').includes('vnd.pgrst.object')) return { texto };
  if (n === 1) return { texto: texto.slice(1, -1) };
  return {
    status: 406,
    texto: JSON.stringify({
      code: 'PGRST116', details: `The result contains ${n} rows`,
      hint: null, message: 'Cannot coerce the result to a single JSON object',
    }),
  };
}

async function tabela(req, nome, params, corpo) {
  const prefere = req.headers.prefer ?? '';
  const devolve = prefere.includes('return=representation');
  const { colunas, exigidas } = await colunasDe(nome, 't', params.get('select'));
  const filtros = [...filtrosDe(params, 't'), ...exigidas];
  const onde = filtros.length ? ` where ${filtros.join(' and ')}` : '';
  const agrega = (de) => `select coalesce(json_agg(r), '[]')::text, count(*) from (${de}) r`;

  if (req.method === 'GET' || req.method === 'HEAD') {
    const limite = Math.min(Number(params.get('limit') ?? MAX_LINHAS), MAX_LINHAS);
    const desvio = Number(params.get('offset') ?? 0);
    let sql = agrega(`select ${colunas.join(', ')} from public.${id(nome)} t${onde}`
      + `${ordemDe(params, 't')} limit ${limite} offset ${desvio}`);
    if (prefere.includes('count=exact')) {
      sql += `; select count(*) from public.${id(nome)} t${onde}`;
    }
    const [[texto, n], conta] = await naTransacao(req, sql, true);
    const total = conta ? conta[0] : '*';
    return {
      status: 200, ...umaSo(req, texto, Number(n)),
      cabecalhos: { 'content-range': Number(n)
        ? `${desvio}-${desvio + Number(n) - 1}/${total}` : `*/${total}` },
    };
  }

  const saida = devolve
    ? `with t as (%) ${agrega(`select ${colunas.join(', ')} from t`)}`
    : null;
  let escreve;
  if (req.method === 'POST') {
    const linhas = Array.isArray(corpo) ? corpo : [corpo];
    const chaves = [...new Set(linhas.flatMap((l) => Object.keys(l)))];
    const cols = chaves.map(id).join(', ');
    escreve = `insert into public.${id(nome)} (${cols}) select ${cols}`
      + ` from json_populate_recordset(null::public.${id(nome)}, ${lit(JSON.stringify(linhas))})`;
    if (prefere.includes('resolution=')) {
      const alvo = params.get('on_conflict')?.split(',')
        ?? (await comConexao((c) => c.consultar(
          `select a.attname from pg_index i join pg_attribute a on a.attrelid = i.indrelid
            and a.attnum = any(i.indkey) where i.indrelid = 'public.${nome}'::regclass
            and i.indisprimary`))).map((l) => l[0]);
      escreve += ` on conflict (${alvo.map(id).join(', ')}) do `
        + (prefere.includes('ignore-duplicates') ? 'nothing'
          : `update set ${chaves.map((k) => `${id(k)} = excluded.${id(k)}`).join(', ')}`);
    }
    escreve += ' returning *';
  } else if (req.method === 'PATCH') {
    const chaves = Object.keys(corpo);
    escreve = `update public.${id(nome)} t set ${chaves.map((k) => `${id(k)} = b.${id(k)}`).join(', ')}`
      + ` from json_populate_record(null::public.${id(nome)}, ${lit(JSON.stringify(corpo))}) b`
      + `${onde} returning t.*`;
  } else {
    if (!onde) throw { C: '21000', M: 'DELETE requires a WHERE clause' };
    escreve = `delete from public.${id(nome)} t${onde} returning t.*`;
  }
  if (!saida) {
    await naTransacao(req, `with t as (${escreve}) select count(*) from t`, false);
    return { status: req.method === 'POST' ? 201 : 204, texto: '' };
  }
  const [[texto, n]] = await naTransacao(req, saida.replace('%', () => escreve), false);
  return { status: req.method === 'POST' ? 201 : 200, ...umaSo(req, texto, Number(n)) };
}

const funcoes = new Map();
async function funcao(req, nome, args) {
  if (!funcoes.has(nome)) {
    const [f] = await comConexao((c) => c.consultar(
      `select p.proretset, t.typtype, t.typname, coalesce(array_to_json(p.proargnames)::text, '[]'),
              (select coalesce(json_agg(format_type(x, null) order by o), '[]')::text
                 from unnest(p.proargtypes) with ordinality u(x, o))
         from pg_proc p join pg_type t on t.oid = p.prorettype
        where p.pronamespace = 'public'::regnamespace and p.proname = ${lit(nome)}`));
    if (!f) {
      throw {
        C: 'PGRST202', status: 404,
        M: `Could not find the function public.${nome} in the schema cache`,
      };
    }
    funcoes.set(nome, {
      lista: f[0] === 't', composto: f[1] === 'c' || f[2] === 'record', vazio: f[2] === 'void',
      nomes: JSON.parse(f[3]), tipos: JSON.parse(f[4]),
    });
  }
  const f = funcoes.get(nome);
  const usados = f.nomes.slice(0, f.tipos.length)
    .map((n, i) => ({ n, t: f.tipos[i] })).filter((a) => a.n in (args ?? {}));
  const chamada = `public.${id(nome)}(${usados.map((a) =>
    `${id(a.n)} := (select ${id(a.n)} from a)`).join(', ')})`;
  const com = usados.length
    ? `with a as (select * from json_to_record(${lit(JSON.stringify(args))}) as _(${
      usados.map((a) => `${id(a.n)} ${a.t}`).join(', ')})) ` : '';
  const sql = f.vazio ? `${com}select ${chamada}`
    : f.lista ? `${com}select coalesce(json_agg(r), '[]')::text from ${chamada} r`
      : f.composto ? `${com}select row_to_json(r)::text from ${chamada} r`
        : `${com}select to_json(${chamada})::text`;
  const [[texto]] = await naTransacao(req, sql, false);
  return f.vazio ? { status: 204, texto: '' } : { status: 200, texto: texto ?? 'null' };
}

// ── sessão de mentira ────────────────────────────────────────────────────────

const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');

function sessaoPara(u) {
  const agora = Math.floor(Date.now() / 1000);
  const exp = agora + 30 * 86400;
  const corpo = `${b64({ alg: 'HS256', typ: 'JWT' })}.${b64({
    sub: u.id, role: 'authenticated', aud: 'authenticated', email: u.email,
    iat: agora, exp, session_id: randomUUID(),
  })}`;
  const assinatura = createHmac('sha256', SEGREDO_LOCAL).update(corpo).digest('base64url');
  return {
    access_token: `${corpo}.${assinatura}`, token_type: 'bearer', expires_in: 30 * 86400,
    expires_at: exp, refresh_token: u.id, user: usuarioJson(u),
  };
}

const usuarioJson = (u) => ({
  id: u.id, aud: 'authenticated', role: 'authenticated', email: u.email,
  email_confirmed_at: u.criado, phone: '', confirmed_at: u.criado,
  last_sign_in_at: new Date().toISOString(), created_at: u.criado, updated_at: u.criado,
  app_metadata: { provider: 'email', providers: ['email'] },
  user_metadata: JSON.parse(u.meta ?? '{}'), identities: [],
});

async function usuario(onde) {
  const [l] = await comConexao((c) => c.consultar(
    `select id, email, to_json(created_at)#>>'{}', raw_user_meta_data::text
       from auth.users where ${onde}`));
  return l && { id: l[0], email: l[1], criado: l[2], meta: l[3] };
}

async function auth(req, caminho, params, corpo) {
  const erro = (status, code, msg) => ({
    status, texto: JSON.stringify({ code: status, error_code: code, msg }),
  });
  if (caminho === 'token') {
    const u = params.get('grant_type') === 'refresh_token'
      ? await usuario(`id::text = ${lit(corpo.refresh_token)}`)
      : await usuario(`email = ${lit(corpo.email)}`);
    return u ? { status: 200, texto: JSON.stringify(sessaoPara(u)) }
      : erro(400, 'invalid_credentials', 'Invalid login credentials');
  }
  if (caminho === 'signup') {
    if (await usuario(`email = ${lit(corpo.email)}`)) {
      return erro(422, 'user_already_exists', 'User already registered');
    }
    await comConexao((c) => c.consultar(
      `insert into auth.users (email, aud, role, email_confirmed_at, raw_user_meta_data)
       values (${lit(corpo.email)}, 'authenticated', 'authenticated', now(),
               ${lit(JSON.stringify(corpo.data ?? {}))})`));
    const u = await usuario(`email = ${lit(corpo.email)}`);
    return { status: 200, texto: JSON.stringify(sessaoPara(u)) };
  }
  if (caminho === 'user') {
    const { claims } = sessao(req);
    const u = claims.sub && await usuario(`id = ${lit(claims.sub)}`);
    return u ? { status: 200, texto: JSON.stringify(usuarioJson(u)) }
      : erro(401, 'no_authorization', 'missing token');
  }
  if (caminho === 'logout') return { status: 204, texto: '' };
  return { status: 200, texto: '{}' };
}

// ── servidor ─────────────────────────────────────────────────────────────────

let registro = [];
const jaVistos = new WeakSet();

async function lerCorpo(req) {
  const partes = [];
  for await (const p of req) partes.push(p);
  return Buffer.concat(partes).toString('utf8');
}

async function controle(req, res, caminho, texto) {
  const json = (o) => {
    res.writeHead(200, { 'content-type': 'application/json' });
    res.end(JSON.stringify(o));
  };
  if (caminho === 'rede') {
    const novo = JSON.parse(texto || '{}');
    if (novo.perfil) { perfil = novo.perfil; sorteio = 0; }
    if (novo.falhas) falhas = novo.falhas;
    return json({ perfil, falhas });
  }
  if (caminho === 'registro') {
    if (req.method === 'DELETE') registro = [];
    return json(registro);
  }
  if (caminho === 'resultado') {
    fs.appendFileSync(SAIDA, `${texto.trim()}\n`);
    const r = JSON.parse(texto);
    resultados.push(r);
    // O passo pode pedir outra rede para os seguintes: ela cai e volta no meio.
    const feito = (plano.passos ?? []).find((p) => p.item === r.item && p.etapa === r.etapa);
    if (feito?.redeDepois) { perfil = feito.redeDepois; sorteio = 0; }
    return json({ ok: true });
  }
  if (caminho === 'resultados') {
    const desde = Number(new URL(req.url, 'http://x').searchParams.get('desde') ?? 0);
    return json({ total: resultados.length, linhas: resultados.slice(desde) });
  }
  // O aparelho pede os passos e avisa quando acabou; quem manda é medir.mjs.
  if (caminho === 'plano') {
    if (req.method === 'POST') { plano = JSON.parse(texto); esperandoPassos = null; }
    return json(plano);
  }
  if (caminho === 'pronto') { esperandoPassos = json; return undefined; }
  if (caminho === 'mais') {
    if (!esperandoPassos) return json({ erro: 'o aparelho ainda está medindo' });
    esperandoPassos(JSON.parse(texto));
    esperandoPassos = null;
    return json({ ok: true });
  }
  if (caminho === 'estado') return json({ pronto: esperandoPassos !== null });
  if (caminho.startsWith('trace/')) {
    fs.writeFileSync(`${SAIDA}.trace-${caminho.slice(6).replace(/\W/g, '')}.json`, texto);
    return json({ ok: true });
  }
  if (caminho === 'reiniciar') {
    // Volta o banco ao estado semeado, para uma rodada não herdar as escritas
    // da anterior. `perf_semente` é a cópia feita por preparar.sh.
    for (const c of livres) c.fechar();
    livres = []; abertas = 0;
    const adm = await new Conexao('postgres').abrir();
    await adm.consultar(`drop database if exists ${id(BANCO)} with (force)`);
    await adm.consultar(`create database ${id(BANCO)} template perf_semente`);
    adm.fechar();
    funcoes.clear(); relacoes = null;
    return json({ ok: true });
  }
  if (caminho === 'sql') { // só leitura de conferência, usada pelos testes
    const r = await comConexao((c) => c.consultar(texto));
    return json(r);
  }
  res.writeHead(404).end();
}

const servidor = http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://x');
  const [, grupo, ...resto] = url.pathname.split('/');
  const texto = await lerCorpo(req);
  if (grupo === '__perf') {
    return controle(req, res, resto.join('/'), texto)
      .catch((e) => res.writeHead(500).end(JSON.stringify(e.M ?? String(e))));
  }

  const inicio = performance.now();
  const conexaoNova = !jaVistos.has(req.socket);
  jaVistos.add(req.socket);
  if (PERFIS[perfil].offline) { req.socket.destroy(); return; }

  const caminho = resto.slice(1).join('/');
  let r;
  const falha = falhas.find((f) => f.vezes > 0 && caminho.includes(f.caminho)
    && (!f.metodo || f.metodo === req.method));
  try {
    if (falha) {
      falha.vezes--;
      if (falha.status === 0) { await espera(falha.atraso ?? 0); req.socket.destroy(); return; }
      throw { C: 'PGRST000', M: 'falha pedida pelo teste', status: falha.status };
    }
    const corpo = texto ? JSON.parse(texto) : {};
    if (grupo === 'auth') r = await auth(req, caminho, url.searchParams, corpo);
    else if (caminho.startsWith('rpc/')) {
      r = await funcao(req, caminho.slice(4), req.method === 'GET'
        ? Object.fromEntries(url.searchParams) : corpo);
    } else r = await tabela(req, caminho, url.searchParams, corpo);
  } catch (e) {
    if (!e.M) console.error(e);
    r = {
      status: e.status ?? STATUS_DO_ERRO(e.C),
      texto: JSON.stringify({
        code: e.C ?? 'XX000', details: e.D ?? null, hint: e.H ?? null,
        message: e.M ?? String(e),
      }),
    };
  }

  const banco = performance.now() - inicio;
  let saida = Buffer.from(r.texto ?? '');
  const cab = { 'content-type': 'application/json; charset=utf-8', ...r.cabecalhos };
  const cru = saida.length;
  if (cru > 1000 && (req.headers['accept-encoding'] ?? '').includes('gzip')) {
    saida = zlib.gzipSync(saida, { level: 4 });
    cab['content-encoding'] = 'gzip';
  }
  const atraso = atrasoDe(saida.length, conexaoNova);
  await espera(atraso);
  if (r.status !== 204) cab['content-length'] = saida.length;
  res.writeHead(r.status, cab);
  res.end(req.method === 'HEAD' ? undefined : saida);
  registro.push({
    em: Date.now(), metodo: req.method, caminho, busca: decodeURIComponent(url.search),
    status: r.status, banco: Math.round(banco), atraso: Math.round(atraso), bytes: cru,
  });
  if (registro.length > 20000) registro = registro.slice(-10000);
});

servidor.keepAliveTimeout = 75000;
servidor.listen(PORTA, '127.0.0.1', () => {
  console.log(`gateway em http://127.0.0.1:${PORTA} · banco ${BANCO} · rede ${perfil}`);
});
