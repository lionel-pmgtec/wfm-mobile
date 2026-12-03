// PDF «Documento di avvenuto lavoro»: n° ordine, tipo ordine, nome, cognome,
// via e firma del cliente. Si genera alla chiusura dell'OdL, prima di
// convalidare l'esito, e parte come allegato (tipo DOCUMENTO).

import 'dart:io' show Directory, File, Platform;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class DatiDocumentoLavoro {
  final String numeroOrdine;
  final String tipoOrdine;
  final String nome;
  final String cognome;
  final String via;
  final DateTime data;
  final Uint8List? firmaPng;
  final String? tecnico;

  const DatiDocumentoLavoro({
    required this.numeroOrdine,
    required this.tipoOrdine,
    required this.nome,
    required this.cognome,
    required this.via,
    required this.data,
    this.firmaPng,
    this.tecnico,
  });
}

class DocumentoLavoroPdfService {
  DocumentoLavoroPdfService._();
  static final instance = DocumentoLavoroPdfService._();

  static const _primary = PdfColor.fromInt(0xFF1F4788);
  static const _text = PdfColor.fromInt(0xFF1A2540);
  static const _muted = PdfColor.fromInt(0xFF5A6A85);
  static const _border = PdfColor.fromInt(0xFF6B7686);
  static const _headerBg = PdfColor.fromInt(0xFFEDF1F6);

  pw.MemoryImage? _logo;

  Future<pw.MemoryImage?> _caricaLogo() async {
    if (_logo != null) return _logo;
    try {
      final data = await rootBundle.load('assets/images/logo_w4u.png');
      _logo = pw.MemoryImage(data.buffer.asUint8List());
    } catch (_) {
      _logo = null;
    }
    return _logo;
  }

  static String nomeFile(String numeroOrdine) =>
      'Avvenuto_lavoro_${numeroOrdine.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}.pdf';

  Future<Uint8List> genera(DatiDocumentoLavoro d) async {
    final logo = await _caricaLogo();
    final doc = pw.Document(
      title: 'Documento di avvenuto lavoro ${d.numeroOrdine}',
      author: d.tecnico ?? 'W4U',
    );
    final firma = d.firmaPng == null ? null : pw.MemoryImage(d.firmaPng!);

    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            mainAxisAlignment: pw.MainAxisAlignment.end,
            children: [
              if (logo != null) pw.SizedBox(height: 44, child: pw.Image(logo)),
            ],
          ),
          pw.SizedBox(height: 22),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 8),
            color: _headerBg,
            alignment: pw.Alignment.center,
            child: pw.Text('DOCUMENTO DI AVVENUTO LAVORO',
                style: pw.TextStyle(
                    fontSize: 15,
                    fontWeight: pw.FontWeight.bold,
                    color: _primary)),
          ),
          pw.SizedBox(height: 14),
          pw.Table(
            border: pw.TableBorder.all(color: _border, width: 0.6),
            columnWidths: const {
              0: pw.FlexColumnWidth(1),
              1: pw.FlexColumnWidth(2),
            },
            children: [
              _riga('N° ordine', d.numeroOrdine),
              _riga('Tipo di ordine', d.tipoOrdine),
              _riga('Nome', d.nome),
              _riga('Cognome', d.cognome),
              _riga('Via', d.via),
              _riga('Data', _data(d.data)),
            ],
          ),
          pw.SizedBox(height: 18),
          pw.Text(
              "Si attesta che l'intervento relativo all'ordine sopra indicato "
              'è stato eseguito.',
              style: const pw.TextStyle(fontSize: 10.5, color: _text)),
          pw.SizedBox(height: 22),
          pw.Text('Firma del cliente',
              style: pw.TextStyle(
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold,
                  color: _muted)),
          pw.SizedBox(height: 4),
          pw.Container(
            height: 110,
            decoration: pw.BoxDecoration(
                border: pw.Border.all(color: _border, width: 0.6)),
            alignment: pw.Alignment.center,
            child: firma == null
                ? pw.Text('-', style: const pw.TextStyle(color: _muted))
                : pw.Padding(
                    padding: const pw.EdgeInsets.all(6),
                    child: pw.Image(firma, fit: pw.BoxFit.contain)),
          ),
          if ((d.tecnico ?? '').isNotEmpty) ...[
            pw.SizedBox(height: 10),
            pw.Text('Tecnico: ${d.tecnico}',
                style: const pw.TextStyle(fontSize: 9, color: _muted)),
          ],
        ],
      ),
    ));
    return doc.save();
  }

  pw.TableRow _riga(String etichetta, String valore) => pw.TableRow(children: [
        pw.Container(
          color: _headerBg,
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          child: pw.Text(etichetta,
              style: pw.TextStyle(
                  fontSize: 9.5,
                  fontWeight: pw.FontWeight.bold,
                  color: _muted)),
        ),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          child: pw.Text(valore.trim().isEmpty ? '-' : valore,
              style: const pw.TextStyle(fontSize: 11, color: _text)),
        ),
      ]);

  static String _data(DateTime t) =>
      '${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')}/${t.year}';

  /// Salva il PDF nella cartella documenti dell'app (resta finché non parte).
  Future<File> salva(Uint8List bytes, String numeroOrdine) async {
    final dir = await getApplicationDocumentsDirectory();
    final cartella =
        Directory('${dir.path}${Platform.pathSeparator}avvenuto_lavoro');
    if (!await cartella.exists()) await cartella.create(recursive: true);
    final file = File(
        '${cartella.path}${Platform.pathSeparator}${DateTime.now().millisecondsSinceEpoch}_${nomeFile(numeroOrdine)}');
    return file.writeAsBytes(bytes, flush: true);
  }
}
