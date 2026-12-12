import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../services/history_service.dart';
import '../theme/sketch_theme.dart';
import '../widgets/sketch_widgets.dart';

/// Saved generation library (Pro feature): lists single saves and grouped
/// Bulk QR batches with multi-select delete, delete all, and direct save/delete.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, this.service});

  final HistoryService? service;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  HistoryService get _service => widget.service ?? HistoryService.instance;

  bool _selecting = false;
  final Set<String> _selected = {};
  final Set<String> _expandedBatches = {};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _service.ensureLoaded();
  }

  Future<void> _deleteAll() async {
    final entries = _service.entries;
    if (entries.isEmpty) return;
    final ok = await _confirm(
      title: 'Delete all history?',
      body: 'Remove all ${entries.length} saved QR ${entries.length == 1 ? 'item' : 'items'} from History?',
      confirmLabel: 'Delete all',
    );
    if (!ok) return;
    setState(() => _busy = true);
    await _service.deleteAll();
    if (!mounted) return;
    setState(() {
      _selecting = false;
      _selected.clear();
      _expandedBatches.clear();
      _busy = false;
    });
    showSketchToast(context, 'History cleared');
  }

  Future<void> _deleteSelected() async {
    if (_selected.isEmpty) return;
    final count = _selected.length;
    final ok = await _confirm(
      title: 'Delete $count selected?',
      body: 'This will permanently remove the selected items from History.',
      confirmLabel: 'Delete ($count)',
    );
    if (!ok) return;
    setState(() => _busy = true);
    await _service.deleteEntries(Set.of(_selected));
    if (!mounted) return;
    setState(() {
      _selected.clear();
      _selecting = false;
      _busy = false;
    });
    showSketchToast(context, 'Deleted $count ${count == 1 ? 'item' : 'items'}');
  }

  Future<void> _deleteOne(HistoryEntry entry) async {
    await _service.deleteEntry(entry.id);
    if (!mounted) return;
    _selected.remove(entry.id);
    showSketchToast(context, 'Deleted ${entry.title}');
  }

  Future<void> _saveEntry(HistoryEntry entry) async {
    setState(() => _busy = true);
    try {
      final msg = await _service.saveEntry(entry);
      if (mounted) showSketchToast(context, msg);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveBatchItem(HistoryOutputItem item) async {
    setState(() => _busy = true);
    try {
      final msg = await _service.saveBatchItem(item);
      if (mounted) showSketchToast(context, msg);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm({
    required String title,
    required String body,
    required String confirmLabel,
  }) async {
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: SketchCard(
            color: SketchColors.paper,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 8),
                Text(body, style: Theme.of(ctx).textTheme.bodyMedium),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    SketchButton(
                      label: 'Cancel',
                      color: Colors.white,
                      compact: true,
                      onPressed: () => Navigator.of(ctx).pop(false),
                    ),
                    const SizedBox(width: 10),
                    SketchButton(
                      label: confirmLabel,
                      color: SketchColors.coral,
                      compact: true,
                      onPressed: () => Navigator.of(ctx).pop(true),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return res ?? false;
  }

  String _formatTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${months[dt.month - 1]} ${dt.day}, $h:$m';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SketchColors.paper,
      body: SketchPaperBackground(
        child: SafeArea(
          child: ListenableBuilder(
            listenable: _service,
            builder: (context, _) {
              final entries = _service.entries;
              final loaded = _service.isLoaded;
              final allSelected = entries.isNotEmpty && _selected.length == entries.length;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SketchButton(
                              label: '',
                              icon: Icons.arrow_back,
                              compact: true,
                              color: Colors.white,
                              tooltip: 'Back to studio',
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                            const SizedBox(width: 10),
                            Text('History', style: Theme.of(context).textTheme.headlineSmall),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: sketchBox(color: SketchColors.yellow, shadow: const Offset(2, 2), radius: 3),
                              child: Text(
                                '${entries.length}',
                                style: SketchFonts.monoStyle.copyWith(fontSize: 12, fontWeight: FontWeight.w800),
                              ),
                            ),
                          ],
                        ),
                        if (entries.isNotEmpty)
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              SketchButton(
                                label: _selecting ? 'Done' : 'Select',
                                icon: _selecting ? Icons.close : Icons.checklist,
                                compact: true,
                                color: _selecting ? SketchColors.yellow : Colors.white,
                                onPressed: () => setState(() {
                                  _selecting = !_selecting;
                                  if (!_selecting) _selected.clear();
                                }),
                              ),
                              if (_selecting) ...[
                                SketchButton(
                                  label: allSelected ? 'Clear' : 'Select all',
                                  compact: true,
                                  color: Colors.white,
                                  onPressed: () => setState(() {
                                    if (allSelected) {
                                      _selected.clear();
                                    } else {
                                      _selected.addAll(entries.map((e) => e.id));
                                    }
                                  }),
                                ),
                                SketchButton(
                                  label: 'Delete (${_selected.length})',
                                  icon: Icons.delete_outline,
                                  compact: true,
                                  color: SketchColors.coral,
                                  onPressed: _selected.isEmpty || _busy ? null : _deleteSelected,
                                ),
                              ] else
                                SketchButton(
                                  label: 'Delete all',
                                  icon: Icons.delete_sweep_outlined,
                                  compact: true,
                                  color: SketchColors.coral,
                                  onPressed: _busy ? null : _deleteAll,
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: !loaded
                        ? const Center(child: CircularProgressIndicator())
                        : entries.isEmpty
                            ? Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 420),
                                    child: SketchCard(
                                      color: Colors.white,
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.history, size: 40, color: SketchColors.inkSoft),
                                          const SizedBox(height: 10),
                                          Text('No saved QR exports yet', style: Theme.of(context).textTheme.titleMedium),
                                          const SizedBox(height: 6),
                                          Text(
                                            'Export a QR code or create a Bulk QR batch and your saved items will appear here cleanly.',
                                            textAlign: TextAlign.center,
                                            style: Theme.of(context).textTheme.bodySmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              )
                            : Align(
                                alignment: Alignment.topCenter,
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 820),
                                  child: ListView.builder(
                                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                                    itemCount: entries.length,
                                    itemBuilder: (context, idx) {
                                      final entry = entries[idx];
                                      final checked = _selected.contains(entry.id);
                                      final expanded = _expandedBatches.contains(entry.id);
                                      return RepaintBoundary(
                                        key: ValueKey(entry.id),
                                        child: Padding(
                                          padding: const EdgeInsets.only(bottom: 12),
                                          child: _HistoryEntryCard(
                                            entry: entry,
                                            selecting: _selecting,
                                            checked: checked,
                                            expanded: expanded,
                                            busy: _busy,
                                            timeLabel: _formatTime(entry.createdAt),
                                            loadThumb: _service.loadThumb,
                                            onToggleCheck: () => setState(() {
                                              if (checked) {
                                                _selected.remove(entry.id);
                                              } else {
                                                _selected.add(entry.id);
                                              }
                                            }),
                                            onToggleExpand: () => setState(() {
                                              if (expanded) {
                                                _expandedBatches.remove(entry.id);
                                              } else {
                                                _expandedBatches.add(entry.id);
                                              }
                                            }),
                                            onSave: () => _saveEntry(entry),
                                            onDelete: () => _deleteOne(entry),
                                            onSaveItem: _saveBatchItem,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _HistoryEntryCard extends StatelessWidget {
  const _HistoryEntryCard({
    required this.entry,
    required this.selecting,
    required this.checked,
    required this.expanded,
    required this.busy,
    required this.timeLabel,
    required this.loadThumb,
    required this.onToggleCheck,
    required this.onToggleExpand,
    required this.onSave,
    required this.onDelete,
    required this.onSaveItem,
  });

  final HistoryEntry entry;
  final bool selecting;
  final bool checked;
  final bool expanded;
  final bool busy;
  final String timeLabel;
  final Future<Uint8List?> Function(HistoryOutputItem item) loadThumb;
  final VoidCallback onToggleCheck;
  final VoidCallback onToggleExpand;
  final VoidCallback onSave;
  final VoidCallback onDelete;
  final ValueChanged<HistoryOutputItem> onSaveItem;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final lead = entry.items.isNotEmpty ? entry.items.first : null;

    return GestureDetector(
      onTap: selecting ? onToggleCheck : (entry.isBatch ? onToggleExpand : null),
      child: SketchCard(
        color: checked ? SketchColors.yellow.withValues(alpha: 0.35) : Colors.white,
        padding: const EdgeInsets.all(12),
        doubleRule: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (selecting) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: sketchBox(
                        color: checked ? SketchColors.ink : Colors.white,
                        shadow: Offset.zero,
                        radius: 4,
                      ),
                      child: checked
                          ? const Icon(Icons.check, size: 16, color: SketchColors.yellow)
                          : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                if (lead != null) ...[
                  _ThumbBox(item: lead, size: 64, loadThumb: loadThumb),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.title,
                        style: theme.titleMedium,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: sketchBox(
                              color: entry.isBatch ? SketchColors.cyan : SketchColors.paperDeep,
                              shadow: Offset.zero,
                              border: 1.2,
                              radius: 3,
                            ),
                            child: Text(
                              entry.isBatch
                                  ? 'BATCH · ${entry.items.length} CODES'
                                  : entry.contentTypeLabel.toUpperCase(),
                              style: SketchFonts.monoStyle.copyWith(fontSize: 10.5, fontWeight: FontWeight.w800),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: sketchBox(
                              color: Colors.white,
                              shadow: Offset.zero,
                              border: 1.2,
                              radius: 3,
                            ),
                            child: Text(
                              entry.isBatch
                                  ? '${entry.contentTypeLabel.toUpperCase()} · ${entry.format.label}'
                                  : entry.format.label,
                              style: SketchFonts.monoStyle.copyWith(fontSize: 10.5, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        entry.isBatch
                            ? '${entry.items.length} items · $timeLabel'
                            : '${lead?.summary ?? ''} · $timeLabel',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.bodySmall!.copyWith(color: SketchColors.inkSoft),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (!selecting) ...[
              const SizedBox(height: 10),
              const Divider(height: 1, thickness: 1, color: SketchColors.inkFaint),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  if (entry.isBatch)
                    SketchButton(
                      label: expanded ? 'Hide items' : 'View items',
                      icon: expanded ? Icons.expand_less : Icons.expand_more,
                      compact: true,
                      color: SketchColors.paper,
                      onPressed: onToggleExpand,
                    ),
                  SketchButton(
                    label: 'Save',
                    icon: Icons.download_outlined,
                    compact: true,
                    onPressed: busy ? null : onSave,
                  ),
                  SketchButton(
                    label: 'Delete',
                    icon: Icons.delete_outline,
                    compact: true,
                    color: Colors.white,
                    tooltip: 'Delete ${entry.title}',
                    onPressed: busy ? null : onDelete,
                  ),
                ],
              ),
            ],
            if (entry.isBatch && expanded) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: SketchColors.paper,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: SketchColors.inkFaint),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < entry.items.length; i++) ...[
                      if (i > 0) const SizedBox(height: 8),
                      Row(
                        children: [
                          _ThumbBox(item: entry.items[i], size: 40, loadThumb: loadThumb),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(entry.items[i].fileName, style: theme.labelLarge!.copyWith(fontSize: 12.5)),
                                if (entry.items[i].summary.isNotEmpty)
                                  Text(
                                    entry.items[i].summary,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.bodySmall!.copyWith(fontSize: 11, color: SketchColors.inkSoft),
                                  ),
                              ],
                            ),
                          ),
                          SketchButton(
                            label: 'Save',
                            icon: Icons.save_alt,
                            compact: true,
                            color: Colors.white,
                            onPressed: busy ? null : () => onSaveItem(entry.items[i]),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ThumbBox extends StatefulWidget {
  const _ThumbBox({
    required this.item,
    required this.size,
    required this.loadThumb,
  });

  final HistoryOutputItem item;
  final double size;
  final Future<Uint8List?> Function(HistoryOutputItem item) loadThumb;

  @override
  State<_ThumbBox> createState() => _ThumbBoxState();
}

class _ThumbBoxState extends State<_ThumbBox> {
  late Future<Uint8List?> _future = widget.loadThumb(widget.item);

  @override
  void didUpdateWidget(_ThumbBox old) {
    super.didUpdateWidget(old);
    if (old.item.thumbPath != widget.item.thumbPath) {
      _future = widget.loadThumb(widget.item);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: widget.size,
      height: widget.size,
      padding: const EdgeInsets.all(3),
      decoration: sketchBox(color: SketchColors.paperDeep, shadow: const Offset(2, 2), border: 1.3, radius: 4),
      child: FutureBuilder<Uint8List?>(
        future: _future,
        builder: (context, snap) {
          final bytes = snap.data;
          if (bytes == null) {
            return const Center(child: Icon(Icons.qr_code_2, size: 22, color: SketchColors.inkSoft));
          }
          return Image.memory(
            bytes,
            fit: BoxFit.contain,
            cacheWidth: (widget.size * 2).round(),
            gaplessPlayback: true,
          );
        },
      ),
    );
  }
}
