# Importação de planilha (CSV)

## 1. Levantamento: como era (25/12/2026, antes da mudança)

| Parte | Onde | O que fazia |
| --- | --- | --- |
| Tela | `lib/view/finance/csv_import_screen.dart` | Convite, arquivo, três seletores de coluna sempre abertos, resumo, 40 primeiras linhas |
| Leitura | `lib/services/csv_import_service.dart` | Separador pela primeira linha; cabeçalho sempre na linha 1; Data, Valor e Descrição |
| Fluxo | `lib/controller/finance/csv_import_controller.dart` | Lê na thread da tela, grava tudo como pendente |
| Cartão | `lib/model/finance/card_import.dart` | Sinal da fatura, cartão pelo final, pagamento de fatura fora |
| Revisão | `lib/view/finance/pending_screen.dart` | "A confirmar", uma lista só, sem seleção |
| Banco | `0001`, `0012` | `sms_imported_hashes` (marcas) e `csv_imports` (nome do arquivo e contagem) |

### O que já existia e foi mantido

- Valor brasileiro e americano, parênteses e sinal; `1.500` é mil e quinhentos.
- Data com dia primeiro; data que não existe é recusada, não desliza.
- UTF-8 com volta para Latin-1.
- Compra recusada ou não concluída não vira despesa.
- Fatura do cartão: compra, estorno e pagamento separados.
- Limite mensal de importações do plano.
- Tudo entra como pendente.

### O que faltava ou estava errado

1. **Três gravações soltas.** Lançamentos, marcas e registro eram três pedidos. Se
   a rede caísse no meio, sobrava parte.
2. **Marcas cortadas em 1.000.** A leitura das marcas não era paginada: depois de
   uma planilha grande, linhas antigas voltavam como novas. O mesmo corte escondia
   pendentes além da milésima.
3. **Pagamento de fatura no extrato da conta virava despesa**, contra a regra 2 do
   dinheiro. No extrato do cartão já ficava de fora.
4. **Resgate e aplicação viravam receita e despesa**, inflando o mês.
5. Extrato com titular, agência ou período acima do cabeçalho não era lido.
6. Débito e crédito em colunas separadas não eram aceitos.
7. Duplicidade sem conta e sem identificador: o mesmo valor em duas contas contava
   como repetido.
8. Mês fechado só aparecia como erro depois de tocar em importar.
9. Confirmar milhares de uma vez punha todos os ids no endereço do pedido.
10. Sem lote, desfazer, histórico, modelos, cancelar, seleção de linhas nem sugestão
    de categoria.

Não há dependência de Excel no projeto: `.xlsx` ficou de fora, com um aviso que diz
como salvar em CSV.

## 2. Como ficou

- **Leitura** (`lib/model/csv/`, função pura, fora da thread da tela por
  `lib/services/leitor_de_planilha.dart`): codificação, separador, cabeçalho em
  qualquer linha, datas, números e sinal. Ordem: modelo da pessoa, modelo pronto do
  banco, leitura automática.
- **Prévia**: modelo, conta sugerida, período, totais, avisos e linhas. "Ajustar
  leitura" fica recolhido e só abre sozinho quando falta a data ou o valor.
- **Gravação** (`0045`): `importar_planilha` grava lançamentos, marcas e lote numa
  transação. Acima de 500 linhas o pedido é montado fora da thread da tela. O id do lote nasce no aparelho: repetir não duplica.
- **Desfazer** (`desfazer_importacao`) e histórico, sem o conteúdo do arquivo.
- **Revisão**: "A confirmar" filtra por importação, seleciona várias, muda a
  categoria em massa, descarta e efetiva pelo ícone.
- **Modelos**: `csv_models`, no aparelho e na conta; assistente em 3 passos; `.json`
  sem conta nem dado financeiro.

## 3. Decisões

- Transferência do extrato entra com **uma perna**: sabe-se de onde saiu, não para
  onde foi. A pessoa pode trocar o tipo de cada linha.
- Linha de mês enviado ou aprovado aparece, mas não entra.
- "Efetivada" é escolha da pessoa em "Ajustar leitura". Data futura e linha sem conta
  continuam pendentes.
- Importação desfeita não conta no limite do plano.
- A auditoria registra a origem do modelo (`usuario`, `pronto`, `generico`), nunca o
  banco.

## 4. Limitações

- **A 0045 precisa estar no banco antes do app novo.** Sem ela, importar avisa que
  não está liberado e nada é gravado; os modelos ficam só no aparelho.
- Até 10 mil lançamentos por importação: o servidor corta o pedido em 8 s. No
  Postgres local, 5 mil levaram de 1,4 a 2,2 s e 20 mil, 6,3 s.
- Os modelos prontos foram escritos sem arquivos reais dos bancos: confira cada um.
- Só detecta repetição entre planilhas, não contra lançamento digitado à mão.
- Pagamento de fatura já feito em "Pagar fatura" precisa ser desmarcado na prévia.
- O estorno positivo de uma compra estornada ainda entra como receita.
- Sem `.xlsx`. Os modelos ficam no aparelho depois de sair da conta.

## 5. Medição com 5.000 linhas

### No aparelho: SM-G990E, Android 16, modo profile (25/12/2026)

Três rodadas de cada versão, com arquivo fictício e o mesmo roteiro
(`integration_test/importar_planilha_test.dart`). "Antes" é o commit `a06ed24`.
"Tela parada" é o maior tempo seguido em que a thread da tela não respondeu.

| | Antes (rodadas 1, 2, 3) | Depois (rodadas 1, 2, 3) |
| --- | --- | --- |
| Do toque até a prévia | 156, 287, 281 ms | 560, 837, 968 ms |
| Tela parada na prévia | 96, 183, 174 ms | 55, 30, 39 ms |
| Quadros acima de 16,7 ms ao rolar | 0, 0, 0 | 2, 1, 0 |
| Gravação | 355 ms (só a 1ª vale) | 313, 909, 311 ms |
| Tela parada na gravação | 121, 132, 128 ms | 159, 438, 132 ms |

- **A prévia ficou mais lenta e trava menos.** A leitura faz mais (codificação,
  banco, tipo, categoria, repetidas), mas fora da thread da tela.
- **A gravação travava a tela** de 0,13 a 0,44 s: o pedido era montado na thread
  dela. Foi corrigido em seguida (tabela abaixo).
- O banco é o de mentira dos testes, noutro isolate: rede e Postgres ficam de fora.
  Nas rodadas 2 e 3 de antes ele levou 4,2 e 8,5 s procurando ids repetidos, um
  custo dele e não do app; por isso não entram na comparação.

#### A gravação, depois de montar o pedido noutra isolate

Mesmo aparelho e mesmo dia. O roteiro deixou de decodificar o pedido na thread da
tela, um custo dele e não do app; por isso o jeito antigo foi medido de novo.

| | Pedido na thread da tela (3 rodadas) | Pedido noutra isolate (5 rodadas) |
| --- | --- | --- |
| Tela parada na gravação | 126, 159, 229 ms | 37, 78, 59, 64, 73 ms |
| Gravação | 262, 348, 321 ms | 342, 389, 398, 411, 406 ms |

- A tela para menos da metade do tempo; o total sobe cerca de 0,1 s, que é a viagem
  até a outra isolate.
- O que resta é preparar as 5.000 linhas e copiá-las para lá.
- Até 500 linhas o pedido continua montado na hora.
- Nessas 5 rodadas a prévia levou de 0,8 a 1,0 s, menos na primeira: 2,0 s, com a
  tela parada 175 ms.

### Fora do aparelho

Postgres local: gravar 1.356 ms, desfazer 136 ms.

### Falta

**SM-A115M: não medido**, não estava conectado. O SM-G990E é bem mais rápido, e os
números dele não valem para o outro. Para medir:

```bash
flutter run --profile -d <aparelho> \
  -t integration_test/importar_planilha_test.dart --android-project-arg=perf=true
```

Instala ao lado do app (`.perf`), sem tocar nos dados dele. As linhas `MEDIDA` saem
no terminal.

## 6. Como testar

```bash
flutter test test/csv_deteccao_test.dart test/importar_csv_repetida_test.dart \
  test/modelos_csv_test.dart test/importar_planilha_tela_test.dart
```

SQL: `supabase/tests/0022_lotes_de_importacao_e_modelos.sql`, só num Postgres local.
