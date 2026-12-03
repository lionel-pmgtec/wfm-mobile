// Implementazione REST verso il BACKEND del cruscotto (Node), base
// /api/v1. Il tablet vede SOLO gli oggetti assegnati al CID del token.

import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import '../../../core/config/capabilities.dart';
import '../../../core/network/dio_client.dart';
import '../../../domain/entities/entities.dart';
import '../../../domain/repositories/work_order_repository.dart';
import '../../models/mappers.dart';
import 'remote_data_source.dart';

class HttpRemoteDataSource implements WfmRemoteDataSource {
  final DioClient client;
  HttpRemoteDataSource(this.client);

  /// Backend (:4000/api/v1): letture, scritture, auth, anagrafiche.
  Dio get _dio => client.dio;

  // ── Endpoint REST (/api/v1) ─────────────────────────────────────────────
  static const _login = '/auth/login'; // -> WS-Security UsernameToken
  static const _logout = '/auth/logout';
  static const _devices = '/devices'; // registrazione token FCM presso Cruscotto
  static const _workOrders = '/work-orders'; // -> getWorkOrdersByTechnician
  static const _avvisi = '/notifications'; // -> getNotificationsByTechnician
  static const _esiti = '/esiti'; // -> submitEsito
  static const _materials = '/anagrafica/materials'; // -> getMaterials
  static const _warehouses = '/anagrafica/warehouses';
  static const _meterBrands = '/anagrafica/meter-brands';
  static const _tamCodes = '/anagrafica/tam-codes';
  static const _causes = '/anagrafica/causes';
  static const _solutions = '/anagrafica/solutions';
  static const _priorities = '/anagrafica/priorities'; // priorità per schema SAP
  static const _equipment = '/anagrafica/equipment';
  static const _tecnici = '/anagrafica/tecnici';
  static const _woTypes = '/anagrafica/wo-types'; // tipi OdL selezionabili
  static const _woFields = '/anagrafica/wo-fields'; // campi dinamici per tipo
  static const _woTemplates =
      '/anagrafica/wo-templates'; // tipo attività/ciclo/settore per tipo
  static const _lookups = '/anagrafica/lookups'; // lookup generico per kind

  @override
  Future<Capabilities> getCapabilities() async {
    return Capabilities.allEnabled;
  }

  @override
  Future<AuthSession> login(String cid, String password) async {
    final r = await _dio.post(_login, data: {'cid': cid, 'password': password});
    final j = r.data as Map<String, dynamic>;
    final user = AppUser(
      cid: j['cid'] ?? cid.toUpperCase(),
      nome: j['nome'] ?? '',
      cognome: j['cognome'] ?? '',
      email: j['email'],
      role: UserRole.tecnico,
      workCenter: j['workCenter'] ?? '',
      squadra: j['squadra'],
    );
    // Token di sessione emesso dal middleware (Bearer). Scadenza da `expiresAt`
    // (ISO 8601) o `expiresIn` (secondi); fallback alla durata configurata.
    final token = (j['token'] ?? j['accessToken'] ?? '').toString();
    final expiresAt = j['expiresAt'] != null
        ? DateTime.tryParse(j['expiresAt'].toString())
        : (j['expiresIn'] != null
            ? DateTime.now()
                .add(Duration(seconds: (j['expiresIn'] as num).toInt()))
            : null);
    return AuthSession(
      user: user,
      token: token,
      expiresAt:
          expiresAt ?? DateTime.now().add(client.config.sessionDuration),
    );
  }

  @override
  Future<void> logout() async => _dio.post(_logout);

  @override
  Future<void> registerDeviceToken(String cid, String fcmToken) async {
    await _dio.post(_devices, data: {
      'cid': cid,
      'fcmToken': fcmToken,
      'platform': 'android',
    });
  }

  // ── LETTURE: /api/v1 (solo oggetti assegnati al CID del token) ────────────

  @override
  Future<List<WorkOrder>> getWorkOrders(WorkOrderFilter filter) async {
    final r = await _dio.get(_workOrders, queryParameters: {
      if (filter.status != null) 'status': filter.status!.sapCode,
      if (filter.query != null) 'q': filter.query,
      if (filter.date != null) 'date': filter.date!.toIso8601String(),
    });
    final list = (r.data['workOrders'] as List? ?? r.data as List);
    return list.map((e) => workOrderFromJson(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<WorkOrder> getWorkOrderDetail(String externalCode) async {
    final r = await _dio.get('$_workOrders/$externalCode');
    return workOrderFromJson(r.data as Map<String, dynamic>);
  }

  @override
  Future<WorkOrder> updateStatus(String code, WorkOrderStatus status,
      {String? reason, String? note, Geolocation? geolocation}) async {
    // -> aggiornaStatoOrdineDiLavoro
    final r = await _dio.patch('$_workOrders/$code/status', data: {
      'status': status.sapCode,
      'reason': reason,
      'note': note,
      if (geolocation != null)
        'geolocation': {
          'lat': geolocation.latitude,
          'lon': geolocation.longitude,
          'accuracy': geolocation.accuracy,
          'capturedAt': geolocation.capturedAt.toIso8601String(),
        },
    });
    return workOrderFromJson(r.data as Map<String, dynamic>);
  }

  @override
  Future<WorkOrder> updateWorkOrder(WorkOrder order) async {
    final r = await _dio.patch('$_workOrders/${order.externalCode}',
        data: workOrderToJson(order));
    return workOrderFromJson(r.data as Map<String, dynamic>);
  }

  @override
  Future<WorkOrder> createWorkOrder(WorkOrder order) async {
    // -> createWorkOrderFromField 
    final r = await _dio.post(_workOrders, data: workOrderToJson(order));
    return workOrderFromJson(r.data as Map<String, dynamic>);
  }

  @override
  Future<void> deleteWorkOrder(String externalCode) async {
    await _dio.delete('$_workOrders/$externalCode');
  }

  @override
  Future<void> reassignWorkOrder(String code, String technicianCid,
      {String? note}) async {
    await _dio.post('$_workOrders/$code/reassign', data: {
      'technicianCID': technicianCid,
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
    });
  }

  @override
  Future<List<NotificationAvviso>> getAvvisi({String? query}) async {
    final r = await _dio.get(_avvisi, queryParameters: {if (query != null) 'q': query});
    final list = (r.data['notifications'] as List? ?? r.data as List);
    return list.map((e) => avvisoFromJson(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<NotificationAvviso> getAvvisoDetail(String numero) async {
    final r = await _dio.get('$_avvisi/$numero');
    return avvisoFromJson(r.data as Map<String, dynamic>);
  }

  @override
  Future<NotificationAvviso> createAvviso(NotificationAvviso avviso) async {
    // Payload completo: il backend legge l'intero avviso (priorità, cliente,
    // note, numero provvisorio).
    final r = await _dio.post(_avvisi, data: avvisoToJson(avviso));
    return avvisoFromJson(r.data as Map<String, dynamic>);
  }

  @override
  Future<WorkOrder> generateWorkOrderFromAvviso(String numero) async {
    final r = await _dio.post('$_avvisi/$numero/generate-work-order');
    return workOrderFromJson(r.data as Map<String, dynamic>);
  }

  @override
  Future<void> deleteAvviso(String numero) async {
    await _dio.delete('$_avvisi/$numero');
  }

  @override
  Future<void> reassignAvviso(String numero, String technicianCid) async {
    await _dio.post('$_avvisi/$numero/reassign',
        data: {'technicianCID': technicianCid});
  }

  @override
  Future<String> submitEsito(Esito esito) async {
    // -> submitEsito
    final r = await _dio.post(_esiti, data: esitoToJson(esito));
    return r.data['esitoId']?.toString() ?? '';
  }

  @override
  Future<List<Attachment>> getAttachments(String workOrderCode) async {
    final r = await _dio.get('$_workOrders/$workOrderCode/attachments');
    final list = (r.data['attachments'] as List? ?? const []);
    return list.cast<Map<String, dynamic>>().map((j) {
      // Il middleware restituisce una url relativa (/work-orders/.../file):
      // la rendiamo assoluta così Image.network può caricarla.
      final rawUrl = (j['url'] ?? '').toString();
      final fullUrl = rawUrl.isEmpty || rawUrl.startsWith('http')
          ? rawUrl
          : '${client.config.apiBaseUrl}$rawUrl';
      return Attachment(
        id: j['id']?.toString() ?? '',
        workOrderCode: workOrderCode,
        // Il tipo lo decide il backend (FOTO_PRIMA/FOTO_DOPO/FIRMA/DOCUMENTO).
        type: AttachmentType.fromCode(j['type']?.toString()),
        filePath: fullUrl,
        fileName: j['fileName'] ?? '',
        mimeType: (j['mimeType'] ?? 'image/jpeg').toString(),
        capturedAt: DateTime.tryParse(j['capturedAt'] ?? '') ?? DateTime.now(),
        author: j['author'] ?? '',
        uploadStatus: UploadStatus.uploaded,
      );
    }).toList();
  }

  @override
  Future<void> deleteAttachment(String workOrderCode, String attachmentId) async {
    await _dio.delete('$_workOrders/$workOrderCode/attachments/$attachmentId');
  }

  @override
  Future<Attachment> uploadAttachment(Attachment attachment) async {
    // -> inviaEsitoAllegato
    // Si leggono i byte con XFile (non con dart:io): funziona su Android/iOS
    // (percorso file) e sul web (blob del browser), dove MultipartFile.fromFile
    // non è supportato e l'upload falliva sempre in silenzio.
    final bytes = await XFile(attachment.filePath).readAsBytes();
    final form = FormData.fromMap({
      'workOrderCode': attachment.workOrderCode,
      'type': attachment.type.sapCode,
      'file': MultipartFile.fromBytes(
        bytes,
        filename: attachment.fileName,
        contentType: DioMediaType.parse(attachment.mimeType),
      ),
    });
    final r = await _dio.post('$_esiti/attachments', data: form);
    // Adotta l'id assegnato dal middleware così la copia locale e quella remota
    // coincidono (niente doppioni quando la lista fonde locale + remoto).
    final serverId = (r.data is Map) ? r.data['id']?.toString() : null;
    return attachment.copyWith(
      id: serverId ?? attachment.id,
      uploadStatus: UploadStatus.uploaded,
    );
  }

  @override
  Future<List<MaterialItem>> getMaterials({String? query}) async {
    final r = await _dio.get(_materials, queryParameters: {if (query != null) 'q': query});
    return (r.data as List).map((e) => materialItemFromJson(e)).toList();
  }

  @override
  Future<List<Warehouse>> getWarehouses() async {
    final r = await _dio.get(_warehouses);
    return (r.data as List).map((e) => warehouseFromJson(e)).toList();
  }

  @override
  Future<List<String>> getMeterBrands() async {
    final r = await _dio.get(_meterBrands);
    return (r.data as List).map((e) => e.toString()).toList();
  }

  @override
  Future<List<String>> getTamCodes() async {
    final r = await _dio.get(_tamCodes);
    return (r.data as List).map((e) => e.toString()).toList();
  }

  @override
  Future<List<CodeLabel>> getCauseCodes() async {
    final r = await _dio.get(_causes);
    return (r.data as List).map((e) => codeLabelFromJson(e)).toList();
  }

  @override
  Future<List<CodeLabel>> getSolutionCodes() async {
    final r = await _dio.get(_solutions);
    return (r.data as List).map((e) => codeLabelFromJson(e)).toList();
  }

  @override
  Future<List<CodeLabel>> getPriorities({String? schema, String? type}) async {
    // Il backend restituisce [{code, description}] per lo schema (default WO
    // per gli ordini). `?type=SOST` sceglie lo schema del tipo (ZS per le
    // sostituzioni); `?schema=` resta per chi lo conosce già.
    final r = await _dio.get(_priorities, queryParameters: {
      if (schema != null && schema.isNotEmpty) 'schema': schema,
      if (type != null && type.isNotEmpty) 'type': type,
    });
    return (r.data as List).map((e) {
      final m = e as Map<String, dynamic>;
      return CodeLabel(
        m['code']?.toString() ?? '',
        (m['label'] ?? m['description'] ?? '').toString(),
      );
    }).toList();
  }

  @override
  Future<List<WorkOrderTypeOption>> getWorkOrderTypes() async {
    final r = await _dio.get(_woTypes);
    return (r.data as List)
        .map((e) => workOrderTypeOptionFromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<List<DynFieldSpec>> getWorkOrderFields(String woType) async {
    final r = await _dio.get(_woFields, queryParameters: {'type': woType});
    return (r.data as List)
        .map((e) => dynFieldSpecFromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<List<WorkOrderActivityTemplate>> getWorkOrderActivityTemplates({String? type}) async {
    final r = await _dio.get(_woTemplates, queryParameters: {
      if (type != null && type.isNotEmpty) 'type': type,
    });
    return (r.data as List)
        .map((e) => workOrderActivityTemplateFromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<List<CodeLabel>> getLookup(String kind) async {
    final r = await _dio.get('$_lookups/$kind');
    return (r.data as List)
        .map((e) => codeLabelFromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Equipment?> getEquipment({String? matricola, String? barcode}) async {
    final r = await _dio.get(_equipment, queryParameters: {
      if (matricola != null && matricola.isNotEmpty) 'matricola': matricola,
      if (barcode != null && barcode.isNotEmpty) 'barcode': barcode,
    });
    if (r.data == null) return null;
    return equipmentFromJson(r.data as Map<String, dynamic>);
  }

  @override
  Future<List<AppUser>> getTechnicians({String? query}) async {
    final r = await _dio.get(_tecnici,
        queryParameters: {if (query != null && query.isNotEmpty) 'q': query});
    return (r.data as List).map((e) => technicianFromJson(e)).toList();
  }
}
