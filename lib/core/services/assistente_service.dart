// Client dell'assistente AI (Soluzione 1, "assistente guidato").
//
// L'app NON parla direttamente con un modello di AI e non contiene chiavi:
// chiama il "servizio assistente" del backend, che trascrive/interpreta il
// testo con il modello scelto (Groq in prova, server del cliente o cloud UE in
// produzione) e restituisce una bozza vincolata allo schema del modulo.
//
// ── Contratto con il backend ────────────────────────────────────────────────
// POST <apiBaseUrl>/assistente/esito        (Authorization: Bearer <token>)
// Richiesta:
//   { "workOrderCode": "4001234", "tipoOdl": "SOST",
//     "testo": "sostituito il contatore, un'ora di lavoro, ..." }
// Risposta 200:
//   { "esito": "SUCCESS" | "POSTPONED" | "FAILED" | null,
//     "causa": "<codice catalogo>" | null,
//     "soluzione": "<codice catalogo>" | null,
//     "lettura": 1234.5 | null,
//     "note": "testo pulito per i commenti",
//     "materiali": [ { "codice": "M123", "descrizione": "...",
//                      "quantita": 1, "um": "PZ" } ],
//     "oreLavoro": 1 | null,
//     "incerti": ["lettura", "materiali"] }      // chiavi di CampoBozza
//
// Anche se il backend valida già la risposta, l'app ricontrolla i codici
// (esito, causa, soluzione, materiali) sui cataloghi che ha: un codice che non
// esiste viene scartato e segnalato, mai proposto all'operatore.
//
// Modalità dimostrativa: con --dart-define=WFM_ASSISTENTE_DEMO=true la bozza
// è costruita in locale con poche regole fisse, senza backend né AI, solo per
// provare il flusso sul tablet.

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../domain/entities/bozza_esito.dart';
import '../../domain/entities/enums.dart';
import '../../domain/entities/esito.dart';
import '../../domain/entities/material.dart';

class AssistenteException implements Exception {
  final String message;
  const AssistenteException(this.message);
  @override
  String toString() => message;
}

/// Cerca un materiale in anagrafica per codice (esatto). Null = non esiste.
typedef CercaMateriale = Future<MaterialItem?> Function(String codice);

class AssistenteService {
  static const bool demo =
      bool.fromEnvironment('WFM_ASSISTENTE_DEMO', defaultValue: false);

  final Dio dio;
  AssistenteService(this.dio);

  /// Prepara la bozza dell'esito dal [testo] dettato. Non salva nulla.
  Future<BozzaEsito> preparaBozzaEsito({
    required String workOrderCode,
    String? tipoOdl,
    required String testo,
    required List<CodeLabel> cause,
    required List<CodeLabel> soluzioni,
    required CercaMateriale cercaMateriale,
  }) async {
    final pulito = testo.trim();
    if (pulito.isEmpty) {
      throw const AssistenteException('Detta o scrivi cosa hai fatto');
    }

    final Map<String, dynamic> json;
    if (demo) {
      json = _bozzaDemo(pulito);
    } else {
      try {
        final res = await dio.post<Map<String, dynamic>>(
          '/assistente/esito',
          data: {
            'workOrderCode': workOrderCode,
            if (tipoOdl != null && tipoOdl.isNotEmpty) 'tipoOdl': tipoOdl,
            'testo': pulito,
          },
          options: Options(receiveTimeout: const Duration(seconds: 40)),
        );
        json = res.data ?? const {};
      } on DioException catch (e) {
        final code = e.response?.statusCode;
        if (code == 404 || code == 501) {
          throw const AssistenteException(
              'Assistente non ancora attivo sul server');
        }
        if (e.type == DioExceptionType.connectionError ||
            e.type == DioExceptionType.connectionTimeout) {
          throw const AssistenteException(
              'Server non raggiungibile: compila il modulo a mano');
        }
        throw const AssistenteException(
            'L\'assistente non ha risposto: compila il modulo a mano');
      }
    }

    return valida(
      json,
      trascrizione: pulito,
      cause: cause,
      soluzioni: soluzioni,
      cercaMateriale: cercaMateriale,
    );
  }

  /// Controlli fatti dal CODICE (non dal modello): tipi, valori ammessi e
  /// codici in anagrafica. È la difesa principale contro i valori inventati.
  @visibleForTesting
  static Future<BozzaEsito> valida(
    Map<String, dynamic> j, {
    required String trascrizione,
    required List<CodeLabel> cause,
    required List<CodeLabel> soluzioni,
    required CercaMateriale cercaMateriale,
  }) async {
    final avvisi = <String>[];
    final incerti = <CampoBozza>{
      for (final k in (j['incerti'] as List? ?? const []))
        if (CampoBozza.daChiave(k?.toString()) case final c?) c,
    };

    EsitoResult? esito;
    final esitoRaw = j['esito']?.toString();
    if (esitoRaw != null && esitoRaw.isNotEmpty) {
      esito = EsitoResult.values
          .where((r) => r.sapCode == esitoRaw.toUpperCase())
          .firstOrNull;
      if (esito == null) avvisi.add('Esito "$esitoRaw" non valido, ignorato');
    }

    String? codiceAmmesso(String chiave, List<CodeLabel> catalogo, String nome) {
      final v = j[chiave]?.toString().trim();
      if (v == null || v.isEmpty) return null;
      if (catalogo.any((c) => c.code == v)) return v;
      avvisi.add('$nome "$v" non presente nel catalogo, ignorato');
      return null;
    }

    final causa = codiceAmmesso('causa', cause, 'Motivo');
    final soluzione = codiceAmmesso('soluzione', soluzioni, 'Soluzione');

    final lettura = _numero(j['lettura']);
    if (lettura != null && lettura < 0) {
      avvisi.add('Lettura negativa ignorata');
    }

    final materiali = <MaterialeBozza>[];
    for (final m in (j['materiali'] as List? ?? const [])) {
      if (m is! Map) continue;
      final codice = m['codice']?.toString().trim() ?? '';
      final qta = _numero(m['quantita']) ?? 1;
      if (codice.isEmpty || qta <= 0) continue;
      final item = await cercaMateriale(codice);
      if (item == null) {
        avvisi.add('Materiale "$codice" non trovato in anagrafica, scartato');
        continue;
      }
      materiali.add(MaterialeBozza(
        codice: item.materialCode,
        descrizione: item.description,
        quantita: qta,
        unita: item.unitOfMeasure,
        magazzino: item.defaultWarehouseCode,
        verificato: true,
      ));
    }

    final ore = _numero(j['oreLavoro']);

    return BozzaEsito(
      trascrizione: trascrizione,
      esito: esito,
      causa: causa,
      soluzione: soluzione,
      lettura: (lettura != null && lettura >= 0) ? lettura : null,
      note: j['note']?.toString().trim() ?? '',
      materiali: materiali,
      oreLavoro: (ore != null && ore > 0 && ore <= 24) ? ore : null,
      incerti: incerti,
      avvisi: avvisi,
    );
  }

  static num? _numero(Object? v) {
    if (v == null) return null;
    if (v is num) return v;
    return num.tryParse(v.toString().replaceAll(',', '.'));
  }

  /// Regole fisse per la modalità dimostrativa (nessuna AI).
  static Map<String, dynamic> _bozzaDemo(String t) {
    final s = t.toLowerCase();
    String? esito;
    if (RegExp(r'non (eseguit|fatt|possibil)|impossibil').hasMatch(s)) {
      esito = 'FAILED';
    } else if (RegExp(r'rinvi|sospes|ripass|cliente assente').hasMatch(s)) {
      esito = 'POSTPONED';
    } else if (RegExp(r'sostituit|eseguit|fatto|completat|install|riparat')
        .hasMatch(s)) {
      esito = 'SUCCESS';
    }
    num? ore;
    final mOre = RegExp(r"(\d+(?:[.,]\d+)?|un|una|mezz)\S*\s+or[ae]")
        .firstMatch(s);
    if (mOre != null) {
      final g = mOre.group(1)!;
      ore = g.startsWith('mezz')
          ? 0.5
          : (g == 'un' || g == 'una')
              ? 1
              : num.tryParse(g.replaceAll(',', '.'));
    }
    final mLettura =
        RegExp(r'lettura\D{0,12}(\d+(?:[.,]\d+)?)').firstMatch(s);
    return {
      'esito': esito,
      'lettura': mLettura?.group(1),
      'note': t,
      'oreLavoro': ore,
      'materiali': const [],
      'incerti': [
        if (esito == null) 'esito',
        if (mLettura != null) 'lettura',
      ],
    };
  }
}
