// «Documento di avvenuto lavoro»: l'operatore controlla i dati (presi
// dall'ordine), fa firmare il cliente, guarda l'anteprima (o stampa) e lo
// allega. Il PDF parte con l'esito come allegato DOCUMENTO.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';

import '../../../core/services/documento_lavoro_pdf_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../domain/entities/entities.dart';
import '../../providers/attachments_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/odl_extension_provider.dart';
import '../../providers/work_orders_provider.dart';
import '../../widgets/signature_pad.dart';

/// Prefisso del nome file: serve a riconoscere il documento già allegato.
const kPrefissoDocumentoLavoro = 'Avvenuto_lavoro_';

class DocumentoLavoroScreen extends ConsumerStatefulWidget {
  final String code;
  const DocumentoLavoroScreen({super.key, required this.code});

  @override
  ConsumerState<DocumentoLavoroScreen> createState() =>
      _DocumentoLavoroScreenState();
}

class _DocumentoLavoroScreenState extends ConsumerState<DocumentoLavoroScreen> {
  final _nome = TextEditingController();
  final _cognome = TextEditingController();
  final _via = TextEditingController();
  final _firma = SignaturePadController();
  bool _init = false;
  bool _busy = false;

  /// Firma già acquisita e salvata: si rivede com'è, e si rifà solo se serve.
  /// Il riquadro di firma disegna tratti, non immagini: non si può ricaricarla
  /// dentro il pad.
  Uint8List? _firmaSalvata;

  @override
  void dispose() {
    _nome.dispose();
    _cognome.dispose();
    _via.dispose();
    _firma.dispose();
    super.dispose();
  }

  /// Riaprendo il documento si ritrova quello che era stato scritto; solo al
  /// primo giro i campi vengono dall'ordine.
  void _precompila(WorkOrder o) {
    if (_init) return;
    _init = true;
    final salvato = ref.read(odlExtensionProvider(widget.code)).documentoLavoro;
    if (salvato != null) {
      _nome.text = salvato.nome;
      _cognome.text = salvato.cognome;
      _via.text = salvato.via;
      final png = salvato.firmaPngBase64;
      if (png != null && png.isNotEmpty) {
        try {
          _firmaSalvata = base64Decode(png);
        } catch (_) {/* firma illeggibile: si rifà */}
      }
      return;
    }
    _nome.text = o.customer.nome ?? '';
    _cognome.text = o.customer.cognome ?? '';
    final a = o.address;
    final via = [a.street, a.streetNumber].where((e) => e.isNotEmpty).join(' ');
    _via.text = via.isNotEmpty ? via : a.full;
  }

  /// La firma da stampare: quella appena tracciata, altrimenti quella salvata.
  Future<Uint8List?> _firmaCorrente() async =>
      await _firma.exportPng() ?? _firmaSalvata;

  String _tipo(WorkOrder o) => o.woTypeDescription.isEmpty
      ? o.woType
      : '${o.woType} - ${o.woTypeDescription}';

  Future<Uint8List> _genera(WorkOrder o) async {
    final png = await _firmaCorrente();
    return DocumentoLavoroPdfService.instance.genera(DatiDocumentoLavoro(
      numeroOrdine: o.externalCode,
      tipoOrdine: _tipo(o),
      nome: _nome.text.trim(),
      cognome: _cognome.text.trim(),
      via: _via.text.trim(),
      data: DateTime.now(),
      firmaPng: png,
      tecnico: ref.read(authControllerProvider.notifier).user?.fullName,
    ));
  }

  Future<void> _anteprima(WorkOrder o) async {
    setState(() => _busy = true);
    try {
      final bytes = await _genera(o);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Anteprima documento')),
          body: PdfPreview(
            build: (_) async => bytes,
            canChangeOrientation: false,
            canChangePageFormat: false,
            allowSharing: true,
            allowPrinting: true,
            pdfFileName: DocumentoLavoroPdfService.nomeFile(o.externalCode),
          ),
        ),
      ));
    } catch (e) {
      if (mounted) showSapToast(context, 'Errore generazione PDF', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _allega(WorkOrder o) async {
    final firma = await _firmaCorrente();
    if (firma == null) {
      if (mounted) {
        showSapToast(context, 'Serve la firma del cliente', isError: true);
      }
      return;
    }
    setState(() => _busy = true);
    try {
      final bytes = await _genera(o);
      // Si salva prima dell'allegato: riaprendo si ritrova tutto com'era.
      await ref
          .read(odlExtensionProvider(widget.code).notifier)
          .setDocumentoLavoro(DocumentoAvvenutoLavoro(
            nome: _nome.text.trim(),
            cognome: _cognome.text.trim(),
            via: _via.text.trim(),
            firmaPngBase64: base64Encode(firma),
          ));
      final file =
          await DocumentoLavoroPdfService.instance.salva(bytes, o.externalCode);
      final azioni = ref.read(attachmentActionsProvider);
      // Un solo documento per ordine: se c'è già, lo si sostituisce.
      final esistenti = await ref.read(attachmentsProvider(widget.code).future);
      for (final a in esistenti) {
        if (a.type == AttachmentType.documento &&
            a.fileName.startsWith(kPrefissoDocumentoLavoro)) {
          await azioni.remove(widget.code, a.id);
        }
      }
      await azioni.add(Attachment(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        workOrderCode: widget.code,
        type: AttachmentType.documento,
        filePath: file.path,
        fileName: DocumentoLavoroPdfService.nomeFile(o.externalCode),
        mimeType: 'application/pdf',
        sizeBytes: bytes.length,
        capturedAt: DateTime.now(),
        author: '',
      ));
      if (!mounted) return;
      showSapToast(context, 'Documento allegato: partirà con l\'esito');
      Navigator.of(context).pop(true);
    } catch (e) {
      debugPrint('[avvenuto lavoro] $e');
      if (mounted) {
        setState(() => _busy = false);
        showSapToast(context, 'Errore salvataggio documento', isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(workOrderDetailProvider(widget.code));
    final o = async.valueOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text('Documento di avvenuto lavoro')),
      body: o == null
          ? const WfmLoading()
          : Builder(builder: (context) {
              _precompila(o);
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  FieldRow(label: 'N° ordine', value: o.externalCode),
                  FieldRow(label: 'Tipo di ordine', value: _tipo(o)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _nome,
                    decoration: const InputDecoration(labelText: 'Nome'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _cognome,
                    decoration: const InputDecoration(labelText: 'Cognome'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _via,
                    decoration: const InputDecoration(labelText: 'Via'),
                  ),
                  const SizedBox(height: 16),
                  if (_firmaSalvata != null && !_firma.hasSignature)
                    _FirmaSalvata(
                      png: _firmaSalvata!,
                      onRifai: () => setState(() => _firmaSalvata = null),
                    )
                  else
                    SignaturePad(
                        controller: _firma, label: 'Firma del cliente'),
                  const SizedBox(height: 20),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : () => _anteprima(o),
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        label: const Text('Anteprima / Stampa'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _busy ? null : () => _allega(o),
                        icon: const Icon(Icons.attach_file_rounded),
                        label: const Text('Allega all\'esito'),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  const Text(
                      "Il PDF si allega all'esito e parte con la convalida. "
                      "L'ordine, una volta chiuso, non resta sul tablet.",
                      style: TextStyle(
                          fontSize: 12, color: AppColors.textSecondary)),
                ],
              );
            }),
    );
  }
}


/// Firma già acquisita: si rivede, e si rifà solo se il cliente deve rifirmare.
class _FirmaSalvata extends StatelessWidget {
  final Uint8List png;
  final VoidCallback onRifai;
  const _FirmaSalvata({required this.png, required this.onRifai});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          const Icon(Icons.check_circle_rounded,
              size: 16, color: AppColors.accentGreen),
          const SizedBox(width: 6),
          const Text('Firma del cliente acquisita',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.accentGreen)),
          const Spacer(),
          TextButton.icon(
            onPressed: onRifai,
            icon: const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('Rifai la firma'),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 36),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: const TextStyle(fontSize: 12.5),
            ),
          ),
        ]),
        const SizedBox(height: 6),
        Container(
          height: 170,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.accentGreen, width: 1.5),
          ),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Image.memory(png, fit: BoxFit.contain),
          ),
        ),
      ],
    );
  }
}
