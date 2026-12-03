// Assegnazione rimandata degli oggetti creati sul tablet.
//
// Il backend assegna SEMPRE a chi lo invia un OdL o un avviso creato dal
// tablet (POST /work-orders e /notifications), e il tablet vede solo ciò che è
// assegnato: un oggetto "senza assegnatario" non esiste per lui. Per poter
// creare ora e assegnare dopo, l'oggetto resta SUL TABLET, non inviato, finché
// il tecnico non sceglie a chi darlo (a sé o a un collega): solo allora parte.
//
// Qui si ricorda, su disco:
// - quali oggetti sono "da assegnare" (non si inviano, non si lavorano);
// - per gli avvisi, il collega scelto (per gli OdL sta già in `assegnaA`).
//
// Stesso schema degli altri archivi: box Hive di stringhe con copia in memoria.

import 'package:hive_flutter/hive_flutter.dart';

class AssegnazioneDifferitaStore {
  AssegnazioneDifferitaStore._();

  static Box<String>? _box;
  static final Map<String, String> _mem = {};

  static String _da(String id) => 'D|$id';
  static String _co(String id) => 'C|$id';

  /// Apre l'archivio su disco e ricarica quanto salvato. [hivePath] serve ai test.
  static Future<void> open({String? hivePath}) async {
    try {
      if (hivePath == null) {
        await Hive.initFlutter();
      } else {
        Hive.init(hivePath);
      }
      _box = await Hive.openBox<String>('assegnazione_differita');
      _mem
        ..clear()
        ..addEntries(_box!.keys.map((k) => MapEntry('$k', _box!.get(k) ?? '')));
    } catch (_) {
      _box = null; // solo in memoria
    }
  }

  /// Solo per i test: svuota lo stato in memoria e scollega il box.
  static void resetForTests() {
    _mem.clear();
    _box = null;
  }

  static Future<void> _scrivi(String k, String? v) async {
    if (v == null) {
      _mem.remove(k);
      try {
        await _box?.delete(k);
      } catch (_) {}
    } else {
      _mem[k] = v;
      try {
        await _box?.put(k, v);
      } catch (_) {}
    }
  }

  /// Gli id degli oggetti ancora da assegnare.
  static Set<String> daAssegnare() => {
        for (final k in _mem.keys)
          if (k.startsWith('D|')) k.substring(2),
      };

  static bool eDaAssegnare(String id) => _mem.containsKey(_da(id));

  static Future<void> segnaDaAssegnare(String id) => _scrivi(_da(id), '1');

  /// Assegnato: non è più da assegnare.
  static Future<void> assegnato(String id) => _scrivi(_da(id), null);

  /// Collega scelto per un avviso nuovo (null = resta a chi lo crea).
  static String? collegaDi(String id) {
    final v = _mem[_co(id)];
    return v == null || v.isEmpty ? null : v;
  }

  static Future<void> impostaCollega(String id, String? cid) =>
      _scrivi(_co(id), (cid ?? '').isEmpty ? null : cid);

  /// Dimentica tutto di un oggetto (inviato o eliminato).
  static Future<void> dimentica(String id) async {
    await _scrivi(_da(id), null);
    await _scrivi(_co(id), null);
  }
}
