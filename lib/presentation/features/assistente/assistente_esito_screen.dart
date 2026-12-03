// Assistente AI per l'esito (Soluzione 1, "assistente guidato").
//
// Due passi nella stessa schermata:
//   1. Dettatura: l'operatore preme il grande pulsante microfono (pensato
//      anche per chi ha i guanti) e racconta cosa ha fatto. Il testo resta
//      modificabile a mano.
//   2. Revisione: l'assistente propone i campi; quelli incerti sono
//      evidenziati. L'operatore toglie ciò che non va e preme "Applica".
//
// La schermata restituisce la [BozzaEsito] filtrata con Navigator.pop: NON
// salva e NON invia nulla. L'esito si convalida sempre dal modulo, col
// normale pulsante "Convalida e invia".

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/services/assistente_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/entities/entities.dart';
import '../../providers/anagrafica_provider.dart';
import '../../providers/assistente_provider.dart';

/// Il riconoscimento vocale del sistema può inviare l'audio a Google/Apple:
/// si chiede quello sul dispositivo. Se il pacchetto lingua italiana offline
/// manca, l'operatore può sempre scrivere il testo.
const bool _soloSulDispositivo = true;

class AssistenteEsitoScreen extends ConsumerStatefulWidget {
  final String workOrderCode;
  final String? tipoOdl;
  /// L'OdL ha una lettura contatore: solo allora la lettura proposta è utile.
  final bool conLettura;

  const AssistenteEsitoScreen({
    super.key,
    required this.workOrderCode,
    this.tipoOdl,
    this.conLettura = false,
  });

  @override
  ConsumerState<AssistenteEsitoScreen> createState() =>
      _AssistenteEsitoScreenState();
}

class _AssistenteEsitoScreenState extends ConsumerState<AssistenteEsitoScreen> {
  final SpeechToText _speech = SpeechToText();
  final _testoCtrl = TextEditingController();
  bool _speechPronto = false;
  bool _ascolto = false;
  String _base = '';

  bool _elaborazione = false;
  String? _errore;
  BozzaEsito? _bozza;

  // Scelte dell'operatore in revisione.
  final _letturaCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final Set<CampoBozza> _esclusi = {};
  final Set<String> _materialiEsclusi = {};

  @override
  void dispose() {
    if (_ascolto) _speech.stop();
    _testoCtrl.dispose();
    _letturaCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  // ── Dettatura ──────────────────────────────────────────────────────────────

  Future<void> _toggleDettatura() async {
    if (_ascolto) {
      await _speech.stop();
      if (mounted) setState(() => _ascolto = false);
      return;
    }
    if (!_speechPronto) {
      try {
        _speechPronto = await _speech.initialize(
          onStatus: (s) {
            if ((s == 'done' || s == 'notListening') && mounted) {
              setState(() => _ascolto = false);
            }
          },
          onError: (e) {
            if (!mounted) return;
            setState(() {
              _ascolto = false;
              _errore = e.errorMsg.contains('language')
                  ? 'Riconoscimento italiano offline non installato: '
                      'scrivi il testo o scarica la lingua nelle impostazioni '
                      'del tablet'
                  : null;
            });
          },
        );
      } catch (_) {
        _speechPronto = false;
      }
    }
    if (!_speechPronto) {
      if (mounted) {
        setState(() => _errore =
            'Dettatura non disponibile su questo tablet: scrivi il testo');
      }
      return;
    }
    final t = _testoCtrl.text;
    _base = t.isEmpty || t.endsWith(' ') ? t : '$t ';
    setState(() {
      _ascolto = true;
      _errore = null;
    });
    try {
      await _speech.listen(
        onResult: (SpeechRecognitionResult r) {
          _testoCtrl.text = _base + r.recognizedWords;
          _testoCtrl.selection =
              TextSelection.collapsed(offset: _testoCtrl.text.length);
        },
        listenOptions: SpeechListenOptions(
          listenFor: const Duration(minutes: 2),
          pauseFor: const Duration(seconds: 5),
          partialResults: true,
          listenMode: ListenMode.dictation,
          cancelOnError: true,
          onDevice: _soloSulDispositivo,
          localeId: 'it_IT',
        ),
      );
    } catch (_) {
      if (mounted) setState(() => _ascolto = false);
    }
  }

  // ── Bozza ──────────────────────────────────────────────────────────────────

  Future<void> _preparaBozza() async {
    if (_ascolto) {
      await _speech.stop();
      _ascolto = false;
    }
    setState(() {
      _elaborazione = true;
      _errore = null;
    });
    try {
      final cause = await ref.read(causeCodesProvider.future);
      final soluzioni = await ref.read(solutionCodesProvider.future);
      final bozza = await ref.read(assistenteServiceProvider).preparaBozzaEsito(
            workOrderCode: widget.workOrderCode,
            tipoOdl: widget.tipoOdl,
            testo: _testoCtrl.text,
            cause: cause,
            soluzioni: soluzioni,
            cercaMateriale: ref.read(cercaMaterialeProvider),
          );
      if (!mounted) return;
      if (bozza.vuota) {
        setState(() {
          _elaborazione = false;
          _errore = 'Non ho riconosciuto dati da compilare: riprova '
              'con più dettagli o compila il modulo a mano';
        });
        return;
      }
      _letturaCtrl.text = bozza.lettura?.toString() ?? '';
      _noteCtrl.text = bozza.note;
      setState(() {
        _bozza = bozza;
        _elaborazione = false;
        _esclusi.clear();
        _materialiEsclusi.clear();
      });
    } on AssistenteException catch (e) {
      if (mounted) {
        setState(() {
          _elaborazione = false;
          _errore = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _elaborazione = false;
          _errore = 'Errore imprevisto: compila il modulo a mano';
        });
      }
    }
  }

  void _applica() {
    final b = _bozza!;
    bool usa(CampoBozza c) => !_esclusi.contains(c);
    final lettura = num.tryParse(_letturaCtrl.text.replaceAll(',', '.'));
    Navigator.pop(
      context,
      BozzaEsito(
        trascrizione: b.trascrizione,
        esito: usa(CampoBozza.esito) ? b.esito : null,
        causa: usa(CampoBozza.causa) ? b.causa : null,
        soluzione: usa(CampoBozza.soluzione) ? b.soluzione : null,
        lettura: widget.conLettura && usa(CampoBozza.lettura) ? lettura : null,
        note: usa(CampoBozza.note) ? _noteCtrl.text.trim() : '',
        materiali: usa(CampoBozza.materiali)
            ? b.materiali
                .where((m) => !_materialiEsclusi.contains(m.codice))
                .toList()
            : const [],
        oreLavoro: b.oreLavoro,
        incerti: b.incerti,
      ),
    );
  }

  // ── UI ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_bozza == null ? 'Detta l\'esito' : 'Controlla la bozza'),
        actions: [
          if (_bozza != null)
            TextButton(
              onPressed: () => setState(() => _bozza = null),
              child: const Text('Ridetta'),
            ),
        ],
      ),
      body: SafeArea(
        child: _bozza == null ? _passoDettatura() : _passoRevisione(_bozza!),
      ),
    );
  }

  Widget _messaggioErrore() => _errore == null
      ? const SizedBox.shrink()
      : Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.accentOrange.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
                color: AppColors.accentOrange.withValues(alpha: 0.4)),
          ),
          child: Row(children: [
            const Icon(Icons.info_outline,
                size: 18, color: AppColors.accentOrange),
            const SizedBox(width: 8),
            Expanded(
                child: Text(_errore!, style: AppTextStyles.bodySmall)),
          ]),
        );

  Widget _passoDettatura() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Racconta cosa hai fatto: esito, lettura, materiali usati, '
          'ore di lavoro. Esempio: «Sostituito il contatore, lettura 1250, '
          'un\'ora di lavoro».',
          style: AppTextStyles.bodyMedium,
        ),
        const SizedBox(height: 28),
        Center(
          child: SizedBox(
            width: 132,
            height: 132,
            child: ElevatedButton(
              onPressed: _elaborazione ? null : _toggleDettatura,
              style: ElevatedButton.styleFrom(
                shape: const CircleBorder(),
                backgroundColor: _ascolto ? Colors.red : AppColors.primary,
                foregroundColor: Colors.white,
              ),
              child: Icon(_ascolto ? Icons.stop_rounded : Icons.mic_rounded,
                  size: 64),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: Text(
            _ascolto ? 'Ti ascolto… tocca per fermare' : 'Tocca per dettare',
            style: AppTextStyles.bodySmall,
          ),
        ),
        const SizedBox(height: 24),
        TextField(
          controller: _testoCtrl,
          minLines: 4,
          maxLines: 8,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Testo dettato',
            helperText: 'Puoi correggerlo o scriverlo a mano',
            alignLabelWithHint: true,
          ),
          onChanged: (_) => setState(() {}),
        ),
        _messaggioErrore(),
        const SizedBox(height: 24),
        SizedBox(
          height: 56,
          child: ElevatedButton.icon(
            onPressed: _elaborazione || _testoCtrl.text.trim().isEmpty
                ? null
                : _preparaBozza,
            icon: _elaborazione
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.auto_awesome_rounded),
            label: Text(_elaborazione ? 'Preparo la bozza…' : 'Prepara bozza'),
          ),
        ),
        if (AssistenteService.demo)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text(
              'Modalità dimostrativa: regole fisse, nessuna AI.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.textHint),
            ),
          ),
      ],
    );
  }

  String _etichetta(List<CodeLabel>? catalogo, String code) =>
      catalogo?.where((c) => c.code == code).firstOrNull?.label ?? code;

  Widget _passoRevisione(BozzaEsito b) {
    final cause = ref.watch(causeCodesProvider).valueOrNull;
    final soluzioni = ref.watch(solutionCodesProvider).valueOrNull;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.primarySurface,
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Text(
            'Bozza preparata dall\'assistente. Togli la spunta a ciò che non '
            'va: i campi in arancione sono incerti. Niente viene salvato '
            'finché non convalidi l\'esito dal modulo.',
            style: AppTextStyles.bodySmall,
          ),
        ),
        for (final a in b.avvisi)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              const Icon(Icons.warning_amber_rounded,
                  size: 16, color: AppColors.accentOrange),
              const SizedBox(width: 6),
              Expanded(child: Text(a, style: AppTextStyles.bodySmall)),
            ]),
          ),
        const SizedBox(height: 8),
        if (b.esito != null)
          _proposta(CampoBozza.esito, b, Text(b.esito!.label)),
        if (b.causa != null)
          _proposta(CampoBozza.causa, b, Text(_etichetta(cause, b.causa!))),
        if (b.soluzione != null)
          _proposta(CampoBozza.soluzione, b,
              Text(_etichetta(soluzioni, b.soluzione!))),
        if (widget.conLettura && b.lettura != null)
          _proposta(
            CampoBozza.lettura,
            b,
            TextField(
              controller: _letturaCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(isDense: true),
            ),
          ),
        if (b.materiali.isNotEmpty)
          _proposta(
            CampoBozza.materiali,
            b,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final m in b.materiali)
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: !_materialiEsclusi.contains(m.codice),
                    onChanged: (v) => setState(() => v == true
                        ? _materialiEsclusi.remove(m.codice)
                        : _materialiEsclusi.add(m.codice)),
                    title: Text('${m.codice} · ${m.descrizione}',
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                    subtitle: Text('${m.quantita} ${m.unita}'
                        '${m.magazzino.isEmpty ? '' : ' · magazzino ${m.magazzino}'}'),
                  ),
              ],
            ),
          ),
        if (b.note.isNotEmpty)
          _proposta(
            CampoBozza.note,
            b,
            TextField(
              controller: _noteCtrl,
              minLines: 2,
              maxLines: 5,
              decoration: const InputDecoration(isDense: true),
            ),
          ),
        if (b.oreLavoro != null)
          Card(
            child: ListTile(
              leading: const Icon(Icons.schedule_rounded,
                  color: AppColors.primary),
              title: Text('Ore di lavoro: ${b.oreLavoro}'),
              subtitle: const Text(
                  'Da inserire nella scheda Operazioni (non compilate in '
                  'automatico)'),
            ),
          ),
        const SizedBox(height: 20),
        SizedBox(
          height: 56,
          child: ElevatedButton.icon(
            onPressed: _applica,
            icon: const Icon(Icons.playlist_add_check_rounded),
            label: const Text('Applica al modulo'),
          ),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annulla e compila a mano'),
        ),
      ],
    );
  }

  /// Riga di una proposta: spunta per usarla, bordo arancione se incerta.
  Widget _proposta(CampoBozza campo, BozzaEsito b, Widget valore) {
    final incerto = b.incerti.contains(campo);
    final usato = !_esclusi.contains(campo);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(4, 4, 12, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: incerto ? AppColors.accentOrange : AppColors.border,
          width: incerto ? 1.6 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Checkbox(
              value: usato,
              onChanged: (v) => setState(() =>
                  v == true ? _esclusi.remove(campo) : _esclusi.add(campo)),
            ),
            Expanded(
              child: Text(campo.label, style: AppTextStyles.bodyMedium),
            ),
            if (incerto)
              const WfmChipIncerto(),
          ]),
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Opacity(opacity: usato ? 1 : 0.4, child: valore),
          ),
        ],
      ),
    );
  }
}

/// Etichetta "Da controllare" per i campi incerti.
class WfmChipIncerto extends StatelessWidget {
  const WfmChipIncerto({super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.accentOrange.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Text('Da controllare',
            style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppColors.accentOrange)),
      );
}
