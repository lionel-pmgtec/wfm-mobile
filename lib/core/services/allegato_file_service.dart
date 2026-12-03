// Lettura e salvataggio di un allegato (foto, firma, documento).
//
// Un allegato sta in due posti: sul tablet finché non è partito (percorso di
// file), poi sul backend (indirizzo http, GET senza sessione come per le
// immagini). Per aprirlo o scaricarlo servono i byte, da dovunque arrivino.

import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';

import '../../domain/entities/entities.dart';

class AllegatoFileService {
  AllegatoFileService._();

  /// I byte dell'allegato. Lancia se il file non c'è più o il server non risponde.
  static Future<Uint8List> leggi(Attachment a, {Dio? dio}) async {
    final percorso = a.filePath;
    if (percorso.startsWith('http')) {
      final client = dio ??
          Dio(BaseOptions(
            connectTimeout: const Duration(seconds: 10),
            receiveTimeout: const Duration(seconds: 30),
          ));
      try {
        final r = await client.get<List<int>>(percorso,
            options: Options(responseType: ResponseType.bytes));
        return Uint8List.fromList(r.data ?? const []);
      } finally {
        if (dio == null) client.close();
      }
    }
    final file = File(percorso);
    if (percorso.isEmpty || !await file.exists()) {
      throw const FileSystemException('Allegato non più presente sul tablet');
    }
    return file.readAsBytes();
  }

  /// Nome con cui salvarlo: quello dell'allegato, con l'estensione giusta anche
  /// se manca (un PDF senza «.pdf» non si aprirebbe col tocco).
  static String nomeFile(Attachment a) {
    final nome = a.fileName.trim().isEmpty ? 'allegato' : a.fileName.trim();
    if (nome.contains('.')) return nome;
    final est = switch (a.mimeType) {
      'application/pdf' => 'pdf',
      'image/png' => 'png',
      'image/jpeg' => 'jpg',
      _ => '',
    };
    return est.isEmpty ? nome : '$nome.$est';
  }

  /// Fa scegliere all'operatore dove salvarlo (es. «Download») e lo scrive lì.
  /// Ritorna il percorso, oppure null se l'operatore ha annullato.
  static Future<String?> scarica(Attachment a, Uint8List bytes) =>
      FilePicker.platform.saveFile(
        dialogTitle: 'Salva allegato',
        fileName: nomeFile(a),
        bytes: bytes,
      );
}
