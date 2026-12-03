// Bozza dell'esito preparata dall'assistente AI a partire dal dettato
// dell'operatore (Soluzione 1, "assistente guidato").
//
// È SOLO una proposta: non viene mai salvata né inviata da sola. L'operatore
// la rivede nella schermata di revisione, toglie ciò che non va e la applica
// al modulo esito, dove valgono le stesse validazioni e lo stesso pulsante
// "Convalida e invia" di sempre.

import 'enums.dart';

/// Campi della bozza: servono a segnare quelli incerti o mancanti.
enum CampoBozza {
  esito,
  causa,
  soluzione,
  lettura,
  note,
  materiali,
  ore;

  String get label => switch (this) {
        CampoBozza.esito => 'Esito',
        CampoBozza.causa => 'Motivo intervento',
        CampoBozza.soluzione => 'Soluzione fornita',
        CampoBozza.lettura => 'Lettura contatore',
        CampoBozza.note => 'Commenti',
        CampoBozza.materiali => 'Materiali',
        CampoBozza.ore => 'Ore di lavoro',
      };

  static CampoBozza? daChiave(String? k) {
    switch ((k ?? '').toLowerCase()) {
      case 'esito':
        return CampoBozza.esito;
      case 'causa':
        return CampoBozza.causa;
      case 'soluzione':
        return CampoBozza.soluzione;
      case 'lettura':
        return CampoBozza.lettura;
      case 'note':
        return CampoBozza.note;
      case 'materiali':
        return CampoBozza.materiali;
      case 'ore':
      case 'orelavoro':
        return CampoBozza.ore;
    }
    return null;
  }
}

/// Materiale riconosciuto nel dettato. [verificato] = il codice esiste in
/// anagrafica (controllo fatto dal codice, non dal modello).
class MaterialeBozza {
  final String codice;
  final String descrizione;
  final num quantita;
  final String unita;
  final String magazzino;
  final bool verificato;

  const MaterialeBozza({
    required this.codice,
    this.descrizione = '',
    this.quantita = 1,
    this.unita = 'PZ',
    this.magazzino = '',
    this.verificato = false,
  });

  MaterialeBozza copyWith({
    String? descrizione,
    String? unita,
    String? magazzino,
    bool? verificato,
  }) =>
      MaterialeBozza(
        codice: codice,
        descrizione: descrizione ?? this.descrizione,
        quantita: quantita,
        unita: unita ?? this.unita,
        magazzino: magazzino ?? this.magazzino,
        verificato: verificato ?? this.verificato,
      );
}

class BozzaEsito {
  /// Testo dettato (o scritto) da cui è nata la bozza.
  final String trascrizione;
  final EsitoResult? esito;
  final String? causa;
  final String? soluzione;
  final num? lettura;
  final String note;
  final List<MaterialeBozza> materiali;
  final num? oreLavoro;

  /// Campi che il modello non è sicuro di aver capito: vanno controllati.
  final Set<CampoBozza> incerti;

  /// Avvisi per l'operatore (es. "codice materiale X non trovato, scartato").
  final List<String> avvisi;

  const BozzaEsito({
    required this.trascrizione,
    this.esito,
    this.causa,
    this.soluzione,
    this.lettura,
    this.note = '',
    this.materiali = const [],
    this.oreLavoro,
    this.incerti = const {},
    this.avvisi = const [],
  });

  bool get vuota =>
      esito == null &&
      causa == null &&
      soluzione == null &&
      lettura == null &&
      note.trim().isEmpty &&
      materiali.isEmpty &&
      oreLavoro == null;
}
