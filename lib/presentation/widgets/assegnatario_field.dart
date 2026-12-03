// "Assegna a": chi eseguirà l'OdL o l'avviso che si sta creando.
//
// Tre scelte: a sé (predefinita), a un collega (elenco operatori del cruscotto,
// lo stesso di "Riassegna OdL"), oppure **più tardi**: l'oggetto resta sul
// tablet, non assegnato e non inviato, finché non si sceglie a chi darlo.
// Il backend assegna sempre a chi invia: il passaggio al collega avviene
// subito dopo l'invio (CreationController).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../providers/auth_provider.dart';
import '../providers/reassign_provider.dart';

/// Valore di [AssegnatarioField] per "assegna più tardi".
const kAssegnaPiuTardi = '__ASSEGNA_PIU_TARDI__';

class AssegnatarioField extends ConsumerWidget {
  /// CID del collega scelto; null = resta a chi crea; [kAssegnaPiuTardi] =
  /// da assegnare più tardi.
  final String? value;
  final ValueChanged<String?> onChanged;

  /// Mostra "Assegna più tardi" (nella scelta fatta dopo, non ha senso).
  final bool consentiPiuTardi;

  const AssegnatarioField({
    super.key,
    required this.value,
    required this.onChanged,
    this.consentiPiuTardi = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final io = ref.read(authControllerProvider.notifier).user;
    final ioCid = io?.cid ?? '';
    final operatori = ref.watch(availableOperatorsProvider);
    final colleghi = operatori.valueOrNull
            ?.where((o) => o.cid != ioCid)
            .toList() ??
        const [];
    final elencoNonDisponibile = operatori.hasError ||
        (operatori.hasValue && colleghi.isEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (operatori.isLoading) const LinearProgressIndicator(),
        MatchCodeField<String>(
          label: 'Assegna a',
          value: value ?? ioCid,
          options: [
            MatchCodeOption(
              value: ioCid,
              code: ioCid,
              label: io == null ? 'io' : '${io.fullName} (io)',
              icon: Icons.person_rounded,
            ),
            if (consentiPiuTardi)
              const MatchCodeOption(
                value: kAssegnaPiuTardi,
                code: '—',
                label: 'Assegna più tardi',
                icon: Icons.schedule_rounded,
              ),
            for (final o in colleghi)
              MatchCodeOption(
                value: o.cid,
                code: o.cid,
                label: o.fullName,
                icon: Icons.person_outline_rounded,
              ),
          ],
          onChanged: (cid) => onChanged(cid == ioCid ? null : cid),
        ),
        if (value == kAssegnaPiuTardi)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'Resta sul tablet, non assegnato e non inviato: lo assegni dopo '
              '(a te o a un collega) da «Da sincronizzare» o dal dettaglio.',
              style: TextStyle(fontSize: 12, color: AppColors.textHint),
            ),
          ),
        if (elencoNonDisponibile)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'Elenco colleghi non disponibile: puoi assegnarlo a te '
              'o più tardi.',
              style: TextStyle(fontSize: 12, color: AppColors.textHint),
            ),
          ),
      ],
    );
  }
}

/// Chiede a chi assegnare un oggetto creato e rimasto "da assegnare".
/// Ritorna `(cid: …)`: `cid == null` = a sé; `null` se si annulla.
Future<({String? cid})?> chiediAssegnatario(BuildContext context,
    {required String titolo}) {
  return showModalBottomSheet<({String? cid})>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _SceltaAssegnatario(titolo: titolo),
  );
}

class _SceltaAssegnatario extends StatefulWidget {
  final String titolo;
  const _SceltaAssegnatario({required this.titolo});

  @override
  State<_SceltaAssegnatario> createState() => _SceltaAssegnatarioState();
}

class _SceltaAssegnatarioState extends State<_SceltaAssegnatario> {
  String? _cid; // null = io

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.titolo, style: AppTextStyles.headingSmall),
          const SizedBox(height: 14),
          AssegnatarioField(
            value: _cid,
            consentiPiuTardi: false,
            onChanged: (v) => setState(() => _cid = v),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              icon: const Icon(Icons.sync_rounded),
              label: const Text('Assegna e sincronizza'),
              onPressed: () => Navigator.pop(context, (cid: _cid)),
            ),
          ),
        ],
      ),
    );
  }
}
