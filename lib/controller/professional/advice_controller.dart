import 'package:get/get.dart';
import 'package:spendify/controller/le_do_banco.dart';
import 'package:spendify/data/repositories/advice_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/advice_models.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';
import 'package:uuid/uuid.dart';

/// Recomendações e reuniões de um cliente, do lado do profissional.
class AdviceController extends GetxController with LeDoBanco {
  final String clientId;
  AdviceController(this.clientId, {this.mes});

  /// O mês em revisão: é no relatório dele que a recomendação aparece.
  final DateTime? mes;

  final _repo = AdviceRepository();

  @override
  final carregando = false.obs;
  final recomendacoes = <Recommendation>[].obs;
  final reunioes = <Meeting>[].obs;

  @override
  void onInit() {
    super.onInit();
    carregar();
  }

  @override
  Future<Mostrar> ler() async {
    final (recomendacoes, reunioes) =
        await (_repo.recomendacoes(clientId), _repo.reunioes(clientId)).wait;
    return () {
      this.recomendacoes.assignAll(recomendacoes);
      this.reunioes.assignAll(reunioes);
    };
  }

  @override
  void aoFalhar(Object erro) =>
      CustomToast.errorToast('Erro', 'Não consegui carregar as recomendações.');

  Future<void> recomendar(String titulo, String corpo) async {
    if (titulo.trim().isEmpty) {
      CustomToast.errorToast(
          'Falta o título', 'Diga em uma linha o que você recomenda.');
      return;
    }
    final nova = Recommendation(
      id: const Uuid().v4(),
      professionalId: supabaseC.auth.currentUser!.id,
      clientId: clientId,
      title: titulo,
      body: _ouNada(corpo),
      status: AdviceStatus.pending,
      createdAt: DateTime.now(),
    );
    await mudar(
      recomendacoes,
      (atual) => [nova, ...atual],
      gravar: () => _repo.recomendar(nova, mes: mes),
      falhou: 'Não consegui enviar a recomendação.',
      deu: () => CustomToast.successToast(
          'Enviado', 'A recomendação foi para o cliente decidir.'),
    );
  }

  /// Retirar só vale enquanto ninguém decidiu — o banco recusa o resto.
  Future<void> retirar(Recommendation r) async {
    if (r.id == null) return;
    await mudar(
      recomendacoes,
      (atual) => [
        for (final x in atual)
          if (x.id != r.id) x,
      ],
      gravar: () => _repo.retirar(r.id!),
      falhou: 'Não consegui retirar a recomendação.',
    );
  }

  Future<void> concluir(Recommendation r) async {
    if (r.id == null) return;
    await mudar(
      recomendacoes,
      (atual) => [
        for (final x in atual)
          x.id == r.id ? x.copyWith(status: AdviceStatus.done) : x,
      ],
      gravar: () => _repo.decidir(id: r.id!, para: AdviceStatus.done),
      falhou: 'Não consegui concluir a recomendação.',
    );
  }

  Future<void> marcar(DateTime quando, String obs, String link) async {
    final nova = Meeting(
      id: const Uuid().v4(),
      professionalId: supabaseC.auth.currentUser!.id,
      clientId: clientId,
      scheduledAt: quando,
      notes: _ouNada(obs),
      externalLink: _ouNada(link),
      status: 'scheduled',
    );
    await mudar(
      reunioes,
      (atual) => [...atual, nova]
        ..sort((a, b) => b.scheduledAt.compareTo(a.scheduledAt)),
      gravar: () => _repo.marcar(nova),
      falhou: 'Não consegui marcar a reunião.',
      deu: () => CustomToast.successToast(
          'Marcado', 'A reunião aparece para o cliente.'),
    );
  }

  Future<void> desmarcar(Meeting m) async {
    if (m.id == null) return;
    await mudar(
      reunioes,
      (atual) => [
        for (final x in atual)
          if (x.id != m.id) x,
      ],
      gravar: () => _repo.desmarcar(m.id!),
      falhou: 'Não consegui desmarcar a reunião.',
    );
  }

  Future<void> concluirReuniao(Meeting m) async {
    if (m.id == null) return;
    await mudar(
      reunioes,
      (atual) => [
        for (final x in atual) x.id == m.id ? x.copyWith(status: 'done') : x,
      ],
      gravar: () => _repo.mudarEstado(m.id!, 'done'),
      falhou: 'Não consegui concluir a reunião.',
    );
  }

  static String? _ouNada(String texto) =>
      texto.trim().isEmpty ? null : texto.trim();
}

/// O mesmo conteúdo visto pelo cliente, onde ele é quem decide.
class MyAdviceController extends GetxController with LeDoBanco {
  final _repo = AdviceRepository();

  @override
  final carregando = false.obs;
  final recomendacoes = <Recommendation>[].obs;
  final reunioes = <Meeting>[].obs;

  /// Quantas esperam a decisão dele — vira o número no Perfil.
  int get aDecidir =>
      recomendacoes.where((r) => r.status.esperaDecisao).length;

  /// A próxima que ainda vai acontecer.
  Meeting? get proxima {
    final futuras = reunioes
        .where((m) => m.status == 'scheduled' && !m.jaPassou)
        .toList()
      ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    return futuras.isEmpty ? null : futuras.first;
  }

  @override
  void onInit() {
    super.onInit();
    carregar();
  }

  @override
  Future<void> carregar() async {
    if (supabaseC.auth.currentUser != null) await super.carregar();
  }

  @override
  Future<Mostrar> ler() async {
    final (recomendacoes, reunioes) =
        await (_repo.minhasRecomendacoes(), _repo.minhasReunioes()).wait;
    return () {
      this.recomendacoes.assignAll(recomendacoes);
      this.reunioes.assignAll(reunioes);
    };
  }

  @override
  void limpar() {
    super.limpar();
    recomendacoes.clear();
    reunioes.clear();
  }

  Future<void> decidir(Recommendation r, AdviceStatus para,
      [String? nota]) async {
    if (r.id == null) return;
    final escrita = nota?.trim() ?? '';
    await mudar(
      recomendacoes,
      (atual) => [
        for (final x in atual)
          x.id == r.id
              ? x.copyWith(
                  status: para, clientNote: escrita.isEmpty ? null : escrita)
              : x,
      ],
      gravar: () => _repo.decidir(id: r.id!, para: para, nota: nota),
      falhou: 'Não consegui registrar sua resposta.',
      deu: () => CustomToast.successToast(
        para == AdviceStatus.accepted ? 'Combinado' : 'Anotado',
        para == AdviceStatus.accepted
            ? 'Seu profissional vê que você topou.'
            : 'Dispensar é resposta: ele vê o motivo e segue daí.',
      ),
    );
  }

  Future<void> anotar(Meeting m, String texto) async {
    if (m.id == null || texto.trim().isEmpty) return;
    await mudar(
      reunioes,
      (atual) => [
        for (final x in atual)
          x.id == m.id ? x.copyWith(clientNotes: texto.trim()) : x,
      ],
      gravar: () => _repo.anotarNaReuniao(m.id!, texto),
      falhou: 'Não consegui salvar a anotação.',
    );
  }
}

/// Uma instância só, para o contador do Perfil não ficar preso a outra.
MyAdviceController myAdviceController() =>
    Get.isRegistered<MyAdviceController>()
        ? Get.find<MyAdviceController>()
        : Get.put(MyAdviceController());
