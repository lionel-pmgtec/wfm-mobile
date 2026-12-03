// Un OdL aperto che arriva con il suo avviso: l'avviso deve stare nell'elenco,
// anche se in passato era stato tolto dal tablet. Un OdL chiuso non lo richiama.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wfm_mobile/core/services/avvisi_rimossi_store.dart';
import 'package:wfm_mobile/data/datasources/remote/remote_data_source.dart';
import 'package:wfm_mobile/data/repositories/notification_repository_impl.dart';
import 'package:wfm_mobile/domain/entities/entities.dart';
import 'package:wfm_mobile/presentation/providers/avvisi_provider.dart';
import 'package:wfm_mobile/presentation/providers/core_providers.dart';
import 'package:wfm_mobile/presentation/providers/creation_provider.dart';
import 'package:wfm_mobile/presentation/providers/work_orders_provider.dart';

class _Remote implements WfmRemoteDataSource {
  @override
  Future<List<NotificationAvviso>> getAvvisi({String? query}) async => [
        NotificationAvviso.empty('TMP-AVV-1'),
        NotificationAvviso.empty('TMP-AVV-2'),
      ];

  @override
  Future<NotificationAvviso> getAvvisoDetail(String numero) async {
    if (numero == 'NON-MIO') throw Exception('404');
    return NotificationAvviso.empty(numero);
  }

  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('$i');
}

WorkOrder _odl(String c, String avviso, {WorkOrderStatus? stato}) => WorkOrder(
    externalCode: c,
    woType: 'ZA02',
    woTypeDescription: 'x',
    avvisoOrigine: avviso,
    status: stato ?? WorkOrderStatus.ricevuto);

void main() {
  setUp(AvvisiRimossiStore.resetForTests);

  Future<List<String>> elenco(List<WorkOrder> ordini) async {
    final c = ProviderContainer(overrides: [
      workOrdersProvider.overrideWith((ref) async => ordini),
      createdAvvisiProvider.overrideWith((ref) async => const []),
      notificationRepositoryProvider
          .overrideWithValue(NotificationRepositoryImpl(_Remote())),
    ]);
    addTearDown(c.dispose);
    return (await c.read(avvisiProvider.future))
        .map((a) => a.numeroAvviso)
        .toList();
  }

  test('avviso tolto in passato: torna se un OdL aperto lo richiama', () async {
    await AvvisiRimossiStore.rimuovi('TMP-AVV-1');
    await AvvisiRimossiStore.rimuovi('TMP-AVV-2');
    final l = await elenco([_odl('O1', 'TMP-AVV-1')]);
    expect(l, ['TMP-AVV-1']); // il 2 resta tolto: nessun OdL lo richiama
    expect(AvvisiRimossiStore.contiene('TMP-AVV-1'), isFalse);
    expect(AvvisiRimossiStore.contiene('TMP-AVV-2'), isTrue);
  });

  test('un OdL chiuso non fa tornare l\'avviso', () async {
    await AvvisiRimossiStore.rimuovi('TMP-AVV-1');
    final l = await elenco(
        [_odl('O1', 'TMP-AVV-1', stato: WorkOrderStatus.completato)]);
    expect(l, ['TMP-AVV-2']);
  });

  test('avviso non assegnato ma richiamato da un OdL aperto: compare in elenco',
      () async {
    final l = await elenco([
      _odl('O1', 'TMP-AVV-1'), // già nell'elenco: non si scarica due volte
      _odl('O2', '000000123'), // solo dal dettaglio
      _odl('O3', 'NON-MIO'), // il backend lo nega: resta fuori
      _odl('O4', 'CHIUSO', stato: WorkOrderStatus.completato),
    ]);
    expect(l.toSet(), {'TMP-AVV-1', 'TMP-AVV-2', '000000123'});
  });
}
