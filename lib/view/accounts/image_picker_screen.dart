// "Selecionar Imagem" — a instituição da conta.
//
// Devolve uma `EscolhaDeImagem` pelo Navigator: ou um banco do catálogo, ou o
// caminho de uma imagem própria. Quem recebe decide o que fazer com o nome —
// o formulário só preenche o campo Nome quando ele está vazio.
//
// Sem logo empacotado no projeto, cada instituição aparece com as iniciais
// sobre um disco de cor estável. Nenhuma imagem é baixada da internet.

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/view/accounts/accounts_tokens.dart';
import 'package:spendify/view/accounts/bank_catalog.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

/// O que a tela devolve.
class EscolhaDeImagem {
  /// Id do banco no catálogo, quando a escolha veio da lista.
  final String? bancoId;

  /// Caminho do arquivo, quando o usuário trouxe a imagem dele.
  final String? caminhoDoArquivo;

  /// Nome da instituição, para o formulário poder herdar.
  final String? nome;

  const EscolhaDeImagem({this.bancoId, this.caminhoDoArquivo, this.nome});
}

class ImagePickerScreen extends StatefulWidget {
  const ImagePickerScreen({super.key});

  @override
  State<ImagePickerScreen> createState() => _ImagePickerScreenState();
}

class _ImagePickerScreenState extends State<ImagePickerScreen> {
  final TextEditingController _busca = TextEditingController();
  bool _buscando = false;

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lista = BankCatalog.buscar(_buscando ? _busca.text : '');

    return Scaffold(
      backgroundColor: ContasTokens.fundo,
      appBar: AppBar(
        backgroundColor: ContasTokens.fundo,
        surfaceTintColor: ContasTokens.fundo,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Voltar',
          icon: const Icon(Icons.arrow_back, color: ContasTokens.texto),
          onPressed: () => Get.back<EscolhaDeImagem>(),
        ),
        titleSpacing: 0,
        title: _buscando
            ? TextField(
                controller: _busca,
                autofocus: true,
                style: ContasTokens.rotuloTexto(ContasTokens.texto),
                cursorColor: ContasTokens.azul,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  border: InputBorder.none,
                  hintText: 'Buscar instituição',
                  hintStyle: ContasTokens.rotuloTexto(ContasTokens.apagado),
                ),
              )
            : Text('Selecionar Imagem',
                style: ContasTokens.tituloBarra(ContasTokens.texto)),
        actions: [
          IconButton(
            tooltip: 'Usar uma imagem minha',
            icon: const Icon(Icons.add, color: ContasTokens.texto, size: 24),
            onPressed: _escolherArquivo,
          ),
          IconButton(
            tooltip: _buscando ? 'Fechar busca' : 'Buscar instituição',
            icon: Icon(_buscando ? Icons.close : Icons.search,
                color: ContasTokens.texto, size: 22),
            onPressed: () => setState(() {
              _buscando = !_buscando;
              if (!_buscando) _busca.clear();
            }),
          ),
        ],
      ),
      body: lista.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  'Nenhuma instituição com esse nome. Você pode trazer uma '
                  'imagem sua pelo "+" ali em cima.',
                  textAlign: TextAlign.center,
                  style: ContasTokens.rotuloTexto(ContasTokens.rotulo),
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 24),
              itemCount: lista.length,
              separatorBuilder: (_, __) => const Divider(
                  height: 1, indent: 88, color: ContasTokens.linhaFina),
              itemBuilder: (_, i) {
                final banco = lista[i];
                // Linha à mão, não ListTile: o ListTile aperta a altura do
                // `leading` até a da própria linha, e o disco de 64 saía
                // ovalado.
                return InkWell(
                  onTap: () => Get.back<EscolhaDeImagem>(
                    result: EscolhaDeImagem(
                      bancoId: banco.id,
                      nome: banco.nome,
                    ),
                  ),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    child: Row(
                      children: [
                        ClipOval(child: _LogoDoBanco(banco: banco)),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Text(
                            banco.nome,
                            style: ContasTokens.rotuloTexto(ContasTokens.texto),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Future<void> _escolherArquivo() async {
    try {
      final arquivo = await FilePicker.pickFile(
        dialogTitle: 'Escolha a imagem da conta',
        type: FileType.image,
      );
      final caminho = arquivo?.path;
      if (caminho == null) return;
      Get.back<EscolhaDeImagem>(
        result: EscolhaDeImagem(caminhoDoArquivo: caminho),
      );
    } catch (e) {
      CustomToast.errorToast(
        'Não deu',
        'Não foi possível abrir a imagem escolhida.',
      );
    }
  }
}

/// O retrato da instituição na lista: o logo sobre disco branco, ou as
/// iniciais sobre disco colorido para quem ainda não tem logo no catálogo.
class _LogoDoBanco extends StatelessWidget {
  final BankBrand banco;
  const _LogoDoBanco({required this.banco});

  @override
  Widget build(BuildContext context) {
    if (banco.temLogo) {
      return LogoDaInstituicao(
        banco: banco,
        tamanho: ContasTokens.avatarLista,
      );
    }

    final sobre =
        ThemeData.estimateBrightnessForColor(banco.cor) == Brightness.dark
            ? Colors.white
            : const Color(0xFF101010);

    return SizedBox.square(
      dimension: ContasTokens.avatarLista,
      child: ClipOval(
        child: Container(
          color: banco.cor,
          alignment: Alignment.center,
          child: Text(
            banco.iniciais,
            style: ContasTokens.iniciais(sobre, 22),
          ),
        ),
      ),
    );
  }
}
