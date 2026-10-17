import 'dart:async';

import 'package:continuous_qr_scanner/analytics/analytics_controller.dart';
import 'package:continuous_qr_scanner/analytics/analytics_scope.dart';
import 'package:continuous_qr_scanner/analytics/analytics_service.dart';
import 'package:continuous_qr_scanner/error_reporting.dart';
import 'package:continuous_qr_scanner/scan_history_csv_exporter.dart';
import 'package:continuous_qr_scanner/scan_history_repository.dart';
import 'package:continuous_qr_scanner/url_preview_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class ScanHistoryPageScreen extends StatefulWidget {
  const ScanHistoryPageScreen({super.key, required this.repository});

  final ScanHistoryRepository repository;

  @override
  State<ScanHistoryPageScreen> createState() => _ScanHistoryPageScreenState();
}

class _ScanHistoryPageScreenState extends State<ScanHistoryPageScreen> {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  final List<ScanRecord> _records = [];
  StreamSubscription<ScanRecord>? _updatedRecordsSubscription;
  Timer? _searchDebounce;
  String _search = '';
  Object? _error;
  bool _loading = false;
  bool _exporting = false;
  bool _erasing = false;
  bool _hasMore = true;
  int _queryGeneration = 0;
  AnalyticsController? _analytics;
  bool _recordedOpen = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _analytics = AnalyticsScope.maybeOf(context);
    if (!_recordedOpen) {
      _recordedOpen = true;
      unawaited(_analytics?.track(AnalyticsEvent.historyOpened));
    }
  }

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _searchController.addListener(_onSearchChanged);
    _updatedRecordsSubscription = widget.repository.updatedRecords.listen((
      updated,
    ) {
      final index = _records.indexWhere((record) => record.id == updated.id);
      if (index >= 0 && mounted) {
        setState(() => _records[index] = updated);
      }
    });
    _loadNextPage();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    unawaited(_updatedRecordsSubscription?.cancel());
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.extentAfter < 400) {
      _loadNextPage();
    }
  }

  void _onSearchChanged() {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      final search = _searchController.text.trim();
      if (search == _search) return;
      if (search.isNotEmpty) {
        unawaited(_analytics?.track(AnalyticsEvent.historySearchUsed));
      }
      setState(() {
        _search = search;
        _records.clear();
        _hasMore = true;
        _loading = false;
        _error = null;
        _queryGeneration++;
      });
      if (_scrollController.hasClients) _scrollController.jumpTo(0);
      _loadNextPage();
    });
  }

  Future<void> _loadNextPage() async {
    if (_loading || _erasing || !_hasMore || _error != null) return;
    final generation = _queryGeneration;
    final after = _records.isEmpty ? null : _records.last;
    setState(() => _loading = true);
    try {
      final page = await widget.repository.page(search: _search, after: after);
      if (!mounted || generation != _queryGeneration) return;
      setState(() {
        _records.addAll(page.records);
        _hasMore = page.hasMore;
        _loading = false;
      });
      // A short page may not fill the viewport, so continue until it does.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            _scrollController.hasClients &&
            _scrollController.position.extentAfter < 400) {
          _loadNextPage();
        }
      });
    } catch (error) {
      if (!mounted || generation != _queryGeneration) return;
      setState(() {
        _loading = false;
        _error = error;
      });
    }
  }

  Future<void> _onItemAction(String action, ScanRecord record) async {
    if (action == 'copy') {
      await Clipboard.setData(ClipboardData(text: record.content));
      unawaited(
        _analytics?.track(
          AnalyticsEvent.contentCopied,
          properties: {'source': 'history'},
        ),
      );
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Copied to clipboard')));
      }
    } else if (action == 'preview' && record.isUrl) {
      unawaited(_analytics?.track(AnalyticsEvent.historyPreviewOpened));
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => UrlPreviewPage(url: record.content),
        ),
      );
    }
  }

  Future<bool> _exportCsv(
    BuildContext buttonContext, {
    bool showError = true,
  }) async {
    if (_exporting || _erasing) return false;
    setState(() => _exporting = true);
    try {
      final box = buttonContext.findRenderObject() as RenderBox?;
      final sharePosition = box == null
          ? null
          : box.localToGlobal(Offset.zero) & box.size;
      final directory = await getTemporaryDirectory();
      final file = await ScanHistoryCsvExporter(
        widget.repository,
      ).exportToDirectory(directory);
      if (!mounted) return false;
      final result = await SharePlus.instance.share(
        ShareParams(
          title: 'Scan history',
          files: [XFile(file.path, mimeType: 'text/csv')],
          sharePositionOrigin: sharePosition,
        ),
      );
      unawaited(
        _analytics?.track(
          AnalyticsEvent.historyExportFinished,
          properties: {
            'outcome': switch (result.status) {
              ShareResultStatus.success => 'success',
              ShareResultStatus.dismissed => 'dismissed',
              ShareResultStatus.unavailable => 'unavailable',
            },
          },
        ),
      );
      return true;
    } catch (error, stackTrace) {
      unawaited(
        reportHandledError(
          StateError('Could not export scan history (${error.runtimeType})'),
          stackTrace,
          'export_scan_history',
        ),
      );
      unawaited(
        _analytics?.track(
          AnalyticsEvent.historyExportFinished,
          properties: {'outcome': 'error'},
        ),
      );
      if (mounted && showError) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not export scan history')),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<bool> _eraseHistory() async {
    if (_erasing || _exporting) return false;
    setState(() => _erasing = true);
    try {
      await widget.repository.eraseAll();
      unawaited(
        _analytics?.track(
          AnalyticsEvent.historyEraseFinished,
          properties: {'outcome': 'success'},
        ),
      );
      if (mounted) {
        _searchController.clear();
        _searchDebounce?.cancel();
        setState(() {
          // Ignore pages that started loading before the history was erased.
          _queryGeneration++;
          _records.clear();
          _search = '';
          _hasMore = false;
          _loading = false;
          _error = null;
        });
      }
      return true;
    } catch (error, stackTrace) {
      unawaited(
        reportHandledError(
          StateError('Could not erase scan history (${error.runtimeType})'),
          stackTrace,
          'erase_scan_history',
        ),
      );
      unawaited(
        _analytics?.track(
          AnalyticsEvent.historyEraseFinished,
          properties: {'outcome': 'error'},
        ),
      );
      return false;
    } finally {
      if (mounted) setState(() => _erasing = false);
    }
  }

  Future<void> _confirmEraseHistory() async {
    if (_exporting || _erasing) return;
    unawaited(_analytics?.track(AnalyticsEvent.historyEraseInitiated));
    var busy = false;
    String? errorMessage;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => PopScope(
          canPop: !busy,
          child: AlertDialog(
            scrollable: true,
            title: const Text('Erase entire history?'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Are you sure you want to delete your entire scan history? '
                  'This cannot be undone. Don’t forget to make a backup first.',
                ),
                if (busy)
                  const Padding(
                    padding: EdgeInsets.only(top: 16),
                    child: LinearProgressIndicator(),
                  ),
                if (errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(
                      errorMessage!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: busy
                    ? null
                    : () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancel'),
              ),
              Builder(
                builder: (buttonContext) => TextButton(
                  onPressed: busy
                      ? null
                      : () async {
                          setDialogState(() {
                            busy = true;
                            errorMessage = null;
                          });
                          final exported = await _exportCsv(
                            buttonContext,
                            showError: false,
                          );
                          if (!context.mounted) return;
                          setDialogState(() {
                            busy = false;
                            if (!exported) {
                              errorMessage =
                                  'Could not export scan history. '
                                  'Please try again before erasing.';
                            }
                          });
                        },
                  child: const Text('Make Backup'),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                onPressed: busy
                    ? null
                    : () async {
                        setDialogState(() {
                          busy = true;
                          errorMessage = null;
                        });
                        final erased = await _eraseHistory();
                        if (!dialogContext.mounted) return;
                        if (erased) {
                          Navigator.of(dialogContext).pop();
                        } else {
                          setDialogState(() {
                            busy = false;
                            errorMessage =
                                'Could not erase scan history. '
                                'Please try again.';
                          });
                        }
                      },
                child: const Text('Erase'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  Widget _buildRecord(ScanRecord record) {
    final errorText = record.errors.join(', ');

    return ListTile(
      leading: Icon(
        record.isUrl ? Icons.qr_code_rounded : Icons.text_fields_rounded,
      ),
      title: Text(record.content, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Row(
        spacing: 4,
        children: [
          Flexible(
            child: Text(
              _formatDate(record.scannedAt),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (!record.isComplete)
            Container(
              decoration: BoxDecoration(
                color: Colors.lightBlue.withAlpha(100),
                borderRadius: BorderRadius.circular(4),
              ),
              padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Text("Loading", style: TextStyle(color: Colors.lightBlue)),
            )
          else if (record.wasLoaded)
            Container(
              decoration: BoxDecoration(
                color: Colors.green.withAlpha(100),
                borderRadius: BorderRadius.circular(4),
              ),
              padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Text("OK", style: TextStyle(color: Colors.green)),
            )
          else
            Container(
              decoration: BoxDecoration(
                color: Colors.red.withAlpha(100),
                borderRadius: BorderRadius.circular(4),
              ),
              padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Text("Error", style: TextStyle(color: Colors.red)),
            ),
        ],
      ),
      isThreeLine: errorText.isNotEmpty,
      trailing: PopupMenuButton<String>(
        tooltip: 'Scan actions',
        onSelected: (action) => _onItemAction(action, record),
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'copy', child: Text('Copy')),
          if (record.isUrl)
            const PopupMenuItem(value: 'preview', child: Text('Preview')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan history'),
        actions: [
          Builder(
            builder: (buttonContext) => PopupMenuButton<String>(
              tooltip: 'History actions',
              enabled: !_exporting && !_erasing,
              onSelected: (action) {
                if (action == 'export') {
                  unawaited(_exportCsv(buttonContext));
                } else if (action == 'erase') {
                  unawaited(_confirmEraseHistory());
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'export', child: Text('Export')),
                PopupMenuItem(value: 'erase', child: Text('Erase history')),
              ],
              icon: _exporting || _erasing
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.more_vert),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _searchController,
              autocorrect: false,
              decoration: InputDecoration(
                hintText: 'Search scan content',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.clear),
                        onPressed: _searchController.clear,
                      ),
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          Expanded(
            child: _records.isEmpty && !_loading && _error == null
                ? Center(
                    child: Text(
                      _search.isEmpty ? 'No scans yet' : 'No matching scans',
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    itemCount:
                        _records.length + (_loading || _error != null ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index < _records.length) {
                        return _buildRecord(_records[index]);
                      }
                      if (_error != null) {
                        return Center(
                          child: TextButton(
                            onPressed: () {
                              setState(() => _error = null);
                              _loadNextPage();
                            },
                            child: const Text('Could not load history. Retry'),
                          ),
                        );
                      }
                      return const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
