// Acquisizione firma cliente — CustomPainter a schermo intero.
// Esporta il tracciato in PNG (fondo bianco) nella cartella documenti dell'app
// e ritorna il percorso del file via context.pop(String); null = annullata.
// Il chiamante lo registra come allegato di tipo FIRMA.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';

class SignatureScreen extends StatefulWidget {
  const SignatureScreen({super.key});

  @override
  State<SignatureScreen> createState() => _SignatureScreenState();
}

class _SignatureScreenState extends State<SignatureScreen> {
  final List<List<Offset>> _strokes = [];

  bool get _hasSignature => _strokes.any((s) => s.length > 1);

  void _startStroke(Offset p) => setState(() => _strokes.add([p]));
  void _appendPoint(Offset p) => setState(() => _strokes.last.add(p));
  void _clear() => setState(() => _strokes.clear());
  bool _saving = false;

  Future<void> _conferma() async {
    final size = _areaKey.currentContext?.size;
    if (size == null) return;
    setState(() => _saving = true);
    try {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
      _SignaturePainter(_strokes).paint(canvas, size);
      final image = await recorder
          .endRecording()
          .toImage(size.width.ceil(), size.height.ceil());
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) throw StateError('PNG vuoto');
      final dir = await getApplicationDocumentsDirectory();
      final file = File(
          '${dir.path}${Platform.pathSeparator}firma_${DateTime.now().millisecondsSinceEpoch}.png');
      await file.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
      if (!mounted) return;
      context.pop(file.path);
    } catch (e) {
      debugPrint('[firma] salvataggio: $e');
      if (mounted) {
        setState(() => _saving = false);
        showSapToast(context, 'Errore salvataggio firma', isError: true);
      }
    }
  }

  final _areaKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Firma cliente'),
        actions: [
          IconButton(
            tooltip: 'Cancella',
            icon: const Icon(Icons.delete_outline),
            onPressed: _clear,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Container(
              margin: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: GestureDetector(
                  key: _areaKey,
                  onPanStart: (d) => _startStroke(d.localPosition),
                  onPanUpdate: (d) => _appendPoint(d.localPosition),
                  child: CustomPaint(
                    painter: _SignaturePainter(_strokes),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => context.pop(),
                      child: const Text('Annulla'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _hasSignature && !_saving ? _conferma : null,
                      icon: const Icon(Icons.check),
                      label: const Text('Conferma'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SignaturePainter extends CustomPainter {
  final List<List<Offset>> strokes;
  _SignaturePainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.textPrimary
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final stroke in strokes) {
      for (var i = 0; i < stroke.length - 1; i++) {
        canvas.drawLine(stroke[i], stroke[i + 1], paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter old) => true;
}
