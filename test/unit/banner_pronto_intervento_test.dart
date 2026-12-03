// Il banner «Pronto Intervento» della Home segue l'elenco degli OdL: quando un
// OdL sparisce dal tablet (tolto dal cruscotto, eliminato, cache cancellata) e
// l'elenco viene rinfrescato, sparisce anche dal banner. Prima restava in
// memoria finché non si riavviava l'app.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wfm_mobile/core/network/result.dart';
import 'package:wfm_mobile/domain/entities/entities.dart';
import 'package:wfm_mobile/domain/repositories/work_order_repository.dart';
import 'package:wfm_mobile/presentation/providers/core_providers.dart';
import 'package:wfm_mobile/presentation/providers/creation_provider.dart';
import 'package:wfm_mobile/presentation/providers/work_orders_provider.dart';

class _Repo implements WorkOrderRepository {
  List<WorkOrder> ordini;
  _Repo(this.ordini);

  @override
  Future<Result<List<WorkOrder>>> getWorkOrders(
          {WorkOrderFilter filter = const WorkOrderFilter()}) async =>
      Success([...ordini]);

  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('$i');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('un OdL sparito non resta nel banner dopo il rinfresco dell\'elenco',
      () async {
    final tutti = [
      const WorkOrder(externalCode: 'A', woType: 'ZA01', reperibilita: true),
      const WorkOrder(externalCode: 'B', woType: 'ZA01', reperibilita: true),
      const WorkOrder(externalCode: 'C', woType: 'ZA02'),
    ];
    final pi = tutti.where((o) => o.isProntoIntervento).toList();
    // Il test ha senso solo se almeno un ordine è davvero un pronto intervento.
    expect(pi, isNotEmpty, reason: 'serve almeno un pronto intervento');

    final repo = _Repo(tutti);
    final c = ProviderContainer(overrides: [
      workOrderRepositoryProvider.overrideWithValue(repo),
      createdWorkOrdersProvider.overrideWith((ref) async => const []),
    ]);
    addTearDown(c.dispose);
    // Qualcuno lo ascolta, come la Home: altrimenti non si ricalcola.
    c.listen(prontoInterventoWorkOrdersProvider, (_, __) {});

    expect(
        (await c.read(prontoInterventoWorkOrdersProvider.future))
            .map((o) => o.externalCode),
        pi.map((o) => o.externalCode));

    // Il cruscotto toglie tutto; arriva il rinfresco dell'ELENCO (tempo reale,
    // sincronizzazione, polling): nessuno tocca il banner direttamente.
    repo.ordini = const [];
    c.invalidate(workOrdersProvider);

    expect(await c.read(prontoInterventoWorkOrdersProvider.future), isEmpty);
  });
}
