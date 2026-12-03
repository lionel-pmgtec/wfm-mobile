import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/assistente_service.dart';
import '../../domain/entities/entities.dart';
import 'core_providers.dart';

/// Client dell'assistente AI: usa lo stesso Dio autenticato del backend.
final assistenteServiceProvider = Provider<AssistenteService>(
    (ref) => AssistenteService(ref.watch(dioClientProvider).dio));

/// Ricerca esatta di un materiale in anagrafica, per validare i codici
/// proposti dall'assistente.
final cercaMaterialeProvider = Provider<CercaMateriale>((ref) {
  final repo = ref.watch(anagraficaRepositoryProvider);
  return (codice) async {
    final res = await repo.getMaterials(query: codice);
    final lista = res.valueOrNull ?? const <MaterialItem>[];
    final c = codice.toUpperCase();
    for (final m in lista) {
      if (m.materialCode.toUpperCase() == c) return m;
    }
    return null;
  };
});
