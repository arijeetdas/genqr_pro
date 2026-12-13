import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../engine/qr_art_painter.dart';
import '../engine/qr_exporter.dart';
import '../engine/qr_matrix_service.dart';
import '../engine/qr_scan_verifier.dart';
import '../models/qr_design_config.dart';
import '../services/history_service.dart';
import '../theme/sketch_theme.dart';
import '../widgets/sketch_widgets.dart';

/// 4-step Pro workflow for generating, customising, reviewing in a grid,
/// and saving a named batch of QR codes (`<Given-Name>-<number>`).
class BulkQrScreen extends StatefulWidget {
  const BulkQrScreen({super.key, this.history});

  final HistoryService? history;

  @override
  State<BulkQrScreen> createState() => _BulkQrScreenState();
}

class _BulkQrScreenState extends State<BulkQrScreen> {
  HistoryService get _history => widget.history ?? HistoryService.instance;

  int _step = 0; // 0: setup, 1: details, 2: shared style, 3: grid & export
  int _count = 4;
  QrContentType _contentType = QrContentType.url;

  List<QrContent> _contents = [];
  QrDesignConfig _sharedStyle = const QrDesignConfig();
  List<QrDesignConfig> _configs = [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _syncContentsList();
  }

  QrContent _defaultContent(QrContentType type, int index) {
    final n = index + 1;
    switch (type) {
      case QrContentType.url:
        return QrContent(type: type, url: 'https://genqr.pro/$n');
      case QrContentType.text:
        return QrContent(type: type, text: 'Item #$n');
      case QrContentType.wifi:
        return QrContent(type: type, wifiSsid: 'Guest-WiFi-$n', wifiPassword: '');
      case QrContentType.email:
        return QrContent(type: type, emailTo: 'team$n@example.com');
      case QrContentType.phone:
        return QrContent(type: type, phone: '+91 90000 0000$n');
      case QrContentType.upi:
        return QrContent(type: type, upiId: 'shop$n@upi', upiPayeeName: 'Counter $n');
      case QrContentType.sms:
        return QrContent(type: type, smsNumber: '+91 90000 0000$n', smsMessage: 'Hi #$n');
      case QrContentType.vcard:
        return QrContent(type: type, vcFirstName: 'Guest', vcLastName: '$n');
      case QrContentType.others:
        return QrContent(type: type, rawBytes: Uint8List.fromList(utf8.encode('RAW-$n')));
    }
  }

  void _syncContentsList() {
    final next = <QrContent>[];
    for (var i = 0; i < _count; i++) {
      if (i < _contents.length && _contents[i].type == _contentType) {
        next.add(_contents[i]);
      } else {
        next.add(_defaultContent(_contentType, i));
      }
    }
    _contents = next;
  }

  void _proceedFromSetup() {
    _syncContentsList();
    setState(() => _step = 1);
  }

  void _proceedFromDetails() {
    for (var i = 0; i < _contents.length; i++) {
      if (!_contents[i].hasPayload) {
        showSketchToast(context, 'Please fill details for QR #${i + 1}', error: true);
        return;
      }
    }
    _sharedStyle = _sharedStyle.copyWith(
      content: _contents.first,
      ecc: _contentType == QrContentType.upi ? QrEcc.high : _sharedStyle.ecc,
    );
    setState(() => _step = 2);
  }

  void _proceedFromStyle() {
    _configs = [
      for (var i = 0; i < _contents.length; i++) _sharedStyle.copyWith(content: _contents[i]),
    ];
    setState(() => _step = 3);
  }

  QrMatrix? _tryEncode(QrDesignConfig cfg) {
    if (!cfg.content.hasPayload) return null;
    try {
      return cfg.content.encodeMatrix(cfg.effectiveEcc(hasImage: false));
    } on QrEncodeException {
      return null;
    }
  }

  Future<void> _showFirstPreviewPopup() async {
    if (_contents.isEmpty) return;
    final cfg = _sharedStyle.copyWith(content: _contents.first);
    final mtx = _tryEncode(cfg);
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: SketchCard(
            color: SketchColors.paper,
            title: 'Preview · QR #1',
            trailing: IconButton(
              onPressed: () => Navigator.of(ctx).pop(),
              icon: const Icon(Icons.close, size: 18),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AspectRatio(
                  aspectRatio: QrArtRenderer.aspectRatioFor(cfg),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: sketchBox(color: Colors.white, shadow: const Offset(2, 2), radius: 4),
                    child: CustomPaint(
                      painter: QrArtPainter(config: cfg, matrix: mtx, message: 'Fill QR #1 info'),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  _contents.first.displaySummary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _editGridItem(int index) async {
    var draft = _configs[index];
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final mtx = _tryEncode(draft);
          return Dialog(
            backgroundColor: Colors.transparent,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520, maxHeight: 680),
              child: SketchCard(
                color: SketchColors.paper,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SketchSectionLabel('Edit QR #${index + 1}'),
                    const SizedBox(height: 10),
                    Flexible(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                              child: SizedBox(
                                width: 150,
                                child: AspectRatio(
                                  aspectRatio: QrArtRenderer.aspectRatioFor(draft),
                                  child: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: sketchBox(color: Colors.white, shadow: const Offset(2, 2), radius: 4),
                                    child: CustomPaint(
                                      painter: QrArtPainter(config: draft, matrix: mtx),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text('INFORMATION', style: Theme.of(ctx).textTheme.labelMedium),
                            const SizedBox(height: 8),
                            _BatchContentFields(
                              content: draft.content,
                              index: index,
                              onChanged: (next) => setModalState(() {
                                draft = draft.copyWith(content: next);
                              }),
                            ),
                            const SizedBox(height: 12),
                            Text('STYLE FOR #${index + 1}', style: Theme.of(ctx).textTheme.labelMedium),
                            const SizedBox(height: 8),
                            _BatchStyleControls(
                              config: draft,
                              onChanged: (next) => setModalState(() => draft = next),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        SketchButton(
                          label: 'Cancel',
                          color: Colors.white,
                          compact: true,
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                        const SizedBox(width: 10),
                        SketchButton(
                          label: 'Save #${index + 1}',
                          icon: Icons.check,
                          compact: true,
                          onPressed: () {
                            if (!draft.content.hasPayload) {
                              showSketchToast(ctx, 'Content cannot be empty', error: true);
                              return;
                            }
                            setState(() {
                              _configs[index] = draft;
                              _contents[index] = draft.content;
                            });
                            Navigator.of(ctx).pop();
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _exportBatch() async {
    final result = await showDialog<({String name, bool check})>(
      context: context,
      builder: (ctx) => _BatchSaveNameDialog(count: _configs.length),
    );
    if (result == null || !mounted) return;

    setState(() => _busy = true);
    try {
      final batchBase = result.name;
      final exported = <({QrExportFile file, QrDesignConfig config, QrMatrix matrix})>[];
      var optimisedCount = 0;

      for (var i = 0; i < _configs.length; i++) {
        var cfg = _configs[i];
        if (result.check) {
          final v = await QrScanVerifier.verify(cfg);
          if (!v.matched) {
            final opt = await QrScanVerifier.optimize(config: cfg);
            if (opt.succeeded) {
              cfg = opt.config;
              _configs[i] = cfg;
              optimisedCount++;
            }
          }
        }
        final mtx = _tryEncode(cfg);
        if (mtx == null) continue;
        final file = await QrExporter.export(
          config: cfg,
          matrix: mtx,
          fileName: '$batchBase-${i + 1}',
        );
        exported.add((file: file, config: cfg, matrix: mtx));
      }

      if (exported.isEmpty) {
        if (mounted) showSketchToast(context, 'No valid QR codes to export.', error: true);
        return;
      }

      await _history.recordBatch(
        batchName: batchBase,
        format: _sharedStyle.exportFormat,
        contentTypeLabel: _contentType.label,
        items: exported,
      );
      final saveMsg = await QrExporter.saveOrShareMultiple([for (final e in exported) e.file]);
      if (mounted) {
        final suffix = optimisedCount > 0 ? ' ($optimisedCount auto-optimised)' : '';
        showSketchToast(context, '$saveMsg$suffix');
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) showSketchToast(context, 'Batch export failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const stepTitles = ['1. Setup', '2. Details', '3. Style', '4. Grid'];
    return Scaffold(
      backgroundColor: SketchColors.paper,
      body: SketchPaperBackground(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    SketchButton(
                      label: '',
                      icon: Icons.arrow_back,
                      compact: true,
                      color: Colors.white,
                      tooltip: _step == 0 ? 'Close' : 'Previous step',
                      onPressed: _busy
                          ? null
                          : () {
                              if (_step > 0) {
                                setState(() => _step--);
                              } else {
                                Navigator.of(context).pop();
                              }
                            },
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Row(
                        children: [
                          Text('Bulk QR', style: Theme.of(context).textTheme.headlineSmall),
                          const SizedBox(width: 8),
                          const ProStamp(label: 'BATCH'),
                        ],
                      ),
                    ),
                    Text(
                      stepTitles[_step],
                      style: SketchFonts.monoStyle.copyWith(fontSize: 12, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    for (var i = 0; i < 4; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(
                        child: Container(
                          height: 6,
                          decoration: BoxDecoration(
                            color: i <= _step ? SketchColors.cyan : SketchColors.paperDeep,
                            border: Border.all(color: SketchColors.ink, width: 1.2),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: switch (_step) {
                  0 => _buildSetup(),
                  1 => _buildDetails(),
                  2 => _buildSharedStyle(),
                  _ => _buildGrid(),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSetup() {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            SketchCard(
              title: 'How many QR codes?',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      SketchButton(
                        label: '',
                        icon: Icons.remove,
                        compact: true,
                        color: Colors.white,
                        tooltip: 'Decrease count',
                        onPressed: _count > 2 ? () => setState(() => _count--) : null,
                      ),
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        decoration: sketchBox(color: SketchColors.yellow, shadow: const Offset(2, 2)),
                        child: Text(
                          '$_count QRs',
                          style: SketchFonts.monoStyle.copyWith(fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(width: 12),
                      SketchButton(
                        label: '',
                        icon: Icons.add,
                        compact: true,
                        color: Colors.white,
                        tooltip: 'Increase count',
                        onPressed: _count < 50 ? () => setState(() => _count++) : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SketchChoiceChips<int>(
                    options: const [3, 5, 10, 20],
                    selected: _count,
                    labelOf: (n) => '$n codes',
                    onSelected: (n) => setState(() => _count = n),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SketchCard(
              title: 'Content type for this batch',
              child: SketchChoiceChips<QrContentType>(
                options: QrContentType.values,
                selected: _contentType,
                labelOf: (t) => t.label,
                onSelected: (t) => setState(() => _contentType = t),
              ),
            ),
            const SizedBox(height: 20),
            Align(
              alignment: Alignment.centerRight,
              child: SketchButton(
                label: 'Next: Enter details',
                icon: Icons.arrow_forward,
                onPressed: _proceedFromSetup,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetails() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Enter info for $_count ${_contentType.label} QR codes',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              SketchButton(
                label: 'Preview #1',
                icon: Icons.visibility_outlined,
                compact: true,
                color: SketchColors.cyan,
                onPressed: _showFirstPreviewPopup,
              ),
            ],
          ),
        ),
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                itemCount: _contents.length,
                itemBuilder: (ctx, i) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: SketchCard(
                    color: Colors.white,
                    doubleRule: false,
                    padding: const EdgeInsets.all(14),
                    title: 'QR #${i + 1}',
                    child: _BatchContentFields(
                      content: _contents[i],
                      index: i,
                      onChanged: (next) => _contents[i] = next,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              SketchButton(
                label: 'Next: Style all',
                icon: Icons.palette_outlined,
                onPressed: _proceedFromDetails,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSharedStyle() {
    final previewCfg = _sharedStyle.copyWith(content: _contents.first);
    final previewMtx = _tryEncode(previewCfg);
    return Column(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                children: [
                  SketchCard(
                    color: Colors.white,
                    doubleRule: false,
                    title: 'Style applied to all $_count codes',
                    child: Row(
                      children: [
                        SizedBox(
                          width: 112,
                          child: AspectRatio(
                            aspectRatio: QrArtRenderer.aspectRatioFor(previewCfg),
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: sketchBox(color: SketchColors.paperDeep, shadow: const Offset(2, 2), radius: 4),
                              child: CustomPaint(painter: QrArtPainter(config: previewCfg, matrix: previewMtx)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            'This customisation applies across every QR code in the batch. On the next screen you can tap any individual QR to tweak its info or style.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  SketchCard(
                    title: 'Batch customisation',
                    child: _BatchStyleControls(
                      config: _sharedStyle,
                      onChanged: (next) => setState(() => _sharedStyle = next),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              SketchButton(
                label: 'Next: Review grid',
                icon: Icons.grid_view,
                onPressed: _proceedFromStyle,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildGrid() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Tap any QR card to change its info or style',
                  style: Theme.of(context).textTheme.bodySmall!.copyWith(color: SketchColors.inkSoft),
                ),
              ),
              SketchButton(
                label: 'Save batch',
                icon: Icons.download,
                busy: _busy,
                onPressed: _exportBatch,
              ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              final cols = (box.maxWidth / 200).floor().clamp(2, 5);
              return GridView.builder(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.78,
                ),
                itemCount: _configs.length,
                itemBuilder: (context, i) {
                  final cfg = _configs[i];
                  final mtx = _tryEncode(cfg);
                  return RepaintBoundary(
                    child: InkWell(
                      onTap: () => _editGridItem(i),
                      child: SketchCard(
                        color: Colors.white,
                        padding: const EdgeInsets.all(10),
                        doubleRule: false,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: sketchBox(color: SketchColors.yellow, shadow: Offset.zero, border: 1.2, radius: 3),
                                  child: Text(
                                    '#${i + 1}',
                                    style: SketchFonts.monoStyle.copyWith(fontSize: 11, fontWeight: FontWeight.w800),
                                  ),
                                ),
                                const Icon(Icons.edit_outlined, size: 15, color: SketchColors.inkSoft),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Expanded(
                              child: Center(
                                child: AspectRatio(
                                  aspectRatio: QrArtRenderer.aspectRatioFor(cfg),
                                  child: CustomPaint(
                                    painter: QrArtPainter(config: cfg, matrix: mtx),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              cfg.content.displaySummary,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall!.copyWith(fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _BatchContentFields extends StatefulWidget {
  const _BatchContentFields({
    required this.content,
    required this.index,
    required this.onChanged,
  });

  final QrContent content;
  final int index;
  final ValueChanged<QrContent> onChanged;

  @override
  State<_BatchContentFields> createState() => _BatchContentFieldsState();
}

class _BatchContentFieldsState extends State<_BatchContentFields> {
  final Map<String, TextEditingController> _controllers = {};

  TextEditingController _tc(String key, String value) {
    final existing = _controllers[key];
    if (existing != null) {
      if (existing.text != value && key.endsWith('_${widget.content.type.name}')) {
        // Keep user cursor intact during active edits; external changes sync on key switch.
      }
      return existing;
    }
    return _controllers[key] = TextEditingController(text: value);
  }

  @override
  void didUpdateWidget(_BatchContentFields old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index || old.content.type != widget.content.type) {
      for (final c in _controllers.values) {
        c.dispose();
      }
      _controllers.clear();
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _tf(
    String key,
    String label,
    String val,
    QrContent Function(QrContent c, String v) apply, {
    TextInputType? keyboard,
  }) =>
      SketchTextField(
        controller: _tc('${widget.index}_$key', val),
        label: label,
        keyboardType: keyboard,
        onChanged: (v) => widget.onChanged(apply(widget.content, v)),
      );

  @override
  Widget build(BuildContext context) {
    final q = widget.content;
    switch (q.type) {
      case QrContentType.url:
        return _tf('url', 'Website URL', q.url, (c, v) => c.copyWith(url: v), keyboard: TextInputType.url);
      case QrContentType.text:
        return _tf('text', 'Plain text', q.text, (c, v) => c.copyWith(text: v));
      case QrContentType.wifi:
        return Column(
          children: [
            _tf('ssid', 'Network name (SSID)', q.wifiSsid, (c, v) => c.copyWith(wifiSsid: v)),
            const SizedBox(height: 8),
            _tf('pass', 'Password', q.wifiPassword, (c, v) => c.copyWith(wifiPassword: v)),
          ],
        );
      case QrContentType.email:
        return Column(
          children: [
            _tf('email', 'Email address', q.emailTo, (c, v) => c.copyWith(emailTo: v), keyboard: TextInputType.emailAddress),
            const SizedBox(height: 8),
            _tf('sub', 'Subject (optional)', q.emailSubject, (c, v) => c.copyWith(emailSubject: v)),
          ],
        );
      case QrContentType.phone:
        return _tf('phone', 'Phone number', q.phone, (c, v) => c.copyWith(phone: v), keyboard: TextInputType.phone);
      case QrContentType.upi:
        return Column(
          children: [
            _tf('pa', 'UPI ID (pa)', q.upiId, (c, v) => c.copyWith(upiId: v)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: _tf('pn', 'Payee name', q.upiPayeeName, (c, v) => c.copyWith(upiPayeeName: v))),
                const SizedBox(width: 8),
                SizedBox(
                  width: 110,
                  child: _tf('am', 'Amount ₹', q.upiAmount, (c, v) => c.copyWith(upiAmount: v), keyboard: TextInputType.number),
                ),
              ],
            ),
          ],
        );
      case QrContentType.sms:
        return Column(
          children: [
            _tf('sms_n', 'Phone number', q.smsNumber, (c, v) => c.copyWith(smsNumber: v), keyboard: TextInputType.phone),
            const SizedBox(height: 8),
            _tf('sms_m', 'Message', q.smsMessage, (c, v) => c.copyWith(smsMessage: v)),
          ],
        );
      case QrContentType.vcard:
        return Column(
          children: [
            Row(
              children: [
                Expanded(child: _tf('fn', 'First name', q.vcFirstName, (c, v) => c.copyWith(vcFirstName: v))),
                const SizedBox(width: 8),
                Expanded(child: _tf('ln', 'Last name', q.vcLastName, (c, v) => c.copyWith(vcLastName: v))),
              ],
            ),
            const SizedBox(height: 8),
            _tf('vp', 'Phone', q.vcPhone, (c, v) => c.copyWith(vcPhone: v), keyboard: TextInputType.phone),
          ],
        );
      case QrContentType.others:
        return Text(
          q.hasRawBytes
              ? 'Raw binary payload (${q.rawBytes!.length} B): ${q.encode()}'
              : 'Raw payload',
          style: SketchFonts.monoStyle.copyWith(fontSize: 12),
        );
    }
  }
}

class _BatchStyleControls extends StatelessWidget {
  const _BatchStyleControls({required this.config, required this.onChanged});

  final QrDesignConfig config;
  final ValueChanged<QrDesignConfig> onChanged;

  @override
  Widget build(BuildContext context) {
    final labelStyle = Theme.of(context).textTheme.labelMedium;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Presets', style: labelStyle),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in QrPreset.all)
              GestureDetector(
                onTap: () => onChanged(p.apply(config, hasImage: false)),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: sketchBox(color: Colors.white, shadow: const Offset(2, 2), radius: 4),
                  child: Text(p.name, style: SketchFonts.monoStyle.copyWith(fontSize: 11.5, fontWeight: FontWeight.w700)),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text('Modules', style: labelStyle),
        const SizedBox(height: 6),
        SketchChoiceChips<ModuleShape>(
          options: ModuleShape.values,
          selected: config.moduleShape,
          labelOf: (s) => s.label,
          onSelected: (s) => onChanged(config.copyWith(moduleShape: s)),
        ),
        const SizedBox(height: 10),
        Text('Eye style', style: labelStyle),
        const SizedBox(height: 6),
        SketchChoiceChips<EyeShape>(
          options: EyeShape.values,
          selected: config.eyeFrameShape,
          labelOf: (s) => s.label,
          onSelected: (s) => onChanged(config.copyWith(eyeFrameShape: s, eyePupilShape: s)),
        ),
        const SizedBox(height: 10),
        Text('Ink colour', style: labelStyle),
        const SizedBox(height: 6),
        SketchColorSwatches(
          value: config.moduleFill.primary,
          onChanged: (col) => onChanged(
            config.copyWith(
              moduleFill: QrFill.solid(col),
              eyeFrameFill: QrFill.solid(col),
              eyePupilFill: QrFill.solid(col),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text('Background colour', style: labelStyle),
        const SizedBox(height: 6),
        SketchColorSwatches(
          value: config.backgroundColor,
          onChanged: (col) => onChanged(
            config.copyWith(
              backgroundColor: col,
              backgroundMode: BackgroundMode.color,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text('Export frame', style: labelStyle),
        const SizedBox(height: 6),
        SketchChoiceChips<QrFrameStyle>(
          options: QrFrameStyle.values,
          selected: config.frameStyle,
          labelOf: (s) => s.label,
          onSelected: (s) => onChanged(config.copyWith(frameStyle: s)),
        ),
        const SizedBox(height: 10),
        Text('Format & size', style: labelStyle),
        const SizedBox(height: 6),
        SketchChoiceChips<ExportFormat>(
          options: ExportFormat.values,
          selected: config.exportFormat,
          labelOf: (f) => f.label,
          onSelected: (f) => onChanged(config.copyWith(exportFormat: f)),
        ),
        const SizedBox(height: 8),
        SketchChoiceChips<int>(
          options: const [512, 1024, 2048, 4096],
          selected: config.exportSize,
          labelOf: (s) => '$s px',
          onSelected: (s) => onChanged(config.copyWith(exportSize: s)),
        ),
        if (config.content.type == QrContentType.upi) ...[
          const SizedBox(height: 8),
          SketchToggle(
            label: 'Payment Card / Standee Label',
            value: config.upiStandeeLabel,
            onChanged: (v) => onChanged(config.copyWith(upiStandeeLabel: v)),
          ),
        ],
        if (config.content.type == QrContentType.wifi) ...[
          const SizedBox(height: 8),
          SketchToggle(
            label: 'Show Wi-Fi Name (SSID)',
            value: config.wifiLabel,
            onChanged: (v) => onChanged(config.copyWith(wifiLabel: v)),
          ),
        ],
      ],
    );
  }
}

class _BatchSaveNameDialog extends StatefulWidget {
  const _BatchSaveNameDialog({required this.count});
  final int count;

  @override
  State<_BatchSaveNameDialog> createState() => _BatchSaveNameDialogState();
}

class _BatchSaveNameDialogState extends State<_BatchSaveNameDialog> {
  late final TextEditingController _nameCtrl = TextEditingController(
    text: QrExporter.randomName(prefix: 'GenQR-Batch'),
  );
  bool _verifyBeforeSave = true;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SketchCard(
          color: SketchColors.paper,
          title: 'Name this batch',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Each QR image will be named <Given-Name>-<number> and saved together as one batch in History.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: SketchTextField(
                      controller: _nameCtrl,
                      label: 'Batch name',
                      hint: 'Event-Passes',
                      icon: Icons.drive_file_rename_outline,
                    ),
                  ),
                  const SizedBox(width: 8),
                  SketchButton(
                    label: 'Random',
                    icon: Icons.shuffle,
                    compact: true,
                    color: SketchColors.cyan,
                    onPressed: () {
                      _nameCtrl.text = QrExporter.randomName(prefix: 'GenQR-Batch');
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SketchToggle(
                label: 'Check scan safety & optimise',
                subtitle: 'Verify each QR decodes cleanly before saving',
                value: _verifyBeforeSave,
                onChanged: (v) => setState(() => _verifyBeforeSave = v),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  SketchButton(
                    label: 'Cancel',
                    color: Colors.white,
                    compact: true,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 10),
                  SketchButton(
                    label: 'Save (${widget.count})',
                    icon: Icons.download,
                    compact: true,
                    onPressed: () => Navigator.of(context).pop((
                      name: QrExporter.sanitizeBaseName(_nameCtrl.text, fallback: 'GenQR-Batch'),
                      check: _verifyBeforeSave,
                    )),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
