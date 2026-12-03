// Oggetti creati sul tablet che aspettano di essere assegnati.
//
// Vedi AssegnazioneDifferitaStore: l'oggetto resta sul tablet, non si invia e
// non si lavora, finché il tecnico non sceglie a chi darlo.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/assegnazione_differita_store.dart';

class DaAssegnareNotifier extends StateNotifier<Set<String>> {
  DaAssegnareNotifier() : super(AssegnazioneDifferitaStore.daAssegnare());

  Future<void> segna(String id) async {
    await AssegnazioneDifferitaStore.segnaDaAssegnare(id);
    state = {...state, id};
  }

  /// Assegnato (a sé o a un collega): non è più in attesa.
  Future<void> assegnato(String id) async {
    await AssegnazioneDifferitaStore.assegnato(id);
    state = {...state}..remove(id);
  }

  /// Inviato o eliminato: se ne perde ogni traccia.
  Future<void> dimentica(String id) async {
    await AssegnazioneDifferitaStore.dimentica(id);
    state = {...state}..remove(id);
  }
}

/// Gli id (OdL e avvisi) ancora da assegnare.
final daAssegnareProvider =
    StateNotifierProvider<DaAssegnareNotifier, Set<String>>(
        (ref) => DaAssegnareNotifier());
