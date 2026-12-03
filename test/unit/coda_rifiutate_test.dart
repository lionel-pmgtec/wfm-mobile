// Operazioni rifiutate dal server: restavano in coda per sempre (anche dopo
// una nuova installazione, perché la coda è salvata sul tablet). Ora si
// tolgono, una per volta o tutte insieme; quelle in attesa di rete restano.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:wfm_mobile/domain/entities/entities.dart';
import 'package:wfm_mobile/domain/repositories/sync_repository.dart';
import 'package:wfm_mobile/presentation/features/sync/sync_center_screen.dart';
import 'package:wfm_mobile/presentation/providers/core_providers.dart';
import 'package:wfm_mobile/presentation/providers/creation_provider.dart';
import 'package:wfm_mobile/presentation/providers/sync_provider.dart';

class _Sync implements SyncRepository {
  final List<SyncOperation> coda;
  _Sync(this.coda);

  @override
  Future<List<SyncOperation>> getQueue() async => coda;

  @override
  Future<void> cancel(String id) async => coda.removeWhere((o) => o.id == id);

  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('$i');
}

SyncOperation _op(String id, SyncStatus stato) => SyncOperation(
      id: id,
      type: SyncOperationType.updateStatus,
      entityId: '000000063926',
      payload: const {},
      status: stato,
      createdAt: DateTime(2026, 10, 5, 11, 13),
      lastError: stato == SyncStatus.failed ? 'Operazione rifiutata' : null,
    );

void main() {
  setUpAll(() => initializeDateFormatting('it_IT', null));

  late _Sync sync;

  Future<void> apri(WidgetTester t, List<SyncOperation> coda) async {
    sync = _Sync([...coda]);
    await t.binding.setSurfaceSize(const Size(1000, 1400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(ProviderScope(
      overrides: [
        syncRepositoryProvider.overrideWithValue(sync),
        syncQueueProvider.overrideWith((ref) async => sync.coda),
        createdWorkOrdersProvider.overrideWith((ref) async => const []),
        createdAvvisiProvider.overrideWith((ref) async => const []),
      ],
      child: const MaterialApp(home: SyncCenterScreen()),
    ));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('In coda'));
    await t.pumpAndSettle();
  }

  testWidgets('solo le rifiutate si possono eliminare', (t) async {
    await apri(t, [
      _op('1', SyncStatus.failed),
      _op('2', SyncStatus.pending),
    ]);
    expect(find.byTooltip('Elimina dalla coda'), findsOneWidget);
    expect(find.text('In attesa di connessione'), findsOneWidget);
  });

  testWidgets('eliminare una rifiutata la toglie dalla coda', (t) async {
    await apri(t, [_op('1', SyncStatus.failed), _op('2', SyncStatus.pending)]);
    await t.tap(find.byTooltip('Elimina dalla coda'));
    await t.pumpAndSettle();
    await t.tap(find.text('Elimina'));
    await t.pumpAndSettle();
    expect(sync.coda.map((o) => o.id), ['2']);
  });

  testWidgets('«Elimina le operazioni rifiutate» lascia quelle in attesa',
      (t) async {
    await apri(t, [
      _op('1', SyncStatus.failed),
      _op('2', SyncStatus.failed),
      _op('3', SyncStatus.pending),
    ]);
    await t.tap(find.byTooltip('Elimina le operazioni rifiutate'));
    await t.pumpAndSettle();
    await t.tap(find.text('Elimina'));
    await t.pumpAndSettle();
    expect(sync.coda.map((o) => o.id), ['3']);
  });

  testWidgets('senza rifiutate il pulsante non c\'è', (t) async {
    await apri(t, [_op('1', SyncStatus.pending)]);
    expect(find.byTooltip('Elimina le operazioni rifiutate'), findsNothing);
    expect(find.byTooltip('Elimina dalla coda'), findsNothing);
  });
}
