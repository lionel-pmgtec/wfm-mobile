// Scaricare un allegato: i byte arrivano dal tablet (non ancora inviato) o dal
// backend (già inviato), e il file salvato ha sempre un'estensione.

import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wfm_mobile/core/services/allegato_file_service.dart';
import 'package:wfm_mobile/domain/entities/entities.dart';

/// Risponde ai GET con byte fissi e ricorda l'indirizzo chiesto.
class _Finto implements HttpClientAdapter {
  final List<int> corpo;
  final int stato;
  String? chiesto;
  _Finto(this.corpo, {this.stato = 200});

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? __) async {
    chiesto = o.uri.toString();
    return ResponseBody.fromBytes(corpo, stato);
  }

  @override
  void close({bool force = false}) {}
}

Attachment _allegato(String percorso,
        {String nome = 'Avvenuto_lavoro_1.pdf',
        String mime = 'application/pdf'}) =>
    Attachment(
      id: '1',
      workOrderCode: 'O1',
      type: AttachmentType.documento,
      filePath: percorso,
      fileName: nome,
      mimeType: mime,
      capturedAt: DateTime(2026, 10, 8),
      author: '',
    );

void main() {
  test('non ancora inviato: i byte si leggono dal file sul tablet', () async {
    final dir = await Directory.systemTemp.createTemp('allegato_test');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}${Platform.pathSeparator}doc.pdf');
    await file.writeAsBytes([37, 80, 68, 70]); // %PDF

    final bytes = await AllegatoFileService.leggi(_allegato(file.path));
    expect(bytes, [37, 80, 68, 70]);
  });

  test('già inviato: i byte si scaricano dal backend', () async {
    final finto = _Finto([1, 2, 3]);
    final dio = Dio()..httpClientAdapter = finto;
    const url = 'http://server:4000/api/v1/work-orders/O1/attachments/9/file';

    final bytes = await AllegatoFileService.leggi(_allegato(url), dio: dio);
    expect(bytes, [1, 2, 3]);
    expect(finto.chiesto, url);
  });

  test('file sparito dal tablet: errore, non un file vuoto', () {
    expect(AllegatoFileService.leggi(_allegato('/non/esiste.pdf')),
        throwsA(isA<FileSystemException>()));
  });

  test('il backend non ha più il file (404): errore', () {
    final dio = Dio()..httpClientAdapter = _Finto(const [], stato: 404);
    expect(
        AllegatoFileService.leggi(_allegato('http://server/x/file'), dio: dio),
        throwsA(isA<DioException>()));
  });

  test('il nome salvato ha sempre l\'estensione', () {
    expect(AllegatoFileService.nomeFile(_allegato('x')),
        'Avvenuto_lavoro_1.pdf');
    expect(AllegatoFileService.nomeFile(_allegato('x', nome: 'documento')),
        'documento.pdf');
    expect(
        AllegatoFileService.nomeFile(
            _allegato('x', nome: 'firma', mime: 'image/png')),
        'firma.png');
    expect(AllegatoFileService.nomeFile(_allegato('x', nome: '  ')),
        'allegato.pdf');
  });
}
