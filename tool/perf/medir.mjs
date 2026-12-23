// Comanda a medição no aparelho: instala, manda o roteiro grupo a grupo,
// recolhe os resultados e escreve o CSV.
//
//   node tool/perf/medir.mjs rodar <rotulo> [grupo,grupo...]   mede e grava
//   node tool/perf/medir.mjs abrir <grupo>                     só abre o app
//   node tool/perf/medir.mjs passos '<json>'                   passos avulsos
//   node tool/perf/medir.mjs csv <rotulo>                      jsonl → csv
//
// Precisa do gateway no ar (gateway.mjs) e do roteiro instalado no aparelho. O
// passo a passo está em docs/PERFORMANCE.md.

import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { grupos, inventario } from './roteiro.mjs';

const GATEWAY = 'http://127.0.0.1:54321/__perf';
const PACOTE = 'com.devjefiro.financas.perf';
const ADB = process.env.ADB ?? 'adb';
const PASTA = process.env.PERF_PASTA ?? 'build/perf';

const espera = (ms) => new Promise((r) => setTimeout(r, ms));
const adb = (...a) => execFileSync(ADB, a, { encoding: 'utf8', maxBuffer: 1 << 26 });

async function falar(rota, corpo, metodo = corpo === undefined ? 'GET' : 'POST') {
  const r = await fetch(`${GATEWAY}/${rota}`, {
    method: metodo,
    body: corpo === undefined ? undefined : JSON.stringify(corpo),
  });
  return r.json();
}

/** Espera o aparelho terminar os passos; avisa se o app morreu no caminho. */
async function ateFicarPronto(minutos) {
  const fim = Date.now() + minutos * 60000;
  let sumido = 0;
  while (Date.now() < fim) {
    if ((await falar('estado')).pronto) return;
    await espera(400);
    if ((sumido += 1) % 15 === 0) {
      try { adb('shell', 'pidof', PACOTE); } catch { throw new Error('o app fechou sozinho'); }
    }
  }
  throw new Error(`passou de ${minutos} min`);
}

async function abrir(nome, passos) {
  const g = grupos[nome];
  if (!g) throw new Error(`grupo desconhecido: ${nome} (${Object.keys(grupos).join(', ')})`);
  await falar('reiniciar', {});
  await falar('rede', { perfil: g.rede ?? 'boa', falhas: [] });
  await falar('plano', { login: g.login, manter: g.manter, passos: passos ?? g.passos });
  adb('reverse', 'tcp:54321', 'tcp:54321');
  adb('shell', 'am', 'force-stop', PACOTE);
  adb('shell', 'dumpsys', 'gfxinfo', PACOTE, 'reset');
  adb('shell', 'input', 'keyevent', 'KEYCODE_WAKEUP');
  adb('shell', 'am', 'start', '-n', `${PACOTE}/com.devjefiro.financas.MainActivity`);
}

async function lerResultados(desde = 0) {
  return (await falar(`resultados?desde=${desde}`)).linhas;
}

async function rodar(rotulo, nomes) {
  fs.mkdirSync(PASTA, { recursive: true });
  const saida = path.join(PASTA, `${rotulo}.jsonl`);
  for (const nome of nomes) {
    const t0 = Date.now();
    const desde = (await falar('resultados?desde=0')).total;
    let falha = null;
    try {
      await abrir(nome);
      await ateFicarPronto(12);
    } catch (e) {
      falha = String(e.message ?? e);
    }
    const linhas = await lerResultados(desde);
    // O grupo medido de novo substitui o anterior no arquivo do rótulo.
    const outras = fs.existsSync(saida)
      ? fs.readFileSync(saida, 'utf8').split('\n').filter(Boolean)
        .filter((l) => JSON.parse(l).grupo !== nome) : [];
    fs.writeFileSync(saida, [...outras,
      ...linhas.map((l) => JSON.stringify({ grupo: nome, ...l }))].join('\n') + '\n');
    for (const [arquivo, args] of [['gfxinfo', ['gfxinfo', PACOTE, 'framestats']],
      ['meminfo', ['meminfo', PACOTE]]]) {
      try {
        fs.writeFileSync(path.join(PASTA, `${rotulo}-${nome}-${arquivo}.txt`), adb('shell', 'dumpsys', ...args));
      } catch { /* o app fechou: o erro já está em `falha` */ }
    }
    const erros = linhas.filter((l) => l.erro);
    console.log(`${nome}: ${linhas.length} medidas, ${erros.length} com erro, `
      + `${Math.round((Date.now() - t0) / 1000)} s${falha ? ` — ${falha}` : ''}`);
    for (const e of erros) console.log(`   ${e.item} ${e.etapa}: ${e.erro}`);
    // Sem quadro nenhum: a tela apagou ou outro app entrou na frente.
    const cegas = linhas.filter((l) => l.quadros === 0);
    if (cegas.length) console.log(`   ATENÇÃO: ${cegas.length} medidas sem quadros, desde ${cegas[0].item} ${cegas[0].etapa}`);
  }
  adb('shell', 'am', 'force-stop', PACOTE);
}

const COLUNAS = ['resposta_ms', 'conteudo_ms', 'completo_ms', 'requisicoes', 'em_serie',
  'rede_ms', 'kb', 'builds', 'builds_do_app', 'quadros', 'quadros_16', 'quadros_100',
  'pior_quadro_ms', 'fps', 'memoria_mb'];

/** Os widgets que o app escreveu, tirados do próprio código. */
function widgetsDoApp() {
  const nomes = new Set(['Obx']);
  const andar = (p) => {
    for (const e of fs.readdirSync(p, { withFileTypes: true })) {
      const alvo = path.join(p, e.name);
      if (e.isDirectory()) andar(alvo);
      else if (e.name.endsWith('.dart')) {
        for (const m of fs.readFileSync(alvo, 'utf8')
          .matchAll(/class (\w+)(?:<[^>]*>)? extends \w*Widget\b/g)) nomes.add(m[1]);
      }
    }
  };
  andar('lib');
  return nomes;
}

export function paraCsv(entrada, saida) {
  const doApp = widgetsDoApp();
  const nomes = new Map(inventario.map((i) => [i.id, i]));
  const cel = (v) => {
    const s = v === null || v === undefined ? '' : String(v);
    return /[;"\n]/.test(s) ? `"${s.replaceAll('"', '""')}"` : s;
  };
  const linhas = fs.readFileSync(entrada, 'utf8').split('\n').filter(Boolean).map((l) => JSON.parse(l));
  linhas.sort((a, b) => a.item - b.item);
  const csv = [['id', 'tela_ou_fluxo', 'etapa', ...COLUNAS, 'principais_rebuilds',
    'chamadas', 'telas_de_origem', 'observacao'].join(';')];
  for (const l of linhas) {
    const porTipo = Object.entries(l.builds ?? {});
    const meus = porTipo.filter(([n]) => doApp.has(n.replace(/<.*/, ''))).sort((a, b) => b[1] - a[1]);
    const soma = (x) => (l.builds ? x.reduce((s, [, n]) => s + n, 0) : null);
    const v = { ...l, builds: soma(porTipo), builds_do_app: soma(meus) };
    const contagem = {};
    for (const c of l.chamadas ?? []) contagem[c.alvo] = (contagem[c.alvo] ?? 0) + 1;
    csv.push([l.item, nomes.get(l.item)?.nome, l.etapa, ...COLUNAS.map((c) => v[c]),
      meus.slice(0, 6).map(([n, q]) => `${n} ${q}`).join(', '),
      Object.entries(contagem).map(([a, n]) => (n > 1 ? `${a} ×${n}` : a)).join(', '),
      [...new Set((l.chamadas ?? []).map((c) => c.tela))].join(', '),
      [l.erro, l.nota, l.adiantadas
        && `ao mesmo tempo, ${l.adiantadas} leituras adiantadas (${l.adiantadas_kb} kB)`,
      ].filter(Boolean).join('; ')].map(cel).join(';'));
  }
  // BOM: sem ele o Excel em português abre os acentos trocados.
  fs.writeFileSync(saida, `\uFEFF${csv.join('\n')}\n`);
  return linhas.length;
}

const [, , comando, ...args] = process.argv;
if (comando === 'rodar') {
  await rodar(args[0], args[1] ? args[1].split(',') : Object.keys(grupos));
} else if (comando === 'abrir') {
  await abrir(args[0], []);
  await ateFicarPronto(1);
  console.log('no ar, esperando passos');
} else if (comando === 'passos') {
  const antes = (await falar('resultados?desde=0')).total;
  const r = await falar('mais', { passos: JSON.parse(args[0]) });
  if (r.erro) throw new Error(r.erro);
  await espera(150);
  await ateFicarPronto(3);
  for (const l of await lerResultados(antes)) {
    const { chamadas = [], builds, na_tela: tela, ...resto } = l;
    console.log(JSON.stringify(resto));
    for (const c of chamadas) console.log(`   +${c.inicio} ms ${c.ms} ms ${c.status} ${c.alvo} ${c.filtros}`.slice(0, 190));
    if (tela) console.log(`   na tela: ${tela.join(' | ')}`);
  }
} else if (comando === 'csv') {
  const n = paraCsv(path.join(PASTA, `${args[0]}.jsonl`), args[1] ?? `docs/perf/${args[0]}.csv`);
  console.log(`${n} linhas`);
}
