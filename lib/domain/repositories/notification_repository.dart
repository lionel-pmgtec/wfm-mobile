import '../../core/network/result.dart';
import '../entities/notification_avviso.dart';
import '../entities/work_order.dart';

abstract interface class NotificationRepository {
  Future<Result<List<NotificationAvviso>>> getAvvisi({String? query});

  Future<Result<NotificationAvviso>> getAvvisoDetail(String numeroAvviso);

  /// Creazione di un nuovo avviso.
  Future<Result<NotificationAvviso>> createAvviso(NotificationAvviso avviso);

  /// Generazione di un OdL a partire da un avviso (EF-M9.3).
  Future<Result<WorkOrder>> generateWorkOrder(String numeroAvviso);

  /// Eliminazione di un avviso.
  Future<Result<void>> deleteAvviso(String numeroAvviso);

  /// Passa l'avviso a un collega. Il backend assegna sempre a chi crea: se in
  /// creazione è stato scelto un collega, glielo si passa dopo l'invio.
  Future<Result<void>> reassign(String numeroAvviso, String technicianCid);
}
