// Lê os CSV de docs/perf e escreve, em Markdown, o que vai para o relatório.
//
//   node tool/perf/comparar.mjs ranking [n]    as n piores telas por impacto
//   node tool/perf/comparar.mjs tabela         antes/depois de cada tela
//   node tool/perf/comparar.mjs rede           antes/depois em 3G e sem rede
//   node tool/perf/comparar.mjs piores         o que piorou, passo a passo
//   node tool/perf/comparar.mjs documento      refaz as tabelas de docs/PERFORMANCE.md

import fs from 'node:fs';
import { inventario } from './roteiro.mjs';

function lerCsv(arquivo) {
  if (!fs.existsSync(arquivo)) return [];
  const texto = fs.readFileSync(arquivo, 'utf8').replace(/^\uFEFF/, '');
  const linhas = [];
  let linha = [];
  let cel = '';
  let aspas = false;
  for (let i = 0; i < texto.length; i++) {
    const c = texto[i];
    if (aspas) {
      if (c === '"' && texto[i + 1] === '"') { cel += '"'; i++; }
      else if (c === '"') aspas = false;
      else cel += c;
    } else if (c === '"') aspas = true;
    else if (c === ';') { linha.push(cel); cel = ''; }
    else if (c === '\n') { linhas.push([...linha, cel]); linha = []; cel = ''; }
    else cel += c;
  }
  const [cabeca, ...resto] = linhas;
  const numero = (v) => (v !== '' && Number.isFinite(Number(v)) ? Number(v) : v === '' ? null : v);
  return resto.map((l) => Object.fromEntries(cabeca.map((k, i) => [k, numero(l[i])])));
}

const antes = lerCsv('docs/perf/baseline.csv');
const depois = lerCsv('docs/perf/after.csv');
const chave = (l) => `${l.id}|${l.etapa}`;
const doDepois = new Map(depois.map((l) => [chave(l), l]));

/** Quantas vezes por mês um cliente ativo passa por aqui. Estimativa: não há
 *  dado de uso; o que importa é a ordem de grandeza. */
const VEZES = {
  1: 40, 2: 0.1, 3: 0.3, 4: 0.1, 5: 0.1, 6: 0.1, 7: 0.1, 8: 0.1, 9: 40, 10: 60,
  11: 60, 12: 6, 13: 4, 14: 4, 15: 2, 16: 0.5, 17: 0.1,
  18: 12, 19: 45, 20: 40, 21: 6, 22: 5, 23: 3, 24: 4, 25: 20, 26: 12, 27: 3, 28: 1, 29: 1, 30: 4,
  31: 60, 32: 6, 33: 60, 34: 10, 35: 4, 36: 0.1, 37: 2, 38: 1, 39: 0.1, 40: 0.1,
  41: 15, 42: 8, 43: 1, 44: 0.5, 45: 2, 46: 2, 47: 6, 48: 4, 49: 1, 50: 3,
  51: 15, 52: 10, 53: 0.5, 54: 3, 55: 3, 56: 0.5,
  57: 12, 58: 4, 59: 3, 60: 1, 61: 1, 62: 1, 63: 2, 64: 8, 65: 4, 66: 2,
  67: 4, 68: 0.5, 69: 0.5, 70: 0.3, 71: 0.3, 72: 1, 73: 1, 74: 1,
  75: 30, 76: 30, 77: 8, 78: 8, 79: 1,
};
const nome = new Map(inventario.map((i) => [i.id, i.nome]));

/** O passo que conta rebuilds roda com instrumentação ligada e é mais lento por
 *  isso; os de rede ruim têm tabela própria. */
const contaRebuilds = (l) => /rebuilds|trace/.test(l.etapa);
const redeRuim = (l) => /\((3G|sem rede|a rede voltou)\)|última vez com rede/.test(l.etapa);
const doDiaADia = antes.filter((l) => !contaRebuilds(l) && !redeRuim(l));

/** Sem "completo", a tela ficou pronta mas algo não parou de se mexer. */
const ate = (l) => l?.completo_ms ?? l?.conteudo_ms ?? null;
/** Voltar para o Início relê o mês: é o mesmo passo, saindo de qualquer tela. */
const voltaAoInicio = (l) => l.etapa === 'voltar' && l.requisicoes >= 8;
const VOLTAS = 150;
const classe = (l) => {
  const engasga = l.fps !== null && /rolagem/.test(l.etapa) && (l.fps < 50 || l.quadros_100 > 0);
  const t = ate(l) ?? 0;
  return t > 1000 || engasga ? 'P0' : t >= 300 ? 'P1' : 'P2';
};

const de = (a, b, sufixo = '') => {
  const v = (x) => (x === null || x === undefined ? '—' : `${x}`);
  return depois.length ? `${v(a)} → ${v(b)}${sufixo}` : `${v(a)}${sufixo}`;
};
const linhaMd = (cs) => `| ${cs.join(' | ')} |`;
let saida = [];
const diz = (linha) => saida.push(linha);
const colher = (f) => { saida = []; f(); return saida.join('\n'); };

function ranking(n) {
  const voltas = doDiaADia.filter(voltaAoInicio).sort((a, b) => ate(a) - ate(b));
  const tipica = voltas[voltas.length >> 1];
  const linhas = [
    ...doDiaADia.filter((x) => !voltaAoInicio(x)),
    ...(tipica ? [{ ...tipica, id: 11, etapa: 'voltar de outra tela', vezes: VOLTAS }] : []),
  ].filter((x) => ate(x) !== null)
    .map((x) => ({ ...x, vezes: x.vezes ?? VEZES[x.id] ?? 1 }))
    .map((x) => ({ ...x, impacto: (ate(x) / 1000) * x.vezes }))
    .sort((a, b) => b.impacto - a.impacto);
  // De cada tela, o passo que mais pesa; voltar ao Início conta à parte.
  const vistas = new Set();
  const l = linhas.filter((x) => {
    const k = `${x.id}|${x.vezes === VOLTAS}`;
    return !vistas.has(k) && vistas.add(k);
  });
  diz(linhaMd(['#', 'Tela ou fluxo', 'Passo', '1ª reação', 'Pronto em',
    'Requisições (em série)', 'kB', 'Vezes/mês', 'Espera/mês', 'Classe']));
  diz(linhaMd(['--:', '---', '---', '--:', '--:', '--:', '--:', '--:', '--:', ':-:']));
  l.slice(0, n).forEach((x, i) => diz(linhaMd([i + 1, `${x.id}. ${nome.get(x.id)}`,
    x.etapa, `${x.resposta_ms ?? '—'} ms`, `${ate(x)} ms`, `${x.requisicoes} (${x.em_serie})`,
    x.kb, x.vezes, `${Math.round(x.impacto)} s`, classe(x)])));
}

function lista() {
  diz(linhaMd(['Nº', 'Tela ou fluxo', 'Código', 'Como se chega']));
  diz(linhaMd(['--:', '---', '---', '---']));
  for (const i of inventario) diz(linhaMd([i.id, i.nome, `\`${i.arquivo}\``, i.como]));
}

const ABRE = /^abrir( a frio| de novo)?$/;
const MES = /^(mês anterior|escolher outubro)$/;

function tabela() {
  const celula = (l, campo = ate) => (l ? de(campo(l), doDepois.has(chave(l)) ? campo(doDepois.get(chave(l))) : null) : '');
  diz(linhaMd(['Nº', 'Tela ou fluxo', 'Abrir a frio (ms)', 'Abrir a quente (ms)',
    'Trocar de mês (ms)', 'Pior ação: 1ª reação (ms)', 'Pior ação: pronto (ms)',
    'Requisições no pior passo', 'Rolagem (fps)', 'Quadros > 100 ms']));
  diz(linhaMd(['--:', '---', '--:', '--:', '--:', '--:', '--:', '--:', '--:', '--:']));
  for (const i of inventario) {
    const meus = doDiaADia.filter((l) => l.id === i.id);
    if (!meus.length) { diz(linhaMd([i.id, i.nome, ...Array(8).fill('não medida')])); continue; }
    const frio = meus.find((l) => ABRE.test(l.etapa) && l.etapa !== 'abrir de novo');
    const quente = meus.find((l) => l.etapa === 'abrir a quente' || l.etapa === 'abrir de novo');
    const mes = meus.find((l) => MES.test(l.etapa));
    const rola = meus.find((l) => /rolagem/.test(l.etapa) && l.fps !== null);
    const acoes = meus.filter((l) => ![frio, quente, mes, rola].includes(l)
      && !/^(voltar|fechar)/.test(l.etapa) && ate(l) !== null);
    const acao = acoes.sort((a, b) => ate(b) - ate(a))[0];
    const soma = (ls) => ls.reduce((s, l) => s + (l?.quadros_100 ?? 0), 0);
    const pior = [...meus].filter((l) => l.requisicoes !== null && !voltaAoInicio(l))
      .sort((a, b) => b.requisicoes - a.requisicoes)[0];
    diz(linhaMd([i.id, i.nome, celula(frio), celula(quente), celula(mes),
      celula(acao, (l) => l.resposta_ms), acao ? `${celula(acao)} (${acao.etapa})` : '',
      celula(pior, (l) => l.requisicoes), celula(rola, (l) => l.fps),
      de(soma(meus), soma(meus.map((l) => doDepois.get(chave(l)))))]));
  }
}

function rede() {
  diz(linhaMd(['Tela ou fluxo', 'Passo', '1ª reação (ms)', 'Pronto (ms)', 'Requisições']));
  diz(linhaMd(['---', '---', '--:', '--:', '--:']));
  for (const l of antes.filter(redeRuim)) {
    const d = doDepois.get(chave(l));
    diz(linhaMd([`${l.id}. ${nome.get(l.id)}`, l.etapa, de(l.resposta_ms, d?.resposta_ms),
      de(ate(l), ate(d)), de(l.requisicoes, d?.requisicoes)]));
  }
}

function piores() {
  let n = 0;
  for (const a of antes) {
    const d = doDepois.get(chave(a));
    if (!d) { diz(`sem par: ${a.id} ${a.etapa}`); continue; }
    if (contaRebuilds(a)) continue;
    for (const c of ['resposta_ms', 'completo_ms', 'requisicoes', 'quadros_100']) {
      const folga = { resposta_ms: 40, completo_ms: 60, requisicoes: 0, quadros_100: 0 }[c];
      if (a[c] !== null && d[c] !== null && d[c] > a[c] + folga && d[c] > a[c] * 1.1) {
        n += 1;
        diz(`${a.id} ${a.etapa}: ${c} ${a[c]} → ${d[c]}`);
      }
    }
    if (/rolagem/.test(a.etapa) && a.fps !== null && d.fps !== null && d.fps < a.fps - 2) {
      n += 1;
      diz(`${a.id} ${a.etapa}: fps ${a.fps} → ${d.fps}`);
    }
  }
  diz(`${n} piora(s)`);
}

const [, , comando = 'tabela', n = '10'] = process.argv;
const comandos = { inventario: lista, ranking: () => ranking(Number(n)), tabela, rede, piores };
if (comando === 'documento') {
  // Cada tabela mora entre <!-- tabela: nome --> e <!-- fim -->.
  const doc = 'docs/PERFORMANCE.md';
  fs.writeFileSync(doc, fs.readFileSync(doc, 'utf8').replace(
    /(<!-- tabela: (\w+) -->)[\s\S]*?(<!-- fim -->)/g,
    (_, abre, qual, fecha) => `${abre}\n${colher(comandos[qual])}\n${fecha}`,
  ));
} else console.log(colher(comandos[comando]));
