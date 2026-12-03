// «Documento di avvenuto lavoro»: il PDF si genera con i dati dell'ordine, con
// o senza firma, e il nome file è sicuro.

import 'package:flutter_test/flutter_test.dart';
import 'package:wfm_mobile/core/services/documento_lavoro_pdf_service.dart';
import 'package:wfm_mobile/domain/entities/entities.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  DatiDocumentoLavoro dati() => DatiDocumentoLavoro(
        numeroOrdine: '000060000703',
        tipoOrdine: 'ZA02 — Attività Ordinarie Potabile',
        nome: 'Mario',
        cognome: 'Rossi',
        via: 'Via Roma 1',
        data: DateTime(2026, 10, 7),
      );

  test('genera un PDF valido anche senza firma', () async {
    final bytes = await DocumentoLavoroPdfService.instance.genera(dati());
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    expect(bytes.length, greaterThan(500));
  });

  test('nome file: solo caratteri sicuri', () {
    expect(DocumentoLavoroPdfService.nomeFile('TMP-ODL/1 2'),
        'Avvenuto_lavoro_TMP-ODL_1_2.pdf');
  });

  test('i dati compilati si ritrovano riaprendo il documento', () {
    const d = DocumentoAvvenutoLavoro(
        nome: 'Mario',
        cognome: 'Rossi',
        via: 'Via Roma 1',
        firmaPngBase64: 'AAEC');
    final ext = OdlExtension.empty('O1').copyWith(documentoLavoro: d);

    // Salvato e riletto (è il giro che fa il tablet fra due aperture).
    final riletto = OdlExtension.fromJson(ext.toJson());
    expect(riletto.documentoLavoro?.nome, 'Mario');
    expect(riletto.documentoLavoro?.cognome, 'Rossi');
    expect(riletto.documentoLavoro?.via, 'Via Roma 1');
    expect(riletto.documentoLavoro?.firmaPngBase64, 'AAEC');
  });

  test('senza documento compilato il campo resta vuoto', () {
    final vuoto = OdlExtension.fromJson(OdlExtension.empty('O2').toJson());
    expect(vuoto.documentoLavoro, isNull);
  });
}
