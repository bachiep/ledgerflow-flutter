import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ledgerflow_flutter/core/theme/app_theme.dart';
import 'package:ledgerflow_flutter/core/widgets/state_widgets.dart';
import 'package:ledgerflow_flutter/features/wallets/domain/ledger_backup_codec.dart';
import 'package:ledgerflow_flutter/features/wallets/presentation/cubit/wallets_cubit.dart';

enum BackupSheetMode {
  export,
  restore,
}

class BackupRestoreSheet extends StatefulWidget {
  const BackupRestoreSheet({
    super.key,
    this.initialMode = BackupSheetMode.export,
  });

  final BackupSheetMode initialMode;

  static Future<void> show(
    BuildContext context, {
    BackupSheetMode initialMode = BackupSheetMode.export,
  }) {
    final walletsCubit = context.read<WalletsCubit>();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      useRootNavigator: true,
      builder: (_) => BlocProvider<WalletsCubit>.value(
        value: walletsCubit,
        child: BackupRestoreSheet(initialMode: initialMode),
      ),
    );
  }

  @override
  State<BackupRestoreSheet> createState() => _BackupRestoreSheetState();
}

class _BackupRestoreSheetState extends State<BackupRestoreSheet> {
  late BackupSheetMode _mode;
  final TextEditingController _restoreController = TextEditingController();

  BackupEnvelope? _envelope;
  String? _prettyJson;
  String? _exportError;
  bool _loadingExport = true;
  bool _copied = false;

  String? _restoreError;
  bool _restoring = false;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _loadExport();
  }

  @override
  void dispose() {
    _restoreController.dispose();
    super.dispose();
  }

  Future<void> _loadExport() async {
    setState(() {
      _loadingExport = true;
      _exportError = null;
    });

    final result = await context.read<WalletsCubit>().exportBackupSnapshot();
    if (!mounted) {
      return;
    }

    result.fold(
      onSuccess: (envelope) {
        setState(() {
          _envelope = envelope;
          _prettyJson = envelope.toPrettyJson();
          _loadingExport = false;
        });
      },
      onFailure: (failure) {
        setState(() {
          _exportError = failure.message;
          _loadingExport = false;
        });
      },
    );
  }

  Future<void> _copyExportJson() async {
    final jsonText = _prettyJson;
    if (jsonText == null) {
      return;
    }
    await Clipboard.setData(ClipboardData(text: jsonText));
    if (!mounted) {
      return;
    }
    setState(() => _copied = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Backup JSON copied to clipboard'),
      ),
    );
  }

  Future<void> _validateAndRestore() async {
    setState(() {
      _restoring = true;
      _restoreError = null;
    });

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final result = await context
        .read<WalletsCubit>()
        .importBackupJson(_restoreController.text);

    if (!mounted) {
      return;
    }

    result.fold(
      onSuccess: (summary) {
        navigator.pop();
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Restored ${summary.walletsApplied} wallets, '
              '${summary.transactionsApplied} transactions '
              '(${summary.skippedOlder} unchanged)',
            ),
          ),
        );
      },
      onFailure: (failure) {
        setState(() {
          _restoring = false;
          _restoreError = failure.message;
        });
      },
    );
  }

  void _selectMode(BackupSheetMode next) {
    if (_mode == next || _restoring) {
      return;
    }
    setState(() {
      _mode = next;
      _restoreError = null;
    });
    if (next == BackupSheetMode.export) {
      _loadExport();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ledgerColors;
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.88;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.settings_backup_restore_outlined,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Offline JSON Backup',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'FNV-1a checksum & atomic LWW merge',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close),
                    onPressed:
                        _restoring ? null : () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: colors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _ModeTabButton(
                        key: const Key('backup_mode_export_tab'),
                        icon: Icons.upload_file_outlined,
                        label: 'Export',
                        selected: _mode == BackupSheetMode.export,
                        onTap: () => _selectMode(BackupSheetMode.export),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _ModeTabButton(
                        key: const Key('backup_mode_restore_tab'),
                        icon: Icons.download_for_offline_outlined,
                        label: 'Restore',
                        selected: _mode == BackupSheetMode.restore,
                        onTap: () => _selectMode(BackupSheetMode.restore),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (_mode == BackupSheetMode.export)
                ..._buildExportContent(theme, colors)
              else
                ..._buildRestoreContent(theme, colors),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildExportContent(
    ThemeData theme,
    LedgerSemanticColors colors,
  ) {
    if (_loadingExport) {
      return const [
        SizedBox(
          height: 160,
          child: LoadingStateWidget(
            message: 'Building JSON snapshot...',
          ),
        ),
      ];
    }

    if (_exportError != null) {
      return [
        Flexible(
          child: ErrorStateWidget(
            message: _exportError!,
            onRetry: _loadExport,
          ),
        ),
      ];
    }

    final envelope = _envelope!;
    final summaryText = '${envelope.wallets.length} wallets • '
        '${envelope.categories.length} categories • '
        '${envelope.transactions.length} transactions';

    return [
      Container(
        key: const Key('backup_export_summary_banner'),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: colors.income.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colors.income.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            Icon(
              Icons.verified_user_outlined,
              size: 18,
              color: colors.income,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                summaryText,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.income,
                  fontWeight: FontWeight.w600,
                ).tabular,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      Flexible(
        child: Container(
          key: const Key('backup_json_preview'),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colors.surfaceSubtle,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.border),
          ),
          child: SingleChildScrollView(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Text(
                _prettyJson ?? '',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                  fontSize: 11.5,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 12),
      FilledButton(
        key: const Key('copy_backup_json_button'),
        onPressed: _copyExportJson,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _copied
                    ? Icons.check_circle_outline
                    : Icons.copy_all_outlined,
                size: 18,
              ),
              const SizedBox(width: 8),
              Text(_copied ? 'Copied JSON' : 'Copy JSON'),
            ],
          ),
        ),
      ),
    ];
  }

  List<Widget> _buildRestoreContent(
    ThemeData theme,
    LedgerSemanticColors colors,
  ) {
    return [
      Flexible(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Paste a ledgerflow_backup_v1 JSON snapshot below. Integrity checksum and schema are verified before atomic Last-Write-Wins merge.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('restore_json_field'),
                controller: _restoreController,
                enabled: !_restoring,
                minLines: 5,
                maxLines: 8,
                keyboardType: TextInputType.multiline,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                  fontSize: 12,
                ),
                onChanged: (_) {
                  if (_restoreError != null) {
                    setState(() => _restoreError = null);
                  }
                },
                decoration: const InputDecoration(
                  labelText: 'Backup JSON',
                  alignLabelWithHint: true,
                  hintText: '{\n  "format": "ledgerflow_backup_v1",\n  ...\n}',
                ),
              ),
              if (_restoreError != null) ...[
                const SizedBox(height: 10),
                Container(
                  key: const Key('restore_error_banner'),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.expense.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colors.expense.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.error_outline,
                        size: 18,
                        color: colors.expense,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _restoreError!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.expense,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      FilledButton(
        key: const Key('validate_restore_button'),
        onPressed: _restoring ? null : _validateAndRestore,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.playlist_add_check_outlined, size: 18),
              const SizedBox(width: 8),
              Text(_restoring ? 'Restoring...' : 'Validate & Restore'),
            ],
          ),
        ),
      ),
    ];
  }
}

class _ModeTabButton extends StatelessWidget {
  const _ModeTabButton({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ledgerColors;

    return Material(
      color: selected ? colors.surfaceCard : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: selected
                ? Border.all(color: colors.border)
                : Border.all(color: Colors.transparent),
          ),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: selected
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: selected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
