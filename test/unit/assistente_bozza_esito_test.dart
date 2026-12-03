// L'assistente AI propone solo valori controllati dal codice: esito, causa,
// soluzione e materiali inesistenti vengono scartati e segnalati.

import 'package:flutter_test/flutter_test.dart';
import 'package:wfm_mobile/core/services/assistente_service.dart';
import 'package:wfm_mobile/domain/entities/entities.dart';

void main() {
  const cause = [CodeLabel('C01', 'Contatore guasto')];
  const soluzioni = [CodeLabel('S01', 'Sostituzione')];

  Future<MaterialItem?> cerca(String codice) async => codice == 'M100'
      ? const MaterialItem(
          materialCode: 'M100',
          description: 'Raccordo 1/2"',
          defaultWarehouseCode: 'W02')
      : null;

  test('tiene i valori validi e scarta quelli inventati', () async {
    final b = await AssistenteService.valida(
      {
        'esito': 'SUCCESS',
        'causa': 'C01',
        'soluzione': 'S99', // non in catalogo
        'lettura': '1250,5',
        'note': 'Sostituito il contatore',
        'materiali': [
          {'codice': 'M100', 'quantita': 2},
          {'codice': 'INVENTATO', 'quantita': 1},
        ],
        'oreLavoro': 1,
        'incerti': ['lettura', 'sconosciuto'],
      },
      trascrizione: 'testo',
      cause: cause,
      soluzioni: soluzioni,
      cercaMateriale: cerca,
    );

    expect(b.esito, EsitoResult.success);
    expect(b.causa, 'C01');
    expect(b.soluzione, isNull);
    expect(b.lettura, 1250.5);
    expect(b.materiali.map((m) => m.codice), ['M100']);
    expect(b.materiali.single.magazzino, 'W02');
    expect(b.materiali.single.quantita, 2);
    expect(b.oreLavoro, 1);
    expect(b.incerti, {CampoBozza.lettura});
    expect(b.avvisi, hasLength(2)); // soluzione + materiale scartati
  });

  test('esito non valido e ore assurde vengono ignorati', () async {
    final b = await AssistenteService.valida(
      {'esito': 'FORSE', 'oreLavoro': 40, 'lettura': -3},
      trascrizione: 'testo',
      cause: cause,
      soluzioni: soluzioni,
      cercaMateriale: cerca,
    );
    expect(b.esito, isNull);
    expect(b.oreLavoro, isNull);
    expect(b.lettura, isNull);
    expect(b.vuota, isTrue);
  });
}
