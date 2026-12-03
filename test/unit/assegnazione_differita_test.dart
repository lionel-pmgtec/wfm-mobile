// Creare un OdL o un avviso SENZA assegnarlo subito.
//
// Il backend assegna sempre a chi invia (POST /work-orders e /notifications):
// un oggetto "senza assegnatario" non esiste per il tablet. Quindi, scegliendo
// "Assegna più tardi", l'oggetto resta SUL TABLET, non inviato e non
// lavorabile, finché il tecnico non sceglie a chi darlo: solo allora parte, e
// l'eventuale collega lo riceve con la riassegnazione.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:wfm_mobile/core/network/result.dart';
import 'package:wfm_mobile/core/services/assegnazione_differita_store.dart';
import 'package:wfm_mobile/core/services/sync_processor.dart';
import 'package:wfm_mobile/data/datasources/local/local_data_source.dart';
import 'package:wfm_mobile/data/datasources/remote/remote_data_source.dart';
import 'package:wfm_mobile/data/local/local_creation_store.dart';
import 'package:wfm_mobile/domain/entities/entities.dart';
import 'package:wfm_mobile/domain/repositories/auth_repository.dart';
import 'package:wfm_mobile/domain/repositories/notification_repository.dart';
import 'package:wfm_mobile/domain/repositories/sync_repository.dart';
import 'package:wfm_mobile/domain/repositories/work_order_repository.dart';
import 'package:wfm_mobile/presentation/features/work_orders/widgets/lifecycle_action_bar.dart';
import 'package:wfm_mobile/presentation/features/work_orders/widgets/work_order_card.dart';
import 'package:wfm_mobile/presentation/providers/assegnazione_differita_provider.dart';
import 'package:wfm_mobile/presentation/providers/auth_provider.dart';
import 'package:wfm_mobile/presentation/providers/core_providers.dart';
import 'package:wfm_mobile/presentation/providers/creation_provider.dart';
import 'package:wfm_mobile/presentation/providers/reassign_provider.dart';
import 'package:wfm_mobile/presentation/providers/sync_provider.dart';
import 'package:wfm_mobile/presentation/providers/work_orders_provider.dart';
import 'package:wfm_mobile/presentation/widgets/assegnatario_field.dart';

final _log = <String>[];

class _Store implements LocalCreationStore {
  final ordini = <String, WorkOrder>{};
  final avvisiLocali = <String, NotificationAvviso>{};

  @override
  Future<List<WorkOrder>> workOrders() async => ordini.values.toList();
  @override
  Future<WorkOrder?> workOrder(String c) async => ordini[c];
  @override
  Future<void> saveWorkOrder(WorkOrder o) async => ordini[o.externalCode] = o;
  @override
  Future<void> removeWorkOrder(String c) async => ordini.remove(c);
  @override
  Future<List<NotificationAvviso>> avvisi() async =>
      avvisiLocali.values.toList();
  @override
  Future<void> saveAvviso(NotificationAvviso a) async =>
      avvisiLocali[a.numeroAvviso] = a;
  @override
  Future<void> removeAvviso(String n) async => avvisiLocali.remove(n);

  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('$i');
}

class _RepoOdl implements WorkOrderRepository {
  @override
  Future<Result<WorkOrder>> createWorkOrder(WorkOrder o) async {
    _log.add('crea OdL ${o.externalCode}');
    return Success(o);
  }

  @override
  Future<Result<void>> reassign(String c, String cid, {String? note}) async {
    _log.add('passa OdL $c a $cid');
    return const Success<void>(null);
  }

  @override
  Future<Result<List<WorkOrder>>> getWorkOrders(
          {WorkOrderFilter filter = const WorkOrderFilter()}) async =>
      const Success([]);

  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('$i');
}

class _RepoAvvisi implements NotificationRepository {
  @override
  Future<Result<NotificationAvviso>> createAvviso(NotificationAvviso a) async {
    _log.add('crea avviso ${a.numeroAvviso}');
    return Success(a);
  }

  @override
  Future<Result<void>> reassign(String n, String cid) async {
    _log.add('passa avviso $n a $cid');
    return const Success<void>(null);
  }

  @override
  Future<Result<List<NotificationAvviso>>> getAvvisi({String? query}) async =>
      const Success([]);

  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('$i');
}

class _Sync extends SyncProcessor {
  _Sync() : super(_Nulla(), _NullaRemote(), InMemoryLocalDataSource());
  @override
  Future<int> process({bool force = false}) async => 0;
}

class _Nulla implements SyncRepository {
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _NullaRemote implements WfmRemoteDataSource {
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Auth implements AuthRepository {
  @override
  AppUser? get currentUser =>
      const AppUser(cid: 'TEC001', nome: 'Marco', cognome: 'Bianchi');
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

WorkOrder _odl(String c, {String? assegnaA}) => WorkOrder(
    externalCode: c,
    woType: 'ZA02',
    woTypeDescription: 'Attività Ordinarie Potabile',
    cidAssegnato: 'TEC001',
    assegnaA: assegnaA);

NotificationAvviso _avv(String n) =>
    NotificationAvviso(numeroAvviso: n, descrizione: 'x', tipo: 'IS', priorita: '1');

void main() {
  setUpAll(() => initializeDateFormatting('it_IT', null));

  late _Store store;
  late ProviderContainer c;

  setUp(() {
    _log.clear();
    AssegnazioneDifferitaStore.resetForTests();
    store = _Store();
    c = ProviderContainer(overrides: [
      localCreationStoreProvider.overrideWithValue(store),
      workOrderRepositoryProvider.overrideWithValue(_RepoOdl()),
      notificationRepositoryProvider.overrideWithValue(_RepoAvvisi()),
      syncProcessorProvider.overrideWithValue(_Sync()),
    ]);
  });
  tearDown(() => c.dispose());

  group('registro delle assegnazioni rimandate', () {
    test('segna / assegnato / dimentica', () async {
      final n = c.read(daAssegnareProvider.notifier);
      await n.segna('TMP-ODL-1');
      expect(c.read(daAssegnareProvider), {'TMP-ODL-1'});
      await n.assegnato('TMP-ODL-1');
      expect(c.read(daAssegnareProvider), isEmpty);
    });

    test('resta dopo il riavvio', () async {
      final dir = await Directory.systemTemp.createTemp('assegnazione_test');
      addTearDown(() async {
        try {
          await dir.delete(recursive: true);
        } catch (_) {}
      });
      await AssegnazioneDifferitaStore.open(hivePath: dir.path);
      await AssegnazioneDifferitaStore.segnaDaAssegnare('TMP-ODL-1');
      await AssegnazioneDifferitaStore.impostaCollega('TMP-AVV-1', 'TEC002');

      AssegnazioneDifferitaStore.resetForTests();
      expect(AssegnazioneDifferitaStore.eDaAssegnare('TMP-ODL-1'), isFalse);
      await AssegnazioneDifferitaStore.open(hivePath: dir.path);
      expect(AssegnazioneDifferitaStore.eDaAssegnare('TMP-ODL-1'), isTrue);
      expect(AssegnazioneDifferitaStore.collegaDi('TMP-AVV-1'), 'TEC002');
      expect(AssegnazioneDifferitaStore.collegaDi('TMP-AVV-9'), isNull);
    });
  });

  group('invio', () {
    test('un OdL da assegnare NON parte', () async {
      final o = _odl('TMP-ODL-1');
      await store.saveWorkOrder(o);
      await c.read(daAssegnareProvider.notifier).segna(o.externalCode);

      final r = await c.read(creationControllerProvider).sendWorkOrder(o);
      expect(r.ok, isFalse);
      expect(r.message, contains('Da assegnare'));
      expect(_log, isEmpty);
      expect(store.ordini, hasLength(1)); // resta sul tablet
    });

    test('un avviso da assegnare NON parte', () async {
      final a = _avv('TMP-AVV-1');
      await store.saveAvviso(a);
      await c.read(daAssegnareProvider.notifier).segna(a.numeroAvviso);
      final r = await c.read(creationControllerProvider).sendAvviso(a);
      expect(r.ok, isFalse);
      expect(_log, isEmpty);
    });

    test('«Sincronizza tutto»: parte il resto, i da-assegnare restano', () async {
      await store.saveWorkOrder(_odl('TMP-ODL-1'));
      await store.saveWorkOrder(_odl('TMP-ODL-2'));
      await store.saveAvviso(_avv('TMP-AVV-1'));
      await store.saveAvviso(_avv('TMP-AVV-2'));
      final n = c.read(daAssegnareProvider.notifier);
      await n.segna('TMP-ODL-1');
      await n.segna('TMP-AVV-2');

      final r = await c.read(creationControllerProvider).syncAll();
      expect(r.ok, 2);
      expect(r.failed, 0);
      expect(r.daAssegnare, 2);
      expect(_log, ['crea OdL TMP-ODL-2', 'crea avviso TMP-AVV-1']);
      expect(store.ordini.keys, ['TMP-ODL-1']);
      expect(store.avvisiLocali.keys, ['TMP-AVV-2']);
      expect(c.read(daAssegnareProvider), {'TMP-ODL-1', 'TMP-AVV-2'});
    });
  });

  group('assegnare dopo', () {
    test('OdL a sé: non è più da assegnare e parte, senza passaggio', () async {
      final o = _odl('TMP-ODL-1');
      await store.saveWorkOrder(o);
      await c.read(daAssegnareProvider.notifier).segna(o.externalCode);

      final r =
          await c.read(creationControllerProvider).assegnaEInviaOdl(o, null);
      expect(r.ok, isTrue);
      expect(_log, ['crea OdL TMP-ODL-1']);
      expect(c.read(daAssegnareProvider), isEmpty);
      expect(store.ordini, isEmpty);
    });

    test('OdL a un collega: parte e poi passa al collega', () async {
      final o = _odl('TMP-ODL-1');
      await store.saveWorkOrder(o);
      await c.read(daAssegnareProvider.notifier).segna(o.externalCode);

      final r = await c
          .read(creationControllerProvider)
          .assegnaEInviaOdl(o, 'TEC002');
      expect(r.message, 'Ordine inviato al cruscotto e passato a TEC002');
      expect(_log, ['crea OdL TMP-ODL-1', 'passa OdL TMP-ODL-1 a TEC002']);
    });

    test('avviso a sé', () async {
      final a = _avv('TMP-AVV-1');
      await store.saveAvviso(a);
      await c.read(daAssegnareProvider.notifier).segna(a.numeroAvviso);
      final r =
          await c.read(creationControllerProvider).assegnaEInviaAvviso(a, null);
      expect(r.message, 'Avviso inviato al cruscotto');
      expect(_log, ['crea avviso TMP-AVV-1']);
      expect(c.read(daAssegnareProvider), isEmpty);
    });

    test('avviso a un collega: parte e poi passa al collega', () async {
      final a = _avv('TMP-AVV-1');
      await store.saveAvviso(a);
      await c.read(daAssegnareProvider.notifier).segna(a.numeroAvviso);
      final r = await c
          .read(creationControllerProvider)
          .assegnaEInviaAvviso(a, 'TEC002');
      expect(r.message, 'Avviso inviato al cruscotto e passato a TEC002');
      expect(_log, ['crea avviso TMP-AVV-1', 'passa avviso TMP-AVV-1 a TEC002']);
      expect(AssegnazioneDifferitaStore.collegaDi('TMP-AVV-1'), isNull);
    });

    test('creato già con un collega (senza rimandare): avviso e passaggio',
        () async {
      final a = _avv('TMP-AVV-3');
      await store.saveAvviso(a);
      await AssegnazioneDifferitaStore.impostaCollega('TMP-AVV-3', 'TEC002');
      final r = await c.read(creationControllerProvider).sendAvviso(a);
      expect(r.message, 'Avviso inviato al cruscotto e passato a TEC002');
    });

    test('dal dettaglio (Cambia CID) un OdL non inviato non è più da assegnare',
        () async {
      final o = _odl('TMP-ODL-1');
      await store.saveWorkOrder(o);
      await c.read(daAssegnareProvider.notifier).segna(o.externalCode);
      await c.read(createdWorkOrdersProvider.future);

      final r = await c
          .read(workOrderActionsProvider)
          .reassign('TMP-ODL-1', 'TEC002');
      expect(r.isSuccess, isTrue);
      expect(c.read(daAssegnareProvider), isEmpty);
      expect(store.ordini['TMP-ODL-1']!.assegnaA, 'TEC002');
      expect(_log, isEmpty); // niente invio: parte con la sincronizzazione
    });

    test('eliminare un oggetto da assegnare ne cancella il marcatore', () async {
      await store.saveWorkOrder(_odl('TMP-ODL-1'));
      await c.read(daAssegnareProvider.notifier).segna('TMP-ODL-1');
      await c.read(creationControllerProvider).removeWorkOrder('TMP-ODL-1');
      expect(c.read(daAssegnareProvider), isEmpty);
    });
  });

  group('schermate', () {
    Future<void> monta(WidgetTester t, Widget child,
        {Set<String> daAssegnare = const {}}) async {
      for (final id in daAssegnare) {
        await AssegnazioneDifferitaStore.segnaDaAssegnare(id);
      }
      await t.pumpWidget(ProviderScope(
        overrides: [
          localCreationStoreProvider.overrideWithValue(store),
          createdWorkOrdersProvider
              .overrideWith((ref) async => store.ordini.values.toList()),
          createdAvvisiProvider
              .overrideWith((ref) async => store.avvisiLocali.values.toList()),
        ],
        child: MaterialApp(home: Scaffold(body: child)),
      ));
      await t.pump();
    }

    testWidgets('la card dell\'OdL dice DA ASSEGNARE (e non DA SINCRONIZZARE)',
        (t) async {
      final o = _odl('TMP-ODL-1');
      await store.saveWorkOrder(o);
      await monta(t, WorkOrderCard(order: o, onTap: () {}),
          daAssegnare: {'TMP-ODL-1'});
      expect(find.text('DA ASSEGNARE'), findsOneWidget);
      expect(find.text('DA SINCRONIZZARE'), findsNothing);
    });

    testWidgets('l\'OdL assegnato resta «DA SINCRONIZZARE»', (t) async {
      final o = _odl('TMP-ODL-2');
      await store.saveWorkOrder(o);
      await monta(t, WorkOrderCard(order: o, onTap: () {}));
      expect(find.text('DA SINCRONIZZARE'), findsOneWidget);
    });

    testWidgets('da assegnare: niente Avvia, c\'è l\'avviso', (t) async {
      final o = _odl('TMP-ODL-1');
      await monta(t, LifecycleActionBar(order: o), daAssegnare: {'TMP-ODL-1'});
      expect(find.text('Avvia'), findsNothing);
      expect(find.textContaining('Da assegnare'), findsOneWidget);
    });

    testWidgets('assegnato: la barra normale con Avvia', (t) async {
      await monta(t, LifecycleActionBar(order: _odl('TMP-ODL-2')));
      expect(find.text('Avvia'), findsOneWidget);
    });
  });

  group('campo «Assegna a»', () {
    Future<List<String?>> monta(WidgetTester t,
        {required String? valore, List<AppUser>? operatori}) async {
      final scelte = <String?>[];
      await t.pumpWidget(ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(_Auth()),
          availableOperatorsProvider.overrideWith((ref) async =>
              operatori ??
              const [
                AppUser(cid: 'TEC001', nome: 'Marco', cognome: 'Bianchi'),
                AppUser(cid: 'TEC002', nome: 'Luca', cognome: 'Rossi'),
              ]),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => AssegnatarioField(
                value: valore,
                onChanged: (v) {
                  scelte.add(v);
                  setState(() => valore = v);
                },
              ),
            ),
          ),
        ),
      ));
      await t.pumpAndSettle();
      return scelte;
    }

    testWidgets('propone: io, assegna più tardi e i colleghi', (t) async {
      await monta(t, valore: null);
      expect(find.text('TEC001 — Marco Bianchi (io)'), findsOneWidget);
      await t.tap(find.byType(InkWell).first);
      await t.pumpAndSettle();
      expect(find.text('Assegna più tardi'), findsOneWidget);
      expect(find.text('Luca Rossi'), findsOneWidget);
    });

    testWidgets('«Assegna più tardi» è un\'opzione valida', (t) async {
      final scelte = await monta(t, valore: null);
      await t.tap(find.byType(InkWell).first);
      await t.pumpAndSettle();
      await t.tap(find.text('Assegna più tardi'));
      await t.pumpAndSettle();
      expect(scelte, [kAssegnaPiuTardi]);
      expect(find.textContaining('Resta sul tablet'), findsOneWidget);
    });

    testWidgets(
        'anche senza elenco colleghi si può scegliere (prima spariva il campo)',
        (t) async {
      await monta(t, valore: null, operatori: const [
        AppUser(cid: 'TEC001', nome: 'Marco', cognome: 'Bianchi'),
      ]);
      expect(find.text('Assegna a'), findsOneWidget);
      expect(find.textContaining('Elenco colleghi non disponibile'),
          findsOneWidget);
      await t.tap(find.byType(InkWell).first);
      await t.pumpAndSettle();
      expect(find.text('Assegna più tardi'), findsOneWidget);
    });
  });
}
