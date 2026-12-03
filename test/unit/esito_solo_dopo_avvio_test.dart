// L'esito si invia solo dopo aver avviato il lavoro, e il «Documento di
// avvenuto lavoro» si ritrova compilato quando lo si riapre.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:wfm_mobile/domain/entities/entities.dart';
import 'package:wfm_mobile/domain/repositories/odl_extension_repository.dart';
import 'package:wfm_mobile/presentation/features/esito/esito_screen.dart';
import 'package:wfm_mobile/presentation/providers/anagrafica_provider.dart';
import 'package:wfm_mobile/presentation/providers/attachments_provider.dart';
import 'package:wfm_mobile/presentation/providers/core_providers.dart';
import 'package:wfm_mobile/presentation/providers/odl_extension_provider.dart';
import 'package:wfm_mobile/presentation/providers/work_orders_provider.dart';

class _Ext implements OdlExtensionRepository {
  final Map<String, OdlExtension> dati = {};

  @override
  Future<OdlExtension> get(String code) async =>
      dati[code] ?? OdlExtension.empty(code);

  @override
  Future<void> save(OdlExtension e) async => dati[e.odlCode] = e;

  @override
  Future<void> clear(String code) async => dati.remove(code);
}

WorkOrder _odl(String c, WorkOrderStatus s) => WorkOrder(
    externalCode: c, woType: 'ZA02', woTypeDescription: 'x', status: s);

/// Niente chiamate al backend: le tendine arrivano vuote.
final senzaRete = [
  causeCodesProvider.overrideWith((ref) async => const <CodeLabel>[]),
  solutionCodesProvider.overrideWith((ref) async => const <CodeLabel>[]),
  attachmentsProvider.overrideWith((ref, code) async => const <Attachment>[]),
];

void main() {
  setUpAll(() => initializeDateFormatting('it_IT', null));

  late _Ext ext;

  Future<void> apri(WidgetTester t, WorkOrder o) async {
    ext = _Ext();
    await t.binding.setSurfaceSize(const Size(1200, 3000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(ProviderScope(
      overrides: [
        ...senzaRete,
        odlExtensionRepositoryProvider.overrideWithValue(ext),
        workOrderDetailProvider(o.externalCode).overrideWith((ref) async => o),
      ],
      child: MaterialApp(home: EsitoScreen(code: o.externalCode)),
    ));
    await t.pump();
    await t.pump();
  }

  ElevatedButton convalida(WidgetTester t) => t.widget<ElevatedButton>(find
      .ancestor(
          of: find.text('Convalida e invia esito'),
          matching: find.byType(ElevatedButton))
      .first);

  testWidgets('OdL solo assegnato: non si convalida, e si spiega perché',
      (t) async {
    await apri(t, _odl('O1', WorkOrderStatus.ricevuto));
    expect(convalida(t).onPressed, isNull);
    expect(find.textContaining('dopo aver avviato il lavoro'), findsOneWidget);
  });

  testWidgets('OdL in esecuzione: si convalida', (t) async {
    await apri(t, _odl('O2', WorkOrderStatus.inEsecuzione));
    expect(convalida(t).onPressed, isNotNull);
    expect(find.textContaining('dopo aver avviato il lavoro'), findsNothing);
  });

  testWidgets('avviato sul tablet ma ancora «assegnato»: si convalida',
      (t) async {
    final o = _odl('O3', WorkOrderStatus.ricevuto);
    ext = _Ext();
    await t.binding.setSurfaceSize(const Size(1200, 3000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await ext.save(OdlExtension.empty('O3').copyWith(avviatoIl: DateTime.now()));
    await t.pumpWidget(ProviderScope(
      overrides: [
        ...senzaRete,
        odlExtensionRepositoryProvider.overrideWithValue(ext),
        workOrderDetailProvider('O3').overrideWith((ref) async => o),
      ],
      child: const MaterialApp(home: EsitoScreen(code: 'O3')),
    ));
    await t.pump();
    await t.pump();
    expect(convalida(t).onPressed, isNotNull);
  });
}
