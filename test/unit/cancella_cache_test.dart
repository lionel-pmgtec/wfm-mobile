// «Cancella cache» e ripristino degli avvisi tolti dal tablet.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wfm_mobile/core/services/arrival_store.dart';
import 'package:wfm_mobile/core/services/avvisi_rimossi_store.dart';
import 'package:wfm_mobile/core/services/odl_rimossi_store.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('cache_test');
    AvvisiRimossiStore.resetForTests();
    OdlRimossiStore.resetForTests();
    ArrivalStore.resetForTests();
  });
  tearDown(() async {
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
  });

  test('svuota dimentica avvisi e OdL tolti, anche dopo il riavvio', () async {
    await AvvisiRimossiStore.open(hivePath: dir.path);
    await OdlRimossiStore.open(hivePath: dir.path);
    await AvvisiRimossiStore.rimuovi('000400065063');
    await OdlRimossiStore.rimuovi('000060000703');
    expect(AvvisiRimossiStore.contiene('400065063'), isTrue);

    await AvvisiRimossiStore.svuota();
    await OdlRimossiStore.svuota();
    expect(AvvisiRimossiStore.contiene('000400065063'), isFalse);
    expect(OdlRimossiStore.contiene('000060000703'), isFalse);

    // Riavvio: su disco non resta nulla.
    AvvisiRimossiStore.resetForTests();
    OdlRimossiStore.resetForTests();
    await AvvisiRimossiStore.open(hivePath: dir.path);
    await OdlRimossiStore.open(hivePath: dir.path);
    expect(AvvisiRimossiStore.contiene('000400065063'), isFalse);
    expect(OdlRimossiStore.contiene('000060000703'), isFalse);
  });

  test('ripristina riporta un solo avviso, con o senza zeri davanti', () async {
    await AvvisiRimossiStore.open(hivePath: dir.path);
    await AvvisiRimossiStore.rimuovi('000400065063');
    await AvvisiRimossiStore.rimuovi('000400065064');

    await AvvisiRimossiStore.ripristina('400065063');
    expect(AvvisiRimossiStore.contiene('000400065063'), isFalse);
    expect(AvvisiRimossiStore.contiene('000400065064'), isTrue);

    AvvisiRimossiStore.resetForTests();
    await AvvisiRimossiStore.open(hivePath: dir.path);
    expect(AvvisiRimossiStore.contiene('000400065063'), isFalse);
    expect(AvvisiRimossiStore.contiene('000400065064'), isTrue);
  });

  test('ArrivalStore.svuota azzera gli arrivi', () async {
    await ArrivalStore.open(hivePath: dir.path);
    await ArrivalStore.seen('avv', ['A1']);
    await ArrivalStore.svuota();
    expect(ArrivalStore.of('avv', 'A1'), isNull);
  });
}
